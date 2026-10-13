-- Class goods for the vanilla traders of the story maps and for the shadow merchants (Merchants.lua).
-- When a trader restocks, check what they sell: book traders get the class skillbooks, weapon/armour traders the class
-- gear; shadow merchants get both. What is sold depends on the Monarch's level, like vanilla skillbooks:
-- tier N opens at SM.TierLevel[N] (Generated.lua). Our previous stock is replaced, not stacked.

local STORY_REGIONS = {
    TUT_Tutorial_A = true,
    FJ_FortJoy_Main = true,
    LV_HoE_Main = true,
    RC_Main = true,
    CoS_Main = true,
    ARX_Main = true,
    ARX_Endgame = true,
}

local POUCH = "244deb74-a42b-44b3-94b1-a7fe3620b98e"  -- LOOT_Pouch_A, a temporary container

-- Treasure rolled at the Monarch's level, not the trader's: CharacterGiveReward uses the trader's level, and gear
-- whose MinLevel is above it is silently skipped (vanilla traders and fresh shadow merchants can be low level).
local function GiveGoods(trader, treasure, level)
    local x, y, z = Osi.GetPosition(trader)
    local bag = Osi.CreateItemTemplateAtPosition(POUCH, x, y - 5.0, z)
    if bag == nil then return end
    Osi.GenerateTreasure(bag, treasure, level, trader)
    local ok, items = pcall(function() return Ext.GetItem(bag):GetInventoryItems() end)
    if ok and items ~= nil then
        for _, it in ipairs(items) do
            Osi.NRD_ItemSetIdentified(it, 1)  -- GenerateTreasure leaves items unidentified (no "equip", "???" in shops)
            Osi.ItemToInventory(it, trader, -1, 0, 0)
        end
    end
    Osi.ItemRemove(bag)
end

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
    local merchant = SM.IsMerchant(trader)
    if not merchant and not STORY_REGIONS[ch.CurrentLevel] then return end
    local monarch = SM.Monarch()
    local level = monarch and SM.Level(monarch) or 1
    local tier = SM.Tier(level)

    local sellsBooks, sellsGear = false, false
    for _, it in ipairs(InventoryStats(trader)) do
        local s = it.Stats
        if string.find(s, "_SM_", 1, true) or (merchant and string.find(s, "Gold", 1, true)) then
            Osi.ItemRemove(it.Guid)  -- our old stock (and a shadow merchant's gold: it is rolled anew, not stacked)
        elseif string.sub(s, 1, 10) == "SKILLBOOK_" then
            sellsBooks = true
        elseif string.sub(s, 1, 4) == "WPN_" or string.sub(s, 1, 4) == "ARM_" then
            sellsGear = true
        end
    end

    if merchant then
        GiveGoods(trader, "ST_SM_Shop_T" .. tier, level)
        sellsBooks, sellsGear = true, true
    else
        if sellsBooks then GiveGoods(trader, "ST_SM_Books_T" .. tier, level) end
        if sellsGear then GiveGoods(trader, "ST_SM_Gear_T" .. tier, level) end
    end
    if sellsBooks or sellsGear then
        SM.Log("restock", SM.DisplayName(trader), ch.CurrentLevel, "tier", tier, "books", tostring(sellsBooks), "gear", tostring(sellsGear))
    end
end

SM.Restock = OnRestock
SM.InventoryStats = InventoryStats
SM.GiveGoods = GiveGoods

Ext.RegisterOsirisListener("TradeGenerationEnded", 1, "after", function(trader)
    local ok, err = pcall(OnRestock, SM.Guid(trader))
    if not ok then SM.Log("Restock error:", err) end
end)
