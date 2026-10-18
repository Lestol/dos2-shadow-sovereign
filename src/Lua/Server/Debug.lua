-- Developer bridge, off unless "Osiris Data\ShadowSovereign_dev.txt" exists.
-- Every second it reads "Osiris Data\ShadowSovereign_cmd.txt", runs each line as a command,
-- clears the file and writes results to ShadowSovereign_log.txt.
local TIMER = "SM_DevPoll"
local CMD_FILE = "ShadowSovereign_cmd.txt"
local SKELETON = "05077899-85fa-4b30-97f6-4cd312b434bc"   -- Lizards_Female_Skeleton_Mage_A (Undead_Skeleton_Melee)
local NULL = "NULL_00000000-0000-0000-0000-000000000000"

local enabled = false
local lastCorpse = nil

local function Host()
    return SM.Guid(Osi.CharacterGetHostCharacter())
end

local function Load(name)
    local ok, text = pcall(Ext.LoadFile, name)
    if ok then return text end
    return nil
end

local Commands = {}

-- corpse [templateGuid] [level]: spawn an enemy 3 m in front of the host and kill it.
function Commands.corpse(args)
    local host = Host()
    local x, y, z = Osi.GetPosition(host)
    local fx, fy, fz = Osi.FindValidPosition(x + 3, y, z, 5.0, host)
    local c = Osi.CharacterCreateAtPosition(fx or x + 3, fy or y, fz or z, args[1] or SKELETON, 0)
    if c == nil then return "create failed" end
    c = SM.Guid(c)
    if args[2] then Osi.CharacterLevelUpTo(c, tonumber(args[2])) end
    -- Placement is applied on a later frame; killing right away leaves the corpse at the map origin.
    lastCorpse = c
    Osi.TimerLaunch("SM_DevKill", 800)
    return "corpse " .. SM.DisplayName(c) .. " lvl " .. SM.Level(c) .. " " .. c
end

Ext.RegisterOsirisListener("TimerFinished", 1, "after", function(timer)
    if timer == "SM_DevKill" and lastCorpse ~= nil then
        Osi.CharacterDie(lastCorpse, 0, "Physical", NULL)
    end
end)

function Commands.learn()
    local host = Host()
    for _, s in ipairs({ "Target_SM_Arise", "Shout_SM_ShadowArmy", "Shout_SM_Recall", "Target_SM_ShadowExchange", "Shout_SM_Command", "Target_SM_Sacrifice", "Shout_SM_DarkRestoration", "Shout_SM_MonarchDomain", "Shout_SM_Awakening", "Target_SM_CrushingGrip", "Target_SM_RulersAuthority", "Target_SM_Repulse", "Rush_SM_ShadowRush", "Target_SM_ShadowClaws", "Target_SM_ArmorBreak", "Shout_SM_ShadowBurst", "Shout_SM_KillingIntent", "Target_SM_Execute", "Target_SM_MarkOfMonarch", "Shout_SM_Stealth", "Shout_SM_ShadowArmor", "Shout_SM_Devotion", "Shout_SM_DarkVeil", "Shout_SM_CallMerchant", "Shout_SM_Order", "Shout_SM_ArmyMenu", "Target_SM_ShadowCollapse", "Shout_SM_Eclipse"}) do
        Osi.CharacterAddSkill(host, s, 0)
    end
    return "learned all class skills"
end

function Commands.reward(args)
    Osi.CharacterGiveReward(Host(), args[1], 1)
    return "reward " .. args[1]
end

function Commands.level(args)
    Osi.CharacterLevelUpTo(Host(), tonumber(args[1]))
    return "level " .. args[1]
end

function Commands.arise()
    if lastCorpse == nil then return "no corpse" end
    SM.DebugArise(Host(), lastCorpse)
    return "arise on " .. lastCorpse
end

-- merchant [act]: a shadow merchant 3 m in front of the host.
function Commands.merchant(args)
    local host = Host()
    local x, y, z = Osi.GetPosition(host)
    local m = SM.SpawnMerchant(tonumber(args[1] or "1"), x, y, z - 3, host)
    return "merchant " .. tostring(m)
end

-- test <name|all>: run an in-game test (Tests.lua); tests: list them.
function Commands.test(args) return SM.Tests.Run(args[1] or "all") end
function Commands.tests() return table.concat(SM.Tests.order, " ") end

function Commands.army()
    SM.DebugArmy(Host())
    return "army"
end

function Commands.dump()
    local host = Host()
    local vars = SM.Vars()
    local lines = { "host " .. host .. " lvl " .. SM.Level(host) .. " region " .. tostring(Ext.GetCharacter(host).CurrentLevel) }
    for i, r in ipairs(vars.Shadows[host] or {}) do
        lines[#lines + 1] = string.format("  roster %d %s %s lvl %s elite %s %s", i, tostring(r.Type), r.Name, tostring(r.Level), tostring(r.Elite), r.Template)
    end
    for _, g in ipairs(SM.LiveShadows(host)) do
        local ch = Ext.GetCharacter(g)
        lines[#lines + 1] = string.format("  active %s alive=%s summon=%s lifetime=%s", g, tostring(SM.IsAlive(g)),
            tostring(ch and ch.Summon), tostring(ch and ch.LifeTime))
    end
    return table.concat(lines, "\n")
end

-- pos: positions of the host, the last corpse and active shadows.
function Commands.pos()
    local host = Host()
    local function P(g)
        if not SM.Exists(g) then return "gone" end
        local x, y, z = Osi.GetPosition(g)
        return string.format("%.1f %.1f %.1f", x, y, z)
    end
    local out = { "host " .. P(host) }
    if lastCorpse then out[#out + 1] = "corpse " .. P(lastCorpse) end
    for _, g in ipairs(SM.LiveShadows(host)) do
        local ch = Ext.GetCharacter(g)
        out[#out + 1] = "shadow " .. P(g) .. " level " .. tostring(ch and ch.CurrentLevel) .. " offstage " .. tostring(ch and ch.OffStage)
    end
    return table.concat(out, " | ")
end

-- trader: a stand-in trader with a vanilla skillbook and dagger, restocked twice
-- (the second pass must replace our goods, not stack them).
local fakeTrader = nil
function Commands.trader()
    local host = Host()
    if fakeTrader == nil or not SM.Exists(fakeTrader) then
        local x, y, z = Osi.GetPosition(host)
        fakeTrader = SM.Guid(Osi.CharacterCreateAtPosition(x - 2, y, z - 2, SKELETON, 0))
        Osi.ItemTemplateAddTo("0984bcde-b2cf-43d6-a599-68665c1dfd8a", fakeTrader, 1, 0)  -- vanilla Summoning book
        Osi.ItemTemplateAddTo("3b74c758-6676-4dc2-b21e-7fde1479f4f9", fakeTrader, 1, 0)  -- vanilla dagger
        return "trader created " .. fakeTrader .. " (run trader again to restock)"
    end
    SM.Restock(fakeTrader)
    local out = {}
    for _, it in ipairs(SM.InventoryStats(fakeTrader)) do out[#out + 1] = it.Stats end
    return "trader stock: " .. table.concat(out, ", ")
end

-- ===== Stage 0 experiments =====
local testUnits = {}   -- { guid, kind }

local function FirstTemplate()
    local roster = SM.Vars().Shadows[Host()] or {}
    return roster[1] and roster[1].Template or SKELETON
end

-- totem: a summon flagged as totem (AI-controlled summon?).
function Commands.totem()
    local host = Host()
    local x, y, z = Osi.GetPosition(host)
    local s = Osi.NRD_Summon(host, FirstTemplate(), x, y, z, 9999.0, SM.Level(host), 1, 1)
    if s == nil then return "totem summon failed" end
    s = SM.Guid(s)
    Osi.TeleportToPosition(s, x + 2, y, z + 2, "", 0, 0)
    testUnits[#testUnits + 1] = { guid = s, kind = "totem" }
    return "totem " .. s
end

-- ally: a plain NPC in the host's faction that follows the host (AI-controlled ally?).
function Commands.ally()
    local host = Host()
    local x, y, z = Osi.GetPosition(host)
    local c = SM.Guid(Osi.CharacterCreateAtPosition(x - 2, y, z + 2, FirstTemplate(), 0))
    local faction = Osi.GetFaction(host)
    Osi.SetFaction(c, faction)
    Osi.CharacterLevelUpTo(c, SM.Level(host))
    Osi.CharacterFollowCharacter(c, host)
    testUnits[#testUnits + 1] = { guid = c, kind = "ally" }
    return "ally " .. c .. " faction " .. tostring(faction)
end

-- enemy [template]: a hostile wolf 8 m away to start a fight.
function Commands.enemy(args)
    local host = Host()
    local x, y, z = Osi.GetPosition(host)
    local fx, fy, fz = Osi.FindValidPosition(x + 7, y, z, 6.0, host)
    local c = SM.Guid(Osi.CharacterCreateAtPosition(fx or x + 7, fy or y, fz or z, args[1] or "1e024c1e-45be-4492-bcaf-39a47f20e682", 0))
    Osi.SetFaction(c, "Evil NPC")
    testUnits[#testUnits + 1] = { guid = c, kind = "enemy" }
    return "enemy " .. c
end

-- units: state of the test units.
function Commands.units()
    local out = {}
    for _, u in ipairs(testUnits) do
        local ch = Ext.GetCharacter(u.guid)
        if ch then
            local x, y, z = Osi.GetPosition(u.guid)
            out[#out + 1] = string.format("%s %s alive=%s summon=%s totem=%s owner=%s player=%s follower=%s faction=%s hp=%s pos=%.1f,%.1f",
                u.kind, string.sub(u.guid, 1, 8), tostring(SM.IsAlive(u.guid)), tostring(ch.Summon), tostring(ch.Totem),
                tostring(ch.HasOwner), tostring(ch.IsPlayer), tostring(ch.PartyFollower), tostring(Osi.GetFaction(u.guid)),
                tostring(ch.Stats.CurrentVitality), x, z)
        end
    end
    return table.concat(out, "\n")
end

-- Turn log: who starts/ends a turn and how long it took (an AI turn ends by itself; a player turn waits).
local turnStart = {}
Ext.RegisterOsirisListener("ObjectTurnStarted", 1, "after", function(obj)
    if not enabled then return end
    local g = SM.Guid(obj)
    turnStart[g] = Ext.MonotonicTime and Ext.MonotonicTime() or os.clock() * 1000
    local ch = Ext.GetCharacter(g)
    SM.Log("TURN START", SM.DisplayName(g), string.sub(g, 1, 8), "totem=" .. tostring(ch and ch.Totem), "shadow=" .. tostring(Osi.IsTagged(g, "SM_SHADOW")))
end)
Ext.RegisterOsirisListener("ObjectTurnEnded", 1, "after", function(obj)
    if not enabled then return end
    local g = SM.Guid(obj)
    local now = Ext.MonotonicTime and Ext.MonotonicTime() or os.clock() * 1000
    SM.Log("TURN END  ", SM.DisplayName(g), string.sub(g, 1, 8), string.format("%.1fs", (now - (turnStart[g] or now)) / 1000))
end)

-- fight: hostile skeleton next to the host, enter combat.
function Commands.fight()
    local host = Host()
    local x, y, z = Osi.GetPosition(host)
    local vx, vy, vz = Osi.FindValidPosition(x + 2, y, z + 1, 4.0, host)
    local c = SM.Guid(Osi.CharacterCreateAtPosition(vx or x + 2, vy or y, vz or z, SKELETON, 0))
    testUnits[#testUnits + 1] = { guid = c, kind = "enemy" }
    fightTarget = c
    Osi.TimerLaunch("SM_DevFight", 800)
    return "fight vs " .. c
end
Ext.RegisterOsirisListener("TimerFinished", 1, "after", function(timer)
    if timer == "SM_DevFight" and fightTarget ~= nil then
        Osi.SetFaction(fightTarget, "Evil NPC")
        Osi.EnterCombat(fightTarget, Host())
    end
end)

-- lua <code>: run a Lua snippet (dev only).
function Commands.lua(args)
    local fn, err = load(table.concat(args, " "))
    if not fn then return "compile: " .. tostring(err) end
    return tostring(fn())
end

-- inv: list the host's inventory stats ids (to check rewards).
function Commands.inv()
    local ch = Ext.GetCharacter(Host())
    local out = {}
    for _, g in ipairs(ch:GetInventoryItems()) do
        local it = Ext.GetItem(g)
        if it and it.StatsId and string.find(it.StatsId, "_SM_", 1, true) then
            out[#out + 1] = it.StatsId .. " lvl " .. tostring(it.Stats and it.Stats.Level)
        end
    end
    return "inv: " .. table.concat(out, ", ")
end

local function Run(line)
    local words = {}
    for w in string.gmatch(line, "%S+") do words[#words + 1] = w end
    local name = table.remove(words, 1)
    local fn = Commands[name]
    if fn == nil then return "unknown command " .. tostring(name) end
    local ok, res = pcall(fn, words)
    return ok and tostring(res) or ("error: " .. tostring(res))
end

local function Poll()
    local text = Load(CMD_FILE)
    if text ~= nil and text ~= "" then
        Ext.SaveFile(CMD_FILE, "")
        for line in string.gmatch(text, "[^\r\n]+") do
            SM.Log("> " .. line)
            SM.Log(Run(line))
        end
    end
    Osi.TimerLaunch(TIMER, 1000)
end

Ext.RegisterOsirisListener("TimerFinished", 1, "after", function(timer)
    if timer == TIMER and enabled then
        local ok, err = pcall(Poll)
        if not ok then
            SM.Log("poll error:", err)
            Osi.TimerLaunch(TIMER, 1000)
        end
    end
end)

Ext.RegisterOsirisListener("GameStarted", 2, "after", function(level, editor)
    enabled = Load("ShadowSovereign_dev.txt") ~= nil
    SM.DevMode = enabled  -- a long log only for development (Common.lua SM.Log)
    if enabled then
        SM.Log("dev bridge on, level", level)
        Osi.TimerLaunch(TIMER, 1000)
    end
end)
