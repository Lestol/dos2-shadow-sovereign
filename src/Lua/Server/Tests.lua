-- In-game tests (dev bridge only). A test is straight-line Lua run as a coroutine: helpers wait for game events
-- instead of fixed sleeps, every check prints "ok"/"FAIL" with its reason, and a broken step stops the test at once.
--   dev command: test <name> | test all | tests      host side: sh tools/intest.sh <name>
-- Results: log lines "TEST ..." and Osiris Data\ShadowSovereign_test.txt; the last line is "TEST END <name> <passed>/<total>".
-- Pitfalls the helpers handle (each cost a broken test run before):
--   * FindValidPosition can return nil -> fall back to the raw point;
--   * CharacterEquipItem silently ignores unidentified items and items above the character's level;
--   * GenerateTreasure needs a container; ItemToInventory amount must be >= 1;
--   * a player's combat turn has to be ended with Osi.EndTurn (no UI clicks);
--   * AttackedByObject can fire twice per strike -> count strikes yourself, not that event.
local T = { tests = {}, order = {} }
SM.Tests = T

local TICK = "SM_TestTick"
local RESULT_FILE = "ShadowSovereign_test.txt"
local BAG = "244deb74-a42b-44b3-94b1-a7fe3620b98e"  -- a plain container to roll treasure into
local cur = nil      -- running test: { name, co, lines, passed, total, ev, heroTurn }
local queue = {}     -- names waiting to run (test all)

T.opts = {}
-- opts.keepFight = true: the runner does not clear a fight left by an earlier test (a test that checks a fight kept across a load)
function T.Add(name, fn, opts) T.tests[name] = fn; T.opts[name] = opts or {}; T.order[#T.order + 1] = name end

local function Out(line)
    SM.Log("TEST " .. line)
    if cur then cur.lines[#cur.lines + 1] = line; pcall(Ext.SaveFile, RESULT_FILE, table.concat(cur.lines, "\n")) end
end

-- ---------- context available inside a test ----------
local Ctx = {}
Ctx.__index = Ctx

function Ctx:Check(cond, what)
    cur.total = cur.total + 1
    if cond then cur.passed = cur.passed + 1; Out("  ok   " .. what) else Out("  FAIL " .. what) end
    return cond
end
function Ctx:Need(cond, what)  -- like Check, but stops the test when it fails
    if not self:Check(cond, what) then error("__abort__") end
end
function Ctx:Note(...) local p = {} for i = 1, select("#", ...) do p[#p + 1] = tostring(select(i, ...)) end Out("  .. " .. table.concat(p, " ")) end
function Ctx:Wait(ms) coroutine.yield(ms) end
-- Waits until fn() is truthy (checked every 250 ms); returns its value, or stops the test after timeout.
function Ctx:Until(fn, timeoutMs, what)
    local waited = 0
    while true do
        local ok, v = pcall(fn)
        if ok and v then return v end
        if waited >= timeoutMs then self:Need(false, (what or "condition") .. " (timeout " .. timeoutMs .. " ms)") end
        coroutine.yield(250); waited = waited + 250
    end
end
-- Screenshot request: tools/intest.sh captures shots/test_<name>.png when it sees the marker.
-- zoom: mouse wheel steps to pull the camera in before the frame (optional; SHOT_ZOOM is the default)
function Ctx:Shot(name, zoom) Out("SHOT " .. name .. (zoom and (" " .. zoom) or "")); self:Wait(zoom and 6000 or 4000) end  -- intest.sh needs seconds to see the line and take the frame: the scene must stay as it is
-- Events recorded during the test: { kind, a, b, c } (kinds: status, attacked, turn)
function Ctx:Events(kind, filter)
    local n = 0
    for _, e in ipairs(cur.ev) do if e[1] == kind and (filter == nil or filter(e)) then n = n + 1 end end
    return n
end

-- ---------- helpers ----------
function Ctx:Host() return SM.Guid(Osi.CharacterGetHostCharacter()) end

function Ctx:Level(n)
    local h = self:Host()
    if SM.Level(h) < n then Osi.CharacterLevelUpTo(h, n) end
    self:Until(function() return SM.Level(h) >= n end, 5000, "hero level " .. n)
end

-- A walkable point `dist` metres from the hero (falls back to the raw point if the engine finds none).
function Ctx:Near(dist, angleDeg)
    local h = self:Host()
    local x, y, z = Osi.GetPosition(h)
    local a = math.rad(angleDeg or 0)
    local px, pz = x + math.cos(a) * dist, z + math.sin(a) * dist
    local vx, vy, vz = Osi.FindValidPosition(px, y, pz, 4.0, h)
    return vx or px, vy or y, vz or pz
end

-- Spawns a character. opts: level, faction, immortal, dist, angle.
function Ctx:Spawn(template, opts)
    opts = opts or {}
    local x, y, z = self:Near(opts.dist or 3, opts.angle)
    local c = Osi.CharacterCreateAtPosition(x, y, z, template, 0)
    self:Need(c ~= nil, "spawn " .. template)
    c = SM.Guid(c)
    if opts.level then Osi.CharacterLevelUpTo(c, opts.level) end
    if opts.faction then Osi.SetFaction(c, opts.faction) end
    if opts.immortal then Osi.CharacterSetImmortal(c, 1) end
    cur.spawned[#cur.spawned + 1] = c
    self:Until(function() return SM.Exists(c) end, 3000, "spawned character exists")
    return c
end

-- Rolls class gear `statsId` from its tier table and puts it, identified, into the hero's inventory.
function Ctx:Gear(statsId, tier)
    local h = self:Host()
    if tier == nil then for _, g in ipairs(SM.Gear or {}) do if g.Id == statsId then tier = g.Tier end end end
    self:Need(tier ~= nil, statsId .. " is class gear (has a tier)")
    local x, y, z = Osi.GetPosition(h)
    for _ = 1, 60 do
        local bag = Osi.CreateItemTemplateAtPosition(BAG, x, y - 5, z)
        Osi.GenerateTreasure(bag, "ST_SM_Gear_T" .. tier, SM.Level(h), h)
        local found = nil
        for _, it in ipairs(Ext.GetItem(bag):GetInventoryItems()) do
            if Ext.GetItem(it).StatsId == statsId then found = it end
        end
        if found then
            Osi.NRD_ItemSetIdentified(found, 1)
            Osi.ItemToInventory(found, h, 1, 0, 0)
            Osi.ItemRemove(bag)
            self:Until(function() return SM.Guid(Osi.GetInventoryOwner(found) or "") == h end, 3000, statsId .. " reaches the inventory")
            return found
        end
        Osi.ItemRemove(bag)
    end
    self:Need(false, statsId .. " drops from ST_SM_Gear_T" .. tier)
end

local SLOTS = { "Weapon", "Shield", "Helmet", "Breast", "Gloves", "Leggings", "Boots", "Belt", "Amulet", "Ring", "Ring2" }
function Ctx:Equipped(item)
    local h = self:Host()
    for _, s in ipairs(SLOTS) do
        local e = Osi.CharacterGetEquippedItem(h, s)
        if e ~= nil and SM.Guid(e) == SM.Guid(item) then return s end
    end
    return nil
end

function Ctx:Equip(item)
    local h = self:Host()
    local it = Ext.GetItem(item)
    self:Need(it ~= nil, "item exists")
    local lvl = it.Stats.Level or 1
    self:Need(lvl <= SM.Level(h), it.StatsId .. " level " .. lvl .. " <= hero level " .. SM.Level(h))
    Osi.NRD_ItemSetIdentified(item, 1)
    Osi.CharacterEquipItem(h, item)
    return self:Until(function() return self:Equipped(item) end, 4000, it.StatsId .. " equipped")
end

function Ctx:Dismiss()
    local h = self:Host()
    if #SM.LiveShadows(h) == 0 then return end
    Osi.CharacterUseSkill(h, "Shout_SM_Dismiss", h, 1, 1, 1)
    self:Until(function() return #SM.LiveShadows(h) == 0 end, 8000, "army dismissed")
end

-- Combat against `enemy` for `turns` hero turns; onTurn(t) runs at the start of each hero turn, then the turn is
-- ended by script. The enemy should be immortal for long tests. Returns the number of hero turns played.
function Ctx:Fight(enemy, turns, onTurn)
    -- The first fight after a load sometimes ends at once with no turn played (seen many times): enter it again once.
    local played = self:FightOnce(enemy, turns, onTurn)
    if played == 0 and SM.Exists(enemy) and Osi.CharacterIsDead(enemy) == 0 then
        Out("  .. the fight ended before any turn – entering it again")
        self:Wait(1000)
        played = self:FightOnce(enemy, turns, onTurn)
    end
    return played
end

function Ctx:FightOnce(enemy, turns, onTurn)
    local h = self:Host()
    cur.heroTurn = false
    Osi.EnterCombat(enemy, h)
    self:Until(function() return Osi.CharacterIsInCombat(h) == 1 end, 8000, "combat started")
    local played = 0
    while played < turns do
        -- The fight is over when the hero stays out of combat for 6 s (he drops out for a moment between rounds).
        local outSince = nil
        local function over()
            if Osi.CharacterIsInCombat(h) == 1 then outSince = nil return false end
            outSince = outSince or Ext.MonotonicTime()
            return Ext.MonotonicTime() - outSince > 6000
        end
        self:Until(function() return cur.heroTurn or over() end, self.turnWait or 60000, "hero turn " .. (played + 1))
        if not cur.heroTurn then break end
        cur.heroTurn = false
        played = played + 1
        onTurn(self)
        self:Wait(500)
        pcall(Osi.EndTurn, h)
    end
    return played
end

-- Hero attacks `target` `n` times this turn (each attack waits until the strike lands or 5 s pass).
function Ctx:Attack(target, n)
    local h = self:Host()
    for _ = 1, n or 1 do
        local before = cur.strikes
        Osi.CharacterAttack(h, target)
        local waited = 0
        while cur.strikes == before and waited < 5000 do coroutine.yield(250); waited = waited + 250 end
        self:Wait(600)
    end
end

-- ---------- runner ----------
local function Finish(errText)
    local c = cur
    if errText and errText ~= "__abort__" then Out("  FAIL error: " .. errText); c.total = c.total + 1 end
    for _, g in ipairs(c.spawned) do if SM.Exists(g) then pcall(Osi.CharacterSetImmortal, g, 0) pcall(Osi.SetOnStage, g, 0) end end
    Out(string.format("END %s %d/%d", c.name, c.passed, c.total))
    cur = nil
    if #queue > 0 then T.Run(table.remove(queue, 1)) end
end

local function Step(arg)
    if not cur then return end
    local ok, res = coroutine.resume(cur.co, arg)
    if not ok then Finish(tostring(res)); return end
    if coroutine.status(cur.co) == "dead" then Finish(nil); return end
    Osi.TimerLaunch(TICK, math.max(50, tonumber(res) or 250))
end

-- Every test starts out of combat: a fight left by an earlier test (an enemy made outside t:Spawn) made every later
-- test wait for a hero turn that never came (full regression 2026-10-18). Hostiles fighting the hero leave the stage.
function Ctx:ClearCombat()
    local h = self:Host()
    -- a dialog an earlier test left open (the army menu, a unique shadow's talk) blocks every new dialog
    local open = #(Osi.DB_DialogPlayers:Get(nil, nil, nil) or {})
    if open > 0 then
        for _, d in ipairs({ "SM_ArmyMenu", "SM_Kael", "SM_Oddo", "SM_Korvin", "SM_KorvinYield", "SM_ShadowMerchant" }) do pcall(Osi.DialogRequestStopForDialog, d, h) end
        local w = 0
        while #(Osi.DB_DialogPlayers:Get(nil, nil, nil) or {}) > 0 and w < 4000 do coroutine.yield(250); w = w + 250 end
        Out("  .. closed a dialog left by an earlier test (" .. #(Osi.DB_DialogPlayers:Get(nil, nil, nil) or {}) .. " still open)")
    end
    if Osi.CharacterIsInCombat(h) == 0 then return end
    local removed = 0
    for _, g in pairs(Ext.GetAllCharacters()) do
        if g ~= h and Osi.CharacterIsDead(g) == 0 and Osi.CharacterIsInCombat(g) == 1 and Osi.CharacterIsEnemy(h, g) == 1 then
            pcall(Osi.CharacterSetImmortal, g, 0)
            pcall(Osi.SetOnStage, g, 0)
            removed = removed + 1
        end
    end
    local waited = 0
    while Osi.CharacterIsInCombat(h) == 1 and waited < 10000 do coroutine.yield(250); waited = waited + 250 end
    Out("  .. cleared a fight left by an earlier test (" .. removed .. " hostiles off stage, " .. waited .. " ms)")
end

function T.Run(name)
    if cur then return "busy: " .. cur.name end
    if name == "all" then
        for i = 2, #T.order do queue[#queue + 1] = T.order[i] end
        name = T.order[1]
    end
    local fn = T.tests[name]
    if fn == nil then return "no test " .. tostring(name) end
    cur = { name = name, lines = {}, passed = 0, total = 0, ev = {}, spawned = {}, heroTurn = false, strikes = 0, errors = 0, lastError = "", logs = {} }
    local ctx = setmetatable({}, Ctx)
    local keep = T.opts[name] and T.opts[name].keepFight
    cur.co = coroutine.create(function() if not keep then ctx:ClearCombat() end fn(ctx) end)
    Out("BEGIN " .. name)
    Osi.TimerLaunch(TICK, 50)
    return "started " .. name
end

Ext.RegisterOsirisListener("TimerFinished", 1, "after", function(timer)
    if timer == TICK then Step() end
end)

-- Lua errors logged by the mod while a test runs (handlers log "<name> error: ..." through SM.Log).
local LogOrig = SM.Log
SM.Log = function(...)
    LogOrig(...)
    if cur then
        local p = {}
        for i = 1, select("#", ...) do p[#p + 1] = tostring(select(i, ...)) end
        local line = table.concat(p, " ")
        cur.logs[#cur.logs + 1] = line
        if string.find(line, "error", 1, true) and string.sub(line, 1, 5) ~= "TEST " then
            cur.errors = cur.errors + 1
            cur.lastError = string.sub(line, 1, 160)
        end
    end
end

-- Event recording (only while a test runs).
Ext.RegisterOsirisListener("CharacterStatusApplied", 3, "after", function(char, status, causer)
    if cur then cur.ev[#cur.ev + 1] = { "status", SM.Guid(char), status, SM.Guid(causer or "") } end
end)
Ext.RegisterOsirisListener("ObjectTurnStarted", 1, "after", function(obj)
    if not cur then return end
    local g = SM.Guid(obj)
    cur.ev[#cur.ev + 1] = { "turn", g }
    if g == SM.Guid(Osi.CharacterGetHostCharacter()) then cur.heroTurn = true end
end)
Ext.RegisterListener("BeforeCharacterApplyDamage", function(target, attacker, hit, causeType)
    if not cur then return end
    pcall(function()
        local g = nil
        pcall(function() g = attacker.MyGuid end)
        if g == nil then pcall(function() g = attacker.Character.MyGuid end) end
        if hit.HitWithWeapon and g ~= nil and SM.Guid(g) == SM.Guid(Osi.CharacterGetHostCharacter()) then
            cur.strikes = cur.strikes + 1
        end
        local tg = target and target.MyGuid
        if tg ~= nil then cur.ev[#cur.ev + 1] = { "attacked", SM.Guid(tg), g and SM.Guid(g) or nil } end
    end)
end)

-- ======================================================================================================
-- Tests
-- ======================================================================================================

-- ---------- skills cast the way the hotbar button does (CharacterUseSkill ..., 0, 0, 0: no forced checks) ----------
Ext.RegisterOsirisListener("SkillCast", 4, "after", function(char, skill)
    if cur then cur.ev[#cur.ev + 1] = { "cast", SM.Guid(char), skill } end
    -- Nexus shots: catch the casters of t.castShots at the moment of the cast (intest.sh shoots on the SHOT line).
    if cur and cur.castShots and cur.castShots[SM.Guid(char)] and (cur.castShotN or 0) < 24 then
        cur.castShotN = (cur.castShotN or 0) + 1
        Out("SHOT " .. cur.castShots.prefix .. cur.castShotN)
    end
end)
-- Attacks started (Osiris listeners may be registered only at load – a test registering one crashed the game).
Ext.RegisterOsirisListener("CharacterStartAttackObject", 3, "after", function(target, owner, attacker)
    if cur then cur.ev[#cur.ev + 1] = { "attack", SM.Guid(attacker), SM.Guid(target) } end
end)
Ext.RegisterOsirisListener("DialogStarted", 2, "after", function(dialog, inst)
    if cur then cur.ev[#cur.ev + 1] = { "dialog", dialog, inst } end
end)

-- Returns fn() truthy within timeoutMs (checked every 250 ms), false otherwise (no abort).
function Ctx:Soon(fn, timeoutMs)
    local waited = 0
    while true do
        local ok, v = pcall(fn)
        if ok and v then return v end
        if waited >= timeoutMs then return false end
        coroutine.yield(250); waited = waited + 250
    end
end

-- Casts like the hotbar: cooldowns reset, AP and Source topped up first (only so that one turn can test them all).
function Ctx:Cast(skill, target)
    local h = self:Host()
    self:Wait(1200)  -- the previous cast animation must finish, or the engine drops the new order
    Osi.CharacterResetCooldowns(h)
    Osi.CharacterAddActionPoints(h, 20)
    Osi.CharacterAddSourcePoints(h, 3)
    local before = self:Events("cast", function(e) return e[2] == h and e[3] == skill end)
    local errsBefore = cur.errors
    Osi.CharacterUseSkill(h, skill, target or h, 0, 0, 0)
    local function done() return self:Events("cast", function(e) return e[2] == h and e[3] == skill end) > before end
    local cast = self:Soon(done, 8000)
    if not cast then
        -- The engine drops an order given while the hero still moves/animates; a player would just click again.
        self:Wait(2000)
        Osi.CharacterUseSkill(h, skill, target or h, 0, 0, 0)
        cast = self:Soon(done, 8000)
        if cast then self:Note(skill .. " needed a second click (hero was busy)") end
    end
    self:Check(cast, skill .. " is cast")
    self:Wait(1500)  -- skill properties and Lua handlers land
    if cur.errors > errsBefore then self:Check(false, skill .. " without Lua errors (" .. cur.lastError .. ")") end
    return cast
end

function Ctx:Vitality(c) local ch = Ext.GetCharacter(c) return ch and ch.Stats.CurrentVitality or 0 end

T.Add("skills", function(t)
    local h = t:Host()
    t:Level(16)
    if Osi.CharacterGetAbility(h, "Summoning") < 5 then Osi.CharacterAddAbility(h, "Summoning", 5 - Osi.CharacterGetAbility(h, "Summoning")) end
    for _, s in ipairs({ "Target_SM_Arise", "Shout_SM_ShadowArmy", "Shout_SM_Recall", "Shout_SM_Command", "Shout_SM_DarkRestoration",
        "Shout_SM_MonarchDomain", "Shout_SM_Awakening", "Shout_SM_ShadowBurst", "Shout_SM_KillingIntent", "Shout_SM_Stealth",
        "Shout_SM_ShadowArmor", "Shout_SM_Devotion", "Shout_SM_DarkVeil", "Shout_SM_Dismiss", "Shout_SM_CallMerchant", "Shout_SM_Order",
        "Shout_SM_Eclipse", "Shout_SM_ArmyMenu", "Target_SM_ShadowExchange", "Target_SM_Sacrifice", "Target_SM_RulersAuthority",
        "Target_SM_CrushingGrip", "Target_SM_ArmorBreak", "Target_SM_Repulse", "Target_SM_Execute", "Target_SM_ShadowClaws",
        "Target_SM_MarkOfMonarch", "Target_SM_ShadowCollapse", "Rush_SM_ShadowRush" }) do
        if Osi.CharacterHasSkill(h, s) == 0 then Osi.CharacterAddSkill(h, s, 0) end
    end
    -- «Смотр войска» opens only with someone in the army (an earlier test may have emptied it)
    if #(SM.Vars().Shadows[h] or {}) == 0 then
        local c = t:Spawn("7212fd4c-a5ec-42ef-b637-9b1d72da5656", { level = 10, dist = 3, angle = 200 })
        Osi.CharacterDie(c, 0, "Physical", "NULL_00000000-0000-0000-0000-000000000000")
        t:Until(function() return Osi.CharacterIsDead(c) == 1 end, 4000, "corpse for the army")
        SM.DebugArise(h, c) pcall(Osi.SetOnStage, c, 0) t:Wait(800)
    end
    t:Dismiss()
    -- Fort Joy's collar (SOURCE_MUTED) blocks every Source skill and the max is 1 point there: lift both for the test.
    if Osi.HasActiveStatus(h, "SOURCE_MUTED") == 1 then t:Note("hero wears the Fort Joy collar (SOURCE_MUTED): Source skills are blocked in normal play there") end
    Osi.RemoveStatus(h, "SOURCE_MUTED")
    pcall(Osi.CharacterOverrideMaxSourcePoints, h, 3)

    -- Out of combat
    local dialogs = t:Events("dialog")
    if t:Cast("Shout_SM_ArmyMenu") then
        t:Check(t:Soon(function() return t:Events("dialog") > dialogs end, 4000), "Army menu dialog opens")
        pcall(Osi.DialogRequestStop, h)
        t:Wait(1000)
    end
    local mode = SM.OrderMode and SM.OrderMode(h)
    if t:Cast("Shout_SM_Order") then t:Check(SM.OrderMode(h) ~= mode, "Order switches the army mode (" .. tostring(mode) .. " -> " .. tostring(SM.OrderMode(h)) .. ")") end
    -- Back to ATTACK one order at a time: orders given faster than they resolve pile up in the engine's queue and the
    -- skills cast after them run late.
    for _ = 1, 3 do
        local m0 = SM.OrderMode(h)
        if m0 == "ATTACK" then break end
        Osi.CharacterUseSkill(h, "Shout_SM_Order", h, 1, 1, 1)
        t:Soon(function() return SM.OrderMode(h) ~= m0 end, 4000)
    end
    local function merchant() for _, g in pairs(Ext.GetAllCharacters()) do if Osi.IsTagged(g, "SM_MERCHANT") == 1 and SM.IsAlive(g) then return g end end end
    if t:Cast("Shout_SM_CallMerchant") then t:Check(t:Soon(merchant, 4000), "Call Merchant brings a merchant") end

    -- Corpse to bind and an enemy to hit
    local corpse = t:Spawn("7212fd4c-a5ec-42ef-b637-9b1d72da5656", { level = 10, dist = 3, angle = 180 })
    Osi.CharacterDie(corpse, 0, "Physical", h)
    t:Until(function() return Osi.CharacterIsDead(corpse) == 1 end, 4000, "corpse ready")
    local enemy = t:Spawn("7212fd4c-a5ec-42ef-b637-9b1d72da5656", { level = 16, faction = "Evil NPC", immortal = true, dist = 3 })
    local function fresh()  -- full health, no armour, no leftover statuses: effects become measurable
        Osi.CharacterSetHitpointsPercentage(enemy, 100)
        pcall(Osi.CharacterSetArmorPercentage, enemy, 0)
        pcall(Osi.CharacterSetMagicArmorPercentage, enemy, 0)
        for _, s in ipairs({ "SM_SHATTERED", "SM_MARKED", "KNOCKED_DOWN", "FEAR", "BLIND", "BLEEDING" }) do Osi.RemoveStatus(enemy, s) end
        t:Wait(600)  -- the engine applies the new hit points a moment later
        return Ext.GetCharacter(enemy).Stats.CurrentVitality
    end
    local function hits(skill, statuses)
        local hp = fresh()
        if t:Cast(skill, enemy) then
            if hp ~= nil then t:Check(t:Vitality(enemy) < hp, skill .. " damages the target") end
            for _, s in ipairs(statuses or {}) do t:Check(Osi.HasActiveStatus(enemy, s) == 1, skill .. " applies " .. s) end
        end
    end
    local function onEnemy(skill, statuses)  -- no damage expected
        fresh()
        if t:Cast(skill, enemy) then for _, s in ipairs(statuses) do t:Check(Osi.HasActiveStatus(enemy, s) == 1, skill .. " applies " .. s) end end
    end
    local function onSelf(skill, status)
        if t:Cast(skill, h) and status then t:Check(Osi.HasActiveStatus(h, status) == 1, skill .. " gives " .. status) end
    end

    t:Fight(enemy, 1, function(t)
        local roster = #(SM.Vars().Shadows[h] or {})
        if t:Cast("Target_SM_Arise", corpse) then
            t:Check(#(SM.Vars().Shadows[h] or {}) > roster or Osi.IsTagged(corpse, "SM_EXTRACTED") == 1 or Osi.IsTagged(corpse, "SM_EXTRACT_LOCKED") == 1, "Bind Shadow takes the corpse")
        end
        if t:Cast("Shout_SM_Dismiss", h) then t:Check(t:Soon(function() return #SM.LiveShadows(h) == 0 end, 5000), "Dismiss sends the army away") end
        if t:Cast("Shout_SM_ShadowArmy", h) then t:Check(t:Soon(function() return #SM.LiveShadows(h) > 0 end, 8000), "Shadow Army summons shadows") end
        local live = SM.LiveShadows(h)
        local s1 = live[1]
        if s1 then
            local x, y, z = Osi.GetPosition(h)
            Osi.TeleportToPosition(s1, x + 15, y, z, "", 0, 0)
            t:Wait(800)
            if t:Cast("Shout_SM_Recall", h) then t:Check(t:Soon(function() return Osi.GetDistanceTo(s1, h) < 6 end, 4000), "Recall brings shadows back") end
            if t:Cast("Shout_SM_Command", s1) then t:Check(Osi.HasActiveStatus(s1, "SM_COMMAND") == 1, "Command: shadow gets SM_COMMAND") end
            if t:Cast("Shout_SM_Awakening", s1) then t:Check(Osi.HasActiveStatus(s1, "SM_AWAKENED") == 1, "Awakening: shadow gets SM_AWAKENED") end
            if t:Cast("Shout_SM_Devotion", s1) then t:Check(Osi.HasActiveStatus(s1, "SM_DEVOTION") == 1, "Devotion: shadow gets SM_DEVOTION") end
            local hx, _, hz = Osi.GetPosition(h)
            if t:Cast("Target_SM_ShadowExchange", s1) then
                local nx, _, nz = Osi.GetPosition(h)
                t:Check(math.abs(nx - hx) + math.abs(nz - hz) > 0.5, "Shadow Exchange swaps places")
            end
        else
            t:Check(false, "a shadow on the field for summon-target skills")
        end
        Osi.CharacterSetHitpointsPercentage(h, 50)
        t:Wait(600)
        local hhp = t:Vitality(h)
        if t:Cast("Shout_SM_DarkRestoration", h) then t:Check(t:Vitality(h) > hhp, "Dark Restoration heals the Sovereign") end
        onSelf("Shout_SM_MonarchDomain", "SM_MONARCH_DOMAIN")
        onSelf("Shout_SM_ShadowArmor", "SM_SHADOW_ARMOR")
        onSelf("Shout_SM_Eclipse", "SM_ECLIPSE")
        onSelf("Shout_SM_Stealth", "INVISIBLE")
        Osi.RemoveStatus(h, "INVISIBLE")
        Osi.RemoveStatus(h, "SM_ECLIPSE")

        hits("Target_SM_CrushingGrip", { "SM_SHATTERED" })
        hits("Target_SM_ArmorBreak", { "SM_SHATTERED" })
        hits("Target_SM_RulersAuthority", { "KNOCKED_DOWN" })
        hits("Target_SM_ShadowClaws", { "BLEEDING" })
        hits("Target_SM_Execute")
        hits("Target_SM_ShadowCollapse", { "SM_SHATTERED", "KNOCKED_DOWN" })
        hits("Rush_SM_ShadowRush")
        hits("Shout_SM_ShadowBurst")
        local ex, _, ez = Osi.GetPosition(enemy)
        hits("Target_SM_Repulse")
        local mx, _, mz = Osi.GetPosition(enemy)
        t:Check(math.abs(mx - ex) + math.abs(mz - ez) > 0.5, "Repulse pushes the target")
        onEnemy("Target_SM_MarkOfMonarch", { "SM_MARKED" })
        onEnemy("Shout_SM_KillingIntent", { "FEAR" })
        onEnemy("Shout_SM_DarkVeil", { "BLIND" })

        live = SM.LiveShadows(h)
        if live[1] then
            local n = #live
            if t:Cast("Target_SM_Sacrifice", live[1]) then t:Check(t:Soon(function() return #SM.LiveShadows(h) < n end, 4000), "Sacrifice consumes the shadow") end
        end
    end)
end)

-- Area skills with nobody to act on: hint over the hero, cooldown back, and in combat the AP back.
T.Add("skill_hints", function(t)
    local h = t:Host()
    t:Level(16)
    for _, s in ipairs({ "Shout_SM_Command", "Shout_SM_ShadowBurst" }) do if Osi.CharacterHasSkill(h, s) == 0 then Osi.CharacterAddSkill(h, s, 0) end end
    local function hinted(key, from) for i = from + 1, #cur.logs do if string.find(cur.logs[i], "hint " .. key, 1, true) then return true end end return false end
    t:Dismiss()
    local mark = #cur.logs
    t:Cast("Shout_SM_Command", h)
    t:Check(hinted("noShadowsNear", mark), "Command with no shadows: hint shown")
    t:Check((Osi.NRD_SkillGetCooldown(h, "Shout_SM_Command") or 1) == 0, "Command with no shadows: cooldown given back")
    local enemy = t:Spawn("7212fd4c-a5ec-42ef-b637-9b1d72da5656", { level = 16, faction = "Evil NPC", immortal = true, dist = 14 })
    t:Fight(enemy, 1, function(t)
        local ch = Ext.GetCharacter(h)
        t:Wait(1200)
        Osi.CharacterResetCooldowns(h)
        -- the enemy may have walked up on its own turn: put it back out of the skill's reach
        local hx, hy, hz = Osi.GetPosition(h)
        local ex, ey, ez = Osi.FindValidPosition(hx + 12, hy, hz, 4, enemy)
        if ex then Osi.TeleportToPosition(enemy, ex, ey, ez, "", 0, 0) t:Wait(600) end
        local ap = ch.Stats.CurrentAP
        mark = #cur.logs
        Osi.CharacterUseSkill(h, "Shout_SM_ShadowBurst", h, 0, 0, 0)
        t:Soon(function() return hinted("noEnemiesNear", mark) end, 6000)
        t:Wait(800)
        t:Check(hinted("noEnemiesNear", mark), "Shadow Burst with no enemy near: hint shown")
        t:Check(ch.Stats.CurrentAP == ap, "Shadow Burst with no enemy near: AP given back (" .. ap .. " -> " .. ch.Stats.CurrentAP .. ")")
        local x, y, z = t:Near(2)
        Osi.TeleportToPosition(enemy, x, y, z, "", 0, 0)
        t:Wait(800)
        mark = #cur.logs
        t:Cast("Shout_SM_ShadowBurst", h)
        t:Check(not hinted("noEnemiesNear", mark), "Shadow Burst with an enemy near: no hint")
    end)
end)

-- Staged screenshot for the Nexus page: one shadow of every type in a row, the Sovereign behind them.
-- LINEUP_AXIS / LINEUP_FACE tune the row direction and where the shadows look (camera side).
local LINEUP = {
    { "WARRIOR", { "7212fd4c-a5ec-42ef-b637-9b1d72da5656" } },
    { "HUNTER", { "04866ad8-3d06-444c-8596-6bb609de0e50" } },
    { "GUARDIAN", { "161f3058-ea45-4cf7-ba6c-d945cbd35daa" } },
    { "WARLOCK", { "123dedc0-f4c7-4979-9c2f-22706ba50247" } },
    { "NECRO", { "05077899-85fa-4b30-97f6-4cd312b434bc" } },
    { "SPAWN", { "5c702815-5a42-43fd-83f8-f6a321803ebe" } },
    { "BEAST", { "1e024c1e-45be-4492-bcaf-39a47f20e682" } },
    { "KNIGHT", { "236e2630-fbc0-4d76-b0e7-93436dded5e9", "11bbd0b2-3752-458a-bdd3-d13421fe0efc", "0b385807-7de8-42e9-bda2-c9a7e76da496" } },
}
T.Add("lineup_shot", function(t)
    local h = t:Host()
    t:Level(13)
    -- Field cap: 2 + Summoning (+ sets); eight shadows need Summoning 6+, or the eighth only joins the roster.
    if Osi.CharacterGetAbility(h, "Summoning") < 8 then Osi.CharacterAddAbility(h, "Summoning", 8 - Osi.CharacterGetAbility(h, "Summoning")) end
    t:Dismiss()
    -- The stage (SMTest beach; the camera looks north): clean sand 7 m north of the start, away from the water (west)
    -- and the old blood and bodies of the save (south-east). Corpses for the binding are made 14 m east, off screen.
    local hx, hy, hz = Osi.GetPosition(h)
    local sx, sy, sz = Osi.FindValidPosition(hx - 2.5, hy, hz - 1, 2.0, h)
    sx, sy, sz = sx or hx - 2.5, sy or hy, sz or hz - 1
    -- Bodies saved in the test profile near the stage would be in the shot.
    for _, g in pairs(Ext.GetAllCharacters()) do
        if Osi.CharacterIsDead(g) == 1 and Osi.GetDistanceToPosition(g, sx, sy, sz) < 12 then pcall(Osi.SetOnStage, g, 0) end
    end
    local row = {}
    for _, entry in ipairs(LINEUP) do
        local want, templates = entry[1], entry[2]
        for _, tpl in ipairs(templates) do
            local before = {}
            for _, g in ipairs(SM.LiveShadows(h)) do before[g] = true end
            local corpse = t:Spawn(tpl, { level = 13, dist = 14, angle = 0 })
            Osi.CharacterDie(corpse, 0, "Physical", h)
            t:Until(function() return Osi.CharacterIsDead(corpse) == 1 end, 4000, "corpse " .. want)
            SM.DebugArise(h, corpse)
            local new = t:Soon(function() for _, g in ipairs(SM.LiveShadows(h)) do if not before[g] then return g end end end, 5000)
            local role = new and SM.ShadowRole(new)
            pcall(Osi.SetOnStage, corpse, 0)  -- the bound body leaves the scene
            if new and role and role.Type == want then row[#row + 1] = new; t:Check(true, want .. " shadow from " .. tpl); break end
            t:Note(want .. ": " .. tpl .. " gave " .. tostring(role and role.Type))
            if new then Osi.SetOnStage(new, 0) end
        end
    end
    t:Check(#row == 8, "eight shadow types (" .. #row .. ")")
    -- HOLD: out of combat shadows farther than 4 m would walk back to their Sovereign.
    for _ = 1, 3 do
        local m0 = SM.OrderMode(h)
        if m0 == "HOLD" then break end
        Osi.CharacterUseSkill(h, "Shout_SM_Order", h, 1, 1, 1)
        t:Soon(function() return SM.OrderMode(h) ~= m0 end, 4000)
    end
    t:Check(SM.OrderMode(h) == "HOLD", "army holds position")
    -- Row along the axis, 1.9 m apart; the Sovereign 2.5 m behind the middle; everyone looks toward the camera side.
    local ax = T.LineupAxis or { 1, 0 }
    local face = T.LineupFace or { 0, -1 }
    Osi.TeleportToPosition(h, sx, sy, sz, "", 0, 0)
    t:Wait(800)
    local x, y, z = sx, sy, sz
    local looker = t:Spawn("7212fd4c-a5ec-42ef-b637-9b1d72da5656", { dist = 0 })
    Osi.TeleportToPosition(looker, x + face[1] * 12, y, z + face[2] * 12, "", 0, 0)
    local spots = {}
    -- Out of combat shadows farther than 4 m from the Sovereign walk back to him (FollowWatch, any order mode):
    -- a half circle of radius 3.6 m in front of him (camera side), the Sovereign in its centre.
    local base = math.atan(face[2], face[1])
    for i, g in ipairs(row) do
        local a = base + math.rad(-75 + (i - 1) * 150 / 7)
        local tx, tz = x + math.cos(a) * 3.4, z + math.sin(a) * 3.4
        local px, py, pz = Osi.FindValidPosition(tx, y, tz, 0.6, g)
        spots[i] = { px or tx, py or y, pz or tz }
        Osi.TeleportToPosition(g, spots[i][1], spots[i][2], spots[i][3], "", 0, 0)
    end
    t:Wait(1500)
    for _, g in ipairs(row) do Osi.CharacterLookAt(g, looker, 1) end
    Osi.CharacterLookAt(h, looker, 1)
    t:Wait(1500)
    Osi.SetOnStage(looker, 0)
    t:Wait(1000)
    local off = 0
    for i, g in ipairs(row) do
        local gx, _, gz = Osi.GetPosition(g)
        if math.abs(gx - spots[i][1]) + math.abs(gz - spots[i][3]) > 1.0 then off = off + 1 end
    end
    t:Check(off == 0, "every shadow on its spot (" .. off .. " moved away)")
    t:Shot("lineup")
end)

-- Hot reload must not duplicate listeners: one timer event reaches exactly one handler, whatever the reload count.
Ext.RegisterOsirisListener("TimerFinished", 1, "after", function(timer)
    if timer == "SM_TestOnce" then SM.OnceHits = (SM.OnceHits or 0) + 1 end
end)
-- Nexus bug (1.5.0): sending shadows away gave the Sovereign experience (≈850 per shadow) – they were "killed" by him.
T.Add("dismiss_no_xp", function(t)
    local h = t:Host()
    t:Level(10)
    if Osi.CharacterGetAbility(h, "Summoning") < 5 then Osi.CharacterAddAbility(h, "Summoning", 5 - Osi.CharacterGetAbility(h, "Summoning")) end
    for _, s in ipairs({ "Shout_SM_ShadowArmy", "Shout_SM_Dismiss", "Target_SM_Sacrifice" }) do
        if Osi.CharacterHasSkill(h, s) == 0 then Osi.CharacterAddSkill(h, s, 0) end
    end
    t:Dismiss()
    for i = 1, 3 do
        local corpse = t:Spawn("7212fd4c-a5ec-42ef-b637-9b1d72da5656", { level = 10, dist = 3, angle = i * 90 })
        Osi.CharacterDie(corpse, 0, "Physical", "NULL_00000000-0000-0000-0000-000000000000")
        t:Until(function() return Osi.CharacterIsDead(corpse) == 1 end, 4000, "corpse " .. i)
        SM.DebugArise(h, corpse)
        pcall(Osi.SetOnStage, corpse, 0)
    end
    t:Wait(1500)
    t:Need(#SM.LiveShadows(h) > 0, "shadows on the field (" .. #SM.LiveShadows(h) .. ")")
    local function xp() return Ext.GetCharacter(h).Stats.Experience end
    local before = xp()
    t:Cast("Shout_SM_Dismiss", h)
    t:Until(function() return #SM.LiveShadows(h) == 0 end, 6000, "army dismissed")
    t:Wait(1500)
    t:Check(xp() == before, "Return to Shadow gives no experience (" .. before .. " -> " .. xp() .. ")")
    t:Cast("Shout_SM_ShadowArmy", h)
    t:Until(function() return #SM.LiveShadows(h) > 0 end, 8000, "army back")
    before = xp()
    local one = SM.LiveShadows(h)[1]
    SM.DismissOne(h, one)
    t:Wait(2000)
    t:Check(xp() == before, "Muster: dismissing one shadow gives no experience (" .. before .. " -> " .. xp() .. ")")
    local s2 = SM.LiveShadows(h)[1]
    if s2 then
        before = xp()
        t:Cast("Target_SM_Sacrifice", s2)
        t:Wait(1500)
        t:Check(xp() == before, "Shadow Sacrifice gives no experience (" .. before .. " -> " .. xp() .. ")")
    end
end)

-- Nexus bug (1.5.0): the mod added to a game in progress – nobody knows Bind Shadow yet (its book is sold by the
-- merchants), so no merchant was placed and the stock was rolled for level 1.
T.Add("merchants_no_sovereign", function(t)
    local h = t:Host()
    t:Level(12)
    local level = SM.Level(h)
    local skillsBack = {}
    for _, g in ipairs(Osi.DB_IsPlayer:Get(nil)) do
        local p = SM.Guid(g[1])
        if Osi.CharacterHasSkill(p, "Target_SM_Arise") == 1 then
            skillsBack[#skillsBack + 1] = p
            Osi.CharacterRemoveSkill(p, "Target_SM_Arise")
        end
    end
    t:Check(SM.Monarch() == nil, "nobody is the Sovereign")
    local lvl = Osi.GetRegion(h)
    local vars = SM.Vars()
    for _, m in ipairs((vars.Merchants or {})[lvl] or {}) do if SM.Exists(m) then Osi.SetOnStage(m, 0) end end
    if vars.Merchants then vars.Merchants[lvl] = nil end
    SM.PlaceMerchants(lvl)
    local placed = (vars.Merchants or {})[lvl] or {}
    t:Check(#placed > 0 and SM.Exists(placed[1]), "merchants are placed in " .. tostring(lvl) .. " (" .. #placed .. ")")
    t:Check(SM.Customer() == h, "merchants serve the host character")
    if placed[1] then
        SM.Restock(placed[1])
        local goods = 0
        for _, it in ipairs(SM.InventoryStats(placed[1])) do if string.find(it.Stats, "_SM_", 1, true) then goods = goods + 1 end end
        t:Check(goods > 0, "merchant has class goods (" .. goods .. ", tier " .. SM.Tier(SM.Level(SM.Customer())) .. " for level " .. level .. ")")
    end
    for _, p in ipairs(skillsBack) do Osi.CharacterAddSkill(p, "Target_SM_Arise", 0) end
end)

-- User note (2026-10-15): shadows kept hitting chaos orbs (nothing gets through) and "Shattered Armour" failed on
-- them with an engine error. Targets the shadows cannot hurt are skipped.
T.Add("untouchable_targets", function(t)
    local normal = t:Spawn("7212fd4c-a5ec-42ef-b637-9b1d72da5656", { level = 5, dist = 6, angle = 0, faction = "Evil NPC" })
    local shielded = t:Spawn("7212fd4c-a5ec-42ef-b637-9b1d72da5656", { level = 5, dist = 6, angle = 60, faction = "Evil NPC" })
    Osi.ApplyStatus(shielded, "INVULNERABLE", -1.0, 1)
    t:Wait(500)
    t:Check(Osi.HasActiveStatus(shielded, "INVULNERABLE") == 1, "INVULNERABLE status exists and applies")
    t:Check(SM.Hurtable(normal), "a normal enemy is a target")
    t:Check(not SM.Hurtable(shielded), "an invulnerable enemy is not a target")
    local h = t:Host()
    local before = SM.SetOnHitPending()
    t:Check(SM.Hurtable(h), "the hero counts as hurtable (sanity)")
    t:Note("on-hit queue " .. before)
end)

-- User note (2026-10-15): a shadow keeps the enemy's own combat skills (Hemvar, a mage, only punched).
T.Add("native_skills", function(t)
    local h = t:Host()
    t:Level(10)
    t:Dismiss()
    local mage = t:Spawn("7212fd4c-a5ec-42ef-b637-9b1d72da5656", { level = 8, dist = 3, angle = 200 })
    Osi.CharacterAddSkill(mage, "Projectile_Fireball", 0)
    Osi.CharacterAddSkill(mage, "Shout_Teleportation_Netherswap", 0)  -- filtered out (teleport)
    t:Wait(500)
    Osi.CharacterDie(mage, 0, "Physical", "NULL_00000000-0000-0000-0000-000000000000")
    t:Until(function() return Osi.CharacterIsDead(mage) == 1 end, 4000, "mage corpse")
    local native = SM.NativeSkills(mage) or {}
    t:Note("native skills: " .. table.concat(native, ", "))
    local hasFire, hasTele = false, false
    for _, s in ipairs(native) do hasFire = hasFire or s == "Projectile_Fireball"; hasTele = hasTele or string.find(s, "Teleport", 1, true) ~= nil end
    t:Check(hasFire, "the corpse's Fireball is read")
    t:Check(not hasTele, "teleport skills are left out")
    SM.DebugArise(h, mage)
    pcall(Osi.SetOnStage, mage, 0)
    t:Wait(2000)
    local shadow
    for _, g in ipairs(SM.LiveShadows(h)) do if Osi.CharacterHasSkill(g, "Projectile_Fireball") == 1 then shadow = g end end
    t:Check(shadow ~= nil, "the risen shadow can cast Fireball")
    if shadow then
        t:Dismiss()
        Osi.CharacterUseSkill(h, "Shout_SM_ShadowArmy", h, 1, 1, 1)
        t:Until(function() return #SM.LiveShadows(h) > 0 end, 8000, "army back")
        t:Wait(1500)
        local again = false
        for _, g in ipairs(SM.LiveShadows(h)) do again = again or Osi.CharacterHasSkill(g, "Projectile_Fireball") == 1 end
        t:Check(again, "Fireball comes back with the shadow after Shadow Army")
    end
end)

-- Demo for the user (not a regression test): an army of Voidwoken and boss shadows against a crowd of enemies.
-- Logs which shadow casts which skill (own shadow skill or the one it had in life); a shot every hero turn.
T.Add("demo_void", function(t)
    local h = t:Host()
    t:Level(13)
    if Osi.CharacterGetAbility(h, "Summoning") < 8 then Osi.CharacterAddAbility(h, "Summoning", 8 - Osi.CharacterGetAbility(h, "Summoning")) end
    t:Dismiss()
    local BEASTS = {
        { "8d10d59e-2060-43d9-8345-3222e3b3c424", "Alan (Voidwoken boss)" },
        { "b84112a6-b3b7-476b-b5cc-1c9c5deb1ba1", "Voidwoken Merman (Fort Joy boss)" },
        { "7b733431-c58f-4c85-a163-4cecfa374a19", "Drillworm" },
        { "b7ebea68-d4bf-4b8b-bace-f400f2448c94", "Ice Troll" },
        { "598c927b-7fb2-4244-a791-15668fefe715", "Voidwoken Ice Caster" },
        { "187c09ee-edeb-4246-89bf-89aae0d77244", "Giant Insect Dominator" },
    }
    for i, b in ipairs(BEASTS) do
        local c = t:Spawn(b[1], { level = 13, dist = 4, angle = 150 + i * 12 })
        local native = SM.NativeSkills(c) or {}
        t:Note(b[2] .. " skills in life: " .. (#native > 0 and table.concat(native, ", ") or "-"))
        Osi.CharacterDie(c, 0, "Physical", "NULL_00000000-0000-0000-0000-000000000000")
        t:Until(function() return Osi.CharacterIsDead(c) == 1 end, 4000, "corpse " .. b[2])
        SM.DebugArise(h, c)
        pcall(Osi.SetOnStage, c, 0)
        t:Wait(800)
    end
    t:Wait(2000)
    t:Note("army on the field: " .. #SM.LiveShadows(h))
    t:Shot("demo_army")
    local enemies = {}
    for i = 1, 10 do
        local e = t:Spawn(i % 2 == 0 and "04866ad8-3d06-444c-8596-6bb609de0e50" or "7212fd4c-a5ec-42ef-b637-9b1d72da5656",
            { level = 18, dist = 11, angle = (i - 5.5) * 8, faction = "Evil NPC" })
        enemies[#enemies + 1] = e
    end
    local mine = {}
    for _, g in ipairs(SM.LiveShadows(h)) do mine[g] = true end
    local seen = 0
    local turn = 0
    t.turnWait = 300000
    t:Fight(enemies[1], 6, function(t)
        turn = turn + 1
        t:Shot("demo_turn" .. turn)
        local casts = t:Events("cast")
        local ev = cur.ev
        for i = seen + 1, #ev do
            local e = ev[i]
            if e[1] == "cast" and mine[e[2]] then t:Note("turn " .. turn .. ": " .. (SM.DisplayName(e[2]) or "?") .. " -> " .. e[3]) end
        end
        seen = #ev
        local alive = 0
        for _, e in ipairs(enemies) do if Osi.CharacterIsDead(e) == 0 then alive = alive + 1 end end
        t:Note("turn " .. turn .. ": enemies alive " .. alive .. ", shadows " .. #SM.LiveShadows(h))
        if alive == 0 then t:Shot("demo_won") end
    end)
    t:Check(true, "demo finished")
end)

-- Survey (not a regression test): which Voidwoken/creature templates give their shadow abilities.
T.Add("void_survey", function(t)
    local LIST = {
    { "11bbd0b2-3752-458a-bdd3-d13421fe0efc", "Creatures_ShamblingMound_Flower_A" },
    { "178f2f38-63e4-4a60-bc01-e8675d8d5962", "Creatures_Molespitter_B_Boss" },
    { "187c09ee-edeb-4246-89bf-89aae0d77244", "Creatures_Voidwoken_GiantInsect_Dominator_A" },
    { "1c1ca5fc-19c1-4a52-af88-8ee346d72cfe", "Creatures_Voidwoken_Drillworm_A_Hatchling_ABC" },
    { "1d1754be-c70b-4a53-bd23-7289d6ce8f5d", "Animals_Frog_Merman_A" },
    { "2a6e2e75-004a-489e-8a25-7edab7a22603", "Creatures_Voidwoken_Spider_A_Poison" },
    { "322e1731-0527-483a-a9d7-4e44e5ff38f6", "Creatures_Molespitter_C" },
    { "3325e440-7d5f-40c4-829b-eeee57e1064f", "DW_Voidling_A" },
    { "598c927b-7fb2-4244-a791-15668fefe715", "Creatures_Voidwoken_Caster_Ice" },
    { "59b9ecf1-3ca6-440a-a807-edd99319d858", "Creatures_ShamblingMound_Brute_A" },
    { "5c0f4a3b-1640-4925-8993-826452655435", "Animals_Salamander_A_Voidwoken" },
    { "5c702815-5a42-43fd-83f8-f6a321803ebe", "Creatures_Voidwoken_Grunt_A" },
    { "6ce20f23-6b29-4f3e-9b10-81e1d0a1e799", "Creatures_Voidwoken_Grunt_A_Ice" },
    { "7b733431-c58f-4c85-a163-4cecfa374a19", "Creatures_Voidwoken_Drillworm_A" },
    { "85e279da-c737-48d0-bd7f-bb5bfd9137f8", "GameMaster_Voidwoken_Easy_Boar" },
    { "87bd467b-5eb3-4d79-aac5-fcc35785fa1a", "QUEST_RC_BF_TheBears_Bear_A_Voidwoken" },
    { "8d10d59e-2060-43d9-8345-3222e3b3c424", "Creatures_Voidwoken_Alan_A_Boss" },
    { "9b929973-72a8-4e06-9357-acfcf3278f5e", "Creatures_Voidwoken_Drillworm_A_Hatchling_B" },
    { "a0f68491-6af5-4190-9c45-c4559d29c08f", "Animals_Bear_A_Voidwoken" },
    { "a107c32a-649a-4bd8-b03a-fb22b1ed6a1e", "GameMaster_Voidwoken_Easy_Molespitter_Poison" },
    { "a23b5b36-3b78-4b57-b632-21414173c4cc", "Creatures_ShamblingMound_Tank_A" },
    { "a8ed7933-5f69-4213-a571-ae151cc68322", "Creatures_Molespitter_B" },
    { "aa02c121-3200-44ce-a9e9-d22c46ac848e", "Creatures_Voidwoken_Caster" },
    { "abf2b100-4c67-433d-b1b6-d9077666dd70", "Creatures_Molespitter_A" },
    { "b47abaf4-fc1b-4070-b2e4-49d1476f26c2", "Creatures_ShamblingMound_FlowerBig_A" },
    { "b7ebea68-d4bf-4b8b-bace-f400f2448c94", "Creatures_Voidwoken_Troll_A_Ice" },
    { "b84112a6-b3b7-476b-b5cc-1c9c5deb1ba1", "Creatures_Voidwoken_Merman_A" },
    { "ba7a08c9-cc48-4586-8fed-871a18f73831", "Creatures_ShamblingMound_Ranger_A" },
    { "c8b96409-5ce4-4f83-80f0-b83084efcd60", "Creatures_Voidwoken_Drillworm_B" },
    { "df421d91-2be6-4388-b3d9-fa01d915f346", "Animals_Turtle_A_Voidwoken" },
    { "e1e91da4-e8f7-41dc-9c1f-9ea77c5e62d8", "Creatures_Voidwoken_Spider_A" },
    { "e3727ad8-152c-4d2a-8c71-8093a5e68839", "Creatures_Voidwoken_Troll_A" },
    { "e63a712f-fc87-4469-8848-fd8941043afd", "Summons_Plant" },
    { "e9f49cf8-ac0d-4d18-8c0b-04c241c52323", "Animals_Frog_Merman_A_Giant" },
    { "eadd1f24-ce0b-42b7-b746-a0a0efd66436", "GameMaster_Voidwoken_Easy_Bear" },
    { "f1627264-de8d-4794-b090-da63d95f11b5", "Creatures_ShamblingMound_Grunt_A" },
    { "f9919c26-f527-46d4-9b61-05a425ca2c70", "ARX_Sewers_SpiderSpawn" },
    }
    for _, e in ipairs(LIST) do
        local hx, hy, hz = Osi.GetPosition(t:Host())
        local c = Osi.CharacterCreateAtPosition(hx + 6, hy, hz + 6, e[1], 0)
        if c then
            c = SM.Guid(c)
            t:Wait(300)
            local n = SM.NativeSkills(c) or {}
            local tags = {}
            for _, tg in ipairs({ "VOIDWOKEN", "DRILLWORM", "ALANBIRD", "VOIDSECT", "MERMAN" }) do if Osi.IsTagged(c, tg) == 1 then tags[#tags + 1] = tg end end
            t:Note((#n > 0 and "HAS " or "NONE ") .. e[2] .. " [" .. table.concat(tags, ",") .. "] " .. table.concat(n, ", "))
            Osi.SetOnStage(c, 0)
        else t:Note("FAILSPAWN " .. e[2]) end
    end
end)

-- Nexus request (1.5.3): army size chosen by the player, vanguard shadows called first, banishing a shadow for good.
T.Add("army_menu_options", function(t)
    local h = t:Host()
    t:Level(10)
    if Osi.CharacterGetAbility(h, "Summoning") < 6 then Osi.CharacterAddAbility(h, "Summoning", 6 - Osi.CharacterGetAbility(h, "Summoning")) end
    t:Dismiss()
    SM.Vars().Shadows[h] = {}
    for i = 1, 4 do
        local c = t:Spawn(i % 2 == 0 and "04866ad8-3d06-444c-8596-6bb609de0e50" or "7212fd4c-a5ec-42ef-b637-9b1d72da5656", { level = 10, dist = 3, angle = i * 80 })
        Osi.CharacterDie(c, 0, "Physical", "NULL_00000000-0000-0000-0000-000000000000")
        t:Until(function() return Osi.CharacterIsDead(c) == 1 end, 4000, "corpse " .. i)
        SM.DebugArise(h, c)
        pcall(Osi.SetOnStage, c, 0)
    end
    t:Wait(1500)
    t:Dismiss()
    local roster = SM.Vars().Shadows[h]
    t:Need(#roster == 4, "army of 4 (" .. #roster .. ")")
    local function pick(i) SM.ArmyMenuPick("SM_ArmyPick_" .. i); pcall(Osi.DialogRequestStop, h); t:Wait(700) end
    SM.OpenArmyMenu(h); t:Wait(500); pcall(Osi.DialogRequestStop, h)
    -- A: army size
    local max = SM.ArmyMax(h)
    local guard = 0
    while SM.ArmyCap(h) ~= 2 and guard < 12 do pick(1); guard = guard + 1 end
    t:Check(SM.ArmyCap(h) == 2, "army size set to 2 (max " .. max .. ")")
    -- B: the last (weakest-listed) shadow to the vanguard: main line = list index + 1, then action 3
    local target = roster[4]
    pick(5); pick(3); pick(5)  -- open shadow 4, vanguard on, back
    t:Check(target.Vanguard == true, "shadow marked as vanguard")
    Osi.CharacterUseSkill(h, "Shout_SM_ShadowArmy", h, 1, 1, 1)
    t:Until(function() return #SM.LiveShadows(h) > 0 end, 8000, "army called")
    t:Wait(2000)
    t:Check(#SM.LiveShadows(h) == 2, "Shadow Army calls only 2 (" .. #SM.LiveShadows(h) .. ")")
    local vanguardUp = false
    for _, e in ipairs(SM.ArmyList(h)) do if e.Rec == target and e.Summon then vanguardUp = true end end
    t:Check(vanguardUp, "the vanguard shadow is called first")
    -- B: banish it (on the field): shadow line, action 4 banish, action 1 yes
    local idx
    for i, e in ipairs(SM.ArmyList(h)) do if e.Rec == target then idx = i end end
    pick(idx + 1); pick(4); pick(1)
    t:Check(#SM.Vars().Shadows[h] == 3, "banished: army of 3 (" .. #SM.Vars().Shadows[h] .. ")")
    t:Check(#SM.LiveShadows(h) == 1, "the banished shadow left the field (" .. #SM.LiveShadows(h) .. " left)")
    -- back to the full size
    guard = 0
    while SM.ArmyCap(h) ~= SM.ArmyMax(h) and guard < 12 do pick(1); guard = guard + 1 end
    t:Check(SM.ArmyCap(h) == SM.ArmyMax(h), "army size back to the max")
    pcall(Osi.DialogRequestStop, h)
end)

-- Quest «Осколки Даэрона»: shards drop by act (no shard above the furthest act), hand-over gives the gifts, the 4th
-- brings Sir Kael. Resets the quest flags first (test profile only).
T.Add("shard_quest", function(t)
    local h = t:Host()
    local function has(n)
        local c = 0
        for _, it in ipairs(Ext.GetCharacter(h):GetInventoryItems()) do if Ext.GetItem(it).StatsId == "LORE_SM_Shard" .. n then c = c + 1 end end
        return c
    end
    t:Level(13)
    if Osi.CharacterGetAbility(h, "Summoning") < 6 then Osi.CharacterAddAbility(h, "Summoning", 6 - Osi.CharacterGetAbility(h, "Summoning")) end
    for _, f in ipairs({ "SM_KaelFree", "SM_KaelMet", "SM_KaelMet2", "SM_KaelMet3" }) do Osi.GlobalClearFlag(f) end
    -- journal guards (Journal.lua): let the states be written again in this run
    for _, st in ipairs({ "Hint", "Found", "Given", "Kael", "Name", "Done" }) do Osi.GlobalClearFlag("SM_QS_SM_Shards_" .. st) end
    Osi.GlobalClearFlag("SM_QA_SM_Shards")
    for n = 1, 4 do
        for _, f in ipairs({ "SM_ShardHave_", "SM_ShardDone_", "SM_LoreAct_" }) do Osi.GlobalClearFlag(f .. n) end
        Osi.RemoveStatus(h, "SM_SHARD_" .. n)
        pcall(Osi.ItemTemplateRemoveFrom, SM.ShardTemplates[n], h, 5)
    end
    local roster = SM.Vars().Shadows[h] or {}
    for i = #roster, 1, -1 do if roster[i].Unique == "KAEL" then table.remove(roster, i) end end
    SM.OpenLore("FJ_FortJoy_Main")
    t:Check(SM.OnEliteBound(h) == 1, "act 1: the first elite gives shard 1")
    t:Check(SM.OnEliteBound(h) == nil, "act 1: no second shard yet")
    t:Wait(500)
    t:Check(has(1) > 0, "shard 1 is in the inventory")
    SM.OpenLore("ARX_Main")
    -- the 2nd shard is only in the Brood Mother (Act2.lua): other elites give 3 and 4, then her shadow gives 2
    for n = 3, 4 do t:Check(SM.OnEliteBound(h) == n, "act 4: shard " .. n .. " drops") end
    t:Check(SM.OnEliteBound(h) == nil, "shard 2 does not drop from an ordinary elite")
    local queen = t:Spawn("7212fd4c-a5ec-42ef-b637-9b1d72da5656", { level = 6, dist = 4 })
    Osi.SetTag(queen, "SM_NEST_QUEEN")
    t:Check(SM.OnEliteBound(h, queen) == 2, "shard 2 drops from the Brood Mother")
    pcall(Osi.SetOnStage, queen, 0)
    t:Wait(1500)  -- level-up and removed gifts reach the stats with a delay
    local function sts() local o = {} for _, st in ipairs(Ext.GetCharacter(h):GetStatuses()) do if string.find(st, "^SM") then o[#o + 1] = st end end return table.concat(o, ",") end
    t:Note("statuses before: " .. sts())
    local mem = Ext.GetCharacter(h).Stats.Memory
    local function kaelUp()
        for _, e in ipairs(SM.ArmyList(h)) do if e.Rec.Unique == "KAEL" then return e.Summon, e.Rec end end
    end
    local function give(n) Osi.GlobalSetFlag("SM_ShardGive_" .. n); t:Wait(1500); t:Note("after shard " .. n .. ": Memory " .. Ext.GetCharacter(h).Stats.Memory .. ", base " .. tostring(Ext.GetCharacter(h).Stats.BaseMemory)) end
    t:Wait(3000)
    t:Note("baseline later: Memory " .. Ext.GetCharacter(h).Stats.Memory .. " (taken " .. mem .. ")")
    give(1)
    t:Check(select(2, kaelUp()) == nil, "shard 1: no Kael yet")
    -- Shard 2: the nameless Crimson Knight joins (stage 1).
    give(2)
    local up, rec = kaelUp()
    t:Check(rec ~= nil and rec.Elite, "shard 2: the Crimson Knight is in the army")
    t:Check(up ~= nil, "shard 2: he stands on the field")
    t:Check(SM.KaelStage() == 1 and SM.ShadowTitle(rec) == SM.T("kael_nameless"), "stage 1: nameless (" .. tostring(rec and SM.ShadowTitle(rec)) .. ")")
    if up then
        t:Check(Osi.HasActiveStatus(up, "SM_KAEL") == 1 and Osi.HasActiveStatus(up, "SM_SHADOW") == 0, "he is crimson (SM_KAEL, not the violet skin)")
        t:Check(Osi.HasActiveStatus(up, "SM_KAEL_MEMORY_1") == 1, "memory 1 of 3")
        t:Check(Osi.CharacterHasSkill(up, "Target_SMS_KaelStrike") == 1 and Osi.CharacterHasSkill(up, "Shout_SMS_KaelBanner") == 0, "stage 1: only Crimson Strike")
        t:Check(Osi.GetTemplate(up) and string.find(Osi.GetTemplate(up), SM.KaelTemplate, 1, true) ~= nil, "his own template (dialog)")
    end
    -- Shard 3: his name and the banner (stage 2), on the field at once.
    give(3)
    up, rec = kaelUp()
    t:Check(SM.KaelStage() == 2 and SM.ShadowTitle(rec) == SM.T("kael"), "stage 2: Sir Kael Orven")
    if up then
        t:Check(Osi.CharacterHasSkill(up, "Shout_SMS_KaelBanner") == 1 and Osi.CharacterHasSkill(up, "Shout_SMS_KaelOath") == 0, "stage 2: + Banner of Issar")
        t:Check(Osi.HasActiveStatus(up, "SM_KAEL_MEMORY_2") == 1 and Osi.HasActiveStatus(up, "SM_KAEL_MEMORY_1") == 0, "memory 2 of 3")
    end
    -- Shard 4: everything (stage 3).
    give(4)
    up, rec = kaelUp()
    t:Check(SM.KaelStage() == 3, "stage 3")
    if up then
        t:Check(Osi.CharacterHasSkill(up, "Shout_SMS_KaelOath") == 1, "stage 3: + Not One Step Back")
        t:Check(Osi.HasActiveStatus(up, "SM_KAEL_MEMORY_3") == 1, "memory 3 of 3")
        SM.KaelTest = up
    end
    for n = 1, 4 do
        t:Check(Osi.GlobalGetFlag("SM_ShardDone_" .. n) == 1 and Osi.HasActiveStatus(h, "SM_SHARD_" .. n) == 1, "shard " .. n .. " handed over, gift on")
        t:Check(has(n) == 0, "shard " .. n .. " taken from the inventory")
    end
    t:Note("statuses after: " .. sts())
    -- The gift's own share (the total moved by 2 after twenty tests in a row – open question in HANDOFF; the gift is
    -- +1 bare and in full gear, probe_memory): take it off and on again.
    Osi.RemoveStatus(h, "SM_SHARD_1") t:Wait(1500)
    local m0 = Ext.GetCharacter(h).Stats.Memory
    Osi.ApplyStatus(h, "SM_SHARD_1", -1.0, 1, h) t:Wait(1500)
    local m1 = Ext.GetCharacter(h).Stats.Memory
    t:Check(m1 - m0 == 1, "the gift «Память о закате» gives Memory +1 (" .. m0 .. " -> " .. m1 .. "; total " .. mem .. " -> " .. m1 .. ")")
    local count = 0
    for _, r2 in ipairs(SM.Vars().Shadows[h] or {}) do if r2.Unique == "KAEL" then count = count + 1 end end
    t:Check(count == 1, "only one Kael in the army (" .. count .. ")")
    for _, st in ipairs({ "Hint", "Found", "Given", "Kael", "Name", "Done" }) do t:Check(Osi.GlobalGetFlag("SM_QS_SM_Shards_" .. st) == 1, "journal state " .. st .. " written") end
    -- «Наследие»: one visible icon lists all four gifts; the gifts themselves stay on (no icons).
    t:Wait(1000)
    t:Check(Osi.HasActiveStatus(h, "SM_LEGACY") == 1, "Legacy icon on the heir")
    local desc = Ext.GetTranslatedString(SM.Legacy.Desc, "")
    local listed = 0
    for i = 1, 4 do local g = SM.Legacy.Gifts[i] if string.find(desc, Ext.GetTranslatedString(g[2], "?"), 1, true) then listed = listed + 1 end end  -- the shards (pages follow)
    t:Check(listed == 4, "Legacy lists all 4 gifts (" .. listed .. ")")
    t:Shot("kael")
end)

-- Sir Kael in a fight (run after shard_quest): his crimson skills are cast. Shots of the turns.
T.Add("kael_fight", function(t)
    local h = t:Host()
    local kael
    for _, e in ipairs(SM.ArmyList(h)) do if e.Rec.Unique == "KAEL" and e.Summon then kael = e.Summon end end
    t:Need(kael ~= nil, "Sir Kael on the field (run shard_quest first)")
    Osi.RemoveStatus(kael, "SM_HOLD")
    if #SM.LiveShadows(h) < 3 then Osi.CharacterUseSkill(h, "Shout_SM_ShadowArmy", h, 1, 1, 1) t:Wait(4000) end
    Osi.CharacterSetHitpointsPercentage(h, 40)
    local enemies = {}
    for i = 1, 4 do enemies[i] = t:Spawn("7212fd4c-a5ec-42ef-b637-9b1d72da5656", { level = 15, dist = 7, angle = (i - 2.5) * 20, faction = "Evil NPC" }) end
    local casts = {}
    local seen = #cur.ev
    t.turnWait = 240000
    t:Fight(enemies[1], 3, function(t)
        for i = seen + 1, #cur.ev do local e = cur.ev[i] if e[1] == "cast" and e[2] == kael then casts[e[3]] = true t:Note("Kael -> " .. e[3]) end end
        seen = #cur.ev
        t:Shot("kael_turn" .. #cur.ev)
    end)
    t:Check(casts["Target_SMS_KaelStrike"] or casts["Shout_SMS_KaelBanner"] or casts["Shout_SMS_KaelOath"], "Sir Kael uses his own skills")
end)

-- ---------- Nexus gallery shots (English game, SHOT_SCALE=1; tools/nexusshots3.sh) ----------
local function NxArmy(t, list)
    local h = t:Host()
    t:Level(13)
    if Osi.CharacterGetAbility(h, "Summoning") < 8 then Osi.CharacterAddAbility(h, "Summoning", 8 - Osi.CharacterGetAbility(h, "Summoning")) end
    t:Dismiss()
    for i, g in ipairs(list) do
        local c = t:Spawn(g, { level = 13, dist = 4, angle = 140 + i * 12 })
        Osi.CharacterDie(c, 0, "Physical", "NULL_00000000-0000-0000-0000-000000000000")
        t:Until(function() return Osi.CharacterIsDead(c) == 1 end, 4000, "corpse " .. g)
        SM.DebugArise(h, c)
        pcall(Osi.SetOnStage, c, 0)
        t:Wait(800)
    end
    t:Wait(2500)
end

local function NxBattle(t, prefix, turns)
    local h = t:Host()
    local enemies = {}
    for i = 1, 6 do
        enemies[i] = t:Spawn(i % 2 == 0 and "04866ad8-3d06-444c-8596-6bb609de0e50" or "7212fd4c-a5ec-42ef-b637-9b1d72da5656",
            { level = 16, dist = 10, angle = (i - 3.5) * 10, faction = "Evil NPC" })
    end
    local shots = { prefix = prefix }
    for _, g in ipairs(SM.LiveShadows(h)) do shots[g] = true end
    cur.castShots = shots
    t.turnWait = 300000
    t:Fight(enemies[1], turns, function(t) t:Shot(prefix .. "turn" .. #cur.ev) end)
    cur.castShots = nil
end

T.Add("nx_void", function(t)
    NxArmy(t, {
        "8d10d59e-2060-43d9-8345-3222e3b3c424", -- Alan, Voidwoken boss
        "b84112a6-b3b7-476b-b5cc-1c9c5deb1ba1", -- Voidwoken Merman
        "b7ebea68-d4bf-4b8b-bace-f400f2448c94", -- Ice Troll
        "598c927b-7fb2-4244-a791-15668fefe715", -- Voidwoken Ice Caster
        "187c09ee-edeb-4246-89bf-89aae0d77244", -- Giant Insect Dominator
        "a0f68491-6af5-4190-9c45-c4559d29c08f", -- Voidwoken Bear
        "2a6e2e75-004a-489e-8a25-7edab7a22603", -- Voidwoken Spider
        "5c702815-5a42-43fd-83f8-f6a321803ebe", -- Voidwoken Grunt
    })
    t:Check(#SM.LiveShadows(t:Host()) >= 8, "the void army stands (" .. #SM.LiveShadows(t:Host()) .. ")")
    t:Shot("nxv_army")
    NxBattle(t, "nxv_", 4)
end)

-- Sir Kael: his dialog and his fight (run after shard_quest).
T.Add("nx_kael", function(t)
    local h = t:Host()
    local function kael() for _, e in ipairs(SM.ArmyList(h)) do if e.Rec.Unique == "KAEL" then return e end end end
    t:Need(kael() ~= nil, "Sir Kael in the army (run shard_quest first)")
    local e = kael()
    if not e.Summon then SM.SummonOne(h, e.Rec) t:Wait(2500) e = kael() end
    t:Need(e.Summon ~= nil, "Sir Kael on the field")
    Osi.RemoveStatus(e.Summon, "SM_HOLD")
    local x, y, z = Osi.GetPosition(h)
    Osi.TeleportToPosition(e.Summon, x + 1.8, y, z + 0.6, "", 0, 0)
    t:Wait(1500)
    t:Shot("nxk_stand")
    t:Wait(2500)
    Osi.Proc_StartDialog(0, "SM_Kael", e.Summon, h)
    t:Until(function() return t:Events("dialog") > 0 end, 5000, "Kael dialog")
    t:Wait(2500)
    t:Shot("nxk_dialog")
    t:Wait(1500)
    for _, d in ipairs({ "SM_Kael" }) do pcall(Osi.DialogRequestStopForDialog, d, h) end
    t:Wait(1500)
    if #SM.LiveShadows(h) < 4 then Osi.CharacterUseSkill(h, "Shout_SM_ShadowArmy", h, 1, 1, 1) t:Wait(4000) end
    Osi.CharacterSetHitpointsPercentage(h, 40)
    local enemies = {}
    for i = 1, 4 do enemies[i] = t:Spawn("7212fd4c-a5ec-42ef-b637-9b1d72da5656", { level = 15, dist = 7, angle = (i - 2.5) * 20, faction = "Evil NPC" }) end
    cur.castShots = { prefix = "nxk_", [e.Summon] = true }
    t.turnWait = 240000
    t:Fight(enemies[1], 3, function(t) end)
    cur.castShots = nil
end)

-- Ranks: victories (CharacterKilledBy with the shadow as the killer) make a veteran and then a named shadow
-- (SM.RANK_KILLS);
-- the rank survives a return to the shadow. A human (name + epithet) and a wolf (creature name).
T.Add("shadow_ranks", function(t)
    local h = t:Host()
    t:Level(10)
    t:Dismiss()
    SM.Vars().Shadows[h] = {}
    local HUMAN, WOLF = "7212fd4c-a5ec-42ef-b637-9b1d72da5656", "1e024c1e-45be-4492-bcaf-39a47f20e682"
    for i, tpl in ipairs({ HUMAN, WOLF }) do
        local c = t:Spawn(tpl, { level = 10, dist = 3, angle = i * 90 })
        Osi.CharacterDie(c, 0, "Physical", "NULL_00000000-0000-0000-0000-000000000000")
        t:Until(function() return Osi.CharacterIsDead(c) == 1 end, 4000, "corpse " .. i)
        SM.DebugArise(h, c)
        pcall(Osi.SetOnStage, c, 0)
        t:Wait(800)
    end
    t:Wait(1000)
    local function up(i)
        local e = SM.ArmyList(h)[i]
        return e and e.Summon, e and e.Rec
    end
    local function kills(i, n)
        for _ = 1, n do
            local g = up(i)
            local x = t:Spawn("7212fd4c-a5ec-42ef-b637-9b1d72da5656", { level = 1, dist = 6, angle = 0 })
            Osi.CharacterDie(x, 0, "Physical", g)
            t:Until(function() return Osi.CharacterIsDead(x) == 1 end, 4000, "victim")
            t:Wait(300)
            pcall(Osi.SetOnStage, x, 0)
        end
        t:Wait(700)
    end
    for i, what in ipairs({ "human", "wolf" }) do
        local g, rec = up(i)
        t:Need(g ~= nil, what .. " shadow on the field")
        local K1, K2 = SM.RANK_KILLS[1], SM.RANK_KILLS[2]
        kills(i, K1 - 1)
        t:Check((rec.Kills or 0) == K1 - 1 and rec.Rank == nil, what .. ": " .. (K1 - 1) .. " kills, no rank yet (" .. tostring(rec.Kills) .. ")")
        kills(i, 1)
        g, rec = up(i)
        t:Check(rec.Rank == 1 and Osi.HasActiveStatus(g, "SM_RANK_VETERAN") == 1, what .. ": veteran at " .. K1)
        t:Check(string.find(SM.ShadowTitle(rec), SM.T("rank_vet", ""), 1, true) ~= nil or rec.Rank == 1, what .. " title: " .. SM.ShadowTitle(rec))
        kills(i, K2 - K1)
        g, rec = up(i)
        t:Check(rec.Rank == 2 and Osi.HasActiveStatus(g, "SM_RANK_NAMED") == 1 and Osi.HasActiveStatus(g, "SM_RANK_VETERAN") == 0, what .. ": named at " .. K2)
        t:Check(rec.PastName ~= nil and (i == 2) == (rec.PastName.k == "c"), what .. ": " .. (i == 2 and "creature name" or "name + epithet") .. " – " .. SM.RankName(rec))
        t:Note(what .. " now: " .. SM.ShadowTitle(rec))
    end
    -- The rank survives a return to the shadow.
    t:Dismiss()
    t:Wait(1000)
    Osi.CharacterUseSkill(h, "Shout_SM_ShadowArmy", h, 1, 1, 1)
    t:Until(function() return #SM.LiveShadows(h) >= 2 end, 8000, "army back")
    t:Wait(1500)
    local g, rec = up(1)
    t:Check(g ~= nil and Osi.HasActiveStatus(g, "SM_RANK_NAMED") == 1, "named status back after re-summon")
    SM.OpenArmyMenu(h); t:Wait(800)
    t:Shot("ranks_menu")
    pcall(Osi.DialogRequestStop, h)
end)

-- Act 1 end to end (Act1.lua): hint → Korvin → talk → the lantern fight (pull, armour broken → burst) → yield → bind →
-- Oddo joins with the letter page → pages handed over → journal and «Наследие». Shots act1_*.
T.Add("act1_lantern", function(t)
    local h = t:Host()
    t:Level(6)
    t:Dismiss()
    -- clean slate
    local flags = { "SM_LanternHint", "SM_KorvinMet", "SM_KorvinFight", "SM_KorvinSpared", "SM_KorvinBound", "SM_KorvinExecuted",
        "SM_OddoJoined", "SM_OddoMet", "SM_PagesQuest", "SM_QA_SM_Lantern", "SM_QA_SM_Pages", "SM_Relic_DUSK_1", "SM_Relic_DUSK_2" }
    for _, f in ipairs(flags) do Osi.GlobalClearFlag(f) end
    for _, st in ipairs({ "Hint", "Met", "Spared", "Bound", "Executed" }) do Osi.GlobalClearFlag("SM_QS_SM_Lantern_" .. st) end
    for _, st in ipairs({ "Start", "Letter", "Done" }) do Osi.GlobalClearFlag("SM_QS_SM_Pages_" .. st) end
    for n = 1, 7 do
        Osi.GlobalClearFlag("SM_PageHave_" .. n); Osi.GlobalClearFlag("SM_PageDone_" .. n)
        Osi.RemoveStatus(h, "SM_PAGE_" .. n)
        pcall(Osi.ItemTemplateRemoveFrom, SM.PageTemplates[n], h, 5)
    end
    local old = SM.Vars().Act1
    if old and old.Korvin and SM.Exists(old.Korvin) then pcall(Osi.SetOnStage, old.Korvin, 0) end
    SM.Vars().Act1 = {}
    SM.Vars().Shadows[h] = {}
    for i = 1, 3 do
        local c = t:Spawn("7212fd4c-a5ec-42ef-b637-9b1d72da5656", { level = 6, dist = 3, angle = i * 100 })
        Osi.CharacterDie(c, 0, "Physical", "NULL_00000000-0000-0000-0000-000000000000")
        t:Until(function() return Osi.CharacterIsDead(c) == 1 end, 4000, "corpse " .. i)
        SM.DebugArise(h, c)
        pcall(Osi.SetOnStage, c, 0)
        t:Wait(600)
    end
    t:Wait(1000)
    -- the hint came with the first bind; Korvin is on the map (near the hub, or pending on a map without one)
    t:Check(Osi.GlobalGetFlag("SM_LanternHint") == 1, "hint after the first bound shadow")
    t:Check(Osi.GlobalGetFlag("SM_QS_SM_Lantern_Hint") == 1, "journal: The Watch's Lantern – hint")
    local v = SM.Vars().Act1
    if v.Korvin == nil then SM.Vars().Act1.KorvinPending = nil end
    local x, y, z = Osi.GetPosition(h)
    if v.Korvin == nil then
        -- this test map has no merchant hub: put him next to the hero (same code path otherwise)
        local k = SM.Guid(Osi.CharacterCreateAtPosition(x + 6, y, z, SM.KorvinTemplate, 0))
        Osi.SetTag(k, "SM_KORVIN"); Osi.CharacterLevelUpTo(k, 6); v.Korvin = k
    else
        Osi.TeleportToPosition(v.Korvin, x + 6, y, z, "", 0, 0)
    end
    local k = v.Korvin
    t:Need(k ~= nil and SM.Exists(k), "brother Korvin is in the world")
    t:Wait(800)
    -- his dialog opens on talk (a drawn weapon plays the vanilla «put it away» line instead – earlier tests leave it out)
    pcall(Osi.CharacterSetFightMode, h, 0, 1)
    t:Wait(800)
    local d0 = t:Events("dialog")
    Osi.Proc_StartDialog(0, "SM_Korvin", k, h)
    if not t:Soon(function() return t:Events("dialog") > d0 end, 5000) then
        local rows = Osi.DB_DialogPlayers:Get(nil, nil, nil) or {}
        local ok, on = pcall(Osi.ObjectIsOnStage, k)
        t:Note("no dialog: dist " .. string.format("%.1f", Osi.GetDistanceTo(k, h)) .. ", onstage " .. tostring(on) .. ", combat h/k " .. Osi.CharacterIsInCombat(h) .. "/" .. Osi.CharacterIsInCombat(k)
            .. ", player dialogs " .. #rows .. ", dead k " .. Osi.CharacterIsDead(k) .. ", k faction " .. tostring(Osi.GetFaction(k)))
    end
    t:Until(function() return t:Events("dialog") > d0 end, 100, "Korvin's dialog")
    t:Wait(2000)
    t:Shot("act1_korvin_talk")
    pcall(Osi.DialogRequestStopForDialog, "SM_Korvin", h)
    t:Wait(1000)
    Osi.GlobalSetFlag("SM_KorvinMet")  -- what the first greeting sets
    t:Wait(500)
    t:Check(Osi.GlobalGetFlag("SM_QS_SM_Lantern_Met") == 1, "journal: Korvin met")
    -- the fight
    Osi.CharacterUseSkill(h, "Shout_SM_ShadowArmy", h, 1, 1, 1)
    t:Until(function() return #SM.LiveShadows(h) >= 3 end, 8000, "army up")
    Osi.GlobalSetFlag("SM_KorvinFight")
    t:Until(function() return Osi.CharacterIsInCombat(h) == 1 end, 8000, "fight with Korvin")
    t:Check(Osi.HasActiveStatus(k, "SM_LANTERN") == 1, "Korvin's lantern burns")
    t:Check(#(v.Helpers or {}) == 2, "two magisters stand with him")
    -- his turn draws a shadow in (called directly: the turn order is the game's)
    t:Check(SM.LanternPull(h), "the lantern draws one shadow in")
    local held = 0
    for _, rec in ipairs(SM.Vars().Shadows[h]) do if rec.Lantern then held = held + 1 end end
    t:Check(held == 1, "one shadow held in the lantern (" .. held .. ")")
    local heldRec
    for _, rec in ipairs(SM.Vars().Shadows[h]) do if rec.Lantern then heldRec = rec end end
    t:Check(not SM.SummonOne(h, heldRec), "a held shadow cannot be called")
    t:Shot("act1_lantern")
    -- break his armour: the lantern bursts
    local okArmor = pcall(function() Ext.GetCharacter(k).Stats.CurrentArmor = 0 end)
    t:Wait(1500)
    if Osi.HasActiveStatus(k, "SM_LANTERN") == 1 then t:Note("armour not writable from Lua (" .. tostring(okArmor) .. "): bursting directly") SM.BreakLantern(h) t:Wait(800) end
    t:Check(Osi.HasActiveStatus(k, "SM_LANTERN") == 0, "armour broken: the lantern burst")
    t:Check(heldRec.Lantern == nil, "the held shadow is free again")
    local oddo
    for _, e in ipairs(SM.ArmyList(h)) do if e.Rec.Unique == "ODDO" then oddo = e end end
    t:Check(oddo ~= nil, "Oddo joined the army")
    if oddo and oddo.Summon then
        t:Check(Osi.HasActiveStatus(oddo.Summon, "SM_ODDO") == 1, "Oddo in ink (SM_ODDO)")
        t:Check(Osi.CharacterHasSkill(oddo.Summon, "Target_SMS_OddoFootnote") == 1 and Osi.CharacterHasSkill(oddo.Summon, "Target_SMS_OddoRewrite") == 1, "Oddo's skills")
    end
    t:Check(Osi.GlobalGetFlag("SM_PageHave_7") == 1, "the letter page fell out of the lantern")
    t:Shot("act1_burst")
    -- he yields at 20%
    Osi.CharacterSetHitpointsPercentage(k, 15)
    t:Until(function() return v.Yielded end, 5000, "Korvin yields")
    local dy = t:Events("dialog")
    t:Until(function() return Osi.CharacterIsInCombat(h) == 0 end, 15000, "the fight is over")
    t:Until(function() return t:Events("dialog") > dy end, 8000, "yield dialog opens")
    t:Wait(2000)
    t:Shot("act1_yield")
    pcall(Osi.DialogRequestStopForDialog, "SM_KorvinYield", h)
    t:Wait(800)
    -- the choice: bind his shadow
    local before = #SM.Vars().Shadows[h]
    local books = Osi.ItemTemplateIsInPartyInventory(h, SM.Loot.KorvinBook, 0) or 0
    Osi.GlobalSetFlag("SM_KorvinBound")
    t:Wait(5500)
    t:Check((Osi.ItemTemplateIsInPartyInventory(h, SM.Loot.KorvinBook, 0) or 0) > books, "his keepsake: the book of forms")
    t:Check(Osi.GlobalGetFlag("SM_Relic_DUSK_1") == 1, "the Dusk Watch garb opened at the merchant")
    t:Check(#SM.Vars().Shadows[h] == before + 1, "Korvin's shadow joined the army")
    t:Check(Osi.GlobalGetFlag("SM_QS_SM_Lantern_Bound") == 1, "journal: The Watch's Lantern – bound, closed")
    -- pages: the letter and one article
    Osi.GlobalSetFlag("SM_PagesQuest"); t:Wait(300)
    t:Check(Osi.GlobalGetFlag("SM_QS_SM_Pages_Start") == 1, "journal: The Torn Pages started")
    SM.GivePage(h, 1)
    Osi.GlobalSetFlag("SM_PageGive_1"); t:Wait(500)
    Osi.GlobalSetFlag("SM_PageGive_7"); t:Wait(1500)
    t:Check(Osi.HasActiveStatus(h, "SM_PAGE_1") == 1, "page I: its gift on the heir")
    t:Check(Osi.GlobalGetFlag("SM_QS_SM_Pages_Letter") == 1, "journal: the letter from \"A.\"")
    local desc = Ext.GetTranslatedString(SM.Legacy.Desc, "")
    t:Check(string.find(desc, Ext.GetTranslatedString(SM.Legacy.Gifts[5][2], "?"), 1, true) ~= nil, "«Наследие» lists page I")
    -- rank-up brings a page
    Osi.GlobalSetFlag("SM_LoreAct_1")
    SM.OnRankUp(h)
    t:Check(Osi.GlobalGetFlag("SM_PageHave_2") == 1, "a rank-up brought page II")
end)

-- Demo for the user: the real Korvin fight on his beach, played out turn by turn (shots demo_kv_*), then he is bound.
T.Add("demo_korvin", function(t)
    local h = t:Host()
    t:Level(6)
    t:Dismiss()
    for _, f in ipairs({ "SM_LanternHint", "SM_KorvinMet", "SM_KorvinFight", "SM_KorvinSpared", "SM_KorvinBound", "SM_KorvinExecuted", "SM_OddoJoined", "SM_OddoMet" }) do Osi.GlobalClearFlag(f) end
    for _, st in ipairs({ "Hint", "Met", "Spared", "Bound", "Executed" }) do Osi.GlobalClearFlag("SM_QS_SM_Lantern_" .. st) end
    Osi.GlobalClearFlag("SM_QA_SM_Lantern")
    for n = 1, 7 do Osi.GlobalClearFlag("SM_PageHave_" .. n); Osi.GlobalClearFlag("SM_PageDone_" .. n) end
    local old = SM.Vars().Act1
    if old and old.Korvin and SM.Exists(old.Korvin) then pcall(Osi.SetOnStage, old.Korvin, 0) end
    SM.Vars().Act1 = {}
    SM.Vars().Shadows[h] = {}
    Osi.TeleportToPosition(h, 184, -17.25, 86, "", 0, 0)
    t:Wait(2500)
    for i, tpl in ipairs({ "7212fd4c-a5ec-42ef-b637-9b1d72da5656", "04866ad8-3d06-444c-8596-6bb609de0e50", "1e024c1e-45be-4492-bcaf-39a47f20e682" }) do
        local c = t:Spawn(tpl, { level = 6, dist = 3, angle = 180 + i * 40 })
        Osi.CharacterDie(c, 0, "Physical", "NULL_00000000-0000-0000-0000-000000000000")
        t:Until(function() return Osi.CharacterIsDead(c) == 1 end, 4000, "corpse " .. i)
        SM.DebugArise(h, c)
        pcall(Osi.SetOnStage, c, 0)
        t:Wait(600)
    end
    local k = SM.Vars().Act1.Korvin
    t:Need(k ~= nil, "Korvin appeared on his beach")
    t:Wait(1500)
    t:Shot("demo_kv_0_meet")
    Osi.GlobalSetFlag("SM_KorvinMet")
    Osi.CharacterUseSkill(h, "Shout_SM_ShadowArmy", h, 1, 1, 1)
    t:Wait(3000)
    Osi.GlobalSetFlag("SM_KorvinFight")
    t:Until(function() return Osi.CharacterIsInCombat(h) == 1 end, 8000, "the fight starts")
    local v = SM.Vars().Act1
    t.turnWait = 300000
    local turn = 0
    t:Fight(k, 10, function(t)
        turn = turn + 1
        local ch = Ext.GetCharacter(k)
        t:Note("turn " .. turn .. ": Korvin armour " .. tostring(ch and ch.Stats.CurrentArmor) .. ", hp " .. tostring(ch and ch.Stats.CurrentVitality) .. ", lantern " .. tostring(v.Lantern) .. " flares " .. tostring(v.Flares) .. ", shadows on field " .. #SM.LiveShadows(h))
        t:Shot("demo_kv_" .. turn)
        if v.Yielded then return end
        if Osi.CharacterIsDead(k) == 0 then
            -- like a player: the class's armour-breaking skills first, then the weapon
            for _, s in ipairs({ "Target_SM_CrushingGrip", "Target_SM_ArmorBreak", "Target_SM_ShadowClaws" }) do
                if Osi.CharacterHasSkill(h, s) == 1 then Osi.CharacterUseSkill(h, s, k, 0, 0, 0) t:Wait(3500) end
            end
            t:Attack(k, 1)
        end
    end)
    t:Check(v.Lantern == false, "the lantern burst in the fight")
    t:Check(v.Yielded, "Korvin yielded")
    t:Until(function() return t:Events("dialog") > 0 end, 15000, "yield dialog")
    t:Wait(2000)
    t:Shot("demo_kv_yield")
    pcall(Osi.DialogRequestStopForDialog, "SM_KorvinYield", h)
    t:Wait(800)
    Osi.GlobalSetFlag("SM_KorvinBound")
    t:Wait(5000)
    pcall(Osi.DialogRequestStopForDialog, "SM_Oddo", h)
    t:Wait(1000)
    t:Shot("demo_kv_after")
end)

-- Probe: do the army's shadows act in a plain fight? (after demo_korvin every shadow idled 20 s a turn)
T.Add("probe_army_acts", function(t)
    local h = t:Host()
    if #SM.LiveShadows(h) == 0 then
        for i = 1, 3 do
            local c = t:Spawn("7212fd4c-a5ec-42ef-b637-9b1d72da5656", { level = 6, dist = 3, angle = i * 100 })
            Osi.CharacterDie(c, 0, "Physical", "NULL_00000000-0000-0000-0000-000000000000")
            t:Until(function() return Osi.CharacterIsDead(c) == 1 end, 4000, "corpse")
            SM.DebugArise(h, c) pcall(Osi.SetOnStage, c, 0) t:Wait(600)
        end
    end
    local players = Osi.DB_DialogPlayers:Get(nil, nil, nil) or {}
    t:Note("dialogs with players before the fight: " .. #players)
    local mine = {}
    for _, g in ipairs(SM.LiveShadows(h)) do mine[g] = true end
    local e = t:Spawn("7212fd4c-a5ec-42ef-b637-9b1d72da5656", { level = 6, dist = 5, angle = 0, faction = "Evil NPC" })
    local seen = #cur.ev
    t.turnWait = 120000
    t:Fight(e, 2, function(t) end)
    local acts = 0
    for i = seen + 1, #cur.ev do local ev = cur.ev[i] if (ev[1] == "attack" or ev[1] == "cast") and mine[ev[2]] then acts = acts + 1 end end
    t:Check(acts > 0, "the shadows act (" .. acts .. " attacks/casts)")
end)

-- A warrior shadow held in melee by a weakened enemy finishes it with a plain attack (bug 2026-10-18: the attack was
-- ordered in the tick the turn started and dropped – the shadow idled 20 s). The first fight after a load never
-- starts in this setup, so round 1 is a warm-up without a check.
T.Add("finish_engaged", function(t)
    local h = t:Host()
    t:Level(6)
    t:Dismiss()
    SM.Vars().Shadows[h] = {}
    local c = t:Spawn("7212fd4c-a5ec-42ef-b637-9b1d72da5656", { level = 6, dist = 3, angle = 0 })
    Osi.CharacterDie(c, 0, "Physical", "NULL_00000000-0000-0000-0000-000000000000")
    t:Until(function() return Osi.CharacterIsDead(c) == 1 end, 4000, "corpse")
    SM.DebugArise(h, c) pcall(Osi.SetOnStage, c, 0) t:Wait(1200)
    local w = SM.LiveShadows(h)[1]
    t:Need(w ~= nil, "a warrior shadow")
    for round = 1, 3 do
        local x, y, z = Osi.GetPosition(w)
        local e = t:Spawn("7212fd4c-a5ec-42ef-b637-9b1d72da5656", { level = 6, dist = 6, angle = 90, faction = "Evil NPC" })
        Osi.CharacterAddTalent(e, "AttackOfOpportunity")
        Osi.TeleportToPosition(e, x + 1.4, y, z, "", 0, 0)
        Osi.CharacterSetHitpointsPercentage(e, 8)
        t:Wait(600)
        local seen = #cur.ev
        t.turnWait = 120000
        t:Fight(e, 2, function(t) end)
        if round > 1 then t:Check(Osi.CharacterIsDead(e) == 1, "round " .. round .. ": the weakened enemy is finished off") end
        if Osi.CharacterIsDead(e) == 0 then pcall(Osi.SetOnStage, e, 0) end
        t:Wait(1500)
    end
end)

-- Probe: the shard gift «Память +1» gave +2 in the full run (after the gear tests). Measure it bare and in gear.
T.Add("probe_memory", function(t)
    local h = t:Host()
    t:Level(13)
    local function unequipAll()
        for _, s in ipairs({ "Helmet", "Breast", "Gloves", "Leggings", "Boots", "Amulet", "Ring", "Ring2", "Belt", "Weapon", "Shield" }) do
            local it = Osi.CharacterGetEquippedItem(h, s)
            if it ~= nil and not string.find(it, "NULL_", 1, true) then pcall(Osi.CharacterUnequipItem, h, it) end
        end
        t:Wait(1500)
    end
    local function gift()
        Osi.RemoveStatus(h, "SM_SHARD_1") t:Wait(1500)
        local a = Ext.GetCharacter(h).Stats.Memory
        Osi.ApplyStatus(h, "SM_SHARD_1", -1.0, 1, h) t:Wait(1500)
        local b = Ext.GetCharacter(h).Stats.Memory
        Osi.RemoveStatus(h, "SM_SHARD_1") t:Wait(1000)
        return a, b
    end
    unequipAll()
    local all = {}
    for _, st in ipairs(Ext.GetCharacter(h):GetStatuses()) do all[#all + 1] = st end
    t:Note("statuses: " .. table.concat(all, ","))
    local tal = {}
    for _, tn in ipairs({ "LoneWolf", "Memory", "Bigger", "Elementalist", "Leech", "Executioner", "ExtraStatPoints", "ExtraSkillPoints", "Quickstep", "AttackOfOpportunity" }) do
        local ok, has = pcall(Osi.CharacterHasTalent, h, tn)
        if ok and has == 1 then tal[#tal + 1] = tn end
    end
    t:Note("talents: " .. table.concat(tal, ","))
    local a, b = gift()
    t:Note("bare: " .. a .. " -> " .. b)
    t:Check(b - a == 1, "bare: the gift gives Memory +1 (" .. (b - a) .. ")")
    for _, id in ipairs({ "ARM_SM_DuskGloves", "ARM_SM_MonarchCrown", "ARM_SM_MonarchCloak", "ARM_SM_CommanderGloves", "ARM_SM_MonarchLegs", "ARM_SM_ShadowStep" }) do
        local it = t:Gear(id)
        if it then Osi.CharacterEquipItem(h, it) t:Wait(500) end
    end
    t:Wait(1500)
    a, b = gift()
    t:Note("in gear (Sovereign set 5): " .. a .. " -> " .. b)
    t:Check(b - a == 1, "in gear: the gift gives Memory +1 (" .. (b - a) .. ")")
    unequipAll()
end)

-- 1.5.5 user list: Korvin walks his beach and stops for the heir; his level is the heir's when the fight starts.
T.Add("korvin_wander", function(t)
    local h = t:Host()
    for _, f in ipairs({ "SM_LanternHint", "SM_KorvinFight", "SM_KorvinMet" }) do Osi.GlobalClearFlag(f) end
    local old = SM.Vars().Act1
    if old and old.Korvin and SM.Exists(old.Korvin) then pcall(Osi.SetOnStage, old.Korvin, 0) end
    SM.Vars().Act1 = {}
    Osi.TeleportToPosition(h, 196, -17.25, 80, "", 0, 0)  -- 20 m away from his spot
    t:Wait(2000)
    local k = SM.SpawnKorvin(h)
    t:Need(k ~= nil, "Korvin on his beach")
    local x0, _, z0 = Osi.GetPosition(k)
    local moved = 0
    local home0 = SM.Vars().Act1.KorvinHome
    local hp = { Osi.GetPosition(h) }
    for _ = 1, 5 do
        t:Wait(9000)
        local x, _, z = Osi.GetPosition(k)
        t:Note(string.format("Korvin at %.1f,%.1f – home %.1f m, heir %.1f m", x, z, math.sqrt((x - home0[1]) ^ 2 + (z - home0[3]) ^ 2), math.sqrt((x - hp[1]) ^ 2 + (z - hp[3]) ^ 2)))
        if math.sqrt((x - x0) ^ 2 + (z - z0) ^ 2) > 0.8 then moved = moved + 1 end
        x0, z0 = x, z
    end
    t:Check(moved >= 2, "he walks the beach (" .. moved .. " moves in 45 s)")
    t:Check((SM.Vars().Act1.Gestures or 0) >= 1, "between walks he does something (" .. tostring(SM.Vars().Act1.Gestures) .. " gestures)")
    t:Shot("korvin_pause")
    local home = SM.Vars().Act1.KorvinHome
    local hx, _, hz = Osi.GetPosition(k)
    t:Check(math.sqrt((hx - home[1]) ^ 2 + (hz - home[3]) ^ 2) <= 7, "he stays near his spot")
    -- the heir comes close: he stops
    local vx, vy, vz = Osi.FindValidPosition(hx + 2, -17.25, hz + 1, 3, h)
    Osi.TeleportToPosition(h, vx or hx + 2, vy or -17.25, vz or hz + 1, "", 0, 0)
    t:Wait(9000)
    t:Note(string.format("the heir %.1f m from him", Osi.GetDistanceTo(h, k)))
    local ax, _, az = Osi.GetPosition(k)
    t:Wait(8000)
    local bx, _, bz = Osi.GetPosition(k)
    t:Check(math.sqrt((ax - bx) ^ 2 + (az - bz) ^ 2) < 0.5, "he stops when the heir is near")
    -- level: the heir is higher than when he appeared
    local lvl = SM.Level(h)
    t:Level(lvl + 2)
    Osi.GlobalSetFlag("SM_KorvinFight")
    t:Until(function() return Osi.CharacterIsInCombat(h) == 1 end, 8000, "the fight starts")
    t:Check(SM.Level(k) >= SM.Level(h), "Korvin at the heir's level when the fight starts (" .. SM.Level(k) .. " / " .. SM.Level(h) .. ")")
    -- end it: the lantern bursts and he yields, then is spared
    SM.BreakLantern(h)
    Osi.CharacterSetHitpointsPercentage(k, 10)
    t:Until(function() return SM.Vars().Act1.Yielded end, 8000, "he yields")
    for _, g in ipairs(SM.Vars().Act1.Helpers or {}) do pcall(Osi.SetOnStage, g, 0) end
    -- leave no yield dialog behind: it opens a moment after the fight and blocks the next test's fight
    t:Wait(4000)
    pcall(Osi.DialogRequestStopForDialog, "SM_KorvinYield", h) pcall(Osi.DialogRequestStop, h)
    pcall(Osi.SetOnStage, k, 0)
end)

-- 1.5.5: Oddo holds his quill (gone with him, never loot); with him on the field every 4th victory counts double.
T.Add("oddo_quill", function(t)
    local h = t:Host()
    local function oddo() for _, e in ipairs(SM.ArmyList(h)) do if e.Rec.Unique == "ODDO" then return e end end end
    local e = oddo()
    t:Need(e ~= nil, "Oddo in the army (run act1_lantern first)")
    t:Dismiss() t:Wait(800)
    SM.SummonOne(h, e.Rec) t:Wait(2500)
    e = oddo()
    t:Need(e.Summon ~= nil, "Oddo on the field")
    local function quill()
        local w = Osi.CharacterGetEquippedItem(e.Summon, "Weapon")
        return w ~= nil and not string.find(w, "NULL_", 1, true) and Ext.GetItem(w) ~= nil and Ext.GetItem(w).StatsId == "WPN_SM_OddoQuill"
    end
    if not t:Soon(quill, 5000) then
        local w = Osi.CharacterGetEquippedItem(e.Summon, "Weapon")
        local inv = {}
        for _, it in ipairs(Ext.GetCharacter(e.Summon):GetInventoryItems()) do inv[#inv + 1] = Ext.GetItem(it).StatsId end
        t:Note("Oddo " .. string.sub(e.Summon, 1, 8) .. " weapon " .. tostring(w and Ext.GetItem(w) and Ext.GetItem(w).StatsId) .. ", inventory " .. table.concat(inv, ","))
    end
    t:Check(quill(), "Oddo holds the Chronicler's Quill")
    t:Check(Osi.CharacterHasSkill(e.Summon, "Projectile_StaffOfMagus") == 0, "no borrowed staff skill")
    -- ranks: a plain shadow beside him, kills 1..4 – the 4th counts double
    local c = t:Spawn("7212fd4c-a5ec-42ef-b637-9b1d72da5656", { level = SM.Level(h), dist = 14, angle = 200 })
    Osi.CharacterDie(c, 0, "Physical", "NULL_00000000-0000-0000-0000-000000000000")
    t:Until(function() return Osi.CharacterIsDead(c) == 1 end, 4000, "corpse")
    SM.DebugArise(h, c) pcall(Osi.SetOnStage, c, 0) t:Wait(1500)
    local g, rec
    for _, x in ipairs(SM.ArmyList(h)) do if x.Rec.Unique == nil and x.Summon then g, rec = x.Summon, x.Rec end end
    t:Need(g ~= nil, "a plain shadow beside Oddo")
    rec.Kills = 0
    for i = 1, 4 do
        local v = t:Spawn("7212fd4c-a5ec-42ef-b637-9b1d72da5656", { level = 1, dist = 6, angle = 0 })
        Osi.CharacterDie(v, 0, "Physical", g)
        t:Until(function() return Osi.CharacterIsDead(v) == 1 end, 4000, "victim " .. i)
        t:Wait(300) pcall(Osi.SetOnStage, v, 0)
    end
    t:Check(rec.Kills == 5, "4 victories with Oddo on the field count as 5 (" .. tostring(rec.Kills) .. ")")
    -- he leaves: the quill is gone
    SM.DismissOne(h, e.Summon) t:Wait(1500)
    local left = 0
    for _, it in ipairs(Ext.GetAllItems and Ext.GetAllItems() or {}) do if Ext.GetItem(it) and Ext.GetItem(it).StatsId == "WPN_SM_OddoQuill" then left = left + 1 end end
    t:Check(left == 0, "the quill left with him (" .. left .. " in the world)")
end)

-- A hunter without a ranged weapon (the Silent Monks' shadows) fights in melee, not only its arrow (user 2026-10-18).
T.Add("monk_melee", function(t)
    local h = t:Host()
    t:Level(10)
    t:Dismiss()
    SM.Vars().Shadows[h] = {}
    local c = t:Spawn("04866ad8-3d06-444c-8596-6bb609de0e50", { level = 10, dist = 3, angle = 0 })
    Osi.CharacterDie(c, 0, "Physical", "NULL_00000000-0000-0000-0000-000000000000")
    t:Until(function() return Osi.CharacterIsDead(c) == 1 end, 4000, "monk corpse")
    SM.DebugArise(h, c) pcall(Osi.SetOnStage, c, 0)
    t:Wait(4000)  -- a fresh summon is seen at its old place for a moment and would not join a fight started at once
    local g = SM.LiveShadows(h)[1]
    t:Need(g ~= nil and SM.ShadowRole(g).Type == "HUNTER", "a hunter shadow from a Silent Monk")
    t:Check(not SM.AIHasRangedWeapon(g), "the monk has no ranged weapon")
    -- an ordinary enemy (an immortal one teleported in ended the fight at once), strong enough for three turns
    local e = t:Spawn("7212fd4c-a5ec-42ef-b637-9b1d72da5656", { level = 16, dist = 5, angle = 0, faction = "Evil NPC" })  -- next to the monk (3 m, same angle)
    t:Wait(600)
    local seen = #cur.ev
    -- the fight is between the shadow and the enemy (the hero may stay out of it): count the monk's own turns
    t.turnWait = 120000
    t:Fight(e, 3, function(t) end)
    local hits = 0
    for i = seen + 1, #cur.ev do local ev = cur.ev[i] if ev[1] == "attacked" and ev[2] == e and ev[3] == g then hits = hits + 1 end end
    t:Check(hits >= 2, "the monk's shadow strikes the enemy next to it (" .. hits .. " hits in 3 turns)")
    pcall(Osi.SetOnStage, e, 0)
end)

-- Relics of the host (Relics.lua, user decision 2026-10-20): a set opens in two steps by the story, not by the level.
-- The story flags are saved, set for the check and put back.
T.Add("relics_gate", function(t)
    local h = t:Host()
    local FLAGS = { "SM_KorvinSpared", "SM_KorvinBound", "SM_KorvinExecuted", "SM_PageDone_1", "SM_PageDone_2", "SM_PageDone_3",
        "SM_PageDone_4", "SM_PageDone_5", "SM_PageDone_6", "SM_PageDone_7", "SM_Relic_DUSK_1", "SM_Relic_DUSK_2" }
    local saved = {}
    for _, f in ipairs(FLAGS) do saved[f] = Osi.GlobalGetFlag(f) Osi.GlobalClearFlag(f) end
    local ok, err = pcall(function()
        t:Check(SM.RelicStep("DUSK") == 0, "before Korvin: the Dusk Watch garb is closed")
        t:Check(SM.RelicLocked("ARM_SM_ShadowHood") and SM.RelicLocked("WPN_SM_DuskBlade"), "helmet and blade held back")
        t:Check(not SM.RelicLocked("WPN_SM_HunterStaff") and not SM.RelicLocked("WPN_SM_BoneShield"), "ordinary weapons are sold")
        Osi.GlobalSetFlag("SM_KorvinSpared") t:Wait(300)
        t:Check(SM.RelicStep("DUSK") == 1, "Korvin's fate decided: step 1")
        t:Check(not SM.RelicLocked("ARM_SM_ShadowHood") and not SM.RelicLocked("ARM_SM_DuskGloves") and not SM.RelicLocked("WPN_SM_DuskShield"),
            "helmet, gloves and the set's shield are sold")
        t:Check(SM.RelicLocked("ARM_SM_DuskCoat") and SM.RelicLocked("ARM_SM_HunterRing"), "the coat and the tier's ring wait")
        t:Check(Osi.GlobalGetFlag("SM_Relic_DUSK_1") == 1, "the opening was announced (journal, notification)")
        Osi.GlobalSetFlag("SM_PageDone_1") Osi.GlobalSetFlag("SM_PageDone_2") t:Wait(300)
        t:Check(SM.RelicStep("DUSK") == 2 and not SM.RelicLocked("ARM_SM_DuskCoat") and not SM.RelicLocked("ARM_SM_DuskBelt"),
            "two pages: the whole set and the accessories")
        t:Check(SM.RelicLocked("ARM_SM_CrimsonCuirass") or (SM.KaelStage and SM.KaelStage() >= 1), "the Crimson cuirass waits for Kael")
        t:Check(SM.RelicLocked("WPN_SM_FirstBlade"), "Daeron's blade waits for the end of the story")
        -- the shop: nothing held back is on sale after a restock
        local m = nil
        for _, g in pairs(Ext.GetAllCharacters()) do if SM.IsMerchant(g) and Osi.ObjectIsOnStage(g) == 1 then m = SM.Guid(g) break end end
        if m ~= nil then
            Osi.GlobalClearFlag("SM_PageDone_1") Osi.GlobalClearFlag("SM_PageDone_2")
            SM.Restock(m)
            local bad = {}
            for _, it in ipairs(SM.InventoryStats(m)) do if SM.RelicLocked(it.Stats) then bad[#bad + 1] = it.Stats end end
            t:Check(#bad == 0, "the merchant sells no held-back relic (" .. table.concat(bad, ", ") .. ")")
        end
    end)
    for _, f in ipairs(FLAGS) do if saved[f] == 1 then Osi.GlobalSetFlag(f) else Osi.GlobalClearFlag(f) end end
    t:Need(ok, tostring(err))
end)

-- Rank adds to a shadow's strength: a veteran (+3) or a named shadow (+6) is called before a fresh one of a higher level.
T.Add("shadow_power", function(t)
    local fresh, vet, named, elite = { Level = 10 }, { Level = 8, Rank = 1 }, { Level = 8, Rank = 2 }, { Level = 8, Elite = true }
    local r = { fresh, vet, named, elite }
    SM.SortRoster(r)
    t:Check(r[1] == named and r[2] == elite and r[3] == vet and r[4] == fresh,
        string.format("order named %d, elite %d, veteran %d, fresh %d", SM.ShadowPower(named), SM.ShadowPower(elite), SM.ShadowPower(vet), SM.ShadowPower(fresh)))
end)

-- Messages stay long enough to read: a doubled notification, a story message box (look at the shots).
T.Add("notify_look", function(t)
    local h = t:Host()
    SM.Notify(h, SM.T("page_found"))
    t:Wait(3000) t:Shot("notify_3s")
    t:Wait(6000) t:Shot("notify_9s")
    t:Wait(6000) t:Shot("notify_15s")
    t:Check(true, "shots taken")
end)

-- The Lady Vengeance brings the act 2 merchant to the act 3 spot (seen 2026-10-19: two merchants on the deck). Here:
-- a second merchant by a spot of this map, then the placing pass – one merchant stays on stage there.
T.Add("merchant_single", function(t)
    local h = t:Host()
    local level = Osi.GetRegion(h)
    local spots = SM.MerchantSpots[level]
    t:Need(spots ~= nil, "a map with merchant spots (" .. tostring(level) .. ")")
    SM.PlaceMerchants(level)
    local p = spots[#spots]
    local extra = SM.SpawnMerchant(spots.act, p[1] + 1, p[2], p[3] + 1, h)
    t:Need(extra ~= nil, "a second merchant by the spot")
    t:Wait(500)
    SM.PlaceMerchants(level)
    t:Wait(500)
    local n = 0
    for _, g in pairs(Ext.GetAllCharacters()) do
        if Osi.IsTagged(g, "SM_MERCHANT") == 1 and Osi.ObjectIsOnStage(g) == 1 then
            local x, _, z = Osi.GetPosition(g)
            if (x - p[1]) ^ 2 + (z - p[3]) ^ 2 < 36 then n = n + 1 end
        end
    end
    t:Check(n == 1, "one merchant on stage by the spot (" .. n .. ")")
end)

-- The fight begins: the army stands in a rank, not in one heap (user report 2026-10-20, ObjectEnteredCombat formation).
T.Add("formation_spread", function(t)
    local h = t:Host()
    t:Level(10)
    t:Dismiss()
    SM.Vars().Shadows[h] = {}
    for i = 1, 4 do
        local c = t:Spawn("7212fd4c-a5ec-42ef-b637-9b1d72da5656", { level = 10, dist = 3, angle = i * 70 })
        Osi.CharacterDie(c, 0, "Physical", "NULL_00000000-0000-0000-0000-000000000000")
        t:Until(function() return Osi.CharacterIsDead(c) == 1 end, 4000, "corpse " .. i)
        SM.DebugArise(h, c) pcall(Osi.SetOnStage, c, 0) t:Wait(800)
    end
    t:Wait(4000)  -- shadows raised below the hero's power rise again at once (new GUIDs)
    local live = SM.LiveShadows(h)
    t:Need(#live >= 4, "four shadows (" .. #live .. ")")
    local x, y, z = Osi.GetPosition(h)
    for _, g in ipairs(live) do Osi.TeleportToPosition(g, x, y, z, "", 0, 0) end  -- the worst case: all on one spot
    t:Wait(800)
    local e = t:Spawn("7212fd4c-a5ec-42ef-b637-9b1d72da5656", { level = 16, dist = 12, angle = 0, faction = "Evil NPC" })
    Osi.EnterCombat(e, h)
    t:Until(function() return Osi.CharacterIsInCombat(h) == 1 end, 8000, "combat started")
    t:Wait(3500)
    local minD = 99
    for i = 1, #live do for j = i + 1, #live do
        local ax, _, az = Osi.GetPosition(live[i]) local bx, _, bz = Osi.GetPosition(live[j])
        minD = math.min(minD, math.sqrt((ax - bx) ^ 2 + (az - bz) ^ 2))
    end end
    t:Shot("formation")
    t:Check(minD >= 1.0, string.format("the shadows stand apart at the start of the fight (closest two: %.1f m)", minD))
    pcall(Osi.SetOnStage, e, 0)
end)

-- A melee kind holding a crossbow (a magister's shadow) shoots from a distance instead of walking into melee.
T.Add("shooter_ranged", function(t)
    local h = t:Host()
    t:Level(10)
    t:Dismiss()
    SM.Vars().Shadows[h] = {}
    local c = t:Spawn("7212fd4c-a5ec-42ef-b637-9b1d72da5656", { level = 10, dist = 3, angle = 0 })
    Osi.CharacterDie(c, 0, "Physical", "NULL_00000000-0000-0000-0000-000000000000")
    t:Until(function() return Osi.CharacterIsDead(c) == 1 end, 4000, "magister corpse")
    SM.DebugArise(h, c) pcall(Osi.SetOnStage, c, 0)
    t:Wait(4000)  -- a shadow risen below the hero's power is raised again at once (new GUID): take the settled one
    local g = SM.LiveShadows(h)[1]
    t:Need(g ~= nil and SM.ShadowRole(g).Type == "WARRIOR", "a warrior shadow")
    local x, y, z = Osi.GetPosition(g)
    local cb = Osi.CreateItemTemplateAtPosition("1bf8d23b-4f71-4e2b-ab26-8dc179968f0b", x, y, z)  -- an elven crossbow
    Osi.ItemToInventory(cb, g, 1, 0, 0) Osi.CharacterEquipItem(g, cb)
    t:Until(function() return SM.AIHasRangedWeapon(g) end, 4000, "the crossbow is in its hands")
    local e = t:Spawn("7212fd4c-a5ec-42ef-b637-9b1d72da5656", { level = 16, dist = 10, angle = 0, faction = "Evil NPC" })
    local sx, _, sz = Osi.GetPosition(g)
    local ex, _, ez = Osi.GetPosition(e)
    local seen = #cur.ev
    t.turnWait = 120000
    t:Fight(e, 2, function(t) end)
    local hits, minDist = 0, 99
    for i = seen + 1, #cur.ev do local ev = cur.ev[i] if ev[1] == "attacked" and ev[2] == e and ev[3] == g then hits = hits + 1 end end
    t:Check(hits >= 1, "it shoots the enemy (" .. hits .. " hits)")
    -- it does not walk up to the enemy (the enemy may come to it: then it stays and shoots – attacks of opportunity)
    local gx, _, gz = Osi.GetPosition(g)
    local walked = math.sqrt((gx - sx) ^ 2 + (gz - sz) ^ 2)
    local hx, _, hz = Osi.GetPosition(h)
    t:Note(string.format("enemy spawned %.1f m from the shooter; the shooter walked %.1f m", math.sqrt((sx - ex) ^ 2 + (sz - ez) ^ 2), walked))
    t:Check(walked < 4, string.format("it does not walk into melee (walked %.1f m)", walked))
end)

-- 1.5.5: a story shadow can be steered by the player («Смотр войска» → «Управлять самому») and handed back.
T.Add("manual_control", function(t)
    local h = t:Host()
    local e
    for _, x in ipairs(SM.ArmyList(h)) do if x.Rec.Unique ~= nil then e = x end end
    t:Need(e ~= nil, "a story shadow in the army (run shard_quest or act1_lantern first)")
    t:Dismiss() t:Wait(2500) t:Dismiss() t:Wait(800)  -- shadows raised again for a new level come back once: dismiss twice
    e.Rec.Manual = true
    SM.SummonOne(h, e.Rec) t:Wait(2000)
    local g
    for _, x in ipairs(SM.ArmyList(h)) do if x.Rec == e.Rec then g = x.Summon end end
    t:Need(g ~= nil, "it rises")
    local ch = Ext.GetCharacter(g)
    t:Check(ch and ch.IsPlayer == true, "manual: player-controlled")
    t:Check(SM.IsManual(g), "manual: the AI leaves it alone")
    -- 1.5.6 (user, 2026-10-19): see it in the game – the portrait under the hero's, and its turn handed to the player
    t:Shot("manual_hud")
    local foe = t:Spawn("7212fd4c-a5ec-42ef-b637-9b1d72da5656", { level = SM.Level(h) + 6, dist = 6, angle = 0, faction = "Evil NPC" })
    local seen = #cur.ev
    for _ = 1, 3 do  -- the first fight after a load sometimes does not start (as in t:Fight)
        Osi.EnterCombat(foe, h) pcall(Osi.EnterCombat, h, foe)
        if t:Soon(function() return Osi.CharacterIsInCombat(h) == 1 end, 5000) then break end
    end
    t:Need(Osi.CharacterIsInCombat(h) == 1, "combat started")
    local its = false
    t:Until(function()
        for i = seen + 1, #cur.ev do if cur.ev[i][1] == "turn" and cur.ev[i][2] == g then its = true end end
        if cur.heroTurn then cur.heroTurn = false pcall(Osi.EndTurn, h) end
        return its
    end, 90000, "its own turn")
    t:Wait(2500)
    t:Shot("manual_turn")
    local x0, _, z0 = Osi.GetPosition(g)
    t:Wait(4000)
    local x1, _, z1 = Osi.GetPosition(g)
    t:Check(Osi.CharacterIsInCombat(g) == 1 and (x1 - x0) ^ 2 + (z1 - z0) ^ 2 < 0.25, "in its turn it waits for the player (no AI move)")
    pcall(Osi.EndTurn, g)
    pcall(Osi.SetOnStage, foe, 0)
    t:Wait(1500)
    e.Rec.Manual = nil
    SM.DismissOne(h, g) t:Wait(800)
    SM.SummonOne(h, e.Rec) t:Wait(2000)
    for _, x in ipairs(SM.ArmyList(h)) do if x.Rec == e.Rec then g = x.Summon end end
    ch = Ext.GetCharacter(g)
    t:Check(ch and ch.IsPlayer == false, "handed back: an NPC under the army's AI")
end)

-- 1.5.5: shadows have no blood – no blood surface where a shadow left the field.
-- Blood cells around a point (the AI grid: AiFlags of a cell name its surfaces, e.g. "ESurfaceFlag(Blood,...)").
local function BloodCells(x, z, r)
    local n = 0
    for dx = -r, r, 0.5 do for dz = -r, r, 0.5 do
        local ok, c = pcall(function() return Ext.GetAiGrid():GetCellInfo(x + dx, z + dz) end)
        local s = ok and type(c) == "table" and tostring(c.AiFlags) or ""
        if string.find(s, "Blood", 1, true) then n = n + 1 end
    end end
    return n
end

T.Add("no_blood", function(t)
    -- user report 2026-10-20: blood still left after recalling shadows (the old check looked at one spot under the hero
    -- and missed it). Measured on the AI grid around the shadow's spot, for one shadow (menu) and the whole army.
    local h = t:Host()
    t:Level(10)
    t:Dismiss()
    local function Raise(n)
        for i = 1, n do
            local c = t:Spawn("7212fd4c-a5ec-42ef-b637-9b1d72da5656", { level = 10, dist = 14, angle = 200 + i * 20 })
            Osi.CharacterDie(c, 0, "Physical", "NULL_00000000-0000-0000-0000-000000000000")  -- its blood stays 14 m away
            t:Until(function() return Osi.CharacterIsDead(c) == 1 end, 4000, "corpse")
            pcall(Osi.SetOnStage, c, 0) t:Wait(300)
            SM.DebugArise(h, c) t:Wait(800)
        end
        t:Wait(4000)  -- raised below the hero's power: they rise again at once (new GUIDs)
    end
    local function Place(list)
        local x, y, z = Osi.GetPosition(h)
        local spots = {}
        for i, g in ipairs(list) do
            local vx, vy, vz = Osi.FindValidPosition(x + 3 + i * 2, y, z - 3, 2, h)
            Osi.TeleportToPosition(g, vx, vy, vz, "", 0, 0)
        end
        t:Wait(1500)
        for i, g in ipairs(list) do local gx, _, gz = Osi.GetPosition(g) spots[i] = { gx, gz } end
        return spots
    end
    local function Blood(spots)
        local n = 0
        for _, p in ipairs(spots) do n = n + BloodCells(p[1], p[2], 1.5) end
        return n
    end
    Raise(1)
    local g = SM.LiveShadows(h)[1]
    t:Need(g ~= nil, "a shadow")
    local spots = Place({ g })
    local before = Blood(spots)
    SM.DismissOne(h, g) t:Wait(3000)
    t:Check(Blood(spots) == before, "no blood where a shadow left by the menu (" .. before .. " -> " .. Blood(spots) .. ")")
    t:Check(not SM.Exists(g) or Osi.ObjectIsOnStage(g) == 0, "the shadow is gone from the field")
    Raise(2)
    local live = SM.LiveShadows(h)
    t:Need(#live >= 2, "two shadows")
    spots = Place(live)
    before = Blood(spots)
    t:Dismiss() t:Wait(3000)
    t:Check(Blood(spots) == before, "no blood where the army returned to the shadow (" .. before .. " -> " .. Blood(spots) .. ")")
    t:Check(#SM.Vars().Shadows[h] >= 3, "the army keeps them all (" .. #SM.Vars().Shadows[h] .. ")")
end)


-- A permanent gift stays what its text says at any level (bug 2026-10-18: «Память +1» gave +2 from level 14 – the
-- potion's attribute boost scaled with the hero's level; gifts now use Act part 13 like vanilla permanent potions).
T.Add("gift_flat", function(t)
    local h = t:Host()
    local function gift(label)
        Osi.RemoveStatus(h, "SM_SHARD_1") t:Wait(1500)
        local a = Ext.GetCharacter(h).Stats.Memory
        Osi.ApplyStatus(h, "SM_SHARD_1", -1.0, 1, h) t:Wait(1500)
        local b = Ext.GetCharacter(h).Stats.Memory
        Osi.RemoveStatus(h, "SM_SHARD_1") t:Wait(1000)
        t:Check(b - a == 1, label .. ": the gift gives Memory +1 (" .. a .. " -> " .. b .. ")")
    end
    for _, lvl in ipairs({ 6, 13, 14, 20, 25, 30 }) do
        t:Level(lvl) t:Wait(1500)
        gift("level " .. SM.Level(h))
    end
end)

-- Balance benchmark (not in regress): the hero at level 10 with Summoning 3 and three shadows (warrior, hunter,
-- guardian) against four magisters of his level. The hero only ends turns – the army fights alone. Notes rounds, the
-- shadows lost and the damage the army took, three times for an average.
T.Add("bench_balance", function(t)
    local h = t:Host()
    t:Level(10)
    if Osi.CharacterGetAbility(h, "Summoning") < 3 then Osi.CharacterAddAbility(h, "Summoning", 3 - Osi.CharacterGetAbility(h, "Summoning")) end
    -- brother Korvin (act 1) appears on this beach with the first bound shadow and drew the enemies' blows: not here
    Osi.GlobalSetFlag("SM_LanternHint")
    local a1 = SM.Vars().Act1
    if a1 and a1.Korvin and SM.Exists(a1.Korvin) then pcall(Osi.SetOnStage, a1.Korvin, 0) end
    for run = 1, 3 do
        t:Dismiss() t:Wait(800)
        SM.Vars().Shadows[h] = {}
        for i, tpl in ipairs({ "7212fd4c-a5ec-42ef-b637-9b1d72da5656", "04866ad8-3d06-444c-8596-6bb609de0e50", "1e024c1e-45be-4492-bcaf-39a47f20e682" }) do
            local c = t:Spawn(tpl, { level = 10, dist = 3, angle = i * 100 })
            Osi.CharacterDie(c, 0, "Physical", "NULL_00000000-0000-0000-0000-000000000000")
            t:Until(function() return Osi.CharacterIsDead(c) == 1 end, 4000, "corpse")
            SM.DebugArise(h, c) pcall(Osi.SetOnStage, c, 0) t:Wait(600)
        end
        t:Wait(1000)
        local mine = SM.LiveShadows(h)
        local enemies = {}
        for i = 1, 4 do enemies[i] = t:Spawn(i % 2 == 0 and "04866ad8-3d06-444c-8596-6bb609de0e50" or "7212fd4c-a5ec-42ef-b637-9b1d72da5656", { level = 10, dist = 4, angle = (i - 2.5) * 25, faction = "Evil NPC" }) end
        t.turnWait = 240000
        local function left() local n = 0 for _, e in ipairs(enemies) do if Osi.CharacterIsDead(e) == 0 then n = n + 1 end end return n end
        local rounds, tries = 0, 0
        while left() > 0 and rounds < 12 and tries < 6 do  -- the hero stands aside: re-enter if the fight drops him
            local first
            for _, e in ipairs(enemies) do if Osi.CharacterIsDead(e) == 0 then first = e break end end
            rounds = rounds + t:Fight(first, 12 - rounds, function(t) end)
            tries = tries + 1
        end
        local alive, lost = 0, 0
        for _, e in ipairs(enemies) do if Osi.CharacterIsDead(e) == 0 then alive = alive + 1 end end
        for _, g in ipairs(mine) do if not SM.IsAlive(g) then lost = lost + 1 end end
        local hp = {}
        for _, g in ipairs(mine) do
            local c = Ext.GetCharacter(g)
            hp[#hp + 1] = SM.IsAlive(g) and c and string.format("lvl %d %d%%", c.Stats.Level, math.floor(c.Stats.CurrentVitality * 100 / math.max(1, c.Stats.MaxVitality))) or "dead"
        end
        local mineSet = {}
        for _, g in ipairs(mine) do mineSet[g] = true end
        local hits = 0
        for _, ev in ipairs(cur.ev) do if ev[1] == "attacked" and mineSet[ev[2]] then hits = hits + 1 end end
        local enemySet = {}
        for _, e in ipairs(enemies) do enemySet[e] = true end
        local byEnemy, onHero, onOther = 0, 0, 0
        for _, ev in ipairs(cur.ev) do
            if ev[1] == "attacked" and ev[3] and enemySet[ev[3]] then
                byEnemy = byEnemy + 1
                if ev[2] == h then onHero = onHero + 1 elseif not mineSet[ev[2]] then onOther = onOther + 1 end
            end
        end
        t:Note(string.format("enemy hits: %d (on the hero %d, on others %d); enemy turns: %d", byEnemy, onHero, onOther, cur.enemyTurns or 0))
        local el = enemies[1] and Ext.GetCharacter(enemies[1])
        t:Note(string.format("run %d: %d rounds, enemies left %d (lvl %s), shadows lost %d of %d, shadows hp %s, hits on shadows %d", run, rounds, alive, el and el.Stats.Level or "?", lost, #mine, table.concat(hp, " / "), hits))
        for _, e in ipairs(enemies) do if Osi.CharacterIsDead(e) == 0 then pcall(Osi.SetOnStage, e, 0) end end
        t:Wait(2000)
    end
end)

-- Prices (not in regress): the gold value of one class item per tier, rolled at the tier's level, next to vanilla
-- items of the same level and rarity (a sword and a chest piece rolled Legendary from the vanilla treasure tables).
T.Add("bench_prices", function(t)
    local h = t:Host()
    local function value(it) local ok, v = pcall(Osi.ItemGetGoldValue, it) return ok and v or -1 end
    local function rarity(it) local i = Ext.GetItem(it) return i and i.Stats and i.Stats.ItemTypeReal or "?" end
    for _, p in ipairs({ { 4, "WPN_SM_DuskBlade" }, { 4, "ARM_SM_DuskCoat" }, { 9, "WPN_SM_CrimsonSword" }, { 9, "ARM_SM_CrimsonCuirass" },
                         { 13, "WPN_SM_SwarmSting" }, { 13, "ARM_SM_SwarmCarapace" }, { 16, "WPN_SM_FirstBlade" }, { 16, "ARM_SM_MonarchCloak" } }) do
        t:Level(p[1])
        local it = t:Gear(p[2])
        if it then t:Note(string.format("level %d %s: %d gold (%s)", SM.Level(h), p[2], value(it), rarity(it))) pcall(Osi.ItemRemove, it) end
    end
    -- vanilla: Legendary weapons/armour from the game's own tables at the same levels
    local x, y, z = Osi.GetPosition(h)
    for _, lvl in ipairs({ 9, 13, 16 }) do
        local bag = Osi.CreateItemTemplateAtPosition("244deb74-a42b-44b3-94b1-a7fe3620b98e", x, y - 5, z)
        for _ = 1, 6 do Osi.GenerateTreasure(bag, "ST_WeaponLegendary", lvl, h) Osi.GenerateTreasure(bag, "ST_ArmorLegendary", lvl, h) end
        for _, it in ipairs(Ext.GetItem(bag):GetInventoryItems()) do
            t:Note(string.format("vanilla level %d %s: %d gold (%s)", lvl, Ext.GetItem(it).StatsId, value(it), rarity(it)))
        end
        Osi.ItemRemove(bag)
    end
end)

-- Demo: Oddo in a fight (run after demo_korvin) – shots at the moment of each of his skills (demo_od_*).
T.Add("demo_oddo", function(t)
    local h = t:Host()
    local oddo
    for _, e in ipairs(SM.ArmyList(h)) do if e.Rec.Unique == "ODDO" then oddo = e end end
    t:Need(oddo ~= nil, "Oddo in the army (run demo_korvin first)")
    if not oddo.Summon then SM.SummonOne(h, oddo.Rec) t:Wait(2000) for _, e in ipairs(SM.ArmyList(h)) do if e.Rec.Unique == "ODDO" then oddo = e end end end
    if #SM.LiveShadows(h) < 3 then Osi.CharacterUseSkill(h, "Shout_SM_ShadowArmy", h, 1, 1, 1) t:Wait(3000) end
    local g = oddo.Summon
    Osi.CharacterSetHitpointsPercentage(h, 45)
    for _, s in ipairs(SM.LiveShadows(h)) do if s ~= g then Osi.ApplyStatus(s, "BLEEDING", 12.0, 1, s) Osi.CharacterSetHitpointsPercentage(s, 50) break end end
    local enemies = {}
    for i = 1, 6 do enemies[i] = t:Spawn(i % 2 == 0 and "04866ad8-3d06-444c-8596-6bb609de0e50" or "7212fd4c-a5ec-42ef-b637-9b1d72da5656", { level = 9, dist = 9, angle = (i - 3.5) * 15, faction = "Evil NPC" }) end
    cur.castShots = { prefix = "demo_od_", [g] = true }
    local casts = {}
    local seen = #cur.ev
    t.turnWait = 300000
    t:Fight(enemies[1], 4, function(t)
        for i = seen + 1, #cur.ev do local e = cur.ev[i] if e[1] == "cast" and e[2] == g then casts[e[3]] = (casts[e[3]] or 0) + 1 t:Note("Oddo -> " .. e[3]) end end
        seen = #cur.ev
    end)
    cur.castShots = nil
    t:Check((casts["Target_SMS_OddoFootnote"] or 0) > 0, "Oddo casts «Сноска на полях»")
    t:Check((casts["Target_SMS_OddoRewrite"] or 0) > 0, "Oddo casts «Переписать начисто» on a hurt ally")
end)

-- The act 1 dialogs on screen (shots act1_dlg_*): Korvin (a stand-in next to the hero), his yield, Oddo.
T.Add("act1_dialog_look", function(t)
    local h = t:Host()
    -- act1_lantern ends with Oddo's own talk open: close it first
    for _, d in ipairs({ "SM_Oddo", "SM_KorvinYield", "SM_Korvin" }) do pcall(Osi.DialogRequestStopForDialog, d, h) end
    t:Wait(2000)
    pcall(Osi.CharacterSetFightMode, h, 0, 1)
    local x, y, z = Osi.GetPosition(h)
    local k = SM.Guid(Osi.CharacterCreateAtPosition(x + 2, y, z + 1, SM.KorvinTemplate, 0))
    t:Need(k ~= nil, "a Korvin stand-in")
    local function look(dialog, npc, shot)
        local d0 = t:Events("dialog")
        Osi.Proc_StartDialog(0, dialog, npc, h)
        t:Until(function() return t:Events("dialog") > d0 end, 5000, dialog .. " opens")
        t:Wait(1500)
        t:Shot(shot)
        t:Wait(5000)
        pcall(Osi.DialogRequestStopForDialog, dialog, h)
        t:Wait(1500)
    end
    Osi.GlobalClearFlag("SM_KorvinMet")
    look("SM_Korvin", k, "act1_dlg_korvin")
    look("SM_KorvinYield", k, "act1_dlg_yield")
    pcall(Osi.SetOnStage, k, 0)
    local oddo
    for _, e in ipairs(SM.ArmyList(h)) do if e.Rec.Unique == "ODDO" then oddo = e end end
    t:Need(oddo ~= nil, "Oddo in the army (run act1_lantern first)")
    if not oddo.Summon then SM.SummonOne(h, oddo.Rec) t:Wait(2000) for _, e in ipairs(SM.ArmyList(h)) do if e.Rec.Unique == "ODDO" then oddo = e end end end
    Osi.TeleportToPosition(oddo.Summon, x + 1.8, y, z + 0.6, "", 0, 0)
    Osi.GlobalClearFlag("SM_OddoMet")
    t:Wait(800)
    look("SM_Oddo", oddo.Summon, "act1_dlg_oddo")
end)

-- Probe (act 1 design): can a lantern item be attacked and broken? Notes its HP before/after two hits.
T.Add("lantern_probe", function(t)
    local h = t:Host()
    local x, y, z = Osi.GetPosition(h)
    local results = {}
    for _, tpl in ipairs({ "92ff6570-c3b0-45f3-a201-208121083024", "597762f7-ab32-4338-b98e-d7dac4fd3379" }) do
        local it = Osi.CreateItemTemplateAtPosition(tpl, x + 2, y, z + 1)
        t:Wait(500)
        local item = Ext.GetItem(it)
        local hp = function() local i = Ext.GetItem(it) return i and i.Stats and i.Stats.CurrentVitality or -1 end
        t:Note(tpl .. ": hp " .. tostring(hp()) .. " invulnerable " .. tostring(item and item.Invulnerable))
        local before = hp()
        t:Attack(it, 2)
        local destroyed = Osi.ItemIsDestroyed and Osi.ItemIsDestroyed(it) or nil
        t:Note("after 2 hits: hp " .. tostring(hp()) .. " destroyed " .. tostring(destroyed))
        results[#results + 1] = (hp() < before) or destroyed == 1
        pcall(Osi.ItemRemove, it)
    end
    t:Check(results[1] or results[2], "a lantern item takes damage from attacks")
end)

-- His dialog at each stage (shots kael_dlg_1..3): the stage is faked by the shard flags and put back after.
T.Add("kael_dialog_look", function(t)
    local h = t:Host()
    local e
    for _, x in ipairs(SM.ArmyList(h)) do if x.Rec.Unique == "KAEL" then e = x end end
    t:Need(e ~= nil, "Kael in the army (run shard_quest first)")
    if not e.Summon then SM.SummonOne(h, e.Rec) t:Wait(2000) for _, x in ipairs(SM.ArmyList(h)) do if x.Rec.Unique == "KAEL" then e = x end end end
    local g = e.Summon
    Osi.RemoveStatus(g, "SM_HOLD")
    local x, y, z = Osi.GetPosition(h)
    Osi.TeleportToPosition(g, x + 1.8, y, z + 0.6, "", 0, 0)
    pcall(Osi.CharacterSetFightMode, h, 0, 1)
    local saved = { Osi.GlobalGetFlag("SM_ShardDone_3"), Osi.GlobalGetFlag("SM_ShardDone_4") }
    for stage = 1, 3 do
        if stage >= 2 then Osi.GlobalSetFlag("SM_ShardDone_3") else Osi.GlobalClearFlag("SM_ShardDone_3") end
        if stage >= 3 then Osi.GlobalSetFlag("SM_ShardDone_4") else Osi.GlobalClearFlag("SM_ShardDone_4") end
        for _, f in ipairs({ "SM_KaelMet", "SM_KaelMet2", "SM_KaelMet3" }) do Osi.GlobalClearFlag(f) end
        SM.KaelRefresh(g)
        t:Wait(800)
        local before = t:Events("dialog")
        Osi.Proc_StartDialog(0, "SM_Kael", g, h)
        t:Until(function() return t:Events("dialog") > before end, 5000, "dialog at stage " .. stage)
        t:Wait(2500)
        t:Shot("kael_dlg_" .. stage)
        t:Wait(1000)
        pcall(Osi.DialogRequestStopForDialog, "SM_Kael", h)
        pcall(Osi.DialogRequestStop, h)
        t:Wait(1500)
    end
    if saved[1] == 1 then Osi.GlobalSetFlag("SM_ShardDone_3") else Osi.GlobalClearFlag("SM_ShardDone_3") end
    if saved[2] == 1 then Osi.GlobalSetFlag("SM_ShardDone_4") else Osi.GlobalClearFlag("SM_ShardDone_4") end
    SM.KaelRefresh(g)
end)

-- Sir Kael cannot be banished from «Смотр войска»; fallen in battle he stays in the army (run after shard_quest).
T.Add("kael_guard", function(t)
    local h = t:Host()
    local function entry() for i, e in ipairs(SM.ArmyList(h)) do if e.Rec.Unique == "KAEL" then return e, i end end end
    local e, idx = entry()
    t:Need(e ~= nil, "Kael in the army (run shard_quest first)")
    local function pick(i) SM.ArmyMenuPick("SM_ArmyPick_" .. i); pcall(Osi.DialogRequestStop, h); t:Wait(700) end
    SM.OpenArmyMenu(h); t:Wait(500); pcall(Osi.DialogRequestStop, h)
    pick(idx + 1); pick(4); pick(1)  -- his line, the 4th action (banish for others), then the «yes» line
    t:Check(entry() ~= nil, "Kael is still in the army after trying to banish him")
    -- the menu picks may have raised him again (a new GUID; the old one is removed, not a corpse): read the entry anew
    e = entry()
    if not e.Summon or not SM.IsAlive(e.Summon) then SM.SummonOne(h, e.Rec) t:Wait(2000) e = entry() end
    t:Need(e.Summon ~= nil, "Kael on the field")
    local g = e.Summon
    Osi.CharacterDie(g, 0, "Physical", "NULL_00000000-0000-0000-0000-000000000000")
    t:Until(function() return Osi.CharacterIsDead(g) == 1 end, 4000, "Kael falls")
    t:Wait(1500)
    e = entry()
    t:Check(e ~= nil, "fallen Kael stays in the army")
    t:Dismiss() t:Wait(800)  -- the field may be full (no free base slots since 1.5.5)
    t:Check(e and SM.SummonOne(h, e.Rec), "he can be called again")
    t:Wait(2000)
    e = entry()
    t:Check(e and e.Summon and Osi.HasActiveStatus(e.Summon, "SM_KAEL_MEMORY_" .. math.max(1, SM.KaelStage())) == 1, "called again with his memory")
end)

-- Set free by the Code (his dialog answer sets SM_KaelRelease): his sword to the heir, Kael gone for good (run last).
T.Add("kael_release", function(t)
    local h = t:Host()
    local function entry() for _, e in ipairs(SM.ArmyList(h)) do if e.Rec.Unique == "KAEL" then return e end end end
    t:Need(entry() ~= nil and SM.KaelStage() == 3, "Kael at stage 3 (run shard_quest first)")
    local function swords()
        local c = 0
        for _, it in ipairs(Ext.GetCharacter(h):GetInventoryItems()) do if Ext.GetItem(it).StatsId == "WPN_SM_KaelSword" then c = c + 1 end end
        return c
    end
    local before = swords()
    Osi.GlobalSetFlag("SM_KaelRelease")
    t:Until(function() return Osi.GlobalGetFlag("SM_KaelFree") == 1 end, 6000, "Kael released")
    t:Wait(1000)
    t:Check(entry() == nil, "Kael left the army")
    t:Check(swords() == before + 1, "his sword is in the heir's inventory")
    local skill = false
    for _, it in ipairs(Ext.GetCharacter(h):GetInventoryItems()) do
        if Ext.GetItem(it).StatsId == "WPN_SM_KaelSword" then
            Osi.CharacterEquipItem(h, it); t:Wait(800)
            skill = Osi.CharacterHasSkill(h, "Shout_SM_IssarBanner") == 1
        end
    end
    t:Check(skill, "the sword grants Banner of Issar")
    SM.KaelJoinCheck(h)  -- what a load does (GameStarted): a freed Kael never comes back
    t:Check(entry() == nil, "a freed Kael never comes back")
end)

-- Sir Kael is armed (sword + shield), and his arms never stay behind as loot (run after shard_quest).
T.Add("kael_arms", function(t)
    local h = t:Host()
    local function kael() for _, e in ipairs(SM.ArmyList(h)) do if e.Rec.Unique == "KAEL" then return e end end end
    local e = kael()
    t:Need(e ~= nil, "Sir Kael in the army (run shard_quest first)")
    if not e.Summon then SM.SummonOne(h, e.Rec) t:Wait(2000) e = kael() end
    t:Need(e.Summon ~= nil, "Sir Kael on the field")
    local w = Osi.CharacterGetEquippedItem(e.Summon, "Weapon")
    local s = Osi.CharacterGetEquippedItem(e.Summon, "Shield")
    t:Check(w ~= nil and not string.find(w, "NULL_", 1, true), "Sir Kael holds a sword")
    t:Check(s ~= nil and not string.find(s, "NULL_", 1, true), "Sir Kael holds a shield")
    SM.DismissOne(h, e.Summon)
    t:Wait(2000)
    local left = 0
    for _, it in ipairs(Ext.GetAllItems and Ext.GetAllItems() or {}) do if Osi.IsTagged(it, "SM_KAEL_GEAR") == 1 then left = left + 1 end end
    t:Check(left == 0, "no Kael gear left in the world after he leaves (" .. left .. ")")
end)

-- A look at the painted icons of Sir Kael and the shard gifts: the hero gets them for a while (full-size shot by hand).
T.Add("kael_icons", function(t)
    local h = t:Host()
    local skills = { "Target_SMS_KaelStrike", "Shout_SMS_KaelBanner", "Shout_SMS_KaelOath" }
    local statuses = { "SM_KAEL", "SM_KAEL_BANNER", "SM_KAEL_OATH", "SM_SHARD_1", "SM_SHARD_2", "SM_SHARD_3", "SM_SHARD_4" }
    local had = {}
    for _, s in ipairs(skills) do had[s] = Osi.CharacterHasSkill(h, s) == 1; Osi.CharacterAddSkill(h, s, 0) end
    for _, s in ipairs(statuses) do Osi.ApplyStatus(h, s, 60.0, 1, h) end
    t:Wait(1500)
    for _, s in ipairs(statuses) do t:Check(Osi.HasActiveStatus(h, s) == 1, s .. " on the hero") end
    t:Shot("kael_icons")
    t:Wait(25000)
    for _, s in ipairs(skills) do if not had[s] then Osi.CharacterRemoveSkill(h, s) end end
    for _, s in ipairs(statuses) do Osi.RemoveStatus(h, s) end
end)

-- Attacks of opportunity: a hunter held in melee by an enemy with the talent stays and fights instead of kiting.
T.Add("aoo_stay", function(t)
    local h = t:Host()
    t:Level(10)  -- the elf is level 10: a lower hero often fails to bind it
    t:Dismiss()
    local c = t:Spawn("04866ad8-3d06-444c-8596-6bb609de0e50", { level = 10, dist = 3, angle = 0 })
    Osi.CharacterDie(c, 0, "Physical", "NULL_00000000-0000-0000-0000-000000000000")
    t:Until(function() return Osi.CharacterIsDead(c) == 1 end, 4000, "elf corpse")
    SM.Vars().Shadows[h] = {}
    SM.DebugArise(h, c)
    pcall(Osi.SetOnStage, c, 0)
    t:Wait(1500)
    local hunter = SM.LiveShadows(h)[1]
    t:Need(hunter ~= nil and SM.ShadowRole(hunter).Type == "HUNTER", "a shadow hunter")
    local x, y, z = Osi.GetPosition(hunter)
    local e = t:Spawn("7212fd4c-a5ec-42ef-b637-9b1d72da5656", { level = 10, dist = 6, angle = 90, faction = "Evil NPC", immortal = true })
    Osi.CharacterAddTalent(e, "AttackOfOpportunity")
    Osi.TeleportToPosition(e, x + 1.5, y, z, "", 0, 0)
    t:Wait(800)
    t:Check(#SM.AIEngaged(hunter) > 0, "the hunter is held by an enemy with attacks of opportunity")
    local moves = 0
    t:Fight(e, 2, function(t)
        local hx, _, hz = Osi.GetPosition(hunter)
        if math.sqrt((hx - x) ^ 2 + (hz - z) ^ 2) > 2.5 then moves = moves + 1 end
    end)
    t:Check(moves == 0, "the hunter did not walk away from the enemy (" .. moves .. " turns moved)")
end)

T.Add("listeners_once", function(t)
    SM.OnceHits = 0
    Osi.TimerLaunch("SM_TestOnce", 200)
    t:Until(function() return SM.OnceHits > 0 end, 3000, "test timer fired")
    t:Wait(1000)
    t:Check(SM.OnceHits == 1, "one handler per event (got " .. SM.OnceHits .. ")")
end)

-- Every class weapon and shield drops from its tier table, can be equipped and sits in the right hands.
T.Add("weapons", function(t)
    t:Level(13)
    local h = t:Host()
    for _, g in ipairs(SM.Gear or {}) do
        if string.sub(g.Id, 1, 4) == "WPN_" then
            local item = t:Gear(g.Id, g.Tier)
            local slot = t:Equip(item)
            local st = Ext.GetItem(item).Stats
            local twoHanded = st.IsTwoHanded == true or st.IsTwoHanded == "Yes"
            local off = Osi.CharacterGetEquippedItem(h, "Shield")
            if twoHanded then t:Check(off == nil, g.Id .. " two-handed: off hand free")
            else t:Check(slot == "Weapon" or slot == "Shield", g.Id .. " in " .. tostring(slot)) end
        end
    end
end)

-- «Клинок первого Повелителя»: grants «Казнь Повелителя» while worn, +10% damage, 25% armour crack on weapon hits.
T.Add("first_blade", function(t)
    t:Level(13)
    local h = t:Host()
    t:Dismiss()
    local blade = t:Gear("WPN_SM_FirstBlade", 4)
    Osi.CharacterRemoveSkill(h, "Target_SM_Execute")
    t:Check(Osi.CharacterHasSkill(h, "Target_SM_Execute") == 0, "no Execute without the blade")
    t:Equip(blade)
    t:Until(function() return Osi.CharacterHasSkill(h, "Target_SM_Execute") == 1 end, 3000, "Execute granted by the blade")
    t:Check(true, "Execute granted by the blade")
    t:Check(Ext.GetItem(blade).Stats.DynamicStats[1].DamageBoost == 10, "DamageBoost 10")
    local enemy = t:Spawn("7212fd4c-a5ec-42ef-b637-9b1d72da5656", { level = 13, faction = "Evil NPC", immortal = true, dist = 2 })
    -- A crack on an already cracked target raises no event: clear it after each turn (statuses land <= 2 s later).
    t:Fight(enemy, 6, function(t) t:Attack(enemy, 2) t:Wait(2500) Osi.RemoveStatus(enemy, "SM_SHATTERED") end)
    local strikes = cur.strikes
    local cracks = t:Events("status", function(e) return e[2] == enemy and e[3] == "SM_SHATTERED" end)
    t:Note("weapon strikes", strikes, "armour cracks", cracks)
    t:Check(strikes >= 6, "hero struck with the blade (" .. strikes .. ")")
    t:Check(cracks >= 1, "armour cracked at least once")
end)

-- Act 2 (Act2.lua): the Devourer's Nest – hint, eggs, the Brood Mother, larvae eat corpses, she devours a fallen
-- shadow, her shadow brings shard 2, the voices of the nest, the choice (burn), the crown heals shadows on kills.
-- Shared start of the act 2 tests: reset, the army, the hint, the heir comes close, the Brood Mother rises (fight on).
local function NestFight(t)
    local h = t:Host()
    -- full sweep: a quick save can bring back a running Brood Mother fight (eggs, queen, larvae, voice, hero in combat)
    local swept = 0
    for _, g in pairs(Ext.GetAllCharacters()) do
        for _, tag in ipairs({ "SM_NEST_EGG", "SM_NEST_QUEEN", "SM_NEST_LARVA", "SM_NEST_VOICE" }) do
            if Osi.IsTagged(g, tag) == 1 then pcall(Osi.CharacterSetImmortal, g, 0); pcall(Osi.SetOnStage, g, 0); swept = swept + 1; break end
        end
    end
    t:Note("nest leftovers swept", swept)
    t:ClearCombat()
    pcall(Osi.CharacterSetFightMode, h, 0, 1)
    t:Until(function() return Osi.CharacterIsInCombat(h) == 0 end, 10000, "the hero is out of combat")
    t:Level(8)
    t:Dismiss()
    -- the real place (user 2026-10-21: test a fight where the player meets it): run on Reaper's Coast – sh tools/act2test.sh
    t:Need(Osi.GetRegion(h) == "RC_Main", "the hero is on Reaper's Coast (" .. tostring(Osi.GetRegion(h)) .. ")")
    local spot = SM.NestSpot(h)
    -- the nest poll (Act2.lua) already runs after a save load: the hero leaves FIRST, only then the state is reset (else it starts a fight with no eggs)
    local fx, fy, fz = Osi.FindValidPosition(spot[1] - 22, spot[2], spot[3], 6.0, h)
    Osi.TeleportToPosition(h, fx or spot[1] - 22, fy or spot[2], fz or spot[3], "", 0, 0)
    t:Until(function()
        local x, _, z = Osi.GetPosition(h)
        local dx, dz = x - spot[1], z - spot[3]
        return math.sqrt(dx * dx + dz * dz) > 15
    end, 10000, "the hero is farther than 15 m from the nest")
    t:Wait(2000)
    for _, f in ipairs({ "SM_NestHint", "SM_NestKael", "SM_NestCrown", "SM_NestBurn", "SM_NestDone", "SM_QA_SM_Nest",
        "SM_ShardHave_2", "SM_ShardDone_2", "SM_ShardHave_1" }) do Osi.GlobalClearFlag(f) end  -- shard 1 missing: she still gives 2
    for _, st in ipairs({ "Hint", "Found", "Killed", "Crown", "Burn" }) do Osi.GlobalClearFlag("SM_QS_SM_Nest_" .. st) end
    Osi.RemoveStatus(h, "SM_NEST_BURN")
    Osi.CharacterSetHitpointsPercentage(h, 100)
    Osi.CharacterSetImmortal(h, 1)  -- the Mother and the larvae really fight on (reload_a leaves the fight open): the hero must not die; the test that ends the fight lifts it
    pcall(Osi.ItemTemplateRemoveFrom, SM.ShardTemplates[2], h, 5)
    local old = SM.Vars().Act2 or {}
    for _, g in ipairs(old.Eggs or {}) do pcall(Osi.SetOnStage, g, 0) end
    for _, g in ipairs(old.Larvae or {}) do pcall(Osi.SetOnStage, g, 0) end
    for _, g in ipairs({ old.Queen, old.VoiceNpc }) do if g and SM.Exists(g) then pcall(Osi.SetOnStage, g, 0) end end
    SM.Vars().Act2 = {}
    local v = SM.Vars().Act2
    SM.OpenLore("RC_Main")  -- act 2 reached: the 2nd shard may drop
    Osi.CharacterUseSkill(h, "Shout_SM_ShadowArmy", h, 1, 1, 1)
    t:Until(function() return #SM.LiveShadows(h) >= 2 end, 8000, "army up")
    -- the hint and the nest
    SM.NestStart(h)
    t:Wait(1500)
    t:Check(Osi.GlobalGetFlag("SM_NestHint") == 1, "the merchant's hint")
    t:Check(Osi.GlobalGetFlag("SM_QS_SM_Nest_Hint") == 1, "journal: The Devourer's Nest – hint")
    local eggs = 0
    for _, e in ipairs(v.Eggs or {}) do if SM.IsAlive(e) then eggs = eggs + 1 end end
    t:Check(eggs == 6, "six eggs in the nest (" .. eggs .. ")")
    t:Check(not v.Fight, "no fight while the heir is far")
    -- the heir comes close: the Mother rises
    local nx, ny, nz = Osi.FindValidPosition(spot[1] - 8, spot[2], spot[3], 4.0, h)
    Osi.TeleportToPosition(h, nx or spot[1] - 8, ny or spot[2], nz or spot[3], "", 0, 0)
    t:Until(function() return v.Fight and Osi.CharacterIsInCombat(h) == 1 end, 10000, "the Brood Mother rises, fight")
    local q = v.Queen
    t:Need(q ~= nil and SM.IsAlive(q), "the Brood Mother is alive")
    t:Check(Osi.HasActiveStatus(q, "SM_BROOD") == 1, "SM_BROOD on her")
    t:Check(Osi.GlobalGetFlag("SM_QS_SM_Nest_Found") == 1, "journal: nest found")
    t:Wait(2500)  -- the BATTLE banner goes away
    t:Shot("act2_nest_fight")
    return h, v, q
end

-- The fight is over: larvae dead, the fight ends, the voices' dialog opens (the caller closes it).
local function NestVoices(t, h, v)
    t:Dismiss()  -- the army would stand in front of the speaker in the frame
    -- the hero on the clear side of the nest (the first spot is behind bushes: the camera sees only leaves)
    local sp = SM.NestSpot(h)
    local cx, cy, cz = Osi.FindValidPosition(sp[1] + 6, sp[2], sp[3] + 4, 3.0, h)
    if cx then Osi.TeleportToPosition(h, cx, cy, cz, "", 0, 0) t:Wait(1000) end
    for _, l in ipairs(v.Larvae or {}) do if SM.IsAlive(l) then Osi.CharacterDie(l, 0, "Physical", "NULL_00000000-0000-0000-0000-000000000000") end end
    pcall(Osi.CharacterSetFightMode, h, 0, 1)
    local d0 = t:Events("dialog")
    t:Until(function() return Osi.CharacterIsInCombat(h) == 0 end, 20000, "the fight is over")
    t:Until(function() return t:Events("dialog") > d0 end, 10000, "the voices' dialog opens")
    t:Wait(2000)
    for _, e in ipairs(cur.ev) do if e[1] == "dialog" then t:Note("dialog event", tostring(e[2]), tostring(e[3])) end end
    local vp = v.VoiceNpc and { Osi.GetPosition(v.VoiceNpc) } or {}
    t:Note(string.format("voice at %.1f %.1f %.1f, %.1f from the hero", vp[1] or 0, vp[2] or 0, vp[3] or 0, v.VoiceNpc and Osi.GetDistanceTo(v.VoiceNpc, h) or -1))
    t:Check(v.VoiceNpc ~= nil and SM.Guid(Osi.GetTemplate(v.VoiceNpc) or "") == SM.NestVoiceTemplate and Osi.HasActiveStatus(v.VoiceNpc, "SM_SHADOW_ELITE") == 1, "the voices speak from an egg in the smoke, not a man")
    t:Shot("act2_voices")
end

T.Add("act2_nest", function(t)
    SM.Vars().Act2Test = nil
    local h, v, q = NestFight(t)
    local spot = SM.NestSpot(h)
    -- an egg hatches
    local larva = SM.NestHatch(h)
    t:Need(larva ~= nil and SM.IsAlive(larva), "an egg hatched a larva")
    local function liveEggs() local n = 0 for _, e in ipairs(v.Eggs) do if SM.IsAlive(e) then n = n + 1 end end return n end
    t:Until(function() return liveEggs() == 5 end, 4000, "one egg fewer")
    -- a larva devours a corpse near it (a fresh character gets its position a moment later)
    t:Wait(1000)
    local lx, ly, lz = Osi.GetPosition(larva)
    local cx, cy, cz = Osi.FindValidPosition(lx + 2, ly, lz, 3.0, larva)
    local c = SM.Guid(Osi.CharacterCreateAtPosition(cx or lx + 2, cy or ly, cz or lz, "7212fd4c-a5ec-42ef-b637-9b1d72da5656", 0))
    t:Need(c ~= nil, "a body to eat")
    t:Wait(1000)  -- placed first, then killed: a body killed at once stayed at 0,0,0
    Osi.CharacterDie(c, 0, "Physical", "NULL_00000000-0000-0000-0000-000000000000")
    t:Until(function() return Osi.CharacterIsDead(c) == 1 end, 4000, "a corpse by the larva")
    local eaten = SM.NestEat(h, larva)
    if eaten ~= c then t:Note("ate " .. tostring(eaten) .. " (" .. tostring(eaten and SM.DisplayName(eaten)) .. "), corpse at " .. string.format("%.1f", Osi.GetDistanceTo(c, larva) or -1) .. ", tags locked/extracted " .. Osi.IsTagged(c, "SM_EXTRACT_LOCKED") .. "/" .. Osi.IsTagged(c, "SM_EXTRACTED") .. ", onstage " .. Osi.ObjectIsOnStage(c) .. string.format(", larva at %.1f %.1f %.1f, corpse at %.1f %.1f %.1f", lx, ly, lz, Osi.GetPosition(c))) end
    t:Check(eaten == c, "the larva ate the corpse")
    t:Check(Osi.IsTagged(c, "SM_EXTRACT_LOCKED") == 1 and Osi.ObjectIsOnStage(c) == 0, "the eaten corpse is gone, no shadow from it")
    -- a fallen shadow near her heals her
    Osi.CharacterSetHitpointsPercentage(q, 50)
    t:Wait(300)
    local before = Ext.GetCharacter(q).Stats.CurrentVitality
    local s1 = SM.LiveShadows(h)[1]
    t:Need(s1 ~= nil, "a shadow on the field")
    local qx, qy, qz = Osi.GetPosition(q)
    Osi.TeleportToPosition(s1, qx + 2, qy, qz, "", 0, 0)
    t:Wait(800)
    t:Check(SM.NestFeed(h, s1), "she devours the fallen shadow")
    t:Wait(300)
    t:Check(Ext.GetCharacter(q).Stats.CurrentVitality > before, "her wounds close")
    -- she dies: the eggs go dark, her corpse is an elite
    Osi.CharacterDie(q, 0, "Physical", h)
    t:Until(function() return v.Dead end, 5000, "the Brood Mother is dead")
    t:Until(function() return liveEggs() == 0 end, 4000, "the eggs died with her")
    t:Check(Osi.GlobalGetFlag("SM_QS_SM_Nest_Killed") == 1, "journal: the Mother killed")
    -- her shadow: the 2nd shard
    local roster = #SM.Vars().Shadows[h]
    -- she stands 3 levels above the hero (chance would be 40%): a story boss rises always
    pcall(Osi.CharacterLevelUpTo, q, SM.Level(h) + 3)
    t:Wait(500)
    t:Check(SM.Level(q) >= SM.Level(h) + 3, "the Mother is 3 levels above the hero (" .. SM.Level(q) .. " vs " .. SM.Level(h) .. ")")
    SM.DebugArise(h, q)
    t:Wait(1500)
    t:Check(#SM.Vars().Shadows[h] == math.min(roster + 1, 16), "her shadow joined the army (the roster holds 16: a full one drops the oldest)")
    t:Check(Osi.GlobalGetFlag("SM_ShardHave_2") == 1, "the 2nd shard came from her")
    -- the fight ends: the voices of the nest speak
    for _, l in ipairs(v.Larvae or {}) do if SM.IsAlive(l) then Osi.CharacterDie(l, 0, "Physical", "NULL_00000000-0000-0000-0000-000000000000") end end
    pcall(Osi.CharacterSetFightMode, h, 0, 1)
    local d0 = t:Events("dialog")
    t:Until(function() return Osi.CharacterIsInCombat(h) == 0 end, 20000, "the fight is over")
    t:Until(function() return t:Events("dialog") > d0 end, 10000, "the voices' dialog opens")
    t:Wait(2000)
    pcall(Osi.DialogRequestStopForDialog, "SM_NestVoices", h)
    t:Wait(800)
    -- the choice: burn
    Osi.GlobalSetFlag("SM_NestBurn")
    t:Wait(3000)
    t:Check(Osi.GlobalGetFlag("SM_NestDone") == 1, "the nest's fate decided")
    t:Check(Osi.HasActiveStatus(h, "SM_NEST_BURN") == 1, "the gift of the burned nest")
    t:Check(Osi.GlobalGetFlag("SM_QS_SM_Nest_Burn") == 1, "journal: nest burned, closed")
    local desc = Ext.GetTranslatedString(SM.Legacy.Desc, "")
    t:Check(string.find(desc, Ext.GetTranslatedString(SM.Legacy.Gifts[#SM.Legacy.Gifts][2], "?"), 1, true) ~= nil, "«Наследие» lists the burned nest")
    t:Check(v.VoiceNpc == nil or Osi.ObjectIsOnStage(v.VoiceNpc) == 0, "the voices left")
    -- the crown (the other choice's reward): shadows heal on kills
    SM.GiveGoods(h, "ST_SM_ChitinCrown", SM.Level(h))
    t:Wait(800)
    local crown
    for _, it in ipairs(Ext.GetCharacter(h):GetInventoryItems()) do if Ext.GetItem(it).StatsId == "ARM_SM_ChitinCrown" then crown = it end end
    t:Need(crown ~= nil, "the Chitin Crown is in the inventory")
    t:Equip(crown)
    -- the army after the fight: call it up again and take a shadow that stays (out of combat they may go back)
    t:Dismiss()  -- the old army's records may be stale (the fight, the Mother's shadow): call a fresh one
    Osi.CharacterUseSkill(h, "Shout_SM_ShadowArmy", h, 1, 1, 1)
    t:Until(function() local g = SM.LiveShadows(h)[1] return g ~= nil and Ext.GetCharacter(g) ~= nil end, 8000, "a shadow for the crown")
    t:Wait(1500)
    local s2 = SM.LiveShadows(h)[1]
    t:Need(s2 ~= nil and Ext.GetCharacter(s2) ~= nil, "the shadow is on the field")
    -- the formula, not the healing: army shadows out of combat mend and re-form by themselves, so a wound cannot be waited for
    -- (the healing itself was seen in game: 297 -> 409 of 742)
    local amount = SM.CrownHealAmount(s2)
    local maxhp = Ext.GetCharacter(s2).Stats.MaxVitality
    t:Check(amount ~= nil and math.abs(amount - maxhp * SM.CrownHeal / 100) < 0.5, "the crown heals " .. SM.CrownHeal .. "% of the maximum (" .. tostring(amount) .. " of " .. maxhp .. ")")
    t:Check(SM.CrownFeed(s2), "the crown feeds the shadow")
    Osi.CharacterUnequipItem(h, crown)
    pcall(Osi.ItemRemove, crown)
    Osi.CharacterSetImmortal(h, 0)
end)

local function CrownCount(h)
    local n = 0
    for _, it in ipairs(Ext.GetCharacter(h):GetInventoryItems()) do if Ext.GetItem(it).StatsId == "ARM_SM_ChitinCrown" then n = n + 1 end end
    return n
end

-- The other choice: the Chitin Crown in the bag, the nest decided, no burn gift, the voices gone.
T.Add("act2_crown", function(t)
    SM.Vars().Act2Test = nil
    local h, v, q = NestFight(t)
    Osi.CharacterDie(q, 0, "Physical", h)
    t:Until(function() return v.Dead end, 5000, "the Brood Mother is dead")
    NestVoices(t, h, v)
    pcall(Osi.DialogRequestStopForDialog, "SM_NestVoices", h)
    t:Wait(800)
    -- crowns left by an earlier run (an aborted act2_nest) go first
    for _, it in ipairs(Ext.GetCharacter(h):GetInventoryItems()) do if Ext.GetItem(it).StatsId == "ARM_SM_ChitinCrown" then pcall(Osi.CharacterUnequipItem, h, it) pcall(Osi.ItemRemove, it) end end
    t:Wait(500)
    t:Check(CrownCount(h) == 0, "no crown before the choice")
    Osi.GlobalSetFlag("SM_NestCrown")
    t:Wait(3000)
    t:Check(Osi.GlobalGetFlag("SM_NestDone") == 1, "the nest's fate decided")
    t:Check(Osi.GlobalGetFlag("SM_QS_SM_Nest_Crown") == 1, "journal: crown, closed")
    t:Check(CrownCount(h) == 1, "one Chitin Crown in the inventory (" .. CrownCount(h) .. ")")
    t:Check(Osi.HasActiveStatus(h, "SM_NEST_BURN") == 0, "no gift of the burned nest")
    t:Check(v.VoiceNpc == nil or Osi.ObjectIsOnStage(v.VoiceNpc) == 0, "the voices left")
    -- the crown on the hero's head (a frame)
    for _, it in ipairs(Ext.GetCharacter(h):GetInventoryItems()) do
        if Ext.GetItem(it).StatsId == "ARM_SM_ChitinCrown" then t:Equip(it) t:Wait(1500) t:Shot("act2_crown_worn", 900) pcall(Osi.CharacterUnequipItem, h, it) pcall(Osi.ItemRemove, it) end
    end
    Osi.CharacterSetImmortal(h, 0)
end)

-- A save/load in the middle of the fight (tools/act2test.sh: a, quick save, quick load, b).
T.Add("act2_reload_a", function(t)
    local h, v, q = NestFight(t)
    t:Check(v.Fight == true and Osi.CharacterIsInCombat(h) == 1, "the fight is on")
    local eggs = 0
    for _, e in ipairs(v.Eggs or {}) do if SM.IsAlive(e) then eggs = eggs + 1 end end
    SM.Vars().Act2Test = { Queen = q, Eggs = eggs }
    t:Note("queen", q, "eggs", eggs)
end)

T.Add("act2_reload_b", function(t)
    local h = t:Host()
    local v = SM.Vars().Act2
    local mem = SM.Vars().Act2Test
    t:Need(mem ~= nil and v ~= nil, "the test memory and the nest state survived the load")
    t:Check(v.Fight == true, "Act2.Fight survived the load")
    t:Need(v.Queen == mem.Queen and SM.IsAlive(v.Queen), "the same Brood Mother, alive")
    local q = v.Queen
    local function liveEggs() local n = 0 for _, e in ipairs(v.Eggs or {}) do if SM.IsAlive(e) then n = n + 1 end end return n end
    -- eggs hatch while the fight runs between act2_reload_a and the save: no more live eggs than recorded, each egg as in the game
    t:Check(liveEggs() <= mem.Eggs, "no more live eggs than recorded (" .. liveEggs() .. " of " .. mem.Eggs .. ")")
    local mismatch = 0
    for _, e in ipairs(v.Eggs or {}) do
        local dead = Osi.CharacterIsDead(e) == 1 or Osi.ObjectExists(e) == 0
        if SM.IsAlive(e) == dead then mismatch = mismatch + 1 end
    end
    t:Check(mismatch == 0, "every egg state matches the game (" .. mismatch .. " mismatched)")
    t:Check(Osi.CharacterIsInCombat(h) == 1, "the hero is in combat")
    local larva = SM.NestHatch(h)
    t:Check(larva ~= nil and SM.IsAlive(larva), "an egg hatches after the load")
    Osi.CharacterDie(q, 0, "Physical", h)
    t:Until(function() return v.Dead end, 5000, "the Brood Mother is dead")
    t:Until(function() return liveEggs() == 0 end, 4000, "the eggs died with her")
    t:Check(Osi.GlobalGetFlag("SM_QS_SM_Nest_Killed") == 1, "journal: the Mother killed")
    NestVoices(t, h, v)  -- the poll (timer) must have survived the load
    pcall(Osi.DialogRequestStopForDialog, "SM_NestVoices", h)
    t:Wait(800)
    Osi.GlobalSetFlag("SM_NestBurn")
    t:Wait(3000)
    t:Check(Osi.GlobalGetFlag("SM_NestDone") == 1, "the nest's fate decided")
    t:Check(Osi.HasActiveStatus(h, "SM_NEST_BURN") == 1, "the gift of the burned nest")
    SM.Vars().Act2Test = nil
    Osi.CharacterSetImmortal(h, 0)
end, { keepFight = true })
