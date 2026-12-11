-------------------------------------------------------------------------------
--  Ironbark UI - immersive mode (/ibui immersive, or its key binding)
--
--  A second way to play with the same layout: the camera moves in over your
--  shoulder and the interface shrinks to one strip at the bottom middle.
--    * Camera: the game's own over-the-shoulder camera settings, and a closer
--      zoom. What they were before is saved and put back on leaving.
--    * One row of buttons: Action Bar 1. The Shift and Ctrl rows show only
--      while that key is held (or under the mouse, or while you drag a spell).
--    * Your health and mana: the game's own Personal Resource Display, just
--      above that row, in place of your own frame. (Where the game doesn't
--      offer it, your own frame stays.)
--    * Target: a small frame at the top middle (SmallFrames.lua) in place of
--      the target frame.
--    * All of those show in combat, with a target, or while health or mana
--      isn't full, and fade a few seconds later.
--    * Micro menu, bags, XP bar, buffs, minimap, quest tracker: under the
--      mouse only. Chat: hidden the way auto-hide does it.
--  Party, raid and focus frames, cast bars and nameplates are left alone.
--  Showing and hiding is alpha only, so switching works in combat too (the
--  target frame swap waits for the fight's end).
-------------------------------------------------------------------------------
local _, ns = ...

local isSecret = issecretvalue or function() return false end

local LINGER = 4          -- seconds a group stays after its reason is gone
local FADE_IN, FADE_OUT = 0.15, 0.6
local ZOOM = 6            -- camera distance in immersive mode (yards)
local PRD = "PersonalResourceDisplayFrame" -- the game's own health / power bars for yourself

-- wake: the reason (see Engaged) a group shows without the mouse;
-- never: not under the mouse either; linger: its own time to stay
local SELF = { never = true, frames = { "PlayerFrame", "IronbarkUISelfCircle", "IronbarkUIPet", "IronbarkShockCooldown" } }
local GROUPS = {
    { wake = "engaged", frames = { "MainActionBar", "MainMenuBar", "StanceBar", "PetActionBar",
        "GamepadMainActionBarFrame", PRD, "IronbarkUIImmersiveTarget" } },
    { wake = "shift", linger = 0.2, frames = { "MultiBarBottomLeft" } },
    { wake = "ctrl", linger = 0.2, frames = { "MultiBarBottomRight" } },
    { wake = "drag", frames = { "MultiBarRight", "MultiBarLeft", "MultiBar5", "MultiBar6", "MultiBar7" } },
    SELF,
    { never = true, frames = { "TargetFrame", "IronbarkUITargetCircle", "IronbarkUIToT" } },
    { frames = { "MicroMenuContainer", "BagsBar", "IronbarkBagBarToggle", "MainStatusTrackingBarContainer" } },
    { frames = { "BuffFrame", "DebuffFrame" } },
    { frames = { "MinimapCluster", "IronbarkMinimapFlyout" } },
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
--  The Personal Resource Display: switched on with the mode (the setting
--  can't change in combat: that waits for its end) and set above the button
--  row. Its setting and anchors are kept and put back on leaving; it is left
--  alone while Edit Mode is open.
-------------------------------------------------------------------------------
local HUD_CVARS = { nameplateShowSelf = "1" }

local function HudCVars()
    ns.RunOutOfCombat("immersivePlates", function()
        local saved = ns.db.immersivePlates
        if type(saved) == "string" then saved = { nameplateShowEnemies = saved } end -- as first saved
        if HudWanted() then
            saved = saved or {}
            for name, value in pairs(HUD_CVARS) do
                local cur = GetCVar(name)
                if cur ~= nil then
                    if saved[name] == nil then saved[name] = cur end
                    pcall(SetCVar, name, value)
                end
            end
            ns.db.immersivePlates = saved
        elseif saved then
            for name, value in pairs(saved) do pcall(SetCVar, name, value) end
            ns.db.immersivePlates = nil
        end
    end)
end

local prdLive, prdPoints

local function PrdOffered()
    local f = _G[PRD]
    if not f then return false end
    local rules = C_GameRules and C_GameRules.IsPersonalResourceDisplayEnabled
    if rules then
        local ok, on = pcall(rules)
        return ok and on and true or false
    end
    return GetCVar("nameplateShowSelf") == "1"
end

local function RestorePrd()
    local f = _G[PRD]
    if not (f and prdPoints) then return end
    if f:IsProtected() and InCombatLockdown() then return ns.RunOutOfCombat("immersivePrd", RestorePrd) end
    f:ClearAllPoints()
    for _, p in ipairs(prdPoints) do f:SetPoint(p[1], p[2], p[3], p[4], p[5]) end
    prdPoints = nil
end

-- above Action Bar 1 (the top row of the stack); with the controller HUD up
-- instead, a fixed spot above the bottom middle
local function PrdAnchor()
    local bar = MainActionBar or MainMenuBar
    local ok, shown = pcall(function() return bar and bar:IsShown() and true or false end)
    if ok and shown then return bar, "TOP", 0, 14 end
    return UIParent, "BOTTOM", 0, UIParent:GetHeight() * 0.24
end

local function PlacePrd()
    local f = _G[PRD]
    if not (f and prdLive) then return end
    if EditModeManagerFrame and EditModeManagerFrame:IsShown() then return end
    if f:IsProtected() and InCombatLockdown() then return end
    local to, toPoint, x, y = PrdAnchor()
    if f:GetNumPoints() == 1 then
        local point, rel, relPoint, px, py = f:GetPoint(1)
        if point == "BOTTOM" and rel == to and relPoint == toPoint
            and math.abs((px or 0) - x) < 0.5 and math.abs((py or 0) - y) < 0.5 then
            return
        end
    end
    if not prdPoints then
        prdPoints = {}
        for i = 1, f:GetNumPoints() do prdPoints[i] = { f:GetPoint(i) } end
    end
    f:ClearAllPoints()
    f:SetPoint("BOTTOM", to, toPoint, x, y)
end

local function UpdatePrd()
    local live = PrdOffered()
    if live ~= prdLive then
        prdLive = live
        if not live then RestorePrd() end
    end
    -- without the game's display your own frame stays, shown like the rest
    SELF.never, SELF.wake = live, not live and "engaged" or nil
    pcall(PlacePrd)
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
    pcall(UpdatePrd)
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

-- the small target frame at the top middle (SmallFrames.lua) follows the mode
local function TargetFrameSwap()
    ns.db.immersiveTarget = HudWanted()
    if ns.RefreshImmersiveTarget then ns.RefreshImmersiveTarget() end
end

local function HudOn()
    local now = GetTime()
    for _, g in ipairs(GROUPS) do
        g.alpha, g.want = 1, 1
        g.last = now - (g.linger or LINGER) + 1.5 -- a moment to see it go
    end
    since = 0
    HudCVars()
    TargetFrameSwap()
    driver:SetScript("OnUpdate", OnUpdate)
    if ns.SetChatHidden and ns.db.chatPolish and not ns.db.chatHidden then ns.SetChatHidden(true, true) end
end

local function HudOff()
    HudCVars()
    TargetFrameSwap()
    if not driver:GetScript("OnUpdate") then return end
    driver:SetScript("OnUpdate", nil)
    for _, g in ipairs(GROUPS) do
        g.alpha, g.want = 1, 1
        Paint(g)
    end
    prdLive = nil
    pcall(RestorePrd)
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
        ns.Print("Immersive mode on: one button row with your health and mana above it (hold Shift or Ctrl for those rows), target at the top; the rest under your mouse. /ibui immersive to leave.")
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
        ns.db.immersiveTarget = false
        return
    end
    Apply(false)
    -- the game resets its action camera while logging in
    C_Timer.After(2, function() if ns.ImmersiveOn() then CameraOn(false) end end)
end)
