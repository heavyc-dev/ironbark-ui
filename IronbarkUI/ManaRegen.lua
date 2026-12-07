-------------------------------------------------------------------------------
--  Ironbark UI - mana regeneration on the player mana bar
--
--  Two things, both drawn on the game's own mana bar:
--
--  1. Five second rule spark. Spirit regen stops when a spell that costs mana
--     finishes casting and resumes 5 seconds later. Each such cast starts (or
--     restarts) a spark that slides left to right across the bar over those
--     5 seconds.
--
--  2. Regen flow: how MUCH mana is coming back right now.
--       * soft streaks drift along the filled part of the bar; more of them,
--         faster and brighter the higher the regen
--       * the filled part carries a faint glow with a bright top and bottom
--         edge, in the same steps
--       * each time mana comes back, the newest sliver of the bar flashes,
--         drawn as wide as the mana a tick gives
--     Inside the five second rule the flow drops to the while-casting rate
--     (mana per 5 on gear, talents that keep regen going) instead of
--     stopping; with none of those it goes still. Gold instead of moonlight
--     means regen far above normal (drinking, Innervate).
--
--     "How much" is the share of your mana pool that comes back in 5 seconds,
--     so better gear visibly livens the bar.
--
--  Mana is a SECRET value in combat on this client, so nothing here reads
--  mana. The fill's edge is found by anchoring to the bar's own fill texture;
--  the regen rates and maximum mana are remembered from the last time they
--  could be read (they can go secret in combat too).
-------------------------------------------------------------------------------
local _, ns = ...

local _, CLASS = UnitClass("player")
if CLASS == "WARRIOR" or CLASS == "ROGUE" then return end

local MANA = Enum.PowerType.Mana
local WINDOW = 5
local SPARK = "Interface\\CastingBar\\UI-CastingBar-Spark"
local isSecret = issecretvalue or function() return false end

local FULL_SHARE = 0.08   -- 8% of the pool per 5s: the flow is at its liveliest
local BOOST_SHARE = 0.10  -- beyond this it turns gold
local TICK_SECONDS = 2    -- a regen tick's worth of mana, for the flash width
local GOLD = { 1.00, 0.82, 0.30 }
local MAX_STREAKS = 4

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
--  Regen flow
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

-- mana per second now, how lively to draw it (0..1), and whether it is boosted
local function Current()
    local perSecond = startTime and rate.casting or rate.base
    if rate.max <= 0 or perSecond <= 0 then return 0, 0, false end
    local share = perSecond * 5 / rate.max
    return perSecond, math.min(1, math.sqrt(share / FULL_SHARE)), share >= BOOST_SHARE
end

local fx              -- frame over the bar that drives the flow
local clip            -- frame sized by the bar's fill; clips what's drawn in it
local glow, top, bottom, pulse, tickSpark
local streaks = {}
local level, phase = 0, 0      -- smoothed liveliness; streak travel
local pulseAlpha, sinceRead = 0, 1
local tinted                   -- "moon" / "gold" / "white": what the textures are colored for
local lastCast, lastGain, lastPulse, gainGap = 0, 0, 0, 0

local function Tint(boosted)
    local name = boosted and "gold" or (ns.db.natureColors and ns.MOONLIGHT and "moon") or "white"
    if name == tinted then return end
    tinted = name
    local c = boosted and GOLD or (name == "moon" and ns.MOONLIGHT) or { 1, 1, 1 }
    local r, g, b = c[1], c[2], c[3]
    for _, tex in ipairs({ glow, top, bottom, pulse }) do tex:SetColorTexture(r, g, b, 1) end
    tickSpark:SetVertexColor(r, g, b)
    for _, s in ipairs(streaks) do
        s:SetColorTexture(1, 1, 1, 1)
        -- a comet: bright leading edge on the right, fading tail behind it
        if s.SetGradient and CreateColor then
            s:SetGradient("HORIZONTAL", CreateColor(r, g, b, 0), CreateColor(r, g, b, 1))
        else
            s:SetVertexColor(r, g, b)
        end
    end
end

local function FlowUpdate(_, elapsed)
    local bar = ManaBar()
    sinceRead = sinceRead + elapsed
    if sinceRead >= 0.5 then
        sinceRead = 0
        ReadRates()
    end
    if not ShowingMana() then
        clip:Hide()
        tickSpark:Hide()
        return
    end
    clip:Show()

    local _, want, boosted = Current()
    level = level + (want - level) * math.min(1, elapsed * 4) -- ease, never jump
    Tint(boosted)

    local w, h = bar:GetWidth(), bar:GetHeight()
    glow:SetAlpha(0.03 + 0.13 * level)
    local edge = level > 0.01 and (0.12 + 0.45 * level) or 0
    top:SetAlpha(edge)
    bottom:SetAlpha(edge)

    -- streaks: 1 to 4 of them, evenly spaced, travelling left to right
    local count = level > 0.02 and math.min(MAX_STREAKS, 1 + math.floor(level * (MAX_STREAKS - 1) + 0.5)) or 0
    local sw = w * 0.22
    phase = (phase + elapsed * (0.12 + 0.5 * level)) % 1
    for i, s in ipairs(streaks) do
        if i <= count then
            local at = (phase + (i - 1) / count) % 1
            s:SetSize(sw, math.max(1, h - 2))
            s:ClearAllPoints()
            s:SetPoint("LEFT", bar, "LEFT", at * (w + sw) - sw, 0)
            s:SetAlpha(0.10 + 0.28 * level)
            s:Show()
        else
            s:Hide()
        end
    end

    -- the flash on the newest sliver of mana fades out on its own
    if pulseAlpha > 0 then
        pulseAlpha = math.max(0, pulseAlpha - elapsed * 1.8)
        pulse:SetAlpha(pulseAlpha)
        tickSpark:SetAlpha(pulseAlpha)
        tickSpark:SetSize(10, h * 2)
        tickSpark:SetShown(pulseAlpha > 0)
        pulse:SetShown(pulseAlpha > 0)
    end
end

-- Mana just came back: flash a sliver as wide as one tick's worth of mana,
-- ending at the fill's edge.
local function Pulse()
    local bar = ManaBar()
    local perSecond = Current()
    if not (fx and bar and perSecond > 0 and rate.max > 0) then return end
    local w = bar:GetWidth()
    local width = math.max(3, math.min(w * 0.3, w * perSecond * TICK_SECONDS / rate.max))
    pulse:SetWidth(width)
    pulseAlpha = 0.45 + 0.45 * level
end

local function BuildFlow()
    local bar = ManaBar()
    if fx or not bar then return fx ~= nil end
    fx = CreateFrame("Frame", nil, bar)
    fx:SetAllPoints(bar)
    fx:SetFrameLevel(bar:GetFrameLevel() + 1)

    -- Sized by the bar's own fill texture, so it always ends where the mana
    -- does without anything here knowing how much mana that is.
    clip = CreateFrame("Frame", nil, fx)
    local fill = bar.GetStatusBarTexture and bar:GetStatusBarTexture()
    clip:SetAllPoints(fill or bar)
    if clip.SetClipsChildren then clip:SetClipsChildren(true) end

    glow = clip:CreateTexture(nil, "ARTWORK", nil, 1)
    glow:SetAllPoints(clip)
    top = clip:CreateTexture(nil, "ARTWORK", nil, 3)
    top:SetPoint("TOPLEFT", clip, "TOPLEFT")
    top:SetPoint("TOPRIGHT", clip, "TOPRIGHT")
    top:SetHeight(1)
    bottom = clip:CreateTexture(nil, "ARTWORK", nil, 3)
    bottom:SetPoint("BOTTOMLEFT", clip, "BOTTOMLEFT")
    bottom:SetPoint("BOTTOMRIGHT", clip, "BOTTOMRIGHT")
    bottom:SetHeight(1)
    pulse = clip:CreateTexture(nil, "ARTWORK", nil, 4)
    pulse:SetPoint("TOPRIGHT", clip, "TOPRIGHT")
    pulse:SetPoint("BOTTOMRIGHT", clip, "BOTTOMRIGHT")
    pulse:SetWidth(3)
    pulse:Hide()
    for i = 1, MAX_STREAKS do
        streaks[i] = clip:CreateTexture(nil, "ARTWORK", nil, 2)
        streaks[i]:Hide()
    end
    for _, tex in ipairs({ glow, top, bottom, pulse, unpack(streaks) }) do tex:SetBlendMode("ADD") end

    -- the bright point at the fill's edge may stick out past it: not clipped
    tickSpark = fx:CreateTexture(nil, "OVERLAY", nil, 6)
    tickSpark:SetTexture(SPARK)
    tickSpark:SetBlendMode("ADD")
    tickSpark:SetPoint("CENTER", clip, "RIGHT")
    tickSpark:Hide()

    Tint(false)
    fx:SetScript("OnUpdate", FlowUpdate)
    return true
end

local function ShowFlow(on)
    if on then
        -- built out of combat (the player frame is protected); kept after that
        ns.RunOutOfCombat("manaFlow", function()
            if ns.db.manaRegenFlow and BuildFlow() then
                ReadRates()
                fx:Show()
            end
        end)
    elseif fx then
        fx:Hide()
    end
end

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
        if arg2 ~= "MANA" or not ns.db.manaRegenFlow then return end
        local now = GetTime()
        if now - lastCast < 0.4 then return end -- that was the cast spending mana
        gainGap, lastGain = now - lastGain, now
        if now - lastPulse < 1.5 then return end -- regen that trickles in: one flash per tick's worth
        lastPulse = now
        Pulse()
    else -- gear, level, auras, leaving combat: the rates may have changed
        ReadRates()
    end
end)

function ns.RefreshManaRegen()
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
    end
    ShowFlow(flow)
end

-- for /ibui debug
function ns.ManaRegenStats()
    ReadRates()
    local perSecond, lively, boosted = Current()
    return ("mana regen: base=%.2f/s casting=%.2f/s max=%d now=%.2f/s level=%.2f boosted=%s hiddenSeen=%s gainGap=%.2fs built=%s inFiveSec=%s"):format(
        rate.base, rate.casting, rate.max, perSecond, lively, tostring(boosted), tostring(rate.hidden),
        gainGap, tostring(fx ~= nil), tostring(startTime ~= nil))
end

ns.OnLogin(ns.RefreshManaRegen)
