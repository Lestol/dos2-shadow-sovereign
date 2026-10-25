-- Relics of the host (user decision 2026-10-20, variant A+B; texts src/Lore/relics.js): class sets, set weapons and the
-- tier's accessories are sold by the shadow merchant only once the heir has earned them. Each set opens in two steps:
--   step 1 – helmet, gloves, the set's weapons and shield; step 2 – the rest of the set and the tier's accessories.
--   Dusk Watch: the lantern quest is over (any end)  | + 2 pages of the Code handed to Oddo
--   Crimson:    Sir Kael is in the army (shard 2)    | + 4 pages
--   Swarm:      the 3rd shard handed over            | + 6 pages
--   Sovereign:  the 4th shard handed over            | + all 7 pages (also Daeron's blades)
-- The level still opens the tier (Traders.lua). Skill books are not relics. Flags: Global SM_Relic_<KEY>_<step>.

local ORDER = { "DUSK", "CRIMSON", "SWARM", "SOVEREIGN" }
local LOCK = {  -- StatsId -> { set, step }
    ARM_SM_ShadowHood = { "DUSK", 1 }, ARM_SM_DuskGloves = { "DUSK", 1 },
    WPN_SM_DuskShield = { "DUSK", 1 }, WPN_SM_DuskBlade = { "DUSK", 1 }, WPN_SM_DuskGreatsword = { "DUSK", 1 },
    ARM_SM_DuskCoat = { "DUSK", 2 }, ARM_SM_DuskPants = { "DUSK", 2 }, ARM_SM_DuskBoots = { "DUSK", 2 },
    ARM_SM_HunterRing = { "DUSK", 2 }, ARM_SM_AwakenedAmulet = { "DUSK", 2 }, ARM_SM_DuskBelt = { "DUSK", 2 },

    ARM_SM_CrimsonHelm = { "CRIMSON", 1 }, ARM_SM_CrimsonGauntlets = { "CRIMSON", 1 },
    WPN_SM_CrimsonShield = { "CRIMSON", 1 }, WPN_SM_CrimsonSword = { "CRIMSON", 1 },
    ARM_SM_CrimsonCuirass = { "CRIMSON", 2 }, ARM_SM_CrimsonGreaves = { "CRIMSON", 2 }, ARM_SM_CrimsonSabatons = { "CRIMSON", 2 },
    ARM_SM_CrimsonRing = { "CRIMSON", 2 }, ARM_SM_CrimsonMedallion = { "CRIMSON", 2 }, ARM_SM_CommanderBelt = { "CRIMSON", 2 },

    ARM_SM_SwarmHelm = { "SWARM", 1 }, ARM_SM_SwarmClaws = { "SWARM", 1 },
    WPN_SM_SwarmShield = { "SWARM", 1 }, WPN_SM_SwarmSting = { "SWARM", 1 },
    ARM_SM_SwarmCarapace = { "SWARM", 2 }, ARM_SM_SwarmLegguards = { "SWARM", 2 }, ARM_SM_SwarmTreads = { "SWARM", 2 },
    ARM_SM_DemonAmulet = { "SWARM", 2 }, ARM_SM_SwarmRing = { "SWARM", 2 }, ARM_SM_DevourerBelt = { "SWARM", 2 },

    ARM_SM_MonarchCrown = { "SOVEREIGN", 1 }, ARM_SM_CommanderGloves = { "SOVEREIGN", 1 }, WPN_SM_SovereignShield = { "SOVEREIGN", 1 },
    ARM_SM_MonarchCloak = { "SOVEREIGN", 2 }, ARM_SM_MonarchLegs = { "SOVEREIGN", 2 }, ARM_SM_ShadowStep = { "SOVEREIGN", 2 },
    ARM_SM_MonarchRing = { "SOVEREIGN", 2 }, ARM_SM_FirstEye = { "SOVEREIGN", 2 }, ARM_SM_RulerBelt = { "SOVEREIGN", 2 },
    WPN_SM_FirstBlade = { "SOVEREIGN", 2 }, WPN_SM_AbyssRift = { "SOVEREIGN", 2 },
}
SM.RelicLock = LOCK

local function Flag(f) return Osi.GlobalGetFlag(f) == 1 end
local function Pages()
    local n = 0
    for i = 1, 7 do if Flag("SM_PageDone_" .. i) then n = n + 1 end end
    return n
end

-- The step a set is open to now (0, 1 or 2), from the story state.
local FIRST = {
    DUSK = function() return Flag("SM_KorvinSpared") or Flag("SM_KorvinBound") or Flag("SM_KorvinExecuted") end,
    CRIMSON = function() return (SM.KaelStage and SM.KaelStage() >= 1) or Flag("SM_KaelFree") end,
    SWARM = function() return Flag("SM_ShardDone_3") end,
    SOVEREIGN = function() return Flag("SM_ShardDone_4") end,
}
local PAGES_NEEDED = { DUSK = 2, CRIMSON = 4, SWARM = 6, SOVEREIGN = 7 }
function SM.RelicStep(key)
    if not FIRST[key]() then return 0 end
    return Pages() >= PAGES_NEEDED[key] and 2 or 1
end

-- An item the merchant may not sell yet (its StatsId; the generated stats keep the plain id).
function SM.RelicLocked(stats)
    local l = LOCK[stats]
    return l ~= nil and SM.RelicStep(l[1]) < l[2]
end

-- The merchant's answer to «Что ещё ты можешь мне предложить?»: what the next closed set waits for.
local function Answer()
    local parts = { SM.T("rel_intro") }
    for _, key in ipairs(ORDER) do
        local step = SM.RelicStep(key)
        if step < 2 then
            parts[#parts + 1] = SM.T("rel_" .. key .. "_hint" .. (step + 1))
            return table.concat(parts, " ")
        end
    end
    return SM.T("rel_done")
end
function SM.RelicAnswerRefresh()
    if SM.DlgHandles and SM.DlgHandles.la_relics then
        pcall(Ext.L10N.CreateTranslatedStringHandle, SM.DlgHandles.la_relics, Answer())
    end
end

-- New steps since the last check: a notification and a journal entry each (flags remember what was announced).
function SM.RelicCheck(owner)
    owner = owner or SM.Customer()
    for _, key in ipairs(ORDER) do
        local step = SM.RelicStep(key)
        for n = 1, step do
            local f = "SM_Relic_" .. key .. "_" .. n
            if not Flag(f) then
                Osi.GlobalSetFlag(f)
                if owner ~= nil then
                    local text = SM.T("rel_" .. key .. "_open" .. n)
                    -- step 1 only: what the rest waits for and how many pages Oddo already holds
                    if n == 1 and step < 2 then
                        text = text .. " " .. SM.T("rel_" .. key .. "_rest") .. " " .. SM.T("rel_pages_now", Pages())
                    end
                    SM.Notify(owner, text)
                end
                SM.Quest("SM_Relics", "SM_Relics_Hint")
                SM.Quest("SM_Relics", "SM_Relics_" .. key .. "_" .. n, key == "SOVEREIGN" and n == 2)
                SM.Log("relic open", key, n)
            end
        end
    end
    SM.RelicAnswerRefresh()
end

Ext.RegisterOsirisListener("GlobalFlagSet", 1, "after", function(flag)
    local ok, err = pcall(function()
        if flag == "SM_QuestHint_Relics" then SM.Quest("SM_Relics", "SM_Relics_Hint") end
        -- story steps that may open a relic: Korvin's fate, a page or a shard handed over, Kael joining
        if string.find(flag, "^SM_Korvin") or string.find(flag, "^SM_PageDone_") or string.find(flag, "^SM_ShardDone_")
            or flag == "SM_KaelFree" then
            SM.RelicCheck()
        end
    end)
    if not ok then SM.Log("relics error:", err) end
end)

Ext.RegisterOsirisListener("DialogStarted", 2, "after", function(dialog, instance)
    if dialog == "SM_ShadowMerchant" then pcall(SM.RelicCheck) end
end)

Ext.RegisterOsirisListener("GameStarted", 2, "after", function()
    pcall(SM.RelicCheck)
end)
