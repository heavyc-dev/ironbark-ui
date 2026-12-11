-------------------------------------------------------------------------------
--  Ironbark UI - immersive mode (/ibui immersive, or its key binding)
--
--  A second way to play with the same layout: the camera moves in over your
--  shoulder and almost nothing stays at the screen's edges.
--    * Camera: the game's own over-the-shoulder camera settings, and a closer
--      zoom. What they were before is saved and put back on leaving.
--    * Your health and mana: the game's own Personal Resource Display,
--      switched on and set under your character's feet; shown in combat,
--      with a target, or while either isn't full. (Where the game doesn't
--      offer it: two thin curved bars beside your character instead.)
--      Your own frame and the target frame are hidden: the target has its
--      nameplate. /ibui immersive move: drag them to where your character stands.
--    * Action bars (and the controller HUD): in combat, while dragging a
--      spell, or under the mouse.
--    * Micro menu, bags, XP bar, buffs, minimap, quest tracker: under the
--      mouse only.
--    * Chat: hidden the way auto-hide does it (hover, typing or a message
--      from a person brings it back for a while).
--  Party, raid and focus frames, cast bars and nameplates are left alone.
--  Only alpha is changed, so switching works in combat too.
-------------------------------------------------------------------------------
local _, ns = ...

local isSecret = issecretvalue or function() return false end
local Abbrev = AbbreviateNumbers or function(v) return v end

local LINGER = 4          -- seconds a group stays after its reason is gone
local FADE_IN, FADE_OUT = 0.15, 0.6
local ZOOM = 6            -- camera distance in immersive mode (yards)
local VIEW = 0.55         -- half the view's height, in yards per yard of camera distance
local ARC_TALL = 2.3      -- the arcs' height, in yards at the character
local ARC_APART = 2.1     -- from one arc to the other
local ARC_ASPECT = 64 / 512 -- the textures' shape (tools/make-ring-textures.py)
local MEDIA = "Interface\\AddOns\\IronbarkUI\\Media\\"
local SMOOTH = Enum and Enum.StatusBarInterpolation and Enum.StatusBarInterpolation.ExponentialEaseOut
local ARCS = "IronbarkImmersiveArcs"
local PRD = "PersonalResourceDisplayFrame" -- the game's own health / power bars for yourself

-- wake: the reason (see Engaged) a group shows without the mouse;
-- arcs: also while health or mana isn't full; never: not under the mouse
local GROUPS = {
    { wake = "bars", frames = {
        "MainActionBar", "MainMenuBar", "MultiBarBottomLeft", "MultiBarBottomRight",
        "MultiBarRight", "MultiBarLeft", "MultiBar5", "MultiBar6", "MultiBar7",
        "StanceBar", "PetActionBar", "GamepadMainActionBarFrame",
    } },
    { frames = { "MicroMenuContainer", "BagsBar", "IronbarkBagBarToggle", "MainStatusTrackingBarContainer" } },
    { frames = { "BuffFrame", "DebuffFrame" } },
    { never = true, frames = {
        "PlayerFrame", "IronbarkUISelfCircle", "IronbarkUIPet", "IronbarkShockCooldown",
        "TargetFrame", "IronbarkUITargetCircle", "IronbarkUIToT",
    } },
    { arcs = true, wake = "engaged", never = true, frames = { ARCS, PRD } },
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
--  Game settings the interface part needs: enemy nameplates (the target
--  frame is hidden) and the Personal Resource Display. What they were is
--  saved and put back. (They can't change in combat: that waits for its end.)
-------------------------------------------------------------------------------
local HUD_CVARS = { nameplateShowEnemies = "1", nameplateShowSelf = "1" }

local function HudCVars()
    ns.RunOutOfCombat("immersivePlates", function()
        local saved = ns.db.immersivePlates
        if type(saved) == "string" then saved = { nameplateShowEnemies = saved } end -- as first saved
        if ns.ImmersiveOn() and ns.db.immersiveHud then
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

-------------------------------------------------------------------------------
--  The arcs beside your character
-------------------------------------------------------------------------------
local arcs, moving

-- health or mana below full, out of combat (in combat the game hides the
-- numbers, and the arcs are up anyway)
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

-- where your character stands on screen, worked out from the camera: the
-- shoulder offset over what the view spans at that distance. Returns x, y
-- from the screen's middle, the arcs' height and how far apart. Your own correction
-- (/ibui immersive move) is added by PlaceArcs.
local function ArcSpot()
    local H = UIParent:GetHeight()
    local zoom = GetCameraZoom and GetCameraZoom() or ZOOM
    if type(zoom) ~= "number" or zoom < 2 then zoom = 2 end
    local shoulder = tonumber(GetCVar("test_cameraOverShoulder") or "") or 0
    if GetCVar("CameraKeepCharacterCentered") == "1" then shoulder = 0 end
    local half = zoom * VIEW
    local perYard = H / (2 * half)
    local tall = math.max(0.16 * H, math.min(0.5 * H, ARC_TALL * perYard))
    return -(shoulder / half) * H / 2, -0.1 * H, tall, tall / ARC_TALL * ARC_APART
end

local function PlaceArcs()
    if not arcs or moving then return end
    local x, y, tall, apart = ArcSpot()
    x, y = x + (ns.db.immersiveArcX or 0), y + (ns.db.immersiveArcY or 0)
    if arcs.x and math.abs(arcs.x - x) < 0.5 and math.abs(arcs.y - y) < 0.5 and math.abs(arcs.tall - tall) < 0.5 then return end
    arcs.x, arcs.y, arcs.tall = x, y, tall
    local w = tall * ARC_ASPECT
    arcs:ClearAllPoints()
    arcs:SetPoint("CENTER", UIParent, "CENTER", x, y)
    arcs:SetSize(apart + w, tall)
    for _, bar in ipairs({ arcs.healthBar, arcs.powerBar }) do
        bar:SetSize(w, tall)
        bar.back:SetSize(w, tall)
    end
end

-- The game's own display, when this client offers it: it takes the arcs'
-- place, under the spot worked out for your character. Its own anchors are
-- kept and put back on leaving (and left alone while Edit Mode is open).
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

local function PlacePrd()
    local f = _G[PRD]
    if not (f and arcs and prdLive) then return end
    if EditModeManagerFrame and EditModeManagerFrame:IsShown() then return end
    if f:IsProtected() and InCombatLockdown() then return end
    if f:GetNumPoints() == 1 and select(2, f:GetPoint(1)) == arcs then return end
    if not prdPoints then
        prdPoints = {}
        for i = 1, f:GetNumPoints() do prdPoints[i] = { f:GetPoint(i) } end
    end
    f:ClearAllPoints()
    f:SetPoint("TOP", arcs, "BOTTOM", 0, -4)
end

-- our own bars step aside while the game's display is in use
local function UseArcs(on)
    if not arcs or arcs.barsOn == on then return end
    arcs.barsOn = on
    for _, r in ipairs({ arcs.healthBar, arcs.healthBar.back, arcs.powerBar, arcs.powerBar.back, arcs.health, arcs.power }) do
        r:SetShown(on)
    end
end

local function UpdatePrd()
    local live = PrdOffered()
    if live ~= prdLive then
        prdLive = live
        if not live then RestorePrd() end
    end
    UseArcs(not live)
    pcall(PlacePrd)
end

-- a bar takes the game's values as they are, hidden ones too; eased when
-- the client can
local function Feed(bar, cur, max)
    bar:SetMinMaxValues(0, max)
    if not (SMOOTH and pcall(bar.SetValue, bar, cur, SMOOTH)) then bar:SetValue(cur) end
end

local MANA = { r = 0.25, g = 0.5, b = 0.85 }
local function UpdateArcs()
    if not arcs or not arcs:IsShown() then return end
    local pType = UnitPowerType("player")
    if isSecret(pType) then pType = 0 end
    local c = pType ~= 0 and PowerBarColor and PowerBarColor[pType] or MANA
    arcs.powerBar:SetStatusBarColor(c.r or MANA.r, c.g or MANA.g, c.b or MANA.b)
    pcall(Feed, arcs.healthBar, UnitHealth("player"), UnitHealthMax("player"))
    pcall(Feed, arcs.powerBar, UnitPower("player", pType), UnitPowerMax("player", pType))
    -- (numbers can be hidden values in combat: the text takes them as they are)
    if not pcall(function() arcs.health:SetFormattedText("%s", Abbrev(UnitHealth("player"))) end) then
        arcs.health:SetText("")
    end
    if not pcall(function() arcs.power:SetFormattedText("%s", Abbrev(UnitPower("player", pType))) end) then
        arcs.power:SetText("")
    end
end

local function BuildArcs()
    if arcs then return end
    local f = CreateFrame("Frame", ARCS, UIParent)
    f:SetFrameStrata("LOW")
    f:SetSize(300, 300)
    f:EnableMouse(false)
    -- one curved bar: the dark track, and a status bar that fills upward
    local function Bar(side, point)
        local back = f:CreateTexture(nil, "BACKGROUND")
        back:SetTexture(MEDIA .. "arc_back_" .. side)
        back:SetVertexColor(0.05, 0.04, 0.03, 0.7)
        back:SetPoint(point)
        local bar = CreateFrame("StatusBar", nil, f)
        bar:SetPoint(point)
        bar:SetStatusBarTexture(MEDIA .. "arc_fill_" .. side)
        bar:SetOrientation("VERTICAL")
        bar:SetMinMaxValues(0, 1)
        bar:SetValue(1)
        bar:EnableMouse(false)
        bar.back = back
        return bar
    end
    f.healthBar, f.powerBar = Bar("l", "LEFT"), Bar("r", "RIGHT")
    f.healthBar:SetStatusBarColor(0.25, 0.68, 0.36)
    local function Number(bar)
        local fs = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        local font = fs:GetFont()
        if font then fs:SetFont(font, 10, "OUTLINE") end
        fs:SetPoint("TOP", bar, "BOTTOM", 0, -2)
        return fs
    end
    f.health, f.power = Number(f.healthBar), Number(f.powerBar)

    -- /ibui immersive move
    f.hint = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.hint:SetPoint("BOTTOM", f, "TOP", 0, 6)
    f.hint:SetText("Drag onto your character (health and mana sit just under this box)\nRight-click: back to the worked-out spot\n/ibui immersive move when done")
    f.hint:Hide()
    f.box = f:CreateTexture(nil, "BACKGROUND", nil, -8) -- what you drag, while moving
    f.box:SetAllPoints()
    f.box:SetColorTexture(1, 0.82, 0, 0.15)
    f.box:Hide()
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) if moving then self:StartMoving() end end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local cx, cy = self:GetCenter()
        local ux, uy = UIParent:GetCenter()
        local x, y = ArcSpot()
        ns.db.immersiveArcX, ns.db.immersiveArcY = (cx - ux) - x, (cy - uy) - y
    end)
    f:SetScript("OnMouseUp", function(self, button)
        if not moving or button ~= "RightButton" then return end
        ns.db.immersiveArcX, ns.db.immersiveArcY = nil, nil
        moving = false
        self.x = nil
        PlaceArcs()
        moving = true
    end)

    f:SetScript("OnEvent", UpdateArcs)
    for _, e in ipairs({ "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_UPDATE", "UNIT_POWER_FREQUENT",
        "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER" }) do
        pcall(f.RegisterUnitEvent, f, e, "player")
    end
    f:RegisterEvent("PLAYER_ENTERING_WORLD")
    f:Hide()
    arcs = f
end

function ns.ImmersiveMove()
    if not (ns.ImmersiveOn() and ns.db.immersiveHud and arcs) then
        return ns.Print("Switch immersive mode on first (/ibui immersive), with \"Interface only when needed\" on.")
    end
    moving = not moving
    arcs:EnableMouse(moving)
    arcs.hint:SetShown(moving)
    arcs.box:SetShown(moving)
    if moving then
        ns.Print("Drag the box onto your character; your health and mana sit just under it. /ibui immersive move again when done.")
    else
        arcs.x = nil
        PlaceArcs()
        ns.Print("Locked.")
    end
end

-------------------------------------------------------------------------------
--  HUD fade
-------------------------------------------------------------------------------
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

-- the reasons to show things: all (Edit Mode: everything), bars (combat, or
-- a spell or item on its way to a bar), engaged (combat or a living target)
local reasons = {}
local function Engaged()
    reasons.all = EditModeManagerFrame and EditModeManagerFrame:IsShown() or false
    local combat = InCombatLockdown() or UnitAffectingCombat("player")
    local book = PlayerSpellsFrame or SpellBookFrame
    reasons.bars = combat or GetCursorInfo() ~= nil or (book and book:IsShown()) or false
    reasons.engaged = combat or (UnitExists("target") and not UnitIsDead("target")) or false
end

local function Decide()
    if not pcall(Engaged) then reasons.all = true end -- can't tell: show everything
    local now = GetTime()
    for _, g in ipairs(GROUPS) do
        local active = reasons.all or (g.wake and reasons[g.wake])
        if not active and g.arcs then
            local ok, low = pcall(NotFull)
            active = moving or not ok or low
        end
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
        g.want = (g.last and now - g.last < LINGER) and 1 or 0
        Paint(g) -- also puts back an alpha the game reset
    end
    pcall(PlaceArcs) -- follows the zoom
    pcall(UpdatePrd)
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

local function HudOn()
    local now = GetTime()
    for _, g in ipairs(GROUPS) do
        g.alpha, g.want = 1, 1
        g.last = now - LINGER + 1.5 -- a moment to see it go
    end
    since = 0
    pcall(BuildArcs)
    if arcs then
        arcs:Show()
        arcs.x = nil
        pcall(PlaceArcs)
        UpdateArcs()
    end
    HudCVars()
    driver:SetScript("OnUpdate", OnUpdate)
    if ns.SetChatHidden and ns.db.chatPolish and not ns.db.chatHidden then ns.SetChatHidden(true, true) end
end

local function HudOff()
    HudCVars()
    if not driver:GetScript("OnUpdate") then return end
    driver:SetScript("OnUpdate", nil)
    for _, g in ipairs(GROUPS) do
        g.alpha, g.want = 1, 1
        Paint(g)
    end
    if arcs then
        moving = false
        arcs:EnableMouse(false)
        arcs.hint:Hide()
        arcs.box:Hide()
        arcs:Hide()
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
        ns.Print("Immersive mode on: health and mana beside your character, bars in combat, the rest under your mouse. /ibui immersive to leave; /ibui immersive move to place the arcs.")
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
