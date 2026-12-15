-------------------------------------------------------------------------------
--  Ironbark UI - QuestPlates.lua
--  A small icon beside the nameplate of anything one of your quests still
--  needs: a sword for something to kill, a bag for something to loot from.
--
--  Which units count comes from the game itself: a unit's tooltip lists the
--  quest objectives it belongs to ("Boar Meat: 2/8"), and that is read here
--  as data (no tooltip is shown). An objective that is still open marks the
--  unit; whether it is a kill or a loot objective comes from the quest log
--  (an item to collect: bag; anything else: sword).
--
--  The icon hangs on the plate's unit frame, beside its health bar, so it
--  goes wherever the plate goes (immersive mode moves the target's to the
--  top). Display only; nothing here touches how the plate itself works.
--  Where the game won't give the tooltip (it hides some text in combat), a
--  plate keeps the icon it had.
-------------------------------------------------------------------------------
local _, ns = ...

local isSecret = issecretvalue or function() return false end

local ART = {
    kill = "Interface\\CURSOR\\Attack", -- the sword of the attack cursor
    loot = "Interface\\CURSOR\\Pickup", -- the bag of the loot cursor
}
local SIZE = 18

local LINE = Enum and Enum.TooltipDataLineType or {}
local T_OBJECTIVE, T_TITLE, T_PLAYER = LINE.QuestObjective or 8, LINE.QuestTitle or 17, LINE.QuestPlayer or 18

-------------------------------------------------------------------------------
--  The quest log: what each open objective is (by its name, without the count)
-------------------------------------------------------------------------------
-- "Boar Meat: 2/8", "2/8 Boar Meat", " - Boar Meat (2/8)" -> "boar meat"
local function Name(text)
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    text = text:gsub("%d+%s*/%s*%d+", ""):gsub("%(%s*%d+%%%s*%)", ""):gsub("[%(%)]", "")
    text = text:gsub("^[%s%-:]+", ""):gsub("[%s%-:]+$", "")
    return text:lower()
end

local kinds -- name -> "loot" / "kill"; nil: read again

local function Kinds()
    if kinds then return kinds end
    kinds = {}
    local Q = C_QuestLog
    if not (Q and Q.GetNumQuestLogEntries and Q.GetQuestIDForLogIndex and Q.GetQuestObjectives) then return kinds end
    for i = 1, Q.GetNumQuestLogEntries() or 0 do
        local ok, list = pcall(function()
            local id = Q.GetQuestIDForLogIndex(i)
            return id and Q.GetQuestObjectives(id)
        end)
        for _, o in ipairs(ok and list or {}) do
            if type(o.text) == "string" and not isSecret(o.text) and not o.finished then
                kinds[Name(o.text)] = (o.type == "item") and "loot" or "kill"
            end
        end
    end
    return kinds
end

-------------------------------------------------------------------------------
--  One unit: "kill", "loot" or nil. Errors (hidden text) are the caller's.
-------------------------------------------------------------------------------
local function KindOf(unit)
    local data = C_TooltipInfo.GetUnit(unit)
    if not data or not data.lines then return nil end
    local me = UnitName("player")
    local mine, kind = true, nil
    for _, line in ipairs(data.lines) do
        local t, text = line.type, line.leftText
        if t == T_TITLE then
            mine = true
        elseif t == T_PLAYER then
            -- in a group each member's progress is listed under their name
            mine = (text == me)
        elseif t == T_OBJECTIVE and mine and type(text) == "string" then
            local have, need = text:match("(%d+)%s*/%s*(%d+)")
            local pct = text:match("(%d+)%%")
            local open
            if have then
                open = tonumber(have) < tonumber(need)
            elseif pct then
                open = tonumber(pct) < 100
            end
            if open then
                local k = Kinds()[Name(text)] or "kill"
                if k == "loot" then return "loot" end -- (a bag says more than a sword)
                kind = k
            end
        end
    end
    return kind
end

-------------------------------------------------------------------------------
--  The icons
-------------------------------------------------------------------------------
local icons = setmetatable({}, { __mode = "k" }) -- unit frame -> icon
local shown = {}                                  -- nameplate unit -> icon

local function IconOn(uf)
    local ic = icons[uf]
    if ic then return ic end
    ic = CreateFrame("Frame", nil, uf)
    ic:SetSize(SIZE, SIZE)
    ic:EnableMouse(false)
    ic:SetFrameLevel(uf:GetFrameLevel() + 5)
    ic.tex = ic:CreateTexture(nil, "OVERLAY")
    ic.tex:SetAllPoints()
    ic:SetPoint("RIGHT", uf.HealthBarsContainer or uf.healthBar or uf, "LEFT", -2, 0)
    ic:Hide()
    icons[uf] = ic
    return ic
end

local function Update(unit)
    if type(unit) ~= "string" or isSecret(unit) then return end
    local okP, base = pcall(C_NamePlate.GetNamePlateForUnit, unit)
    local uf = okP and base and base.UnitFrame
    if not uf then return end
    local kind
    if ns.db.questPlates then
        local ok, k = pcall(KindOf, unit)
        if not ok then return end -- can't be read right now: as it was
        kind = k
    end
    if not kind then
        if icons[uf] then icons[uf]:Hide() end
        shown[unit] = nil
        return
    end
    local ic = IconOn(uf)
    if ic.kind ~= kind then
        ic.kind = kind
        ic.tex:SetTexture(ART[kind])
    end
    ic:Show()
    shown[unit] = ic
end

local function UpdateAll()
    local ok, plates = pcall(C_NamePlate.GetNamePlates)
    for _, base in ipairs(ok and plates or {}) do
        local unit = base.namePlateUnitToken or (base.UnitFrame and base.UnitFrame.unit)
        if unit then pcall(Update, unit) end
    end
end

-- (quest progress comes in bursts: once, a moment later)
local queued
local function Soon()
    if queued then return end
    queued = true
    C_Timer.After(0.3, function()
        queued = nil
        kinds = nil
        UpdateAll()
    end)
end

function ns.RefreshQuestPlates()
    if not ns.db.questPlates then
        for unit, ic in pairs(shown) do
            ic:Hide()
            shown[unit] = nil
        end
        return
    end
    Soon()
end

ns.OnLogin(function()
    if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit and C_NamePlate.GetNamePlates
        and C_TooltipInfo and C_TooltipInfo.GetUnit) then
        return
    end
    local f = CreateFrame("Frame")
    f:SetScript("OnEvent", function(_, event, unit)
        if event == "NAME_PLATE_UNIT_ADDED" then
            -- (after the game has given the plate its unit frame)
            C_Timer.After(0, function() pcall(Update, unit) end)
        elseif event == "NAME_PLATE_UNIT_REMOVED" then
            local ic = type(unit) == "string" and not isSecret(unit) and shown[unit]
            if ic then
                ic:Hide()
                shown[unit] = nil
            end
        else
            Soon()
        end
    end)
    for _, e in ipairs({ "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "QUEST_LOG_UPDATE",
        "QUEST_ACCEPTED", "QUEST_REMOVED", "PLAYER_ENTERING_WORLD" }) do
        pcall(f.RegisterEvent, f, e)
    end
    pcall(f.RegisterUnitEvent, f, "UNIT_QUEST_LOG_CHANGED", "player")
end)
