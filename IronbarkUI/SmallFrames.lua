-------------------------------------------------------------------------------
--  Ironbark UI - small frames: target of target, focus and pet (options; on
--  by default)
--
--  Small frames in the party blocks' look (PartyBlocks.lua): gold name and
--  level on a plate, health and power bars in rounded bronze outlines, a class
--  icon for players.
--    * target of target: right of the target frame, centered on the cast
--      bar's line, like the player and target frames either side of it
--    * pet: its mirror image, left of your own frame on the same line
--    * focus: just above the target frame, with its own cast bar on top
--
--  Each is a secure unit button of our own (click: target it; right-click:
--  its menu), shown by the game whenever its unit exists. Blizzard's own
--  frames for them are put away while ours are on (target of target: its
--  setting off; focus and pet: moved under a hidden parent, out of combat).
--  Health, power and names can be hidden from addons in combat: they are only
--  handed to the bars and text (which take them), never compared.
-------------------------------------------------------------------------------
local _, ns = ...

local isSecret = issecretvalue or function() return false end

local W, H = 112, 40
local GAP = 6 -- target frame to these
local CAST_H = 10

-------------------------------------------------------------------------------
--  Where each one goes (out of combat)
-------------------------------------------------------------------------------
-- beside a unit frame (side 1 = right of it, -1 = left), its middle on the
-- cast bar's middle
local function PlaceOnCastLine(f, tf, side, fallbackX)
    local cb = PlayerCastingBarFrame or CastingBarFrame
    f:ClearAllPoints()
    if not tf then
        f:SetPoint("CENTER", UIParent, "CENTER", fallbackX, -150)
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
    if side > 0 then
        f:SetPoint("LEFT", tf, "RIGHT", GAP, dy)
    else
        f:SetPoint("RIGHT", tf, "LEFT", -GAP, dy)
    end
end

-- right of the target frame
local function PlaceToT(f) PlaceOnCastLine(f, TargetFrame, 1, 300) end
-- the mirror image: left of your own frame
local function PlacePet(f) PlaceOnCastLine(f, PlayerFrame, -1, -300) end

-- above the target frame, centered on it
local function PlaceFocus(f)
    local tf = TargetFrame
    f:ClearAllPoints()
    if not tf then
        f:SetPoint("CENTER", UIParent, "CENTER", 250, -60)
        return
    end
    f:SetPoint("BOTTOM", tf, "TOP", 0, GAP)
end

-------------------------------------------------------------------------------
--  Looks
-------------------------------------------------------------------------------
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

local function Update(f)
    local unit = f and f.unit
    if not (unit and f:IsVisible() and UnitExists(unit)) then return end
    local K = ns.BlockKit
    local hb, pb = f.hb, f.pb
    pcall(hb.SetMinMaxValues, hb, 0, UnitHealthMax(unit))
    pcall(hb.SetValue, hb, UnitHealth(unit))

    -- players in class colors, everyone else in the game's hostile / neutral /
    -- friendly color (the same one their nameplate uses); grey once dead
    local okP, isPlayer = pcall(UnitIsPlayer, unit)
    isPlayer = okP and not isSecret(isPlayer) and isPlayer
    local okD, dead = pcall(UnitIsDeadOrGhost, unit)
    local class
    if isPlayer then
        local ok, _, token = pcall(UnitClass, unit)
        if ok and not isSecret(token) then class = token end
    end
    local cc = class and ((C_ClassColor and C_ClassColor.GetClassColor(class)) or RAID_CLASS_COLORS[class])
    if okD and not isSecret(dead) and dead then
        hb:SetStatusBarColor(0.5, 0.5, 0.5)
    elseif cc then
        hb:SetStatusBarColor(cc.r, cc.g, cc.b)
    elseif not pcall(function() hb:SetStatusBarColor(UnitSelectionColor(unit)) end) then
        hb:SetStatusBarColor(0.9, 0.1, 0.1)
    end
    K.ShowClass(f.classIcon, class)

    local okT, pType, token = pcall(UnitPowerType, unit)
    if okT then
        pcall(pb.SetMinMaxValues, pb, 0, UnitPowerMax(unit, pType))
        pcall(pb.SetValue, pb, UnitPower(unit, pType))
        if not isSecret(token) then pb:SetStatusBarColor(K.PowerColor(token or "MANA")) end
    end

    pcall(f.nameText.SetText, f.nameText, UnitName(unit))

    local lt = f.lvl.text
    local okL, lvl = pcall(UnitLevel, unit)
    if okL and not isSecret(lvl) and lvl then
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

-- the focus's cast bar: the game's own small cast bar, given the focus unit,
-- tinted like yours (Theme.lua). Skipped if this client lacks the template.
local function CastBar(f, unit)
    for _, tmpl in ipairs({ "SmallCastingBarFrameTemplate", "CastingBarFrameTemplate" }) do
        local ok, bar = pcall(CreateFrame, "StatusBar", nil, f, tmpl)
        if ok and bar and bar.SetUnit then
            bar:SetSize(W - 8, CAST_H)
            bar:SetPoint("BOTTOM", f, "TOP", 0, 6)
            if pcall(bar.SetUnit, bar, unit, false, true) then
                if ns.HookOtherCastBar then pcall(ns.HookOtherCastBar, bar) end
                return bar
            end
            bar:Hide()
        end
    end
end

-------------------------------------------------------------------------------
--  The frames
-------------------------------------------------------------------------------
local hidden = CreateFrame("Frame")
hidden:Hide()

-- a Blizzard frame under our hidden parent while ours is on; only touched
-- once we have moved it, so turning ours off gives it back
local function Stow(b, on)
    if not b or InCombatLockdown() then return end
    if on then
        if b:GetParent() ~= hidden then
            b.__ibuiParent = b:GetParent()
            b:SetParent(hidden)
        end
    elseif b:GetParent() == hidden then
        b:SetParent(b.__ibuiParent or UIParent)
    end
end

local SPECS = {
    tot = {
        unit = "targettarget", option = "totFrame", name = "IronbarkUIToT", place = PlaceToT,
        -- Blizzard's own little target-of-target frame: off while ours is on
        quiet = function(on)
            if not InCombatLockdown() then pcall(SetCVar, "showTargetOfTarget", on and "0" or "1") end
            local b = (TargetFrame and TargetFrame.totFrame) or _G.TargetFrameToT
            if not b then return end
            if not b.__ibuiQuiet then
                b.__ibuiQuiet = true
                b:HookScript("OnShow", function(self) if ns.db.totFrame then self:SetAlpha(0) end end)
            end
            b:SetAlpha(on and 0 or 1)
        end,
    },
    focus = {
        unit = "focus", option = "focusFrame", name = "IronbarkUIFocus", place = PlaceFocus, cast = true,
        -- Blizzard's focus frame (and its cast bar)
        quiet = function(on) Stow(FocusFrame, on) end,
    },
    pet = {
        unit = "pet", option = "petFrame", name = "IronbarkUIPet", place = PlacePet,
        quiet = function(on) Stow(PetFrame, on) end,
    },
}
-- immersive mode's target frame (Immersive.lua sets the switch with the
-- mode): the same small frame, a little bigger, at the top middle
SPECS.itarget = {
    unit = "target", option = "immersiveTarget", name = "IronbarkUIImmersiveTarget",
    place = function(f)
        f:SetScale(1.3)
        f:ClearAllPoints()
        f:SetPoint("TOP", UIParent, "TOP", 0, -36 / 1.3)
    end,
    quiet = function() end,
}
local ORDER = { "tot", "focus", "pet", "itarget" }
local frames = {} -- [key] = button

local function Build(spec)
    local f = CreateFrame("Button", spec.name, UIParent, "SecureUnitButtonTemplate")
    f:SetSize(W, H)
    f.unit = spec.unit
    f:SetAttribute("unit", spec.unit)
    f:SetAttribute("*type1", "target")
    f:SetAttribute("*type2", "togglemenu")
    f:RegisterForClicks("AnyUp")
    Dress(f)
    if spec.cast then f.castBar = CastBar(f, spec.unit) end
    f:SetScript("OnEnter", function(self)
        if UnitFrame_OnEnter then UnitFrame_OnEnter(self) end
    end)
    f:SetScript("OnLeave", function(self)
        if UnitFrame_OnLeave then UnitFrame_OnLeave(self) end
    end)
    f:HookScript("OnShow", Update)
    -- a light poll while shown (targettarget sends no events of its own)
    local t = 0
    f:SetScript("OnUpdate", function(self, elapsed)
        t = t + elapsed
        if t < 0.2 then return end
        t = 0
        Update(self)
    end)
    return f
end

local function Enable(key)
    local spec = SPECS[key]
    if ns.NativeFramesLoaded() then return end -- Better Native Frames has its own
    if InCombatLockdown() then
        ns.RunOutOfCombat("small:" .. key, function() Enable(key) end)
        return
    end
    local f = frames[key]
    if not ns.db[spec.option] then
        if f then
            UnregisterUnitWatch(f)
            f:Hide()
            ns.OfferClickCast(f, false)
        end
        spec.quiet(false)
        return
    end
    f = f or Build(spec)
    frames[key] = f
    ns.OfferClickCast(f, true)
    spec.place(f)
    RegisterUnitWatch(f)
    spec.quiet(true)
    Update(f)
end
ns.RefreshToT = function() Enable("tot") end
ns.RefreshFocus = function() Enable("focus") end
ns.RefreshPet = function() Enable("pet") end
ns.RefreshImmersiveTarget = function() Enable("itarget") end

local function PlaceAll()
    if InCombatLockdown() then return end
    for _, key in ipairs(ORDER) do
        local f = frames[key]
        if f and ns.db[SPECS[key].option] then SPECS[key].place(f) end
    end
end

ns.OnLogin(function()
    for _, key in ipairs(ORDER) do
        if ns.db[SPECS[key].option] then Enable(key) end
    end
    local ev = CreateFrame("Frame")
    for _, e in ipairs({ "PLAYER_TARGET_CHANGED", "PLAYER_FOCUS_CHANGED", "UNIT_TARGET", "UNIT_PET",
        "PLAYER_ENTERING_WORLD", "EDIT_MODE_LAYOUTS_UPDATED", "PLAYER_REGEN_ENABLED" }) do
        pcall(ev.RegisterEvent, ev, e)
    end
    ev:SetScript("OnEvent", function(_, event, unit)
        if event == "UNIT_TARGET" and unit ~= "target" then return end
        if event == "UNIT_PET" and unit ~= "player" then return end
        if event == "PLAYER_TARGET_CHANGED" or event == "UNIT_TARGET" or event == "PLAYER_FOCUS_CHANGED"
            or event == "UNIT_PET" then
            for _, f in pairs(frames) do Update(f) end
            return
        end
        if event == "PLAYER_REGEN_ENABLED" then
            -- Blizzard's frames may have been handed back mid-fight
            if ns.db.focusFrame then SPECS.focus.quiet(true) end
            if ns.db.petFrame then SPECS.pet.quiet(true) end
        end
        -- the layout (or the target frame's size) may have moved things
        C_Timer.After(0.2, PlaceAll)
    end)
end)

-------------------------------------------------------------------------------
--  Demo samples (PartyBlocks.lua's /ibui demo), where ours go
-------------------------------------------------------------------------------
local function Sample(parent, place, name, level, color, label)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(W, H)
    Dress(f)
    place(f)
    f.hb:SetValue(0.65)
    f.hb:SetStatusBarColor(color[1], color[2], color[3])
    f.pb:SetValue(0.5)
    f.pb:SetStatusBarColor(ns.BlockKit.PowerColor("MANA"))
    f.nameText:SetText(name)
    f.classIcon:Hide()
    f.lvl.text:SetText(level)
    local c = GetQuestDifficultyColor and GetQuestDifficultyColor(level)
    if c then f.lvl.text:SetTextColor(c.r, c.g, c.b) end
    local l = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    l:SetText(label)
    return f, l
end

function ns.BuildToTDemo(parent)
    local _, l = Sample(parent, PlaceToT, "Gnoll Brute", 58, { 1, 0, 0 }, "Target of target")
    l:SetPoint("BOTTOM", l:GetParent(), "TOP", 0, 4)
    local _, pl = Sample(parent, PlacePet, "Wolf", 58, { 0, 0.8, 0 }, "Pet")
    pl:SetPoint("BOTTOM", pl:GetParent(), "TOP", 0, 4)

    local f, fl = Sample(parent, PlaceFocus, "Gnoll Mystic", 57, { 1, 0, 0 }, "Focus")
    -- a sample cast bar where the focus's goes
    local cb = CreateFrame("StatusBar", nil, f)
    cb:SetSize(W - 8, CAST_H)
    cb:SetPoint("BOTTOM", f, "TOP", 0, 6)
    cb:SetStatusBarTexture(ns.BlockKit.BAR)
    cb:SetMinMaxValues(0, 1)
    cb:SetValue(0.6)
    cb:SetStatusBarColor(1, 0.7, 0)
    local bg = cb:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.6)
    local ct = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ct:SetPoint("CENTER")
    ct:SetText("Fireball")
    fl:SetPoint("BOTTOM", cb, "TOP", 0, 3)
end

-- for /ibui debug
function ns.ToTStats()
    local parts = {}
    for _, key in ipairs(ORDER) do
        local f = frames[key]
        parts[#parts + 1] = ("%s: option=%s built=%s shown=%s at=%s,%s%s"):format(key,
            tostring(ns.db[SPECS[key].option]), tostring(f ~= nil), tostring(f and f:IsShown()),
            tostring(f and f:GetLeft() and math.floor(f:GetLeft())),
            tostring(f and f:GetTop() and math.floor(f:GetTop())),
            key == "focus" and (" cast=" .. tostring(f and f.castBar ~= nil)) or "")
    end
    return table.concat(parts, "  ")
end
