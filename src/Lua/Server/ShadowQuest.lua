-- Quest «Осколки Даэрона» (docs/LORE.md §9, texts in src/Lore/lore.js): binding an elite shadow may drop a shard of
-- the First Sovereign's memory (a readable item) – one per act, the earliest not found yet, never above the furthest
-- act reached. The shadow merchant takes it (dialog answer sets Global SM_ShardGive_<n>) and the Sovereign gets a
-- permanent gift (SM_SHARD_<n>); the 2nd shard brings Sir Kael Orven, a unique elite shadow, into the army – nameless
-- at first, he remembers more with shards 3 and 4 (SM.KaelStage).
-- Flags (Global, kept in the save): SM_ShardHave_<n> found, SM_ShardDone_<n> handed over.
local SHARDS = 4
-- Sir Kael has his own template with a dialog (build.js: SM.KaelTemplate, a human knight).

local function FurthestAct()
    local act = 1
    for n = 1, 4 do if Osi.GlobalGetFlag("SM_LoreAct_" .. n) == 1 then act = n end end
    return act
end

-- The 2nd shard (and with it Sir Kael) is only in the Brood Mother of the Devourer's Nest (user decision 2026-10-21,
-- Act2.lua): the other elites skip it, and she gives it first (an earlier shard still missing must not take its place).
function SM.OnEliteBound(owner, corpse)
    local queen = corpse ~= nil and Osi.IsTagged(corpse, "SM_NEST_QUEEN") == 1
    local order = {}
    if queen then order[1] = 2 end
    for n = 1, math.min(FurthestAct(), SHARDS) do if n ~= 2 then order[#order + 1] = n end end
    for _, n in ipairs(order) do
        if Osi.GlobalGetFlag("SM_ShardHave_" .. n) == 0 then
            Osi.ItemTemplateAddTo(SM.ShardTemplates[n], owner, 1, 1)
            Osi.GlobalSetFlag("SM_ShardHave_" .. n)
            SM.Notify(owner, SM.T("shardFound"))
            SM.Quest("SM_Shards", "SM_Shards_Hint")
            SM.Quest("SM_Shards", "SM_Shards_Found")
            SM.Log("shard found", n)
            return n
        end
    end
    return nil
end

-- Sir Kael gets himself back shard by shard (user decision 2026-10-18, docs/LORE.md §9): he joins with shard 2 as the
-- nameless Crimson Knight (stage 1), remembers his name with shard 3 (stage 2), everything with shard 4 (stage 3).
-- 0 = not in the army yet. Global SM_KaelFree: the heir set him free by the Code – he never comes back.
function SM.KaelStage()
    if Osi.GlobalGetFlag("SM_ShardDone_2") == 0 then return 0 end
    return 1 + Osi.GlobalGetFlag("SM_ShardDone_3") + Osi.GlobalGetFlag("SM_ShardDone_4")
end
function SM.KaelName() return SM.T(SM.KaelStage() >= 2 and "kael" or "kael_nameless") end

local STAGE_SKILLS = { "Target_SMS_KaelStrike", "Shout_SMS_KaelBanner", "Shout_SMS_KaelOath" }  -- one more per stage

-- Name, skills and the memory status of the stage (Dress calls it when he rises; a new shard calls it on the field).
function SM.KaelRefresh(summon)
    local stage = math.max(1, SM.KaelStage())
    for i = 1, 3 do
        if i <= stage and Osi.CharacterHasSkill(summon, STAGE_SKILLS[i]) == 0 then pcall(Osi.CharacterAddSkill, summon, STAGE_SKILLS[i], 0) end
        if i ~= stage then Osi.RemoveStatus(summon, "SM_KAEL_MEMORY_" .. i) end
    end
    Osi.ApplyStatus(summon, "SM_KAEL_MEMORY_" .. stage, -1.0, 1, summon)
    pcall(Osi.CharacterSetCustomName, summon, SM.KaelName())
end

local function KaelEntry(owner)
    for _, e in ipairs(SM.ArmyList(owner)) do if e.Rec.Unique == "KAEL" then return e end end
    return nil
end

local function JoinKael(owner)
    if KaelEntry(owner) ~= nil or Osi.GlobalGetFlag("SM_KaelFree") == 1 then return end
    local rec = { Template = SM.KaelTemplate, Name = SM.T("kael"), Level = SM.Level(owner), Type = "KNIGHT", Elite = true, Unique = "KAEL" }
    SM.AddToRoster(owner, rec)
    SM.SummonOne(owner, rec)
    SM.Notify(owner, SM.T("kael_joins"), "story")
    local e = KaelEntry(owner)
    if e ~= nil and e.Summon ~= nil then Osi.CharacterStatusText(e.Summon, SM.T("kael_hello")) end
    SM.Log("Kael joins, stage", SM.KaelStage())
end

-- The journal follows the quest (Journal.lua): the latest state the flags have reached; also brings old saves up to date.
function SM.ShardJournal()
    local found = false
    for n = 1, SHARDS do if Osi.GlobalGetFlag("SM_ShardHave_" .. n) == 1 then found = true end end
    if not found then return end
    SM.Quest("SM_Shards", "SM_Shards_Hint")
    SM.Quest("SM_Shards", "SM_Shards_Found")
    local stage = SM.KaelStage()
    if Osi.GlobalGetFlag("SM_ShardDone_1") == 1 or stage > 0 then SM.Quest("SM_Shards", "SM_Shards_Given") end
    if stage >= 1 then SM.Quest("SM_Shards", "SM_Shards_Kael") end
    if stage >= 2 then SM.Quest("SM_Shards", "SM_Shards_Name") end
    if stage >= 3 then SM.Quest("SM_Shards", "SM_Shards_Done", true) end
end

function SM.KaelJoinCheck(owner)
    if SM.KaelStage() >= 1 then pcall(JoinKael, owner) end
end

function SM.HandOverShard(owner, n)
    if Osi.GlobalGetFlag("SM_ShardDone_" .. n) == 1 then return end
    pcall(Osi.ItemTemplateRemoveFrom, SM.ShardTemplates[n], owner, 1)
    Osi.GlobalSetFlag("SM_ShardDone_" .. n)
    Osi.ApplyStatus(owner, "SM_SHARD_" .. n, -1.0, 1, owner)
    if n >= 2 then
        local e = KaelEntry(owner)
        if e == nil then
            JoinKael(owner)
        else
            if n == 3 or n == 4 then SM.Notify(owner, SM.T(SM.KaelStage() >= 3 and "kael_stage3" or "kael_stage2"), "story") end
            if e.Summon ~= nil then SM.KaelRefresh(e.Summon) end
        end
    end
    SM.ShardJournal()
    SM.LegacyRefreshSoon(owner)
    SM.Log("shard handed over", n)
end

-- Set free by the Code (his dialog, stage 3): his sword goes to the heir, Kael leaves the army for good. Done a moment
-- after the answer, when the dialog has closed.
local RELEASE_TIMER = "SM_KaelReleaseTimer"
local BAG = "244deb74-a42b-44b3-94b1-a7fe3620b98e"
function SM.ReleaseKael(owner)
    local e = KaelEntry(owner)
    if e == nil then return end
    local x, y, z = Osi.GetPosition(owner)
    local bag = Osi.CreateItemTemplateAtPosition(BAG, x, y - 5, z)
    Osi.GenerateTreasure(bag, "ST_SM_KaelSword", SM.Level(owner), owner)
    for _, it in ipairs(Ext.GetItem(bag):GetInventoryItems()) do
        Osi.NRD_ItemSetIdentified(it, 1)
        Osi.ItemToInventory(it, owner, 1, 1, 0)
    end
    Osi.ItemRemove(bag)
    SM.Banish(owner, e.Rec)
    Osi.GlobalSetFlag("SM_KaelFree")
    SM.Notify(owner, SM.T("kael_free"), "story")
    SM.Log("Kael set free")
end
Ext.RegisterOsirisListener("TimerFinished", 1, "after", function(timer)
    if timer ~= RELEASE_TIMER then return end
    local owner = SM.Customer()
    if owner == nil then return end
    local ok, err = pcall(SM.ReleaseKael, owner)
    if not ok then SM.Log("quest error:", err) end
end)

Ext.RegisterOsirisListener("GlobalFlagSet", 1, "after", function(flag)
    if flag == "SM_QuestHint_Shards" then  -- the merchant told about the shards (dialog answer)
        Osi.GlobalClearFlag(flag)
        SM.Quest("SM_Shards", "SM_Shards_Hint")
        return
    end
    if flag == "SM_KaelRelease" then
        Osi.GlobalClearFlag(flag)
        Osi.TimerLaunch(RELEASE_TIMER, 1500)
        return
    end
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
    -- Saves from before 1.5.5 (Kael came with shard 4): shard 2 already handed over brings him now.
    SM.KaelJoinCheck(owner)
    pcall(SM.ShardJournal)
    SM.LegacyRefreshSoon(owner)  -- the rewritten description does not survive a load
end)

-- Sir Kael falls in battle: his arms vanish with him (no loot from a shadow).
Ext.RegisterOsirisListener("CharacterDied", 1, "before", function(char)
    local g = SM.Guid(char)
    if g ~= nil and Osi.IsTagged(g, "SM_SHADOW") == 1 then pcall(SM.DisarmKael, g) end  -- Kael's arms, Oddo's quill
end)
