-------------------------------------------------------------------------------
--  Ironbark UI - your own and the target frame as circles (two options, off
--  by default; Options > Frames)
--
--  The party circles (PartyRings.lua) for you and your target: the portrait
--  in the middle of a health and power ring, as big as the portrait and on
--  its spot, the name under it, the level badge on the rim (lower left for
--  you, lower right for the target, mirrored), a raid marker on top.
--  Same ring shape as the party circles (two rings unless that is "split").
--
--  Each is a secure unit button of our own (click: target; right-click: the
--  unit menu), as the target of target. Blizzard's frame stays where it is,
--  only its art, bars and icons are made invisible and it stops taking
--  clicks (out of combat), so what hangs off it still works and shows: the
--  class resource bar, the target's buffs and debuffs, its cast bar, the
--  pet / target of target / focus frames placed beside them.
-------------------------------------------------------------------------------
local _, ns = ...

local isSecret = issecretvalue or function() return false end

local NAME_H = 12
local GOLD = { 1, 0.82, 0 }
local MARKERS = "Interface\\TargetingFrame\\UI-RaidTargetingIcons"
local CIRCLE = "Interface\\CharacterFrame\\TempPortraitAlphaMask"

local function Shape()
    local s = ns.PartyShape and ns.PartyShape()
    return (s == "split") and "split" or "rings"
end

local SPECS = {
    player = {
        unit = "player", option = "selfCircle", name = "IronbarkUISelfCircle", badge = -1,
        blizz = function() return PlayerFrame end,
        portrait = function()
            local p = PlayerFrame
            return p and ((p.PlayerFrameContainer and p.PlayerFrameContainer.PlayerPortrait) or p.portrait)
        end,
        parts = function()
            local p = PlayerFrame
            return p and { p.PlayerFrameContainer, p.PlayerFrameContent } or {}
        end,
    },
    target = {
        unit = "target", option = "targetCircle", name = "IronbarkUITargetCircle", badge = 1,
        blizz = function() return TargetFrame end,
        portrait = function()
            local t = TargetFrame
            return t and ((t.TargetFrameContainer and t.TargetFrameContainer.Portrait) or t.portrait)
        end,
        parts = function()
            local t = TargetFrame
            return t and { t.TargetFrameContainer, t.TargetFrameContent } or {}
        end,
    },
}
local ORDER = { "player", "target" }
local frames = {}

-- a region's size in UI units
local function UISize(region)
    if not (region and (region:GetWidth() or 0) > 0) then return 60 end
    return region:GetWidth() * region:GetEffectiveScale() / UIParent:GetEffectiveScale()
end

-------------------------------------------------------------------------------
--  Looks
-------------------------------------------------------------------------------
local function Colors(f, unit)
    local r = f.ring
    -- health: players in class colors, others as their nameplate; grey dead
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
        r:SetHealthColor(0.5, 0.5, 0.5)
    elseif cc and (ns.db.classColors or unit ~= "player") then
        r:SetHealthColor(cc.r, cc.g, cc.b)
    elseif unit == "player" then
        r:SetHealthColor(0, 0.8, 0)
    else
        local ok, cr, cg, cb = pcall(UnitSelectionColor, unit)
        if ok and cr and not isSecret(cr) then r:SetHealthColor(cr, cg, cb) else r:SetHealthColor(0.9, 0.1, 0.1) end
    end
    local okT, _, token = pcall(UnitPowerType, unit)
    if okT and token and not isSecret(token) then
        local c = PowerBarColor and PowerBarColor[token]
        if c then r:SetPowerColor(c.r, c.g, c.b) else r:SetPowerColor(0, 0, 1) end
    end
end

-- the rim: a debuff you can remove, else threat (yours on the target)
local function Rim(f, unit)
    local dc = ns.DispelColor and ns.DispelColor(unit)
    if dc then
        f.ring:SetRimColor(dc[1], dc[2], dc[3])
        return
    end
    local ok, st
    if unit == "player" then
        ok, st = pcall(UnitThreatSituation, "player")
    else
        ok, st = pcall(UnitThreatSituation, "player", unit)
    end
    if ok and st and not isSecret(st) and st > 0 and GetThreatStatusColor then
        f.ring:SetRimColor(GetThreatStatusColor(st))
    else
        f.ring:SetRimColor()
    end
end

local function Level(f, unit)
    local t = f.badge.text
    local ok, lvl = pcall(UnitLevel, unit)
    if ok and lvl and not isSecret(lvl) then
        if lvl > 0 then
            t:SetText(lvl)
            local c = GetQuestDifficultyColor and GetQuestDifficultyColor(lvl)
            if c then t:SetTextColor(c.r, c.g, c.b) else t:SetTextColor(GOLD[1], GOLD[2], GOLD[3]) end
        else
            t:SetText("??")
            t:SetTextColor(1, 0.1, 0.1)
        end
    elseif ok and lvl then
        pcall(t.SetFormattedText, t, "%d", lvl)
    end
end

local function Marker(f, unit)
    local ok, i = pcall(GetRaidTargetIndex, unit)
    if ok and i and not isSecret(i) and SetRaidTargetIconTexture then
        SetRaidTargetIconTexture(f.marker, i)
        f.marker:Show()
    else
        f.marker:Hide()
    end
end

local function Update(f, what)
    local unit = f and f.unit
    if not (unit and UnitExists(unit)) then return end
    if what == nil or what == "portrait" then SetPortraitTexture(f.portrait, unit) end
    if what == nil then
        pcall(f.nameText.SetText, f.nameText, UnitName(unit))
        Level(f, unit)
        Marker(f, unit)
    end
    Colors(f, unit)
    Rim(f, unit)
    f.ring:SetTextShown(ns.RingTextWanted(f))
    f.ring:ShowUnit(unit)
end

-------------------------------------------------------------------------------
--  The frames
-------------------------------------------------------------------------------
-- where the portrait's top middle is, from Blizzard's frame's top left, in
-- f's units: a protected frame (ours) may not anchor to a texture, only to
-- a frame, so it anchors to Blizzard's frame at the portrait's offset
local function PortraitOffset(f, blizz, portrait)
    if not (blizz and portrait) then return nil end
    local pl, pt, pw = portrait:GetLeft(), portrait:GetTop(), portrait:GetWidth()
    local bl, bt = blizz:GetLeft(), blizz:GetTop()
    if not (pl and pt and pw and bl and bt) then return nil end
    local ps, bs, es = portrait:GetEffectiveScale(), blizz:GetEffectiveScale(), f:GetEffectiveScale()
    return ((pl + pw / 2) * ps - bl * bs) / es, (pt * ps - bt * bs) / es
end

-- sized and placed on the portrait's spot (out of combat)
local function Layout(f, spec)
    local portrait, blizz = spec.portrait(), spec.blizz()
    local d = math.floor(UISize(portrait) / 2 + 0.5) * 2
    local w = d + 40 -- names run wider than the circle
    f:SetSize(w, d + 2 + NAME_H)
    f:ClearAllPoints()
    local x, y = PortraitOffset(f, blizz, portrait)
    if x then
        f:SetPoint("TOP", blizz, "TOPLEFT", x, y)
    else
        -- not laid out yet (no target so far): placed again on the next change
        f:SetPoint("CENTER", UIParent, "CENTER", spec.badge * 200, -150)
    end
    if not f.ring or f.ring.__d ~= d or f.ring.__shape ~= Shape() then
        if f.ring then f.ring:Hide() end
        local r = ns.CreatePartyRing(f, d, Shape())
        r.__d, r.__shape = d, Shape()
        r:SetPoint("TOP", f, "TOP", 0, 0)
        f.ring = r
        -- the portrait, round, in the middle
        local pf = f.portraitFrame or CreateFrame("Frame", nil, f)
        f.portraitFrame = pf
        pf:SetSize(r.icon, r.icon)
        pf:ClearAllPoints()
        pf:SetPoint("CENTER", r, "CENTER", 0, 0)
        pf:SetFrameLevel(r.top + 1)
        if not f.portrait then
            f.portrait = pf:CreateTexture(nil, "ARTWORK")
            f.portrait:SetAllPoints()
            local m = pf:CreateMaskTexture()
            m:SetTexture(CIRCLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            m:SetAllPoints()
            f.portrait:AddMaskTexture(m)
        end
        r:SetCenter(f.portrait)
        -- level badge on the rim, lower left (you) or lower right (target)
        local size = ns.RingBadgeSize(r)
        f.badge = f.badge or ns.LevelCircle(f, size)
        f.badge:SetBadgeSize(size)
        f.badge:SetFrameLevel(r.top + 3)
        local k = d * (1 - math.sqrt(0.5)) / 2
        f.badge:ClearAllPoints()
        if spec.badge < 0 then
            f.badge:SetPoint("CENTER", r, "BOTTOMLEFT", k, k)
        else
            f.badge:SetPoint("CENTER", r, "BOTTOMRIGHT", -k, k)
        end
        -- raid marker on top of the circle
        f.markerFrame = f.markerFrame or CreateFrame("Frame", nil, f)
        f.markerFrame:SetAllPoints(r)
        f.markerFrame:SetFrameLevel(r.top + 3)
        f.marker = f.marker or f.markerFrame:CreateTexture(nil, "OVERLAY")
        f.marker:SetTexture(MARKERS)
        f.marker:SetSize(math.floor(d * 0.3), math.floor(d * 0.3))
        f.marker:ClearAllPoints()
        f.marker:SetPoint("CENTER", r, "TOP", 0, 0)
        f.marker:Hide()
    end
    f.nameText:ClearAllPoints()
    f.nameText:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -(d + 2))
    f.nameText:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, -(d + 2))
end

local function Build(spec)
    local f = CreateFrame("Button", spec.name, UIParent, "SecureUnitButtonTemplate")
    f.unit = spec.unit
    f:SetAttribute("unit", spec.unit)
    f:SetAttribute("*type1", "target")
    f:SetAttribute("*type2", "togglemenu")
    f:RegisterForClicks("AnyUp")
    f:SetFrameStrata("LOW")
    f.nameText = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.nameText:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    f.nameText:SetJustifyH("CENTER")
    f.nameText:SetWordWrap(false)
    f:SetScript("OnEnter", function(self)
        if UnitFrame_OnEnter then UnitFrame_OnEnter(self) end
        Update(self, "text")
    end)
    f:SetScript("OnLeave", function(self)
        if UnitFrame_OnLeave then UnitFrame_OnLeave(self) end
        Update(self, "text")
    end)
    f:HookScript("OnShow", function(self) Update(self) end)
    return f
end

-- Blizzard's frame: invisible and click-through while ours is on
local function Quiet(spec, on)
    local b = spec.blizz()
    if not b then return end
    for _, part in ipairs(spec.parts()) do
        if part then part:SetAlpha(on and 0 or 1) end
    end
    if not InCombatLockdown() then pcall(b.EnableMouse, b, not on) end
end

local function Enable(key)
    local spec = SPECS[key]
    if InCombatLockdown() then
        ns.RunOutOfCombat("circle:" .. key, function() Enable(key) end)
        return
    end
    local f = frames[key]
    if not ns.db[spec.option] then
        if f then
            if key == "target" then UnregisterUnitWatch(f) end
            f:Hide()
            Quiet(spec, false)
            ns.OfferClickCast(f, false)
        end
        return
    end
    f = f or Build(spec)
    frames[key] = f
    ns.OfferClickCast(f, true)
    Layout(f, spec)
    if key == "target" then RegisterUnitWatch(f) else f:Show() end
    Quiet(spec, true)
    Update(f)
end
ns.RefreshSelfCircle = function() Enable("player") end
ns.RefreshTargetCircle = function() Enable("target") end

local function ForUnit(unit, fn)
    for key, f in pairs(frames) do
        if f:IsShown() and (unit == nil or f.unit == unit or UnitIsUnit(f.unit, unit)) then fn(f, key) end
    end
end

ns.OnLogin(function()
    for _, key in ipairs(ORDER) do
        if ns.db[SPECS[key].option] then Enable(key) end
    end
    local ev = CreateFrame("Frame")
    for _, e in ipairs({ "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_UPDATE", "UNIT_POWER_FREQUENT",
        "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER", "UNIT_CONNECTION", "UNIT_FLAGS", "UNIT_AURA",
        "UNIT_THREAT_SITUATION_UPDATE", "UNIT_THREAT_LIST_UPDATE", "UNIT_PORTRAIT_UPDATE", "UNIT_MODEL_CHANGED",
        "UNIT_LEVEL", "UNIT_NAME_UPDATE", "UNIT_FACTION", "PLAYER_TARGET_CHANGED", "RAID_TARGET_UPDATE",
        "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD", "EDIT_MODE_LAYOUTS_UPDATED" }) do
        pcall(ev.RegisterEvent, ev, e)
    end
    ev:SetScript("OnEvent", function(_, event, unit)
        if not next(frames) then return end
        if event == "PLAYER_ENTERING_WORLD" or event == "EDIT_MODE_LAYOUTS_UPDATED" then
            -- the layout may have moved or resized the frames under us
            C_Timer.After(0.2, function()
                for _, key in ipairs(ORDER) do if ns.db[SPECS[key].option] then Enable(key) end end
            end)
            return
        end
        if event == "UNIT_PORTRAIT_UPDATE" or event == "UNIT_MODEL_CHANGED" then
            ForUnit(unit, function(f) pcall(Update, f, "portrait") end)
            return
        end
        if event == "PLAYER_TARGET_CHANGED" and frames.target then
            -- the target frame's scale (or, for the first target, its place)
            -- may have changed; in combat ours can't move until it ends
            ns.RunOutOfCombat("circle:target", function() Layout(frames.target, SPECS.target) end)
        end
        if event == "UNIT_THREAT_LIST_UPDATE" or not (event:find("^UNIT_") and unit) then
            -- target changed, markers, combat state: everything on both
            ForUnit(nil, function(f) pcall(Update, f) end)
            return
        end
        ForUnit(unit, function(f) pcall(Update, f, "values") end)
    end)
end)

-- for /ibui debug
function ns.CircleStats()
    local parts = {}
    for _, key in ipairs(ORDER) do
        local f = frames[key]
        parts[#parts + 1] = ("%s: option=%s shown=%s d=%s"):format(key, tostring(ns.db[SPECS[key].option]),
            tostring(f and f:IsShown()), tostring(f and f.ring and f.ring.__d))
    end
    return "circles: " .. table.concat(parts, "  ")
end
