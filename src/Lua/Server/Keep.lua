-- The mod's permanent statuses come back by themselves (bug Nexus 1.5.7: after the Fort Joy arena the heir lost
-- «Наследие Первого Повелителя» with its Memory and «Повелитель Теней»). The vanilla arena clean-up (Shared
-- GLO_Arena.txt Proc_Arena_Win_TeleportOut) runs RemoveHarmfulStatuses on every fighter, Proc_CharacterFullRestore
-- (_Greevers_Little_Helpers.txt) does the same, and both strip our CONSUME statuses (test keep_gifts). Whatever
-- removed them: a status removed, a resurrection, a load or the slow sweep puts back what the story still grants –
-- the Sovereign's status, the gifts of shards, pages and the nest (their flags), Legacy, the set bonuses, the order's
-- icon, and the shadows' skin, type and rank. SM.KeepPaused (tests) stops it while a gift is measured by hand.
local KEEP_TIMER = "SM_KeepTimer"
local SWEEP_TIMER = "SM_KeepSweep"
local SOON_MS = 700
local SWEEP_MS = 20000

-- Is the gift (a status of SM.Legacy.Gifts) earned in this game? The same conditions as where it is given:
-- ShadowQuest HandOverShard (SM_ShardDone_<n>, shards 1-4), Act1 HandOverPage (SM_PageDone_<n>, only pages 1-6 give a
-- status, the 7th is the letter), Act2 Outcome (the nest is done and the crown was NOT taken: crown wins if both).
local function Earned(status)
    local n = tonumber(string.match(status, "^SM_SHARD_(%d+)$"))
    if n then return n >= 1 and n <= 4 and Osi.GlobalGetFlag("SM_ShardDone_" .. n) == 1 end
    n = tonumber(string.match(status, "^SM_PAGE_(%d+)$"))
    if n then return n >= 1 and n <= 6 and Osi.GlobalGetFlag("SM_PageDone_" .. n) == 1 end
    if status == "SM_NEST_BURN" then
        return Osi.GlobalGetFlag("SM_NestDone") == 1 and Osi.GlobalGetFlag("SM_NestBurn") == 1 and Osi.GlobalGetFlag("SM_NestCrown") == 0
    end
    return false
end
SM.KeepEarned = Earned

local function Players()
    local out = {}
    for _, g in pairs(Ext.GetAllCharacters()) do
        local ch = Ext.GetCharacter(g)
        if ch ~= nil and ch.IsPlayer and Osi.IsTagged(g, "SM_SHADOW") == 0 then out[#out + 1] = SM.Guid(g) end
    end
    return out
end

local function InCreation(g)
    local ch = Ext.GetCharacter(g)
    return ch ~= nil and string.find(tostring(ch.CurrentLevel), "Character_Creation", 1, true) ~= nil
end

local busy = false  -- inside a pass: the removals the pass makes itself (stale set statuses) start no new one
SM.KeepRuns = 0     -- passes made on removals and loads (test keep_quiet)

local function Pass(why)
    if SM.KeepPaused or SM.KeepOff then return 0 end  -- KeepOff: test keep_reload_a, until the load
    if why ~= "sweep" then SM.KeepRuns = SM.KeepRuns + 1 end  -- the slow sweep is not counted
    local players = Players()
    if #players == 0 or InCreation(players[1]) then return 0 end
    local put = {}
    local function Put(g, s, source)
        Osi.ApplyStatus(g, s, -1.0, 1, source or g)
        put[#put + 1] = s
    end
    local live = {}
    for _, g in ipairs(players) do if Osi.CharacterIsDead(g) == 0 then live[#live + 1] = g end end
    for _, g in ipairs(live) do
        if Osi.CharacterHasSkill(g, "Target_SM_Arise") == 1 then
            if Osi.HasActiveStatus(g, "SM_MONARCH") == 0 then Put(g, "SM_MONARCH") end
            local st = SM.ORDER_STATUS and SM.ORDER_STATUS[SM.OrderMode(g)]
            if st and Osi.HasActiveStatus(g, st) == 0 then Put(g, st) end
            local hold = SM.OrderMode(g) == "HOLD"
            for _, s in ipairs(SM.LiveShadows and SM.LiveShadows(g) or {}) do
                local _, rec = SM.RecOf(s)
                if rec ~= nil and SM.IsAlive(s) then
                    for _, x in ipairs(SM.ShadowStatuses(rec)) do
                        if Osi.HasActiveStatus(s, x) == 0 then Put(s, x, g) end
                    end
                    if hold and Osi.HasActiveStatus(s, "SM_HOLD") == 0 then Put(s, "SM_HOLD", g) end
                end
            end
        end
        pcall(SM.RefreshSets, g)  -- the set statuses on the wearer and his shadows
    end
    -- The gifts: on the heir, unless someone in the party already holds that one.
    local heir = SM.Customer()
    local gifted = false
    if heir ~= nil and Osi.CharacterIsDead(heir) == 0 and SM.Legacy ~= nil then
        for _, gift in ipairs(SM.Legacy.Gifts) do
            local s = gift[1]
            if Earned(s) then
                local held = false
                for _, g in ipairs(players) do if Osi.HasActiveStatus(g, s) == 1 then held = true break end end
                if not held then Put(heir, s) gifted = true end
            end
        end
    end
    if gifted then
        SM.LegacyRefreshSoon(heir)  -- the new gifts are active a moment later
    else
        for _, g in ipairs(live) do
            if Osi.HasActiveStatus(g, "SM_LEGACY") == 0 then pcall(SM.LegacyRefresh, g) end  -- applies only with a gift on
        end
    end
    if #put > 0 then SM.Log("keep: put back (" .. tostring(why) .. "):", table.concat(put, ",")) end
    return #put
end

function SM.KeepPermanent(why)
    busy = true
    local ok, res = pcall(Pass, why)
    busy = false
    if not ok then error(res) end
    return res
end

-- Debounced: a burst of removals (the arena strips a dozen statuses) is one pass SOON_MS after the last of them, one
-- timer at a time (Osiris timers live in the save: never stack them).
local function Soon(ms)
    if busy then return end
    Osi.TimerCancel(KEEP_TIMER)
    Osi.TimerLaunch(KEEP_TIMER, ms or SOON_MS)
end
SM.KeepSoon = Soon

-- A status of the mod removed from a hero or a shadow (the set refresh and the order change remove theirs too – the
-- check then finds nothing to put back).
Ext.RegisterOsirisListener("CharacterStatusRemoved", 3, "after", function(char, status)
    if SM.KeepPaused or (string.sub(status, 1, 3) ~= "SM_" and string.sub(status, 1, 4) ~= "SMT_" and string.sub(status, 1, 6) ~= "SMSET_") then return end
    local g = SM.Guid(char)
    if Osi.IsTagged(g, "SM_SHADOW") == 1 then Soon() return end
    local ch = Ext.GetCharacter(g)
    if ch ~= nil and ch.IsPlayer then Soon() end
end)

-- Death strips every status; back on the feet – put back.
Ext.RegisterOsirisListener("CharacterResurrected", 1, "after", function(char)
    local ch = Ext.GetCharacter(SM.Guid(char))
    if ch ~= nil and ch.IsPlayer then Soon() end
end)

Ext.RegisterOsirisListener("TimerFinished", 1, "after", function(timer)
    if timer ~= KEEP_TIMER and timer ~= SWEEP_TIMER then return end
    local ok, err = pcall(SM.KeepPermanent, timer == KEEP_TIMER and "removed" or "sweep")
    if not ok then SM.Log("keep error:", err) end
    if timer == SWEEP_TIMER then
        Osi.TimerCancel(SWEEP_TIMER)
        Osi.TimerLaunch(SWEEP_TIMER, SWEEP_MS)
    end
end)

-- A load or a new region (also a save spoiled by an older version: the flags still say what was earned).
Ext.RegisterOsirisListener("GameStarted", 2, "after", function()
    Soon(2500)
    Osi.TimerCancel(SWEEP_TIMER)  -- a save keeps its timers: the sweep of the last session may still be pending
    Osi.TimerLaunch(SWEEP_TIMER, SWEEP_MS)
end)
