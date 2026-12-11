-------------------------------------------------------------------------------
--  Ironbark UI - shaman: the shared shock cooldown
--
--  Earth, Flame and Frost Shock share one cooldown. When you cast one, its
--  icon appears in the row under your own frame (beside Lightning Shield,
--  see the HoT row in Buffs.lua) with the time left, and goes away when you
--  can shock again. Display only.
--
--  The game hides cooldowns from addons in combat on this client, so the
--  timer starts from your cast: the length is read when the game shows it,
--  else the last length seen (6 seconds until one has been read; talents can
--  shorten it).
-------------------------------------------------------------------------------
local _, ns = ...

local _, CLASS = UnitClass("player")
if CLASS ~= "SHAMAN" then return end

local isSecret = issecretvalue or function() return false end
local SIZE, PAD = 20, 2
local SHOCK_IDS = { 8042, 8050, 8056 } -- Earth, Flame, Frost Shock (rank 1)

local shocks -- [spell name] = true
local lastDuration = 6
local f

local function Shocks()
    if shocks then return shocks end
    shocks = {}
    for _, id in ipairs(SHOCK_IDS) do
        local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)
        if name then shocks[name] = true end
    end
    return shocks
end

local function Frame()
    if f then return f end
    f = CreateFrame("Frame", "IronbarkShockCooldown", UIParent)
    f:SetSize(SIZE, SIZE)
    f:SetFrameStrata("MEDIUM")
    f:EnableMouse(false)
    f:Hide()
    local edge = f:CreateTexture(nil, "BACKGROUND")
    edge:SetPoint("TOPLEFT", -1, 1)
    edge:SetPoint("BOTTOMRIGHT", 1, -1)
    edge:SetColorTexture(0, 0, 0, 0.8)
    f.tex = f:CreateTexture(nil, "ARTWORK")
    f.tex:SetAllPoints()
    f.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    f.cd = CreateFrame("Cooldown", nil, f, "CooldownFrameTemplate")
    f.cd:SetAllPoints()
    f.cd:SetDrawEdge(false)
    f.cd:SetScript("OnCooldownDone", function() f:Hide() end)
    return f
end

-- second spot of the row under your frame (Lightning Shield takes the first)
local function Place()
    if not f then return end
    local host = ns.PlayerHotHost and ns.PlayerHotHost()
    f:ClearAllPoints()
    if host and host:GetLeft() then
        f:SetScale(host:GetScale())
        f:SetPoint("TOPLEFT", host, "TOPLEFT", SIZE + PAD, 0)
    else
        local p = PlayerFrame and (PlayerFrame.manabar or PlayerFrame)
        f:SetScale(1)
        if p then f:SetPoint("TOPLEFT", p, "BOTTOMLEFT", SIZE + PAD, -3)
        else f:SetPoint("CENTER", UIParent, "CENTER", 0, -120) end
    end
end

local function Start(spellID)
    if not ns.db.shockCooldown then return end
    if not spellID or isSecret(spellID) then return end
    local name = C_Spell.GetSpellName(spellID)
    if not name or isSecret(name) or not Shocks()[name] then return end
    local ok, info = pcall(C_Spell.GetSpellCooldown, spellID)
    local d = ok and info and info.duration
    if d and not isSecret(d) and d > 1.5 then lastDuration = d end -- longer than the global cooldown
    Frame()
    f.tex:SetTexture(C_Spell.GetSpellTexture(spellID))
    if not f:IsShown() then Place() end
    f.cd:SetCooldown(GetTime(), lastDuration)
    f:Show()
end

function ns.RefreshShock()
    if not ns.db.shockCooldown and f then f:Hide() end
    Place()
end

local ev = CreateFrame("Frame")
ev:SetScript("OnEvent", function(_, event, _, _, spellID)
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        Start(spellID)
    elseif event == "SPELLS_CHANGED" then
        shocks = nil
    else
        Place() -- the row may have moved
    end
end)
ns.OnLogin(function()
    ev:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    ev:RegisterEvent("SPELLS_CHANGED")
    ev:RegisterEvent("PLAYER_REGEN_DISABLED")
    ev:RegisterEvent("GROUP_ROSTER_UPDATE")
end)
