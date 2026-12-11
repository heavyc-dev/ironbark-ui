-------------------------------------------------------------------------------
--  Ironbark UI - immersive mode (/ibui immersive, or its key binding)
--
--  A second way to play with the same layout: the camera moves in over your
--  shoulder and the interface shrinks to one strip at the bottom middle.
--    * Camera: the game's own over-the-shoulder camera settings, and a closer
--      zoom. What they were before is saved and put back on leaving.
--    * One row of buttons: Action Bar 1. The Shift and Ctrl rows show only
--      while that key is held (or under the mouse, or while you drag a spell).
--    * Your health and mana: two slim bars just above that row, health to
--      the left of the middle and mana to the right, in place of your own
--      frame. They are drawn like the game's nameplates (their bar art,
--      backing and font), to match the target's plate at the top.
--      Heals on their way show past the health bar's fill, and the mana
--      a spell you are casting will cost is marked on the mana bar. Your
--      HoT icons (and the shaman's shock timer) sit above the health bar,
--      and your swing timers and cast bar are centered just above the pair.
--    * Target: its own nameplate, moved to the top middle like a boss bar
--      (or, with that option off or while the target has no plate, a wide
--      party-style block), in place of the
--      target frame; the plate over the target's head
--      is hidden (the others stay).
--    * All of those show in combat, with a target, or while health or mana
--      isn't full, and fade a few seconds later.
--    * Micro menu, bags, buffs, quest tracker: under the mouse only.
--      Chat: hidden the way auto-hide does it.
--    * The minimap and the XP bar stay as they are.
--  Party, raid and focus frames, cast bars and nameplates are left alone too.
--  Showing and hiding is alpha only, so switching works in combat too (the
--  nameplate setting waits for the fight's end).
-------------------------------------------------------------------------------
local _, ns = ...

local isSecret = issecretvalue or function() return false end

local LINGER = 4          -- seconds a group stays after its reason is gone
local FADE_IN, FADE_OUT = 0.15, 0.6
local ZOOM = 6            -- camera distance in immersive mode (yards)
local BARS = "IronbarkImmersiveBars"
local BAR_H, BAR_GAP = 20, 40 -- the bars' height; the space between them
local Abbrev = AbbreviateNumbers or function(v) return v end
local TARGET_W, TARGET_H = 440, 66 -- the target's block at the top middle

-- wake: the reason (see Engaged) a group shows without the mouse;
-- never: not under the mouse either; linger: its own time to stay
local GROUPS = {
    { wake = "engaged", frames = { "MainActionBar", "MainMenuBar", "StanceBar", "PetActionBar",
        "GamepadMainActionBarFrame", BARS, "IronbarkImmersiveTarget", "IronbarkImmersivePlate", "IronbarkImmersiveGhost" } },
    { wake = "shift", linger = 0.2, frames = { "MultiBarBottomLeft" } },
    { wake = "ctrl", linger = 0.2, frames = { "MultiBarBottomRight" } },
    { wake = "drag", frames = { "MultiBarRight", "MultiBarLeft", "MultiBar5", "MultiBar6", "MultiBar7" } },
    { never = true, frames = { "PlayerFrame", "IronbarkUISelfCircle", "IronbarkUIPet",
        "TargetFrame", "IronbarkUITargetCircle", "IronbarkUIToT" } },
    { frames = { "MicroMenuContainer", "BagsBar", "IronbarkBagBarToggle" } },
    { frames = { "BuffFrame", "DebuffFrame" } },
    { frames = { "IronbarkQuestTracker", "IronbarkQuestItems", "ObjectiveTrackerFrame" } },
}

-- the game's "action camera" settings (experimental: it asks once before
-- using them unless that question is switched off, see CameraOn)
local CAMERA = {
    test_cameraOverShoulder = "1.5",   -- you stand left of the middle
    test_cameraDynamicPitch = "1",     -- and lower, so the view ahead is open
    -- the game's motion-sickness options (Accessibility; the first is on by
    -- default) switch the two above off while they are on
    CameraKeepCharacterCentered = "0",
    CameraReduceUnexpectedMovement = "0",
}

function ns.ImmersiveOn() return ns.db and ns.db.immersive and true or false end
local function HudWanted() return ns.ImmersiveOn() and ns.db.immersiveHud and true or false end

-------------------------------------------------------------------------------
--  Camera
-------------------------------------------------------------------------------
local function ZoomTo(yards)
    if not (GetCameraZoom and CameraZoomIn and CameraZoomOut) then return end
    local cur = GetCameraZoom()
    if type(cur) ~= "number" or type(yards) ~= "number" then return end
    if cur > yards + 0.1 then CameraZoomIn(cur - yards)
    elseif cur < yards - 0.1 then CameraZoomOut(yards - cur) end
end

-- on: remember what the camera was (once) and move it in; fresh = the mode
-- was just switched on (not a login with it already on), so zoom as well
local function CameraOn(fresh)
    if not ns.db.immersiveCamera then return end
    local saved = ns.db.immersiveSaved
    if not saved then
        saved = { cvars = {} }
        saved.zoom = GetCameraZoom and GetCameraZoom() or nil
        ns.db.immersiveSaved = saved
        fresh = true
    end
    saved.cvars = saved.cvars or {}
    for name in pairs(CAMERA) do -- (also a setting added since it was saved)
        if saved.cvars[name] == nil then saved.cvars[name] = GetCVar(name) end
    end
    -- the game's "experimental camera" question, every login
    if UIParent then pcall(UIParent.UnregisterEvent, UIParent, "EXPERIMENTAL_CVAR_CONFIRMATION_NEEDED") end
    local missing
    for name, value in pairs(CAMERA) do
        if GetCVar(name) == nil then missing = true else pcall(SetCVar, name, value) end
    end
    if fresh then pcall(ZoomTo, math.min(ZOOM, saved.zoom or ZOOM)) end
    return missing
end

local function CameraOff()
    local saved = ns.db.immersiveSaved
    if not saved then return end
    ns.db.immersiveSaved = nil
    for name, value in pairs(saved.cvars or {}) do pcall(SetCVar, name, value) end
    if saved.zoom then pcall(ZoomTo, saved.zoom) end
end

-------------------------------------------------------------------------------
--  Health and mana: two slim bars above the button row
-------------------------------------------------------------------------------
-- Game settings the interface part changes; what they were is saved and put
-- back on leaving. (They can't change in combat: that waits for its end.)
local HUD_CVARS = {
    nameplateSelectedAlpha = "0", -- your target's own nameplate: the bar at the top shows it
}

local function HudCVars()
    ns.RunOutOfCombat("immersivePlates", function()
        local saved = ns.db.immersivePlates
        if type(saved) == "string" then saved = { nameplateShowEnemies = saved } end -- as first saved
        local on = HudWanted()
        if saved then
            -- everything back when leaving; settings this version no longer changes, always
            for name, value in pairs(saved) do
                if not (on and HUD_CVARS[name]) then
                    pcall(SetCVar, name, value)
                    saved[name] = nil
                end
            end
        end
        if not on then
            ns.db.immersivePlates = nil
            return
        end
        saved = saved or {}
        for name, value in pairs(HUD_CVARS) do
            local cur = GetCVar(name)
            if cur ~= nil then
                if saved[name] == nil then saved[name] = cur end
                pcall(SetCVar, name, value)
            end
        end
        ns.db.immersivePlates = saved
    end)
end

local bars
-- the party blocks' measures (PartyBlocks.lua): one bar on its own, and a
-- whole block (name plate, health, power)
local ONE = { edge = 3, seam = 0, outline = 12, plate = false }
local BLOCK = { edge = 3, seam = 5, outline = 12, plate = true, powerShare = 0.22 }

-- text goes on this, over a block's outlines
local function Top(f)
    local t = CreateFrame("Frame", nil, f)
    t:SetAllPoints()
    t:SetFrameLevel(f:GetFrameLevel() + 8)
    t:EnableMouse(false)
    return t
end

-- a bar's number, in the font the game's own bar text uses
local function BarText(top, bar)
    local t = top:CreateFontString(nil, "OVERLAY", TextStatusBarText and "TextStatusBarText" or "GameFontHighlightSmall")
    t:SetPoint("CENTER", bar, "CENTER", 0, 0)
    return t
end

-- One bar, drawn like a nameplate's health bar where the client has that
-- art (so your bars match the target's plate at the top); else by the code
-- that draws the party blocks. Returns the status bar; bar.block is its frame.
local PlateScale -- (below, with the target's plate)

-- how tall the health bar of the target's plate at the top is on screen, in
-- interface units: your own bars are made the same (nil: can't be told)
local function PlateBarHeight()
    local ok, h = pcall(function() return NamePlateSetupOptions.healthBarHeight * PlateScale() end)
    if ok and type(h) == "number" and h >= 6 and h <= 60 then return h end
end

local PLATE_BAR, PLATE_BG = "UI-HUD-CoolDownManager-Bar", "UI-HUD-CoolDownManager-Bar-BG"

-- the game's nameplate art is in this client
local function PlateArt()
    local ok, info = pcall(function() return C_Texture.GetAtlasInfo(PLATE_BAR) end)
    return ok and info ~= nil
end

local function NewBar(parent)
    local K = ns.BlockKit
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(200, BAR_H + 2 * ONE.edge)
    f:EnableMouse(false)
    local bar = CreateFrame("StatusBar", nil, f)
    bar:EnableMouse(false)
    if PlateArt() then
        -- as the game draws a nameplate's health bar (and so the target's,
        -- at the top): its bar art over its dark backing, its font
        bar:SetPoint("TOPLEFT", f, "TOPLEFT", ONE.edge, -ONE.edge)
        bar:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -ONE.edge, ONE.edge)
        bar:SetStatusBarTexture(PLATE_BAR)
        local bg = bar:CreateTexture(nil, "BACKGROUND")
        bg:SetAtlas(PLATE_BG)
        bg:SetPoint("TOPLEFT", bar, "TOPLEFT", -2, 3)
        bg:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 6, -6)
        bar.text = Top(f):CreateFontString(nil, "OVERLAY",
            SystemFont_NamePlate_Outlined and "SystemFont_NamePlate_Outlined" or "GameFontHighlightSmall")
        bar.text:SetPoint("CENTER", bar, "CENTER", 0, 0)
        pcall(bar.text.SetTextHeight, bar.text, 13)
        bar.plateArt = true
    else
        -- without it: the party blocks' look
        local m = { st = ONE, edge = ONE.edge, seam = 0, plate = 0, health = BAR_H, power = 0 }
        K.Decorate(f, m)
        K.PlaceBars(f, bar, nil, m)
        bar.text = BarText(Top(f), bar)
    end
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(1)
    bar.block = f
    return bar
end

-- a unit's health bar color, as on the other Ironbark frames: players in
-- their class color, everyone else in the game's hostile / neutral /
-- friendly color, grey once dead
local function HealthColor(bar, unit)
    local okP, isPlayer = pcall(UnitIsPlayer, unit)
    local okD, dead = pcall(UnitIsDeadOrGhost, unit)
    local class
    if okP and not isSecret(isPlayer) and isPlayer then
        local ok, _, token = pcall(UnitClass, unit)
        if ok and token and not isSecret(token) then class = token end
    end
    local cc = class and ((C_ClassColor and C_ClassColor.GetClassColor(class)) or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]))
    if okD and not isSecret(dead) and dead then
        bar:SetStatusBarColor(0.5, 0.5, 0.5)
    elseif cc then
        bar:SetStatusBarColor(cc.r, cc.g, cc.b)
    elseif not pcall(function() bar:SetStatusBarColor(UnitSelectionColor(unit)) end) then
        bar:SetStatusBarColor(0.9, 0.1, 0.1)
    end
    return class
end

-- a unit's power onto a bar, in that power's color; returns its type
local function PowerOf(bar, unit)
    local ok, pType, token = pcall(UnitPowerType, unit)
    if not ok or isSecret(pType) then pType, token = 0, "MANA" end
    if isSecret(token) then token = nil end
    bar:SetStatusBarColor(ns.BlockKit.PowerColor(token or "MANA"))
    return pType
end

-- A unit's health / power onto a bar. As a percent from the game where it
-- offers one (that works on hidden values, as the party circles do); else
-- the plain numbers, each call on its own so one refusal doesn't stop the other.
local SCALE100 = CurveConstants and CurveConstants.ScaleTo100

local function FeedHealth(bar, unit)
    if UnitHealthPercent and SCALE100 and pcall(function()
        local v = UnitHealthPercent(unit, true, SCALE100)
        bar:SetMinMaxValues(0, 100)
        bar:SetValue(v)
    end) then
        return
    end
    pcall(function() bar:SetMinMaxValues(0, UnitHealthMax(unit)) end)
    pcall(function() bar:SetValue(UnitHealth(unit)) end)
end

local function FeedPower(bar, unit, pType)
    if UnitPowerPercent and SCALE100 and pcall(function()
        local v = UnitPowerPercent(unit, pType, false, SCALE100)
        bar:SetMinMaxValues(0, 100)
        bar:SetValue(v)
    end) then
        return
    end
    pcall(function() bar:SetMinMaxValues(0, UnitPowerMax(unit, pType)) end)
    pcall(function() bar:SetValue(UnitPower(unit, pType)) end)
end

-- a light look again a few times a second while a bar is up, for anything
-- the events missed
local function Poll(frame, fn)
    local t = 0
    frame:SetScript("OnUpdate", function(_, elapsed)
        t = t + elapsed
        if t < 0.2 then return end
        t = 0
        fn()
    end)
end

-- A second bar riding on a bar's fill edge, on the same scale and clipped to
-- the bar, so the game's values go in as they are (no sums):
--   "after": from the fill's end onward (heals on their way; a bar that
--     fills left to right)
--   "inside": from the fill's end back into it (what a cast will cost; a
--     bar that fills right to left)
local function Rider(bar, how, r, g, b, a)
    if not bar.clip then
        bar.clip = CreateFrame("Frame", nil, bar)
        bar.clip:SetAllPoints()
        bar.clip:SetClipsChildren(true)
        bar.clip:EnableMouse(false)
    end
    local rider = CreateFrame("StatusBar", nil, bar.clip)
    if bar.plateArt then
        rider:SetStatusBarTexture(PLATE_BAR)
    elseif ns.BlockKit and ns.BlockKit.BAR then
        rider:SetStatusBarTexture(ns.BlockKit.BAR)
    end
    rider:SetStatusBarColor(r, g, b, a)
    rider:SetMinMaxValues(0, 1)
    rider:SetValue(0)
    rider:EnableMouse(false)
    rider:SetFrameLevel(bar:GetFrameLevel() + 1) -- over the fill, under the edge
    rider.how = how
    bar:HookScript("OnSizeChanged", function(_, w) rider:SetWidth(w) end)
    rider:SetWidth(math.max(1, bar:GetWidth() or 1))
    return rider
end

-- (again whenever the bar's fill texture is set: the edge to ride on)
local function AnchorRider(bar, rider)
    if not rider then return end
    local fill = bar:GetStatusBarTexture()
    if not fill then return end
    local to = rider.how == "after" and "RIGHT" or "LEFT"
    rider:ClearAllPoints()
    rider:SetPoint("TOPLEFT", fill, "TOP" .. to, 0, 0)
    rider:SetPoint("BOTTOMLEFT", fill, "BOTTOM" .. to, 0, 0)
end

-- heals on their way to a unit, onto its bar's rider
local function FeedHeal(bar, unit)
    local rider = bar.heal
    if not rider then return end
    pcall(function() rider:SetMinMaxValues(0, UnitHealthMax(unit)) end)
    local ok = pcall(function()
        local v = UnitGetIncomingHeals(unit)
        if not isSecret(v) and type(v) ~= "number" then v = 0 end
        rider:SetValue(v)
    end)
    if not ok then rider:SetValue(0) end
end

-- above Action Bar 1 (the top row of the stack) and as wide; with the
-- controller HUD up instead, a fixed spot above the bottom middle
local function PlaceBars()
    if not bars then return end
    local bar = MainActionBar or MainMenuBar
    local ok, w = pcall(function() return bar and bar:IsShown() and bar:GetWidth() end)
    local tall = PlateBarHeight() or BAR_H
    local key = ((ok and w) and ("bar" .. math.floor(w)) or "free") .. ":" .. math.floor(tall * 10)
    if bars.placed == key then return end
    bars.placed = key
    bars:ClearAllPoints()
    if ok and w then
        bars:SetPoint("BOTTOM", bar, "TOP", 0, 14)
    else
        w = 520
        bars:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, UIParent:GetHeight() * 0.24)
    end
    w = math.max(420, w * 1.15) -- a little past the row's ends
    local h = tall + 2 * ONE.edge
    bars:SetSize(w, h)
    local each = (w - BAR_GAP) / 2
    bars.health.block:SetSize(each, h)
    bars.power.block:SetSize(each, h)
    for _, b in ipairs({ bars.health, bars.power }) do -- numbers sized to the bar, as on a plate
        if b.plateArt then pcall(b.text.SetTextHeight, b.text, math.max(9, tall * 0.7)) end
    end
    if ns.PlaceHots then C_Timer.After(0, ns.PlaceHots) end -- the HoT row follows
end

-- what the spell you are casting costs of the power your bar shows (it may be
-- a hidden value; nil: nothing, or it can't be read)
local castCost
local function CostOf(spellID)
    local pType = UnitPowerType("player")
    if isSecret(pType) then return nil end
    local costs = C_Spell and C_Spell.GetSpellPowerCost and C_Spell.GetSpellPowerCost(spellID)
    for _, c in ipairs(costs or {}) do
        if not isSecret(c.type) and c.type == pType then return c.cost end
    end
end

-- Your cast bar in immersive mode: one of the game's own cast bars, made
-- for this mode and shown for "player", centered just above the health /
-- mana pair, so a cast reads in the same strip as everything else. The usual
-- cast bar stays where the layout has it (your own and the target's frame
-- hang from it) and is kept see-through meanwhile.
local cast

local function BuildCast(parent)
    if cast ~= nil then return cast end
    cast = false
    for _, tmpl in ipairs({ "CastingBarFrameTemplate", "SmallCastingBarFrameTemplate" }) do
        local ok, bar = pcall(CreateFrame, "StatusBar", nil, parent, tmpl)
        if ok and bar and bar.SetUnit then
            bar:ClearAllPoints()
            bar:SetPoint("BOTTOM", parent, "TOP", 0, 30) -- (the swing timers sit under it)
            if pcall(bar.SetUnit, bar, "player", true, false) then
                if ns.HookOtherCastBar then pcall(ns.HookOtherCastBar, bar) end
                cast = bar
                break
            end
            bar:Hide()
        end
    end
    return cast
end

-- the mode's own cast bar is in use (Theme.lua: no "always shown" outline then)
function ns.ImmersiveCast()
    return (cast and HudWanted()) and true or false
end

-- Swing timers in immersive mode: thin bars between the health / mana pair
-- and the cast bar, one per weapon in use (main hand; off hand or ranged
-- above it), in the art of the game's own swing timer. They run off the
-- game's PLAYER_SWING event (how long this swing takes, and which weapon),
-- fill over that time and go a moment after. The game's own swing timer
-- bars (an Edit Mode element, if you have them on) are kept see-through
-- meanwhile, like the usual cast bar.
local SWING_W, SWING_H = 150, 6
local SWINGS = { -- by Enum.PlayerSwingType
    [0] = { art = "ui-swingtimerbar-filling-mainhand", y = 5 },
    [1] = { art = "ui-swingtimerbar-filling-offhand", y = 5 + SWING_H + 3 },
    [2] = { art = "ui-swingtimerbar-filling-ranged", y = 5 + SWING_H + 3 },
}
local swings

local function SwingTick(bar)
    if not bar.start then
        bar:Hide()
        return
    end
    local left
    if bar.plain then
        local done = GetTime() - bar.start
        bar:SetValue(math.min(done, bar.dur))
        left = bar.dur - done
    else -- (a hidden length: the bar fills, and goes when the fight does)
        pcall(bar.SetValue, bar, GetTime() - bar.start)
        left = UnitAffectingCombat("player") and 1 or -1
    end
    if left < -0.4 then bar:Hide() end
end

local function BuildSwings(parent)
    if swings then return end
    swings = {}
    for kind, spec in pairs(SWINGS) do
        local bar = CreateFrame("StatusBar", nil, parent)
        bar:SetSize(SWING_W, SWING_H)
        bar:SetPoint("BOTTOM", parent, "TOP", 0, spec.y)
        bar:EnableMouse(false)
        local bg = bar:CreateTexture(nil, "BACKGROUND")
        bg:SetPoint("TOPLEFT", -2, 2)
        bg:SetPoint("BOTTOMRIGHT", 2, -2)
        if not pcall(bg.SetAtlas, bg, "ui-swingtimerbar-background") then bg:SetColorTexture(0, 0, 0, 0.6) end
        if not pcall(bar.SetStatusBarTexture, bar, spec.art) or not bar:GetStatusBarTexture() then
            bar:SetStatusBarTexture(ns.BlockKit.BAR)
            bar:SetStatusBarColor(0.9, 0.85, 0.7)
        end
        bar:SetMinMaxValues(0, 1)
        bar:SetValue(0)
        bar:SetScript("OnUpdate", SwingTick)
        bar:Hide()
        swings[kind] = bar
    end
    local f = CreateFrame("Frame", nil, parent)
    f:SetScript("OnEvent", function(_, _, dur, kind)
        if not (HudWanted() and ns.db.immersiveSwing) then return end
        local bar = not isSecret(kind) and swings[kind or 0]
        if not bar then return end
        bar.start = GetTime()
        bar.plain = not isSecret(dur) and type(dur) == "number" and dur > 0
        bar.dur = bar.plain and dur or nil
        if not pcall(bar.SetMinMaxValues, bar, 0, dur) then return end
        bar:SetValue(0)
        bar:Show()
    end)
    pcall(f.RegisterEvent, f, "PLAYER_SWING")
end

-- the usual cast bar and the game's swing timer bars: see-through while ours
-- are up (the cast bar only fades out when it has something to fade), as
-- they were when the mode ends
local QUIET = { "PlayerCastingBarFrame", "CastingBarFrame", "SwingTimerMainHandFrame", "SwingTimerOffHandFrame",
    "SwingTimerRangedFrame" }

local function QuietCast(on)
    for i, name in ipairs(QUIET) do
        local f = _G[name]
        -- (the cast bar: only with ours built; the swing bars: only with ours in use)
        local mine = (i <= 2 and cast) or (i > 2 and swings and ns.db.immersiveSwing)
        if f and (mine or f.__ibuiQuietAlpha) then
            pcall(function()
                local a = f:GetAlpha()
                if on and mine then
                    if a ~= 0 then
                        f.__ibuiQuietAlpha = a
                        f:SetAlpha(0)
                    end
                elseif f.__ibuiQuietAlpha then
                    if a == 0 then f:SetAlpha(f.__ibuiQuietAlpha) end
                    f.__ibuiQuietAlpha = nil
                end
            end)
        end
    end
end

-- where your own HoT row goes while the interface part is on (nil: under
-- your own frame, as usual)
function ns.ImmersiveHotAnchor()
    if bars and bars:IsShown() and HudWanted() then return bars.hotSpot end
end

local function UpdateBars()
    if not bars or not bars:IsShown() then return end
    -- health in your class color with class colors on, else the game's
    -- green; power in its own color
    if ns.db.classColors then HealthColor(bars.health, "player") else bars.health:SetStatusBarColor(0, 1, 0) end
    local pType = PowerOf(bars.power, "player")
    -- (the bars and numbers take the game's values as they are, hidden ones too)
    FeedHealth(bars.health, "player")
    FeedPower(bars.power, "player", pType)
    FeedHeal(bars.health, "player")
    local cost = bars.power.cost
    if cost then
        pcall(function() cost:SetMinMaxValues(0, UnitPowerMax("player", pType)) end)
        if castCost == nil or not pcall(function() cost:SetValue(castCost) end) then cost:SetValue(0) end
    end
    if not pcall(function() bars.health.text:SetFormattedText("%s", Abbrev(UnitHealth("player"))) end) then
        bars.health.text:SetText("")
    end
    if not pcall(function() bars.power.text:SetFormattedText("%s", Abbrev(UnitPower("player", pType))) end) then
        bars.power.text:SetText("")
    end
end

local function BuildBars()
    if bars then return end
    local f = CreateFrame("Frame", BARS, UIParent)
    f:SetFrameStrata("LOW")
    f:SetSize(520, BAR_H)
    f:EnableMouse(false)
    local function Bar(point, reverse)
        local bar = NewBar(f)
        bar.block:SetPoint(point)
        if reverse and bar.SetReverseFill then bar:SetReverseFill(true) end
        return bar
    end
    -- health fills toward the middle from the left, mana from the right
    f.health, f.power = Bar("LEFT"), Bar("RIGHT", true)
    f.health.heal = Rider(f.health, "after", 0.45, 1, 0.6, 0.55)
    AnchorRider(f.health, f.health.heal)
    if f.power.SetReverseFill then -- (the cost is marked from the fill's end back into it)
        f.power.cost = Rider(f.power, "inside", 1, 1, 1, 0.45)
        AnchorRider(f.power, f.power.cost)
    end

    f:SetScript("OnEvent", function(_, event, _, _, spellID)
        if event == "UNIT_SPELLCAST_START" then
            local ok, cost = pcall(CostOf, spellID)
            castCost = ok and cost or nil
        elseif event:find("^UNIT_SPELLCAST") then
            castCost = nil
        end
        UpdateBars()
    end)
    for _, e in ipairs({ "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_UPDATE", "UNIT_POWER_FREQUENT",
        "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER", "UNIT_HEAL_PREDICTION", "UNIT_SPELLCAST_START",
        "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED" }) do
        pcall(f.RegisterUnitEvent, f, e, "player")
    end
    f:RegisterEvent("PLAYER_ENTERING_WORLD")
    -- your HoT icons (Buffs.lua) hang from here: a row above the health bar's left end
    f.hotSpot = CreateFrame("Frame", nil, f)
    f.hotSpot:SetSize(1, 1)
    f.hotSpot:SetPoint("BOTTOMLEFT", f.health, "TOPLEFT", 0, 34)
    f:Hide()
    bars = f
    Poll(f, UpdateBars)
end

-------------------------------------------------------------------------------
--  The target: one wide block at the top middle, the same block as a party
--  member's (name plate with the class crest and level, health, power).
--  Display only (no clicks), so it comes and goes in combat like any frame.
-------------------------------------------------------------------------------
local targetBar

-- The target's own nameplate, up here: the very one the game made for it.
-- The game pins a plate's base frame to the unit in the world, but what you
-- see is the unit frame inside it; while the target has a plate, that unit
-- frame is hung on a holder of ours at the top middle instead, and handed
-- back when the target changes or the mode ends. The game's own code keeps
-- drawing it (so nothing of it runs as ours: building a copy from the
-- game's template does, and the game then refuses to compare the target's
-- hidden health). A target with no plate (too far, off screen, behind you,
-- nameplates off) gets the block below.
local PLATE = "IronbarkImmersivePlate"
local holder, held, plateWhy

-- Plates in the world aren't sized by the interface scale: they sit on the
-- world frame, times the game's nameplate scale settings (the selected
-- target's included). The holder is scaled to come out the same on screen.
PlateScale = function()
    local function CV(name) return tonumber(GetCVar(name)) or 1 end
    local world = WorldFrame and WorldFrame.GetEffectiveScale and WorldFrame:GetEffectiveScale() or 1
    local ui = UIParent.GetEffectiveScale and UIParent:GetEffectiveScale() or 1
    local s = world * CV("nameplateGlobalScale") * CV("nameplateSelectedScale") * CV("nameplateMaxScale")
    if not (ui and ui > 0 and s > 0) then return 1 end
    return s / ui
end

-- hand the unit frame we hold back to its plate
local function HidePlate()
    local h = held
    held = nil
    if holder then holder:Hide() end
    if not h then return end
    pcall(function()
        -- (taken for another plate meanwhile, or put away: the game has
        -- already hung it where it belongs, or will when it is next used)
        if h.uf:GetParent() ~= holder or h.base.UnitFrame ~= h.uf then return end
        h.uf:SetParent(h.base)
        h.uf:ClearAllPoints()
        h.uf:SetAllPoints(h.base)
    end)
end

-- true: the target's plate is up at the top
local function ShowPlate()
    local ok, why = pcall(function()
        local base = C_NamePlate.GetNamePlateForUnit("target")
        local uf = base and base.UnitFrame
        if not uf then error("the target has no nameplate right now") end
        if held and held.uf == uf and uf:GetParent() == holder then return end -- still ours
        HidePlate()
        if uf.IsProtected and uf:IsProtected() and InCombatLockdown() then error("can't be moved in combat") end
        if not holder then
            holder = CreateFrame("Frame", PLATE, UIParent)
            holder:SetFrameStrata("LOW")
            holder:EnableMouse(false)
            holder:SetPoint("TOP", UIParent, "TOP", 0, -20)
        end
        local w, h = base:GetSize()
        holder:SetSize(w, h)
        holder:SetScale(PlateScale())
        uf:SetParent(holder)
        uf:ClearAllPoints()
        uf:SetAllPoints(holder)
        held = { base = base, uf = uf }
    end)
    if not ok then
        plateWhy = tostring(why)
        HidePlate()
        return false
    end
    holder:Show()
    return true
end

-- /ibui plate: which of the two is in use, and why
function ns.PlateStatus()
    if not ns.db.immersivePlate then
        ns.Print("%s", "Immersive target: the block (the nameplate option is off).")
    elseif held then
        local w, h = holder:GetSize()
        ns.Print("%s", ("Immersive target: its own nameplate, moved to the top (%dx%d at scale %.2f)."):format(
            w or 0, h or 0, holder:GetScale() or 0))
    else
        ns.Print("%s", "Immersive target: " .. ((_G.IronbarkImmersiveGhost and _G.IronbarkImmersiveGhost:IsShown()) and "a nameplate-style stand-in" or "the block") .. ". Last reason the real nameplate wasn't used: " .. tostring(plateWhy or "none yet"))
    end
end

-- Which one is your target, out in the world: two small gold arrows facing
-- each other where its nameplate was, pointing in at the spot over its head
-- (the plate's base frame still follows the unit; they ride on it). No
-- plate, no arrows.
local MARK_SIZE, MARK_GAP = 22, 34 -- an arrow; the space between the two
local marker

local function Mark(on)
    local ok, base = pcall(function() return on and C_NamePlate.GetNamePlateForUnit("target") or nil end)
    if not (ok and base) then
        if marker then marker:Hide() end
        return
    end
    if not marker then
        marker = CreateFrame("Frame", nil, UIParent)
        marker:SetSize(MARK_GAP + 2 * MARK_SIZE, MARK_SIZE)
        marker:EnableMouse(false)
        if marker.SetIgnoreParentAlpha then marker:SetIgnoreParentAlpha(true) end -- (the plate's base is see-through)
        -- the art points up: turned a quarter each way so the two point in
        for _, side in ipairs({ { "LEFT", -math.pi / 2 }, { "RIGHT", math.pi / 2 } }) do
            local t = marker:CreateTexture(nil, "OVERLAY")
            t:SetSize(MARK_SIZE, MARK_SIZE)
            t:SetPoint(side[1])
            t:SetTexture("Interface\\Minimap\\MiniMap-QuestArrow")
            if t.SetRotation then t:SetRotation(side[2]) end
        end
        marker.tex = true
    end
    if marker.base ~= base then
        marker.base = base
        pcall(function()
            marker:SetParent(base)
            marker:ClearAllPoints()
            marker:SetPoint("BOTTOM", base, "BOTTOM", 0, 4)
        end)
    end
    marker:Show()
end

-- A target with no plate to move (an ally with friendly nameplates off,
-- anything too far away or off screen): a stand-in drawn to the game's own
-- nameplate measures and art (its bar, backing, target border and name font,
-- read from the game's nameplate settings at run time), in the same spot
-- and at the same size, fed by us. Health and name only: no debuffs or cast
-- bar, which only the game's own plate can show.
local GHOST = "IronbarkImmersiveGhost"
local ghost

local function HideGhost()
    if ghost then ghost:Hide() end
end

local function ShowGhost()
    local ok = pcall(function()
        local o, C, driver = NamePlateSetupOptions, NamePlateConstants, NamePlateDriverFrame
        local style = CVarCallbackRegistry:GetCVarNumberOrDefault("nameplateStyle")
        local scale = driver:GetNamePlateScale(style)
        local w, h = driver:GetNamePlateWidth(style, scale), driver:GetNamePlateHeight(style, scale)
        local g = ghost
        if not g then
            g = CreateFrame("Frame", GHOST, UIParent)
            g:SetFrameStrata("LOW")
            g:EnableMouse(false)
            g:SetPoint("TOP", UIParent, "TOP", 0, -20)
            g.bar = CreateFrame("StatusBar", nil, g)
            g.bar:EnableMouse(false)
            g.bg = g.bar:CreateTexture(nil, "BACKGROUND")
            g.sel = g.bar:CreateTexture(nil, "OVERLAY")
            g.name = g.bar:CreateFontString(nil, "OVERLAY", "SystemFont_NamePlate")
            g.name:SetWordWrap(false)
            g:Hide()
            ghost = g
            Poll(g, function() if targetBar then targetBar.update() end end)
        end
        local key = table.concat({ tostring(style), w, h, o.healthBarHeight, o.healthBarFontHeight }, ":")
        if g.key ~= key then
            g.key = key
            g:SetSize(w, h)
            local bar, name = g.bar, g.name
            local inset = o.insetWidth or 12
            local cast = o.spellNameInsideCastBar and o.castBarHeight or (o.castBarHeight + o.castIconHeight)
            local up = cast + o.castBarToHealthBarSpacing
            bar:ClearAllPoints()
            bar:SetPoint("BOTTOMLEFT", g, "BOTTOMLEFT", inset, up)
            bar:SetPoint("BOTTOMRIGHT", g, "BOTTOMRIGHT", -inset, up)
            bar:SetHeight(o.healthBarHeight)
            bar:SetStatusBarTexture(o.useClassicHealthBar and "Interface/TargetingFrame/UI-TargetingFrame-BarFill"
                or "UI-HUD-CoolDownManager-Bar")
            g.bg:SetAtlas("UI-HUD-CoolDownManager-Bar-BG")
            g.bg:ClearAllPoints()
            g.bg:SetPoint("TOPLEFT", bar, "TOPLEFT", -2, 3)
            g.bg:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 6, -6)
            local off = C.SELECTED_BORDER_OFFSETS
            g.sel:SetAtlas(C.SELECTED_BORDER_ATLAS)
            g.sel:ClearAllPoints()
            g.sel:SetPoint("TOPLEFT", g.bg, "TOPLEFT", off.topLeftX, off.topLeftY)
            g.sel:SetPoint("BOTTOMRIGHT", g.bg, "BOTTOMRIGHT", off.bottomRightX, off.bottomRightY)
            local A = C.NAME_ANCHOR_STYLES
            local inside = o.unitNameAnchorStyle == A.InsideHealthBar
            local outlined = o.unitNameAnchorStyle == A.CenteredAboveHealthBar
                or (not inside and o.useOutlinedFontWhenAboveHealthBar)
            name:SetFontObject(outlined and "SystemFont_NamePlate_Outlined" or "SystemFont_NamePlate")
            name:SetTextHeight(o.healthBarFontHeight)
            name:ClearAllPoints()
            if inside then
                name:SetJustifyH("LEFT")
                name:SetPoint("LEFT", bar, "LEFT", 4, 0)
                name:SetPoint("RIGHT", bar, "RIGHT", -4, 0)
            else
                name:SetJustifyH(outlined and "CENTER" or o.nameJustificationWhenAboveHealthBar or "CENTER")
                name:SetPoint("BOTTOMLEFT", bar, "TOPLEFT", 0, o.healthBarToNameAboveSpacing)
                name:SetPoint("BOTTOMRIGHT", bar, "TOPRIGHT", 0, o.healthBarToNameAboveSpacing)
            end
        end
        g:SetScale(PlateScale())
        FeedHealth(g.bar, "target")
        HealthColor(g.bar, "target")
        pcall(g.name.SetText, g.name, UnitName("target"))
        g:Show()
    end)
    if not ok then HideGhost() end
    return ok
end

local BLOCK_WAIT = 0.6 -- seconds without a plate before the stand-in appears
local noPlateSince, recheck

local function UpdateTarget()
    local f = targetBar
    if not f then return end
    local want = HudWanted() and UnitExists("target")
    Mark(want and ns.db.immersiveMark)
    if want and ns.db.immersivePlate then
        if ShowPlate() then
            noPlateSince = nil
            HideGhost()
            f:Hide()
            return
        end
        -- No plate: a stand-in, but not for a corpse (looting
        -- targets it for a moment) and not for the instant between a plate
        -- going and the target changing or its plate coming back.
        local okD, dead = pcall(UnitIsDeadOrGhost, "target")
        if okD and not isSecret(dead) and dead then
            want = false
        else
            local now = GetTime()
            noPlateSince = noPlateSince or now
            if now - noPlateSince < BLOCK_WAIT then
                want = false
                if not recheck then
                    recheck = true
                    C_Timer.After(BLOCK_WAIT + 0.05, function()
                        recheck = nil
                        if targetBar then pcall(targetBar.update) end
                    end)
                end
            end
        end
    else
        noPlateSince = nil
    end
    HidePlate()
    -- (the block: with the nameplate option off, or where even the stand-in can't be drawn)
    if want and ns.db.immersivePlate and ShowGhost() then want = false else HideGhost() end
    if not want then
        f:Hide()
        return
    end
    f:Show()
    local hb = f.health
    FeedHealth(hb, "target")
    ns.BlockKit.ShowClass(f.classIcon, HealthColor(hb, "target"))
    FeedHeal(hb, "target")
    FeedPower(f.power, "target", PowerOf(f.power, "target"))
    pcall(f.name.SetText, f.name, UnitName("target"))
    local lt = f.lvl.text
    local okL, lvl = pcall(UnitLevel, "target")
    if okL and lvl and not isSecret(lvl) then
        local c = lvl > 0 and GetQuestDifficultyColor and GetQuestDifficultyColor(lvl) or { r = 1, g = 0.1, b = 0.1 }
        lt:SetText(lvl > 0 and lvl or "??")
        lt:SetTextColor(c.r, c.g, c.b)
    else
        lt:SetText("")
    end
    if not (UnitHealthPercent and SCALE100
        and pcall(function() f.percent:SetFormattedText("%d%%", UnitHealthPercent("target", true, SCALE100)) end)) then
        f.percent:SetText("")
    end
end

local function BuildTarget()
    if targetBar then return end
    local K = ns.BlockKit
    local f = CreateFrame("Frame", "IronbarkImmersiveTarget", UIParent)
    f:SetFrameStrata("LOW")
    f:SetSize(TARGET_W, TARGET_H)
    f:SetPoint("TOP", UIParent, "TOP", 0, -48)
    f:EnableMouse(false)
    local m = K.Metrics(TARGET_H, BLOCK)
    K.Decorate(f, m)
    local hb = CreateFrame("StatusBar", nil, f)
    f.power = CreateFrame("StatusBar", nil, f)
    K.PlaceBars(f, hb, f.power, m)
    hb:SetMinMaxValues(0, 1)
    f.power:SetMinMaxValues(0, 1)
    hb.heal = Rider(hb, "after", 0.45, 1, 0.6, 0.55)
    AnchorRider(hb, hb.heal)
    f.health = hb
    -- the name in gold on the plate, a size up from a party block's
    f.name = f:CreateFontString(nil, "OVERLAY")
    K.StyleName(f.name, f, nil, m)
    if GameFontNormal then f.name:SetFontObject(GameFontNormal) end
    f.classIcon = K.ClassIcon(f)
    K.PlaceClass(f.classIcon, f, m)
    f.lvl = CreateFrame("Frame", nil, f)
    f.lvl:SetFrameLevel(f:GetFrameLevel() + 8)
    f.lvl.text = f.lvl:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    K.PlaceLevel(f.lvl, f, m)
    f.percent = BarText(Top(f), hb)

    f:SetScript("OnEvent", UpdateTarget)
    for _, e in ipairs({ "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_NAME_UPDATE", "UNIT_FACTION", "UNIT_LEVEL",
        "UNIT_HEAL_PREDICTION", "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER" }) do
        pcall(f.RegisterUnitEvent, f, e, "target")
    end
    f:RegisterEvent("PLAYER_TARGET_CHANGED")
    f:RegisterEvent("PLAYER_ENTERING_WORLD")
    -- (a plate comes or goes: after the game's own handling of it)
    f:RegisterEvent("NAME_PLATE_UNIT_ADDED")
    f:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
    f:Hide()
    f.update = UpdateTarget
    targetBar = f
    Poll(f, UpdateTarget)
end

-------------------------------------------------------------------------------
--  HUD fade
-------------------------------------------------------------------------------
-- health or mana below full, out of combat (in combat the game hides the
-- numbers, and everything is up anyway)
local function NotFull()
    local h, hm = UnitHealth("player"), UnitHealthMax("player")
    if isSecret(h) or isSecret(hm) then return true end
    if h < hm then return true end
    local pType = UnitPowerType("player")
    if isSecret(pType) then return true end
    if pType ~= 0 then return false end -- rage and energy rest at their own levels
    local p, pm = UnitPower("player", 0), UnitPowerMax("player", 0)
    if isSecret(p) or isSecret(pm) then return true end
    return p < pm
end

-- (controller HUD frames can answer with hidden values: every read is guarded)
local function Hovered(f)
    return f:IsVisible() and f:IsMouseOver() and true or false
end

local function Paint(g)
    for _, name in ipairs(g.frames) do
        local f = _G[name]
        if f and f.SetAlpha then
            pcall(function()
                if math.abs(f:GetAlpha() - g.alpha) > 0.005 then f:SetAlpha(g.alpha) end
            end)
        end
    end
end

-- the reasons to show things:
--   all: Edit Mode (everything)
--   drag: a spell or item on its way to a bar, or the spellbook open (every bar)
--   engaged: combat, a living target, health or mana not full, or drag
--   shift / ctrl: that key held while the strip is up, or drag
local reasons = {}
local function Engaged()
    reasons.all = EditModeManagerFrame and EditModeManagerFrame:IsShown() or false
    local book = PlayerSpellsFrame or SpellBookFrame
    local drag = GetCursorInfo() ~= nil or (book and book:IsShown()) or false
    local combat = InCombatLockdown() or UnitAffectingCombat("player")
    local okLow, low = pcall(NotFull)
    local okC, casting = pcall(function()
        return (UnitCastingInfo("player")) ~= nil or (UnitChannelInfo("player")) ~= nil
    end)
    local engaged = drag or combat or (UnitExists("target") and not UnitIsDead("target")) or not okLow or low
        or (okC and casting) or false
    reasons.drag, reasons.engaged = drag, engaged
    reasons.shift = drag or (engaged and IsShiftKeyDown()) or false
    reasons.ctrl = drag or (engaged and IsControlKeyDown()) or false
end

local function Decide()
    pcall(PlaceBars)
    if not pcall(Engaged) then reasons.all = true end -- can't tell: show everything
    local now = GetTime()
    for _, g in ipairs(GROUPS) do
        local active = reasons.all or (g.wake and reasons[g.wake])
        if not active and not g.never then
            for _, name in ipairs(g.frames) do
                local f = _G[name]
                if f then
                    local fine, over = pcall(Hovered, f)
                    if fine and over then active = true break end
                end
            end
        end
        if active then g.last = now end
        g.want = (g.last and now - g.last < (g.linger or LINGER)) and 1 or 0
        Paint(g) -- also puts back an alpha the game reset
    end
end

local driver = CreateFrame("Frame")
local since = 0
local function OnUpdate(_, elapsed)
    QuietCast(true)
    since = since + elapsed
    if since >= 0.1 then
        since = 0
        Decide()
    end
    for _, g in ipairs(GROUPS) do
        if g.alpha ~= g.want then
            if g.want > g.alpha then
                g.alpha = math.min(g.want, g.alpha + elapsed / FADE_IN)
            else
                g.alpha = math.max(g.want, g.alpha - elapsed / FADE_OUT)
            end
            Paint(g)
        end
    end
end
-- Shift / Ctrl pressed: the row straight away, not at the next look
driver:SetScript("OnEvent", function() if driver:GetScript("OnUpdate") then Decide() end end)
pcall(driver.RegisterEvent, driver, "MODIFIER_STATE_CHANGED")

local function HudOn()
    local now = GetTime()
    for _, g in ipairs(GROUPS) do
        g.alpha, g.want = 1, 1
        g.last = now - (g.linger or LINGER) + 1.5 -- a moment to see it go
    end
    since = 0
    HudCVars()
    pcall(BuildTarget)
    pcall(UpdateTarget)
    pcall(BuildBars)
    if bars then
        pcall(BuildCast, bars)
        pcall(BuildSwings, bars)
        bars:Show()
        bars.placed = nil
        pcall(PlaceBars)
        UpdateBars()
    end
    driver:SetScript("OnUpdate", OnUpdate)
    if ns.UpdateCastGhost then pcall(ns.UpdateCastGhost) end
    if ns.SetChatHidden and ns.db.chatPolish and not ns.db.chatHidden then ns.SetChatHidden(true, true) end
end

local function HudOff()
    HudCVars()
    pcall(UpdateTarget)
    if not driver:GetScript("OnUpdate") then return end
    driver:SetScript("OnUpdate", nil)
    for _, g in ipairs(GROUPS) do
        g.alpha, g.want = 1, 1
        Paint(g)
    end
    if bars then bars:Hide() end
    QuietCast(false)
    if ns.UpdateCastGhost then pcall(ns.UpdateCastGhost) end
    if ns.PlaceHots then ns.PlaceHots() end -- the HoT row back under your own frame
    if ns.ChatActivity and ns.db.chatPolish then ns.ChatActivity() end -- chat back, on its usual timer
    if ns.QuestHover then ns.QuestHover() end                          -- the tracker's own fade takes over
end

-------------------------------------------------------------------------------
--  Switching
-------------------------------------------------------------------------------
-- fresh: switched on just now (false at login with the mode already on)
local function Apply(fresh)
    if ns.ImmersiveOn() then
        local missing = CameraOn(fresh)
        if not ns.db.immersiveCamera then CameraOff() end
        if ns.db.immersiveHud then HudOn() else HudOff() end
        return missing
    end
    CameraOff()
    HudOff()
end

function ns.SetImmersive(on, quiet)
    on = on and true or false
    local was = ns.ImmersiveOn()
    ns.db.immersive = on
    local missing = Apply(on and not was)
    if quiet then return end
    if not on then
        ns.Print("Immersive mode off: camera and interface are back.")
    elseif missing and ns.db.immersiveCamera then
        ns.Print("Immersive mode on. This client doesn't have the over-the-shoulder camera settings, so only the zoom and the interface changed. /ibui immersive to leave.")
    else
        ns.Print("Immersive mode on: one button row with your health and mana above it, left and right (hold Shift or Ctrl for those rows), your target as a bar at the top; the rest under your mouse. /ibui immersive to leave.")
    end
end

function ns.ToggleImmersive() ns.SetImmersive(not ns.ImmersiveOn()) end

-- the options' own switches changed (camera / interface parts)
function ns.RefreshImmersive()
    if ns.db then Apply(false) end
end

-- key binding (Bindings.xml)
BINDING_HEADER_IRONBARKUI = "Ironbark UI"
BINDING_NAME_IRONBARKUI_IMMERSIVE = "Immersive mode on / off"

ns.OnLogin(function()
    if not ns.ImmersiveOn() then
        -- another character left the mode on (camera and nameplate settings
        -- are the account's): put them back for this one
        if ns.db.immersiveSaved or ns.db.immersivePlates then Apply(false) end
        return
    end
    Apply(false)
    -- the game resets its action camera while logging in
    C_Timer.After(2, function() if ns.ImmersiveOn() then CameraOn(false) end end)
end)
