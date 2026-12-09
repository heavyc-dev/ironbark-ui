-------------------------------------------------------------------------------
--  Ironbark UI - Loot
--  Optional fast auto loot (off by default): the moment the loot list is ready
--  every slot is taken at once, instead of the game's one-by-one pace. Only
--  when auto loot applies (the game's setting, flipped by its modifier key).
--  The loot window itself is left alone: it closes as soon as it is empty, and
--  stays up as usual for anything that can't be taken (full bags, bind
--  confirmations, locked items).
-------------------------------------------------------------------------------
local _, ns = ...

local looting

local function TakeAll()
    for slot = GetNumLootItems(), 1, -1 do
        local _, _, _, _, _, locked = GetLootSlotInfo(slot)
        if not locked then LootSlot(slot) end
    end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("LOOT_READY")
ev:RegisterEvent("LOOT_CLOSED")
ev:SetScript("OnEvent", function(_, event, autoLoot)
    if event == "LOOT_CLOSED" then
        looting = false
        return
    end
    if looting or not (ns.db and ns.db.fastLoot) then return end
    if not autoLoot and GetCVarBool("autoLootDefault") == IsModifiedClick("AUTOLOOTTOGGLE") then return end
    looting = true
    ns.Try("fast loot", TakeAll)
end)
