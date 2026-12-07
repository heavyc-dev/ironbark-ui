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
--  2. Regen strip: how MUCH mana is coming back right now. A thin bar just
--     under the mana bar (nothing is drawn over the mana text):
--       * it fills further the higher your regen
--       * inside the five second rule it shrinks to the while-casting rate
--         (mana per 5 on gear, talents that keep regen going) and a small
--         notch stays where your full regen is; with none of those it empties
--       * each time mana comes back the strip brightens for a moment, and a
--         small spark blinks at the end of your mana
--     Gold instead of moonlight means regen far above normal (drinking,
--     Innervate).
--
--     "How much" is the share of your mana pool that comes back in 5 seconds,
--     so better gear visibly fills more of the strip.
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

local FULL_SHARE = 0.08   -- 8% of the pool per 5s: the strip is full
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

-- how full to draw a rate (0..1), and whether it counts as boosted
local function Lively(perSecond)
    if rate.max <= 0 or perSecond <= 0 then return 0, false end
    local share = perSecond * 5 / rate.max
    return math.min(1, math.sqrt(share / FULL_SHARE)), share >= BOOST_SHARE
end

-- mana per second now, how full to draw it, and whether it is boosted
local function Current()
    local perSecond = startTime and rate.casting or rate.base
    return perSecond, Lively(perSecond)
end

local fx                       -- the strip under the mana bar
local fill, notch, tickSpark
local level, flash, sinceRead = 0, 0, 1
local tinted                   -- "moon" / "gold" / "white": what the textures are colored for
local lastCast, lastGain, lastPulse, gainGap = 0, 0, 0, 0
local STRIP_H = 3
local STATUSBAR = "Interface\\TargetingFrame\\UI-StatusBar"

local function Tint(boosted)
    local name = boosted and "gold" or (ns.db.natureColors and ns.MOONLIGHT and "moon") or "white"
    if name == tinted then return end
    tinted = name
    local c = boosted and GOLD or (name == "moon" and ns.MOONLIGHT) or { 1, 1, 1 }
    fill:SetVertexColor(c[1], c[2], c[3])
    notch:SetColorTexture(c[1], c[2], c[3], 1)
    tickSpark:SetVertexColor(c[1], c[2], c[3])
end

local function FlowUpdate(self, elapsed)
    local bar = ManaBar()
    sinceRead = sinceRead + elapsed
    if sinceRead >= 0.5 then
        sinceRead = 0
        ReadRates()
    end
    if not ShowingMana() then
        self:SetAlpha(0)
        return
    end
    self:SetAlpha(1)

    local _, want, boosted = Current()
    level = level + (want - level) * math.min(1, elapsed * 4) -- ease, never jump
    Tint(boosted)

    local w = self:GetWidth()
    fill:SetWidth(math.max(0.01, w * level))
    fill:SetShown(level > 0.01)
    -- inside the five second rule: a notch where your full regen would reach
    local rest = Lively(rate.base)
    notch:SetShown(startTime ~= nil and rest > level + 0.03)
    notch:ClearAllPoints()
    notch:SetPoint("LEFT", self, "LEFT", math.min(w - 1, w * rest), 0)

    -- mana just came back: the strip brightens, a spark blinks at the end of the mana
    if flash > 0 then flash = math.max(0, flash - elapsed * 2) end
    fill:SetAlpha(0.7 + 0.3 * flash)
    tickSpark:SetSize(8, bar:GetHeight() * 1.6)
    tickSpark:SetAlpha(flash * 0.8)
    tickSpark:SetShown(flash > 0)
end

local function Pulse()
    local perSecond = Current()
    if fx and perSecond > 0 then flash = 1 end
end

local function BuildFlow()
    local bar = ManaBar()
    if fx or not bar then return fx ~= nil end
    fx = CreateFrame("Frame", nil, bar)
    fx:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, -1)
    fx:SetPoint("TOPRIGHT", bar, "BOTTOMRIGHT", 0, -1)
    fx:SetHeight(STRIP_H)
    fx:SetFrameLevel(bar:GetFrameLevel() + 3)

    local bg = fx:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(fx)
    bg:SetColorTexture(0, 0, 0, 0.45)

    fill = fx:CreateTexture(nil, "ARTWORK")
    fill:SetTexture(STATUSBAR)
    fill:SetPoint("TOPLEFT", fx, "TOPLEFT")
    fill:SetPoint("BOTTOMLEFT", fx, "BOTTOMLEFT")
    fill:SetWidth(0.01)
    fill:Hide()

    notch = fx:CreateTexture(nil, "OVERLAY")
    notch:SetSize(1, STRIP_H)
    notch:SetAlpha(0.6)
    notch:Hide()

    -- The end of your mana is the right edge of the bar's own fill texture:
    -- anchoring to it needs no knowledge of how much mana that is.
    tickSpark = fx:CreateTexture(nil, "OVERLAY", nil, 6)
    tickSpark:SetTexture(SPARK)
    tickSpark:SetBlendMode("ADD")
    local barFill = bar.GetStatusBarTexture and bar:GetStatusBarTexture()
    tickSpark:SetPoint("CENTER", barFill or bar, "RIGHT")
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
