-- Class goods for the vanilla traders of every act.
-- When a trader restocks, check what they sell: book traders get the act's class skillbooks,
-- weapon/armour traders get the act's class gear. Our previous stock is replaced, not stacked.

local REGION_ACT = {
    TUT_Tutorial_A = 1,
    FJ_FortJoy_Main = 1,
    LV_HoE_Main = 2,
    RC_Main = 2,
    CoS_Main = 3,
    ARX_Main = 4,
    ARX_Endgame = 4,
}

local function InventoryStats(trader)
    local ch = Ext.GetCharacter(trader)
    local result = {}
    if ch == nil then return result end
    local ok, items = pcall(function() return ch:GetInventoryItems() end)
    if not ok or items == nil then
        SM.Log("GetInventoryItems unavailable:", items)
        return result
    end
    for _, guid in ipairs(items) do
        local item = Ext.GetItem(guid)
        if item ~= nil and item.StatsId ~= nil then
            result[#result + 1] = { Guid = guid, Stats = item.StatsId }
        end
    end
    return result
end

local function OnRestock(trader)
    local ch = Ext.GetCharacter(trader)
    if ch == nil then return end
    if SM.IsMerchant(trader) then return end  -- shadow merchants stock from their own shop table
    local act = REGION_ACT[ch.CurrentLevel]
    if act == nil then return end

    local sellsBooks, sellsGear = false, false
    for _, it in ipairs(InventoryStats(trader)) do
        local s = it.Stats
        if string.find(s, "_SM_", 1, true) then
            Osi.ItemRemove(it.Guid)  -- our old stock
        elseif string.sub(s, 1, 10) == "SKILLBOOK_" then
            sellsBooks = true
        elseif string.sub(s, 1, 4) == "WPN_" or string.sub(s, 1, 4) == "ARM_" then
            sellsGear = true
        end
    end

    if sellsBooks then
        Osi.CharacterGiveReward(trader, "ST_SM_Books_Act" .. act, 1)
    end
    if sellsGear then
        Osi.CharacterGiveReward(trader, "ST_SM_Gear_Act" .. act, 1)
    end
    if sellsBooks or sellsGear then
        SM.Log("restock", SM.DisplayName(trader), ch.CurrentLevel, "act", act, "books", tostring(sellsBooks), "gear", tostring(sellsGear))
    end
end

SM.Restock = OnRestock
SM.InventoryStats = InventoryStats

Ext.RegisterOsirisListener("TradeGenerationEnded", 1, "after", function(trader)
    local ok, err = pcall(OnRestock, SM.Guid(trader))
    if not ok then SM.Log("Restock error:", err) end
end)
