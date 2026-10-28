-- Class goods are sold only by the shadow merchants (Merchants.lua); vanilla traders are left alone (user decision
-- 2026-10-14; before that they stocked class books/gear too). What is sold depends on the Monarch's level, like
-- vanilla skillbooks: tier N opens at SM.TierLevel[N] (Generated.lua). Our previous stock is replaced, not stacked.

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
    if not SM.IsMerchant(trader) then return end
    local monarch = SM.Customer()
    local level = monarch and SM.Level(monarch) or 1
    local tier = SM.Tier(level)

    for _, it in ipairs(InventoryStats(trader)) do
        local s = it.Stats
        if string.find(s, "_SM_", 1, true) or string.find(s, "Gold", 1, true) then
            Osi.ItemRemove(it.Guid)  -- our old stock and gold: rolled anew, not stacked
        end
    end
    GiveGoods(trader, "ST_SM_Shop_T" .. tier, level)
    -- Relics of the host (Relics.lua): sets, set weapons and accessories wait until the heir has earned them.
    local hidden = 0
    for _, it in ipairs(InventoryStats(trader)) do
        if SM.RelicLocked and SM.RelicLocked(it.Stats) then Osi.ItemRemove(it.Guid) hidden = hidden + 1 end
    end
    if SM.Quest then SM.Quest("SM_Relics", "SM_Relics_Hint") end
    -- Lore books by the furthest act reached, like the merchant's talk (Merchants.lua OpenLore).
    local act = 0
    for n = 1, 4 do if Osi.GlobalGetFlag("SM_LoreAct_" .. n) == 1 then act = n end end
    if act > 0 then GiveGoods(trader, "ST_SM_Lore_A" .. act, level) end
    -- The four player guides (Guides.lua): always on sale, one of each, for whoever lost or sold theirs.
    GiveGoods(trader, "ST_SM_Guides", level)
    SM.Log("restock", SM.DisplayName(trader), ch.CurrentLevel, "tier", tier, "relics kept back", hidden)
end

SM.Restock = OnRestock
SM.InventoryStats = InventoryStats
SM.GiveGoods = GiveGoods

Ext.RegisterOsirisListener("TradeGenerationEnded", 1, "after", function(trader)
    local ok, err = pcall(OnRestock, SM.Guid(trader))
    if not ok then SM.Log("Restock error:", err) end
end)
