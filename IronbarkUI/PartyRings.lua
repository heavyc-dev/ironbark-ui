-------------------------------------------------------------------------------
--  Ironbark UI - party circles: the party blocks drawn round
--
--  An option next to the blocks (Options > Frames > Party frame shape):
--    * rings: health in a ring around the class icon, power in a thin ring
--      inside it, both filling clockwise from the top
--    * split: one ring, health up the left half and power up the right,
--      both filling from the bottom
--  Rings are shaded like Blizzard's bar texture bent round (Media/ring_*,
--  made by tools/make-ring-textures.py), with bronze lines between them. A
--  bronze rim takes the threat / dispel colors, as the blocks' outlines do;
--  a gold ring around it marks your target. The level sits in a round badge
--  on the rim's lower left, as on a portrait.
--
--  How a ring fills: the game hides health and power from addons in combat
--  ("secret" values: no math on them). So each ring is a whole band texture,
--  shown one half at a time: a still mask keeps one half of the circle, and
--  a half-plane mask turns to reveal it, which gives a straight radial edge.
--  The turn comes from the game: UnitHealthPercent / UnitPowerPercent with a
--  curve (percent -> angle), and a texture's rotation may be secret. A spark
--  line turns with the edge, as on a cast bar.
--
--  The frame underneath is still Blizzard's: clicks, range fading, auras.
--  Its own bars and highlights are only made invisible (alpha 0).
-------------------------------------------------------------------------------
local _, ns = ...

local isSecret = issecretvalue or function() return false end

local MEDIA  = "Interface\\AddOns\\IronbarkUI\\Media\\"
local CIRCLE = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local CLAMP  = "CLAMPTOBLACKADDITIVE"
local BRONZE = { 0.62, 0.5, 0.3 }
local DARK   = { 0.06, 0.05, 0.03 }
local TRACK  = { 0.2, 0.16, 0.11 }       -- an empty ring: the band, dimmed
local TARGET = { 1, 0.82, 0 }
local PI, TAU = math.pi, 2 * math.pi

local NAME_H = 12                         -- the name under the circle
-- Edit Mode limits for raid-style party frames (as in PartyBlocks.lua)
local MIN_W, MAX_W, MIN_H, MAX_H = 72, 144, 36, 72

function ns.PartyShape()
    local s = ns.db and ns.db.partyShape
    if s == "rings" or s == "split" then return s end
    return "blocks"
end

function ns.PartyRingsOn()
    return ns.db.partyBlocks and ns.PartyShape() ~= "blocks"
end

-- your own portrait's size in UI units (60 at player frame size 100%), so
-- the circles match it at any UI scale or player frame size
local function PortraitSize()
    local p = PlayerFrame
    local tex = p and ((p.PlayerFrameContainer and p.PlayerFrameContainer.PlayerPortrait) or p.portrait)
    if tex and (tex:GetWidth() or 0) > 0 then
        return tex:GetWidth() * tex:GetEffectiveScale() / UIParent:GetEffectiveScale()
    end
    return 60
end

-- the party frame size for circles (w, h) and the circle (d), in UI units:
-- the circle as big as your portrait (times the party size slider), the name
-- under it. Edit Mode stops frames at 72 tall: a bigger circle and name
-- hang below the frame (PartyBlocks.lua widens its click area to match).
function ns.PartyRingSize()
    local s = tonumber(ns.db.partyBlockScale) or 1
    local d = math.floor(PortraitSize() * s / 2 + 0.5) * 2
    local w = math.max(MIN_W, math.min(MAX_W, d + 16))
    local h = math.max(MIN_H, math.min(MAX_H, d + NAME_H + 2))
    return w, h, d
end
ns.RING_NAME_H = NAME_H

-------------------------------------------------------------------------------
--  The arcs. Rotation in radians as the game turns textures (positive =
--  counter-clockwise). The mask image (ring_half) is opaque on its left half:
--  turned by 0 it keeps the left, by pi the right.
--    half: which half of the circle a piece draws in
--    turn(p): the revealing mask's turn when the whole arc is at p (0-1);
--      it starts with its opaque side away from `half`
--    at: the points where turn() bends (a curve is straight between them)
-------------------------------------------------------------------------------
local ARC_GAP = math.rad(28) -- immersive mode's arcs stop this far from straight up / down (as in arc_thin)
local ARC_SPAN = PI - 2 * ARC_GAP
local ARCS = {
    -- immersive mode's arcs (ns.CreateArcs): up the left / right side, open at both ends
    leftArc = {
        pieces = { { half = "L", turn = function(p) return PI - ARC_GAP - ARC_SPAN * p end, at = { 0, 1 } } },
        spark = function(p) return PI - ARC_GAP - ARC_SPAN * p end,
    },
    rightArc = {
        pieces = { { half = "R", turn = function(p) return ARC_GAP + ARC_SPAN * p end, at = { 0, 1 } } },
        spark = function(p) return PI + ARC_GAP + ARC_SPAN * p end,
    },
    -- clockwise from 12 o'clock: the right half first, then the left
    clockwise = {
        pieces = {
            { half = "R", turn = function(p) return -TAU * math.min(p, 0.5) end, at = { 0, 0.5, 1 } },
            { half = "L", turn = function(p) return PI - TAU * math.max(p - 0.5, 0) end, at = { 0, 0.5, 1 } },
        },
        spark = function(p) return -TAU * p end,
    },
    -- from 6 o'clock up the left side (clockwise)
    leftUp = {
        pieces = { { half = "L", turn = function(p) return PI - PI * p end, at = { 0, 1 } } },
        spark = function(p) return PI - PI * p end,
    },
    -- from 6 o'clock up the right side (counter-clockwise)
    rightUp = {
        pieces = { { half = "R", turn = function(p) return PI * p end, at = { 0, 1 } } },
        spark = function(p) return PI + PI * p end,
    },
}

-- sizes as fractions of the circle's radius: must match the textures
local RINGS = {
    rings = { health = "ring_health", power = "ring_power", lines = "ring_lines",
        healthArc = "clockwise", powerArc = "clockwise", core = 0.47, icon = 0.45 },
    split = { health = "ring_split", power = "ring_split", lines = "ring_lines_split",
        healthArc = "leftUp", powerArc = "rightUp", core = 0.59, icon = 0.56 },
}

-- a curve through fn at the given points (nil without the curve API)
local function MakeCurve(fn, at)
    if not (C_CurveUtil and C_CurveUtil.CreateCurve) then return nil end
    local c = C_CurveUtil.CreateCurve()
    if c.SetType and Enum.LuaCurveType then c:SetType(Enum.LuaCurveType.Linear) end
    for _, p in ipairs(at) do c:AddPoint(p, fn(p)) end
    return c
end

-- the spark shows only while the ring is neither empty nor full
local function SparkAlpha(p)
    if p <= 0.005 or p >= 0.995 then return 0 end
    return 1
end
local SPARK_ALPHA_AT = { 0, 0.005, 0.01, 0.99, 0.995, 1 }

-- curves, made once and shared by every frame
for _, arc in pairs(ARCS) do
    for _, pc in ipairs(arc.pieces) do pc.curve = MakeCurve(pc.turn, pc.at) end
    arc.sparkCurve = MakeCurve(arc.spark, { 0, 1 })
end
local sparkAlphaCurve = MakeCurve(SparkAlpha, SPARK_ALPHA_AT)

-------------------------------------------------------------------------------
--  Drawing: one frame, its textures in layers
-------------------------------------------------------------------------------
local function Tex(r, file, layer, sub, color, a)
    local t = r:CreateTexture(nil, layer, nil, sub)
    t:SetTexture(file)
    t:SetAllPoints(r)
    if color then t:SetVertexColor(color[1], color[2], color[3], a or 1) end
    return t
end

local function Mask(r, file)
    local m = r:CreateMaskTexture()
    m:SetTexture(file, CLAMP, CLAMP)
    m:SetAllPoints(r)
    return m
end

-- one ring's fill: a band per piece behind two masks, and its spark
local function Fill(r, file, arcKey)
    local arc = ARCS[arcKey]
    local fill = { arc = arc, pieces = {} }
    for _, pc in ipairs(arc.pieces) do
        local t = Tex(r, MEDIA .. file, "ARTWORK", 0)
        local keep = Mask(r, MEDIA .. "ring_half")
        keep:SetRotation(pc.half == "L" and 0 or PI)
        local turn = Mask(r, MEDIA .. "ring_half")
        turn:SetRotation(pc.turn(0))
        t:AddMaskTexture(keep)
        t:AddMaskTexture(turn)
        fill.pieces[#fill.pieces + 1] = { tex = t, mask = turn, pc = pc }
    end
    local s = Tex(r, MEDIA .. "ring_spark", "ARTWORK", 2)
    s:SetBlendMode("ADD")
    s:AddMaskTexture(Mask(r, MEDIA .. file)) -- only across the band
    s:SetAlpha(0)
    fill.spark = s
    return fill
end

local Ring = {}

-- the rim: bronze, or a threat / dispel color with a soft glow outside it
-- (a 2px rim alone is easy to miss mid-fight)
function Ring:SetRimColor(r, g, b)
    local c = r and { r, g, b } or BRONZE
    self.rim:SetVertexColor(c[1], c[2], c[3])
    if r then self.glow:SetVertexColor(r, g, b, 0.55) end
    self.glow:SetShown(r ~= nil)
end

function Ring:SetTargeted(on) self.target:SetShown(on and true or false) end

local function Tint(fill, r, g, b)
    for _, piece in ipairs(fill.pieces) do piece.tex:SetVertexColor(r, g, b) end
    -- the spark: the bar's color, lightened toward white
    fill.spark:SetVertexColor(0.6 + 0.4 * r, 0.6 + 0.4 * g, 0.6 + 0.4 * b)
end
function Ring:SetHealthColor(r, g, b) Tint(self.health, r, g, b) end
function Ring:SetPowerColor(r, g, b) Tint(self.power, r, g, b) end

-- whole-arc fractions (0-1), for the demo: plain numbers, no unit
local function SetFraction(fill, p)
    for _, piece in ipairs(fill.pieces) do piece.mask:SetRotation(piece.pc.turn(p)) end
    fill.spark:SetRotation(fill.arc.spark(p))
    fill.spark:SetAlpha(SparkAlpha(p) * 0.8)
end
function Ring:SetHealthFraction(p) SetFraction(self.health, p) end
function Ring:SetPowerFraction(p) SetFraction(self.power, p) end

-- The game refusing a hidden value for a turn (the docs allow it for
-- textures; masks are assumed to follow): counted for /ibui debug and said
-- once, so a combat test shows it straight away.
local refused = 0
local function Turn(region, v)
    if pcall(region.SetRotation, region, v) then return end
    refused = refused + 1
    if refused == 1 then
        ns.Print("Circles: the game won't turn the rings with hidden values here, so they stand still in combat. /ibui debug has the count.")
    end
end
function ns.RingStats() return ("rings: refused=%d"):format(refused) end

-- a unit's percent into a fill. read(curve): the game's percent through
-- that curve (secret in combat; rotation and alpha accept it), or nil
local function Feed(fill, read)
    if not sparkAlphaCurve then
        -- no curve API: only when the plain percent is readable
        local p = read(nil)
        if p ~= nil and not isSecret(p) then SetFraction(fill, p) end
        return
    end
    for _, piece in ipairs(fill.pieces) do
        local v = read(piece.pc.curve)
        if v ~= nil then Turn(piece.mask, v) end
    end
    local turn, alpha = read(fill.arc.sparkCurve), read(sparkAlphaCurve)
    if turn ~= nil then Turn(fill.spark, turn) end
    if alpha ~= nil then pcall(fill.spark.SetAlpha, fill.spark, alpha) end
end

-------------------------------------------------------------------------------
--  The middle: the class icon or portrait (SetCenter), greyed with "Dead",
--  "Ghost" or "Offline" across it; otherwise the health percent while text
--  is wanted (SetTextShown: always-show option, combat, mouseover)
-------------------------------------------------------------------------------
function Ring:SetCenter(tex) self.center = tex end
function Ring:SetTextShown(on) self.textOn = on and true or false end

local SCALE100 = CurveConstants and CurveConstants.ScaleTo100

-- "Dead" / "Ghost" / "Offline", or nil (anything hidden counts as fine)
local function StateOf(unit)
    local ok, v = pcall(UnitIsConnected, unit)
    if ok and v == false then return PLAYER_OFFLINE or "Offline" end
    ok, v = pcall(UnitIsGhost, unit)
    if ok and not isSecret(v) and v then return "Ghost" end
    ok, v = pcall(UnitIsDead, unit)
    if ok and not isSecret(v) and v then return DEAD or "Dead" end
end

function Ring:ShowState(unit)
    local state = unit and UnitExists(unit) and StateOf(unit)
    if self.center and self.center.SetDesaturated then self.center:SetDesaturated(state and true or false) end
    if self.center then self.center:SetAlpha(state and 0.55 or 1) end
    local fs = self.text
    if state then
        fs:SetText(state)
        fs:SetTextColor(0.75, 0.75, 0.75)
        fs:Show()
    elseif self.textOn and unit and UnitExists(unit) and UnitHealthPercent and SCALE100 then
        fs:SetTextColor(1, 1, 1)
        if pcall(fs.SetFormattedText, fs, "%d%%", UnitHealthPercent(unit, true, SCALE100)) then
            fs:Show()
        else
            fs:Hide()
        end
    else
        fs:Hide()
    end
end

function Ring:ShowUnit(unit)
    if not (unit and UnitExists(unit)) then
        self:SetHealthFraction(0)
        self:SetPowerFraction(0)
        self:ShowState(nil)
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
    self:ShowState(unit)
end

-- the ring for a circle of diameter d; shape "rings" or "split".
-- ring.icon: the class icon's size; ring.top: its frame level
function ns.CreatePartyRing(parent, d, shape)
    local spec = RINGS[shape] or RINGS.rings
    local r = CreateFrame("Frame", nil, parent)
    Mixin(r, Ring)
    r:SetSize(d, d)
    r:EnableMouse(false)
    r:SetFrameLevel(parent:GetFrameLevel() + 2)

    -- your target: a gold ring just outside the rim
    r.target = Tex(r, CIRCLE, "BACKGROUND", -2, TARGET, 0.9)
    r.target:ClearAllPoints()
    r.target:SetPoint("TOPLEFT", -2, 2)
    r.target:SetPoint("BOTTOMRIGHT", 2, -2)
    r.target:Hide()
    -- threat / dispel: a glow just outside the rim (behind the target ring)
    r.glow = Tex(r, CIRCLE, "BACKGROUND", -3)
    r.glow:ClearAllPoints()
    r.glow:SetPoint("TOPLEFT", -3, 3)
    r.glow:SetPoint("BOTTOMRIGHT", 3, -3)
    r.glow:Hide()
    -- dark behind it all, so nothing shows through the seams
    Tex(r, CIRCLE, "BACKGROUND", 0, DARK)
    r.rim = Tex(r, MEDIA .. "ring_rim", "BORDER", 0, BRONZE)
    -- empty rings: the same bands, dimmed
    Tex(r, MEDIA .. spec.health, "BORDER", 1, TRACK)
    if spec.power ~= spec.health then Tex(r, MEDIA .. spec.power, "BORDER", 1, TRACK) end
    r.health = Fill(r, spec.health, spec.healthArc)
    r.power = Fill(r, spec.power, spec.powerArc)
    Tex(r, MEDIA .. spec.lines, "OVERLAY", 0, BRONZE)

    r.icon = d * spec.icon
    r.top = r:GetFrameLevel()
    -- the middle's text, over the icon (r.top + 1) and under the level badge
    local tf = CreateFrame("Frame", nil, r)
    tf:SetAllPoints()
    tf:SetFrameLevel(r.top + 2)
    r.text = tf:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    local font = r.text:GetFont()
    if font then r.text:SetFont(font, math.max(8, math.floor(d * 0.16 + 0.5)), "OUTLINE") end
    r.text:SetPoint("CENTER", r, "CENTER", 0, 0)
    r.text:Hide()
    return r
end

-- Immersive mode's arcs: health up the left side of a circle of diameter d,
-- power up the right, thin, nothing in the middle. The same fills as a ring
-- (ShowUnit, SetHealthColor, SetPowerColor). ring.arcGap: where the arcs end.
function ns.CreateArcs(parent, d)
    local r = CreateFrame("Frame", nil, parent)
    Mixin(r, Ring)
    r:SetSize(d, d)
    r:EnableMouse(false)
    Tex(r, MEDIA .. "arc_back", "BORDER", 0, DARK, 0.75)
    r.health = Fill(r, "arc_thin", "leftArc")
    r.power = Fill(r, "arc_thin", "rightArc")
    r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall") -- "Dead" / "Ghost"
    r.text:SetPoint("BOTTOM", r, "BOTTOM", 0, 0)
    r.text:Hide()
    r.arcGap = ARC_GAP
    return r
end

-------------------------------------------------------------------------------
--  Live values: health and power by unit, straight away (also in combat:
--  status bars take secret values)
-------------------------------------------------------------------------------
local function Members()
    return ns.PartyBlockMembers and ns.PartyBlockMembers() or {}
end

-- the health percent in the middle: with "always show numbers", in combat,
-- or on mouseover (as the bars' numbers elsewhere)
function ns.RingTextWanted(f)
    return ns.db.alwaysText or InCombatLockdown() or (f and f:IsMouseOver()) or false
end

function ns.UpdatePartyRing(f)
    local r = f and f.__ibuiRing
    if not r then return end
    local unit = f.displayedUnit or f.unit
    if not f.__ibuiRingHover and f.HookScript then
        f.__ibuiRingHover = true
        f:HookScript("OnEnter", function(self) pcall(ns.UpdatePartyRing, self) end)
        f:HookScript("OnLeave", function(self) pcall(ns.UpdatePartyRing, self) end)
    end
    r:SetTextShown(ns.RingTextWanted(f))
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
        "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
        "UNIT_FLAGS" }) do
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
