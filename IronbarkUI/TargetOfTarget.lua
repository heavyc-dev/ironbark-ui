-------------------------------------------------------------------------------
--  Ironbark UI - target of target (an option; on by default)
--
--  Who your target is targeting, as a small frame in the party blocks' look
--  (PartyBlocks.lua): gold name and level on a plate, health and power bars in
--  rounded bronze outlines, a class icon for players. It sits right of the
--  target frame, centered on the cast bar's line, like the player and target
--  frames either side of it.
--
--  A secure unit button of our own (click: target it; right-click: its menu),
--  shown by the game whenever your target has a target. Blizzard's own small
--  target-of-target frame is switched off while this one is on.
--  Health, power and names can be hidden from addons in combat: they are only
--  handed to the bars and text (which take them), never compared.
-------------------------------------------------------------------------------
local _, ns = ...

local isSecret = issecretvalue or function() return false end

local UNIT = "targettarget"
local W, H = 112, 40
local GAP = 6 -- target frame to this one

-- right of the target frame, its middle on the cast bar's middle (out of combat)
local function Place(f)
    local tf = TargetFrame
    local cb = PlayerCastingBarFrame or CastingBarFrame
    f:ClearAllPoints()
    if not tf then
        f:SetPoint("CENTER", UIParent, "CENTER", 300, -150)
        return
    end
    local dy = 0
    local _, ty = tf:GetCenter()
    local cy
    if cb then cy = select(2, cb:GetCenter()) end
    local es = f:GetEffectiveScale()
    if ty and cy and es > 0 then
        dy = (cy * cb:GetEffectiveScale() - ty * tf:GetEffectiveScale()) / es
    end
    f:SetPoint("LEFT", tf, "RIGHT", GAP, dy)
end

-- the pieces, on a frame of W x H (the real one or the demo's)
local function Dress(f)
    local K = ns.BlockKit
    local m = K.Metrics(H, K.TOT)
    K.Decorate(f, m)
    f.hb = CreateFrame("StatusBar", nil, f)
    f.pb = CreateFrame("StatusBar", nil, f)
    K.PlaceBars(f, f.hb, f.pb, m)
    f.hb:SetMinMaxValues(0, 1)
    f.pb:SetMinMaxValues(0, 1)
    f.nameText = f:CreateFontString(nil, "OVERLAY")
    K.StyleName(f.nameText, f, nil, m)
    f.classIcon = K.ClassIcon(f)
    K.PlaceClass(f.classIcon, f, m)
    f.lvl = CreateFrame("Frame", nil, f)
    f.lvl:SetFrameLevel(f:GetFrameLevel() + 8)
    f.lvl.text = f.lvl:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    K.PlaceLevel(f.lvl, f, m)
end

-------------------------------------------------------------------------------
--  The real frame
-------------------------------------------------------------------------------
local tot

local function Update()
    local f = tot
    if not (f and f:IsVisible() and UnitExists(UNIT)) then return end
    local K = ns.BlockKit
    local hb, pb = f.hb, f.pb
    pcall(hb.SetMinMaxValues, hb, 0, UnitHealthMax(UNIT))
    pcall(hb.SetValue, hb, UnitHealth(UNIT))

    -- players in class colors, everyone else in the game's hostile / neutral /
    -- friendly color (the same one their nameplate uses); grey once dead
    local okP, isPlayer = pcall(UnitIsPlayer, UNIT)
    isPlayer = okP and not isSecret(isPlayer) and isPlayer
    local okD, dead = pcall(UnitIsDeadOrGhost, UNIT)
    local class
    if isPlayer then
        local ok, _, token = pcall(UnitClass, UNIT)
        if ok and not isSecret(token) then class = token end
    end
    local cc = class and ((C_ClassColor and C_ClassColor.GetClassColor(class)) or RAID_CLASS_COLORS[class])
    if okD and dead and not isSecret(dead) then
        hb:SetStatusBarColor(0.5, 0.5, 0.5)
    elseif cc then
        hb:SetStatusBarColor(cc.r, cc.g, cc.b)
    elseif not pcall(function() hb:SetStatusBarColor(UnitSelectionColor(UNIT)) end) then
        hb:SetStatusBarColor(0.9, 0.1, 0.1)
    end
    K.ShowClass(f.classIcon, class)

    local okT, pType, token = pcall(UnitPowerType, UNIT)
    if okT then
        pcall(pb.SetMinMaxValues, pb, 0, UnitPowerMax(UNIT, pType))
        pcall(pb.SetValue, pb, UnitPower(UNIT, pType))
        if not isSecret(token) then pb:SetStatusBarColor(K.PowerColor(token or "MANA")) end
    end

    pcall(f.nameText.SetText, f.nameText, UnitName(UNIT))

    local lt = f.lvl.text
    local okL, lvl = pcall(UnitLevel, UNIT)
    if okL and lvl and not isSecret(lvl) then
        if lvl > 0 then
            lt:SetText(lvl)
            local c = GetQuestDifficultyColor and GetQuestDifficultyColor(lvl)
            if c then lt:SetTextColor(c.r, c.g, c.b) else lt:SetTextColor(1, 0.82, 0) end
        else
            lt:SetText("??")
            lt:SetTextColor(1, 0.1, 0.1)
        end
    elseif okL and lvl then
        pcall(lt.SetFormattedText, lt, "%d", lvl)
    end
end

-- Blizzard's own little target-of-target frame: off while ours is on
local function QuietBlizzard(on)
    if not InCombatLockdown() then pcall(SetCVar, "showTargetOfTarget", on and "0" or "1") end
    local b = (TargetFrame and TargetFrame.totFrame) or _G.TargetFrameToT
    if not b then return end
    if not b.__ibuiQuiet then
        b.__ibuiQuiet = true
        b:HookScript("OnShow", function(self) if ns.db.totFrame then self:SetAlpha(0) end end)
    end
    b:SetAlpha(on and 0 or 1)
end

local function Build()
    local f = CreateFrame("Button", "IronbarkUIToT", UIParent, "SecureUnitButtonTemplate")
    f:SetSize(W, H)
    f.unit = UNIT
    f:SetAttribute("unit", UNIT)
    f:SetAttribute("*type1", "target")
    f:SetAttribute("*type2", "togglemenu")
    f:RegisterForClicks("AnyUp")
    Dress(f)
    f:SetScript("OnEnter", function(self)
        if UnitFrame_OnEnter then UnitFrame_OnEnter(self) end
    end)
    f:SetScript("OnLeave", function(self)
        if UnitFrame_OnLeave then UnitFrame_OnLeave(self) end
    end)
    f:HookScript("OnShow", Update)
    -- targettarget sends no events of its own: a light poll while shown
    local t = 0
    f:SetScript("OnUpdate", function(_, elapsed)
        t = t + elapsed
        if t < 0.2 then return end
        t = 0
        Update()
    end)
    return f
end

local function Enable()
    if InCombatLockdown() then
        ns.RunOutOfCombat("tot", Enable)
        return
    end
    if not ns.db.totFrame then
        if tot then
            UnregisterUnitWatch(tot)
            tot:Hide()
        end
        QuietBlizzard(false)
        return
    end
    tot = tot or Build()
    Place(tot)
    RegisterUnitWatch(tot)
    QuietBlizzard(true)
    Update()
end
ns.RefreshToT = Enable

ns.OnLogin(function()
    if not ns.db.totFrame then return end
    Enable()
    local ev = CreateFrame("Frame")
    for _, e in ipairs({ "PLAYER_TARGET_CHANGED", "UNIT_TARGET", "PLAYER_ENTERING_WORLD",
        "EDIT_MODE_LAYOUTS_UPDATED", "PLAYER_REGEN_ENABLED" }) do
        pcall(ev.RegisterEvent, ev, e)
    end
    ev:SetScript("OnEvent", function(_, event, unit)
        if event == "UNIT_TARGET" and unit ~= "target" then return end
        if event == "PLAYER_TARGET_CHANGED" or event == "UNIT_TARGET" then
            Update()
            return
        end
        -- the layout (or the target frame's size) may have moved things
        C_Timer.After(0.2, function()
            if tot and ns.db.totFrame and not InCombatLockdown() then Place(tot) end
        end)
    end)
end)

-------------------------------------------------------------------------------
--  Demo sample (PartyBlocks.lua's /ibui demo): a hostile mob, where ours goes
-------------------------------------------------------------------------------
function ns.BuildToTDemo(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(W, H)
    Dress(f)
    Place(f)
    f.hb:SetValue(0.65)
    f.hb:SetStatusBarColor(1, 0, 0)
    f.pb:SetValue(0.5)
    f.pb:SetStatusBarColor(ns.BlockKit.PowerColor("MANA"))
    f.nameText:SetText("Gnoll Brute")
    f.classIcon:Hide()
    f.lvl.text:SetText(58)
    local c = GetQuestDifficultyColor and GetQuestDifficultyColor(58)
    if c then f.lvl.text:SetTextColor(c.r, c.g, c.b) end
    local l = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    l:SetPoint("BOTTOM", f, "TOP", 0, 4)
    l:SetText("Target of target")
end

-- for /ibui debug
function ns.ToTStats()
    return ("tot: option=%s built=%s shown=%s at=%s,%s"):format(tostring(ns.db.totFrame), tostring(tot ~= nil),
        tostring(tot and tot:IsShown()), tostring(tot and tot:GetLeft() and math.floor(tot:GetLeft())),
        tostring(tot and tot:GetTop() and math.floor(tot:GetTop())))
end
