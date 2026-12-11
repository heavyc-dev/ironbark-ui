-------------------------------------------------------------------------------
--  Runs IronbarkUI/Bags.lua against a tiny fake of the game's API, so layout
--  errors show up without launching the game. Not a test of how it LOOKS.
--
--    python -I tools/test-bags.py        (needs the `lupa` package)
--
--  The runner passes the source of Bags.lua in as BAGS_SOURCE.
-------------------------------------------------------------------------------
local frames = {}

local Frame = {}
Frame.__index = function(_, k)
    local f = rawget(Frame, k)
    if f then return f end
    -- any other widget method: accepted and ignored. Plain fields (btn.icon,
    -- win.Money...) stay nil until the code under test sets them.
    if type(k) == "string" and (k:match("^Set") or k:match("^Clear") or k:match("^Register")
        or k:match("^Enable") or k:match("^Start") or k:match("^Stop") or k:match("^Add")) then
        return function() end
    end
end
function Frame:GetParent() return self.parent end
function Frame:SetParent(p) self.parent = p end
function Frame:IsShown() return self.shown end
function Frame:IsVisible() return self.shown end
function Frame:Show()
    local was = self.shown
    self.shown = true
    if not was and self.scripts.OnShow then self.scripts.OnShow(self) end
end
function Frame:Hide()
    local was = self.shown
    self.shown = false
    if was and self.scripts.OnHide then self.scripts.OnHide(self) end
end
function Frame:SetShown(on) if on then self:Show() else self:Hide() end end
function Frame:SetScript(name, fn) self.scripts[name] = fn end
function Frame:HookScript(name, fn) self.scripts[name] = fn end
function Frame:GetScript(name) return self.scripts[name] end
function Frame:GetFrameLevel() return 1 end
function Frame:GetWidth() return self.w or 0 end
function Frame:GetHeight() return self.h or 0 end
function Frame:SetSize(w, h) self.w, self.h = w, h end
function Frame:GetText() return self.text or "" end
function Frame:SetText(t) self.text = t end
function Frame:SetFormattedText(fmt, ...) self.text = fmt:format(...) end
function Frame:IsMouseOver() return false end
function Frame:IsProtected() return false end
function Frame:IsOwned() return false end
function Frame:GetLeft() return 100 end
function Frame:GetTop() return 500 end
function Frame:StopMovingOrSizing() end
function Frame:SetID(id) self.id = id end
function Frame:GetID() return self.id end
function Frame:GetName() return self.name end
function Frame:CreateFontString() return setmetatable({ scripts = {}, shown = true }, Frame) end
function Frame:CreateTexture() return setmetatable({ scripts = {}, shown = true }, Frame) end
function Frame:GetNormalTexture() return nil end
function Frame:GetPushedTexture() return nil end
function Frame:GetHighlightTexture() return setmetatable({ scripts = {} }, Frame) end

function CreateFrame(kind, name, parent, template)
    local f = setmetatable({ kind = kind, name = name, parent = parent, template = template,
        scripts = {}, shown = template ~= "ContainerFrameItemButtonTemplate" }, Frame)
    frames[#frames + 1] = f
    if name then _G[name] = f end
    return f
end

local function Fire(event, ...)
    for _, f in ipairs(frames) do
        if f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end
    end
end

-- items: [bag][slot] = { id, count, quality, classID, subID }
local BAGS = { [0] = 16, [1] = 12, [2] = 12, [6] = 20, [7] = 10 }
local items = {
    [0] = { [1] = { 6948, 1, 1, 15, 0 }, [2] = { 2589, 20, 1, 7, 5 }, [3] = { 2589, 7, 1, 7, 5 },
            [4] = { 117, 5, 1, 0, 5 }, [5] = { 2210, 1, 1, 4, 6 }, [9] = { 4865, 3, 0, 15, 0 } },
    [1] = { [1] = { 2589, 20, 1, 7, 5 }, [2] = { 25, 1, 1, 2, 7 }, [12] = { 159, 5, 1, 0, 5 } },
    [6] = { [3] = { 2318, 14, 1, 7, 6 }, [4] = { 6256, 1, 1, 2, 20 } },
    [7] = { [10] = { 4865, 2, 0, 15, 0 } },
}
local cursor

Enum = {
    ItemClass = { Consumable = 0, Weapon = 2, Armor = 4, Reagent = 5, Tradegoods = 7, Questitem = 12 },
    ItemQuality = { Poor = 0 },
    BagIndex = { Keyring = -2, CharacterBankTab_1 = 6, CharacterBankTab_2 = 7, CharacterBankTab_3 = 8 },
}
NUM_BAG_SLOTS = 4
C_Container = {
    GetContainerNumSlots = function(bag) return BAGS[bag] or (bag == -2 and 8) or 0 end,
    GetContainerNumFreeSlots = function(bag) return 0, 0 end,
    GetContainerItemInfo = function(bag, slot)
        local it = items[bag] and items[bag][slot]
        if not it then return nil end
        return { itemID = it[1], stackCount = it[2], quality = it[3], iconFileID = 1,
            hyperlink = "|cffffffff|Hitem:" .. it[1] .. "|h[Item " .. it[1] .. "]|h|r", isLocked = it.locked }
    end,
    GetContainerItemQuestInfo = function() return {} end,
    GetContainerItemCooldown = function() return 0, 0, 1 end,
    PickupContainerItem = function(bag, slot)
        local here = items[bag] and items[bag][slot]
        items[bag] = items[bag] or {}
        items[bag][slot] = cursor
        cursor = here
    end,
    UseContainerItem = function(bag, slot) items[bag][slot] = nil end,
}
C_Item = {
    GetItemInfoInstant = function(id)
        for _, bag in pairs(items) do
            for _, it in pairs(bag) do
                if it[1] == id then return id, nil, nil, nil, 1, it[4], it[5] end
            end
        end
        if cursor and cursor[1] == id then return id, nil, nil, nil, 1, cursor[4], cursor[5] end
    end,
    GetItemInfo = function() return "x", nil, 1, 1, 1, nil, nil, 20, nil, 1, 25 end,
    GetDetailedItemLevelInfo = function() return 12 end,
}
local timers = {}
C_Timer = {
    After = function(_, fn) timers[#timers + 1] = fn end,
    NewTicker = function(_, fn)
        local t = { Cancel = function(self) self.dead = true end }
        t.fn = fn
        timers[#timers + 1] = t
        return t
    end,
}
local function RunTimers(rounds)
    for _ = 1, rounds do
        local now = timers
        timers = {}
        for _, t in ipairs(now) do
            if type(t) == "function" then
                t()
            elseif not t.dead then
                t.fn(t)
                if not t.dead then timers[#timers + 1] = t end
            end
        end
    end
end

local alt = false
function IsAltKeyDown() return alt end
function InCombatLockdown() return false end
function GetCursorInfo() if cursor then return "item", cursor[1] end end
function ClearCursor() cursor = nil end
function GetMoney() return 12345 end
function GetMoneyString(n) return tostring(n) end
function UnitClass() return "Druid", "DRUID" end
function GetCVar() return "0" end
function SetCVar() end
function hooksecurefunc() end
function SetItemButtonCount() end
function SetItemButtonDesaturated() end
function SetItemButtonQuality() end
function SetItemButtonTexture() end
function CooldownFrame_Set() end
function GameTooltip_Hide() end
function StaticPopup_Show() end
function OpenAllBags() end
-- equipped bag slots: bag N sits in inventory slot 30 + N
C_Container.ContainerIDToInventoryID = function(bag) return 30 + bag end
function GetInventoryItemTexture(_, inv) return (BAGS[inv - 30] and 1) or nil end
function IsInventoryItemLocked() return false end
function GetInventoryItemQuality() return 1 end
function GetInventoryItemLink() return "|cffffffff|Hitem:4500|h[Traveler's Backpack]|h|r" end
function PickupBagFromSlot() end
function PutItemInBag() end
function CloseAllBags() end
wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
tinsert = table.insert
strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
UIParent = CreateFrame("Frame", "UIParent")
GameTooltip = setmetatable({ scripts = {} }, Frame)
BankFrame = CreateFrame("Frame", "BankFrame")
ContainerFrameCombinedBags = CreateFrame("Frame", "ContainerFrameCombinedBags", UIParent) -- open
UISpecialFrames, StaticPopupDialogs = {}, {}
NORMAL_FONT_COLOR = { GetRGB = function() return 1, 0.82, 0 end }
YES, NO = "Yes", "No"

-------------------------------------------------------------------------------
local printed, login = {}, {}
local ns = {
    db = { combinedBags = true, bankWindow = true, bagItemLevels = true, bagStack = true, bagKeys = true,
        bagView = "bags", bankView = "bags", bagColumns = 10, bagSlotSize = 37, classTheme = true },
    Print = function(msg, ...) printed[#printed + 1] = msg:format(...) end,
    OnLogin = function(fn) login[#login + 1] = fn end,
    RunOutOfCombat = function(_, fn) fn() end,
}
assert((loadstring or load)(BAGS_SOURCE, "Bags.lua"))("IronbarkUI", ns)
for _, fn in ipairs(login) do fn() end

local function Check(label)
    assert(ns.db.bagError == nil, label .. ": " .. tostring(ns.db.bagError))
    for _, line in ipairs(printed) do
        assert(not line:find("error"), label .. ": " .. line)
    end
end
local function Text(f) return f.FreeText.text end

local bags = IronbarkBagFrame
assert(bags, "bag window was not built")
bags:Show()
Check("bag view")
assert(Text(bags) == "9/40", "used/total, got " .. tostring(Text(bags)))

for _, size in ipairs({ 32, 42 }) do
    ns.db.bagSlotSize, ns.db.bagColumns = size, 8
    ns.RefreshBags()
    Check("size " .. size)
end

ns.db.bagView = "sections"
alt = true
ns.RefreshBags()
Check("sections view + Alt overlays")

-- pin, junk and a section collapse survive a refresh
ns.db.bagPins[117] = true
ns.db.bagAssign[25] = "junk"
ns.db.bagCollapsed.gathering = true
ns.RefreshBags()
Check("pins / junk / collapsed")

-- merchant: junk is counted, then sold
Fire("MERCHANT_SHOW")
Check("merchant")
assert(bags.SellJunk.shown and bags.SellJunk.count == 2, "sell junk count " .. tostring(bags.SellJunk.count))
bags.SellJunk.scripts.OnClick(bags.SellJunk)
RunTimers(6)
assert(items[0][9] == nil and items[1][2] == nil, "junk was not sold")
Fire("MERCHANT_CLOSED")

-- drag an item onto another in sections view
C_Container.PickupContainerItem(0, 4)
items[0][4] = cursor; items[0][4].locked = true -- picked up: still in its slot, locked
Fire("CURSOR_CHANGED")
local dropped
for _, f in ipairs(frames) do
    if f.scripts.OnReceiveDrag and f.itemID == 159 and f.shown then
        f.scripts.OnReceiveDrag(f)
        dropped = true
        break
    end
end
items[0][4].locked = nil
assert(dropped, "no drop target appeared while carrying an item")
Check("drag to rearrange")

-- the broom: bags end up in section order, and the drag order is forgotten
ns.SortBags()
RunTimers(120)
assert(next(ns.db.bagOrder) == nil, "the broom kept the dragged order")
assert(items[0][1] and ns.db.bagPins[items[0][1][1]], "pinned items are not first after sorting")
Check("sort")

-- equipped bags row: shown, hover fades the rest, right-click empties a bag
ns.db.bagSlotsShown = true
ns.RefreshBags()
Check("bag slots row")
local slotButtons = {}
for _, f in ipairs(frames) do
    if f.kind == "ItemButton" and not f.template and f.shown then slotButtons[#slotButtons + 1] = f end
end
assert(#slotButtons == 4, "bag slot buttons shown: " .. #slotButtons)
slotButtons[1].scripts.OnEnter(slotButtons[1])
slotButtons[1].scripts.OnLeave(slotButtons[1])
local function Count(bag)
    local n = 0
    for _ in pairs(items[bag] or {}) do n = n + 1 end
    return n
end
assert(Count(1) > 0, "test needs items in bag 1")
cursor = nil -- the drag test above leaves an item on the cursor
local before = Count(0) + Count(1) + Count(2)
slotButtons[1].scripts.OnClick(slotButtons[1], "RightButton") -- no menus here: empties at once
RunTimers(60)
assert(Count(1) == 0, "bag 1 still has " .. Count(1) .. " items")
assert(Count(0) + Count(2) == before, "items were lost while emptying")
Check("empty a bag")

-- bank
Fire("BANKFRAME_OPENED")
RunTimers(3)
local bank = IronbarkBankFrame
assert(bank and bank.shown, "bank window did not open")
Check("bank, bag view")
assert(Text(bank) == "3/30", "bank used/total, got " .. tostring(Text(bank)))
ns.db.bankView = "sections"
ns.RefreshBags()
Check("bank, sections view")
Fire("BANKFRAME_CLOSED")
assert(not bank.shown, "bank window stayed open")

-- controller mode: Blizzard's bag comes back (the gamepad steps through it), ours steps aside
local blizzBag = ContainerFrameCombinedBags
assert(blizzBag.parent ~= UIParent, "Blizzard's bag was not parked")
ns.ControllerMode = function() return true end
ns.ApplyBagMode()
assert(blizzBag.parent == UIParent, "Blizzard's bag did not come back in controller mode")
assert(not bags.shown, "our bag window stayed up in controller mode")
ns.ControllerMode = function() return false end
ns.ApplyBagMode()
assert(blizzBag.parent ~= UIParent, "Blizzard's bag was not parked again")
assert(bags.shown, "our bag window did not come back with the keyboard")
Check("controller mode")

bags:Hide()
print("bags: all checks passed (" .. #frames .. " frames made)")
