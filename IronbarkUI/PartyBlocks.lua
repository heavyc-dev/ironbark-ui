-------------------------------------------------------------------------------
--  Ironbark UI - party blocks (an option; off by default)
--
--  Blizzard's own raid-style party frames in place of the classic ones,
--  dressed in the stock unit-frame look so they read as part of the game
--  rather than blocks from another UI:
--    * a worn-gold rim (the tooltip / frame edge, tinted like the level badge)
--    * the classic unit-frame bar texture instead of the flat raid fill
--    * the name in gold on a dark strip above the health bar, like the target
--      frame's name plate, with the same level badge as the classic frames
--    * Blizzard's thin raid borders and the party box around them hidden
--
--  Every frame is still Blizzard's: clicks, targeting, range fading, debuffs,
--  the dispel highlight and aggro all work as before. This file only changes
--  looks, and moves things (bars, name) out of combat only.
--
--  Switching between classic frames and blocks is an Edit Mode setting of the
--  party frames (same spot, laid out in a row), so it saves the layout and
--  reloads: see ns.SetPartyBlocks in EditMode.lua. /ibui party previews the
--  look without a group.
-------------------------------------------------------------------------------
local _, ns = ...

-- Edit Mode size of each block (slider limits on this client: 72-144 x 36-72)
ns.PARTY_BLOCK = { width = 144, height = 64 }

local INSET  = 4    -- frame edge to the bars: room for the rim
local STRIP  = 13   -- dark strip above the health bar, for the name
local BADGE  = 16   -- level badge
local POWER  = 8    -- power bar height (preview; the game sets the real one)
local BAR    = "Interface\\TargetingFrame\\UI-StatusBar"
local EDGE   = "Interface\\Tooltips\\UI-Tooltip-Border"
local RIM    = { 0.72, 0.6, 0.3 } -- worn gold, as the level badge
local GOLD   = { 1, 0.82, 0 }     -- GameFontNormal's gold
local BACK   = { 0.05, 0.05, 0.05, 0.9 }

ns.PARTY_BLOCK_BADGE = BADGE

local function Members()
    local list = {}
    for i = 1, 5 do
        local f = _G["CompactPartyFrameMember" .. i]
        if f then list[#list + 1] = f end
    end
    return list
end
ns.PartyBlockMembers = Members

function ns.IsPartyBlock(f)
    local name = f and f.GetName and f:GetName()
    return type(name) == "string" and name:find("^CompactPartyFrameMember") ~= nil
end

-- level badge spot: the left end of the name strip (Frames.lua makes the badge)
function ns.PlaceBlockBadge(b, m)
    b:SetSize(BADGE, BADGE)
    b:ClearAllPoints()
    b:SetPoint("CENTER", m, "TOPLEFT", INSET + BADGE / 2 - 1, -(INSET + STRIP / 2))
end

-------------------------------------------------------------------------------
--  Pieces shared by the real frames and the preview
-------------------------------------------------------------------------------
local function Rim(f)
    if f.__ibuiRim then return f.__ibuiRim end
    local r = CreateFrame("Frame", nil, f, BackdropTemplateMixin and "BackdropTemplate" or nil)
    r:SetAllPoints(f)
    r:EnableMouse(false)
    if r.SetBackdrop then
        r:SetBackdrop({ edgeFile = EDGE, edgeSize = 12 })
        r:SetBackdropBorderColor(RIM[1], RIM[2], RIM[3])
    end
    f.__ibuiRim = r
    return r
end

local function StyleBars(health, power)
    if health then health:SetStatusBarTexture(BAR) end
    if power then power:SetStatusBarTexture(BAR) end
end

local function StyleName(fs)
    if not fs then return end
    fs:SetFontObject(GameFontNormalSmall)
    fs:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    fs:SetJustifyH("LEFT")
    fs:SetShadowOffset(1, -1)
end

-------------------------------------------------------------------------------
--  Moving Blizzard's pieces inward. Each piece keeps the game's own anchors;
--  the ones on the frame's edges are pushed in by the rim (and the health bar
--  down by the name strip). Remembered, so a second pass changes nothing until
--  the game lays the frame out again.
-------------------------------------------------------------------------------
local moved = setmetatable({}, { __mode = "k" }) -- [region] = points as we left them

local function Points(r)
    local t = {}
    for i = 1, r:GetNumPoints() do t[i] = { r:GetPoint(i) } end
    return t
end

local function Same(a, b)
    if #a ~= #b then return false end
    for i = 1, #a do
        local p, q = a[i], b[i]
        if p[1] ~= q[1] or p[2] ~= q[2] or p[3] ~= q[3]
            or math.abs((p[4] or 0) - (q[4] or 0)) > 0.01 or math.abs((p[5] or 0) - (q[5] or 0)) > 0.01 then
            return false
        end
    end
    return true
end

local function Inset(r, f, top, side, bottom)
    if not (r and r.GetNumPoints) then return end
    local now = Points(r)
    if moved[r] and Same(moved[r], now) then return end
    local changed
    for _, p in ipairs(now) do
        local point, rel, relPoint, x, y = p[1], p[2], p[3], p[4] or 0, p[5] or 0
        if rel == nil or rel == f then
            p[2] = f
            relPoint = relPoint or point
            p[3] = relPoint
            if relPoint:find("LEFT") then x = x + side elseif relPoint:find("RIGHT") then x = x - side end
            if relPoint:find("TOP") then y = y - top elseif relPoint:find("BOTTOM") then y = y + bottom end
            p[4], p[5] = x, y
            changed = true
        end
    end
    if not changed then return end
    r:ClearAllPoints()
    for _, p in ipairs(now) do r:SetPoint(p[1], p[2], p[3], p[4], p[5]) end
    moved[r] = Points(r)
end

local BORDERS = { "horizTopBorder", "horizBottomBorder", "verticalLeftBorder", "verticalRightBorder" }

-- one member, out of combat
local function Skin(f)
    if not (ns.db.partyBlocks and f and f.healthBar) then return end
    Rim(f):SetFrameLevel(f:GetFrameLevel() + 4)
    for _, k in ipairs(BORDERS) do
        if f[k] then f[k]:SetAlpha(0) end
    end
    StyleBars(f.healthBar, f.powerBar)
    if f.background then
        f.background:SetColorTexture(BACK[1], BACK[2], BACK[3], BACK[4])
        Inset(f.background, f, 2, 2, 2)
    end
    Inset(f.healthBar, f, INSET + STRIP, INSET, INSET)
    Inset(f.powerBar, f, INSET, INSET, INSET)
    Inset(f.statusText, f, INSET + STRIP, INSET, INSET)
    if f.debuffFrames and f.debuffFrames[1] then Inset(f.debuffFrames[1], f, INSET, INSET, INSET) end
    if f.dispelDebuffFrames and f.dispelDebuffFrames[1] then
        Inset(f.dispelDebuffFrames[1], f, INSET + STRIP, INSET, INSET)
    end
    -- the strip: level badge, role icon, name
    local role, name = f.roleIcon, f.name
    if role then
        role:ClearAllPoints()
        role:SetPoint("LEFT", f, "TOPLEFT", INSET + BADGE + 1, -(INSET + STRIP / 2))
    end
    if name then
        StyleName(name)
        name:ClearAllPoints()
        if role then
            name:SetPoint("LEFT", role, "RIGHT", 2, 0)
        else
            name:SetPoint("LEFT", f, "TOPLEFT", INSET + BADGE + 2, -(INSET + STRIP / 2))
        end
        name:SetPoint("RIGHT", f, "TOPRIGHT", -(INSET + 2), -(INSET + STRIP / 2))
    end
end

local function SkinAll()
    if not ns.db.partyBlocks then return end
    if InCombatLockdown() then
        ns.RunOutOfCombat("partyBlocks", SkinAll)
        return
    end
    -- the box Blizzard can draw around the whole party
    local cpf = CompactPartyFrame
    if cpf then
        if cpf.borderFrame then cpf.borderFrame:SetAlpha(0) end
        if cpf.title then cpf.title:SetAlpha(0) end
    end
    for _, f in ipairs(Members()) do pcall(Skin, f) end
    if ns.UpdatePartyLevels then pcall(ns.UpdatePartyLevels) end
    if ns.PlaceHots then ns.PlaceHots() end
end

local queued
local function Queue()
    if queued then return end
    queued = true
    C_Timer.After(0, function()
        queued = nil
        SkinAll()
    end)
end
ns.SkinPartyBlocks = Queue

-------------------------------------------------------------------------------
--  Hooks: the game lays its frames out again on roster / option changes; the
--  name and health text are re-written on every update (allowed in combat:
--  only colors and text change).
-------------------------------------------------------------------------------
local function OnSetup(f)
    if ns.db.partyBlocks and ns.IsPartyBlock(f) then Queue() end
end

local function OnName(f)
    if not (ns.db.partyBlocks and ns.IsPartyBlock(f) and f.name) then return end
    f.name:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
end

local function OnStatusText(f)
    if not (ns.db.partyBlocks and ns.db.compactText and ns.HealthText and ns.IsPartyBlock(f)) then return end
    local fs, unit = f.statusText, f.displayedUnit or f.unit
    if not (fs and fs:IsShown() and unit and UnitExists(unit)) then return end
    if UnitIsDeadOrGhost(unit) or not UnitIsConnected(unit) then return end
    ns.HealthText(fs, unit)
end

ns.OnLogin(function()
    if not ns.db.partyBlocks then return end
    for _, fn in ipairs({ "CompactUnitFrame_SetUpFrame", "DefaultCompactUnitFrameSetup", "CompactUnitFrame_UpdateAll" }) do
        if type(_G[fn]) == "function" then hooksecurefunc(fn, OnSetup) end
    end
    if type(CompactUnitFrame_UpdateName) == "function" then
        hooksecurefunc("CompactUnitFrame_UpdateName", function(f) pcall(OnName, f) end)
    end
    if type(CompactUnitFrame_UpdateStatusText) == "function" then
        hooksecurefunc("CompactUnitFrame_UpdateStatusText", function(f) pcall(OnStatusText, f) end)
    end
    if CompactPartyFrame then CompactPartyFrame:HookScript("OnShow", Queue) end
    local ev = CreateFrame("Frame")
    for _, e in ipairs({ "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED",
        "EDIT_MODE_LAYOUTS_UPDATED" }) do
        pcall(ev.RegisterEvent, ev, e)
    end
    ev:SetScript("OnEvent", Queue)
    Queue()
end)

-------------------------------------------------------------------------------
--  Preview (/ibui party, or the button in Options > Frames): you and four
--  made-up teammates in the new look, where your party sits, for a look
--  without a group. Plain frames, nothing clickable; gone when combat starts.
-------------------------------------------------------------------------------
local SAMPLES = {
    { class = "WARRIOR", level = 60, health = 0.86, power = 0.35 },
    { class = "PRIEST",  level = 60, health = 1.00, power = 0.72, hot = true },
    { class = "MAGE",    level = 59, health = 0.54, power = 0.90, missing = true },
    { class = "ROGUE",   level = 58, health = 0.23, power = 1.00 },
}

local preview

local function PowerColor(token)
    local c = PowerBarColor and PowerBarColor[token]
    if c then return c.r, c.g, c.b end
    return 0, 0, 1
end

local function SampleIcon(parent, spellID)
    local t = parent:CreateTexture(nil, "ARTWORK")
    t:SetSize(16, 16)
    t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local tex = C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(spellID)
    t:SetTexture(tex or 134400)
    return t
end

local function MockBlock(parent, s)
    local w, h = ns.PARTY_BLOCK.width, ns.PARTY_BLOCK.height
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(w, h)
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetPoint("TOPLEFT", 2, -2)
    bg:SetPoint("BOTTOMRIGHT", -2, 2)
    bg:SetColorTexture(BACK[1], BACK[2], BACK[3], BACK[4])

    local hb = CreateFrame("StatusBar", nil, f)
    hb:SetPoint("TOPLEFT", INSET, -(INSET + STRIP))
    hb:SetPoint("BOTTOMRIGHT", -INSET, INSET + POWER)
    local pb = CreateFrame("StatusBar", nil, f)
    pb:SetPoint("TOPLEFT", hb, "BOTTOMLEFT", 0, 0)
    pb:SetPoint("BOTTOMRIGHT", -INSET, INSET)
    StyleBars(hb, pb)
    hb:SetMinMaxValues(0, 1)
    hb:SetValue(s.health)
    pb:SetMinMaxValues(0, 1)
    pb:SetValue(s.power)
    local c = (C_ClassColor and C_ClassColor.GetClassColor(s.class)) or RAID_CLASS_COLORS[s.class]
    if c then hb:SetStatusBarColor(c.r, c.g, c.b) end
    local token = (s.class == "WARRIOR" and "RAGE") or (s.class == "ROGUE" and "ENERGY") or "MANA"
    pb:SetStatusBarColor(PowerColor(token))

    local name = f:CreateFontString(nil, "OVERLAY")
    StyleName(name)
    name:SetPoint("LEFT", f, "TOPLEFT", INSET + BADGE + 2, -(INSET + STRIP / 2))
    name:SetPoint("RIGHT", f, "TOPRIGHT", -(INSET + 2), -(INSET + STRIP / 2))
    name:SetText(s.name or (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[s.class]) or s.class)

    local text = hb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("CENTER", hb, "CENTER", 0, 0)
    local max = s.maxHealth or 4200
    text:SetFormattedText("%s | %d%%", (AbbreviateNumbers or tostring)(math.floor(max * s.health)),
        math.floor(s.health * 100 + 0.5))

    Rim(f):SetFrameLevel(f:GetFrameLevel() + 4)

    -- level badge, as Frames.lua draws it
    local b = CreateFrame("Frame", nil, f)
    b:SetFrameLevel(f:GetFrameLevel() + 8)
    ns.PlaceBlockBadge(b, f)
    local rim = b:CreateTexture(nil, "BORDER")
    rim:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
    rim:SetAllPoints()
    rim:SetVertexColor(RIM[1], RIM[2], RIM[3])
    local dot = b:CreateTexture(nil, "ARTWORK")
    dot:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
    dot:SetPoint("TOPLEFT", 1.5, -1.5)
    dot:SetPoint("BOTTOMRIGHT", -1.5, 1.5)
    dot:SetVertexColor(0.05, 0.05, 0.05, 0.95)
    local lvl = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    lvl:SetPoint("CENTER", 0.5, 0)
    lvl:SetText(s.level)
    local dc = GetQuestDifficultyColor and GetQuestDifficultyColor(s.level)
    if dc then lvl:SetTextColor(dc.r, dc.g, dc.b) end

    -- where your HoTs and the buff reminders go (under the left / right corner)
    if s.hot then
        local t = SampleIcon(f, 774) -- Rejuvenation
        t:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 0, -3)
    end
    if s.missing then
        local t = SampleIcon(f, 1243) -- Power Word: Fortitude
        t:SetPoint("TOPRIGHT", f, "BOTTOMRIGHT", 0, -3)
    end
    return f
end

local function BuildPreview()
    local p = CreateFrame("Frame", "IronbarkUIPartyPreview", UIParent)
    p:SetFrameStrata("MEDIUM")
    p:EnableMouse(false)
    local w = ns.PARTY_BLOCK.width
    local _, myClass = UnitClass("player")
    local list = { {
        class = myClass, level = UnitLevel("player"), health = 1, power = 0.8,
        name = UnitName("player"), maxHealth = UnitHealthMax("player"),
    } }
    for _, s in ipairs(SAMPLES) do list[#list + 1] = s end
    for i, s in ipairs(list) do
        local ok, block = pcall(MockBlock, p, s)
        if ok and block then block:SetPoint("TOPLEFT", p, "TOPLEFT", (i - 1) * w, 0) end
    end
    p:SetSize(#list * w, ns.PARTY_BLOCK.height)
    local label = p:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("BOTTOM", p, "TOP", 0, 6)
    label:SetText("Party frames preview  |cffaaaaaa(/ibui party to close)|r")
    p:RegisterEvent("PLAYER_REGEN_DISABLED")
    p:SetScript("OnEvent", p.Hide)
    return p
end

function ns.TogglePartyPreview()
    if preview and preview:IsShown() then
        preview:Hide()
        return
    end
    if InCombatLockdown() then
        ns.Print("Not in combat, please.")
        return
    end
    preview = preview or BuildPreview()
    -- where the party row sits, at the party frames' scale
    local pf = PartyFrame
    preview:ClearAllPoints()
    if pf and pf:GetTop() then
        preview:SetScale(pf:GetEffectiveScale() / UIParent:GetEffectiveScale())
        preview:SetPoint("TOP", pf, "TOP", 0, 0)
    else
        preview:SetScale(1)
        preview:SetPoint("CENTER", UIParent, "CENTER", 0, -150)
    end
    preview:Show()
    ns.Print(ns.db.partyBlocks and "Party frames preview. /ibui party again to close."
        or "Party frames preview. To use them: Options > Ironbark UI > Frames > Raid-style party frames (or /ibui party on).")
end

-- for /ibui debug
function ns.PartyBlockStats()
    local shown, at = 0, ""
    for _, f in ipairs(Members()) do
        if f:IsShown() then
            shown = shown + 1
            if at == "" and f:GetLeft() then
                at = (" first=%dx%d @%d,%d"):format(f:GetWidth(), f:GetHeight(), f:GetLeft(), f:GetTop())
            end
        end
    end
    return ("partyBlocks: on=%s frames=%d shown=%d cpf=%s%s"):format(tostring(ns.db.partyBlocks),
        #Members(), shown, tostring(CompactPartyFrame and CompactPartyFrame:IsShown()), at)
end
