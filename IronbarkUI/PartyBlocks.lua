-------------------------------------------------------------------------------
--  Ironbark UI - party blocks (an option; off by default)
--
--  Blizzard's own raid-style party frames in place of the classic ones,
--  drawn the way your own and the target frame draw their bars, so they read
--  as part of the game rather than blocks from another UI:
--    * the same size: as wide as your health bar, with a name plate, health
--      bar and power bar as tall as yours (measured from the live frame)
--    * the same bar texture, each piece in its own thin bronze outline with
--      rounded corners, the name in gold on its plate
--    * a round class icon (the game's own class circles) at the plate's left
--      end, the level at its right end, colored by difficulty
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

local OUTLINE = 12  -- outline weight (tooltip edge size): heavier, like your own frame's
local EDGE   = 3    -- frame edge to the bars: room for their rounded outline
local SEAM   = 5    -- plate to health to power: their outlines just meet
local BAR    = "Interface\\TargetingFrame\\UI-StatusBar"
local BRONZE = { 0.62, 0.5, 0.3 }        -- the edge of your own frame's bars
local DARK   = { 0.06, 0.05, 0.03, 0.95 }
local PLATE  = { 0.42, 0.34, 0.22 }       -- the name plate, tinted bar texture
local GOLD   = { 1, 0.82, 0 }             -- GameFontNormal's gold
local CLASS_CIRCLES = "Interface\\TargetingFrame\\UI-Classes-Circles"
local LEVEL_W = 18                         -- room for the level at the plate's right end

-- Edit Mode slider limits for raid-style party frames on this client
local MIN_W, MAX_W, MIN_H, MAX_H = 72, 144, 36, 72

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

-------------------------------------------------------------------------------
--  Size: your own frame's bars, in UI units (the blocks sit at frame size
--  100%, so a UI unit is a block unit). Falls back to the plain numbers.
-------------------------------------------------------------------------------
local function Even(v, lo, hi)
    v = math.floor(v / 2 + 0.5) * 2
    return math.max(lo, math.min(hi, v))
end

function ns.PartyBlockSize()
    local w, health, power = 140, 14, 10
    local p = PlayerFrame
    local hb, mb = p and p.healthbar, p and p.manabar
    local ui = UIParent:GetEffectiveScale()
    if hb and (hb:GetWidth() or 0) > 0 then
        local k = hb:GetEffectiveScale() / ui
        w, health = hb:GetWidth() * k, hb:GetHeight() * k
        if mb and (mb:GetHeight() or 0) > 0 then power = mb:GetHeight() * mb:GetEffectiveScale() / ui end
    end
    -- plate as tall as the health bar, as on your own frame
    local h = 2 * EDGE + 2 * SEAM + health * 2 + power
    return Even(w + 2 * EDGE, MIN_W, MAX_W), Even(h, MIN_H, MAX_H)
end

-- where everything goes inside a block of this height
local function Metrics(h)
    local inner = h - 2 * EDGE - 2 * SEAM
    local power = math.max(4, math.floor(inner * 0.26 + 0.5))
    local plate = math.floor((inner - power) / 2 + 0.5)
    return { plate = plate, health = inner - power - plate, power = power }
end

local function BadgeSize(m) return m.plate + 4 end

local function FrameMetrics(f)
    return Metrics(f:GetHeight() > 0 and f:GetHeight() or select(2, ns.PartyBlockSize()))
end

-- the level: plain text at the right end of the name plate (Frames.lua makes
-- it and colors it by difficulty)
function ns.PlaceBlockLevel(b, f)
    local m = FrameMetrics(f)
    b:SetSize(LEVEL_W, m.plate)
    b:ClearAllPoints()
    b:SetPoint("RIGHT", f, "TOPRIGHT", -(EDGE + 1), -(EDGE + m.plate / 2))
    b.text:ClearAllPoints()
    b.text:SetPoint("RIGHT", b, "RIGHT", 0, 0)
    b.text:SetJustifyH("RIGHT")
end

-- the class icon: a round class crest at the left end of the plate, where
-- the classic frames have their portrait
local function ClassIcon(f)
    local c = f.__ibuiClass
    if c then return c end
    c = CreateFrame("Frame", nil, f)
    c:SetFrameLevel(f:GetFrameLevel() + 8)
    c:EnableMouse(false)
    c.tex = c:CreateTexture(nil, "ARTWORK")
    c.tex:SetAllPoints()
    c.tex:SetTexture(CLASS_CIRCLES)
    f.__ibuiClass = c
    return c
end

local function ShowClass(c, class)
    local tc = class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
    if tc then
        c.tex:SetTexCoord(tc[1], tc[2], tc[3], tc[4])
        c:Show()
    else
        c:Hide()
    end
end

local function PlaceClass(c, f)
    local m = FrameMetrics(f)
    local s = BadgeSize(m)
    c:SetSize(s, s)
    c:ClearAllPoints()
    c:SetPoint("CENTER", f, "TOPLEFT", EDGE + s / 2 - 1, -(EDGE + m.plate / 2))
end

-- Frames.lua calls this with the levels (roster changes, in combat too)
function ns.UpdateBlockClass(f)
    local c = ClassIcon(f)
    local unit = f.displayedUnit or f.unit
    local class
    if unit and UnitExists(unit) then
        local ok, _, token = pcall(UnitClass, unit)
        if ok then class = token end
    end
    ShowClass(c, class)
end

-------------------------------------------------------------------------------
--  Drawing, shared by the real frames and the preview: a dark fill, a bronze
--  outline, the name plate. All on the frame itself, under its bars.
-------------------------------------------------------------------------------
-- A rounded bronze outline around one piece (plate, health or power), like
-- the edge around each of your own frame's bars: the tooltip edge drawn thin,
-- over the piece so its square corners sit under the curve.
local ROUND = "Interface\\Tooltips\\UI-Tooltip-Border"
local OUT = EDGE -- outline reaches this far past the piece

local function Outline(f, d, key, piece)
    local o = d[key]
    if not o then
        o = CreateFrame("Frame", nil, f, BackdropTemplateMixin and "BackdropTemplate" or nil)
        o:EnableMouse(false)
        if o.SetBackdrop then
            o:SetBackdrop({ edgeFile = ROUND, edgeSize = OUTLINE })
            o:SetBackdropBorderColor(BRONZE[1], BRONZE[2], BRONZE[3])
        end
        d[key] = o
    end
    o:SetFrameLevel(f:GetFrameLevel() + 6) -- over the bars, under the icons and level
    o:ClearAllPoints()
    o:SetPoint("TOPLEFT", piece, "TOPLEFT", -OUT, OUT)
    o:SetPoint("BOTTOMRIGHT", piece, "BOTTOMRIGHT", OUT, -OUT)
    return o
end

local function Decorate(f, m)
    local d = f.__ibuiDeco
    if not d then
        d = {}
        -- dark behind the pieces only, so nothing square shows past the
        -- rounded corners
        d.fill = f:CreateTexture(nil, "BACKGROUND", nil, -7)
        d.fill:SetPoint("TOPLEFT", f, "TOPLEFT", EDGE, -EDGE)
        d.fill:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -EDGE, EDGE)
        d.fill:SetColorTexture(DARK[1], DARK[2], DARK[3], DARK[4])
        d.plate = f:CreateTexture(nil, "BORDER", nil, 1)
        d.plate:SetTexture(BAR)
        d.plate:SetVertexColor(PLATE[1], PLATE[2], PLATE[3])
        f.__ibuiDeco = d
    end
    d.plate:ClearAllPoints()
    d.plate:SetPoint("TOPLEFT", f, "TOPLEFT", EDGE, -EDGE)
    d.plate:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", -EDGE, -(EDGE + m.plate))
    Outline(f, d, "plateEdge", d.plate)
    return d
end

local function PlaceBars(f, health, power, m)
    local d = f.__ibuiDeco
    health:ClearAllPoints()
    health:SetPoint("TOPLEFT", f, "TOPLEFT", EDGE, -(EDGE + m.plate + SEAM))
    health:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -EDGE, EDGE + m.power + SEAM)
    health:SetStatusBarTexture(BAR)
    if d then Outline(f, d, "healthEdge", health) end
    if power then
        power:ClearAllPoints()
        power:SetPoint("TOPLEFT", f, "BOTTOMLEFT", EDGE, EDGE + m.power)
        power:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -EDGE, EDGE)
        power:SetStatusBarTexture(BAR)
        if d then
            Outline(f, d, "powerEdge", power)
            -- no power bar shown (the game hides it for some): no outline either
            d.powerEdge:SetShown(power:IsShown())
        end
    end
end

local function StyleName(fs, f, after, m)
    fs:SetFontObject(GameFontNormalSmall)
    fs:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    fs:SetJustifyH("LEFT")
    fs:SetShadowOffset(1, -1)
    fs:ClearAllPoints()
    local y = -(EDGE + m.plate / 2)
    if after then
        fs:SetPoint("LEFT", after, "RIGHT", 2, 0)
    else
        fs:SetPoint("LEFT", f, "TOPLEFT", EDGE + BadgeSize(m) + 1, y)
    end
    fs:SetPoint("RIGHT", f, "TOPRIGHT", -(EDGE + 2 + LEVEL_W), y)
end

-------------------------------------------------------------------------------
--  The real frames, out of combat
-------------------------------------------------------------------------------
local HIDE = { "horizTopBorder", "horizBottomBorder", "verticalLeftBorder", "verticalRightBorder",
    "horizDivider", "background" }

local function Skin(f)
    if not (ns.db.partyBlocks and f and f.healthBar) then return end
    local h = f:GetHeight()
    if not h or h <= 0 then return end
    local m = Metrics(h)
    for _, k in ipairs(HIDE) do
        if f[k] then f[k]:SetAlpha(0) end
    end
    Decorate(f, m)
    PlaceBars(f, f.healthBar, f.powerBar, m)
    -- the plate: class icon, role icon, name, level
    PlaceClass(ClassIcon(f), f)
    local role = f.roleIcon
    if role then
        role:ClearAllPoints()
        role:SetPoint("LEFT", f, "TOPLEFT", EDGE + BadgeSize(m) + 1, -(EDGE + m.plate / 2))
        if role:GetHeight() > m.plate then role:SetSize(m.plate, m.plate) end
    end
    if f.name then StyleName(f.name, f, role, m) end
    -- health text in the middle of the bar, in the unit frames' bar font
    local st = f.statusText
    if st then
        st:ClearAllPoints()
        st:SetPoint("CENTER", f.healthBar, "CENTER", 0, 0)
        if TextStatusBarText then st:SetFontObject(TextStatusBarText) end
    end
    -- the game's aura icons: inside the health bar's corners
    local hb = f.healthBar
    if f.debuffFrames and f.debuffFrames[1] then
        f.debuffFrames[1]:ClearAllPoints()
        f.debuffFrames[1]:SetPoint("BOTTOMLEFT", hb, "BOTTOMLEFT", 1, 1)
    end
    if f.buffFrames and f.buffFrames[1] then
        f.buffFrames[1]:ClearAllPoints()
        f.buffFrames[1]:SetPoint("BOTTOMRIGHT", hb, "BOTTOMRIGHT", -1, 1)
    end
    if f.dispelDebuffFrames and f.dispelDebuffFrames[1] then
        f.dispelDebuffFrames[1]:ClearAllPoints()
        f.dispelDebuffFrames[1]:SetPoint("TOPRIGHT", hb, "TOPRIGHT", -1, -1)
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
    UpdateAllPower()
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

-------------------------------------------------------------------------------
--  Power numbers (mana / rage / energy) on each block's power bar, as on your
--  own frame: "961 | 100%" (or just the value with compact text off), always
--  with "Always show numbers" on, else in combat and on mouseover. Our own
--  text on the game's bar; only text changes, so it updates in combat too.
-------------------------------------------------------------------------------
local Abbrev = AbbreviateNumbers or tostring

local function PowerString(f)
    local fs = f.__ibuiPower
    if fs then return fs end
    local bar = f.powerBar
    if not bar then return nil end
    fs = bar:CreateFontString(nil, "OVERLAY", TextStatusBarText and "TextStatusBarText" or "GameFontHighlightSmall")
    fs:SetPoint("CENTER", bar, "CENTER", 0, 0)
    f.__ibuiPower = fs
    if not f.__ibuiHover then
        f.__ibuiHover = true
        f:HookScript("OnEnter", function(self) pcall(ns.UpdateBlockPower, self) end)
        f:HookScript("OnLeave", function(self) pcall(ns.UpdateBlockPower, self) end)
    end
    return fs
end

function ns.UpdateBlockPower(f)
    if not ns.db.partyBlocks then return end
    local fs = PowerString(f)
    if not fs then return end
    local unit = f.displayedUnit or f.unit
    local show = unit and UnitExists(unit) and UnitIsConnected(unit) and not UnitIsDeadOrGhost(unit)
        and f.powerBar:IsShown()
        and (ns.db.alwaysText or InCombatLockdown() or f:IsMouseOver())
    if not show then
        fs:Hide()
        return
    end
    if ns.db.compactText and ns.PowerText then
        ns.PowerText(fs, unit)
    else
        fs:SetFormattedText("%s", Abbrev(UnitPower(unit, UnitPowerType(unit))))
    end
    fs:Show()
end

local function UpdateAllPower()
    for _, f in ipairs(Members()) do pcall(ns.UpdateBlockPower, f) end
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
    -- power numbers: straight away, by unit (no queue: they change often)
    local pev = CreateFrame("Frame")
    for _, e in ipairs({ "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER", "UNIT_CONNECTION",
        "UNIT_HEALTH", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "GROUP_ROSTER_UPDATE" }) do
        pcall(pev.RegisterEvent, pev, e)
    end
    pev:SetScript("OnEvent", function(_, event, unit)
        if not (event:find("^UNIT_") and unit) then
            C_Timer.After(0, UpdateAllPower) -- combat state / roster: every block
            return
        end
        if event == "UNIT_HEALTH" and not UnitIsDeadOrGhost(unit) then return end -- only deaths matter here
        for _, f in ipairs(Members()) do
            local u = f.displayedUnit or f.unit
            if u and (u == unit or UnitIsUnit(u, unit)) then pcall(ns.UpdateBlockPower, f) end
        end
    end)
    Queue()
    -- blocks saved at another size (an older version, or your own frame
    -- changed size since): say how to match them again
    C_Timer.After(3, function()
        local f = Members()[1]
        if not (f and (f:GetWidth() or 0) > 0) then return end
        local w, h = ns.PartyBlockSize()
        local k = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
        if math.abs(f:GetWidth() * k - w) > 3 or math.abs(f:GetHeight() * k - h) > 3 then
            ns.Print("Party frames are %dx%d; your own frame suits %dx%d. /ibui party on resizes them (reloads).",
                math.floor(f:GetWidth() * k + 0.5), math.floor(f:GetHeight() * k + 0.5), w, h)
        end
    end)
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

local preview, previewKey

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

local function MockBlock(parent, s, w, h)
    local m = Metrics(h)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(w, h)
    Decorate(f, m)
    local hb = CreateFrame("StatusBar", nil, f)
    local pb = CreateFrame("StatusBar", nil, f)
    PlaceBars(f, hb, pb, m)
    hb:SetMinMaxValues(0, 1)
    hb:SetValue(s.health)
    pb:SetMinMaxValues(0, 1)
    pb:SetValue(s.power)
    local c = (C_ClassColor and C_ClassColor.GetClassColor(s.class)) or RAID_CLASS_COLORS[s.class]
    if c then hb:SetStatusBarColor(c.r, c.g, c.b) end
    local token = (s.class == "WARRIOR" and "RAGE") or (s.class == "ROGUE" and "ENERGY") or "MANA"
    pb:SetStatusBarColor(PowerColor(token))

    local name = f:CreateFontString(nil, "OVERLAY")
    StyleName(name, f, nil, m)
    name:SetText(s.name or (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[s.class]) or s.class)

    local text = hb:CreateFontString(nil, "OVERLAY", TextStatusBarText and "TextStatusBarText" or "GameFontHighlightSmall")
    text:SetPoint("CENTER", hb, "CENTER", 0, 0)
    local max = s.maxHealth or 4200
    text:SetFormattedText("%s | %d%%", (AbbreviateNumbers or tostring)(math.floor(max * s.health)),
        math.floor(s.health * 100 + 0.5))
    local ptext = pb:CreateFontString(nil, "OVERLAY", TextStatusBarText and "TextStatusBarText" or "GameFontHighlightSmall")
    ptext:SetPoint("CENTER", pb, "CENTER", 0, 0)
    local pmax = (s.class == "WARRIOR" or s.class == "ROGUE") and 100 or 3800
    ptext:SetFormattedText("%s | %d%%", (AbbreviateNumbers or tostring)(math.floor(pmax * s.power)),
        math.floor(s.power * 100 + 0.5))

    -- class icon and level, as on the real blocks
    local c = ClassIcon(f)
    PlaceClass(c, f)
    ShowClass(c, s.class)
    local b = CreateFrame("Frame", nil, f)
    b:SetFrameLevel(f:GetFrameLevel() + 8)
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    ns.PlaceBlockLevel(b, f)
    b.text:SetText(s.level)
    local dc = GetQuestDifficultyColor and GetQuestDifficultyColor(s.level)
    if dc then b.text:SetTextColor(dc.r, dc.g, dc.b) end

    -- where your HoTs and the buff reminders go (under the left / right corner)
    if s.hot then
        SampleIcon(f, 774):SetPoint("TOPLEFT", f, "BOTTOMLEFT", 0, -3) -- Rejuvenation
    end
    if s.missing then
        SampleIcon(f, 1243):SetPoint("TOPRIGHT", f, "BOTTOMRIGHT", 0, -3) -- Power Word: Fortitude
    end
    return f
end

local function BuildPreview(w, h)
    local p = CreateFrame("Frame", nil, UIParent)
    p:SetFrameStrata("MEDIUM")
    p:EnableMouse(false)
    local _, myClass = UnitClass("player")
    local list = { {
        class = myClass, level = UnitLevel("player"), health = 1, power = 0.8,
        name = UnitName("player"), maxHealth = UnitHealthMax("player"),
    } }
    for _, s in ipairs(SAMPLES) do list[#list + 1] = s end
    for i, s in ipairs(list) do
        local ok, block = pcall(MockBlock, p, s, w, h)
        if ok and block then block:SetPoint("TOPLEFT", p, "TOPLEFT", (i - 1) * w, 0) end
    end
    p:SetSize(#list * w, h)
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
    local w, h = ns.PartyBlockSize()
    local key = w .. "x" .. h
    if not preview or previewKey ~= key then
        preview, previewKey = BuildPreview(w, h), key
    end
    -- where the party row sits; UI units, as the blocks at frame size 100%
    local pf = PartyFrame
    preview:ClearAllPoints()
    if pf and pf:GetTop() then
        local point, rel, relPoint, x, y = pf:GetPoint(1)
        local k = pf:GetEffectiveScale() / UIParent:GetEffectiveScale()
        if point == "TOP" and rel then
            preview:SetPoint("TOP", rel, relPoint, (x or 0) * k, (y or 0) * k)
        else
            preview:SetPoint("TOP", pf, "TOP", 0, 0)
        end
    else
        preview:SetPoint("CENTER", UIParent, "CENTER", 0, -150)
    end
    preview:Show()
    ns.Print(ns.db.partyBlocks and "Party frames preview (%dx%d each). /ibui party again to close."
        or "Party frames preview (%dx%d each). To use them: Options > Ironbark UI > Frames > Raid-style party frames (or /ibui party on).",
        w, h)
end

-- for /ibui debug
function ns.PartyBlockStats()
    local shown, at = 0, ""
    for _, f in ipairs(Members()) do
        if f:IsShown() then
            shown = shown + 1
            if at == "" and f:GetLeft() then
                at = (" first=%dx%d scale=%.2f @%d,%d"):format(math.floor(f:GetWidth() + 0.5),
                    math.floor(f:GetHeight() + 0.5), f:GetEffectiveScale() / UIParent:GetEffectiveScale(),
                    math.floor(f:GetLeft()), math.floor(f:GetTop()))
            end
        end
    end
    local w, h = ns.PartyBlockSize()
    return ("partyBlocks: on=%s want=%dx%d frames=%d shown=%d cpf=%s%s"):format(tostring(ns.db.partyBlocks),
        w, h, #Members(), shown, tostring(CompactPartyFrame and CompactPartyFrame:IsShown()), at)
end
