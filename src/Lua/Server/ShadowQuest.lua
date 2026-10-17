-- Quest «Осколки Даэрона» (docs/LORE.md §9, texts in src/Lore/lore.js): binding an elite shadow may drop a shard of
-- the First Sovereign's memory (a readable item) – one per act, the earliest not found yet, never above the furthest
-- act reached. The shadow merchant takes it (dialog answer sets Global SM_ShardGive_<n>) and the Sovereign gets a
-- permanent gift (SM_SHARD_<n>); the 4th shard brings Sir Kael Orven, a unique elite shadow, into the army.
-- Flags (Global, kept in the save): SM_ShardHave_<n> found, SM_ShardDone_<n> handed over.
local SHARDS = 4
-- Sir Kael has his own template with a dialog (build.js: SM.KaelTemplate, a human knight).

local function FurthestAct()
    local act = 1
    for n = 1, 4 do if Osi.GlobalGetFlag("SM_LoreAct_" .. n) == 1 then act = n end end
    return act
end

function SM.OnEliteBound(owner)
    for n = 1, math.min(FurthestAct(), SHARDS) do
        if Osi.GlobalGetFlag("SM_ShardHave_" .. n) == 0 then
            Osi.ItemTemplateAddTo(SM.ShardTemplates[n], owner, 1, 1)
            Osi.GlobalSetFlag("SM_ShardHave_" .. n)
            Osi.ShowNotification(owner, SM.T("shardFound"))
            SM.Log("shard found", n)
            return n
        end
    end
    return nil
end

local function JoinKael(owner)
    local rec = { Template = SM.KaelTemplate, Name = SM.T("kael"), Level = SM.Level(owner), Type = "KNIGHT", Elite = true, Unique = "KAEL" }
    SM.AddToRoster(owner, rec)
    if not SM.SummonOne(owner, rec) then Osi.ShowNotification(owner, SM.T("joins", SM.ShadowTitle(rec))) end
    SM.Log("Kael joins")
end

function SM.HandOverShard(owner, n)
    if Osi.GlobalGetFlag("SM_ShardDone_" .. n) == 1 then return end
    pcall(Osi.ItemTemplateRemoveFrom, SM.ShardTemplates[n], owner, 1)
    Osi.GlobalSetFlag("SM_ShardDone_" .. n)
    Osi.ApplyStatus(owner, "SM_SHARD_" .. n, -1.0, 1, owner)
    if n == SHARDS then JoinKael(owner) end
    SM.Log("shard handed over", n)
end

Ext.RegisterOsirisListener("GlobalFlagSet", 1, "after", function(flag)
    local n = tonumber(string.match(flag, "^SM_ShardGive_(%d)$"))
    if n == nil then return end
    Osi.GlobalClearFlag(flag)
    local owner = SM.Customer()
    if owner == nil then return end
    local ok, err = pcall(SM.HandOverShard, owner, n)
    if not ok then SM.Log("quest error:", err) end
end)

-- The gifts are permanent: put them back on load (a respec or an old save may have lost them).
Ext.RegisterOsirisListener("GameStarted", 2, "after", function()
    local owner = SM.Monarch()
    if owner == nil then return end
    for n = 1, SHARDS do
        if Osi.GlobalGetFlag("SM_ShardDone_" .. n) == 1 and Osi.HasActiveStatus(owner, "SM_SHARD_" .. n) == 0 then
            Osi.ApplyStatus(owner, "SM_SHARD_" .. n, -1.0, 1, owner)
        end
    end
end)

-- Sir Kael falls in battle: his arms vanish with him (no loot from a shadow).
Ext.RegisterOsirisListener("CharacterDied", 1, "before", function(char)
    local g = SM.Guid(char)
    if g ~= nil and Osi.IsTagged(g, "SM_KAEL") == 1 then pcall(SM.DisarmKael, g) end
end)
