-------------------------------------------------------------------------------
--  Ironbark UI - blocks: party and raid frames in the native look
--
--  Blizzard's own raid-style frames, drawn the way your own and the target
--  frame draw their bars, so they read as part of the game rather than blocks
--  from another UI:
--    * party (an option; off by default): as wide as your health bar, with a
--      name plate, health bar and power bar as tall as yours (measured from
--      the live frame, times the party size slider); a round class icon at the
--      plate's left end, the level at its right, power numbers on the bar
--    * or party as circles (Options > Frames > Party frame shape): the class
--      icon in a ring of health and power, drawn by PartyRings.lua
--    * raid (on by default): the same bars and outlines, smaller - no plate,
--      the name stays inside the health bar
--    * every piece in its own rounded bronze outline, on a dark fill
--    * threat: the outline takes the game's threat colors (yellow, orange,
--      red = has aggro); when combat hides threat from addons, Blizzard's own
--      aggro glow is left to show it instead
--    * dispel: a debuff you can remove colors the outline by its type (magic
--      blue, curse purple, poison green, disease brown), over threat; white
--      when the game hides which type it is
--
--  Every frame is still Blizzard's: clicks, targeting, range fading, debuffs,
--  the dispel highlight all work as before. This file only changes looks,
--  and moves things (bars, name) out of combat only.
--
--  Party: switching between classic frames and blocks is an Edit Mode setting
--  (same spot, laid out in a row), so it saves the layout and reloads: see
--  ns.SetPartyBlocks in EditMode.lua. /ibui demo shows every look without a
--  group (SmallFrames.lua adds the target of target, focus and pet samples).
-------------------------------------------------------------------------------
local _, ns = ...

local isSecret = issecretvalue or function() return false end

local BAR    = "Interface\\TargetingFrame\\UI-StatusBar"
local ROUND  = "Interface\\Tooltips\\UI-Tooltip-Border"
local BRONZE = { 0.62, 0.5, 0.3 }        -- the edge of your own frame's bars
local DARK   = { 0.06, 0.05, 0.03, 0.95 }
local PLATE  = { 0.42, 0.34, 0.22 }       -- the name plate, tinted bar texture
local GOLD   = { 1, 0.82, 0 }             -- GameFontNormal's gold
local CLASS_CIRCLES = "Interface\\TargetingFrame\\UI-Classes-Circles"
local LEVEL_W = 18                         -- room for the level at the plate's right end

-- edge: frame edge to the bars (room for the outline); seam: between pieces,
-- so their outlines just meet; outline: its weight (tooltip edge size)
local PARTY = { edge = 3, seam = 5, outline = 12, plate = true, powerShare = 0.26 }
local RAID  = { edge = 2, seam = 3, outline = 8, plate = false, powerShare = 0.2 }
local TOT   = { edge = 2, seam = 3, outline = 8, plate = true, powerShare = 0.26 }

-- Edit Mode slider limits for raid-style party frames on this client
local MIN_W, MAX_W, MIN_H, MAX_H = 72, 144, 36, 72

-------------------------------------------------------------------------------
--  Which frames
-------------------------------------------------------------------------------
local function PartyMembers()
    local list = {}
    for i = 1, 5 do
        local f = _G["CompactPartyFrameMember" .. i]
        if f then list[#list + 1] = f end
    end
    return list
end
ns.PartyBlockMembers = PartyMembers

local function RaidMembers()
    local list = {}
    for i = 1, 40 do
        local f = _G["CompactRaidFrame" .. i]
        if f then list[#list + 1] = f end
    end
    for g = 1, 8 do
        for m = 1, 5 do
            local f = _G["CompactRaidGroup" .. g .. "Member" .. m]
            if f then list[#list + 1] = f end
        end
    end
    return list
end

local function NameOf(f)
    local name = f and f.GetName and f:GetName()
    return type(name) == "string" and name or ""
end

function ns.IsPartyBlock(f)
    return NameOf(f):find("^CompactPartyFrameMember") ~= nil
end

local function IsRaidBlock(f)
    local n = NameOf(f)
    return n:find("^CompactRaidFrame%d") ~= nil or n:find("^CompactRaidGroup%d+Member") ~= nil
end
ns.RaidBlockMembers = RaidMembers
-- a raid frame drawn in our look (Buffs.lua puts its icons inside it)
function ns.IsRaidBlock(f) return ns.db.raidBlocks and IsRaidBlock(f) end

-- the style a frame gets, or nil when it stays Blizzard's
local function StyleOf(f)
    if ns.db.partyBlocks and ns.IsPartyBlock(f) then return PARTY end
    if ns.db.raidBlocks and IsRaidBlock(f) then return RAID end
end

-------------------------------------------------------------------------------
--  Size: your own frame's bars, in UI units (the blocks sit at frame size
--  100%, so a UI unit is a block unit), times the party size slider.
-------------------------------------------------------------------------------
local function Even(v, lo, hi)
    v = math.floor(v / 2 + 0.5) * 2
    return math.max(lo, math.min(hi, v))
end

function ns.PartyBlockSize()
    -- circles: their own size (PartyRings.lua)
    if ns.PartyShape and ns.PartyShape() ~= "blocks" then
        local w, h = ns.PartyRingSize()
        return w, h
    end
    local w, health, power = 140, 14, 10
    local p = PlayerFrame
    local hb, mb = p and p.healthbar, p and p.manabar
    local ui = UIParent:GetEffectiveScale()
    if hb and (hb:GetWidth() or 0) > 0 then
        local k = hb:GetEffectiveScale() / ui
        w, health = hb:GetWidth() * k, hb:GetHeight() * k
        if mb and (mb:GetHeight() or 0) > 0 then power = mb:GetHeight() * mb:GetEffectiveScale() / ui end
    end
    local s = tonumber(ns.db.partyBlockScale) or 1
    w, health, power = w * s, health * s, power * s
    -- plate as tall as the health bar, as on your own frame
    local h = 2 * PARTY.edge + 2 * PARTY.seam + health * 2 + power
    return Even(w + 2 * PARTY.edge, MIN_W, MAX_W), Even(h, MIN_H, MAX_H)
end

-- where everything goes inside a block of this height
local function Metrics(h, st)
    st = st or PARTY
    local seams = st.plate and 2 or 1
    local inner = h - 2 * st.edge - seams * st.seam
    local power = math.max(3, math.floor(inner * st.powerShare + 0.5))
    local plate = st.plate and math.floor((inner - power) / 2 + 0.5) or 0
    return { st = st, edge = st.edge, seam = st.seam, plate = plate, health = inner - power - plate, power = power }
end

local function BadgeSize(m) return m.plate + 4 end

local function FrameMetrics(f, st)
    return Metrics(f:GetHeight() > 0 and f:GetHeight() or select(2, ns.PartyBlockSize()), st)
end

-------------------------------------------------------------------------------
--  Drawing, shared by the real frames, the target of target and the demo
-------------------------------------------------------------------------------
-- A rounded bronze outline around one piece (plate, health or power), like
-- the edge around each of your own frame's bars: the tooltip edge, over the
-- piece so its square corners sit under the curve.
local function Outline(f, d, key, piece, m)
    local o = d[key]
    if not o then
        o = CreateFrame("Frame", nil, f, BackdropTemplateMixin and "BackdropTemplate" or nil)
        o:EnableMouse(false)
        d[key] = o
    end
    if o.SetBackdrop and o.__weight ~= m.st.outline then
        o.__weight = m.st.outline
        o:SetBackdrop({ edgeFile = ROUND, edgeSize = m.st.outline })
        local c = d.color or BRONZE
        o:SetBackdropBorderColor(c[1], c[2], c[3])
    end
    o:SetFrameLevel(f:GetFrameLevel() + 6) -- over the bars, under the icons and level
    o:ClearAllPoints()
    o:SetPoint("TOPLEFT", piece, "TOPLEFT", -m.edge, m.edge)
    o:SetPoint("BOTTOMRIGHT", piece, "BOTTOMRIGHT", m.edge, -m.edge)
    o:Show()
    return o
end

-- every outline of a block in one color (threat), or bronze
local function SetEdgeColor(f, r, g, b)
    if f.__ibuiRing then f.__ibuiRing:SetRimColor(r, g, b) end -- a circle: its rim
    local d = f.__ibuiDeco
    if not d then return end
    if r then d.color = { r, g, b } else d.color = nil end
    local c = d.color or BRONZE
    for _, k in ipairs({ "plateEdge", "healthEdge", "powerEdge" }) do
        local o = d[k]
        if o and o.SetBackdropBorderColor then o:SetBackdropBorderColor(c[1], c[2], c[3]) end
    end
end

local function Decorate(f, m)
    local d = f.__ibuiDeco
    if not d then
        d = {}
        -- dark behind the pieces only, so nothing square shows past the
        -- rounded corners
        d.fill = f:CreateTexture(nil, "BACKGROUND", nil, -7)
        d.fill:SetColorTexture(DARK[1], DARK[2], DARK[3], DARK[4])
        d.plate = f:CreateTexture(nil, "BORDER", nil, 1)
        d.plate:SetTexture(BAR)
        d.plate:SetVertexColor(PLATE[1], PLATE[2], PLATE[3])
        f.__ibuiDeco = d
    end
    d.fill:ClearAllPoints()
    d.fill:SetPoint("TOPLEFT", f, "TOPLEFT", m.edge, -m.edge)
    d.fill:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -m.edge, m.edge)
    if m.plate > 0 then
        d.plate:ClearAllPoints()
        d.plate:SetPoint("TOPLEFT", f, "TOPLEFT", m.edge, -m.edge)
        d.plate:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", -m.edge, -(m.edge + m.plate))
        d.plate:Show()
        Outline(f, d, "plateEdge", d.plate, m)
    else
        d.plate:Hide()
        if d.plateEdge then d.plateEdge:Hide() end
    end
    return d
end

local function PlaceBars(f, health, power, m)
    local d = f.__ibuiDeco
    local top = m.edge + (m.plate > 0 and m.plate + m.seam or 0)
    health:ClearAllPoints()
    health:SetPoint("TOPLEFT", f, "TOPLEFT", m.edge, -top)
    health:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -m.edge, m.edge + m.power + m.seam)
    health:SetStatusBarTexture(BAR)
    if d then Outline(f, d, "healthEdge", health, m) end
    if power then
        power:ClearAllPoints()
        power:SetPoint("TOPLEFT", f, "BOTTOMLEFT", m.edge, m.edge + m.power)
        power:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -m.edge, m.edge)
        power:SetStatusBarTexture(BAR)
        if d then
            Outline(f, d, "powerEdge", power, m)
            -- no power bar shown (the game hides it for some): no outline either
            d.powerEdge:SetShown(power:IsShown())
        end
    end
end

-- the name in gold on the plate, between the class icon (or `after`) and the level
local function StyleName(fs, f, after, m)
    fs:SetFontObject(GameFontNormalSmall)
    fs:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    fs:SetJustifyH("LEFT")
    fs:SetShadowOffset(1, -1)
    -- one line: a long name ends in "..." instead of wrapping out of the plate
    fs:SetWordWrap(false)
    if fs.SetNonSpaceWrap then fs:SetNonSpaceWrap(false) end
    if fs.SetMaxLines then fs:SetMaxLines(1) end
    fs:ClearAllPoints()
    local y = -(m.edge + m.plate / 2)
    if after then
        fs:SetPoint("LEFT", after, "RIGHT", 2, 0)
    else
        fs:SetPoint("LEFT", f, "TOPLEFT", m.edge + BadgeSize(m) + 1, y)
    end
    fs:SetPoint("RIGHT", f, "TOPRIGHT", -(m.edge + 2 + LEVEL_W), y)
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

local function PlaceClass(c, f, m)
    local s = BadgeSize(m)
    c:SetSize(s, s)
    c:ClearAllPoints()
    c:SetPoint("CENTER", f, "TOPLEFT", m.edge + s / 2 - 1, -(m.edge + m.plate / 2))
end

-- the level: plain text at the right end of the plate (b.text: a font string)
local function PlaceLevel(b, f, m)
    b:SetSize(LEVEL_W, m.plate)
    b:ClearAllPoints()
    b:SetPoint("RIGHT", f, "TOPRIGHT", -(m.edge + 1), -(m.edge + m.plate / 2))
    b.text:ClearAllPoints()
    b.text:SetPoint("RIGHT", b, "RIGHT", 0, 0)
    b.text:SetJustifyH("RIGHT")
end

-- Frames.lua makes the party blocks' level and colors it by difficulty
function ns.PlaceBlockLevel(b, f) PlaceLevel(b, f, FrameMetrics(f, PARTY)) end

-- Frames.lua calls this with the levels (roster changes, in combat too)
function ns.UpdateBlockClass(f)
    local c = ClassIcon(f)
    local unit = f.displayedUnit or f.unit
    local class
    if unit and UnitExists(unit) then
        local ok, _, token = pcall(UnitClass, unit)
        if ok and not isSecret(token) then class = token end
    end
    ShowClass(c, class)
end

local function PowerColor(token)
    local c = PowerBarColor and PowerBarColor[token]
    if c then return c.r, c.g, c.b end
    return 0, 0, 1
end

-- for SmallFrames.lua
ns.BlockKit = {
    TOT = TOT, BAR = BAR, ROUND = ROUND, GOLD = GOLD, Metrics = Metrics, Decorate = Decorate, PlaceBars = PlaceBars,
    StyleName = StyleName, ClassIcon = ClassIcon, ShowClass = ShowClass, PlaceClass = PlaceClass,
    PlaceLevel = PlaceLevel, SetEdgeColor = SetEdgeColor, PowerColor = PowerColor,
}

-------------------------------------------------------------------------------
--  Threat on the outline. UnitThreatSituation: 0 none, 1 about to pull,
--  2 has aggro but isn't the top, 3 tanking. Read-only, so fine in combat.
-------------------------------------------------------------------------------
-- 0-3, or nil when the game keeps it from addons right now
local function ThreatOf(unit)
    local ok, st = pcall(UnitThreatSituation, unit)
    if not ok then return 0 end
    if st == nil then return 0 end -- on nobody's threat list
    if isSecret(st) then return nil end
    return st
end

local function PaintThreat(f, st)
    if st and st > 0 and GetThreatStatusColor then
        SetEdgeColor(f, GetThreatStatusColor(st))
    else
        SetEdgeColor(f)
    end
end

-------------------------------------------------------------------------------
--  Dispel on the outline: a debuff YOU can remove (the game's RAID filter on
--  harmful auras means exactly that) colors it by type. Wins over threat:
--  it's the one you can act on.
-------------------------------------------------------------------------------
local DISPEL = {
    Magic = { 0.2, 0.6, 1.0 }, Curse = { 0.6, 0.0, 1.0 },
    Poison = { 0.0, 0.6, 0.0 }, Disease = { 0.6, 0.4, 0.0 },
}
local DISPEL_UNKNOWN = { 1, 1, 1 } -- there is one; its type is hidden right now

-- the color for unit's removable debuff, or nil
local function DispelOf(unit)
    if not (ns.db.dispelOutline and C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return nil end
    for i = 1, 40 do
        local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, "HARMFUL|RAID")
        if not ok or not aura or isSecret(aura) then return nil end
        local kind = aura.dispelName
        if isSecret(kind) then
            ns.dispelHidden = (ns.dispelHidden or 0) + 1
            return DISPEL_UNKNOWN
        end
        if kind and DISPEL[kind] then return DISPEL[kind] end
    end
end

-- for the self / target circles (UnitCircles.lua)
function ns.DispelColor(unit)
    local ok, c = pcall(DispelOf, unit)
    return ok and c or nil
end

-- the outline: dispel color, else threat, else bronze
local function UpdateThreat(f)
    if not ((f.__ibuiDeco or f.__ibuiRing) and StyleOf(f)) then return end
    local unit = f.displayedUnit or f.unit
    if not (unit and UnitExists(unit)) then
        PaintThreat(f, 0)
        return
    end
    local st = ThreatOf(unit)
    local okD, dc = pcall(DispelOf, unit)
    dc = okD and dc or nil
    if st == nil and f.__ibuiRing then
        -- hidden, on a circle: Blizzard's square aggro glow would clash, so
        -- the rim takes its color while the game shows it (it may still read
        -- threat); nothing when that is hidden too
        ns.threatHidden = (ns.threatHidden or 0) + 1
        local ah = f.aggroHighlight
        if ah then ah:SetAlpha(0) end
        if dc then
            SetEdgeColor(f, dc[1], dc[2], dc[3])
            return
        end
        local okS, shown = pcall(ah and ah.IsShown or function() return false end, ah)
        if okS and not isSecret(shown) and shown then
            local r, g, b = ah:GetVertexColor()
            if r and not isSecret(r) then
                SetEdgeColor(f, r, g, b)
                return
            end
        end
        SetEdgeColor(f)
        return
    elseif st == nil then
        -- hidden: Blizzard's own aggro glow (it may still read it) says it
        ns.threatHidden = (ns.threatHidden or 0) + 1
        if f.aggroHighlight then f.aggroHighlight:SetAlpha(1) end
        st = 0
    else
        ns.threatRead = (ns.threatRead or 0) + 1
        -- the outline says it, unless a dispel color has it: then Blizzard's
        -- glow (never on a circle: square)
        if f.aggroHighlight then f.aggroHighlight:SetAlpha((dc and st > 0 and not f.__ibuiRing) and 1 or 0) end
    end
    if dc then
        SetEdgeColor(f, dc[1], dc[2], dc[3])
    else
        PaintThreat(f, st)
    end
end

-------------------------------------------------------------------------------
--  Power numbers (mana / rage / energy) on each party block's power bar, as
--  on your own frame: "961 | 100%" (or just the value with compact text off),
--  always with "Always show numbers" on, else in combat and on mouseover.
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
    if ns.PartyRingsOn() then return end -- circles: power is the ring, no numbers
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
    for _, f in ipairs(PartyMembers()) do pcall(ns.UpdateBlockPower, f) end
end

-------------------------------------------------------------------------------
--  The real frames, out of combat
-------------------------------------------------------------------------------
local HIDE = { "horizTopBorder", "horizBottomBorder", "verticalLeftBorder", "verticalRightBorder",
    "horizDivider", "background" }

-------------------------------------------------------------------------------
--  Party circles (PartyRings.lua draws the ring): Blizzard's bars and
--  highlights stay, invisible; the class icon in the middle, the name and
--  role under the circle, the level badge on the rim's lower left.
-------------------------------------------------------------------------------
local RING_HIDE = { "healthBar", "powerBar", "statusText", "selectionHighlight", "TempMaxHealthLoss",
    "myHealPrediction", "otherHealPrediction", "totalAbsorb", "totalAbsorbOverlay", "TotalAbsorbLeftShadow",
    "myHealAbsorb", "myHealAbsorbOverlay", "myHealAbsorbLeftShadow", "overAbsorbGlow", "overHealAbsorbGlow" }

-- the level badge (Frames.lua makes it): on the rim at the lower left, where
-- a portrait has its level
-- the level badge grows with the circle: 18 at portrait size (60)
function ns.RingBadgeSize(r)
    return math.max(14, math.floor(r:GetWidth() * 0.3 + 0.5))
end

function ns.PlaceRingLevel(b, f)
    local r = f.__ibuiRing
    b:ClearAllPoints()
    if r and b.SetBadgeSize then b:SetBadgeSize(ns.RingBadgeSize(r)) end
    if not r then
        b:SetPoint("CENTER", f, "TOPLEFT", 10, -10)
        return
    end
    local k = r:GetWidth() * (1 - math.sqrt(0.5)) / 2
    b:SetPoint("CENTER", r, "BOTTOMLEFT", k, k)
    b:SetFrameLevel(r.top + 3)
end

-- the foot: under a circle's name row, where icons below the frame start
-- (Buffs.lua); lower than the frame when the circle is taller than it
local function PlaceFoot(f, d)
    local foot = f.__ibuiFoot or CreateFrame("Frame", nil, f)
    f.__ibuiFoot = foot
    local y = -(d + 1 + ns.RING_NAME_H + 2)
    foot:ClearAllPoints()
    foot:SetPoint("TOPLEFT", f, "TOPLEFT", 0, y)
    foot:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, y)
    foot:SetHeight(1)
end

-- the circle, the class icon and the name on a block-sized frame
local function RingParts(f, shape)
    -- the circle in this frame's units (it may sit at another scale)
    local _, _, d = ns.PartyRingSize()
    d = math.floor(d * UIParent:GetEffectiveScale() / f:GetEffectiveScale() + 0.5)
    local r = f.__ibuiRing
    if r and (r.__d ~= d or r.__shape ~= shape) then
        r:Hide()
        r = nil
    end
    if not r then
        r = ns.CreatePartyRing(f, d, shape)
        r.__d, r.__shape = d, shape
        f.__ibuiRing = r
    end
    r:ClearAllPoints()
    r:SetPoint("TOP", f, "TOP", 0, -1)
    r:Show()
    local c = ClassIcon(f)
    c:SetFrameLevel(r.top + 1)
    c:SetSize(r.icon, r.icon)
    c:ClearAllPoints()
    c:SetPoint("CENTER", r, "CENTER", 0, 0)
    r:SetCenter(c.tex)
    PlaceFoot(f, d)
    return r
end

-- where icons below a party frame go: under a circle's name, else the frame
function ns.PartyFoot(f)
    if not (f and ns.PartyRingsOn() and ns.IsPartyBlock(f)) then return f end
    if not f.__ibuiFoot then
        local _, _, d = ns.PartyRingSize()
        PlaceFoot(f, math.floor(d * UIParent:GetEffectiveScale() / f:GetEffectiveScale() + 0.5))
    end
    return f.__ibuiFoot
end

local function RingName(fs, f, r, role)
    fs:SetFontObject(GameFontNormalSmall)
    fs:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    fs:SetJustifyH("CENTER")
    fs:SetShadowOffset(1, -1)
    fs:ClearAllPoints()
    -- the row under the circle; room for the role icon at its left
    local y = -(r:GetHeight() + 3)
    fs:SetPoint("TOPLEFT", f, "TOPLEFT", role and 13 or 1, y)
    fs:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, y)
end

local function SkinRing(f)
    for _, k in ipairs(HIDE) do
        if f[k] then f[k]:SetAlpha(0) end
    end
    for _, k in ipairs(RING_HIDE) do
        if f[k] then f[k]:SetAlpha(0) end
    end
    local r = RingParts(f, ns.PartyShape())
    -- a circle taller than the frame: clicks reach its lower part and name too
    local over = math.max(0, 1 + r:GetHeight() + ns.RING_NAME_H + 2 - f:GetHeight())
    f:SetHitRectInsets(0, 0, 0, -over)
    local role = f.roleIcon
    if role then
        role:ClearAllPoints()
        role:SetSize(12, 12)
        role:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -(r:GetHeight() + 2))
    end
    if f.name then RingName(f.name, f, r, role and role:IsShown() and role or nil) end
    if f.__ibuiPower then f.__ibuiPower:Hide() end
    if f.__ibuiLevel then ns.PlaceRingLevel(f.__ibuiLevel, f) end
    if ns.MirrorPartyRing then ns.MirrorPartyRing(f) end
    if ns.UpdatePartyRing then ns.UpdatePartyRing(f) end
    UpdateThreat(f)
end

local function Skin(f)
    local st = f and f.healthBar and StyleOf(f)
    if not st then return end
    local h = f:GetHeight()
    if not h or h <= 0 then return end
    if st == PARTY and ns.PartyRingsOn() then return SkinRing(f) end
    local m = Metrics(h, st)
    for _, k in ipairs(HIDE) do
        if f[k] then f[k]:SetAlpha(0) end
    end
    Decorate(f, m)
    PlaceBars(f, f.healthBar, f.powerBar, m)
    UpdateThreat(f)
    -- the game's aura icons: inside the health bar's corners (debuffs bottom
    -- left, buffs bottom right, dispellable top right); Buffs.lua puts ours
    -- in the same spots on raid frames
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
    if st ~= PARTY then return end -- raid: name and role stay where the game puts them

    -- the plate: class icon, role icon, name, level
    PlaceClass(ClassIcon(f), f, m)
    local role = f.roleIcon
    if role then
        role:ClearAllPoints()
        role:SetPoint("LEFT", f, "TOPLEFT", m.edge + BadgeSize(m) + 1, -(m.edge + m.plate / 2))
        if role:GetHeight() > m.plate then role:SetSize(m.plate, m.plate) end
    end
    if f.name then StyleName(f.name, f, role, m) end
    -- health text in the middle of the bar, in the unit frames' bar font
    local stx = f.statusText
    if stx then
        stx:ClearAllPoints()
        stx:SetPoint("CENTER", f.healthBar, "CENTER", 0, 0)
        if TextStatusBarText then stx:SetFontObject(TextStatusBarText) end
    end
end

local function AllBlocks()
    local list = {}
    if ns.db.partyBlocks then
        for _, f in ipairs(PartyMembers()) do list[#list + 1] = f end
    end
    if ns.db.raidBlocks then
        for _, f in ipairs(RaidMembers()) do list[#list + 1] = f end
    end
    return list
end

local function SkinAll()
    if not (ns.db.partyBlocks or ns.db.raidBlocks) then return end
    if ns.NativeFramesLoaded() then return end -- Better Native Frames draws them
    if InCombatLockdown() then
        ns.RunOutOfCombat("blocks", SkinAll)
        return
    end
    -- the boxes Blizzard can draw around the party / raid / each raid group
    local boxes = {}
    if ns.db.partyBlocks then boxes[#boxes + 1] = CompactPartyFrame end
    if ns.db.raidBlocks then
        boxes[#boxes + 1] = CompactRaidFrameContainer
        for g = 1, 8 do boxes[#boxes + 1] = _G["CompactRaidGroup" .. g] end
    end
    for _, box in pairs(boxes) do
        if box then
            if box.borderFrame then box.borderFrame:SetAlpha(0) end
            if box.title and box == CompactPartyFrame then box.title:SetAlpha(0) end
        end
    end
    for _, f in ipairs(AllBlocks()) do pcall(Skin, f) end
    if ns.db.partyBlocks then
        UpdateAllPower()
        if ns.UpdatePartyLevels then pcall(ns.UpdatePartyLevels) end
        if ns.PlaceHots then ns.PlaceHots() end
    end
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
    if StyleOf(f) then Queue() end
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

local hooked
local function InstallHooks()
    if hooked then return end
    hooked = true
    for _, fn in ipairs({ "CompactUnitFrame_SetUpFrame", "DefaultCompactUnitFrameSetup", "CompactUnitFrame_UpdateAll" }) do
        if type(_G[fn]) == "function" then hooksecurefunc(fn, OnSetup) end
    end
    if type(CompactUnitFrame_UpdateName) == "function" then
        hooksecurefunc("CompactUnitFrame_UpdateName", function(f) pcall(OnName, f) end)
    end
    if type(CompactUnitFrame_UpdateStatusText) == "function" then
        hooksecurefunc("CompactUnitFrame_UpdateStatusText", function(f) pcall(OnStatusText, f) end)
    end
    -- Blizzard's aggro glow comes back on each of its updates: ours decides
    if type(CompactUnitFrame_UpdateAggroHighlight) == "function" then
        hooksecurefunc("CompactUnitFrame_UpdateAggroHighlight", function(f) pcall(UpdateThreat, f) end)
    end
    -- (the dispel color follows UNIT_AURA below: on this client the game
    -- draws raid frame auras itself, with no Lua update to hook)
    if CompactPartyFrame then CompactPartyFrame:HookScript("OnShow", Queue) end
    if CompactRaidFrameContainer then CompactRaidFrameContainer:HookScript("OnShow", Queue) end

    local ev = CreateFrame("Frame")
    for _, e in ipairs({ "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED",
        "EDIT_MODE_LAYOUTS_UPDATED" }) do
        pcall(ev.RegisterEvent, ev, e)
    end
    ev:SetScript("OnEvent", Queue)

    -- power numbers and threat: straight away, by unit (they change often)
    local pev = CreateFrame("Frame")
    for _, e in ipairs({ "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER", "UNIT_CONNECTION",
        "UNIT_HEALTH", "UNIT_THREAT_SITUATION_UPDATE", "UNIT_THREAT_LIST_UPDATE", "UNIT_AURA",
        "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "GROUP_ROSTER_UPDATE" }) do
        pcall(pev.RegisterEvent, pev, e)
    end
    local function Every()
        UpdateAllPower()
        for _, f in ipairs(AllBlocks()) do pcall(UpdateThreat, f) end
    end
    pev:SetScript("OnEvent", function(_, event, unit)
        -- combat state, roster, or a mob's threat list (its unit is the mob): every block
        if event == "UNIT_THREAT_LIST_UPDATE" or not (event:find("^UNIT_") and unit) then
            C_Timer.After(0, Every)
            return
        end
        if event == "UNIT_HEALTH" and not UnitIsDeadOrGhost(unit) then return end -- only deaths matter here
        -- the outline (threat, dispel) or the power numbers
        local threat = event == "UNIT_THREAT_SITUATION_UPDATE" or event == "UNIT_AURA"
        if event == "UNIT_AURA" and not (ns.db.dispelOutline
            and (unit:match("^party%d$") or unit:match("^raid%d+$") or unit == "player")) then return end
        for _, f in ipairs(threat and AllBlocks() or PartyMembers()) do
            local u = f.displayedUnit or f.unit
            if u and (u == unit or UnitIsUnit(u, unit)) then
                if threat then pcall(UpdateThreat, f) else pcall(ns.UpdateBlockPower, f) end
            end
        end
    end)
end

ns.OnLogin(function()
    if not (ns.db.partyBlocks or ns.db.raidBlocks) then return end
    if ns.NativeFramesLoaded() then return end -- Better Native Frames draws them
    InstallHooks()
    Queue()
    if not ns.db.partyBlocks then return end
    -- party blocks saved at another size (an older version, the size slider,
    -- or your own frame changed size since): say how to match them again
    C_Timer.After(3, function()
        local f = PartyMembers()[1]
        if not (f and (f:GetWidth() or 0) > 0) then return end
        local w, h = ns.PartyBlockSize()
        local k = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
        if math.abs(f:GetWidth() * k - w) > 3 or math.abs(f:GetHeight() * k - h) > 3 then
            ns.Print("Party frames are %dx%d; your own frame suits %dx%d. /ibui party on resizes them (reloads).",
                math.floor(f:GetWidth() * k + 0.5), math.floor(f:GetHeight() * k + 0.5), w, h)
        end
    end)
end)

-- the raid option switched: on works straight away, off needs a reload
function ns.RaidBlocksChanged()
    if ns.db.raidBlocks then
        InstallHooks()
        Queue()
    else
        StaticPopup_Show("IRONBARKUI_RELOAD", "Blizzard's own raid frame look comes back after a reload.")
    end
end

-------------------------------------------------------------------------------
--  Demo (/ibui demo or /ibui party, or the button in Options > Frames): the
--  party row (you and four made-up teammates, two of them with threat), two
--  raid groups above the chat, and the target of target beside the target
--  frame. Plain frames, nothing clickable; gone when combat starts.
-------------------------------------------------------------------------------
local SAMPLES = {
    { class = "WARRIOR", level = 60, health = 0.86, power = 0.35, threat = 3 },
    { class = "PRIEST",  level = 60, health = 1.00, power = 0.72, hot = true, target = true },
    { class = "MAGE",    level = 59, health = 0.54, power = 0.90, missing = true, threat = 1 },
    { class = "ROGUE",   level = 58, health = 0.23, power = 1.00, dispel = "Poison" },
}
-- circles: the last one dead, to show that state
local RING_DEAD = { class = "ROGUE", level = 58, health = 0, power = 0, dead = true }
local RAID_CLASSES = { "WARRIOR", "PRIEST", "MAGE", "ROGUE", "DRUID", "PALADIN", "HUNTER", "WARLOCK",
    "SHAMAN", "WARRIOR" }

local function SampleIcon(parent, spellID)
    local t = parent:CreateTexture(nil, "ARTWORK")
    t:SetSize(16, 16)
    t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local tex = C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(spellID)
    t:SetTexture(tex or 134400)
    return t
end

local function ClassName(class)
    return (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class]) or class
end

local function TokenFor(class)
    return (class == "WARRIOR" and "RAGE") or (class == "ROGUE" and "ENERGY") or "MANA"
end

local function BarText(bar, value, pct)
    local t = bar:CreateFontString(nil, "OVERLAY", TextStatusBarText and "TextStatusBarText" or "GameFontHighlightSmall")
    t:SetPoint("CENTER", bar, "CENTER", 0, 0)
    t:SetFormattedText("%s | %d%%", Abbrev(math.floor(value)), math.floor(pct * 100 + 0.5))
end

-- a block with bars, colored for this sample
local function MockBars(parent, s, w, h, st)
    local m = Metrics(h, st)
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
    pb:SetStatusBarColor(PowerColor(TokenFor(s.class)))
    PaintThreat(f, s.threat or 0)
    if s.dispel and DISPEL[s.dispel] then SetEdgeColor(f, unpack(DISPEL[s.dispel])) end
    return f, m, hb, pb
end

local function MockPartyBlock(parent, s, w, h)
    local f, m, hb, pb = MockBars(parent, s, w, h, PARTY)
    local name = f:CreateFontString(nil, "OVERLAY")
    StyleName(name, f, nil, m)
    name:SetText(s.name or ClassName(s.class))
    BarText(hb, (s.maxHealth or 4200) * s.health, s.health)
    BarText(pb, (TokenFor(s.class) == "MANA" and 3800 or 100) * s.power, s.power)
    local c = ClassIcon(f)
    PlaceClass(c, f, m)
    ShowClass(c, s.class)
    local b = CreateFrame("Frame", nil, f)
    b:SetFrameLevel(f:GetFrameLevel() + 8)
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    PlaceLevel(b, f, m)
    b.text:SetText(s.level)
    local dc = GetQuestDifficultyColor and GetQuestDifficultyColor(s.level)
    if dc then b.text:SetTextColor(dc.r, dc.g, dc.b) end
    -- where your HoTs and the buff reminders go (under the left / right corner)
    if s.hot then SampleIcon(f, 774):SetPoint("TOPLEFT", f, "BOTTOMLEFT", 0, -3) end      -- Rejuvenation
    if s.missing then SampleIcon(f, 1243):SetPoint("TOPRIGHT", f, "BOTTOMRIGHT", 0, -3) end -- Fortitude
    return f
end

-- a party circle: ring, class icon, name, level badge
local function MockRingBlock(parent, s, w, h)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(w, h)
    local r = RingParts(f, ns.PartyShape())
    r:SetHealthFraction(s.health)
    r:SetPowerFraction(s.power)
    local c = (C_ClassColor and C_ClassColor.GetClassColor(s.class)) or RAID_CLASS_COLORS[s.class]
    if c then r:SetHealthColor(c.r, c.g, c.b) end
    r:SetPowerColor(PowerColor(TokenFor(s.class)))
    r:SetTargeted(s.target)
    PaintThreat(f, s.threat or 0)
    if s.dispel and DISPEL[s.dispel] then SetEdgeColor(f, unpack(DISPEL[s.dispel])) end
    ShowClass(ClassIcon(f), s.class)
    r:SetTextShown(true)
    r:ShowState(nil)
    if s.dead then
        r:SetCenter(ClassIcon(f).tex)
        r.center:SetDesaturated(true)
        r.center:SetAlpha(0.55)
        r.text:SetText(DEAD or "Dead")
        r.text:SetTextColor(0.75, 0.75, 0.75)
        r.text:Show()
    else
        r.text:SetFormattedText("%d%%", s.health * 100 + 0.5)
        r.text:Show()
    end
    local name = f:CreateFontString(nil, "OVERLAY")
    RingName(name, f, r)
    name:SetText(s.name or ClassName(s.class))
    if ns.LevelCircle then
        local b = ns.LevelCircle(f, ns.RingBadgeSize(r))
        ns.PlaceRingLevel(b, f)
        b.text:SetText(s.level)
        local dc = GetQuestDifficultyColor and GetQuestDifficultyColor(s.level)
        if dc then b.text:SetTextColor(dc.r, dc.g, dc.b) end
    end
    local foot = f.__ibuiFoot
    if s.hot then SampleIcon(f, 774):SetPoint("TOPLEFT", foot, "BOTTOMLEFT", 0, -3) end
    if s.missing then SampleIcon(f, 1243):SetPoint("TOPRIGHT", foot, "BOTTOMRIGHT", 0, -3) end
    return f
end

local function MockRaidBlock(parent, s, w, h)
    local f, _, hb = MockBars(parent, s, w, h, RAID)
    local name = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    name:SetPoint("TOPLEFT", f, "TOPLEFT", RAID.edge + 2, -(RAID.edge + 1))
    name:SetPoint("RIGHT", f, "RIGHT", -(RAID.edge + 2), 0)
    name:SetJustifyH("LEFT")
    name:SetText(ClassName(s.class))
    -- your HoTs inside the top-right corner, reminders bottom right (smaller),
    -- above the bars and outlines
    local over = CreateFrame("Frame", nil, f)
    over:SetAllPoints(hb)
    over:SetFrameLevel(f:GetFrameLevel() + 10)
    if s.hot then
        local t = SampleIcon(over, 774)
        t:SetSize(14, 14)
        t:SetPoint("TOPRIGHT", hb, "TOPRIGHT", -1, -1)
        t:SetDrawLayer("OVERLAY")
    end
    if s.missing then
        local t = SampleIcon(over, 1243)
        t:SetSize(14, 14)
        t:SetPoint("BOTTOMRIGHT", hb, "BOTTOMRIGHT", -1, 1)
        t:SetDrawLayer("OVERLAY")
    end
    return f
end

local function Label(p, text)
    local l = p:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    l:SetPoint("BOTTOM", p, "TOP", 0, 4)
    l:SetText(text)
end

local function BuildPartyDemo(p, w, h)
    local _, myClass = UnitClass("player")
    local list = { {
        class = myClass, level = UnitLevel("player"), health = 1, power = 0.8,
        name = UnitName("player"), maxHealth = UnitHealthMax("player"),
    } }
    for _, s in ipairs(SAMPLES) do list[#list + 1] = s end
    local row = CreateFrame("Frame", nil, p)
    local mock = ns.PartyShape() ~= "blocks" and MockRingBlock or MockPartyBlock
    if mock == MockRingBlock then list[#list] = RING_DEAD end
    for i, s in ipairs(list) do
        local ok, block = pcall(mock, row, s, w, h)
        if ok and block then block:SetPoint("TOPLEFT", row, "TOPLEFT", (i - 1) * w, 0) end
    end
    row:SetSize(#list * w, h)
    Label(row, "Party  |cffaaaaaa(outline: threat yellow / red; a debuff you can remove in its type's color)|r")
    -- where the party row sits; UI units, as the blocks at frame size 100%
    local pf = PartyFrame
    if pf and pf:GetTop() then
        local point, rel, relPoint, x, y = pf:GetPoint(1)
        local k = pf:GetEffectiveScale() / UIParent:GetEffectiveScale()
        if point == "TOP" and rel then
            row:SetPoint("TOP", rel, relPoint, (x or 0) * k, (y or 0) * k)
        else
            row:SetPoint("TOP", pf, "TOP", 0, 0)
        end
    else
        row:SetPoint("CENTER", UIParent, "CENTER", 0, -150)
    end
end

local function BuildRaidDemo(p)
    local first = _G.CompactRaidFrame1 or _G.CompactRaidGroup1Member1
    local raid = ns.presets and ns.presets.ironbark.unitFrames.Raid
    local w, h = (raid and raid.width) or 72, (raid and raid.height) or 36
    if first and (first:GetWidth() or 0) > 0 then
        local k = first:GetEffectiveScale() / UIParent:GetEffectiveScale()
        w, h = first:GetWidth() * k, first:GetHeight() * k
    end
    local box = CreateFrame("Frame", nil, p)
    box:SetSize(5 * w, 2 * h)
    for i, class in ipairs(RAID_CLASSES) do
        local s = { class = class, health = ({ 1, 0.9, 0.62, 0.35, 1 })[(i - 1) % 5 + 1], power = 0.7,
            threat = (i == 1) and 3 or nil, hot = (i == 1 or i == 4 or i == 7) or nil,
            missing = (i == 3 or i == 9) or nil, dispel = (i == 6) and "Magic" or nil }
        local ok, block = pcall(MockRaidBlock, box, s, w, h)
        if ok and block then
            block:SetPoint("TOPLEFT", box, "TOPLEFT", ((i - 1) % 5) * w, -math.floor((i - 1) / 5) * h)
        end
    end
    Label(box, "Raid")
    if ChatFrame1 then
        box:SetPoint("BOTTOMLEFT", ChatFrame1, "TOPLEFT", -4, 34)
    else
        box:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 40, 360)
    end
end

local demo, demoKey

function ns.ToggleDemo()
    if demo and demo:IsShown() then
        demo:Hide()
        return
    end
    if InCombatLockdown() then
        ns.Print("Not in combat, please.")
        return
    end
    local w, h = ns.PartyBlockSize()
    local key = w .. "x" .. h .. ns.PartyShape()
    if not demo or demoKey ~= key then
        if demo then demo:Hide() end
        demo = CreateFrame("Frame", nil, UIParent)
        demo:SetAllPoints(UIParent)
        demo:SetFrameStrata("MEDIUM")
        demo:EnableMouse(false)
        demoKey = key
        pcall(BuildPartyDemo, demo, w, h)
        pcall(BuildRaidDemo, demo)
        if ns.BuildToTDemo then pcall(ns.BuildToTDemo, demo) end
        demo:RegisterEvent("PLAYER_REGEN_DISABLED")
        demo:SetScript("OnEvent", demo.Hide)
    end
    demo:Show()
    ns.Print("Demo: party (%dx%d each), raid, target of target, focus and pet. /ibui demo again to close.", w, h)
    if not ns.db.partyBlocks then
        ns.Print("Party frames in this look: Options > Ironbark UI > Frames > Raid-style party frames (or /ibui party on).")
    end
end
ns.TogglePartyPreview = ns.ToggleDemo -- older name (options button, /ibui party)

-- for /ibui debug
function ns.PartyBlockStats()
    local shown, at = 0, ""
    for _, f in ipairs(PartyMembers()) do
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
    local raidShown = 0
    for _, f in ipairs(RaidMembers()) do if f:IsShown() then raidShown = raidShown + 1 end end
    return ("blocks: party=%s want=%dx%d frames=%d shown=%d%s raid=%s shown=%d threat read=%d hidden=%d dispelHidden=%d"):format(
        tostring(ns.db.partyBlocks), w, h, #PartyMembers(), shown, at, tostring(ns.db.raidBlocks), raidShown,
        ns.threatRead or 0, ns.threatHidden or 0, ns.dispelHidden or 0)
end
