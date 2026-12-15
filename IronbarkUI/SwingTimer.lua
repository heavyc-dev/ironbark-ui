-------------------------------------------------------------------------------
--  Ironbark UI - swing timer on melee classes
--
--  Warriors, rogues, paladins and shamans get a swing timer on top of the
--  cast bar: exactly the cast bar's size, in its own frame art (its
--  background and border, copied) and its fill tinted your class color (how
--  casts get their colors, Theme.lua). Main hand right on the cast bar; the
--  off hand or ranged one above it. It fills over each swing (the game's
--  PLAYER_SWING event: how long the swing takes, which weapon), stays full
--  between swings in combat and goes when the fight does.
--
--  The game's own swing timer bars (an Edit Mode element) can't be made that
--  size or color, so they stay off: if Ironbark switched them on before, they
--  are switched off again; if you did, they're left to you.
--  Immersive mode has its own (Immersive.lua); these stand aside meanwhile.
-------------------------------------------------------------------------------
local _, ns = ...

local CVAR = "showSwingTimer"
local MELEE = { WARRIOR = true, ROGUE = true, PALADIN = true, SHAMAN = true }
local GAP = 4                         -- between the bars' art, in UI units
local OFF_SHADE = 0.75                -- off hand / ranged: your color, darker
local isSecret = issecretvalue or function() return false end

local _, CLASS = UnitClass("player")
local bars        -- [Enum.PlayerSwingType] = status bar (0 main, 1 off, 2 ranged)

local function CastBar() return PlayerCastingBarFrame or CastingBarFrame end

local function Wanted()
    return ns.db.meleeSwing and MELEE[CLASS] and not (ns.ImmersiveCast and ns.ImmersiveCast())
end

local function Tick(bar)
    if not (bar.start and Wanted()) then
        bar.start = nil
        return bar.holder:Hide()
    end
    if bar.plain then
        bar:SetValue(math.min(GetTime() - bar.start, bar.dur))
    else -- (a hidden length: the bar just fills)
        pcall(bar.SetValue, bar, GetTime() - bar.start)
    end
    -- done and out of combat: gone
    local done = not bar.plain or GetTime() - bar.start >= bar.dur
    if done and not UnitAffectingCombat("player") then
        bar.start = nil
        bar.holder:Hide()
    end
end

-- how far the cast bar's border art reaches above its frame (our copy
-- reaches as far above and below each bar)
local function Overhang(cb)
    local border, top = cb.Border, cb:GetTop()
    if border and border.GetTop and border:GetTop() and top then
        return math.max(0, border:GetTop() - top)
    end
    return 2
end

local function Build()
    if bars then return end
    local cb = CastBar()
    if not cb then return end
    bars = {}
    local c = C_ClassColor and C_ClassColor.GetClassColor(CLASS) or RAID_CLASS_COLORS[CLASS]
    local r, g, b = c and c.r or 0.9, c and c.g or 0.85, c and c.b or 0.7
    local step = Overhang(cb) * 2 + GAP
    for kind = 0, 2 do
        local holder = CreateFrame("Frame", nil, UIParent)
        holder:SetFrameStrata("MEDIUM") -- (the cast bar's own HIGH sits over menus)
        -- exactly the cast bar's width and height, stacked on it
        local row = kind == 0 and 1 or 2 -- off hand and ranged share the upper row
        holder:SetPoint("BOTTOMLEFT", cb, "TOPLEFT", 0, (row - 1) * cb:GetHeight() + row * step)
        holder:SetPoint("BOTTOMRIGHT", cb, "TOPRIGHT", 0, (row - 1) * cb:GetHeight() + row * step)
        holder:SetHeight(cb:GetHeight())
        holder:EnableMouse(false)
        if ns.CopyCastBarArt(cb, holder) == 0 then
            local bg = holder:CreateTexture(nil, "BACKGROUND")
            bg:SetAllPoints()
            bg:SetColorTexture(0, 0, 0, 0.6)
        end
        local bar = CreateFrame("StatusBar", nil, holder)
        bar:SetAllPoints(holder)
        bar:SetFrameLevel(holder:GetFrameLevel() + 1)
        local shade = kind == 0 and 1 or OFF_SHADE
        if not (ns.TintedCastFill and ns.TintedCastFill(bar, r * shade, g * shade, b * shade)) then
            bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
            bar:SetStatusBarColor(r * shade, g * shade, b * shade)
        end
        -- the game's swing timer marker at the leading edge
        local pip = bar:CreateTexture(nil, "OVERLAY")
        if pcall(pip.SetAtlas, pip, "ui-swingtimerbar-pip", true) and pip:GetAtlas() then
            pip:SetPoint("RIGHT", bar:GetStatusBarTexture(), "RIGHT", 0, 0)
            pip:SetHeight(cb:GetHeight() + 4)
        else
            pip:Hide()
        end
        bar:SetMinMaxValues(0, 1)
        bar:SetValue(0)
        bar:SetScript("OnUpdate", Tick)
        -- shown and hidden by its holder (a bar inside a hidden holder gets
        -- no "shown" of its own to bring the holder up with)
        bar.holder = holder
        holder:Hide()
        bars[kind] = bar
    end
end

local function HideAll()
    for _, bar in pairs(bars or {}) do
        bar.start = nil
        bar.holder:Hide()
    end
end

local function OnSwing(dur, kind)
    if not Wanted() then return end
    Build()
    local bar = bars and not isSecret(kind) and bars[kind or 0]
    if not bar then return end
    bar.start = GetTime()
    bar.plain = not isSecret(dur) and type(dur) == "number" and dur > 0
    bar.dur = bar.plain and dur or nil
    if not pcall(bar.SetMinMaxValues, bar, 0, dur) then return end
    bar:SetValue(0)
    bar.holder:Show()
end

-- the game's own bars: off again if Ironbark turned them on (it did so
-- before these existed); /ibui revert puts back what you had
local function NativeOff()
    if GetCVar(CVAR) == nil then return end
    local r = ns.db.revert
    if r and r.cvars and r.cvars[CVAR] == nil then r.cvars[CVAR] = GetCVar(CVAR) end
    if ns.db.swingTimerSet then
        SetCVar(CVAR, "0")
        ns.db.swingTimerSet = nil
    end
end

function ns.RefreshSwingTimer()
    NativeOff()
    if not Wanted() then HideAll() end
end

local ev = CreateFrame("Frame")
ev:SetScript("OnEvent", function(_, _, ...) ns.Try("swing timer", OnSwing, ...) end)

ns.OnLogin(function()
    ns.Try("swing timer", NativeOff)
    if MELEE[CLASS] then pcall(ev.RegisterEvent, ev, "PLAYER_SWING") end
end)
