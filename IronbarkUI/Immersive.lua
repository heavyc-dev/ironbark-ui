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
--      frame. They are drawn with your own frame's bars: the same fill
--      texture and colors, read from it, in the same rounded bronze edge.
--      Heals on their way show past the health bar's fill, and the mana
--      a spell you are casting will cost is marked on the mana bar. Your
--      HoT icons (and the shaman's shock timer) sit above the health bar.
--    * Target: its name over one wide health bar at the top middle, like a
--      boss bar, in place of the target frame; the target's own nameplate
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
local BAR_H, BAR_GAP = 22, 56 -- the bars' height; the space between them (their numbers sit in it)
local Abbrev = AbbreviateNumbers or function(v) return v end
local TARGET_W, TARGET_H = 560, 26 -- the target's bar at the top middle

-- wake: the reason (see Engaged) a group shows without the mouse;
-- never: not under the mouse either; linger: its own time to stay
local GROUPS = {
    { wake = "engaged", frames = { "MainActionBar", "MainMenuBar", "StanceBar", "PetActionBar",
        "GamepadMainActionBarFrame", BARS, "IronbarkImmersiveTarget" } },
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
local BRONZE, MANA = { 0.62, 0.5, 0.3 }, { r = 0.25, g = 0.5, b = 0.85 }

-- A bar in the look of your own frame's bars: dark behind, and the rounded
-- bronze edge (the tooltip border) over it so the square corners sit under
-- the curve.
local function NewBar(parent)
    local K = ns.BlockKit or {}
    local bar = CreateFrame("StatusBar", nil, parent)
    if K.BAR then bar:SetStatusBarTexture(K.BAR) end
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(1)
    bar:EnableMouse(false)
    local bg = bar:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.06, 0.05, 0.03, 0.9)
    local edge = CreateFrame("Frame", nil, bar, BackdropTemplateMixin and "BackdropTemplate" or nil)
    edge:EnableMouse(false)
    edge:SetPoint("TOPLEFT", -4, 4)
    edge:SetPoint("BOTTOMRIGHT", 4, -4)
    edge:SetFrameLevel(bar:GetFrameLevel() + 2)
    if edge.SetBackdrop and K.ROUND then
        edge:SetBackdrop({ edgeFile = K.ROUND, edgeSize = 14 })
        edge:SetBackdropBorderColor(BRONZE[1], BRONZE[2], BRONZE[3])
    end
    bar.edge = edge
    return bar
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
    if ns.BlockKit and ns.BlockKit.BAR then rider:SetStatusBarTexture(ns.BlockKit.BAR) end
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

-- the fill of one of your own frame's bars (PlayerFrame.healthbar / manabar)
-- onto ours: its texture (an atlas or a file) and, with color, its color.
-- Returns false when it couldn't be read.
local function CopyFill(bar, from, color)
    return pcall(function()
        local tex = from:GetStatusBarTexture()
        local atlas = tex.GetAtlas and tex:GetAtlas()
        local want = (atlas and atlas ~= "") and atlas or tex:GetTexture()
        if not want then error("no texture") end
        if bar.fill ~= want then
            bar.fill = want
            bar:SetStatusBarTexture(want)
            AnchorRider(bar, bar.heal)
            AnchorRider(bar, bar.cost)
        end
        if color then bar:SetStatusBarColor(from:GetStatusBarColor()) end
    end)
end

-- above Action Bar 1 (the top row of the stack) and as wide; with the
-- controller HUD up instead, a fixed spot above the bottom middle
local function PlaceBars()
    if not bars then return end
    local bar = MainActionBar or MainMenuBar
    local ok, w = pcall(function() return bar and bar:IsShown() and bar:GetWidth() end)
    local key = (ok and w) and ("bar" .. math.floor(w)) or "free"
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
    bars:SetSize(w, BAR_H)
    local each = (w - BAR_GAP) / 2
    bars.health:SetSize(each, BAR_H)
    bars.power:SetSize(each, BAR_H)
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

-- where your own HoT row goes while the interface part is on (nil: under
-- your own frame, as usual)
function ns.ImmersiveHotAnchor()
    if bars and bars:IsShown() and HudWanted() then return bars.hotSpot end
end

local function UpdateBars()
    if not bars or not bars:IsShown() then return end
    local pType = UnitPowerType("player")
    if isSecret(pType) then pType = 0 end
    local own = PlayerFrame
    -- drawn as on your own frame (class-colored health included); else the
    -- game's bar texture in green and the power's color
    if not (own and own.healthbar and CopyFill(bars.health, own.healthbar, true)) then
        bars.health:SetStatusBarColor(0.25, 0.68, 0.36)
    end
    if not (own and own.manabar and CopyFill(bars.power, own.manabar, true)) then
        local c = pType ~= 0 and PowerBarColor and PowerBarColor[pType] or MANA
        bars.power:SetStatusBarColor(c.r or MANA.r, c.g or MANA.g, c.b or MANA.b)
    end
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
        bar:SetPoint(point)
        if reverse and bar.SetReverseFill then bar:SetReverseFill(true) end
        bar.text = bar.edge:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        local font = bar.text:GetFont()
        if font then bar.text:SetFont(font, 13, "OUTLINE") end
        return bar
    end
    -- health fills toward the middle from the left, mana from the right;
    -- each number sits at its bar's inner end
    f.health, f.power = Bar("LEFT"), Bar("RIGHT", true)
    f.health.heal = Rider(f.health, "after", 0.45, 1, 0.6, 0.55)
    AnchorRider(f.health, f.health.heal)
    if f.power.SetReverseFill then -- (the cost is marked from the fill's end back into it)
        f.power.cost = Rider(f.power, "inside", 1, 1, 1, 0.45)
        AnchorRider(f.power, f.power.cost)
    end
    f.health.text:SetPoint("LEFT", f.health, "RIGHT", 7, 0)
    f.power.text:SetPoint("RIGHT", f.power, "LEFT", -7, 0)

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
--  The target: name over one wide health bar at the top middle. Display
--  only (no clicks), so it comes and goes in combat like any other frame.
-------------------------------------------------------------------------------
local targetBar

local function UpdateTarget()
    local f = targetBar
    if not f then return end
    if not (HudWanted() and UnitExists("target")) then
        f:Hide()
        return
    end
    f:Show()
    local hb = f.health
    FeedHealth(hb, "target")
    -- drawn as on the game's own target frame: its bar's texture and color
    -- (hostile / friendly, or the class with class colors on). Where that
    -- can't be read: your own bar's texture, colored here.
    local own = TargetFrame and TargetFrame.healthbar
    if not (own and CopyFill(hb, own, true)) then
        if PlayerFrame and PlayerFrame.healthbar then CopyFill(hb, PlayerFrame.healthbar) end
        local okP, isPlayer = pcall(UnitIsPlayer, "target")
        local okD, dead = pcall(UnitIsDeadOrGhost, "target")
        local cc
        if okP and not isSecret(isPlayer) and isPlayer then
            local ok, _, token = pcall(UnitClass, "target")
            if ok and token and not isSecret(token) then cc = RAID_CLASS_COLORS and RAID_CLASS_COLORS[token] end
        end
        if okD and not isSecret(dead) and dead then
            hb:SetStatusBarColor(0.5, 0.5, 0.5)
        elseif cc then
            hb:SetStatusBarColor(cc.r, cc.g, cc.b)
        elseif not pcall(function() hb:SetStatusBarColor(UnitSelectionColor("target")) end) then
            hb:SetStatusBarColor(0.9, 0.1, 0.1)
        end
    end
    FeedHeal(hb, "target")
    -- "Mottled Boar", its level after it in the difficulty color
    pcall(f.name.SetText, f.name, UnitName("target"))
    local okL, lvl = pcall(UnitLevel, "target")
    if okL and lvl and not isSecret(lvl) then
        local c = lvl > 0 and GetQuestDifficultyColor and GetQuestDifficultyColor(lvl) or { r = 1, g = 0.1, b = 0.1 }
        f.level:SetText(lvl > 0 and lvl or "??")
        f.level:SetTextColor(c.r, c.g, c.b)
    else
        f.level:SetText("")
    end
    if not (UnitHealthPercent and SCALE100
        and pcall(function() f.percent:SetFormattedText("%d%%", UnitHealthPercent("target", true, SCALE100)) end)) then
        f.percent:SetText("")
    end
end

local function BuildTarget()
    if targetBar then return end
    local f = CreateFrame("Frame", "IronbarkImmersiveTarget", UIParent)
    f:SetFrameStrata("LOW")
    f:SetSize(TARGET_W, TARGET_H)
    f:SetPoint("TOP", UIParent, "TOP", 0, -64)
    f:EnableMouse(false)
    local hb = NewBar(f)
    hb:SetAllPoints()
    hb.heal = Rider(hb, "after", 0.45, 1, 0.6, 0.55)
    AnchorRider(hb, hb.heal)
    f.health = hb
    f.name = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    local nameFont = f.name:GetFont()
    if nameFont then f.name:SetFont(nameFont, 18, "OUTLINE") end
    f.name:SetPoint("BOTTOM", f, "TOP", 0, 8)
    f.level = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.level:SetPoint("LEFT", f.name, "RIGHT", 6, 0)
    f.percent = hb.edge:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    local font = f.percent:GetFont()
    if font then f.percent:SetFont(font, 13, "OUTLINE") end
    f.percent:SetPoint("CENTER")

    f:SetScript("OnEvent", UpdateTarget)
    for _, e in ipairs({ "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_NAME_UPDATE", "UNIT_FACTION", "UNIT_LEVEL",
        "UNIT_HEAL_PREDICTION" }) do
        pcall(f.RegisterUnitEvent, f, e, "target")
    end
    f:RegisterEvent("PLAYER_TARGET_CHANGED")
    f:RegisterEvent("PLAYER_ENTERING_WORLD")
    f:Hide()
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
    local engaged = drag or combat or (UnitExists("target") and not UnitIsDead("target")) or not okLow or low or false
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
        bars:Show()
        bars.placed = nil
        pcall(PlaceBars)
        UpdateBars()
    end
    driver:SetScript("OnUpdate", OnUpdate)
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
    if not ns.ImmersiveOn() then return end
    Apply(false)
    -- the game resets its action camera while logging in
    C_Timer.After(2, function() if ns.ImmersiveOn() then CameraOn(false) end end)
end)
