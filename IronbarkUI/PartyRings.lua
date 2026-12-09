-------------------------------------------------------------------------------
--  Ironbark UI - party circles: the party blocks drawn round
--
--  An option next to the blocks (Options > Frames > Party frame shape):
--    * rings: health in a ring around the class icon, power in a thin ring
--      inside it, both filling clockwise from the top
--    * split: one ring, health up the left half and power up the right,
--      both filling from the bottom
--  A bronze rim around the circle takes the threat / dispel colors, as the
--  blocks' outlines do; a gold ring around it marks your target. The level
--  sits in a round badge on the rim's lower left, as on a portrait.
--
--  How a ring fills: the game hides health and power from addons in combat
--  ("secret" values: no math on them), so the rings are plain status bars,
--  one per quarter (or half) of the circle, masked round. Each bar gets the
--  unit's percent through a curve (UnitHealthPercent / UnitPowerPercent with
--  a curve run by the game), which turns "percent of the whole ring" into
--  "how far this quarter's bar fills" so the edge follows the angle.
--
--  The frame underneath is still Blizzard's: clicks, range fading, auras.
--  Its own bars and highlights are only made invisible (alpha 0).
-------------------------------------------------------------------------------
local _, ns = ...

local isSecret = issecretvalue or function() return false end

local CIRCLE = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local SOLID  = "Interface\\Buttons\\WHITE8X8"
local BRONZE = { 0.62, 0.5, 0.3 }
local DARK   = { 0.06, 0.05, 0.03 }
local TRACK  = { 0.16, 0.13, 0.09 }      -- an empty ring: a shade lighter than the gaps
local TARGET = { 1, 0.82, 0 }
local STEPS  = 8                          -- curve points per quarter

local NAME_H = 12                         -- the name under the circle
local BASE_D = 56                         -- circle size at party size 100%
-- Edit Mode limits for raid-style party frames (as in PartyBlocks.lua)
local MIN_W, MAX_H = 72, 72

function ns.PartyShape()
    local s = ns.db and ns.db.partyShape
    if s == "rings" or s == "split" then return s end
    return "blocks"
end

function ns.PartyRingsOn()
    return ns.db.partyBlocks and ns.PartyShape() ~= "blocks"
end

-- the party frame size for circles: the circle, the name under it
function ns.PartyRingSize()
    local s = tonumber(ns.db.partyBlockScale) or 1
    local d = math.floor(BASE_D * s / 2 + 0.5) * 2
    d = math.min(d, MAX_H - NAME_H - 2)
    return math.max(MIN_W, d + 16), d + NAME_H + 2, d
end

-------------------------------------------------------------------------------
--  The arcs. Angles in degrees, clockwise from 12 o'clock. Each piece is a
--  status bar over one quarter (or half) of the circle, filling along one
--  axis: `lo` to `hi` is where along that axis its fill starts and ends, in
--  radii from the center (so hi < lo fills right-to-left / top-down).
-------------------------------------------------------------------------------
local QUARTERS = {
    { p0 = 0,    p1 = 0.25, at = "TR", axis = "x", lo = 0, hi = 1 },
    { p0 = 0.25, p1 = 0.5,  at = "BR", axis = "y", lo = 0, hi = -1 },
    { p0 = 0.5,  p1 = 0.75, at = "BL", axis = "x", lo = 0, hi = -1 },
    { p0 = 0.75, p1 = 1,    at = "TL", axis = "y", lo = 0, hi = 1 },
}
local CLOCKWISE = { from = 0, to = 360, pieces = QUARTERS }
local LEFT_UP   = { from = 180, to = 360, pieces = { { p0 = 0, p1 = 1, at = "L", axis = "y", lo = -1, hi = 1 } } }
local RIGHT_UP  = { from = 180, to = 0,   pieces = { { p0 = 0, p1 = 1, at = "R", axis = "y", lo = -1, hi = 1 } } }

-- how far a piece fills (0-1) when the whole arc is at p (0-1)
local function Fill(arc, pc, p)
    if p <= pc.p0 then return 0 end
    if p >= pc.p1 then return 1 end
    local phi = math.rad(arc.from + (arc.to - arc.from) * p)
    local v = pc.axis == "x" and math.sin(phi) or math.cos(phi)
    local f = (v - pc.lo) / (pc.hi - pc.lo)
    return math.max(0, math.min(1, f))
end

-- one curve per piece, shared by every frame (nil without the curve API)
local function CurveFor(arc, pc)
    if pc.curve ~= nil then return pc.curve or nil end
    if not (C_CurveUtil and C_CurveUtil.CreateCurve) then
        pc.curve = false
        return nil
    end
    local c = C_CurveUtil.CreateCurve()
    if c.SetType and Enum.LuaCurveType then c:SetType(Enum.LuaCurveType.Linear) end
    if pc.p0 > 0 then c:AddPoint(0, 0) end
    for k = 0, STEPS do
        local p = pc.p0 + (pc.p1 - pc.p0) * k / STEPS
        c:AddPoint(p, Fill(arc, pc, p))
    end
    if pc.p1 < 1 then c:AddPoint(1, 1) end
    pc.curve = c
    return c
end

-------------------------------------------------------------------------------
--  Drawing
-------------------------------------------------------------------------------
local function Disc(owner, layer, sub, inset, color, a)
    local t = owner:CreateTexture(nil, layer, nil, sub)
    t:SetTexture(CIRCLE)
    t:SetVertexColor(color[1], color[2], color[3], a or 1)
    t:SetPoint("TOPLEFT", owner, "TOPLEFT", inset, -inset)
    t:SetPoint("BOTTOMRIGHT", owner, "BOTTOMRIGHT", -inset, inset)
    return t
end

-- the region a piece covers, inside `inset` from the ring's edge
local function PlacePiece(bar, ring, at, inset)
    bar:ClearAllPoints()
    if at == "TR" then
        bar:SetPoint("BOTTOMLEFT", ring, "CENTER")
        bar:SetPoint("TOPRIGHT", ring, "TOPRIGHT", -inset, -inset)
    elseif at == "BR" then
        bar:SetPoint("TOPLEFT", ring, "CENTER")
        bar:SetPoint("BOTTOMRIGHT", ring, "BOTTOMRIGHT", -inset, inset)
    elseif at == "BL" then
        bar:SetPoint("TOPRIGHT", ring, "CENTER")
        bar:SetPoint("BOTTOMLEFT", ring, "BOTTOMLEFT", inset, inset)
    elseif at == "TL" then
        bar:SetPoint("BOTTOMRIGHT", ring, "CENTER")
        bar:SetPoint("TOPLEFT", ring, "TOPLEFT", inset, -inset)
    elseif at == "L" then -- a hair short of the middle: a seam between the halves
        bar:SetPoint("TOPLEFT", ring, "TOPLEFT", inset, -inset)
        bar:SetPoint("BOTTOMRIGHT", ring, "BOTTOM", -1, inset)
    else -- "R"
        bar:SetPoint("TOPRIGHT", ring, "TOPRIGHT", -inset, -inset)
        bar:SetPoint("BOTTOMLEFT", ring, "BOTTOM", 1, inset)
    end
end

local function Arc(ring, arc, level, inset)
    local bars = {}
    for _, pc in ipairs(arc.pieces) do
        local b = CreateFrame("StatusBar", nil, ring)
        b:SetFrameLevel(level)
        b:EnableMouse(false)
        b:SetStatusBarTexture(SOLID)
        b:SetMinMaxValues(0, 1)
        b:SetValue(0)
        b:SetOrientation(pc.axis == "x" and "HORIZONTAL" or "VERTICAL")
        b:SetReverseFill(pc.hi < pc.lo)
        PlacePiece(b, ring, pc.at, inset)
        -- round: the fill shows only inside the circle
        local mask = b:CreateMaskTexture()
        mask:SetTexture(CIRCLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetPoint("TOPLEFT", ring, "TOPLEFT", inset, -inset)
        mask:SetPoint("BOTTOMRIGHT", ring, "BOTTOMRIGHT", -inset, inset)
        b:GetStatusBarTexture():AddMaskTexture(mask)
        b.arc, b.piece, b.curve = arc, pc, CurveFor(arc, pc)
        bars[#bars + 1] = b
    end
    return bars
end

local Ring = {}

function Ring:SetRimColor(r, g, b)
    local c = r and { r, g, b } or BRONZE
    self.rim:SetVertexColor(c[1], c[2], c[3])
end

function Ring:SetTargeted(on) self.target:SetShown(on and true or false) end

function Ring:SetHealthColor(r, g, b)
    for _, bar in ipairs(self.health) do bar:SetStatusBarColor(r, g, b) end
end

function Ring:SetPowerColor(r, g, b)
    for _, bar in ipairs(self.power) do bar:SetStatusBarColor(r, g, b) end
end

-- whole-arc fractions (0-1), for the demo: plain numbers, no unit
local function SetFractions(bars, p)
    for _, bar in ipairs(bars) do bar:SetValue(Fill(bar.arc, bar.piece, p)) end
end
function Ring:SetHealthFraction(p) SetFractions(self.health, p) end
function Ring:SetPowerFraction(p) SetFractions(self.power, p) end

-- a unit's percent into each bar; read(curve) gives the game's percent
-- through that curve (secret in combat, which a status bar accepts), or nil
local function Feed(bars, read)
    for _, bar in ipairs(bars) do
        if bar.curve then
            local v = read(bar.curve)
            if v ~= nil then bar:SetValue(v) end
        else
            -- no curve API: only when the plain percent is readable
            local v = read(nil)
            if v ~= nil and not isSecret(v) then bar:SetValue(Fill(bar.arc, bar.piece, v)) end
        end
    end
end

function Ring:ShowUnit(unit)
    if not (unit and UnitExists(unit)) then
        self:SetHealthFraction(0)
        self:SetPowerFraction(0)
        return
    end
    Feed(self.health, function(curve)
        if UnitHealthPercent then
            local ok, v = pcall(UnitHealthPercent, unit, true, curve)
            if ok then return v end
            return nil
        end
        local cur, max = UnitHealth(unit), UnitHealthMax(unit)
        if isSecret(cur) or isSecret(max) or max <= 0 then return nil end
        return cur / max
    end)
    local pType = UnitPowerType(unit)
    if isSecret(pType) then pType = nil end
    Feed(self.power, function(curve)
        if UnitPowerPercent then
            local ok, v = pcall(UnitPowerPercent, unit, pType, false, curve)
            if ok then return v end
            return nil
        end
        local cur, max = UnitPower(unit, pType), UnitPowerMax(unit, pType)
        if isSecret(cur) or isSecret(max) or max <= 0 then return nil end
        return cur / max
    end)
end

-- the ring for a circle of diameter d; shape "rings" or "split".
-- ring.core: the spot in the middle (for the class icon), ring.icon its size
function ns.CreatePartyRing(parent, d, shape)
    local r = CreateFrame("Frame", nil, parent)
    Mixin(r, Ring)
    r:SetSize(d, d)
    r:EnableMouse(false)
    local base = parent:GetFrameLevel() + 2
    r:SetFrameLevel(base)

    local rim = 2
    local hw = math.max(4, math.floor(d * (shape == "split" and 0.15 or 0.13) + 0.5)) -- health ring width
    local gap = 1.5
    local pw = math.max(3, math.floor(d * 0.07 + 0.5)) -- power ring width (rings)

    -- your target: a gold ring just outside the rim
    r.target = Disc(r, "BACKGROUND", -2, -2, TARGET, 0.9)
    r.target:Hide()
    r.rim = Disc(r, "BACKGROUND", 0, 0, BRONZE)
    Disc(r, "BORDER", 0, rim, TRACK)

    local inner -- inset of the middle spot
    if shape == "split" then
        r.health = Arc(r, LEFT_UP, base + 1, rim)
        r.power = Arc(r, RIGHT_UP, base + 1, rim)
        -- the seam between the halves, top and bottom: the track shows
        -- through the 2px gap the pieces leave in the middle
        inner = rim + hw
    else
        r.health = Arc(r, CLOCKWISE, base + 1, rim)
        local mid = CreateFrame("Frame", nil, r)
        mid:SetAllPoints()
        mid:SetFrameLevel(base + 2)
        Disc(mid, "BACKGROUND", 0, rim + hw, DARK)
        Disc(mid, "BORDER", 0, rim + hw + gap, TRACK)
        r.power = Arc(r, CLOCKWISE, base + 3, rim + hw + gap)
        inner = rim + hw + gap + pw
    end

    -- the middle: dark, the class icon on it
    local core = CreateFrame("Frame", nil, r)
    core:SetAllPoints()
    core:SetFrameLevel(base + 4)
    Disc(core, "BACKGROUND", 0, inner, DARK)
    r.core = core
    r.icon = d - 2 * (inner + gap)
    r.top = base + 4
    return r
end

-------------------------------------------------------------------------------
--  Live values: health and power by unit, straight away (also in combat:
--  status bars take secret values)
-------------------------------------------------------------------------------
local function Members()
    return ns.PartyBlockMembers and ns.PartyBlockMembers() or {}
end

function ns.UpdatePartyRing(f)
    local r = f and f.__ibuiRing
    if not r then return end
    local unit = f.displayedUnit or f.unit
    r:ShowUnit(unit)
end

local function UpdateAll()
    for _, f in ipairs(Members()) do pcall(ns.UpdatePartyRing, f) end
end
ns.UpdatePartyRings = UpdateAll

local ev = CreateFrame("Frame")
ev:SetScript("OnEvent", function(_, event, unit)
    if not (event:find("^UNIT_") and unit) then
        C_Timer.After(0, UpdateAll)
        return
    end
    for _, f in ipairs(Members()) do
        local u = f.__ibuiRing and (f.displayedUnit or f.unit)
        if u and (u == unit or UnitIsUnit(u, unit)) then pcall(ns.UpdatePartyRing, f) end
    end
end)

ns.OnLogin(function()
    if not ns.PartyRingsOn() or ns.NativeFramesLoaded() then return end
    for _, e in ipairs({ "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_UPDATE", "UNIT_POWER_FREQUENT",
        "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER", "UNIT_CONNECTION", "UNIT_HEAL_PREDICTION",
        "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD" }) do
        pcall(ev.RegisterEvent, ev, e)
    end
    -- colors and the target ring follow Blizzard's own frame: its health
    -- color (class, grey when offline), power color, and selection highlight
    local function Mirror(f, what)
        local r = f and f.__ibuiRing
        if not r then return end
        if what == "health" and f.healthBar then
            local cr, cg, cb = f.healthBar:GetStatusBarColor()
            if cr and not isSecret(cr) then r:SetHealthColor(cr, cg, cb) end
        elseif what == "power" and f.powerBar then
            local cr, cg, cb = f.powerBar:GetStatusBarColor()
            if cr and not isSecret(cr) then r:SetPowerColor(cr, cg, cb) end
        elseif what == "target" and f.selectionHighlight then
            local shown = f.selectionHighlight:IsShown()
            if not isSecret(shown) then r:SetTargeted(shown) end
        end
    end
    ns.MirrorPartyRing = function(f)
        Mirror(f, "health")
        Mirror(f, "power")
        Mirror(f, "target")
    end
    local hooks = {
        CompactUnitFrame_UpdateHealthColor = "health",
        CompactUnitFrame_UpdatePowerColor = "power",
        CompactUnitFrame_UpdateSelectionHighlight = "target",
    }
    for fn, what in pairs(hooks) do
        if type(_G[fn]) == "function" then
            hooksecurefunc(fn, function(f) pcall(Mirror, f, what) end)
        end
    end
end)
