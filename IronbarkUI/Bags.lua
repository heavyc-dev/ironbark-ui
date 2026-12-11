-------------------------------------------------------------------------------
--  Ironbark UI - one bag window and one bank window, with sections
--
--  Windows built from Blizzard's own templates (portrait frame +
--  ContainerFrameItemButtonTemplate), so items click, drag, sell, use, deposit
--  and show tooltips exactly like stock bags. Items are grouped into sections
--  and sorted inside each one automatically; nothing moves inside your real
--  bags until you run the broom.
--
--    Pinned | Equipment | Consumables | Quest | Gathering | Reagents | Other | Junk
--
--  On top of that: a search box, item levels on gear, stacks of the same item
--  shown as one (Sections view), sections that collapse on a click, the
--  keyring as its own section, a row of your equipped bags (unequip, swap,
--  empty one), and a Sell junk button at merchants. Hold Alt
--  to organise: Alt-click pins an item, Alt-right-click opens a menu (pin,
--  junk, move to a section); an item dropped on a section title moves there.
--  The cog in each window holds its settings (view, columns, slot size...).
--
--  Both windows are "views" over a list of bags and share everything above.
--
--  Blizzard's combined bag stays in charge of open/close state (keybinds,
--  merchant, bank, Esc) but is parked on a hidden parent; the bag window
--  mirrors whether it is open. Blizzard's bank window is parked the same way
--  while the bank is open; the Bank bags button brings it back for buying
--  slots and swapping the bags in them.
--
--  Secure item buttons must never be CREATED in combat (that taints item use).
--  Buttons are created out of combat and reused; anything missing in combat
--  is filled in when combat ends. Nothing of ours is ever stored ON a template
--  button either (that taints item use too): extras live in side tables.
-------------------------------------------------------------------------------
local _, ns = ...

local BASE, GAP = 37, 4 -- the item button template's own size; gap between slots
local EMPTY_SLOT = "Interface\\PaperDoll\\UI-Backpack-EmptySlot"
local SECTION_GAP, HEADER_H = 8, 16
-- every equipped bag, the reagent bag included (it comes after the four bags)
local BACKPACK, LAST_BAG = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4
local KEYRING = Enum.BagIndex and Enum.BagIndex.Keyring -- WoW Forever has one
local REAGENT_BAG = Enum.BagIndex and Enum.BagIndex.ReagentBag

-- A bag that takes any item: not a quiver, soul bag... or the reagent bag.
local function IsNormalBag(bag, family)
    return family == 0 and bag ~= REAGENT_BAG
end
local HEARTHSTONE = 6948
local GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local HINT_R, HINT_G, HINT_B = 0.56, 0.74, 0.35

local IC = Enum.ItemClass or {}
local CLS_CONSUMABLE = IC.Consumable or 0
local CLS_WEAPON     = IC.Weapon or 2
local CLS_ARMOR      = IC.Armor or 4
local CLS_REAGENT    = IC.Reagent or 5
local CLS_TRADEGOODS = IC.Tradegoods or 7
local CLS_QUEST      = IC.Questitem or 12
local POOR = (Enum.ItemQuality and Enum.ItemQuality.Poor) or 0

-- Trade goods that come from gathering: cloth, leather, metal & stone, meat,
-- herbs, elemental.
local GATHERED = { [5] = true, [6] = true, [7] = true, [8] = true, [9] = true, [10] = true }

local SECTIONS = {
    { key = "pinned",      label = "Pinned" },
    { key = "equipment",   label = "Equipment" },
    { key = "consumables", label = "Consumables" },
    { key = "quest",       label = "Quest" },
    { key = "gathering",   label = "Gathering" },
    { key = "reagents",    label = "Reagents" },
    { key = "other",       label = "Other" },
    { key = "junk",        label = "Junk" },
}

local SECTION_INDEX, SECTION_LABEL = {}, { free = "Free", keys = "Keys" }
for i, s in ipairs(SECTIONS) do
    SECTION_INDEX[s.key], SECTION_LABEL[s.key] = i, s.label
end

local COLUMN_CHOICES = { 8, 10, 12, 14 }
local SIZE_CHOICES = { { 32, "Small" }, { 37, "Medium" }, { 42, "Large" } }

local buttons = {}      -- [bag*1000+slot] = item button (reused)
local decor = {}        -- [bag*1000+slot] = { frame, level } drawn over the button
local overlays = {}     -- [bag*1000+slot] = Alt-click / drop catcher
local merchantOpen = false
local RefreshAll

-------------------------------------------------------------------------------
--  Views: the bag window and the bank window. Each is a list of bags plus its
--  own window, search text and saved view / position / collapsed sections.
-------------------------------------------------------------------------------
local function BagList()
    local list = {}
    for bag = BACKPACK, LAST_BAG do list[#list + 1] = bag end
    return list
end

-- Bank bags that exist right now. Modern clients (WoW Forever too): character
-- bank tabs. Older ones: the bank itself plus its bag slots.
local function BankList()
    local list, BI = {}, Enum.BagIndex or {}
    local function Add(bag)
        if bag and (C_Container.GetContainerNumSlots(bag) or 0) > 0 then list[#list + 1] = bag end
    end
    if BI.CharacterBankTab_1 then
        for i = 1, 9 do Add(BI["CharacterBankTab_" .. i]) end
    else
        Add(BI.Bank)
        for bag = LAST_BAG + 1, LAST_BAG + (NUM_BANKBAGSLOTS or 0) do Add(bag) end
    end
    return list
end

local bagsView = {
    id = "bags", Bags = BagList, viewKey = "bagView", posKey = "bagPos", prefix = "",
    headers = {}, shown = {}, stats = {}, query = "",
}
local bankView = {
    id = "bank", Bags = BankList, viewKey = "bankView", posKey = "bankPos", prefix = "bank:",
    headers = {}, shown = {}, stats = {}, query = "", isBank = true,
}
local views = { bagsView, bankView }

local function Columns() return ns.db.bagColumns or 10 end
local function SlotSize() return ns.db.bagSlotSize or BASE end

local function ItemName(info)
    return (info.hyperlink and info.hyperlink:match("%[(.-)%]")) or ""
end

-------------------------------------------------------------------------------
--  Classification: a pin wins, then a section you chose for the item, then
--  what the item is.
-------------------------------------------------------------------------------
local function AutoSection(bag, slot, info)
    if info.quality == POOR then return "junk" end
    local q = C_Container.GetContainerItemQuestInfo and C_Container.GetContainerItemQuestInfo(bag, slot)
    local _, _, _, _, _, classID, subID = C_Item.GetItemInfoInstant(info.itemID or info.itemLink)
    if (q and (q.isQuestItem or q.questID)) or classID == CLS_QUEST then return "quest" end
    if classID == CLS_WEAPON or classID == CLS_ARMOR then return "equipment" end
    if classID == CLS_CONSUMABLE then return "consumables" end
    if classID == CLS_TRADEGOODS then
        return GATHERED[subID] and "gathering" or "reagents"
    end
    if classID == CLS_REAGENT then return "reagents" end
    return "other", classID, subID
end

local function Classify(bag, slot, info)
    local id = info.itemID
    if id then
        if ns.db.bagPins[id] then return "pinned" end
        local to = ns.db.bagAssign[id]
        if to and SECTION_INDEX[to] then return to end
    end
    return AutoSection(bag, slot, info)
end

-- section = "pinned", any other section key (kept there), or nil (automatic)
local function SetSection(itemID, section)
    ns.db.bagPins[itemID] = (section == "pinned") or nil
    ns.db.bagAssign[itemID] = (section ~= "pinned" and SECTION_INDEX[section]) and section or nil
    RefreshAll()
end

-- Where an item sits in the order you dragged its section into (9999 = not
-- placed by hand: after those, in the automatic order).
local function Rank(section, itemID)
    local list = ns.db.bagOrder[section]
    if list and itemID then
        for i, id in ipairs(list) do
            if id == itemID then return i end
        end
    end
    return 9999
end

local function SellValue(info)
    if info.hasNoValue or not info.itemID then return 0 end
    local price = select(11, GetItemInfo(info.hyperlink or info.itemID))
    return (price or 0) * (info.stackCount or 1)
end

-- Every field normalised to a number first, so the order is always consistent.
local function SortItems(a, b)
    local ra, rb = a.rank or 9999, b.rank or 9999 -- your own order comes first
    if ra ~= rb then return ra < rb end
    local qa, qb = a.quality or 0, b.quality or 0
    if qa ~= qb then return qa > qb end
    local ca, cb = a.classID or 99, b.classID or 99
    if ca ~= cb then return ca < cb end
    local sa, sb = a.subID or 99, b.subID or 99
    if sa ~= sb then return sa < sb end
    local ia, ib = a.itemID or 0, b.itemID or 0
    if ia ~= ib then return ia < ib end
    if a.count ~= b.count then return a.count > b.count end
    return a.key < b.key
end

-------------------------------------------------------------------------------
--  Category sort: physically moves items in a view's normal bags into section
--  order (sorted inside each section the same way as the sections view).
--  One move at a time, waiting for the server to unlock items between moves.
--  Stops on combat, when you pick something up, when the bank closes, or
--  after a safety limit. Quivers, ammo pouches and soul bags are left alone.
-------------------------------------------------------------------------------
local function SortableSlots(v)
    local list = {}
    for _, bag in ipairs(v.Bags()) do
        local _, family = C_Container.GetContainerNumFreeSlots(bag)
        if v.isBank or IsNormalBag(bag, family) then
            for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
                list[#list + 1] = { bag = bag, slot = slot }
            end
        end
    end
    return list
end

-- current[i] = item record or false (empty); locked = something still moving
local function Snapshot(slots)
    local current, locked = {}, false
    for i, s in ipairs(slots) do
        local info = C_Container.GetContainerItemInfo(s.bag, s.slot)
        if info then
            if info.isLocked then locked = true end
            local section = Classify(s.bag, s.slot, info)
            local _, _, _, _, _, classID, subID = C_Item.GetItemInfoInstant(info.itemID or info.itemLink)
            current[i] = {
                itemID = info.itemID, count = info.stackCount or 1, quality = info.quality,
                section = SECTION_INDEX[section] or 99, classID = classID, subID = subID,
                key = s.bag * 1000 + s.slot, rank = Rank(section, info.itemID),
            }
        else
            current[i] = false
        end
    end
    return current, locked
end

local function Desired(current)
    local items = {}
    for _, it in ipairs(current) do
        if it then items[#items + 1] = it end
    end
    table.sort(items, function(a, b)
        if a.section ~= b.section then return a.section < b.section end
        return SortItems(a, b)
    end)
    for i = #items + 1, #current do items[i] = false end
    return items
end

local function Same(a, b)
    if not a or not b then return not a and not b end
    return a.itemID == b.itemID and a.count == b.count
end

local sorter, sortSteps, sortView
local MAX_STEPS = 400

local function StopSort(msg)
    if sorter then sorter:Cancel() end
    sorter = nil
    if msg then ns.Print(msg) end
    local win = sortView and sortView.win
    if win and win.SortButton then win.SortButton:SetButtonState("NORMAL") end
    sortView = nil
end

local function SortStep()
    local v = sortView
    if not v then return StopSort() end
    if InCombatLockdown() then return StopSort("Sort stopped: combat.") end
    if GetCursorInfo() then return StopSort("Sort stopped: you picked something up.") end
    if v.isBank and not (v.win and v.win:IsShown()) then return StopSort() end
    sortSteps = sortSteps + 1
    if sortSteps > MAX_STEPS then return StopSort("Sort stopped early (safety limit).") end

    local slots = SortableSlots(v)
    local current, locked = Snapshot(slots)
    if locked then return end -- last move still settling
    local desired = Desired(current)

    for i = 1, #slots do
        if not Same(current[i], desired[i]) then
            local want = desired[i]
            if not want then break end -- only empties left to place
            -- prefer an item that is itself out of place
            local j
            for k = i + 1, #slots do
                if Same(current[k], want) and not Same(current[k], desired[k]) then j = k break end
            end
            if not j then
                for k = i + 1, #slots do
                    if Same(current[k], want) then j = k break end
                end
            end
            if not j then return StopSort("Sort stopped: couldn't place an item.") end
            ClearCursor()
            C_Container.PickupContainerItem(slots[j].bag, slots[j].slot)
            C_Container.PickupContainerItem(slots[i].bag, slots[i].slot)
            return
        end
    end
    StopSort()
end

local function SortView(v)
    if sorter then return StopSort("Sort cancelled.") end
    if InCombatLockdown() then return ns.Print("Can't sort bags in combat.") end
    -- the broom tidies everything: the order you dragged items into goes too
    -- (pins, junk marks and chosen sections stay)
    wipe(ns.db.bagOrder)
    RefreshAll()
    sortSteps, sortView = 0, v
    if v.win and v.win.SortButton then v.win.SortButton:SetButtonState("PUSHED", true) end
    sorter = C_Timer.NewTicker(0.08, SortStep)
end

function ns.SortBags() SortView(bagsView) end

-------------------------------------------------------------------------------
--  Emptying a bag (so it can be unequipped or swapped): its items move, one at
--  a time, into free slots of your other ordinary bags. Stops on combat, when
--  you pick something up, or when there is no room left.
-------------------------------------------------------------------------------
local emptier

local function StopEmpty(msg)
    if emptier then emptier:Cancel() end
    emptier = nil
    if msg then ns.Print(msg) end
end

-- a free slot, outside `bag`, in a bag that takes any item
local function FreeSlotOutside(bag)
    for _, b in ipairs(BagList()) do
        if b ~= bag then
            local _, family = C_Container.GetContainerNumFreeSlots(b)
            if IsNormalBag(b, family) then
                for slot = 1, C_Container.GetContainerNumSlots(b) or 0 do
                    if not C_Container.GetContainerItemInfo(b, slot) then return b, slot end
                end
            end
        end
    end
end

local function EmptyBag(bag)
    if emptier or sorter then return ns.Print("Wait for your bags to finish moving items first.") end
    if InCombatLockdown() then return ns.Print("Can't move items in combat.") end
    local steps = 0
    emptier = C_Timer.NewTicker(0.1, function()
        if InCombatLockdown() then return StopEmpty("Stopped emptying the bag: combat.") end
        if GetCursorInfo() then return StopEmpty("Stopped emptying the bag: you picked something up.") end
        steps = steps + 1
        if steps > MAX_STEPS then return StopEmpty("Stopped emptying the bag (safety limit).") end
        local from
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info then
                if info.isLocked then return end -- last move still settling
                from = from or slot
            end
        end
        if not from then
            return StopEmpty("The bag is empty: drag it off its slot to unequip it, or drop another bag on the slot to swap.")
        end
        local toBag, toSlot = FreeSlotOutside(bag)
        if not toBag then return StopEmpty("Not enough room in your other bags to empty that one.") end
        ClearCursor()
        C_Container.PickupContainerItem(bag, from)
        C_Container.PickupContainerItem(toBag, toSlot)
    end)
end

-------------------------------------------------------------------------------
--  Item buttons
-------------------------------------------------------------------------------
local function GetButton(v, bag, slot)
    local key = bag * 1000 + slot
    local btn = buttons[key]
    if btn then return btn end
    if InCombatLockdown() then return nil end
    -- the template reads its bag from the parent's ID and its slot from its own
    local holder = CreateFrame("Frame", nil, v.content)
    holder:SetSize(BASE, BASE)
    holder:SetID(bag)
    btn = CreateFrame("ItemButton", nil, holder, "ContainerFrameItemButtonTemplate")
    btn:SetAllPoints(holder)
    btn:SetID(slot)
    -- outside Blizzard's container the icon isn't anchored to anything useful
    if btn.icon then
        btn.icon:ClearAllPoints()
        btn.icon:SetAllPoints(btn)
    end
    if btn.NewItemTexture then btn.NewItemTexture:Hide() end
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:RegisterForDrag("LeftButton")
    buttons[key] = btn
    -- our own drawing goes on a sibling frame over the button
    local over = CreateFrame("Frame", nil, holder)
    over:SetAllPoints(holder)
    local level = over:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    level:SetPoint("TOPLEFT", 2, -2)
    decor[key] = { frame = over, level = level }
    return btn
end

-- count: shown instead of the slot's own stack size (stacks shown as one)
local function PaintButton(btn, bag, slot, info, count)
    btn:Show() -- ContainerFrameItemButtonTemplate starts hidden
    -- The template resets its own frame level, so anything drawn on a frame
    -- behind it can end up on top. Pin levels, and draw empty slots as the
    -- button's own icon instead of a separate background.
    local holder = btn:GetParent()
    holder:SetFrameLevel(holder:GetParent():GetFrameLevel() + 1)
    btn:SetFrameLevel(holder:GetFrameLevel() + 1)
    -- Blizzard's bags switch these glows off for anything that isn't new;
    -- our reused buttons have to do it themselves or every slot glows blue
    for _, key in ipairs({ "NewItemTexture", "BattlepayItemTexture", "flash" }) do
        if btn[key] then btn[key]:Hide() end
    end
    for _, key in ipairs({ "newitemglowAnim", "flashAnim" }) do
        if btn[key] and btn[key].Stop then btn[key]:Stop() end
    end
    -- ...then glow only what Blizzard says is genuinely new (cleared on hover
    -- by the template, like stock bags), in the item's quality color
    if info and C_NewItems and C_NewItems.IsNewItem and C_NewItems.IsNewItem(bag, slot) and btn.NewItemTexture then
        local atlas = NEW_ITEM_ATLAS_BY_QUALITY and NEW_ITEM_ATLAS_BY_QUALITY[info.quality] or "bags-glow-white"
        btn.NewItemTexture:SetAtlas(atlas)
        btn.NewItemTexture:Show()
        if btn.flash then btn.flash:Show() end
        if btn.newitemglowAnim then btn.newitemglowAnim:Play() end
        if btn.flashAnim then btn.flashAnim:Play() end
    end

    local icon = (info and info.iconFileID) or EMPTY_SLOT
    if btn.SetItemButtonTexture then btn:SetItemButtonTexture(icon) else SetItemButtonTexture(btn, icon) end
    if btn.icon then btn.icon:Show() end
    SetItemButtonCount(btn, count or (info and info.stackCount) or 0)
    SetItemButtonDesaturated(btn, info and info.isLocked)
    if SetItemButtonQuality then
        SetItemButtonQuality(btn, info and info.quality, info and info.itemLink)
    end
    if btn.JunkIcon then
        btn.JunkIcon:SetShown(info and not info.hasNoValue and Classify(bag, slot, info) == "junk" or false)
    end
    -- item level on weapons and armor, in the item's quality color
    local d = decor[bag * 1000 + slot]
    if d then
        d.frame:SetFrameLevel(btn:GetFrameLevel() + 2)
        local level
        if info and info.itemID and info.hyperlink and ns.db.bagItemLevels and C_Item.GetDetailedItemLevelInfo then
            local _, _, _, _, _, classID = C_Item.GetItemInfoInstant(info.itemID)
            if classID == CLS_WEAPON or classID == CLS_ARMOR then
                level = C_Item.GetDetailedItemLevelInfo(info.hyperlink)
            end
        end
        if level and level > 1 then
            local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[info.quality or 1]
            d.level:SetText(level)
            d.level:SetTextColor(c and c.r or 1, c and c.g or 1, c and c.b or 1)
            d.level:Show()
        else
            d.level:Hide()
        end
    end
    if btn.IconQuestTexture then
        local q = info and C_Container.GetContainerItemQuestInfo and C_Container.GetContainerItemQuestInfo(bag, slot)
        if q and q.questID and not q.isActive then
            btn.IconQuestTexture:SetTexture(TEXTURE_ITEM_QUEST_BANG)
            btn.IconQuestTexture:Show()
        elseif q and (q.isQuestItem or q.questID) then
            btn.IconQuestTexture:SetTexture(TEXTURE_ITEM_QUEST_BORDER)
            btn.IconQuestTexture:Show()
        else
            btn.IconQuestTexture:Hide()
        end
    end
    local cd = btn.Cooldown or _G[(btn:GetName() or "") .. "Cooldown"]
    if cd and C_Container.GetContainerItemCooldown then
        local start, dur, enable = C_Container.GetContainerItemCooldown(bag, slot)
        if CooldownFrame_Set then CooldownFrame_Set(cd, start or 0, dur or 0, enable) end
    end
    if GameTooltip:IsOwned(btn) then
        if info and btn.UpdateTooltip then btn:UpdateTooltip() else GameTooltip:Hide() end
    end
end

-------------------------------------------------------------------------------
--  Layout
-------------------------------------------------------------------------------
-- An item on the cursor, dropped on a section title: it lives there from now on.
local function DropOnSection(key)
    local kind, itemID = GetCursorInfo()
    if kind ~= "item" or not itemID then return false end
    ClearCursor() -- back where it was; only the section changes
    if SECTION_INDEX[key] then SetSection(itemID, key) end
    return true
end

local function HeaderColor(h)
    if h:IsMouseOver() then
        h.text:SetTextColor(1, 1, 1)
    elseif ns.db.bagCollapsed[h.saveKey] then
        h.text:SetTextColor(0.6, 0.6, 0.6)
    else
        h.text:SetTextColor(NORMAL_FONT_COLOR:GetRGB())
    end
end

-- Section title: click to collapse / expand, or drop an item on it.
local function Header(v, key)
    local h = v.headers[key]
    if not h then
        h = CreateFrame("Button", nil, v.content)
        h.saveKey = v.prefix .. key
        h:SetHeight(HEADER_H)
        h.text = h:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        h.text:SetPoint("LEFT")
        h:SetScript("OnClick", function(self)
            if DropOnSection(key) then return end
            ns.db.bagCollapsed[self.saveKey] = (not ns.db.bagCollapsed[self.saveKey]) or nil
            RefreshAll()
        end)
        h:SetScript("OnReceiveDrag", function() DropOnSection(key) end)
        h:SetScript("OnEnter", HeaderColor)
        h:SetScript("OnLeave", HeaderColor)
        v.headers[key] = h
    end
    return h
end

local function Matches(v, e)
    if v.query == "" then return true end
    if not e.info then return false end
    if ItemName(e.info):lower():find(v.query, 1, true) then return true end
    local label = SECTION_LABEL[e.section or Classify(e.bag, e.slot, e.info)]
    return label ~= nil and label:lower():find(v.query, 1, true) ~= nil
end

-- Stacks of the same item become one button showing the total (gear never).
local function Merge(items)
    if not ns.db.bagStack then return items end
    local out, first = {}, {}
    for _, it in ipairs(items) do
        local into = it.itemID and it.classID ~= CLS_WEAPON and it.classID ~= CLS_ARMOR and first[it.itemID]
        if into then
            into.total = into.total + it.count
        else
            it.total = it.count
            out[#out + 1] = it
            if it.itemID then first[it.itemID] = it end
        end
    end
    return out
end

-- The keyring reports every slot it could have; show up to the row after the
-- last key, like Blizzard's keyring.
local function KeySlots()
    local total = C_Container.GetContainerNumSlots(KEYRING) or 0
    if GetKeyRingSize then return math.min(GetKeyRingSize() or total, total) end
    local last = 0
    for slot = total, 1, -1 do
        if C_Container.GetContainerItemInfo(KEYRING, slot) then last = slot break end
    end
    return math.min(last - last % 4 + 4, total)
end

-------------------------------------------------------------------------------
--  Organising. While Alt is held (or, in Sections view, while you carry an
--  item from that window) a plain button covers each item, so the click
--  reaches us instead of using or swapping the item:
--    Alt-click        pin / unpin
--    Alt-right-click  menu: pin, junk, move to a section, back to automatic
--    drop on an item  put the carried one in front of it (Sections view)
-------------------------------------------------------------------------------
local function ItemMenu(v, bag, slot, info)
    local id = info.itemID
    local section = Classify(bag, slot, info)
    local notJunk = (info.quality == POOR) and "other" or nil
    if not (MenuUtil and MenuUtil.CreateContextMenu) then -- no menus: just toggle junk
        if section == "junk" then SetSection(id, notJunk) else SetSection(id, "junk") end
        return
    end
    MenuUtil.CreateContextMenu(v.win, function(_, root)
        root:CreateTitle(ItemName(info))
        root:CreateButton(section == "pinned" and "Unpin" or "Pin to the top", function()
            if section == "pinned" then SetSection(id, nil) else SetSection(id, "pinned") end
        end)
        root:CreateButton(section == "junk" and "Not junk" or "Mark as junk", function()
            if section == "junk" then SetSection(id, notJunk) else SetSection(id, "junk") end
        end)
        local move = root:CreateButton("Move to section")
        for _, s in ipairs(SECTIONS) do
            if s.key ~= "pinned" and s.key ~= "junk" then
                move:CreateButton(s.label, function() SetSection(id, s.key) end)
            end
        end
        root:CreateButton("Automatic section", function() SetSection(id, nil) end)
    end)
end

-- Sections view: put an item in front of another one (beforeID nil = at the
-- end of the section). The section's order is kept as a list of item ids,
-- started from what it shows right now.
local function MoveItem(v, itemID, section, beforeID)
    local list, seen, from = {}, { [itemID] = true }, nil
    for _, e in ipairs(v.shown) do
        local id = e.info and e.info.itemID
        if id == itemID then from = from or e.section end
        if id and e.section == section and not seen[id] then
            seen[id] = true
            list[#list + 1] = id
        end
    end
    local at = #list + 1
    for i, id in ipairs(list) do
        if id == beforeID then at = i break end
    end
    table.insert(list, at, itemID)
    ns.db.bagOrder[section] = list
    if from ~= section then SetSection(itemID, section) else RefreshAll() end
end

-- The item on the cursor, when it was picked up from this window in Sections
-- view: there a drop on another item rearranges the view instead of swapping
-- the two real slots (which the view would sort straight back).
local function CarriedFrom(v)
    if ns.db[v.viewKey] ~= "sections" then return nil end
    local kind, itemID = GetCursorInfo()
    if kind ~= "item" or not itemID then return nil end
    for _, e in ipairs(v.shown) do
        if e.info and e.section ~= "keys" then
            local info = C_Container.GetContainerItemInfo(e.bag, e.slot)
            if info and info.isLocked and info.itemID == itemID then return itemID end
        end
    end
    return nil
end

local function OverlayAction(self, button)
    local kind, carried = GetCursorInfo()
    if kind == "item" and carried then
        ClearCursor() -- the item itself stays in its real slot
        if self.section and carried ~= self.itemID then
            MoveItem(self.view, carried, self.section, self.itemID)
        end
        return
    end
    local info = C_Container.GetContainerItemInfo(self.bag, self.slot)
    if not (info and info.itemID) then return end
    if button == "RightButton" then
        ItemMenu(self.view, self.bag, self.slot, info)
    elseif ns.db.bagPins[info.itemID] then
        SetSection(info.itemID, nil)
    else
        SetSection(info.itemID, "pinned")
    end
end

local function Overlay(v, key)
    local o = overlays[key]
    if o then return o end
    o = CreateFrame("Button", nil, v.content)
    o.view = v
    o:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    o:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    o:SetScript("OnClick", OverlayAction)
    o:SetScript("OnReceiveDrag", OverlayAction)
    o:SetScript("OnEnter", function(self)
        if GetCursorInfo() or not self.itemID then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetBagItem(self.bag, self.slot)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Alt-click: pin or unpin", HINT_R, HINT_G, HINT_B)
        GameTooltip:AddLine("Alt-right-click: junk, move to a section", HINT_R, HINT_G, HINT_B)
        GameTooltip:Show()
    end)
    o:SetScript("OnLeave", GameTooltip_Hide)
    overlays[key] = o
    return o
end

local function UpdateOverlays(v)
    for _, o in pairs(overlays) do
        if o.view == v then o:Hide() end
    end
    if not (v.win and v.win:IsShown()) then return end
    local carried = CarriedFrom(v)
    if not carried and (GetCursorInfo() or not IsAltKeyDown()) then return end
    for _, e in ipairs(v.shown) do
        local key = e.bag * 1000 + e.slot
        local btn = buttons[key]
        -- every item; while carrying, also the empty slot that ends a section
        if e.section ~= "keys" and btn and (e.info or (carried and e.tail)) then
            local o, holder = Overlay(v, key), btn:GetParent()
            o.bag, o.slot = e.bag, e.slot
            o.section, o.itemID = e.section or e.tail, e.info and e.info.itemID
            o:SetAllPoints(holder)
            o:SetFrameLevel(holder:GetFrameLevel() + 6)
            o:Show()
        end
    end
end

-------------------------------------------------------------------------------
--  Equipped bags: a row of your bag slots at the top of the bag window (the
--  bag button in the title row shows or hides it). Drag a bag off its slot to
--  unequip it, drop a bag on a slot to equip or swap it, hover a slot to see
--  which items are in that bag, and right-click to empty it first.
-------------------------------------------------------------------------------
local BAG_SLOT_EMPTY = "Interface\\PaperDoll\\UI-PaperDoll-Slot-Bag"
local bagSlots = {} -- [bag] = slot button

local function InvSlot(bag)
    local fn = C_Container.ContainerIDToInventoryID or ContainerIDToInventoryID
    return fn and fn(bag)
end

-- An item fades when it doesn't match the search, or while you hover another
-- bag's slot.
local function Lit(v, e)
    return Matches(v, e) and (not v.hoverBag or e.bag == v.hoverBag)
end

local function Fade(v)
    for _, e in ipairs(v.shown) do
        local btn = buttons[e.bag * 1000 + e.slot]
        if btn then btn:GetParent():SetAlpha(Lit(v, e) and 1 or 0.2) end
    end
end

local function BagSlotMenu(v, bag)
    if (C_Container.GetContainerNumSlots(bag) or 0) == 0 then return end
    if not (MenuUtil and MenuUtil.CreateContextMenu) then return EmptyBag(bag) end
    local inv = InvSlot(bag)
    local link = inv and GetInventoryItemLink and GetInventoryItemLink("player", inv)
    MenuUtil.CreateContextMenu(v.win, function(_, root)
        root:CreateTitle(link and link:match("%[(.-)%]") or "Bag")
        root:CreateButton("Empty this bag", function() EmptyBag(bag) end)
    end)
end

local function BagSlotButton(v, bag)
    local b = bagSlots[bag]
    if b then return b end
    b = CreateFrame("ItemButton", nil, v.content)
    b:SetSize(BASE, BASE)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnClick", function(_, button)
        local inv = InvSlot(bag)
        if not inv then return end
        if button == "RightButton" then
            BagSlotMenu(v, bag)
        elseif GetCursorInfo() then
            PutItemInBag(inv) -- a bag: equip / swap; anything else: into this bag
        else
            PickupBagFromSlot(inv)
        end
    end)
    b:SetScript("OnDragStart", function()
        local inv = InvSlot(bag)
        if inv then PickupBagFromSlot(inv) end
    end)
    b:SetScript("OnReceiveDrag", function()
        local inv = InvSlot(bag)
        if inv and GetCursorInfo() then PutItemInBag(inv) end
    end)
    b:SetScript("OnEnter", function(self)
        local inv = InvSlot(bag)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if not (inv and GameTooltip:SetInventoryItem("player", inv)) then
            GameTooltip:SetText(bag == REAGENT_BAG and "Reagent bag slot" or "Bag slot")
            GameTooltip:AddLine("Drop a bag here to equip it.", 1, 1, 1, true)
        else
            local total = C_Container.GetContainerNumSlots(bag) or 0
            local free = C_Container.GetContainerNumFreeSlots(bag) or 0
            GameTooltip:AddLine(("%d of %d slots free"):format(free, total), 1, 1, 1)
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("Drag off to unequip (it has to be empty)", HINT_R, HINT_G, HINT_B)
            GameTooltip:AddLine("Drop another bag here to swap", HINT_R, HINT_G, HINT_B)
            GameTooltip:AddLine("Right-click: empty it into your other bags", HINT_R, HINT_G, HINT_B)
        end
        GameTooltip:Show()
        v.hoverBag = bag
        Fade(v)
    end)
    b:SetScript("OnLeave", function()
        GameTooltip_Hide()
        v.hoverBag = nil
        Fade(v)
    end)
    bagSlots[bag] = b
    return b
end

local function PaintBagSlot(b, bag)
    local inv = InvSlot(bag)
    local tex = inv and GetInventoryItemTexture and GetInventoryItemTexture("player", inv)
    if b.SetItemButtonTexture then b:SetItemButtonTexture(tex or BAG_SLOT_EMPTY) else SetItemButtonTexture(b, tex or BAG_SLOT_EMPTY) end
    if b.icon then b.icon:Show() end
    SetItemButtonDesaturated(b, inv and IsInventoryItemLocked and IsInventoryItemLocked(inv) or false)
    if SetItemButtonQuality then
        SetItemButtonQuality(b, tex and GetInventoryItemQuality and GetInventoryItemQuality("player", inv) or nil)
    end
end

local function RefreshInner(v)
    local win, content = v.win, v.content
    wipe(v.stats)
    wipe(v.shown)
    if InCombatLockdown() then v.pendingCombat = true end

    for _, b in pairs(buttons) do
        local holder = b:GetParent()
        if holder:GetParent() == content then holder:Hide() end
    end
    for _, h in pairs(v.headers) do h:Hide() end
    if v == bagsView then
        for _, b in pairs(bagSlots) do b:Hide() end
    end

    local cols, size = Columns(), SlotSize()
    local scale, step = size / BASE, size + GAP -- slots are the template's size, scaled

    -- 1. gather
    local groups = {}
    for _, s in ipairs(SECTIONS) do groups[s.key] = {} end
    local free, freeList = 0, {}
    local all = {} -- every slot in bag order
    local junkCount, junkValue = 0, 0
    local normalSlots = 0 -- slots in ordinary bags (not quivers, soul bags...)
    for _, bag in ipairs(v.Bags()) do
        local n = C_Container.GetContainerNumSlots(bag) or 0
        local _, bagFamily = C_Container.GetContainerNumFreeSlots(bag)
        local normal = v.isBank or IsNormalBag(bag, bagFamily)
        if normal then normalSlots = normalSlots + n end
        for slot = 1, n do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            local entry = { bag = bag, slot = slot, info = info }
            all[#all + 1] = entry
            if info then
                local section, classID, subID = Classify(bag, slot, info)
                if not classID then
                    local _
                    _, _, _, _, _, classID, subID = C_Item.GetItemInfoInstant(info.itemID or info.itemLink)
                end
                table.insert(groups[section], {
                    bag = bag, slot = slot, info = info, key = bag * 1000 + slot, section = section,
                    quality = info.quality, itemID = info.itemID, count = info.stackCount or 1,
                    classID = classID, subID = subID, rank = Rank(section, info.itemID),
                })
                entry.section = section
                if section == "junk" and merchantOpen and not v.isBank then
                    local value = SellValue(info)
                    if value > 0 then junkCount, junkValue = junkCount + 1, junkValue + value end
                end
            elseif normal then -- empty slot in a normal (non-ammo/soul) bag
                free = free + 1
                freeList[#freeList + 1] = { bag = bag, slot = slot }
            end
        end
    end

    local y, width = 0, cols * step - GAP
    local short = false
    local lastGap = 0 -- space left under the last thing placed

    local function PlaceGrid(entries)
        for i, e in ipairs(entries) do
            local btn = GetButton(v, e.bag, e.slot)
            if btn then
                local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
                local holder = btn:GetParent()
                holder:SetScale(scale)
                holder:ClearAllPoints()
                -- offsets are in the holder's own (scaled) units
                holder:SetPoint("TOPLEFT", content, "TOPLEFT", (col * step) / scale, -(y + row * step) / scale)
                holder:SetAlpha(Lit(v, e) and 1 or 0.2)
                holder:Show()
                PaintButton(btn, e.bag, e.slot, e.info, e.total)
                v.shown[#v.shown + 1] = e
            else
                short = true
            end
        end
        y = y + math.ceil(#entries / cols) * step - GAP + SECTION_GAP
        lastGap = SECTION_GAP
    end
    -- returns true when the section is open
    local function PlaceHeader(key, count)
        local h = Header(v, key)
        local collapsed = ns.db.bagCollapsed[h.saveKey]
        h.text:SetText(collapsed and ("%s (%d)"):format(SECTION_LABEL[key], count) or SECTION_LABEL[key])
        h:ClearAllPoints()
        h:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
        h:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, -y)
        h:Show()
        HeaderColor(h)
        y = y + HEADER_H
        lastGap = 0
        return not collapsed
    end

    -- 2. your equipped bags, when shown: one row above everything else
    if v == bagsView and ns.db.bagSlotsShown then
        local n = 0
        for bag = BACKPACK + 1, LAST_BAG do
            if InvSlot(bag) then
                local b = BagSlotButton(v, bag)
                b:SetScale(scale)
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", content, "TOPLEFT", (n * step) / scale, -y / scale)
                b:SetFrameLevel(content:GetFrameLevel() + 2)
                PaintBagSlot(b, bag)
                b:Show()
                n = n + 1
            end
        end
        if n > 0 then
            y = y + step - GAP + SECTION_GAP
            lastGap = SECTION_GAP
        end
    end

    if ns.db[v.viewKey] ~= "sections" then
        -- 2a. bag view: every slot where it really is, so you can arrange freely
        PlaceGrid(all)
    else
        -- 2b. sections view: each section ends with one empty slot (a drop
        -- target right there), and every other empty slot is listed at the
        -- bottom under Free.
        local nextFree = 1
        for _, s in ipairs(SECTIONS) do
            local items = groups[s.key]
            if #items > 0 then
                table.sort(items, SortItems)
                local entries = {}
                for _, it in ipairs(Merge(items)) do entries[#entries + 1] = it end
                if PlaceHeader(s.key, #entries) then
                    if freeList[nextFree] then
                        freeList[nextFree].tail = s.key
                        entries[#entries + 1] = freeList[nextFree] -- info = nil -> empty
                        nextFree = nextFree + 1
                    end
                    PlaceGrid(entries)
                end
            end
        end

        -- 3. every remaining empty slot
        local rest = {}
        for i = nextFree, #freeList do rest[#rest + 1] = freeList[i] end
        if #rest > 0 and PlaceHeader("free", #rest) then
            PlaceGrid(rest)
        end
    end

    -- 4. the keyring, when it is switched on (bag window, both views)
    if KEYRING and ns.db.bagKeys and not v.isBank then
        local keys = {}
        for slot = 1, KeySlots() do
            keys[#keys + 1] = { bag = KEYRING, slot = slot, section = "keys",
                info = C_Container.GetContainerItemInfo(KEYRING, slot) }
        end
        if #keys > 0 and PlaceHeader("keys", #keys) then
            PlaceGrid(keys)
        end
    end

    y = math.max(y - lastGap, size)
    win.FreeText:SetFormattedText("%d/%d", normalSlots - free, normalSlots)
    if win.SellJunk then
        win.SellJunk.count, win.SellJunk.value = junkCount, junkValue
        win.SellJunk:SetShown(merchantOpen and junkCount > 0)
    end
    if win.Empty then win.Empty:SetShown(#all == 0) end
    UpdateOverlays(v)

    if short then v.pendingCombat = true end

    content:SetSize(width, y)
    win:SetSize(width + win.padX * 2, y + win.padTop + win.padBottom)
    if win.Money then win.Money:SetText(GetMoneyString(GetMoney(), true)) end

    local stats = v.stats
    for _, s in ipairs(SECTIONS) do stats[#stats + 1] = s.key .. "=" .. #groups[s.key] end
    stats[#stats + 1] = "free=" .. free
    local made, visible = 0, 0
    for _, b in pairs(buttons) do
        made = made + 1
        if b:IsVisible() then visible = visible + 1 end
    end
    stats[#stats + 1] = ("buttons=%d visible=%d short=%s"):format(made, visible, tostring(short))
end

local lastErr
local function Refresh(v)
    if not (v.win and v.win:IsShown()) then return end
    local ok, err = pcall(RefreshInner, v)
    if ok then
        if v == bagsView then ns.db.bagError, lastErr = nil, nil end
    elseif err ~= lastErr then
        lastErr = err
        ns.db.bagError = tostring(err)
        ns.Print("%s window error: %s", v.isBank and "Bank" or "Bag", tostring(err))
    end
end

function RefreshAll()
    for _, v in ipairs(views) do Refresh(v) end
end

-- for /ibui debug
function ns.BagStats()
    local w, content = bagsView.win, bagsView.content
    return ("bags: window=%s shown=%s size=%.0fx%.0f content=%.0fx%.0f lvl win=%d content=%d | %s | bank: %s | err=%s"):format(
        tostring(w ~= nil), tostring(w and w:IsShown()), w and w:GetWidth() or 0, w and w:GetHeight() or 0,
        content and content:GetWidth() or 0, content and content:GetHeight() or 0,
        w and w:GetFrameLevel() or 0, content and content:GetFrameLevel() or 0,
        table.concat(bagsView.stats, " "), table.concat(bankView.stats, " "), tostring(ns.db.bagError))
end

-------------------------------------------------------------------------------
--  Sell junk: grey items and anything marked as junk, one at a time while the
--  merchant stays open. The merchant's buyback tab is the undo.
-------------------------------------------------------------------------------
local selling
-- Merchant.lua keeps ns.atMerchant, so this also works without the bag window
local function AtMerchant() return merchantOpen or ns.atMerchant end

local function SellJunk()
    if selling or InCombatLockdown() or not AtMerchant() then return end
    local list = {}
    for bag = BACKPACK, LAST_BAG do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and not info.isLocked and Classify(bag, slot, info) == "junk" then
                local value = SellValue(info)
                if value > 0 then
                    list[#list + 1] = { bag = bag, slot = slot, itemID = info.itemID, value = value }
                end
            end
        end
    end
    local i, sold, earned = 0, 0, 0
    selling = C_Timer.NewTicker(0.1, function(ticker)
        i = i + 1
        local e = list[i]
        if not e or not AtMerchant() or InCombatLockdown() or GetCursorInfo() then
            ticker:Cancel()
            selling = nil
            if sold > 0 then
                ns.Print("Sold %d junk item%s for %s.", sold, sold == 1 and "" or "s", GetMoneyString(earned, true))
            end
            return
        end
        local info = C_Container.GetContainerItemInfo(e.bag, e.slot)
        if info and info.itemID == e.itemID and not info.isLocked then
            C_Container.UseContainerItem(e.bag, e.slot)
            sold, earned = sold + 1, earned + e.value
        end
    end)
end
ns.SellJunk = SellJunk

-------------------------------------------------------------------------------
--  Class crest as the bag portrait
-------------------------------------------------------------------------------
local function ApplyClassTheme()
    local win = bagsView.win
    if not win then return end
    local on = ns.db.classTheme
    local _, class = UnitClass("player")
    if win.SetPortraitToAsset then
        local crest = on and class and ("Interface\\Icons\\ClassIcon_" .. class:sub(1, 1) .. class:sub(2):lower())
        local exists = crest and (not GetFileIDFromPath or GetFileIDFromPath(crest))
        win:SetPortraitToAsset(exists and crest or "Interface\\Icons\\INV_Misc_Bag_08")
    end
end
ns.ApplyClassTheme = ApplyClassTheme

-------------------------------------------------------------------------------
--  Window settings: the cog. Organising (pins, junk marks, sections, order)
--  can be reset from here; the reset asks first and can be undone.
-------------------------------------------------------------------------------
local function ApplyPosition(v)
    local win = v.win
    win:ClearAllPoints()
    local p = ns.db[v.posKey]
    if p and p.x then
        win:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", p.x, p.y)
    elseif v.isBank then
        win:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 60, -120)
    else
        win:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -60, 120)
    end
end

local function SavePosition(v)
    local x, y = v.win:GetLeft(), v.win:GetTop()
    if x and y then ns.db[v.posKey] = { x = x, y = y } end
end

local function ResetOrganising()
    ns.db.bagOrganiseBackup = { pins = ns.db.bagPins, assign = ns.db.bagAssign, order = ns.db.bagOrder }
    ns.db.bagPins, ns.db.bagAssign, ns.db.bagOrder = { [HEARTHSTONE] = true }, {}, {}
    RefreshAll()
    ns.Print("Pins, junk marks and sections are back to automatic. Undo: the cog in the bag window.")
end

local function UndoResetOrganising()
    local b = ns.db.bagOrganiseBackup
    if type(b) ~= "table" then return end
    ns.db.bagPins, ns.db.bagAssign, ns.db.bagOrder = b.pins or {}, b.assign or {}, b.order or {}
    ns.db.bagOrganiseBackup = nil
    RefreshAll()
    ns.Print("Your pins, junk marks and sections are back.")
end

StaticPopupDialogs["IRONBARKUI_BAGRESET"] = {
    text = "Put every item back in its automatic section?\n\nThis clears your pins (except the Hearthstone), junk marks, the sections you chose for items and the order you dragged them into. You can undo it from the same menu.",
    button1 = YES, button2 = NO,
    OnAccept = ResetOrganising,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

local function CogMenu(v)
    MenuUtil.CreateContextMenu(v.win, function(_, root)
        root:CreateTitle(v.isBank and "Bank window" or "Bag window")
        local function SetView(view)
            ns.db[v.viewKey] = view
            if v.win.ViewLabel then v.win.ViewLabel() end
            RefreshAll()
        end
        root:CreateRadio("Bag view (real slots)", function() return ns.db[v.viewKey] ~= "sections" end,
            function() SetView("bags") end)
        root:CreateRadio("Sections", function() return ns.db[v.viewKey] == "sections" end,
            function() SetView("sections") end)
        root:CreateDivider()
        root:CreateCheckbox("Show stacks of the same item as one (Sections)",
            function() return ns.db.bagStack end,
            function() ns.db.bagStack = not ns.db.bagStack; RefreshAll() end)
        root:CreateCheckbox("Item levels on gear",
            function() return ns.db.bagItemLevels end,
            function() ns.db.bagItemLevels = not ns.db.bagItemLevels; RefreshAll() end)
        if KEYRING and not v.isBank then
            root:CreateCheckbox("Keyring",
                function() return ns.db.bagKeys end,
                function() ns.db.bagKeys = not ns.db.bagKeys; RefreshAll() end)
        end
        local columns = root:CreateButton("Columns")
        for _, n in ipairs(COLUMN_CHOICES) do
            columns:CreateRadio(tostring(n), function() return Columns() == n end,
                function() ns.db.bagColumns = n; RefreshAll() end)
        end
        local sizes = root:CreateButton("Slot size")
        for _, s in ipairs(SIZE_CHOICES) do
            sizes:CreateRadio(s[2], function() return SlotSize() == s[1] end,
                function() ns.db.bagSlotSize = s[1]; RefreshAll() end)
        end
        root:CreateDivider()
        root:CreateButton("Expand every section", function()
            wipe(ns.db.bagCollapsed)
            RefreshAll()
        end)
        root:CreateButton("Reset window position", function()
            ns.db[v.posKey] = nil
            ApplyPosition(v)
        end)
        if ns.db.bagOrganiseBackup then
            root:CreateButton("Undo: bring back my pins and sections", UndoResetOrganising)
        else
            root:CreateButton("Reset pins, junk marks and sections...", function()
                StaticPopup_Show("IRONBARKUI_BAGRESET")
            end)
        end
    end)
end

-------------------------------------------------------------------------------
--  Windows
-------------------------------------------------------------------------------
-- The parts both windows have: frame, content, sort, view toggle, cog,
-- search and the slot count. Returns the leftmost header button.
local function BuildWindow(v, name, title, portraitAsset)
    local ok, f = pcall(CreateFrame, "Frame", name, UIParent, "PortraitFrameTemplate")
    if not ok or not f then
        f = CreateFrame("Frame", name, UIParent, "BasicFrameTemplateWithInset")
    end
    local win = f
    v.win = win
    win:Hide()
    win:SetFrameStrata("MEDIUM")
    win:SetToplevel(true)
    win:EnableMouse(true)
    win:SetMovable(true)
    win:SetClampedToScreen(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        SavePosition(v)
    end)
    if win.SetTitle then win:SetTitle(title) end
    if win.SetPortraitToAsset then win:SetPortraitToAsset(portraitAsset) end
    local portrait = win.SetPortraitToAsset ~= nil
    win.padX, win.padTop, win.padBottom = 14, portrait and 64 or 32, 30

    local content = CreateFrame("Frame", nil, win)
    v.content = content
    content:SetPoint("TOPLEFT", win, "TOPLEFT", win.padX, -win.padTop)
    -- keep items above the template's art (NineSlice/Bg sit on child frames)
    content:SetFrameLevel(win:GetFrameLevel() + 10)
    local top = content:GetFrameLevel() + 5

    -- Sort (Blizzard's broom), top right under the title
    local sort = CreateFrame("Button", nil, win)
    sort:SetSize(26, 26)
    sort:SetPoint("TOPRIGHT", win, "TOPRIGHT", -12, -28)
    sort:SetFrameLevel(top)
    sort:SetNormalAtlas("bags-button-autosort-up")
    sort:SetPushedAtlas("bags-button-autosort-down")
    sort:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    sort:SetScript("OnClick", function() SortView(v) end)
    sort:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Sort by category")
        GameTooltip:AddLine("Moves items into Pinned, Equipment, Consumables, Quest, Gathering, Reagents, Other, Junk order, and puts items you dragged around back in the usual order. Click again to cancel.", 1, 1, 1, true)
        GameTooltip:AddLine("Hold Alt and click an item to pin it; Alt-right-click to mark it as junk or move it to a section.", HINT_R, HINT_G, HINT_B, true)
        GameTooltip:Show()
    end)
    sort:SetScript("OnLeave", GameTooltip_Hide)
    win.SortButton = sort
    local leftmost = sort

    -- settings for this window
    if MenuUtil and MenuUtil.CreateContextMenu then
        local cog = CreateFrame("Button", nil, win)
        cog:SetSize(22, 22)
        cog:SetPoint("RIGHT", leftmost, "LEFT", -6, 0)
        cog:SetFrameLevel(top)
        cog:SetNormalTexture("Interface\\Icons\\INV_Misc_Gear_01")
        cog:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
        cog:SetScript("OnClick", function() CogMenu(v) end)
        cog:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText("Window settings")
            GameTooltip:AddLine("View, columns, slot size, stacking, item levels, and resetting your pins and sections.", 1, 1, 1, true)
            GameTooltip:Show()
        end)
        cog:SetScript("OnLeave", GameTooltip_Hide)
        leftmost = cog
    end

    local view = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
    view:SetSize(80, 22)
    view:SetPoint("RIGHT", leftmost, "LEFT", -6, 0)
    view:SetFrameLevel(top)
    win.ViewLabel = function() view:SetText(ns.db[v.viewKey] == "sections" and "Bag view" or "Sections") end
    view:SetScript("OnClick", function()
        ns.db[v.viewKey] = (ns.db[v.viewKey] == "sections") and "bags" or "sections"
        win.ViewLabel()
        Refresh(v)
    end)
    win.ViewLabel()
    leftmost = view

    win.FreeText = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    win.FreeText:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", 16, 10)
    return leftmost, top
end

-- Search fills what is left of the header row: items that don't match fade
-- (a section name matches its items).
local function BuildSearch(v, leftmost, top)
    local win = v.win
    local ok, search = pcall(CreateFrame, "EditBox", nil, win, "SearchBoxTemplate")
    if not (ok and search) then return end
    search:SetHeight(20)
    search:SetPoint("RIGHT", leftmost, "LEFT", -8, 0)
    search:SetPoint("LEFT", win, "TOPLEFT", win.padTop > 32 and 72 or 20, -41)
    search:SetFrameLevel(top)
    search:SetAutoFocus(false)
    search:HookScript("OnTextChanged", function(self)
        local text = strtrim(self:GetText() or ""):lower()
        if text ~= v.query then
            v.query = text
            Refresh(v)
        end
    end)
    win.Search = search
end

local function ClearWindow(v)
    local win = v.win
    if win.Search then
        win.Search:SetText("")
        win.Search:ClearFocus()
    end
    for _, o in pairs(overlays) do
        if o.view == v then o:Hide() end
    end
end

local function BlizzardBagOpen()
    local f = ContainerFrameCombinedBags
    return f and f:IsShown()
end

-- Controller mode (the gamepad HUD is up): Blizzard's bag and bank are used,
-- since the gamepad can only step through those.
local function Controller()
    return ns.ControllerMode and ns.ControllerMode() or false
end

local function Build()
    if bagsView.win then return end
    local v = bagsView
    local leftmost, top = BuildWindow(v, "IronbarkBagFrame", BAGSLOTTEXT or "Bags", "Interface\\Icons\\INV_Misc_Bag_08")
    local win = v.win
    ApplyClassTheme()

    -- your equipped bags, as a row at the top (to unequip, swap or empty one)
    local slotsBtn = CreateFrame("Button", nil, win)
    slotsBtn:SetSize(22, 22)
    slotsBtn:SetPoint("RIGHT", leftmost, "LEFT", -6, 0)
    slotsBtn:SetFrameLevel(top)
    slotsBtn:SetNormalTexture("Interface\\Icons\\INV_Misc_Bag_07")
    slotsBtn:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    slotsBtn:SetScript("OnClick", function()
        ns.db.bagSlotsShown = not ns.db.bagSlotsShown
        Refresh(v)
    end)
    slotsBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(ns.db.bagSlotsShown and "Hide bags" or "Show bags")
        GameTooltip:AddLine("Your equipped bags, to unequip, swap or empty one.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    slotsBtn:SetScript("OnLeave", GameTooltip_Hide)
    leftmost = slotsBtn

    -- keyring (clients that have one): its keys as a section at the bottom
    if KEYRING then
        local key = CreateFrame("Button", nil, win)
        key:SetSize(22, 22)
        key:SetPoint("RIGHT", leftmost, "LEFT", -6, 0)
        key:SetFrameLevel(top)
        key:SetNormalTexture("Interface\\Icons\\INV_Misc_Key_04")
        key:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
        key:SetScript("OnClick", function()
            ns.db.bagKeys = not ns.db.bagKeys
            Refresh(v)
        end)
        key:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(ns.db.bagKeys and "Hide keyring" or "Show keyring")
            GameTooltip:Show()
        end)
        key:SetScript("OnLeave", GameTooltip_Hide)
        leftmost = key
    end
    BuildSearch(v, leftmost, top)

    win.Money = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    win.Money:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -16, 10)

    -- at a merchant, while there is junk worth something
    local sell = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
    sell:SetSize(90, 20)
    sell:SetPoint("BOTTOM", win, "BOTTOM", 0, 6)
    sell:SetFrameLevel(top)
    sell:SetText("Sell junk")
    sell:Hide()
    sell:SetScript("OnClick", SellJunk)
    sell:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Sell junk")
        GameTooltip:AddLine(("%d item%s for %s"):format(self.count or 0, self.count == 1 and "" or "s",
            GetMoneyString(self.value or 0, true)), 1, 1, 1)
        GameTooltip:AddLine("Grey items and anything you marked as junk. The merchant's buyback tab gets them back.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    sell:SetScript("OnLeave", GameTooltip_Hide)
    win.SellJunk = sell

    -- closing ours closes Blizzard's too, so the open state stays in sync
    -- (not in controller mode: there Blizzard's bag is the one in use, and
    -- closing it from our code would taint the gamepad's focus handling)
    win:SetScript("OnHide", function()
        ClearWindow(v)
        if BlizzardBagOpen() and not Controller() then CloseAllBags() end
    end)
    win:SetScript("OnShow", function()
        ApplyPosition(v)
        Refresh(v)
    end)
    tinsert(UISpecialFrames, "IronbarkBagFrame")
end

local function Sync()
    local win = bagsView.win
    if not win then return end
    local open = BlizzardBagOpen() and not Controller()
    if open and not win:IsShown() then
        win:Show()
    elseif not open and win:IsShown() then
        win:Hide()
    end
end

-- Park Blizzard's combined bag on a hidden parent: it keeps tracking open /
-- closed (we read that), but never draws. In controller mode it goes back
-- where it was: the gamepad steps through Blizzard's bag, not ours.
local hiddenParent, homeParent, bagHooked
local function ParkBlizzardBag()
    local f = ContainerFrameCombinedBags
    if not f then return end
    local want = not Controller()
    local parked = hiddenParent ~= nil and f:GetParent() == hiddenParent
    if parked ~= want then
        if InCombatLockdown() then
            ns.RunOutOfCombat("parkBags", ParkBlizzardBag)
            return
        end
        if want then
            homeParent = homeParent or f:GetParent() or UIParent
            hiddenParent = hiddenParent or CreateFrame("Frame")
            hiddenParent:Hide()
            f:SetParent(hiddenParent)
        else
            f:SetParent(homeParent or UIParent)
        end
    end
    if not bagHooked then
        bagHooked = true
        for _, m in ipairs({ "Show", "Hide", "SetShown" }) do
            hooksecurefunc(f, m, function() C_Timer.After(0, Sync) end)
        end
    end
    Sync()
end

-- Gamepad.lua calls this when the controller HUD comes or goes.
function ns.ApplyBagMode()
    if bagsView.win and ns.db.combinedBags then ParkBlizzardBag() end
end

-- Pre-create buttons for every slot so opening bags in combat rarely lacks one.
local function Prewarm()
    if InCombatLockdown() then return end
    for _, v in ipairs(views) do
        if v.content then
            for _, bag in ipairs(v.Bags()) do
                for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
                    local b = GetButton(v, bag, slot)
                    if b and not v.win:IsShown() then b:GetParent():Hide() end
                end
            end
        end
    end
    if KEYRING and ns.db.bagKeys and bagsView.content then
        for slot = 1, C_Container.GetContainerNumSlots(KEYRING) or 0 do
            local b = GetButton(bagsView, KEYRING, slot)
            if b and not bagsView.win:IsShown() then b:GetParent():Hide() end
        end
    end
end

-------------------------------------------------------------------------------
--  Bank. Ironbark's window shows every bank bag as one grid. Blizzard's own
--  bank window is only re-parented to a hidden frame (hiding it would end the
--  bank visit, and scripting it would taint buying slots); the Bank bags
--  button puts it back on screen for buying slots and swapping bank bags.
-------------------------------------------------------------------------------
local bankOpen, bankParent, blizzardBankShown = false, nil, true

local function ShowBlizzardBank(show)
    blizzardBankShown = show
    ns.RunOutOfCombat("parkBank", function()
        local f = BankFrame
        if not f then return end
        bankParent = bankParent or CreateFrame("Frame")
        bankParent:Hide()
        f:SetParent(blizzardBankShown and UIParent or bankParent)
    end)
end

local function CloseBank()
    if C_Bank and C_Bank.CloseBankFrame then
        C_Bank.CloseBankFrame()
    elseif CloseBankFrame then
        CloseBankFrame()
    end
end

local function BuildBank()
    if bankView.win then return end
    local v = bankView
    local leftmost, top = BuildWindow(v, "IronbarkBankFrame", BANK or "Bank", "Interface\\Icons\\INV_Box_01")
    local win = v.win
    BuildSearch(v, leftmost, top)

    local bags = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
    bags:SetSize(90, 20)
    bags:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -12, 6)
    bags:SetFrameLevel(top)
    bags:SetText("Bank bags")
    bags:SetScript("OnClick", function() ShowBlizzardBank(not blizzardBankShown) end)
    bags:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Bank bags")
        GameTooltip:AddLine("Shows the game's own bank window, for buying bank slots and swapping the bags in them. Click again to hide it.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    bags:SetScript("OnLeave", GameTooltip_Hide)

    win.Empty = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    win.Empty:SetPoint("TOPLEFT", v.content, "TOPLEFT", 0, -4)
    win.Empty:SetJustifyH("LEFT")
    win.Empty:SetText("No bank slots to show yet.\nUse Bank bags below to get them.")
    win.Empty:Hide()

    win:SetScript("OnHide", function()
        ClearWindow(v)
        if sortView == v then StopSort() end
        if bankOpen then CloseBank() end -- closing the window ends the bank visit
    end)
    win:SetScript("OnShow", function()
        ApplyPosition(v)
        Refresh(v)
    end)
    tinsert(UISpecialFrames, "IronbarkBankFrame")
end

local function OnBankOpened()
    if not (ns.db.combinedBags and ns.db.bankWindow) or Controller() then
        -- switched off, or controller mode: the game's bank is back
        if not blizzardBankShown then ShowBlizzardBank(true) end
        return
    end
    if InCombatLockdown() then return end -- no window of ours yet: leave the game's bank alone
    bankOpen = true
    BuildBank()
    ShowBlizzardBank(false)
    Prewarm()
    bankView.win:Show()
    -- the game's bank opens your bags with it; parked, it no longer does
    if OpenAllBags and not BlizzardBagOpen() then OpenAllBags() end
    -- bank contents arrive a moment after the bank opens
    C_Timer.After(0, function()
        if not bankOpen then return end
        ShowBlizzardBank(false) -- again, in case the game's window was only just made
        Prewarm()
        Refresh(bankView)
    end)
    C_Timer.After(1, function()
        if not bankOpen then return end
        Prewarm()
        Refresh(bankView)
        -- nothing to show (no bank slots opened yet): hand over to the game's window
        if #BankList() == 0 then ShowBlizzardBank(true) end
    end)
end

local function OnBankClosed()
    bankOpen = false
    if bankView.win then bankView.win:Hide() end
end

-------------------------------------------------------------------------------
--  Wiring
-------------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_ENABLED" then
        Prewarm()
        for _, v in ipairs(views) do
            if v.pendingCombat then
                v.pendingCombat = false
                Refresh(v)
            end
        end
        return
    end
    if event == "MODIFIER_STATE_CHANGED" or event == "CURSOR_CHANGED" then
        for _, v in ipairs(views) do
            if v.win and v.win:IsShown() then UpdateOverlays(v) end
        end
        return
    end
    if event == "BANKFRAME_OPENED" then return OnBankOpened() end
    if event == "BANKFRAME_CLOSED" then return OnBankClosed() end
    if event == "MERCHANT_SHOW" then merchantOpen = true end
    if event == "MERCHANT_CLOSED" then merchantOpen = false end
    if event == "BAG_UPDATE_DELAYED" then Prewarm() end
    RefreshAll()
end)

-------------------------------------------------------------------------------
--  Collapsible bag bar. This client's bag bar ignores Blizzard's collapse
--  setting, so: the bag bar (anchored right of the micro menu by the layout) is
--  hidden until you click our arrow, which sits on the right of the micro menu
--  when collapsed and on the right of the bags when open. Arrow art is the
--  party/raid manager's (RaidPanel-Toggle: left half points right, right half
--  points left). Show/hide waits for the end of combat if the bar is protected.
-------------------------------------------------------------------------------
local RAID_ARROW = "Interface\\RaidFrame\\RaidPanel-Toggle"
local bagArrow

local function ApplyBagBar()
    local bar, micro = BagsBar, MicroMenuContainer
    if not (bar and bagArrow) then return end
    local open = ns.db.bagBarOpen
    local emf = EditModeManagerFrame
    local editing = emf and emf.IsEditModeActive and emf:IsEditModeActive()
    if bar:IsProtected() and InCombatLockdown() then
        ns.RunOutOfCombat("bagBar", ApplyBagBar)
    else
        bar:SetShown(open or editing)
    end
    -- Blizzard's own (non-working here) toggle would be a second arrow
    if BagBarExpandToggle then BagBarExpandToggle:SetAlpha(0); BagBarExpandToggle:EnableMouse(false) end

    bagArrow:ClearAllPoints()
    -- bags expand to the right of the micro menu; the arrow sits on the far
    -- right edge of whatever is showing
    local rightOf = (open and bar) or micro or bar
    bagArrow:SetPoint("LEFT", rightOf, "RIGHT", 2, 0)
    -- right-pointing when collapsed (click to open), left-pointing when open
    local l, r = 0, 0.5
    if open then l, r = 0.5, 1 end
    for _, tex in ipairs({ bagArrow:GetNormalTexture(), bagArrow:GetPushedTexture(), bagArrow:GetHighlightTexture() }) do
        if tex then tex:SetTexCoord(l, r, 0, 1) end
    end
end
ns.ApplyBagBar = ApplyBagBar

local function BuildBagArrow()
    if bagArrow or not BagsBar then return end
    local b = CreateFrame("Button", "IronbarkBagBarToggle", UIParent)
    b:SetSize(16, 32)
    b:SetFrameStrata("MEDIUM")
    local useRaid = not GetFileIDFromPath or GetFileIDFromPath(RAID_ARROW)
    local art = useRaid and RAID_ARROW or "Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Up"
    b:SetNormalTexture(art)
    b:SetPushedTexture(art)
    b:SetHighlightTexture(art, "ADD")
    b:GetHighlightTexture():SetAlpha(0.4)
    b:SetScript("OnClick", function()
        ns.db.bagBarOpen = not ns.db.bagBarOpen
        ApplyBagBar()
    end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(ns.db.bagBarOpen and "Hide bags" or "Show bags")
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", GameTooltip_Hide)
    bagArrow = b
    -- re-apply after Blizzard re-shows the bar (layout changes, Edit Mode)
    BagsBar:HookScript("OnShow", function() C_Timer.After(0, ApplyBagBar) end)
    local emf = EditModeManagerFrame
    if emf then
        emf:HookScript("OnShow", function() C_Timer.After(0, ApplyBagBar) end)
        emf:HookScript("OnHide", function() C_Timer.After(0, ApplyBagBar) end)
    end
end

function ns.RefreshBags()
    BuildBagArrow()
    ApplyBagBar()
    -- pins start with the Hearthstone; sections chosen per item; collapsed sections
    if type(ns.db.bagPins) ~= "table" then ns.db.bagPins = { [HEARTHSTONE] = true } end
    if type(ns.db.bagAssign) ~= "table" then ns.db.bagAssign = {} end
    if type(ns.db.bagCollapsed) ~= "table" then ns.db.bagCollapsed = {} end
    if type(ns.db.bagOrder) ~= "table" then ns.db.bagOrder = {} end -- [section] = { itemID, ... }
    if not ns.db.combinedBags then return end
    -- another bag addon is running: leave the bags to it
    if C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("EllesmereUIBags") then return end
    local r = ns.db.revert
    for _, name in ipairs({ "combinedBags", "expandBagBar" }) do
        if r and r.cvars and r.cvars[name] == nil then r.cvars[name] = GetCVar(name) end
    end
    SetCVar("combinedBags", "1")
    SetCVar("expandBagBar", "0") -- bag bar shows just the backpack
    Build()
    ParkBlizzardBag()
    Prewarm()
    for _, fn in ipairs({ "ToggleAllBags", "OpenAllBags", "CloseAllBags", "ToggleBackpack",
        "OpenBackpack", "CloseBackpack", "ToggleBag", "OpenBag", "CloseBag" }) do
        if _G[fn] and not ns["__hooked" .. fn] then
            ns["__hooked" .. fn] = true
            hooksecurefunc(fn, function() C_Timer.After(0, Sync) end)
        end
    end
    -- some of these don't exist on every client
    for _, event in ipairs({ "BAG_UPDATE_DELAYED", "ITEM_LOCK_CHANGED", "BAG_UPDATE_COOLDOWN",
        "QUEST_ACCEPTED", "UNIT_QUEST_LOG_CHANGED", "PLAYER_MONEY", "PLAYER_REGEN_ENABLED",
        "MERCHANT_SHOW", "MERCHANT_CLOSED", "MODIFIER_STATE_CHANGED", "CURSOR_CHANGED",
        "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "PLAYERBANKSLOTS_CHANGED", "BANK_TABS_CHANGED",
        "BAG_CONTAINER_UPDATE", "PLAYER_EQUIPMENT_CHANGED" }) do
        pcall(ev.RegisterEvent, ev, event)
    end
    RefreshAll() -- an option changed while a window is open
end

ns.OnLogin(ns.RefreshBags)
