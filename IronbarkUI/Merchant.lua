-------------------------------------------------------------------------------
--  Ironbark UI - Merchant
--  Two optional conveniences when a merchant window opens, both off by default:
--  repair everything (your own gold), and sell junk (grey items and anything
--  marked as junk in the bag window; Bags.lua does the selling).
-------------------------------------------------------------------------------
local _, ns = ...

local function Repair()
    if not (CanMerchantRepair and CanMerchantRepair() and GetRepairAllCost and RepairAllItems) then return end
    local cost, needed = GetRepairAllCost()
    if not needed or not cost or cost <= 0 then return end
    if GetMoney() < cost then
        ns.Print("Not enough gold to repair (%s).", GetMoneyString(cost, true))
        return
    end
    RepairAllItems()
    ns.Print("Repaired for %s.", GetMoneyString(cost, true))
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("MERCHANT_SHOW")
ev:RegisterEvent("MERCHANT_CLOSED")
ev:SetScript("OnEvent", function(_, event)
    ns.atMerchant = event == "MERCHANT_SHOW"
    if not ns.atMerchant or not ns.db then return end
    if ns.db.autoRepair then ns.Try("auto repair", Repair) end
    if ns.db.autoSellJunk and ns.SellJunk then ns.Try("auto sell junk", ns.SellJunk) end
end)
