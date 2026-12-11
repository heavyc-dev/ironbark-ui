-------------------------------------------------------------------------------
--  Ironbark UI - Loot
--  Optional fast auto loot (off by default): the moment the loot list is ready
--  every slot is taken at once, instead of the game's one-by-one pace. Only
--  when auto loot applies (the game's setting, flipped by its modifier key;
--  in controller mode, always).
--
--  The loot window is invisible meanwhile (alpha 0: it is never moved,
--  reparented or hidden, so Edit Mode and the game's own show / hide are
--  untouched). It comes back the moment something can't be taken: full bags,
--  a bind confirmation, a pending roll, a locked item, or anything still
--  there half a second later.
-------------------------------------------------------------------------------
local _, ns = ...

local LEFTOVER_DELAY = 0.5

local looting, session = false, 0

local function SetWindowHidden(hidden)
    if LootFrame then LootFrame:SetAlpha(hidden and 0 or 1) end
end

local function TakeAll()
    local allTaken = true
    for slot = GetNumLootItems(), 1, -1 do
        local _, _, _, _, _, locked = GetLootSlotInfo(slot)
        if locked then
            allTaken = false
        else
            LootSlot(slot)
        end
    end
    return allTaken
end

local function AnythingLeft()
    for slot = 1, GetNumLootItems() do
        if LootSlotHasItem(slot) then return true end
    end
    return false
end

local BLOCKED -- error texts that mean an item stayed in the window
local function IsBlocked(message)
    if not BLOCKED then
        BLOCKED = {}
        for _, text in ipairs({ ERR_INV_FULL, ERR_ITEM_MAX_COUNT, ERR_LOOT_ROLL_PENDING }) do
            BLOCKED[text] = true
        end
    end
    return message and BLOCKED[message] or false
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("LOOT_READY")
ev:RegisterEvent("LOOT_CLOSED")
ev:RegisterEvent("LOOT_BIND_CONFIRM")
ev:RegisterEvent("UI_ERROR_MESSAGE")
ev:SetScript("OnEvent", function(_, event, arg1, arg2)
    if event == "LOOT_CLOSED" then
        looting = false
        session = session + 1
        SetWindowHidden(false)
        return
    end
    if event == "LOOT_BIND_CONFIRM" or event == "UI_ERROR_MESSAGE" then
        if looting and (event == "LOOT_BIND_CONFIRM" or IsBlocked(arg2)) then SetWindowHidden(false) end
        return
    end

    -- LOOT_READY (arg1: auto loot was asked for). In controller mode the
    -- gamepad's Interact decides auto loot its own way (tap / hold), not
    -- through the modifier key: there everything is taken.
    if looting or not (ns.db and ns.db.fastLoot) then return end
    local controller = ns.ControllerMode and ns.ControllerMode()
    if not (arg1 or controller) and GetCVarBool("autoLootDefault") == IsModifiedClick("AUTOLOOTTOGGLE") then return end
    looting = true
    session = session + 1
    local mine = session
    SetWindowHidden(true)
    local ok, allTaken = ns.Try("fast loot", TakeAll)
    if not (ok and allTaken) then
        SetWindowHidden(false)
        return
    end
    C_Timer.After(LEFTOVER_DELAY, function()
        if looting and session == mine and AnythingLeft() then SetWindowHidden(false) end
    end)
end)
