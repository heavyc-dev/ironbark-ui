-------------------------------------------------------------------------------
--  Ironbark UI - mana regeneration, shown several ways
--  (headed for its own addon, "Better Mana Bars": this file only needs
--  ns.db, ns.Print, ns.OnLogin, ns.RunOutOfCombat and ns.MOONLIGHT.)
--
--  1. Five second rule spark on the player mana bar. Spirit regen stops when
--     a spell that costs mana finishes casting and resumes 5 seconds later.
--     Each such cast starts (or restarts) a spark that slides left to right
--     across the bar over those 5 seconds.
--
--  2. Regen displays: how MUCH mana is coming back right now. While this is
--     being tried out there are thirteen of them, lettered so they can be
--     told apart (/ibui mana). T, the tide, is the one that is on:
--
--       T  tide in the mana bar              the bar is water; its level is your regen
--                                            (see "Tide" below)
--       A  strip under the mana bar          two-tone bar
--       B  bar under the cast bar            two-tone bar + five second spark
--       C  its own bar (drag it)             two-tone bar + five second spark
--       D  gauge beside the player frame     two-tone bar, upright
--       E  pips above the cast bar           five dots
--       F  dial on the player portrait       round fill
--       G  line over Action Bar 1            two-tone bar
--       H  tick meter near your character    fills between regen ticks
--       I  reach marker on the mana bar      a line ahead of your mana: where
--                                            you will be in 5 seconds, to scale
--       J  underglow                         light spilling from under the
--                                            mana bar, taller with more regen
--       K  moon beside the player frame      waxes with regen, wanes after a
--                                            spell
--       L  wisps around your portrait        more of them, circling faster,
--                                            the more regen; the ones you
--                                            lose by casting go dim
--
--     Two-tone: the solid part is what you get even while casting (mana per
--     5 on gear, talents that keep regen going); the paler part is the rest
--     of your full regen, which goes dark for the five seconds after a spell.
--     Gold instead of moonlight means regen far above normal (drinking,
--     Innervate). "How much" is the share of your mana pool that comes back
--     in 5 seconds, so better gear visibly fills more.
--
--  Mana is a SECRET value in combat on this client, so nothing here reads
--  mana. The regen rates and maximum mana are remembered from the last time
--  they could be read (they can go secret in combat too).
-------------------------------------------------------------------------------
local _, ns = ...

local _, CLASS = UnitClass("player")
if CLASS == "WARRIOR" or CLASS == "ROGUE" then return end

local MANA = Enum.PowerType.Mana
local WINDOW = 5
local SPARK = "Interface\\CastingBar\\UI-CastingBar-Spark"
local STATUSBAR = "Interface\\TargetingFrame\\UI-StatusBar"
local CIRCLE = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local isSecret = issecretvalue or function() return false end

local FULL_SHARE = 0.08   -- 8% of the pool per 5s: a display is full
local BOOST_SHARE = 0.10  -- beyond this it turns gold
local GOLD = { 1.00, 0.82, 0.30 }

local spark, startTime
local driver = CreateFrame("Frame")
driver:Hide()

local function ManaBar()
    return PlayerFrame and PlayerFrame.manabar
end

-- A secret cost counts as a cost; only a plain 0 is free.
local function CostsMana(spellID)
    if not spellID or isSecret(spellID) then return false end
    local costs = C_Spell and C_Spell.GetSpellPowerCost and C_Spell.GetSpellPowerCost(spellID)
    for _, c in ipairs(costs or {}) do
        if not isSecret(c.type) and c.type == MANA then
            local amt = c.cost
            return isSecret(amt) or (type(amt) == "number" and amt > 0)
        end
    end
    return false
end

local function ShowingMana()
    local t = UnitPowerType("player")
    return not isSecret(t) and t == MANA
end

-------------------------------------------------------------------------------
--  Five second rule spark
-------------------------------------------------------------------------------
local function Stop()
    driver:Hide()
    startTime = nil
    if spark then spark:Hide() end
end

local function Build()
    local bar = ManaBar()
    if spark or not bar then return spark ~= nil end
    spark = bar:CreateTexture(nil, "OVERLAY", nil, 7)
    spark:SetTexture(SPARK)
    spark:SetBlendMode("ADD")
    spark:Hide()
    return true
end

driver:SetScript("OnUpdate", function()
    local bar = ManaBar()
    local draw = ns.db.manaRegenSweep and Build()
    if not (draw and startTime and bar and bar:IsVisible() and ShowingMana()) then
        if spark then spark:Hide() end
        if startTime and GetTime() - startTime >= WINDOW then Stop() end
        return
    end
    local p = (GetTime() - startTime) / WINDOW
    if p >= 1 then Stop() return end
    local w, h = bar:GetWidth(), bar:GetHeight()
    local tint = ns.db.natureColors and ns.MOONLIGHT
    if tint then spark:SetVertexColor(tint[1], tint[2], tint[3]) else spark:SetVertexColor(1, 1, 1) end
    spark:SetSize(12, h * 2.4)
    spark:ClearAllPoints()
    spark:SetPoint("CENTER", bar, "LEFT", w * p, 0)
    spark:Show()
end)

-------------------------------------------------------------------------------
--  Rates
-------------------------------------------------------------------------------
-- Last readable values. hidden = the game withheld one of them at some point.
local rate = { base = 0, casting = 0, max = 0, hidden = false }

local function ReadRates()
    if GetManaRegen then
        local base, casting = GetManaRegen()
        if isSecret(base) or isSecret(casting) then
            rate.hidden = true
        else
            if type(base) == "number" then rate.base = base end
            if type(casting) == "number" then rate.casting = casting end
        end
    end
    local max = UnitPowerMax("player", MANA)
    if isSecret(max) then
        rate.hidden = true
    elseif type(max) == "number" and max > 0 then
        rate.max = max
    end
end

-- The highest full regen this character has had out of combat, kept between
-- sessions: the top of the tide. (In combat it only goes by what was seen.)
local function PeakKey()
    return (UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or "")
end

local function Peak()
    local saved = ns.db.manaPeak and ns.db.manaPeak[PeakKey()]
    return math.max(saved or 0, rate.base)
end

local function NotePeak()
    if InCombatLockdown() or type(ns.db.manaPeak) ~= "table" then return end
    local key = PeakKey()
    if rate.base > (ns.db.manaPeak[key] or 0) then ns.db.manaPeak[key] = rate.base end
end

-- A rate against your own range, as a water level (0..1): still water a third
-- of the way up with no regen, half way at your lowest regen (what you keep
-- while casting), full at your highest.
local STILL, LOWEST = 1 / 3, 0.5
local function Own(perSecond)
    local hi = Peak()
    if perSecond <= 0 or hi <= 0 then return STILL end
    local lo = math.min(rate.casting, hi)
    if hi - lo < 0.01 then return 1 end
    return LOWEST + (1 - LOWEST) * math.max(0, math.min(1, (perSecond - lo) / (hi - lo)))
end

-- how full to draw a rate (0..1), and whether it counts as boosted
local function Lively(perSecond)
    if rate.max <= 0 or perSecond <= 0 then return 0, false end
    local share = perSecond * 5 / rate.max
    return math.min(1, math.sqrt(share / FULL_SHARE)), share >= BOOST_SHARE
end

-------------------------------------------------------------------------------
--  State shared by every display, refreshed each frame:
--    cast    0..1  regen you keep while casting          (eased)
--    base    0..1  your full regen                       (eased)
--    now     0..1  what you are getting at this moment   (eased)
--    share   0..1  the same, as the true share of your pool per 5s (eased)
--    own     0..1  the tide's water level: a third with no regen, half at
--                  your lowest regen, 1 at your highest
--    ownFull 0..1  your full regen on that scale
--    inFive        inside the five second rule
--    fiveP   0..1  how far through those five seconds
--    flash   1..0  mana just came back (fades)
--    tickP   0..1  how far to the next regen tick
--    r, g, b       moonlight, or gold when boosted
-------------------------------------------------------------------------------
local S = { cast = 0, base = 0, now = 0, share = 0, own = 0, ownFull = 0, inFive = false, fiveP = 0, flash = 0, tickP = 0, r = 1, g = 1, b = 1 }
local lastCast, lastGain, lastPulse, gainGap = 0, 0, 0, 2
local testing, sinceRead = false, 1

local function UpdateState(elapsed)
    local t = GetTime()
    local cast, base, boosted, inFive, fiveP, share, own, ownFull
    if testing then -- a slow sweep through every state, to compare displays
        base = 0.55 + 0.45 * math.sin(t * 0.35)
        cast = base * 0.35
        boosted = base > 0.97
        inFive = (t % 9) < 5
        fiveP = (t % 9) / 5
        share = ((inFive and cast or base) ^ 2) * FULL_SHARE
        own, ownFull = LOWEST + (1 - LOWEST) * (inFive and cast or base), LOWEST + (1 - LOWEST) * base
        if t - lastGain >= 2 then lastGain, S.flash = t, 1 end
    else
        sinceRead = sinceRead + elapsed
        if sinceRead >= 0.5 then
            sinceRead = 0
            ReadRates()
            NotePeak()
        end
        cast = Lively(rate.casting)
        base, boosted = Lively(rate.base)
        inFive = startTime ~= nil
        fiveP = inFive and (t - startTime) / WINDOW or 0
        local perSecond = inFive and rate.casting or rate.base
        share = rate.max > 0 and math.min(1, math.max(0, perSecond) * 5 / rate.max) or 0
        own, ownFull = Own(perSecond), Own(rate.base)
        if perSecond > Peak() * 1.3 then boosted = true end -- well above anything you normally have
    end
    local ease = math.min(1, elapsed * 4) -- never jump
    S.cast = S.cast + (cast - S.cast) * ease
    S.base = S.base + (math.max(base, cast) - S.base) * ease
    S.now = S.now + ((inFive and cast or base) - S.now) * ease
    S.share = S.share + (share - S.share) * ease
    S.own, S.ownFull = own, ownFull -- not eased: the tide's own springs do that
    S.inFive, S.fiveP = inFive, math.min(1, fiveP)
    if S.flash > 0 then S.flash = math.max(0, S.flash - elapsed * 2) end
    local gap = math.max(1, math.min(3, gainGap))
    S.tickP = math.min(1, (t - lastGain) / gap)
    local c = boosted and GOLD or (ns.db.natureColors and ns.MOONLIGHT) or { 1, 1, 1 }
    S.r, S.g, S.b = c[1], c[2], c[3]
end

-------------------------------------------------------------------------------
--  Two-tone gauge: the building block of A, B, C, D and G
-------------------------------------------------------------------------------
local function NewGauge(parent, vertical, withSweep)
    local g = CreateFrame("Frame", nil, parent)
    g.vertical = vertical
    local bg = g:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(g)
    bg:SetColorTexture(0, 0, 0, 0.5)
    local function Bar(sub)
        local tex = g:CreateTexture(nil, "ARTWORK", nil, sub)
        if vertical then tex:SetColorTexture(1, 1, 1, 1) else tex:SetTexture(STATUSBAR) end
        return tex
    end
    g.pale, g.solid = Bar(1), Bar(2)
    if withSweep then
        g.sweep = g:CreateTexture(nil, "OVERLAY", nil, 6)
        g.sweep:SetTexture(SPARK)
        g.sweep:SetBlendMode("ADD")
        g.sweep:Hide()
    end
    return g
end

-- a texture covering the gauge from one fraction to another
local function Span(g, tex, from, to)
    if to - from < 0.004 then tex:Hide() return end
    local w, h = g:GetWidth(), g:GetHeight()
    tex:ClearAllPoints()
    if g.vertical then
        tex:SetPoint("BOTTOMLEFT", g, "BOTTOMLEFT", 0, h * from)
        tex:SetPoint("TOPRIGHT", g, "BOTTOMRIGHT", 0, h * to)
    else
        tex:SetPoint("TOPLEFT", g, "TOPLEFT", w * from, 0)
        tex:SetPoint("BOTTOMRIGHT", g, "BOTTOMLEFT", w * to, 0)
    end
    tex:Show()
end

local function GaugeUpdate(g)
    Span(g, g.solid, 0, S.cast)
    Span(g, g.pale, S.cast, S.base)
    g.solid:SetVertexColor(S.r, S.g, S.b, 0.8 + 0.2 * S.flash)
    -- the part you lose by casting: lit while you have it, dark while you don't
    g.pale:SetVertexColor(S.r, S.g, S.b, S.inFive and 0.14 or (0.42 + 0.25 * S.flash))
    if g.sweep then
        local show = S.inFive and S.fiveP < 1
        g.sweep:SetShown(show)
        if show then
            g.sweep:SetSize(10, g:GetHeight() * 2.6)
            g.sweep:ClearAllPoints()
            g.sweep:SetPoint("CENTER", g, "LEFT", g:GetWidth() * S.fiveP, 0)
            g.sweep:SetVertexColor(S.r, S.g, S.b)
        end
    end
end

-- C and H float free: drag to move while the letters are showing
local function MakeMovable(f, key, x, y)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self)
        if ns.db.manaLabels then self:StartMoving() end
    end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local cx, cy = self:GetCenter()
        local ux, uy = UIParent:GetCenter()
        if cx and ux then ns.db.manaPos[key] = { x = cx - ux, y = cy - uy } end
    end)
    local p = ns.db.manaPos[key]
    f:SetPoint("CENTER", UIParent, "CENTER", p and p.x or x, p and p.y or y)
end

local function CastBar()
    return PlayerCastingBarFrame or CastingBarFrame
end

-------------------------------------------------------------------------------
--  Tide (display T): the mana bar itself becomes water.
--
--  How far the bar is filled still shows how much mana you have. How HIGH the
--  water stands inside it shows how much is coming back:
--
--    * measured against YOUR OWN range: the bar is brim full at the highest
--      regen this character has had out of combat, half its height at your
--      lowest (what you keep while casting), and a third, lying flat and
--      still, with no regen.
--    * casting drops the level; the water sinks to it over a second or two,
--      and a faint tide mark stays at your full regen until the five seconds
--      are over. Then it rises again.
--    * while mana is coming back the surface is alive: each regen tick is
--      a gentle roll in from the left, one long slow swell crosses it, and
--      small waves come and go at random.
--
--  The water IS the bar's own fill: nothing is drawn in place of it. What is
--  drawn is the air above the water (a dim navy cover hanging from the top of
--  the bar down to the surface) and the waterline (a bright line with a soft
--  glow), both cut to the bar's fill by a mask, on a layer under the mana
--  text and the five second spark. So nothing reads mana, and the game keeps
--  drawing its own bar.
--
--  So the level can be read at any mana: a faint copy of the waterline runs
--  across the whole bar, empty part included, and a slim gauge just past the
--  bar's right end repeats it. The waterline is grey with no regen, moonlight
--  while mana comes back, gold when regen is far above normal.
--
--  The surface is a row of soft, well damped springs (each column is pulled
--  toward the level and tugs its neighbours), so it rises, falls and settles
--  like water instead of jumping like a graph.
-------------------------------------------------------------------------------
local TIDE_H = 12                       -- height of the separate channel (fallback only)
local TIDE_STEP = 1 / 60                -- the springs run at a fixed rate
-- soft springs, well damped: the water rises and falls over a second or two
-- and a ripple is a gentle roll, not a splash
local TENSION, DAMPING, SPREAD = 0.0015, 0.075, 0.25
local AIR = { 0.05, 0.08, 0.17, 0.86 }  -- the part of the bar above the water: dim navy, not black
local STILL_GREY = { 0.62, 0.65, 0.72 } -- the waterline with no regen
local WHITE = "Interface\\BUTTONS\\WHITE8X8"

-- What the mana bar itself is drawn with (fallback channel only), so the
-- water is the same stuff: file (or file id), texture coordinates, color.
local function ManaBarLook()
    local bar = ManaBar()
    local fill = bar and bar.GetStatusBarTexture and bar:GetStatusBarTexture()
    local look = { file = STATUSBAR, l = 0, r = 1, t = 0, b = 1 }
    local mana = PowerBarColor and PowerBarColor.MANA
    look.cr, look.cg, look.cb = mana and mana.r or 0.12, mana and mana.g or 0.38, mana and mana.b or 0.95
    if not fill then return look end
    local atlas = fill.GetAtlas and fill:GetAtlas()
    local info = atlas and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas)
    if info and (info.file or info.filename) then
        look.file = info.file or info.filename
        look.l, look.r, look.t, look.b = info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord
    else
        local file = fill.GetTexture and fill:GetTexture()
        if file then look.file = file end
    end
    local r, g, b = fill:GetVertexColor() -- alpha left out on purpose: it rides in the vertex color
    if type(r) == "number" and not isSecret(r) then look.cr, look.cg, look.cb = r, g, b end
    return look
end

-- Builds the tide. In the mana bar when the client can mask textures (the
-- normal case): everything is a texture of the bar itself, on a layer above
-- its fill and below its text and the five second spark, cut to the fill by a
-- mask. Otherwise a separate channel under the bar.
local function TideBuild()
    local bar = ManaBar()
    if not bar then return end
    local fill = bar.GetStatusBarTexture and bar:GetStatusBarTexture()
    local f = CreateFrame("Frame", nil, bar)
    f.cols, f.lines, f.y, f.v, f.top = {}, {}, {}, {}, {}
    f.acc, f.time, f.lastFlash = 0, 0, 0

    if fill and bar.CreateMaskTexture then
        f.inBar, f.host = true, bar
        f:SetAllPoints(bar)
        -- the mask is exactly the bar's fill: nothing of ours shows past the end of your mana
        f.mask = bar:CreateMaskTexture()
        f.mask:SetTexture(WHITE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        f.mask:SetAllPoints(fill)
    else
        f.host = f
        f:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, -1)
        f:SetPoint("TOPRIGHT", bar, "BOTTOMRIGHT", 0, -1)
        f:SetHeight(TIDE_H)
        f:SetFrameLevel(bar:GetFrameLevel() + 3)
        if f.SetClipsChildren then f:SetClipsChildren(true) end
        local bg = f:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(f)
        bg:SetColorTexture(0, 0, 0, 0.45)
    end

    f.mark = f.host:CreateTexture(nil, "ARTWORK", nil, 7)
    f.mark:SetColorTexture(1, 1, 1, 1)
    f.mark:SetHeight(1)
    f.mark:Hide()
    if f.mask then f.mark:AddMaskTexture(f.mask) end

    -- A slim gauge just past the bar's right end repeats the water level, so
    -- it can be read however little mana (and so however little water) there is.
    local gaugeBg = f:CreateTexture(nil, "BACKGROUND")
    gaugeBg:SetColorTexture(0, 0, 0, 0.6)
    gaugeBg:SetPoint("TOPLEFT", f, "TOPRIGHT", 2, 0)
    gaugeBg:SetPoint("BOTTOMLEFT", f, "BOTTOMRIGHT", 2, 0)
    gaugeBg:SetWidth(3)
    f.gauge = f:CreateTexture(nil, "ARTWORK")
    f.gauge:SetColorTexture(1, 1, 1, 1)
    f.gauge:SetPoint("BOTTOMLEFT", gaugeBg, "BOTTOMLEFT")
    f.gauge:SetWidth(3)

    f.glows, f.ghosts = {}, {}
    -- Our pieces live on the mana bar, not on this frame, so hiding the frame
    -- doesn't hide them: this does (display switched off, or the bar isn't mana).
    f.Conceal = function(self)
        self.concealed = true
        for _, col in ipairs(self.cols) do col:Hide() end
        for _, set in ipairs({ self.lines, self.glows, self.ghosts }) do
            for _, line in ipairs(set) do line:Hide() end
        end
        self.mark:Hide()
    end
    return f
end

local function TideLayout(f, n, w)
    f.n = n
    local cw = w / n
    local look = (not f.inBar) and ManaBarLook()
    for i = 1, n do
        local col = f.cols[i]
        if not col then
            col = f.host:CreateTexture(nil, "ARTWORK", nil, 6)
            if f.mask then col:AddMaskTexture(f.mask) end
            f.cols[i] = col
            f.y[i], f.v[i] = f.y[i] or 0, 0
        end
        col:ClearAllPoints()
        if f.inBar then
            -- the darkened part of the bar above the water hangs down from the top
            col:SetColorTexture(AIR[1], AIR[2], AIR[3], AIR[4])
            col:SetPoint("TOPLEFT", f, "TOPLEFT", (i - 1) * cw, 0)
        else
            -- each column is its own slice of the mana bar's texture, left to right
            col:SetTexture(look.file)
            local span = look.r - look.l
            col:SetTexCoord(look.l + span * (i - 1) / n, look.l + span * i / n, look.t, look.b)
            col:SetVertexColor(look.cr, look.cg, look.cb, 1)
            col:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", (i - 1) * cw, 0)
        end
        col:SetWidth(cw + 0.05) -- a hair of overlap: no seams between columns
    end
    for i = n + 1, #f.cols do f.cols[i]:Hide() end
    -- the surface: one line segment for every two columns
    f.segs = math.floor((n - 1) / 2)
    for _, set in ipairs({ f.lines, f.glows, f.ghosts }) do
        for s = 1, #set do set[s]:Hide() end
    end
    if f.host.CreateLine then
        local function Trace(set, s, sub, thickness, masked, additive)
            if set[s] then return end
            local line = f.host:CreateLine(nil, "ARTWORK", nil, sub)
            line:SetColorTexture(1, 1, 1, 1)
            line:SetThickness(thickness)
            if additive and line.SetBlendMode then line:SetBlendMode("ADD") end
            if masked and f.mask and line.AddMaskTexture then line:AddMaskTexture(f.mask) end
            set[s] = line
        end
        for s = 1, f.segs do
            -- across the whole bar, faint: the level where there is no water to show it
            if f.inBar then Trace(f.ghosts, s, 5, 1, false) end
            Trace(f.glows, s, 7, 3.5, true, true) -- a soft light along the surface
            Trace(f.lines, s, 7, 1.6, true)       -- the waterline itself
        end
    end
    f.tinted = nil
end

local function TideUpdate(f, elapsed)
    local w, h = f:GetWidth(), f:GetHeight()
    if not w or w < 6 then return end
    f.concealed = false
    local n = math.max(3, math.min(200, math.floor(w))) -- one column per unit of width: smooth
    if n ~= f.n then TideLayout(f, n, w) end
    local cw = w / n
    local y, v, top = f.y, f.v, f.top
    -- in the bar the water reaches the very top at your highest regen
    local level = h * (f.inBar and 1 or 0.94) * S.own
    local calm = S.own <= STILL + 0.001 -- no regen: flat, still water

    -- a regen tick: a gentle roll in from the left
    if S.flash > f.lastFlash and not calm then
        local push = 0.12 + 0.2 * S.own
        for i = 1, math.min(10, n) do v[i] = v[i] + push * (11 - i) / 10 end
    end
    f.lastFlash = S.flash

    f.acc = math.min(0.1, f.acc + (elapsed or 0))
    while f.acc >= TIDE_STEP do
        f.acc = f.acc - TIDE_STEP
        -- now and then a small wave rises (or dips) somewhere along the water
        if not calm and math.random() < 0.05 then
            local at, push = math.random(1, n), (math.random() - 0.5) * 0.3
            for i = math.max(1, at - 6), math.min(n, at + 6) do
                v[i] = v[i] + push * (1 - math.abs(i - at) / 7)
            end
        end
        for i = 1, n do
            v[i] = v[i] + TENSION * (level - y[i]) - DAMPING * v[i]
            y[i] = y[i] + v[i]
        end
        for _ = 1, 3 do -- each column drags its neighbours: carries a ripple along and keeps the surface smooth
            for i = 2, n do
                local d = SPREAD * (y[i] - y[i - 1])
                v[i - 1], y[i - 1] = v[i - 1] + d, y[i - 1] + d * 0.5
                v[i], y[i] = v[i] - d, y[i] - d * 0.5
            end
        end
    end

    -- one long, slow swell across the whole bar (not a row of waves)
    f.time = f.time + (elapsed or 0) * (0.5 + 1.2 * S.own)
    local swell = calm and 0 or (0.25 + 0.45 * S.own)
    local k = 2 * math.pi * 1.25 / n
    local sum = 0
    for i = 1, n do
        local yy = math.max(0, math.min(h, y[i] + swell * math.sin(i * k - f.time)))
        top[i] = yy
        sum = sum + y[i]
        local col = f.cols[i]
        local size = f.inBar and (h - yy) or yy -- in the bar we draw the air, not the water
        if size < 0.3 then
            col:Hide()
        else
            col:SetHeight(size)
            col:Show()
        end
    end

    -- the surface says the state too: grey and still with no regen, moonlight
    -- while mana comes back, gold when it is far above normal
    local r, g, b = S.r, S.g, S.b
    if calm then r, g, b = STILL_GREY[1], STILL_GREY[2], STILL_GREY[3] end
    local tint = r + g * 2 + b * 4
    local recolor = tint ~= f.tinted
    f.tinted = tint
    for s = 1, f.segs do
        local a, c = 2 * s - 1, 2 * s + 1
        local flat
        if f.inBar then
            flat = top[a] > h - 0.3 and top[c] > h - 0.3 -- brim full: the bar looks like itself
        else
            flat = top[a] < 0.3 and top[c] < 0.3
        end
        local x1, x2 = (a - 0.5) * cw, (c - 0.5) * cw
        for which = 1, 3 do -- ghost, glow, waterline: the same stretch of surface
            local line = (which == 1 and f.ghosts[s]) or (which == 2 and f.glows[s]) or (which == 3 and f.lines[s])
            if line then
                if flat then
                    line:Hide()
                else
                    line:SetStartPoint("BOTTOMLEFT", f, x1, top[a])
                    line:SetEndPoint("BOTTOMLEFT", f, x2, top[c])
                    if recolor then
                        line:SetVertexColor(r, g, b, (which == 1 and 0.3) or (which == 2 and (calm and 0.12 or 0.3)) or 0.95)
                    end
                    line:Show()
                end
            end
        end
    end

    -- the gauge at the bar's end follows the water's average height
    local stand = math.max(0, math.min(h, sum / n))
    f.gauge:SetShown(stand >= 0.3)
    if stand >= 0.3 then
        f.gauge:SetHeight(stand)
        f.gauge:SetVertexColor(r, g, b, 0.9)
    end

    -- tide mark: where the water stands at your full regen
    local full = math.min(h - 1, h * (f.inBar and 1 or 0.94) * S.ownFull)
    local marked = S.inFive and full > level + 1.5
    f.mark:SetShown(marked)
    if marked then
        f.mark:ClearAllPoints()
        f.mark:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, full)
        f.mark:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, full)
        f.mark:SetVertexColor(S.r, S.g, S.b, 0.3)
    end
end

-------------------------------------------------------------------------------
--  The displays. build() returns the display's frame (or nil if what it sits
--  on doesn't exist); update(frame) redraws it from S.
-------------------------------------------------------------------------------
local DISPLAYS = {
    { key = "t", name = "tide in the mana bar", update = TideUpdate, build = TideBuild },

    { key = "a", name = "strip under the mana bar", update = GaugeUpdate, build = function()
        local bar = ManaBar()
        if not bar then return end
        local g = NewGauge(bar)
        g:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, -1)
        g:SetPoint("TOPRIGHT", bar, "BOTTOMRIGHT", 0, -1)
        g:SetHeight(3)
        g:SetFrameLevel(bar:GetFrameLevel() + 3)
        return g
    end },

    { key = "b", name = "bar under the cast bar", update = GaugeUpdate, build = function()
        local bar = CastBar()
        if not bar then return end
        local g = NewGauge(UIParent, false, true)
        g:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, -16) -- clear of the spell name under the bar
        g:SetPoint("TOPRIGHT", bar, "BOTTOMRIGHT", 0, -16)
        g:SetHeight(5)
        return g
    end },

    { key = "c", name = "its own bar (drag it)", update = GaugeUpdate, build = function()
        local g = NewGauge(UIParent, false, true)
        g:SetSize(180, 8)
        MakeMovable(g, "c", 0, -150)
        return g
    end },

    { key = "d", name = "gauge beside the player frame", update = GaugeUpdate, build = function()
        local mana, health = ManaBar(), PlayerFrame and PlayerFrame.healthbar
        if not (mana and health) then return end
        local g = NewGauge(mana, true)
        g:SetPoint("TOPLEFT", health, "TOPRIGHT", 3, 0)
        g:SetPoint("BOTTOMLEFT", mana, "BOTTOMRIGHT", 3, 0)
        g:SetWidth(5)
        g:SetFrameLevel(mana:GetFrameLevel() + 3)
        return g
    end },

    { key = "e", name = "pips above the cast bar", build = function()
        local bar = CastBar()
        if not bar then return end
        local f = CreateFrame("Frame", nil, UIParent)
        f:SetSize(5 * 9 + 4 * 4, 9)
        f:SetPoint("BOTTOM", bar, "TOP", 0, 8)
        f.pips = {}
        for i = 1, 5 do
            local back = f:CreateTexture(nil, "BACKGROUND")
            back:SetTexture(CIRCLE)
            back:SetVertexColor(0, 0, 0, 0.55)
            back:SetSize(9, 9)
            back:SetPoint("LEFT", f, "LEFT", (i - 1) * 13, 0)
            local pip = f:CreateTexture(nil, "ARTWORK")
            pip:SetTexture(CIRCLE)
            pip:SetSize(7, 7)
            pip:SetPoint("CENTER", back, "CENTER")
            f.pips[i] = pip
        end
        return f
    end, update = function(f)
        for i, pip in ipairs(f.pips) do
            local at = (i - 0.5) / 5
            if S.cast >= at then
                pip:SetVertexColor(S.r, S.g, S.b, 0.85 + 0.15 * S.flash)
            elseif S.base >= at then -- yours when you aren't casting
                pip:SetVertexColor(S.r, S.g, S.b, S.inFive and 0.16 or (0.5 + 0.25 * S.flash))
            else
                pip:SetVertexColor(S.r, S.g, S.b, 0)
            end
        end
    end },

    { key = "f", name = "dial on the player portrait", build = function()
        local pf = PlayerFrame
        if not pf then return end
        local portrait = pf.portrait or (pf.PlayerFrameContainer and pf.PlayerFrameContainer.PlayerPortrait) or pf
        local f = CreateFrame("Frame", nil, pf)
        f:SetSize(22, 22)
        f:SetPoint("CENTER", portrait, "BOTTOMRIGHT", -4, 4)
        f:SetFrameLevel(pf:GetFrameLevel() + 20)
        local back = f:CreateTexture(nil, "BACKGROUND")
        back:SetTexture(CIRCLE)
        back:SetVertexColor(0, 0, 0, 0.75)
        back:SetAllPoints(f)
        -- a paused cooldown swipe is the game's own round fill
        local cd = CreateFrame("Cooldown", nil, f, "CooldownFrameTemplate")
        cd:SetPoint("TOPLEFT", f, "TOPLEFT", 2, -2)
        cd:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -2, 2)
        cd:SetDrawEdge(false)
        if cd.SetDrawBling then cd:SetDrawBling(false) end
        if cd.SetHideCountdownNumbers then cd:SetHideCountdownNumbers(true) end
        if cd.SetSwipeTexture then cd:SetSwipeTexture(CIRCLE) end
        cd:SetReverse(true) -- the swipe covers the part that has "elapsed": our fill
        f.cd = cd
        return f
    end, update = function(f)
        local cd = f.cd
        local frac = math.floor(S.now * 50 + 0.5) / 50 -- redraw only on a visible change
        local key = frac .. (S.r == GOLD[1] and S.g == GOLD[2] and "g" or "m")
        if key == f.drawn then return end
        f.drawn = key
        cd:SetSwipeColor(S.r, S.g, S.b, 0.9)
        if frac <= 0 then
            cd:Clear()
        else
            cd:SetCooldown(GetTime() - frac * 100, 100)
            if cd.Pause then cd:Pause() end
        end
    end },

    { key = "g", name = "line over Action Bar 1", update = GaugeUpdate, build = function()
        local first, last = ActionButton1, ActionButton12
        if not (first and last) then return end
        local g = NewGauge(UIParent)
        g:SetPoint("BOTTOMLEFT", first, "TOPLEFT", 0, 3)
        g:SetPoint("BOTTOMRIGHT", last, "TOPRIGHT", 0, 3)
        g:SetHeight(3)
        return g
    end },

    { key = "h", name = "tick meter near your character", build = function()
        local f = CreateFrame("Frame", nil, UIParent)
        f:SetSize(110, 6)
        local bg = f:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(f)
        bg:SetColorTexture(0, 0, 0, 0.5)
        f.fill = f:CreateTexture(nil, "ARTWORK")
        f.fill:SetTexture(STATUSBAR)
        f.fill:SetPoint("TOPLEFT", f, "TOPLEFT")
        f.fill:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT")
        MakeMovable(f, "h", 0, -70)
        return f
    end, update = function(f)
        -- fills toward the next tick; brighter the bigger the tick will be
        local on = S.now > 0.01
        f.fill:SetShown(on)
        if not on then return end
        f.fill:SetWidth(math.max(0.01, f:GetWidth() * S.tickP))
        local white = S.flash * 0.6
        f.fill:SetVertexColor(S.r + (1 - S.r) * white, S.g + (1 - S.g) * white, S.b + (1 - S.b) * white,
            0.25 + 0.75 * S.now)
    end },

    { key = "i", name = "reach marker on the mana bar", build = function()
        local bar = ManaBar()
        local barFill = bar and bar.GetStatusBarTexture and bar:GetStatusBarTexture()
        if not barFill then return end
        -- as wide as the bar, a little taller: what is drawn past the bar's end is cut off
        local f = CreateFrame("Frame", nil, bar)
        f:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, 3)
        f:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 0, -3)
        f:SetFrameLevel(bar:GetFrameLevel() + 2)
        if f.SetClipsChildren then f:SetClipsChildren(true) end
        -- Everything hangs off the right edge of the bar's own fill texture,
        -- so nothing here needs to know how much mana you have.
        f.band = f:CreateTexture(nil, "ARTWORK", nil, 1)
        f.band:SetColorTexture(1, 1, 1, 1)
        f.band:SetBlendMode("ADD")
        f.band:SetPoint("TOPLEFT", barFill, "TOPRIGHT")
        f.band:SetPoint("BOTTOMLEFT", barFill, "BOTTOMRIGHT")
        f.line = f:CreateTexture(nil, "ARTWORK", nil, 3)
        f.line:SetColorTexture(1, 1, 1, 1)
        f.line:SetWidth(2)
        f.glow = f:CreateTexture(nil, "ARTWORK", nil, 2)
        f.glow:SetTexture(SPARK)
        f.glow:SetBlendMode("ADD")
        f.fillEdge = barFill
        return f
    end, update = function(f)
        local reach = ManaBar():GetWidth() * S.share
        local on = reach >= 1.5
        f.band:SetShown(on)
        f.line:SetShown(on)
        f.glow:SetShown(on)
        if not on then return end
        f.band:SetWidth(reach)
        f.band:SetVertexColor(S.r, S.g, S.b, 0.10 + 0.10 * S.flash)
        f.line:ClearAllPoints()
        f.line:SetPoint("TOP", f.fillEdge, "TOPRIGHT", reach, 3)
        f.line:SetPoint("BOTTOM", f.fillEdge, "BOTTOMRIGHT", reach, -3)
        f.line:SetVertexColor(S.r, S.g, S.b, 0.75 + 0.25 * S.flash)
        f.glow:ClearAllPoints()
        f.glow:SetPoint("CENTER", f.fillEdge, "RIGHT", reach, 0)
        f.glow:SetSize(10, f:GetHeight() * 1.8)
        f.glow:SetVertexColor(S.r, S.g, S.b, 0.35 + 0.5 * S.flash)
    end },

    { key = "j", name = "underglow beneath the mana bar", build = function()
        local bar = ManaBar()
        if not bar then return end
        local f = CreateFrame("Frame", nil, bar)
        f:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, 0)
        f:SetPoint("TOPRIGHT", bar, "BOTTOMRIGHT", 0, 0)
        f:SetHeight(12)
        f:SetFrameLevel(bar:GetFrameLevel() + 2)
        local function Light(sub)
            local tex = f:CreateTexture(nil, "ARTWORK", nil, sub)
            tex:SetColorTexture(1, 1, 1, 1)
            tex:SetBlendMode("ADD")
            tex:SetPoint("TOPLEFT", f, "TOPLEFT")
            return tex
        end
        f.full, f.kept = Light(1), Light(2) -- your full regen; the part you keep while casting
        return f
    end, update = function(f)
        local w = f:GetWidth()
        local function Shine(tex, level, alpha)
            local on = level > 0.02 and alpha > 0.01 and CreateColor ~= nil
            tex:SetShown(on)
            if not on then return end
            tex:SetSize(w, 2 + 10 * level) -- taller with more regen
            -- bright against the bar, fading to nothing below it
            tex:SetGradient("VERTICAL", CreateColor(S.r, S.g, S.b, 0), CreateColor(S.r, S.g, S.b, alpha))
        end
        Shine(f.full, S.base, S.inFive and 0.08 or (0.30 + 0.25 * S.flash))
        Shine(f.kept, S.cast, 0.45 + 0.30 * S.flash)
    end },

    { key = "k", name = "moon beside the player frame", build = function()
        local mana, health = ManaBar(), PlayerFrame and PlayerFrame.healthbar
        if not (mana and health) then return end
        local f = CreateFrame("Frame", nil, mana)
        f:SetSize(24, 24)
        f:SetPoint("LEFT", health, "BOTTOMRIGHT", 8, 0)
        f:SetFrameLevel(mana:GetFrameLevel() + 3)
        f.halo = f:CreateTexture(nil, "BACKGROUND")
        f.halo:SetTexture(CIRCLE)
        f.halo:SetBlendMode("ADD")
        f.halo:SetPoint("CENTER")
        f.disc = f:CreateTexture(nil, "ARTWORK", nil, 1)
        f.disc:SetTexture(CIRCLE)
        f.disc:SetAllPoints(f)
        -- the unlit part: a dark disc that slides off as regen grows, cut to the moon's shape
        f.shadow = f:CreateTexture(nil, "ARTWORK", nil, 2)
        f.shadow:SetTexture(CIRCLE)
        f.shadow:SetVertexColor(0.04, 0.05, 0.09, 0.94)
        f.shadow:SetSize(24, 24)
        if f.CreateMaskTexture and f.shadow.AddMaskTexture then
            local mask = f:CreateMaskTexture()
            mask:SetTexture(CIRCLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            mask:SetAllPoints(f)
            f.shadow:AddMaskTexture(mask)
            f.masked = true
        end
        return f
    end, update = function(f)
        local size = f:GetWidth()
        f.disc:SetVertexColor(S.r, S.g, S.b, 0.95)
        if f.masked then
            -- new moon with no regen, full moon at the top of the scale
            f.shadow:ClearAllPoints()
            f.shadow:SetPoint("CENTER", f, "CENTER", -size * 1.05 * S.now, 0)
            f.shadow:SetShown(S.now < 0.99)
        else -- no masks on this client: brightness instead of phase
            f.shadow:Hide()
            f.disc:SetVertexColor(S.r, S.g, S.b, 0.12 + 0.83 * S.now)
        end
        local glow = 0.10 * S.now + 0.45 * S.flash
        local spread = size * (1.5 + 0.5 * S.flash)
        f.halo:SetSize(spread, spread)
        f.halo:SetVertexColor(S.r, S.g, S.b, glow)
        f.halo:SetShown(glow > 0.01)
    end },

    { key = "l", name = "wisps around your portrait", build = function()
        local pf = PlayerFrame
        if not pf then return end
        local portrait = pf.portrait or (pf.PlayerFrameContainer and pf.PlayerFrameContainer.PlayerPortrait)
        if not portrait then return end
        local f = CreateFrame("Frame", nil, pf)
        f:SetAllPoints(portrait)
        f:SetFrameLevel(pf:GetFrameLevel() + 20)
        f.wisps, f.turn = {}, 0
        for i = 1, 5 do
            local wisp = {}
            for t = 1, 3 do -- a head and two fading dots behind it
                local dot = f:CreateTexture(nil, "OVERLAY", nil, 4 - t)
                dot:SetTexture(CIRCLE)
                dot:SetBlendMode("ADD")
                wisp[t] = dot
            end
            f.wisps[i] = wisp
        end
        return f
    end, update = function(f, elapsed)
        local radius = f:GetWidth() / 2 + 3
        local count = S.base > 0.02 and math.max(1, math.floor(S.base * 5 + 0.5)) or 0
        local kept = S.cast > 0.02 and math.max(1, math.floor(S.cast * 5 + 0.5)) or 0
        f.turn = (f.turn + (elapsed or 0) * (0.08 + 0.45 * S.now)) % 1 -- circles faster with more regen
        for i, wisp in ipairs(f.wisps) do
            local on = i <= count
            -- the wisps you only have while not casting go dim for the five seconds
            local alpha = (i <= kept and 0.95) or (S.inFive and 0.12) or 0.6
            for t, dot in ipairs(wisp) do
                dot:SetShown(on)
                if on then
                    local angle = (f.turn + (i - 1) / count - (t - 1) * 0.022) * 2 * math.pi
                    local size = (7 - (t - 1) * 2) * (1 + 0.5 * S.flash)
                    dot:SetSize(size, size)
                    dot:ClearAllPoints()
                    dot:SetPoint("CENTER", f, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
                    dot:SetVertexColor(S.r, S.g, S.b, alpha / t)
                end
            end
        end
    end },
}

local BY_KEY = {}
for _, d in ipairs(DISPLAYS) do BY_KEY[d.key] = d end

local engine = CreateFrame("Frame")
engine:Hide()

local function Label(d)
    local f = d.frame
    if not f.label then
        f.label = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        f.label:SetPoint("LEFT", f, "RIGHT", 4, 0)
        f.label:SetText(d.key:upper())
    end
    f.label:SetShown(ns.db.manaLabels)
end

-- Build (once, out of combat) and show / hide each display to match the settings.
local function ApplyDisplays()
    local any = false
    for _, d in ipairs(DISPLAYS) do
        local want = ns.db.manaRegenFlow and ns.db.manaShow[d.key]
        if want and not d.frame and not d.failed then
            local ok, frame = pcall(d.build)
            if ok and frame then
                d.frame = frame
            else
                d.failed = ok and "nothing to attach to" or tostring(frame)
            end
        end
        if d.frame then
            d.frame:SetShown(want and true or false)
            if not want and d.frame.Conceal then d.frame:Conceal() end
            Label(d)
            any = any or want
        end
    end
    engine:SetShown(any and true or false)
end

engine:SetScript("OnUpdate", function(_, elapsed)
    UpdateState(elapsed)
    local visible = testing or ShowingMana()
    for _, d in ipairs(DISPLAYS) do
        local f = d.frame
        if f and f:IsShown() then
            f:SetAlpha(visible and 1 or 0)
            if not visible and f.Conceal and not f.concealed then f:Conceal() end
            if visible then
                local ok, err = pcall(d.update, f, elapsed)
                if not ok and not d.failed then
                    d.failed = tostring(err)
                    ns.Print("Mana display %s stopped: %s", d.key:upper(), d.failed)
                    f:Hide()
                end
            end
        end
    end
end)

-------------------------------------------------------------------------------
--  Wiring
-------------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:SetScript("OnEvent", function(_, event, _, arg2, arg3)
    if event == "UNIT_SPELLCAST_SUCCEEDED" then -- unit, castGUID, spellID
        if not CostsMana(arg3) then return end
        lastCast = GetTime()
        startTime = lastCast
        driver:Show()
    elseif event == "UNIT_POWER_UPDATE" then -- unit, power type name
        if arg2 ~= "MANA" or testing then return end
        local now = GetTime()
        if now - lastCast < 0.4 then return end -- that was the cast spending mana
        if now - lastPulse < 1.5 then return end -- regen that trickles in: one flash per tick's worth
        gainGap, lastGain, lastPulse = now - lastGain, now, now
        if (startTime and rate.casting or rate.base) > 0 then S.flash = 1 end
    else -- gear, level, leaving combat: the rates may have changed
        ReadRates()
    end
end)

function ns.RefreshManaRegen()
    if type(ns.db.manaShow) ~= "table" then -- trying them out: all on, lettered
        ns.db.manaShow, ns.db.manaLabels = {}, true
        for _, d in ipairs(DISPLAYS) do ns.db.manaShow[d.key] = true end
    end
    if type(ns.db.manaPos) ~= "table" then ns.db.manaPos = {} end
    if type(ns.db.manaPeak) ~= "table" then ns.db.manaPeak = {} end
    if (ns.db.manaSet or 1) < 2 then -- the non-bar displays arrived: show just those first
        ns.db.manaSet = 2
        for _, d in ipairs(DISPLAYS) do ns.db.manaShow[d.key] = d.key >= "i" end
    end
    if ns.db.manaSet < 3 then -- the tide was the one that was wanted: just that, no letters
        ns.db.manaSet, ns.db.manaLabels = 3, false
        for _, d in ipairs(DISPLAYS) do ns.db.manaShow[d.key] = d.key == "t" end
    end

    ev:UnregisterAllEvents()
    local sweep, flow = ns.db.manaRegenSweep, ns.db.manaRegenFlow
    if sweep or flow then
        ev:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    else
        Stop()
    end
    if flow then
        ev:RegisterUnitEvent("UNIT_POWER_UPDATE", "player")
        ev:RegisterUnitEvent("UNIT_MAXPOWER", "player")
        ev:RegisterEvent("PLAYER_REGEN_ENABLED")
        ev:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
        ReadRates()
    end
    -- some displays sit on protected frames: build them out of combat
    ns.RunOutOfCombat("manaDisplays", ApplyDisplays)
end

-- /ibui mana            list the displays
-- /ibui mana all|none   every display on / off
-- /ibui mana a c f      exactly these on
-- /ibui mana labels     letters beside the displays on / off
-- /ibui mana test       sweep through every state, to compare them
-- /ibui mana rescale    forget this character's highest regen (the tide's top)
function ns.ManaCommand(arg)
    arg = (arg or ""):lower()
    if arg == "labels" then
        ns.db.manaLabels = not ns.db.manaLabels
    elseif arg == "test" then
        testing = not testing
        ns.Print(testing and "Mana displays: test sweep on (regen rises and falls; a spell every 9 seconds). /ibui mana test stops it."
            or "Mana displays: test sweep off.")
    elseif arg == "rescale" then
        ns.db.manaPeak[PeakKey()] = nil
        ReadRates()
        NotePeak()
        return ns.Print("Tide: your highest regen is now %.1f mana per second (what you have at the moment).", Peak())
    elseif arg == "all" or arg == "none" then
        for _, d in ipairs(DISPLAYS) do ns.db.manaShow[d.key] = (arg == "all") end
    elseif arg ~= "" then
        local picked = {}
        for letter in arg:gmatch("%a") do
            if BY_KEY[letter] then picked[letter] = true end
        end
        if not next(picked) then
            return ns.Print("Mana displays: use letters a to l or t, or all / none / labels / test / rescale.")
        end
        for _, d in ipairs(DISPLAYS) do ns.db.manaShow[d.key] = picked[d.key] or false end
    end
    ns.RefreshManaRegen()
    if arg ~= "labels" and arg ~= "test" then
        ns.Print("Mana displays (/ibui mana a c = only those, all, none, labels, test, rescale):")
        for _, d in ipairs(DISPLAYS) do
            local state = ns.db.manaShow[d.key] and "|cff8fbc5aon|r" or "|cff888888off|r"
            print(("  |cffffd200%s|r  %s  %s%s"):format(d.key:upper(), state, d.name,
                d.failed and ("  |cffff5555(" .. d.failed .. ")|r") or ""))
        end
    end
end

-- for /ibui debug
function ns.ManaRegenStats()
    ReadRates()
    local failed = {}
    for _, d in ipairs(DISPLAYS) do
        if d.failed then failed[#failed + 1] = d.key .. ":" .. d.failed end
    end
    return ("mana regen: base=%.2f/s casting=%.2f/s peak=%.2f/s max=%d cast=%.2f full=%.2f now=%.2f tide=%.2f hiddenSeen=%s gainGap=%.2fs inFiveSec=%s failed=[%s]"):format(
        rate.base, rate.casting, Peak(), rate.max, S.cast, S.base, S.now, S.own, tostring(rate.hidden),
        gainGap, tostring(startTime ~= nil), table.concat(failed, "; "))
end

ns.OnLogin(ns.RefreshManaRegen)
