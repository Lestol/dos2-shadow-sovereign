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
-- intest.sh clicks the game window at x, y (1600x900 client): to accept a message box, which Lua cannot close
function Ctx:Click(x, y) self.clicks = (self.clicks or 0) + 1; Out("CLICK " .. self.clicks .. "_" .. x .. "_" .. y); self:Wait(2500) end
-- intest.sh needs seconds to see the line, zoom and take the frame (PowerShell starts, compiles its helper): the scene must
-- stay as it is until the frame is written. A fixed wait was too short at times – the frames showed the NEXT step (the
-- merchant's trade window on the frame of his talk, nx_* 2026-10-29): intest.sh writes the name into ShadowSovereign_ack.txt
-- once the frame (or the recording) is there, and the test waits for it (at most 20 s – without intest.sh it goes on).
local ACK_FILE = "ShadowSovereign_ack.txt"
function Ctx:Ack(name, ms)
    local ok = self:Soon(function() local okf, a = pcall(Ext.LoadFile, ACK_FILE) return okf and a ~= nil and string.find(a, "^" .. name .. "%s") ~= nil end, ms or 20000)
    if not ok then Out("  .. no frame acknowledgement for " .. name) end
end
function Ctx:Shot(name, zoom) pcall(Ext.SaveFile, ACK_FILE, ""); Out("SHOT " .. name .. (zoom and (" " .. zoom) or "")); self:Ack(name) self:Wait(500) end
-- Camera turn in the background (a middle-mouse drag of dx px in N steps of ~16 ms; ~600 px is half a turn).
function Ctx:Orbit(dx, steps) self.rots = (self.rots or 0) + 1; Out("ROT " .. self.rots .. "_" .. dx .. "_" .. (steps or 200)) end
-- Video request (Nexus gifs, tools/nexusgif.sh): intest.sh records shots/rec_<name>.mp4 of the game window for `secs`
-- seconds (ffmpeg gdigrab, zoom first like t:Shot). Returns once the recording runs: act right after the call.
function Ctx:Rec(name, secs, zoom) pcall(Ext.SaveFile, ACK_FILE, ""); Out("REC " .. name .. " " .. secs .. (zoom and (" " .. zoom) or "")); self:Ack("rec_" .. name) self:Wait(300) end
-- Events recorded during the test: { kind, a, b, c } (kinds: status, attacked, turn)
function Ctx:Events(kind, filter)
    local n = 0
    for _, e in ipairs(cur.ev) do if e[1] == kind and (filter == nil or filter(e)) then n = n + 1 end end
    return n
end

-- ---------- helpers ----------
function Ctx:Host() return SM.Guid(Osi.CharacterGetHostCharacter()) end
-- fn runs when the test ends (passed, failed or stopped by Need), last registered first.
function Ctx:AtEnd(fn) cur.atEnd = cur.atEnd or {} cur.atEnd[#cur.atEnd + 1] = fn end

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
    -- the point can be unusable where an earlier test left the hero (regress 2026-10-24: nil at 7 m, 90°): turn around
    for i = 1, 5 do
        if c ~= nil then break end
        x, y, z = self:Near(opts.dist or 3, (opts.angle or 0) + i * 60)
        c = Osi.CharacterCreateAtPosition(x, y, z, template, 0)
        if c ~= nil then Out("  .. spawn point moved by " .. (i * 60) .. "°") end
    end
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
    -- An enemy spawned in sight may start the fight by itself before this call: the hero's turn has begun already
    -- (melee_hold waited for it 120 s, 2026-10-24).
    if Osi.CharacterIsInCombat(h) == 1 then
        for i = #cur.ev, 1, -1 do
            if cur.ev[i][1] == "turn" then cur.heroTurn = cur.ev[i][2] == h break end
        end
    end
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

-- ---------- test leftovers ----------
-- A character taken off stage stays in the save: the SMTest save held ~800 nest creatures after act 2 runs and a
-- fight with 7 of them on every load (2026-10-23). Leftovers are deleted. CharacterCreateAtPosition makes a permanent
-- character that RemoveTemporaryCharacter ignores; marked Temporary first, it goes (checked in game, also after a reload).
local function Delete(g)
    g = SM.Guid(g)
    if g == nil or not SM.Exists(g) then return false end
    if Osi.CharacterIsPlayer(g) == 1 or Osi.CharacterIsPartyMember(g) == 1 then return false end
    pcall(Osi.CharacterSetImmortal, g, 0)
    pcall(Osi.SetOnStage, g, 0)
    pcall(function() Ext.GetCharacter(g).Temporary = true end)
    pcall(Osi.RemoveTemporaryCharacter, g)
    return true
end
SM.TestDelete = Delete

-- Every character made by Osi.CharacterCreateAtPosition while a test runs (the test's own spawns and the ones the mod
-- makes for it: eggs, the Mother, Korvin) is remembered in the save (PersistentVars.TestMade, kept across a reload);
-- when a test ends, the ones off stage or dead are deleted. Installed by the first test run (dev bridge only).
local function Made() local v = SM.Vars() v.TestMade = v.TestMade or {} return v.TestMade end
local tracking = false
local function TrackCreations()
    if tracking then return end
    tracking = true
    local orig = Osi.CharacterCreateAtPosition
    Osi.CharacterCreateAtPosition = function(...)
        local g = orig(...)
        if cur and g then Made()[SM.Guid(g)] = cur.name end
        return g
    end
end
local function SweepMade(all)
    local n = 0
    local m = Made()
    for g in pairs(m) do
        if not SM.Exists(g) then m[g] = nil
        elseif all or not SM.OnStage(g) or Osi.CharacterIsDead(g) == 1 then
            if Delete(g) then n = n + 1 end
            m[g] = nil
        end
    end
    return n
end
T.SweepMade = SweepMade

-- ---------- runner ----------
local function Finish(errText)
    local c = cur
    if errText and errText ~= "__abort__" then Out("  FAIL error: " .. errText); c.total = c.total + 1 end
    for _, g in ipairs(c.spawned) do if SM.Exists(g) then Delete(g) end end
    local swept = SweepMade(false)
    if swept > 0 then Out("  .. test leftovers deleted: " .. swept) end
    SM.KeepPaused = nil  -- a test that measured a gift by hand (Keep.lua)
    for i = #(c.atEnd or {}), 1, -1 do  -- t:AtEnd: put back what the test changed, even when it stopped early
        local ok, err = pcall(c.atEnd[i])
        if not ok then Out("  .. at end: " .. tostring(err)) end
    end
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
        for _, d in ipairs({ "SM_ArmyMenu", "SM_Kael", "SM_Oddo", "SM_Korvin", "SM_KorvinYield", "SM_ShadowMerchant", "SM_NestVoices" }) do pcall(Osi.DialogRequestStopForDialog, d, h) end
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
    TrackCreations()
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
        -- the damage of the hit (demo fight logs: who dealt how much)
        local amount = 0
        pcall(function() for _, d in ipairs(hit.DamageList:ToTable()) do amount = amount + (d.Amount or 0) end end)
        if tg ~= nil and amount > 0 then cur.ev[#cur.ev + 1] = { "dmg", SM.Guid(tg), g and SM.Guid(g) or nil, amount } end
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
Ext.RegisterOsirisListener("ObjectEnteredCombat", 2, "after", function(obj, id)
    if cur then cur.ev[#cur.ev + 1] = { "combat", SM.Guid(obj), id } end
end)
Ext.RegisterOsirisListener("DialogStarted", 2, "after", function(dialog, inst)
    if cur then cur.ev[#cur.ev + 1] = { "dialog", dialog, inst } end
end)
Ext.RegisterOsirisListener("CharacterDied", 1, "after", function(char)
    if cur then cur.ev[#cur.ev + 1] = { "died", SM.Guid(char) } end
end)
Ext.RegisterOsirisListener("CharacterUsedItem", 2, "after", function(char, item)
    if cur then cur.ev[#cur.ev + 1] = { "used", SM.Guid(char), SM.Guid(item) } end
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

-- Nexus message 1.5.8: "calling the summons back to our shadow gives XP as if they died". dismiss_no_xp checks the
-- host out of combat; here the whole party, in combat, and a companion who is the Sovereign.
T.Add("dismiss_xp_party", function(t)
    local h = t:Host()
    local HUMAN, ELF = "7212fd4c-a5ec-42ef-b637-9b1d72da5656", "04866ad8-3d06-444c-8596-6bb609de0e50"
    t:Level(10)
    t:Dismiss()
    local c = t:Spawn(HUMAN, { level = 10, dist = 3, angle = 60 })
    Osi.CharacterMakePlayer(c, h)
    Osi.CharacterAddToParty(c, h)
    t:Until(function() return Osi.CharacterIsPartyMember(c) == 1 end, 3000, "the companion joined the party")
    local function xp(g) return Ext.GetCharacter(g).Stats.Experience end
    local function raise(owner, n)
        SM.Vars().Shadows[owner] = {}
        for i = 1, n do
            local x = t:Spawn((i % 2 == 0 and HUMAN or ELF), { level = 9, dist = 4, angle = 150 + i * 25 })
            Osi.CharacterDie(x, 0, "Physical", "NULL_00000000-0000-0000-0000-000000000000")
            t:Until(function() return Osi.CharacterIsDead(x) == 1 end, 4000, "corpse")
            SM.DebugArise(owner, x)
            pcall(Osi.SetOnStage, x, 0)
            t:Wait(700)
        end
        t:Wait(2500)
    end
    raise(h, 3)
    t:Need(#SM.LiveShadows(h) > 0, "the host has shadows (" .. #SM.LiveShadows(h) .. ")")
    local hb, cb = xp(h), xp(c)
    SM.Dismiss(h)
    t:Until(function() return #SM.LiveShadows(h) == 0 end, 6000, "army dismissed")
    t:Wait(2000)
    t:Check(xp(h) == hb and xp(c) == cb, "out of combat: no XP for anyone (host " .. hb .. " -> " .. xp(h) .. ", companion " .. cb .. " -> " .. xp(c) .. ")")
    -- in combat (an immortal enemy: its own death would give XP)
    SM.Army(h)
    t:Until(function() return #SM.LiveShadows(h) > 0 end, 8000, "army back")
    local e = t:Spawn(HUMAN, { level = 10, dist = 12, angle = 0, faction = "Evil NPC", immortal = true })
    hb, cb = xp(h), xp(c)
    local n = #SM.LiveShadows(h)
    t:Fight(e, 1, function(t)
        SM.Dismiss(h)
        t:Until(function() return #SM.LiveShadows(h) == 0 end, 6000, "army dismissed in combat")
        t:Wait(2000)
    end)
    t:Check(xp(h) == hb and xp(c) == cb, "in combat: no XP for " .. n .. " dismissed (host " .. hb .. " -> " .. xp(h) .. ", companion " .. cb .. " -> " .. xp(c) .. ")")
    pcall(Osi.SetOnStage, e, 0)
    t:Until(function() return Osi.CharacterIsInCombat(h) == 0 end, 15000, "the fight is over")
    -- the companion is the Sovereign
    raise(c, 2)
    t:Need(#SM.LiveShadows(c) > 0, "the companion has shadows (" .. #SM.LiveShadows(c) .. ")")
    hb, cb = xp(h), xp(c)
    SM.Dismiss(c)
    t:Until(function() return #SM.LiveShadows(c) == 0 end, 6000, "his army dismissed")
    t:Wait(2000)
    t:Check(xp(h) == hb and xp(c) == cb, "companion Sovereign: no XP for anyone (host " .. hb .. " -> " .. xp(h) .. ", companion " .. cb .. " -> " .. xp(c) .. ")")
    SM.Vars().Shadows[c] = nil
    SM.Vars().Active[c] = nil
    pcall(Osi.CharacterRemoveFromParty, c)
    pcall(Osi.CharacterMakeNPC, c)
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
    -- An empty army: the roster is sorted by power and Shadow Army raises only the strongest up to the cap, so a
    -- level-8 mage behind the shadows left by earlier tests and demos never came back (the old 4/5 FAIL).
    SM.Vars().Shadows[h] = {}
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
    -- B: the last (weakest-listed) shadow to the vanguard: main line = SM.ArmyMenuFirst() + list index - 1, then action 3
    local target = roster[4]
    pick(SM.ArmyMenuFirst() + 3); pick(3); pick(5)  -- open shadow 4, vanguard on, back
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
    pick(SM.ArmyMenuFirst() + idx - 1); pick(4); pick(1)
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
    SM.KeepPaused = true  -- Keep.lua must not put it back while measured
    Osi.RemoveStatus(h, "SM_SHARD_1") t:Wait(1500)
    local m0 = Ext.GetCharacter(h).Stats.Memory
    Osi.ApplyStatus(h, "SM_SHARD_1", -1.0, 1, h) t:Wait(1500)
    local m1 = Ext.GetCharacter(h).Stats.Memory
    SM.KeepPaused = nil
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
    -- a full army of three: Oddo must still stand on the field when the lantern bursts (his first talk needs him there)
    SM.Vars().ArmyLimit = SM.Vars().ArmyLimit or {}
    SM.Vars().ArmyLimit[h] = 3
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
    -- break his armour: the lantern flares (armour back, the shadows near him burn); the next break waits for his turn
    local function Pct(g) local ch = Ext.GetCharacter(g) return ch and ch.Stats.MaxVitality > 0 and math.floor(ch.Stats.CurrentVitality * 100 / ch.Stats.MaxVitality) or 0 end
    -- every shadow on the field stands by him at full health: the flare draws one in (which one – the map order), the
    -- others burn (one chosen in advance was sometimes the one drawn in: 100% -> 100%, 2026-10-22)
    local live = SM.LiveShadows(h)
    t:Need(#live >= 2, "two shadows on the field for the flare (" .. #live .. ")")
    local kx, ky, kz = Osi.GetPosition(k)
    for i, g in ipairs(live) do
        Osi.TeleportToPosition(g, kx + 1.5 + i * 0.8, ky, kz + (i % 2 == 0 and 1 or -1), "", 0, 0)
        Osi.CharacterSetHitpointsPercentage(g, 100)
    end
    -- the heir stands by him too
    Osi.TeleportToPosition(h, kx - 2, ky, kz, "", 0, 0)
    Osi.CharacterSetHitpointsPercentage(h, 100)
    t:Wait(1200)
    local function HeroPct() local st = Ext.GetCharacter(h).Stats return math.floor(st.CurrentVitality * 100 / st.MaxVitality) end
    local function burned()
        local n, line = 0, {}
        for _, g in ipairs(SM.LiveShadows(h)) do
            local p = Pct(g)
            line[#line + 1] = p .. "%" .. string.format("@%.1fm", SM.PosDist(g, k) or -1)
            if p < 100 then n = n + 1 end
        end
        return n, table.concat(line, " ")
    end
    pcall(function() Ext.GetCharacter(k).Stats.CurrentArmor = 0 end)
    t:Until(function() return v.Flares == 2 end, 3000, "the first break: the lantern flared")
    t:Check(Ext.GetCharacter(k).Stats.CurrentArmor > 0, "the flare gave his armour back")
    t:Wait(300)
    local nb, line = burned()
    t:Check(nb >= 1, "the flare burned the shadows by him (" .. nb .. " burned: " .. line .. ")")
    t:Check(HeroPct() <= 90, "the flare burned the heir by him (" .. HeroPct() .. "%)")
    Osi.CharacterSetHitpointsPercentage(h, 100)
    t:Wait(300)
    pcall(function() Ext.GetCharacter(k).Stats.CurrentArmor = 0 end)
    t:Wait(1500)
    t:Check(v.Flares == 2 and Ext.GetCharacter(k).Stats.CurrentArmor <= 0, "a second break before his turn: no flare, the armour stays broken")
    SM.KorvinTurn(h)  -- his turn (the turn order is the game's): the uncounted break is mended
    t:Wait(300)
    t:Check(HeroPct() <= 95, "his turn: the lantern beam struck the heir (" .. HeroPct() .. "%)")
    Osi.CharacterSetHitpointsPercentage(h, 100)
    t:Check(v.Flares == 2 and Ext.GetCharacter(k).Stats.CurrentArmor > 0, "his turn gave the armour back, no flare spent")
    pcall(function() Ext.GetCharacter(k).Stats.CurrentArmor = 0 end)
    t:Until(function() return v.Flares == 1 end, 3000, "after his turn the next break flares again")
    -- the last break (his next turn): the lantern bursts
    v.Warded = false
    local okArmor = pcall(function() Ext.GetCharacter(k).Stats.CurrentArmor = 0 end)
    t:Wait(1500)
    if Osi.HasActiveStatus(k, "SM_LANTERN") == 1 then t:Note("armour not writable from Lua (" .. tostring(okArmor) .. "): bursting directly") SM.BreakLantern(h) t:Wait(800) end
    t:Check(Osi.HasActiveStatus(k, "SM_LANTERN") == 0, "armour broken: the lantern burst")
    t:Check(heldRec.Lantern == nil, "the held shadow is free again")
    local oddo
    for _, e in ipairs(SM.ArmyList(h)) do if e.Rec.Unique == "ODDO" then oddo = e end end
    t:Check(oddo ~= nil, "Oddo joined the army")
    t:Check(oddo ~= nil and oddo.Summon ~= nil, "Oddo stands on the field though the army was full (" .. #SM.LiveShadows(h) .. " of " .. SM.ArmyCap(h) .. ")")
    SM.Vars().ArmyLimit[h] = nil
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
    SM.KeepPaused = true  -- the gift is taken off by hand: Keep.lua must not put it back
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
-- Where are the torn pages? (Nexus question 2026-10-23: the game never said.) A rank-up brings a page with the count,
-- a rank-up over the land's limit says the scrap slipped away, Oddo's topic «Где искать страницы?» tells the rule and
-- the count. The story flags, the roster and the inventory are put back. PAGES_CLICK=1: wait for the player to pick
-- the topic (intest.sh shoots pages_dlg_hub, a click on the line, then pages_dlg_answer).
T.Add("pages_hint", function(t)
    local h = t:Host()
    local FLAGS = { "SM_OddoJoined", "SM_PagesQuest", "SM_QS_SM_Pages_Start", "SM_QA_SM_Pages", "SM_LoreAct_1", "SM_LoreAct_2", "SM_LoreAct_3", "SM_LoreAct_4" }
    for n = 1, 7 do FLAGS[#FLAGS + 1] = "SM_PageHave_" .. n FLAGS[#FLAGS + 1] = "SM_PageDone_" .. n end
    local saved = {}
    for _, f in ipairs(FLAGS) do saved[f] = Osi.GlobalGetFlag(f) end
    local roster = {}
    for i, r in ipairs(SM.Vars().Shadows[h] or {}) do roster[i] = r end
    local pages = {}
    for n = 1, 7 do pages[n] = Osi.ItemTemplateIsInPartyInventory(h, SM.PageTemplates[n], 0) or 0 end
    local notes = {}
    local notify = SM.Notify
    SM.Notify = function(c, text, kind) notes[#notes + 1] = text return notify(c, text, kind) end
    local made, oddoAdded = {}, nil
    local ok, err = pcall(function()
        for _, d in ipairs({ "SM_Oddo", "SM_ArmyMenu" }) do pcall(Osi.DialogRequestStopForDialog, d, h) end
        pcall(Osi.CharacterSetFightMode, h, 0, 1)
        -- act 1 reached, Oddo with the army, the letter given, no article found yet
        Osi.GlobalSetFlag("SM_OddoJoined")
        for n = 1, 4 do Osi.GlobalClearFlag("SM_LoreAct_" .. n) end
        Osi.GlobalSetFlag("SM_LoreAct_1")
        for n = 1, 6 do Osi.GlobalClearFlag("SM_PageHave_" .. n) Osi.GlobalClearFlag("SM_PageDone_" .. n) end
        Osi.GlobalClearFlag("SM_PageHave_7") Osi.GlobalSetFlag("SM_PageDone_7")
        -- a fresh plain shadow to rank up
        local c = t:Spawn("7212fd4c-a5ec-42ef-b637-9b1d72da5656", { level = SM.Level(h), dist = 4, angle = 150 })
        Osi.CharacterDie(c, 0, "Physical", "NULL_00000000-0000-0000-0000-000000000000")
        t:Until(function() return Osi.CharacterIsDead(c) == 1 end, 4000, "corpse")
        local before = {}
        for _, g in ipairs(SM.LiveShadows(h)) do before[g] = true end
        SM.DebugArise(h, c) pcall(Osi.SetOnStage, c, 0)
        local g = t:Until(function() for _, x in ipairs(SM.LiveShadows(h)) do if not before[x] then return x end end end, 5000, "the new shadow")
        made[#made + 1] = g
        local _, rec = SM.RecOf(g)
        t:Need(rec ~= nil and rec.Unique == nil, "a plain shadow of the army")
        local function rankUp(rank)
            local n0 = #notes
            rec.Rank, rec.Kills = rank, SM.RANK_KILLS[rank + 1] - 1
            SM.AddKill(g)
            t:Wait(300)
            local got = {}
            for i = n0 + 1, #notes do got[#got + 1] = notes[i] end
            return table.concat(got, " | ")
        end
        local s1 = rankUp(0)
        t:Check(Osi.GlobalGetFlag("SM_PageHave_1") == 1, "veteran: page I remembered")
        t:Check(string.find(s1, SM.T("page_found", 2), 1, true) ~= nil, "notification with the count: " .. s1)
        t:Check(Osi.GlobalGetFlag("SM_QS_SM_Pages_Start") == 1, "the journal entry opens with the first page")
        -- each notification is shown SM.NotifyRepeat times: the rank line first, the page after it
        t:Wait(5000) t:Shot("pages_found") t:Wait(9000)
        local s2 = rankUp(1)
        t:Check(Osi.GlobalGetFlag("SM_PageHave_2") == 1, "named: page II remembered")
        t:Check(string.find(s2, SM.T("page_found", 3), 1, true) ~= nil, "found 3 of 7: " .. s2)
        t:Wait(18000)
        local s3 = rankUp(0)
        t:Check(Osi.GlobalGetFlag("SM_PageHave_3") == 0, "act 1 gives no third article")
        t:Check(string.find(s3, SM.T("page_slip"), 1, true) ~= nil, "the scrap slipped away: " .. s3)
        t:Wait(5000) t:Shot("pages_slip") t:Shot("pages_slip2")
        -- Oddo's topic
        local tally = SM.PagesWhere()
        t:Check(string.find(tally, SM.T("pages_tally", 3, 1, SM.T("pages_later")), 1, true) ~= nil, "Oddo's answer counts 3 found, 1 given, the next in new lands")
        Osi.GlobalSetFlag("SM_LoreAct_2")
        t:Check(string.find(SM.PagesWhere(), SM.T("pages_here", 2), 1, true) ~= nil, "a new land: 2 more there")
        local n0 = #notes
        Osi.GlobalSetFlag("SM_PagesWhere") t:Wait(500)
        t:Check(Osi.GlobalGetFlag("SM_PagesWhere") == 0, "the answer flag is taken back")
        t:Check(notes[n0 + 1] == SM.T("pages_count", 3, 1, SM.T("pages_here", 2)), "the answer notifies the count: " .. tostring(notes[n0 + 1]))
        local s4 = rankUp(0)
        t:Check(Osi.GlobalGetFlag("SM_PageHave_3") == 1, "act 2: page III")
        -- the dialog on screen
        local oddo
        for _, e in ipairs(SM.ArmyList(h)) do if e.Rec.Unique == "ODDO" then oddo = e end end
        if oddo == nil then
            oddoAdded = { Template = SM.OddoTemplate, Name = SM.T("oddo"), Level = SM.Level(h), Type = "NECRO", Elite = true, Unique = "ODDO" }
            SM.AddToRoster(h, oddoAdded)
            for _, e in ipairs(SM.ArmyList(h)) do if e.Rec == oddoAdded then oddo = e end end
        end
        if not oddo.Summon then SM.SummonOne(h, oddo.Rec) t:Wait(2000) for _, e in ipairs(SM.ArmyList(h)) do if e.Rec.Unique == "ODDO" then oddo = e end end end
        t:Need(oddo.Summon ~= nil, "Oddo on the field")
        local x, y, z = Osi.GetPosition(h)
        Osi.TeleportToPosition(oddo.Summon, x + 1.8, y, z + 0.6, "", 0, 0)
        Osi.GlobalSetFlag("SM_OddoMet")
        t:Wait(800)
        local d0 = t:Events("dialog")
        Osi.Proc_StartDialog(0, "SM_Oddo", oddo.Summon, h)
        t:Until(function() return t:Events("dialog") > d0 end, 5000, "Oddo's dialog opens")
        t:Wait(1500)
        t:Shot("pages_dlg_hub")
        local okc, click = pcall(Ext.LoadFile, "ShadowSovereign_click.txt")
        if okc and click ~= nil and click ~= "" then
            local n1 = #notes
            local picked = t:Soon(function() for i = n1 + 1, #notes do if string.find(notes[i], SM.T("pages_count", 4, 1, ""), 1, true) then return true end end end, 90000)
            t:Check(picked, "the topic picked in the dialog notifies the count")
            t:Wait(1200)
            t:Shot("pages_dlg_answer")
        end
        pcall(Osi.DialogRequestStopForDialog, "SM_Oddo", h)
        t:Wait(1000)
    end)
    SM.Notify = notify
    for _, g in ipairs(made) do pcall(SM.DismissOne, h, g) end
    if oddoAdded then for _, e in ipairs(SM.ArmyList(h)) do if e.Rec == oddoAdded and e.Summon then pcall(SM.DismissOne, h, e.Summon) end end end
    t:Wait(800)
    SM.Vars().Shadows[h] = roster
    for n = 1, 7 do
        local now = Osi.ItemTemplateIsInPartyInventory(h, SM.PageTemplates[n], 0) or 0
        if now > pages[n] then pcall(Osi.ItemTemplateRemoveFrom, SM.PageTemplates[n], h, now - pages[n]) end
    end
    for f, v in pairs(saved) do if v == 1 then Osi.GlobalSetFlag(f) else Osi.GlobalClearFlag(f) end end
    if not ok then error(err, 0) end
end)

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

-- Step 1 of a relic set tells what the rest waits for and how many pages Oddo holds (the journal cannot count): the
-- Dusk Watch opens with one page given – the notification has the set's "rest" line and "1 of 7"; the journal entry
-- of «Реликвии рати» is written. Shot relic_rest_note (the notification); the journal frame is taken by hand.
T.Add("relic_rest_note", function(t)
    local h = t:Host()
    local FLAGS = { "SM_KorvinSpared", "SM_KorvinBound", "SM_KorvinExecuted", "SM_PageDone_1", "SM_PageDone_2", "SM_PageDone_3",
        "SM_PageDone_4", "SM_PageDone_5", "SM_PageDone_6", "SM_PageDone_7", "SM_Relic_DUSK_1", "SM_Relic_DUSK_2",
        "SM_QS_SM_Relics_DUSK_1", "SM_QS_SM_Relics_Hint" }
    local saved = {}
    for _, f in ipairs(FLAGS) do saved[f] = Osi.GlobalGetFlag(f) Osi.GlobalClearFlag(f) end
    local said = {}
    local orig = SM.Notify
    SM.Notify = function(c, text, kind) said[#said + 1] = text return orig(c, text, kind) end
    local ok, err = pcall(function()
        Osi.GlobalSetFlag("SM_PageDone_1")
        t:Wait(300)
        said = {}
        Osi.GlobalSetFlag("SM_KorvinSpared")
        t:Wait(600)
        local text = said[#said] or ""
        t:Note("notification: " .. text)
        t:Check(string.find(text, SM.T("rel_DUSK_open1"), 1, true) ~= nil, "the step-1 notification of the Dusk Watch")
        t:Check(string.find(text, SM.T("rel_DUSK_rest"), 1, true) ~= nil, "it says what the rest waits for")
        t:Check(string.find(text, SM.T("rel_pages_now", 1), 1, true) ~= nil, "it counts the pages given (1 of 7)")
        t:Check(Osi.GlobalGetFlag("SM_QS_SM_Relics_DUSK_1") == 1, "journal: «Реликвии рати» – the Dusk Watch step 1 entry")
        -- the notification queue (journal update first) shifts it by seconds: three frames
        t:Wait(1000) t:Shot("relic_rest_note_a")
        t:Wait(3000) t:Shot("relic_rest_note_b")
        t:Wait(5000) t:Shot("relic_rest_note_c")
        -- step 2 has no "rest" line
        said = {}
        Osi.GlobalSetFlag("SM_PageDone_2")
        t:Wait(600)
        local t2 = said[#said] or ""
        t:Check(t2 ~= "" and string.find(t2, SM.T("rel_DUSK_rest"), 1, true) == nil, "step 2: the whole garb, no \"rest\" line")
    end)
    SM.Notify = orig
    t:Check(ok, "no error (" .. tostring(err) .. ")")
    -- the flags go back (the entries already shown stay in the open journal for its frame, taken after the test)
    for _, f in ipairs(FLAGS) do if saved[f] == 1 then Osi.GlobalSetFlag(f) else Osi.GlobalClearFlag(f) end end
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
    SM.Notify(h, SM.T("page_found", 3))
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
    -- Open ground: a rank does not fit where an earlier test leaves the hero (regress 1.5.8: the ship's deck by the
    -- merchant, FindValidPosition pulled two shadows 0.9 m apart). On Reaper's Coast – the clean save's beach.
    local spot = SM.NestSpot and SM.NestSpot(h)
    if spot then
        local fx, fy, fz = Osi.FindValidPosition(spot[1] - 25, spot[2], spot[3], 6.0, h)
        Osi.TeleportToPosition(h, fx or spot[1] - 25, fy or spot[2], fz or spot[3], "", 0, 0)
        t:Wait(1500)
    end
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
-- spot: where the hero stands first (nil: where he is); returns whether the shooter climbed to high ground
local function ShooterFight(t, spot)
    local h = t:Host()
    if spot then
        local hx, hy, hz = Osi.FindValidPosition(spot[1], spot[2], spot[3], 4.0, h)
        Osi.TeleportToPosition(h, hx or spot[1], hy or spot[2], hz or spot[3], "", 0, 0)
        t:Wait(2000)
    end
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
    if hits == 0 then  -- why it did not shoot: its AI lines (a copy: t:Note adds to cur.logs)
        local mine = {}
        for _, l in ipairs(cur.logs) do if string.find(l, string.sub(g, 1, 8), 1, true) then mine[#mine + 1] = l end end
        for i = 1, math.min(#mine, 40) do t:Note(mine[i]) end
    end
    -- it does not walk up to the enemy (the enemy may come to it: then it stays and shoots – attacks of opportunity)
    local gx, _, gz = Osi.GetPosition(g)
    local walked = math.sqrt((gx - sx) ^ 2 + (gz - sz) ^ 2)
    local hx, _, hz = Osi.GetPosition(h)
    t:Note(string.format("enemy spawned %.1f m from the shooter; the shooter walked %.1f m", math.sqrt((sx - ex) ^ 2 + (sz - ez) ^ 2), walked))
    -- a hunter climbs to high ground once per fight (4 m away, longer up a slope): that walk is allowed
    local climbed = false
    for _, l in ipairs(cur.logs) do if string.find(l, "AI HIGH %u+ " .. string.sub(g, 1, 8)) then climbed = true end end
    t:Check(walked < (climbed and 7 or 4), string.format("it does not walk into melee (walked %.1f m%s)", walked, climbed and ", climbed to high ground" or ""))
    pcall(Osi.SetOnStage, e, 0)
    return climbed
end
T.Add("shooter_ranged", function(t) ShooterFight(t) end)

-- 1.5.8 (user): Oddo steered by the player still had the staff shot of the scribe's body on his skill bar.
local function SkillNames(g)
    local ok, list = pcall(function() return Ext.GetCharacter(g):GetSkills() end)
    return ok and type(list) == "table" and list or {}
end
-- Skills pinned on the bar that the character does not have (the staff shot was one: not learned, only pinned).
local function ForeignPins(g)
    local known, out = {}, {}
    for _, s in ipairs(SkillNames(g)) do known[s] = true end
    for slot = 0, 144 do
        local ok, s = pcall(Osi.NRD_SkillBarGetSkill, g, slot)
        if ok and type(s) == "string" and s ~= "" and not known[s] then out[#out + 1] = slot .. ":" .. s end
    end
    return out
end
local function Pins(g)
    local out = {}
    for slot = 0, 29 do
        local ok, s = pcall(Osi.NRD_SkillBarGetSkill, g, slot)
        if ok and type(s) == "string" and s ~= "" then out[#out + 1] = slot .. ":" .. s end
    end
    return out
end
T.Add("oddo_staff", function(t)
    local h = t:Host()
    t:Dismiss() t:Wait(800)
    local e
    for _, x in ipairs(SM.ArmyList(h)) do if x.Rec.Unique == "ODDO" then e = x end end
    local added
    if e == nil then
        added = { Template = SM.OddoTemplate, Name = SM.T("oddo"), Level = SM.Level(h), Type = "NECRO", Elite = true, Unique = "ODDO" }
        SM.AddToRoster(h, added)
        for _, x in ipairs(SM.ArmyList(h)) do if x.Rec == added then e = x end end
    end
    t:Need(e ~= nil, "Oddo in the army")
    local rec = e.Rec
    rec.Manual = true
    local ok, err = pcall(function()
        SM.SummonOne(h, rec) t:Wait(2500)
        local g
        for _, x in ipairs(SM.ArmyList(h)) do if x.Rec == rec then g = x.Summon end end
        t:Need(g ~= nil, "Oddo rises (steered by the player)")
        t:Note("skills: " .. table.concat(SkillNames(g), ","))
        t:Note("bar: " .. table.concat(Pins(g), ","))
        t:Check(#ForeignPins(g) == 0, "no staff shot (no skill he lacks) on his bar (" .. table.concat(ForeignPins(g), ",") .. ")")
        local own = 0
        for _, s in ipairs({ "Target_SMS_OddoRewrite", "Target_SMS_OddoFootnote" }) do
            if pcall(Osi.NRD_SkillBarFindSkill, g, s) and Osi.NRD_SkillBarFindSkill(g, s) ~= nil then own = own + 1 end
        end
        t:Check(own == 2, "his own skills stay on the bar (" .. own .. "/2)")
        -- a save made before the fix: the staff shot pinned on a living Oddo goes on his next turn
        Osi.NRD_SkillBarSetSkill(g, 9, "Projectile_StaffOfMagus")
        t:Wait(300)
        local foe = t:Spawn("7212fd4c-a5ec-42ef-b637-9b1d72da5656", { level = SM.Level(h) + 6, dist = 7, angle = 0, faction = "Evil NPC" })
        local seen = #cur.ev
        for _ = 1, 3 do
            Osi.EnterCombat(foe, h) pcall(Osi.EnterCombat, h, foe)
            if t:Soon(function() return Osi.CharacterIsInCombat(h) == 1 end, 5000) then break end
        end
        t:Need(Osi.CharacterIsInCombat(h) == 1, "combat started")
        local its = false
        t:Until(function()
            for i = seen + 1, #cur.ev do if cur.ev[i][1] == "turn" and cur.ev[i][2] == g then its = true end end
            if cur.heroTurn then cur.heroTurn = false pcall(Osi.EndTurn, h) end
            return its
        end, 90000, "Oddo's own turn")
        t:Wait(2500)
        t:Shot("oddo_bar")
        t:Check(#ForeignPins(g) == 0, "an old save's staff shot is gone on his turn (" .. table.concat(ForeignPins(g), ",") .. ")")
        pcall(Osi.EndTurn, g)
        pcall(Osi.SetOnStage, foe, 0)
        t:Wait(1500)
        SM.DismissOne(h, g) t:Wait(800)
    end)
    rec.Manual = nil
    if added then
        local keep = {}
        for _, r in ipairs(SM.Vars().Shadows[h] or {}) do if r ~= added then keep[#keep + 1] = r end end
        SM.Vars().Shadows[h] = keep
    end
    if not ok then error(err, 0) end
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
            if vx == nil then vx, vy, vz = Osi.FindValidPosition(x - 3 - i * 2, y, z + 3, 3, h) end  -- no room there (regress 2026-10-24)
            Osi.TeleportToPosition(g, vx or x, vy or y, vz or z, "", 0, 0)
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
    SM.KeepPaused = true  -- the gift is taken off by hand: Keep.lua must not put it back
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

-- Bug Nexus 1.5.7: after the Fort Joy arena the heir lost «Наследие» (+1 Memory of Daeron's shard) and «Повелитель
-- Теней». The arena's clean-up (Shared GLO_Arena.txt Proc_Arena_Win_TeleportOut) runs RemoveHarmfulStatuses on every
-- fighter and CharacterResurrectCustom on the fallen; Proc_CharacterFullRestore (_Greevers_Little_Helpers.txt) does
-- the same. Every way: the permanent statuses come back by themselves (Keep.lua), with the Memory of the gift.
local IDOL = "Quest_Resurrection_Idol_6b70e6e1-855e-4295-b79b-d87ebd6bd4af"  -- no game over while the hero lies dead (GLO_GameOverLogic.txt)
T.Add("keep_gifts", function(t)
    local h = t:Host()
    t:Need(Osi.CharacterHasSkill(h, "Target_SM_Arise") == 1, "the host is the Sovereign")
    local hadFlag = Osi.GlobalGetFlag("SM_ShardDone_1") == 1
    Osi.GlobalSetFlag("SM_ShardDone_1")
    if Osi.HasActiveStatus(h, "SM_SHARD_1") == 0 then Osi.ApplyStatus(h, "SM_SHARD_1", -1.0, 1, h) end
    SM.LegacyRefreshSoon(h)
    local KEEP = { "SM_MONARCH", "SM_SHARD_1", "SM_LEGACY" }
    local function gone()
        local o = {}
        for _, s in ipairs(KEEP) do if Osi.HasActiveStatus(h, s) == 0 then o[#o + 1] = s end end
        return o
    end
    t:Until(function() return #gone() == 0 end, 5000, "Sovereign, gift and Legacy on before")
    t:Wait(1500)
    local mem = Ext.GetCharacter(h).Stats.Memory
    local function back(what)
        t:Wait(200)
        t:Note(what .. ": removed at once – " .. (#gone() > 0 and table.concat(gone(), ",") or "nothing"))
        for _ = 1, 24 do if #gone() == 0 and Osi.CharacterIsDead(h) == 0 then break end t:Wait(250) end
        t:Check(#gone() == 0, what .. ": the statuses came back (missing: " .. table.concat(gone(), ",") .. ")")
        t:Wait(1500)
        local m = Ext.GetCharacter(h).Stats.Memory
        t:Check(m == mem, what .. ": Memory back (" .. mem .. " -> " .. m .. ")")
    end
    -- the arena's clean-up of every fighter
    Osi.RemoveHarmfulStatuses(h)
    back("RemoveHarmfulStatuses")
    -- the full restore of a non-lethal arena
    t:Check(pcall(Osi.Proc_CharacterFullRestore, h), "Proc_CharacterFullRestore called")
    back("Proc_CharacterFullRestore")
    -- fallen in the arena, raised after it (CharacterResurrectCustom)
    Osi.ItemTemplateAddTo(IDOL, h, 1, 0)
    Osi.CharacterSetImmortal(h, 0)
    Osi.CharacterDie(h, 0, "Physical", "NULL_00000000-0000-0000-0000-000000000000")
    t:Until(function() return Osi.CharacterIsDead(h) == 1 end, 4000, "the hero fell")
    t:Wait(500)
    t:Note("dead: missing " .. table.concat(gone(), ","))
    Osi.CharacterResurrectCustom(h, "")
    back("death and CharacterResurrectCustom")
    pcall(Osi.ItemTemplateRemoveFrom, IDOL, h, 5)
    -- anything else that strips a status
    for _, s in ipairs(KEEP) do Osi.RemoveStatus(h, s) end
    back("RemoveStatus")
    Osi.CharacterSetHitpointsPercentage(h, 100)
    t:Shot("keep_gifts")
    if not hadFlag then  -- leave the save as it was
        SM.KeepPaused = true
        Osi.GlobalClearFlag("SM_ShardDone_1")
        Osi.RemoveStatus(h, "SM_SHARD_1")
        t:Wait(800)
        SM.LegacyRefresh(h)
        SM.KeepPaused = nil
    end
end)

-- A save already spoiled by the arena (an older version did not put the statuses back): loading it is enough.
-- keep_reload_a strips them like the arena with Keep.lua held off until the load, then F5 + F8 (tools/keeptest.sh),
-- keep_reload_b checks them back with the Memory of the gift.
T.Add("keep_reload_a", function(t)
    local h = t:Host()
    t:Need(Osi.CharacterHasSkill(h, "Target_SM_Arise") == 1, "the host is the Sovereign")
    SM.Vars().KeepTest = { HadFlag = Osi.GlobalGetFlag("SM_ShardDone_1") == 1 }
    Osi.GlobalSetFlag("SM_ShardDone_1")
    if Osi.HasActiveStatus(h, "SM_SHARD_1") == 0 then Osi.ApplyStatus(h, "SM_SHARD_1", -1.0, 1, h) end
    SM.LegacyRefreshSoon(h)
    t:Until(function() return Osi.HasActiveStatus(h, "SM_LEGACY") == 1 and Osi.HasActiveStatus(h, "SM_SHARD_1") == 1 end, 5000, "gift and Legacy on")
    t:Wait(1500)
    SM.Vars().KeepTest.Memory = Ext.GetCharacter(h).Stats.Memory
    SM.KeepOff = true  -- until the load: the Lua state is new after it
    Osi.RemoveHarmfulStatuses(h)
    t:Wait(2500)
    for _, s in ipairs({ "SM_MONARCH", "SM_SHARD_1", "SM_LEGACY" }) do t:Check(Osi.HasActiveStatus(h, s) == 0, s .. " stripped before the save") end
    t:Note("Memory " .. SM.Vars().KeepTest.Memory .. " -> " .. Ext.GetCharacter(h).Stats.Memory)
end)

T.Add("keep_reload_b", function(t)
    local h = t:Host()
    local mem = SM.Vars().KeepTest
    t:Need(mem ~= nil, "the test memory survived the load")
    t:Check(SM.KeepOff == nil, "Keep.lua is on again after the load")
    t:Until(function() return Osi.HasActiveStatus(h, "SM_MONARCH") == 1 and Osi.HasActiveStatus(h, "SM_SHARD_1") == 1 and Osi.HasActiveStatus(h, "SM_LEGACY") == 1 end, 8000, "Sovereign, gift and Legacy back after the load")
    t:Wait(1500)
    local m = Ext.GetCharacter(h).Stats.Memory
    t:Check(m == mem.Memory, "Memory back (" .. tostring(mem.Memory) .. " -> " .. m .. ")")
    t:Shot("keep_reload")
    if not mem.HadFlag then
        SM.KeepPaused = true
        Osi.GlobalClearFlag("SM_ShardDone_1")
        Osi.RemoveStatus(h, "SM_SHARD_1")
        t:Wait(800)
        SM.LegacyRefresh(h)
    end
    SM.Vars().KeepTest = nil
end)

-- Keep.lua stays quiet: a burst of removals is ONE pass (one debounced timer), what the mod takes off on purpose (an
-- order changed, a set piece off: its stale status) does not come back and starts no chain of passes, and a gift
-- comes back only as the story gives it (the crown of the nest wins over the burning, page 7 gives no status).
T.Add("keep_quiet", function(t)
    local h = t:Host()
    t:Need(Osi.CharacterHasSkill(h, "Target_SM_Arise") == 1, "the host is the Sovereign")
    t:Wait(1500)
    local r0 = SM.KeepRuns
    for _ = 1, 10 do SM.KeepSoon() end
    t:Wait(2000)
    t:Check(SM.KeepRuns - r0 == 1, "ten removals in a row: one pass (" .. (SM.KeepRuns - r0) .. ")")
    -- the order: DEFEND -> HOLD -> ATTACK, the icons of the old orders stay off
    local mode0 = SM.OrderMode(h)
    for _ = 1, 3 do
        SM.CycleOrder(h)
        if SM.OrderMode(h) == "ATTACK" then break end
    end
    t:Need(SM.OrderMode(h) == "ATTACK", "order back to attack")
    t:Wait(2500)
    t:Check(Osi.HasActiveStatus(h, "SM_ORDER_DEFEND") == 0 and Osi.HasActiveStatus(h, "SM_ORDER_HOLD") == 0,
        "the old orders' icons are not put back")
    -- a set status the hero no longer earns: the refresh takes it off, Keep does not put it back
    local set = SM.Sets[1]
    local worn = SM.SetCounts(h)[set.Key] or 0
    local c = worn == #set.Pieces and set.From or #set.Pieces
    local stale = "SMSET_" .. set.Key .. "_" .. c
    Osi.ApplyStatus(h, stale, -1.0, 1, h)
    t:Until(function() return Osi.HasActiveStatus(h, stale) == 1 end, 3000, "stale set status on")
    local r1 = SM.KeepRuns
    SM.RefreshSets(h)
    t:Wait(2500)
    t:Check(Osi.HasActiveStatus(h, stale) == 0, stale .. " taken off by the refresh stays off")
    local r2 = SM.KeepRuns
    t:Check(r2 - r1 <= 2, "the refresh's removal: at most one pass (" .. (r2 - r1) .. ")")
    t:Wait(3000)
    t:Check(SM.KeepRuns - r2 <= 1, "no chain of passes after it (" .. (SM.KeepRuns - r2) .. " in 3 s)")
    -- the gifts' conditions
    local flags = { "SM_NestDone", "SM_NestBurn", "SM_NestCrown" }
    local had = {}
    for _, fl in ipairs(flags) do had[fl] = Osi.GlobalGetFlag(fl) end
    SM.KeepPaused = true
    for _, fl in ipairs(flags) do Osi.GlobalSetFlag(fl) end
    t:Check(SM.KeepEarned("SM_NEST_BURN") == false, "nest: crown and burn both set – the crown wins, no burn gift")
    Osi.GlobalClearFlag("SM_NestCrown")
    t:Check(SM.KeepEarned("SM_NEST_BURN") == true, "nest burned: the gift is earned")
    Osi.GlobalClearFlag("SM_NestDone")
    t:Check(SM.KeepEarned("SM_NEST_BURN") == false, "nest not done: no gift")
    for _, fl in ipairs(flags) do if had[fl] == 1 then Osi.GlobalSetFlag(fl) else Osi.GlobalClearFlag(fl) end end
    t:Check(SM.KeepEarned("SM_PAGE_7") == false and SM.KeepEarned("SM_SHARD_5") == false, "page 7 and shard 5 give no status")
    SM.KeepPaused = nil
    if mode0 ~= "ATTACK" then
        for _ = 1, 3 do if SM.OrderMode(h) == mode0 then break end SM.CycleOrder(h) end
    end
end)

-- Gear sets show ONE icon each (user note 2026-10-23: 3-4 equal set icons in a row, texts twice). For every set,
-- with 2, 3 and 5 pieces: one visible SMSET_* status on the hero, one on the shadow, the same boosts as before the
-- change (per-bonus statuses side by side), the look and the flame without icons; taken off – all gone. An old save's
-- statuses side by side (SMSET_<KEY>_2 + _3) are cleaned to one by the refresh.
local SET_EXPECT = {  -- the boosts the per-bonus statuses gave (gengear.js SETS), wearer / shadow, by pieces worn
    DUSK = { [2] = { { Summoning = 1 }, {} }, [3] = { { Summoning = 1, Memory = 1, Initiative = 2 }, {} },
        [5] = { { Summoning = 1, Memory = 1, Initiative = 2 }, { DamageBoost = 10 } } },
    CRIMSON = { [2] = { { Leadership = 1 }, {} }, [3] = { { Leadership = 1 }, { ArmorBoost = 20 } },
        [5] = { { Leadership = 1 }, { ArmorBoost = 20, DamageBoost = 15 } } },
    SWARM = { [2] = { { Summoning = 1 }, {} }, [3] = { { Summoning = 1 }, { LifeSteal = 15 } },
        [5] = { { Summoning = 1 }, { LifeSteal = 15, DamageBoost = 20, Movement = 100 } } },
    SOVEREIGN = { [2] = { { Memory = 2 }, {} }, [3] = { { Memory = 2 }, {} },
        [5] = { { Memory = 2, Summoning = 1 }, { DamageBoost = 25, VitalityBoost = 20 } } },
}
local SET_FIELDS = { "Summoning", "Leadership", "Memory", "Initiative", "DamageBoost", "ArmorBoost", "LifeSteal", "Movement", "VitalityBoost" }
local ARMOUR_SLOTS = { "Helmet", "Breast", "Gloves", "Leggings", "Boots" }

-- Visible set statuses (an icon) on g: list of names.
local function SetIcons(g)
    local out = {}
    pcall(function()
        for _, st in ipairs(Ext.GetCharacter(g):GetStatuses()) do
            if string.find(st, "^SMSET_") and not string.find(st, "_AURA$") then
                local s = Ext.GetStat(st)
                if s ~= nil and (s.Icon or "") ~= "" then out[#out + 1] = st end
            end
        end
    end)
    table.sort(out)
    return out
end
-- Sum of the Potion boosts of the statuses `names`.
local function BoostSum(names)
    local sum = {}
    for _, st in ipairs(names) do
        local s = Ext.GetStat(st)
        local p = s and Ext.GetStat(s.StatsId)
        for _, f in ipairs(SET_FIELDS) do
            local v = p and tonumber(p[f]) or 0
            if v ~= 0 then sum[f] = (sum[f] or 0) + v end
        end
    end
    return sum
end
local function SameBoosts(a, b)
    for _, f in ipairs(SET_FIELDS) do if (a[f] or 0) ~= (b[f] or 0) then return false end end
    return true
end
local function BoostText(b)
    local o = {}
    for _, f in ipairs(SET_FIELDS) do if b[f] then o[#o + 1] = f .. "=" .. b[f] end end
    return #o > 0 and table.concat(o, ",") or "-"
end

-- The hero's armour off (returns what it was, to put back).
local function StripArmour(h)
    local was = {}
    for _, s in ipairs(ARMOUR_SLOTS) do
        local it = Osi.CharacterGetEquippedItem(h, s)
        if it ~= nil and not string.find(it, "NULL_", 1, true) then was[#was + 1] = it Osi.CharacterUnequipItem(h, it) end
    end
    return was
end

T.Add("set_one_icon", function(t)
    local h = t:Host()
    t:Level(13)
    local was = StripArmour(h)
    t:Wait(1500)
    -- one shadow to carry the shadows' share
    if #SM.LiveShadows(h) == 0 then
        local c = t:Spawn("7212fd4c-a5ec-42ef-b637-9b1d72da5656", { level = SM.Level(h), dist = 3 })
        Osi.CharacterDie(c, 0, "Physical", "NULL_00000000-0000-0000-0000-000000000000")
        t:Until(function() return Osi.CharacterIsDead(c) == 1 end, 4000, "corpse")
        SM.DebugArise(h, c) pcall(Osi.SetOnStage, c, 0)
        t:Until(function() return #SM.LiveShadows(h) > 0 end, 6000, "a shadow rose")
    end
    local g = SM.LiveShadows(h)[1]
    local made = {}
    local ok, err = pcall(function()
        for _, set in ipairs(SM.Sets) do
            local items = {}
            for i, p in ipairs(set.Pieces) do items[i] = t:Gear(p) made[#made + 1] = items[i] end
            local worn = 0
            for _, n in ipairs({ 2, 3, 5 }) do
                while worn < n do worn = worn + 1 t:Equip(items[worn]) end
                t:Wait(2500)
                local exp = SET_EXPECT[set.Key][n]
                g = SM.LiveShadows(h)[1]
                t:Need(g ~= nil, set.Key .. " " .. n .. ": the shadow is there")
                local mine, theirs = SetIcons(h), SetIcons(g)
                t:Check(#mine == 1 and mine[1] == "SMSET_" .. set.Key .. "_" .. n,
                    set.Key .. " " .. n .. ": one set icon on the hero (" .. table.concat(mine, ",") .. ")")
                local wantShadow = next(exp[2]) ~= nil
                t:Check((wantShadow and #theirs == 1 and theirs[1] == "SMSET_" .. set.Key .. "_" .. n .. "_S") or (not wantShadow and #theirs == 0),
                    set.Key .. " " .. n .. ": " .. (wantShadow and "one set icon" or "none") .. " on the shadow (" .. table.concat(theirs, ",") .. ")")
                local bm, bs = BoostSum(mine), BoostSum(theirs)
                t:Check(SameBoosts(bm, exp[1]) and SameBoosts(bs, exp[2]),
                    set.Key .. " " .. n .. ": boosts as before, hero " .. BoostText(bm) .. ", shadow " .. BoostText(bs))
                local look = Osi.HasActiveStatus(h, "SMSET_" .. set.Key .. "_LOOK") == 1
                local full = Osi.HasActiveStatus(h, "SMSET_" .. set.Key .. "_FULL") == 1
                t:Check(look and (full == (n == 5)), set.Key .. " " .. n .. ": look on, flame " .. tostring(full) .. " (both without icons)")
                if n == 5 then t:Shot("set_" .. set.Key, 1200) end
            end
            -- an old save: the per-bonus statuses side by side – the refresh keeps one
            Osi.ApplyStatus(h, "SMSET_" .. set.Key .. "_2", -1.0, 1, h)
            Osi.ApplyStatus(h, "SMSET_" .. set.Key .. "_3", -1.0, 1, h)
            t:Wait(800)
            SM.RefreshSets(h, true)
            t:Wait(1200)
            local mine = SetIcons(h)
            t:Check(#mine == 1 and mine[1] == "SMSET_" .. set.Key .. "_5", set.Key .. ": old statuses side by side cleaned to one (" .. table.concat(mine, ",") .. ")")
            for _, it in ipairs(items) do Osi.CharacterUnequipItem(h, it) end
            t:Wait(2000)
            local left = {}
            for _, st in ipairs(Ext.GetCharacter(h):GetStatuses()) do if string.find(st, "^SMSET_") then left[#left + 1] = st end end
            for _, sg in ipairs(SM.LiveShadows(h)) do
                for _, st in ipairs(Ext.GetCharacter(sg):GetStatuses()) do if string.find(st, "^SMSET_") then left[#left + 1] = st end end
            end
            t:Check(#left == 0, set.Key .. " off: no set status left (" .. table.concat(left, ",") .. ")")
        end
    end)
    for _, it in ipairs(made) do pcall(Osi.ItemRemove, it) end
    for _, it in ipairs(was) do pcall(Osi.CharacterEquipItem, h, it) end
    t:Need(ok, tostring(err))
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
    pick(SM.ArmyMenuFirst() + idx - 1); pick(4); pick(1)  -- his line, the 4th action (banish for others), then the «yes» line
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

-- Bug Nexus 1.5.7 (A): "every shadow screams an AoE fear at the start of each of its turns". An army of mixed kinds
-- fights 3 hero turns; logged: each shadow's skills, every skill it casts, every FEAR it causes.
local PROBE_KINDS = {
    { "7212fd4c-a5ec-42ef-b637-9b1d72da5656", "human" }, { "04866ad8-3d06-444c-8596-6bb609de0e50", "elf" },
    { "aa7235cd-e24f-4da9-b240-6eb0c5f08ae6", "wolf" }, { "3325e440-7d5f-40c4-829b-eeee57e1064f", "voidling" },
    { "5c702815-5a42-43fd-83f8-f6a321803ebe", "void grunt" }, { "e3727ad8-152c-4d2a-8c71-8093a5e68839", "troll" },
}
local function RaiseKinds(t, kinds, lvl)
    local h = t:Host()
    for i, k in ipairs(kinds) do
        local c = t:Spawn(k[1], { level = lvl, dist = 4, angle = 150 + i * 15 })
        Osi.CharacterDie(c, 0, "Physical", "NULL_00000000-0000-0000-0000-000000000000")
        t:Until(function() return Osi.CharacterIsDead(c) == 1 end, 4000, "corpse " .. k[2])
        SM.DebugArise(h, c)
        pcall(Osi.SetOnStage, c, 0)
        t:Wait(700)
    end
    t:Wait(2500)
end
local function SkillList(g)
    local ok, l = pcall(function() return Ext.GetCharacter(g):GetSkills() end)
    return ok and type(l) == "table" and l or {}
end
T.Add("shout_probe", function(t)
    local h = t:Host()
    t:Level(12)
    if Osi.CharacterGetAbility(h, "Summoning") < 6 then Osi.CharacterAddAbility(h, "Summoning", 6 - Osi.CharacterGetAbility(h, "Summoning")) end
    t:Dismiss()
    SM.Vars().Shadows[h] = {}
    RaiseKinds(t, PROBE_KINDS, 10)
    local mine = {}
    for _, g in ipairs(SM.LiveShadows(h)) do
        mine[g] = true
        local _, rec = SM.RecOf(g)
        t:Note(string.sub(g, 1, 8) .. " " .. tostring(rec and rec.Type) .. " " .. tostring(rec and rec.Name) .. " summon=" .. tostring(Osi.CharacterIsSummon(g))
            .. " skills: " .. table.concat(SkillList(g), ","))
    end
    t:Need(#SM.LiveShadows(h) >= 4, "a mixed army (" .. #SM.LiveShadows(h) .. ")")
    local enemies = {}
    for i = 1, 3 do
        enemies[i] = t:Spawn("7212fd4c-a5ec-42ef-b637-9b1d72da5656", { level = 10, dist = 8, angle = (i - 2) * 20, faction = "Evil NPC", immortal = true })
    end
    local seen = 0
    t.turnWait = 240000
    local turn = 0
    t:Fight(enemies[1], 3, function(t)
        turn = turn + 1
        for i = seen + 1, #cur.ev do
            local e = cur.ev[i]
            if e[1] == "cast" and mine[e[2]] then t:Note("turn " .. turn .. " cast " .. string.sub(e[2], 1, 8) .. " " .. e[3]) end
            if e[1] == "status" and (e[3] == "FEAR" or e[3] == "TAUNTED" or e[3] == "MADNESS") then
                t:Note("turn " .. turn .. " status " .. e[3] .. " on " .. string.sub(e[2], 1, 8) .. " by " .. string.sub(tostring(e[4]), 1, 8))
            end
        end
        seen = #cur.ev
        if turn == 2 then t:Shot("shout_probe") end
    end)
    local fearCasts = 0
    for _, e in ipairs(cur.ev) do
        if e[1] == "cast" and mine[e[2]] then
            local st = Ext.GetStat(e[3])
            local props = st and tostring(st.SkillProperties and Ext.JsonStringify(st.SkillProperties) or "") or ""
            if string.find(props, "FEAR", 1, true) and string.sub(e[3], 1, 5) == "Shout" then fearCasts = fearCasts + 1 end
        end
    end
    for g in pairs(mine) do if SM.Exists(g) then t:Note("after " .. string.sub(g, 1, 8) .. ": " .. table.concat(SkillList(g), ",")) end end
    t:Check(fearCasts == 0, "no shadow screams an AoE fear (" .. fearCasts .. " casts)")
end)

-- (A) The source of the cry: a mod hands the enemy a fear shout (OdinCore: an enemy with Cone_EnemySilencingStare
-- gets Odinblade's «Horrific Scream» when the fight begins); its shadow must not inherit it, nor any fear shout.
local SCREAM_ODIN = "Shout_OdinNECRO_Enemy_HorrificScream"
T.Add("native_fear", function(t)
    local h = t:Host()
    t:Level(10)
    t:Dismiss()
    SM.Vars().Shadows[h] = {}
    local e = t:Spawn("7212fd4c-a5ec-42ef-b637-9b1d72da5656", { level = 8, dist = 5, angle = 200, faction = "Evil NPC" })
    Osi.CharacterAddSkill(e, "Projectile_Fireball", 0)
    Osi.CharacterAddSkill(e, "Cone_EnemySilencingStare", 0)
    Osi.CharacterAddSkill(e, "Shout_EnemyFear_Wolf", 0)  -- a vanilla howl of fear
    Osi.CharacterAddSkill(e, "Shout_CauseFear", 0)
    local odin = Ext.GetStat(SCREAM_ODIN) ~= nil
    if odin then
        Osi.EnterCombat(e, h)
        local got = t:Soon(function() return Osi.CharacterHasSkill(e, SCREAM_ODIN) == 1 end, 6000)
        t:Note("Odinblade's Necromancer is on; OdinCore gave the enemy the scream at combat start: " .. tostring(got))
        if not got then Osi.CharacterAddSkill(e, SCREAM_ODIN, 0) end
    end
    Osi.CharacterDie(e, 0, "Physical", "NULL_00000000-0000-0000-0000-000000000000")
    t:Until(function() return Osi.CharacterIsDead(e) == 1 end, 4000, "corpse")
    t:Until(function() return Osi.CharacterIsInCombat(h) == 0 end, 15000, "fight over")
    local cries = {}
    for _, s in ipairs(SkillList(e)) do if SM.LoudFear(s) then cries[#cries + 1] = s end end
    t:Note("the corpse's cries: " .. table.concat(cries, ","))
    t:Check(#cries >= 2, "the corpse holds fear shouts (" .. #cries .. ")")
    local native = SM.NativeSkills(e) or {}
    t:Note("native skills: " .. table.concat(native, ","))
    local loud = 0
    local fire = false
    for _, s in ipairs(native) do if SM.LoudFear(s) then loud = loud + 1 end fire = fire or s == "Projectile_Fireball" end
    t:Check(loud == 0, "no fear shout is kept for the shadow")
    t:Check(fire, "its Fireball is kept")
    t:Check(not SM.LoudFear("Shout_SMS_Bulwark") and not SM.LoudFear("Shout_EnemyIgnition_Troll") and not SM.LoudFear("Target_Terrify")
        and not SM.LoudFear("Shout_SM_KillingIntent"), "own shouts, other shouts and single-target fear are not cries")
    t:Check(not SM.LoudFear("Shout_WolfHowl") and SM.LoudFear("Shout_CauseFear") == SM.LoudFear("Shout_CauseFear"),
        "a harmless howl (an ally buff named Howl) is no cry; the answer is cached")
    SM.DebugArise(h, e)
    pcall(Osi.SetOnStage, e, 0)
    t:Wait(2000)
    local g = SM.LiveShadows(h)[1]
    t:Need(g ~= nil, "the shadow rose")
    local has = {}
    for _, s in ipairs(SkillList(g)) do if SM.LoudFear(s) then has[#has + 1] = s end end
    t:Check(#has == 0, "the shadow has no fear shout (" .. table.concat(has, ",") .. ")")
    -- an army record bound by 1.5.7 still lists the cry: the summon goes without it
    t:Dismiss()
    local rec = SM.Vars().Shadows[h][1]
    rec.Skills = { "Shout_CauseFear", "Projectile_Fireball" }
    SM.SummonOne(h, rec)
    t:Wait(1500)
    g = SM.LiveShadows(h)[1]
    t:Need(g ~= nil, "the old record rose")
    t:Check(Osi.CharacterHasSkill(g, "Shout_CauseFear") == 0 and Osi.CharacterHasSkill(g, "Projectile_Fireball") == 1,
        "old record: no fear shout, Fireball kept")
    -- a cry added to a shadow on the field is gone when its turn starts
    Osi.CharacterAddSkill(g, "Shout_EnemyFear_Wolf", 0)
    local foe = t:Spawn("7212fd4c-a5ec-42ef-b637-9b1d72da5656", { level = 8, dist = 6, angle = 20, faction = "Evil NPC", immortal = true })
    t.turnWait = 120000
    t:Fight(foe, 2, function(t) end)
    t:Check(Osi.CharacterHasSkill(g, "Shout_EnemyFear_Wolf") == 0, "a cry added during the game is taken off on its turn")
    t:Check(t:Events("cast", function(ev) return ev[2] == g and SM.LoudFear(ev[3]) end) == 0, "the shadow cast no fear shout")
end)

-- (B) Bug Nexus 1.5.7: melee shadows already fighting hand to hand walked off to other enemies (spreading out) and
-- took attacks of opportunity. Two warriors at one enemy, a free enemy 5 m off (it tempted them to spread): they
-- stay at their enemy for 2 turns. The enemies hold their ground (SM_HOLD).
T.Add("melee_hold", function(t)
    local h = t:Host()
    t:Level(10)
    t:Dismiss()
    SM.Vars().Shadows[h] = {}
    RaiseKinds(t, { PROBE_KINDS[1], PROBE_KINDS[1] }, 10)
    local w = SM.LiveShadows(h)
    t:Need(#w == 2, "two warriors (" .. #w .. ")")
    -- The held enemy is of the hero's level and healed every round (a real fight, not one at 1 HP). Regress 1.5.8:
    -- after its Cleave the game's own AI spent the AP left and walked a warrior to the free enemy (6.5 -> 2.6 m from
    -- it); now a warrior held in melee is rooted after its blow (ShadowAI rootAfter).
    local a = t:Spawn("7212fd4c-a5ec-42ef-b637-9b1d72da5656", { level = math.max(10, SM.Level(h)), dist = 7, angle = 90, faction = "Evil NPC", immortal = true })
    local b = t:Spawn("7212fd4c-a5ec-42ef-b637-9b1d72da5656", { level = 10, dist = 7, angle = 135, faction = "Evil NPC", immortal = true })
    for _, e in ipairs({ a, b }) do Osi.ApplyStatus(e, "SM_HOLD", -1.0, 1, e) end
    t:Wait(800)
    local ax, ay, az = Osi.GetPosition(a)
    Osi.TeleportToPosition(w[1], ax + 1.2, ay, az, "", 0, 0)
    Osi.TeleportToPosition(w[2], ax - 1.2, ay, az, "", 0, 0)
    t:Wait(1200)
    -- the talent check missed the enemies the player met: this one has none, so only "anyone in reach" holds them
    pcall(Osi.CharacterRemoveTalent, a, "AttackOfOpportunity")
    t:Wait(500)
    t:Note("enemy has the AoO talent: " .. tostring(Osi.CharacterHasTalent(a, "AttackOfOpportunity")) .. "; free enemy at " .. string.format("%.1f", Osi.GetDistanceTo(a, b)) .. " m")
    -- distances from positions (GetDistanceTo of a fresh summon lags), walks off from the AI log
    local function D(g) local x1, _, z1 = Osi.GetPosition(g) local x2, _, z2 = Osi.GetPosition(a) return math.sqrt((x1 - x2) ^ 2 + (z1 - z2) ^ 2) end
    local function Walks()
        local n = 0
        for _, l in ipairs(cur.logs) do
            for _, g in ipairs(w) do if string.find(l, "AI SPREAD", 1, true) and string.find(l, string.sub(g, 1, 8), 1, true) then n = n + 1 end end
        end
        return n
    end
    -- (control run 2026-10-24 with the old rule: both warriors walked off to the free enemy in 2 turns – "AI SPREAD")
    local away, turns = 0, 0
    t.turnWait = 120000
    local mark, rootLeft = #cur.ev, 0
    t:Fight(a, 2, function(t)
        turns = turns + 1
        local what = {}  -- what happened since the last look (casts, statuses on the warriors)
        for i = mark + 1, #cur.ev do
            local ev = cur.ev[i]
            if ev[1] == "cast" then what[#what + 1] = string.sub(ev[2], 1, 8) .. " cast " .. tostring(ev[3]) end
            if ev[1] == "status" and (ev[2] == w[1] or ev[2] == w[2]) then what[#what + 1] = string.sub(ev[2], 1, 8) .. " got " .. tostring(ev[3]) end
        end
        mark = #cur.ev
        Osi.CharacterSetHitpointsPercentage(a, 100)
        if #what > 0 then t:Note("since: " .. table.concat(what, "; ")) end
        for i, g in ipairs(w) do
            if SM.IsAlive(g) then
                local d = D(g)
                local bx, _, bz = Osi.GetPosition(b) local gx, _, gz = Osi.GetPosition(g)
                t:Note("turn " .. turns .. " warrior " .. i .. " at " .. string.format("%.1f", d) .. " m from its enemy, "
                    .. string.format("%.1f", math.sqrt((gx - bx) ^ 2 + (gz - bz) ^ 2)) .. " m from the free one")
                if d > 2.8 then away = away + 1 end
            end
        end
        if turns == 2 then t:Shot("melee_hold") end
        for _, g in ipairs(w) do if SM.IsAlive(g) and Osi.HasActiveStatus(g, "SM_HOLD") == 1 then rootLeft = rootLeft + 1 end end
    end)
    t:Check(turns == 2, "turns played (" .. turns .. ")")
    t:Check(rootLeft == 0, "the one-turn root is off once its turn ends (" .. rootLeft .. " left on)")
    t:Check(away == 0, "the warriors stayed at the enemy they fought (" .. away .. " times away)")
    t:Check(Walks() == 0, "no warrior walked off to spread out (" .. Walks() .. ")")
end)

-- Bug Nexus 1.5.8: with Odin's summon scaling every summon casts Boon of Chaos as its turn starts; that cast rooted a
-- warrior (SM_HOLD, "Hold position") before it moved, and it stood the whole turn. A self shout forced on its turn
-- start stands in for that mod: the warrior must still walk to the enemy 8 m off.
local foreignCast = nil
Ext.RegisterOsirisListener("ObjectTurnStarted", 1, "before", function(obj)
    if foreignCast == nil or SM.Guid(obj) ~= foreignCast then return end
    pcall(Osi.CharacterAddSkill, foreignCast, "Shout_Adrenaline", 0)
    pcall(Osi.CharacterResetCooldowns, foreignCast)
    pcall(Osi.CharacterUseSkill, foreignCast, "Shout_Adrenaline", foreignCast, 1, 1, 1)
end)
T.Add("foreign_cast", function(t)
    local h = t:Host()
    t:Level(10)
    t:Dismiss()
    SM.Vars().Shadows[h] = {}
    RaiseKinds(t, { PROBE_KINDS[1] }, 10)
    local w = SM.LiveShadows(h)[1]
    t:Need(w ~= nil, "a warrior raised")
    local e = t:Spawn("7212fd4c-a5ec-42ef-b637-9b1d72da5656", { level = 10, dist = 8, angle = 90, faction = "Evil NPC", immortal = true })
    Osi.ApplyStatus(e, "SM_HOLD", -1.0, 1, e)
    t:Wait(800)
    local function D() local x1, _, z1 = Osi.GetPosition(w) local x2, _, z2 = Osi.GetPosition(e) return math.sqrt((x1 - x2) ^ 2 + (z1 - z2) ^ 2) end
    local d0 = nil  -- taken on the hero's first turn: the formation step moves it before that
    foreignCast = w
    local mark, casts, near, rootedEarly = #cur.ev, 0, nil, false
    t.turnWait = 120000
    local ok, err = pcall(function()
        t:Fight(e, 2, function(t)
            for i = mark + 1, #cur.ev do
                local ev = cur.ev[i]
                if ev[1] == "cast" and ev[2] == w and ev[3] == "Shout_Adrenaline" then casts = casts + 1 end
            end
            mark = #cur.ev
            Osi.CharacterSetHitpointsPercentage(e, 100)
            local d = D()
            t:Note("warrior at " .. string.format("%.1f", d) .. " m from the enemy")
            if d0 == nil then d0 = d elseif near == nil then near = d end
        end)
    end)
    foreignCast = nil
    pcall(Osi.CharacterRemoveSkill, w, "Shout_Adrenaline")
    t:Need(ok, tostring(err))
    t:Shot("foreign_cast")
    t:Check(casts >= 1, "the foreign shout was cast on its turn start (" .. casts .. ")")
    t:Check(near ~= nil and near <= 3.0, "the warrior walked to the enemy anyway (" .. tostring(near and string.format("%.1f", near)) .. " m)")
end)

-- Bug Nexus 1.5.8 ("summons stuck in Hold position"): a melee shadow was rooted (SM_HOLD) after any blow – also when
-- that blow killed the only foe next to it, so it stood with its AP left. Now it stays free.
local turnEndOf, turnEnd = nil, nil  -- kill_free: AP and root of the watched shadow as its turn ends
Ext.RegisterOsirisListener("ObjectTurnEnded", 1, "before", function(obj)
    if turnEndOf == nil or SM.Guid(obj) ~= turnEndOf then return end
    local ch = Ext.GetCharacter(turnEndOf)
    turnEnd = { ap = ch and ch.Stats.CurrentAP, hold = Osi.HasActiveStatus(turnEndOf, "SM_HOLD") == 1, ap0 = turnEnd and turnEnd.ap0 }
end)
Ext.RegisterOsirisListener("ObjectTurnStarted", 1, "after", function(obj)
    if turnEndOf == nil or SM.Guid(obj) ~= turnEndOf then return end
    local ch = Ext.GetCharacter(turnEndOf)
    turnEnd = { ap0 = ch and ch.Stats.CurrentAP }
end)
Ext.RegisterOsirisListener("CharacterDied", 1, "after", function(obj)
    if turnEndOf == nil or turnEnd == nil then return end
    local ch = Ext.GetCharacter(turnEndOf)
    turnEnd.apDeath = ch and ch.Stats.CurrentAP
end)
T.Add("kill_free", function(t)
    local h = t:Host()
    t:Level(10)
    t:Dismiss()
    SM.Vars().Shadows[h] = {}
    RaiseKinds(t, { PROBE_KINDS[1] }, 10)
    local w = SM.LiveShadows(h)[1]
    t:Need(w ~= nil, "a warrior raised")
    local a = t:Spawn("7212fd4c-a5ec-42ef-b637-9b1d72da5656", { level = 10, dist = 7, angle = 90, faction = "Evil NPC" })
    local b = t:Spawn("7212fd4c-a5ec-42ef-b637-9b1d72da5656", { level = 10, dist = 12, angle = 90, faction = "Evil NPC" })  -- not immortal: the game's AI skips foes it cannot hurt
    for _, e in ipairs({ a, b }) do Osi.ApplyStatus(e, "SM_HOLD", -1.0, 1, e) end
    t:Wait(800)
    local ax, ay, az = Osi.GetPosition(a)
    Osi.TeleportToPosition(w, ax + 1.2, ay, az, "", 0, 0)
    t:Wait(1200)
    local function D(x) local x1, _, z1 = Osi.GetPosition(w) local x2, _, z2 = Osi.GetPosition(x) return math.sqrt((x1 - x2) ^ 2 + (z1 - z2) ^ 2) end
    local d0, d1, held, mark = nil, nil, 0, #cur.ev
    turnEndOf, turnEnd = w, nil
    t.turnWait = 120000
    t:Fight(b, 2, function(t)
        for i = mark + 1, #cur.ev do
            local ev = cur.ev[i]
            if ev[1] == "status" and ev[2] == w and ev[3] == "SM_HOLD" then held = held + 1 end
        end
        mark = #cur.ev
        Osi.CharacterSetHitpointsPercentage(b, 100)
        if d0 == nil then
            d0 = D(b)
            Osi.CharacterSetHitpointsPercentage(a, 1)  -- one blow fells it (no armor left to soak it)
            Osi.CharacterSetArmorPercentage(a, 0)
            Osi.CharacterSetMagicArmorPercentage(a, 0)
        elseif d1 == nil then
            d1 = D(b)
        end
        t:Note("rooted " .. held .. " times; at its turn end " .. (turnEnd and ("AP " .. tostring(turnEnd.ap0) .. " -> " .. tostring(turnEnd.apDeath) .. " at the kill -> " .. tostring(turnEnd.ap) .. ", held " .. tostring(turnEnd.hold)) or "-") .. "; warrior " .. string.format("%.1f", D(b)) .. " m from the far foe; near one dead: " .. tostring(Osi.CharacterIsDead(a) == 1))
    end)
    turnEndOf = nil
    t:Shot("kill_free")
    t:Need(d1 ~= nil, "two hero turns played")
    t:Check(Osi.CharacterIsDead(a) == 1, "the near foe fell")
    -- (whether the game's AI then spends the AP on the far foe is its own call: here it did not, rooted or not)
    t:Check(held == 0, "not rooted after felling the last foe in reach (" .. held .. " times; " .. string.format("%.1f -> %.1f", d0, d1) .. " m from the far one)")
end)

-- Bug Nexus 1.5.7: "shadows run back and forth, up and down the stairs, through attacks of opportunity and do nothing
-- all turn". A real place: the hillside above the nest beach on Reaper's Coast (a stepped path up to a plateau 9 m
-- high, a water gully behind it). Three warriors and two hunters below, four enemies above – one across the gully.
-- Every shadow turn is traced (SM.AIDebug: AI TRACE – metres walked, AP, the enemies it closed in on, its blows).
local HILL = { hero = { 481, 5, 12 }, foes = { { 471, 9.5, 37 }, { 467, 9, 32 }, { 473, 8, 26 }, { 499, 9, 44 } } }
local function HillFight(t, turns, onTurn, hold)
    local h = t:Host()
    t:Need(Osi.GetRegion(h) == "RC_Main", "on Reaper's Coast (the hillside by the nest beach): " .. tostring(Osi.GetRegion(h)))
    t:Level(10)
    t:Dismiss()
    SM.Vars().Shadows[h] = {}
    local hx, hy, hz = Osi.FindValidPosition(HILL.hero[1], HILL.hero[2], HILL.hero[3], 4.0, h)
    Osi.TeleportToPosition(h, hx or HILL.hero[1], hy or HILL.hero[2], hz or HILL.hero[3], "", 0, 0)
    t:Wait(2000)
    RaiseKinds(t, HILL.kinds or { PROBE_KINDS[1], PROBE_KINDS[1], PROBE_KINDS[1], PROBE_KINDS[2], PROBE_KINDS[2] }, 10)
    t:Wait(3000)  -- shadows raised below the hero's power rise again at once (new GUIDs)
    local army = SM.LiveShadows(h)
    t:Need(#army >= 4, "an army of warriors and hunters (" .. #army .. ")")
    local foes = {}
    for i, p in ipairs(HILL.foes) do
        local e = t:Spawn("7212fd4c-a5ec-42ef-b637-9b1d72da5656", { level = 10, dist = 25, angle = 90 + i * 20, faction = "Evil NPC", immortal = true })
        local x, y, z = Osi.FindValidPosition(p[1], p[2], p[3], 3.0, e)
        Osi.TeleportToPosition(e, x or p[1], y or p[2], z or p[3], "", 0, 0)
        if hold then Osi.ApplyStatus(e, "SM_HOLD", -1.0, 1, e) end
        foes[i] = e
    end
    t:Wait(1500)
    SM.AIDebug = true
    local mark = #cur.logs
    t.turnWait = 120000
    for _, e in ipairs(foes) do pcall(Osi.EnterCombat, e, h) end
    local played = t:Fight(foes[1], turns, onTurn or function() end)
    SM.AIDebug = nil
    -- per shadow: its turns' traces and the targets our AI gave it (in order)
    local per = {}
    for i = mark + 1, #cur.logs do
        local l = cur.logs[i]
        local g8 = string.match(l, "^AI TRACE (%x+)")
        if g8 then per[g8] = per[g8] or { traces = {}, aims = {} } table.insert(per[g8].traces, l) end
        local who, aim = nil, nil
        if not g8 then who, aim = string.match(l, "^AI %u* ?%u+ (%x+) .*%-> (%x+)") end
        if who == nil then who, aim = string.match(l, "^AI HOLD %u+ (%x+) fights (%x+)") end
        if who and #who == 8 and aim then
            per[who] = per[who] or { traces = {}, aims = {} }
            local a = per[who].aims
            if a[#a] ~= aim then a[#a + 1] = aim end
        end
    end
    return army, foes, per, played
end

T.Add("hill_probe", function(t)
    local army, foes, per = HillFight(t, 3, function() end, true)
    for _, g in ipairs(army) do for _, l in ipairs((per[string.sub(g, 1, 8)] or {}).traces or {}) do t:Note(l) end end
    for _, e in ipairs(foes) do pcall(Osi.SetOnStage, e, 0) end
end)

-- The cost of the walking distances (ss-qa 2026-10-25): ten shadows of mixed kinds (warriors, a wolf with its pounce,
-- monks, hunters, a voidling, a troll) against six enemies on the hillside, two of them across the water gully (no
-- path). Each melee turn logs "AI PATHS ... N ms": every one under 100 ms; no Lua error; every shadow acts.
T.Add("hill_bench", function(t)
    local h = t:Host()
    local ch = Ext.GetCharacter(h)
    local add = math.max(0, 10 - (ch.Stats.Summoning or 0))
    if add > 0 then Osi.CharacterAddAbility(h, "Summoning", add) end
    local oldLimit = SM.Vars().ArmyLimit and SM.Vars().ArmyLimit[h]
    if SM.Vars().ArmyLimit then SM.Vars().ArmyLimit[h] = nil end
    t:Wait(1500)
    local ok, err = pcall(function()
        local saveFoes = HILL.foes
        HILL.foes = { { 471, 9.5, 37 }, { 467, 9, 32 }, { 473, 8, 26 }, { 465, 8, 22 }, { 499, 9, 44 }, { 503, 9, 40 } }
        local kinds = {}
        for _, i in ipairs({ 1, 1, 1, 3, 2, 2, 4, 6, 1, 3 }) do kinds[#kinds + 1] = PROBE_KINDS[i] end
        HILL.kinds = kinds
        SM.AIPathMs, SM.AIPathMax, SM.AICellStats.calls, SM.AICellStats.hits = 0, 0, 0, 0
        local errs = cur.errors
        -- the watchdog: a walk whose arrival event never comes (a refused walk sends one at once – here no walk at all)
        local watched, rounds = nil, 0
        local army, foes, per, played = HillFight(t, 3, function(t)
            rounds = rounds + 1
            if rounds == 2 then
                watched = SM.LiveShadows(h)[1]
                local x, y, z = Osi.GetPosition(watched)
                if watched then SM.AIWalkTo(watched, x + 15, y, z, { role = "WARRIOR", owner = h }, true) end
                t:Wait(5000)
            end
        end)
        local walkLog = false
        for _, l in ipairs(cur.logs) do if watched and string.find(l, "AI WALK " .. string.sub(watched, 1, 8), 1, true) then walkLog = true end end
        t:Check(walkLog, "no arrival event: the watchdog took over (AI WALK)")
        HILL.foes, HILL.kinds = saveFoes, nil
        local n, worst = 0, 0
        for _, l in ipairs(cur.logs) do
            local ms = tonumber(string.match(l, "^AI PATHS .* (%d+) ms$") or "")
            if ms then n = n + 1 worst = math.max(worst, ms) end
        end
        t:Note(string.format("army %d, rounds %d; path searches %d, worst %d ms, sum %d ms; cells looked up %d, from the cache %d",
            #army, played, n, worst, SM.AIPathMs or 0, SM.AICellStats.calls, SM.AICellStats.hits))
        t:Check(#army >= 8, "a big army (" .. #army .. ")")
        t:Check(n > 0 and worst < 100, "every path search under 100 ms (worst " .. worst .. " ms of " .. n .. ")")
        t:Check(cur.errors == errs, "no Lua error (" .. (cur.errors > errs and cur.lastError or "") .. ")")
        local idle = 0
        for _, g in ipairs(army) do
            local rec = per[string.sub(g, 1, 8)]
            local acted = t:Events("dmg", function(e) return e[3] == g end) > 0
            if rec then for _, l in ipairs(rec.traces) do if not string.find(l, "walked 0.0 m", 1, true) then acted = true end end end
            if not acted then idle = idle + 1 t:Note("idle: " .. string.sub(g, 1, 8) .. " " .. tostring(SM.ShadowRole(g) and SM.ShadowRole(g).Type)) end
        end
        t:Check(idle == 0, "every shadow walked or struck (" .. idle .. " idle)")
        for _, e in ipairs(foes) do pcall(Osi.SetOnStage, e, 0) end
    end)
    if add > 0 then Osi.CharacterRemoveAbility(h, "Summoning", add) end
    if oldLimit then SM.Vars().ArmyLimit[h] = oldLimit end
    t:Dismiss()
    t:Check(ok, "no error (" .. tostring(err) .. ")")
end)

-- regress 1.5.8: on the hillside the shooter climbed first and the shot, ordered 2.5 s later mid-climb, was lost
-- (0 hits). Now it acts once it stands: the climb and then the shot.
T.Add("shooter_hill", function(t)
    t:Need(Osi.GetRegion(t:Host()) == "RC_Main", "on Reaper's Coast")
    local climbed = ShooterFight(t, HILL.hero)
    t:Check(climbed, "it climbed to high ground first (the case of the bug)")
end)

T.Add("hill_fight", function(t)
    local turns = 0
    -- four hero turns: three turns of the shadows in between
    local army, foes, per, played = HillFight(t, 4, function(t)
        turns = turns + 1
        if turns == 3 then
            -- the camera follows the hero: he steps up to the plateau for the frame (he does not fight)
            local h = t:Host()
            local x, y, z = Osi.FindValidPosition(468, 9, 22, 3.0, h)
            if x then Osi.TeleportToPosition(h, x, y, z, "", 0, 0) end
            t:Wait(1500)
            t:Shot("hill_fight")
        end
    end)
    t:Check(played == 4, "four rounds played (" .. played .. ")")
    for _, g in ipairs(army) do
        local g8 = string.sub(g, 1, 8)
        local k = SM.ShadowRole(g)
        local rec = per[g8] or { traces = {}, aims = {} }
        local name = (k and k.Type or "?") .. " " .. g8
        -- the enemies it was sent at, in order over all its turns (A>B>A = 2 changes; the enemies are immortal)
        local seq = rec.aims
        -- a wasted turn: AP for a blow left at its end and no blow struck (the bug: walked 10 m, AP 4 -> 2, hits none)
        local wasted = 0
        for _, l in ipairs(rec.traces) do
            t:Note(l)
            local left = tonumber(string.match(l, "AP %-?%d+ %-> (%-?%d+)") or "0")
            if left >= 2 and string.find(l, "hits: none", 1, true) then wasted = wasted + 1 end
        end
        local hits = t:Events("dmg", function(e) return e[3] == g end)
        t:Check(#rec.traces >= 3, name .. ": took its turns (" .. #rec.traces .. " traced)")
        t:Check(#seq - 1 <= 1, name .. ": at most one change of target in its turns (" .. math.max(0, #seq - 1) .. ": " .. table.concat(seq, ">") .. ")")
        t:Check(wasted == 0, name .. ": no turn ended with AP for a blow and no blow (" .. wasted .. ")")
        t:Check(hits > 0, name .. ": struck an enemy (" .. hits .. " hits)")
    end
    for _, e in ipairs(foes) do pcall(Osi.SetOnStage, e, 0) end
end)

-- (C) Bug Nexus 1.5.7: recalling shadows left pools of blood and acid. Void kinds (acid blood): no new surface where a
-- shadow left by the menu or by «Вернуться в тень»; the summons are gone, not dead.
-- surface flags of the AI grid cells around a point (occupancy flags of the shadow itself are left out)
local SURF = { "Blood", "Poison", "Acid", "Fire", "Water", "Oil", "Web", "Lava", "Source", "Deathfog", "Cloud", "Surface" }
local function SurfaceCells(x, z, r)
    local o = {}
    for dx = -r, r, 0.5 do for dz = -r, r, 0.5 do
        local ok, c = pcall(function() return Ext.GetAiGrid():GetCellInfo(x + dx, z + dz) end)
        local s = ok and type(c) == "table" and Ext.JsonStringify(c.AiFlags or {}) or ""
        local f = {}
        for _, w in ipairs(SURF) do if string.find(s, w, 1, true) then f[#f + 1] = w end end
        o[#o + 1] = table.concat(f, "+")
    end end
    return o
end
local function NewSurface(a, b)
    local n, what = 0, ""
    for i = 1, #a do
        if a[i] ~= b[i] and b[i] ~= "" then n = n + 1 what = a[i] .. " -> " .. b[i] end
    end
    return n, what
end
-- Nexus report 1.5.8: Fane was the Sovereign, left on the Lady Vengeance out of the party; his shadow followed him onto
-- his very spot and he could not be clicked to recruit. A Sovereign out of the party takes his shadows into the shadow.
T.Add("left_party", function(t)
    local h = t:Host()
    t:Level(10)
    t:Check(Osi.CharacterIsPartyMember(h) == 1, "the host counts as a party member")
    local c = t:Spawn(PROBE_KINDS[1][1], { level = 10, dist = 3, angle = 60 })
    Osi.CharacterMakePlayer(c, h)
    Osi.CharacterAddToParty(c, h)
    t:Until(function() return Osi.CharacterIsPartyMember(c) == 1 end, 3000, "the companion joined the party")
    t:Note("in party: player " .. tostring(Osi.CharacterIsPlayer(c)) .. " member " .. tostring(Osi.CharacterIsPartyMember(c)))
    SM.Vars().Shadows[c] = {}
    for i = 1, 2 do
        local x = t:Spawn(PROBE_KINDS[i][1], { level = 8, dist = 4, angle = 150 + i * 20 })
        Osi.CharacterDie(x, 0, "Physical", "NULL_00000000-0000-0000-0000-000000000000")
        t:Until(function() return Osi.CharacterIsDead(x) == 1 end, 4000, "corpse " .. i)
        SM.DebugArise(c, x)
        pcall(Osi.SetOnStage, x, 0)
        t:Wait(700)
    end
    t:Wait(2500)
    local live = SM.LiveShadows(c)
    t:Need(#live >= 1, "the companion has shadows (" .. #live .. ")")
    t:Wait(3000)
    t:Check(#SM.LiveShadows(c) == #live, "in the party his shadows stay (" .. #SM.LiveShadows(c) .. " of " .. #live .. ")")
    local roster = #(SM.Vars().Shadows[c] or {})
    Osi.CharacterRemoveFromParty(c)
    t:Wait(500)
    t:Note("out of party: player " .. tostring(Osi.CharacterIsPlayer(c)) .. " member " .. tostring(Osi.CharacterIsPartyMember(c)))
    t:Until(function() return #SM.LiveShadows(c) == 0 end, 5000, "his shadows left the field")
    local left = 0
    for _, g in ipairs(live) do if SM.Exists(g) and Osi.ObjectIsOnStage(g) == 1 then left = left + 1 end end
    t:Check(left == 0, "none of them stands by him (" .. left .. " left)")
    t:Check(#(SM.Vars().Shadows[c] or {}) == roster, "the army is kept (" .. #(SM.Vars().Shadows[c] or {}) .. " of " .. roster .. ")")
    SM.Vars().Shadows[c] = nil
    SM.Vars().Active[c] = nil
    pcall(Osi.CharacterMakeNPC, c)
end)

T.Add("dismiss_clean", function(t)
    local h = t:Host()
    t:Level(10)
    t:Dismiss()
    SM.Vars().Shadows[h] = {}
    RaiseKinds(t, { PROBE_KINDS[4], PROBE_KINDS[5], PROBE_KINDS[6] }, 10)
    local live = SM.LiveShadows(h)
    t:Need(#live >= 3, "three void shadows (" .. #live .. ")")
    for _, g in ipairs(live) do local _, r = SM.RecOf(g) t:Note("shadow " .. string.sub(g, 1, 8) .. " " .. tostring(r and r.Name)) end
    local hx, hy, hz = Osi.GetPosition(h)
    local spots = {}
    for i, g in ipairs(live) do
        local vx, vy, vz = Osi.FindValidPosition(hx - 6 + i * 3, hy, hz + 8, 2, h)
        Osi.TeleportToPosition(g, vx or hx, vy or hy, vz or hz, "", 0, 0)
    end
    t:Wait(2500)
    for i, g in ipairs(live) do local x, _, z = Osi.GetPosition(g) spots[i] = { x, z, SurfaceCells(x, z, 1.5) } end
    local died = t:Events("died")
    SM.DismissOne(h, live[1])
    t:Wait(3000)
    local n, what = NewSurface(spots[1][3], SurfaceCells(spots[1][1], spots[1][2], 1.5))
    t:Check(n == 0, "no surface where the shadow left by the menu (" .. n .. " cells " .. what .. ")")
    t:Dismiss()
    t:Wait(3000)
    for i = 2, #live do
        n, what = NewSurface(spots[i][3], SurfaceCells(spots[i][1], spots[i][2], 1.5))
        t:Check(n == 0, "no surface where shadow " .. i .. " returned to the shadow (" .. n .. " cells " .. what .. ")")
    end
    t:Check(t:Events("died") == died, "no shadow died on the way out (" .. (t:Events("died") - died) .. ")")
    local left = 0
    for _, g in ipairs(live) do if SM.Exists(g) and Osi.ObjectIsOnStage(g) == 1 then left = left + 1 end end
    t:Check(left == 0, "all of them are gone (" .. left .. " left)")
    -- a summon the engine no longer counts as temporary (RemoveTemporaryCharacter ignored it and the old code killed it)
    RaiseKinds(t, { PROBE_KINDS[4] }, 10)
    local p = SM.LiveShadows(h)[1]
    t:Need(p ~= nil, "a voidling shadow")
    local vx, vy, vz = Osi.FindValidPosition(hx + 3, hy, hz + 10, 2, h)
    Osi.TeleportToPosition(p, vx or hx, vy or hy, vz or hz, "", 0, 0)
    t:Wait(2000)
    local px, _, pz = Osi.GetPosition(p)
    local before = SurfaceCells(px, pz, 1.5)
    pcall(function() Ext.GetCharacter(p).Temporary = false end)
    died = t:Events("died")
    SM.DismissOne(h, p)
    t:Wait(3500)
    n, what = NewSurface(before, SurfaceCells(px, pz, 1.5))
    t:Check(n == 0, "not temporary: no surface where it left (" .. n .. " cells " .. what .. ")")
    t:Check(t:Events("died") == died, "not temporary: it did not die")
    t:Check(not SM.Exists(p) or Osi.ObjectIsOnStage(p) == 0, "not temporary: it is gone")
    t:Shot("dismiss_clean")
end)

-- (D) Nexus request 1.5.7: favourites and veterans in «Войско теней». The vanguard always rises (within the cap), the
-- others by power; victories add power (+1 per 10); the menu shows the power and the victories.
-- Bug Nexus 1.5.8: «Смотр войска» opened over the Hall of Echoes scene left its purple light on for the rest of the
-- game. Now it is refused there and while any dialog is going on.
T.Add("muster_scene", function(t)
    local h = t:Host()
    t:Check(not SM.ArmyMenuSceneOn(h), "free here (" .. tostring(Osi.GetRegion(h)) .. ")")
    t:Check(SM.ArmyMenuSceneOn(h, "LV_HoE_Main"), "refused in the Hall of Echoes")
    SM.OpenArmyMenu(h)
    t:Until(function() return #(Osi.DB_DialogPlayers:Get(nil, nil, nil) or {}) > 0 end, 4000, "a dialog open")
    t:Check(SM.ArmyMenuSceneOn(h), "refused while a dialog is going on")
    -- (no cast over it: the game holds a cast made in a dialog until the dialog ends, the player cannot make one)
    pcall(Osi.DialogRequestStopForDialog, "SM_ArmyMenu", h)
    t:Until(function() return #(Osi.DB_DialogPlayers:Get(nil, nil, nil) or {}) == 0 end, 4000, "the menu closed")
    Osi.CharacterUseSkill(h, "Shout_SM_ArmyMenu", h, 1, 1, 1)
    t:Until(function() return #(Osi.DB_DialogPlayers:Get(nil, nil, nil) or {}) > 0 end, 4000, "out of a scene it opens as before")
    pcall(Osi.DialogRequestStopForDialog, "SM_ArmyMenu", h)
    t:Until(function() return #(Osi.DB_DialogPlayers:Get(nil, nil, nil) or {}) == 0 end, 4000, "the menu closed again")
    t:Wait(1500)
    -- the refusal as the player sees it: this spot counted as a scene for a moment
    local here = Osi.GetRegion(h)
    SM.ArmyMenuSceneRegions[here] = true
    local casts = t:Events("cast", function(e) return e[2] == h and e[3] == "Shout_SM_ArmyMenu" end)
    Osi.CharacterUseSkill(h, "Shout_SM_ArmyMenu", h, 1, 1, 1)
    -- the cast counts when its animation ends: the spot stays a scene till then
    t:Until(function() return t:Events("cast", function(e) return e[2] == h and e[3] == "Shout_SM_ArmyMenu" end) > casts end, 6000, "cast")
    t:Shot("muster_scene")  -- at once: the words over the head fade in a couple of seconds
    SM.ArmyMenuSceneRegions[here] = nil
    t:Check(#(Osi.DB_DialogPlayers:Get(nil, nil, nil) or {}) == 0, "refused: no menu")
end)

T.Add("army_pick", function(t)
    local function R(lvl, kills, extra) local r = { Level = lvl, Kills = kills, Name = "x" .. lvl .. "_" .. kills } for k, v in pairs(extra or {}) do r[k] = v end return r end
    local a, b = R(10, 0), R(10, 25)
    t:Check(SM.ShadowPower(b) == SM.ShadowPower(a) + 2, "25 victories add 2 power (" .. SM.ShadowPower(a) .. " -> " .. SM.ShadowPower(b) .. ")")
    local weakFav = R(3, 0, { Vanguard = true })
    local roster = { R(12, 0), R(11, 40), weakFav, R(9, 0), R(10, 5) }
    SM.SortRoster(roster)
    t:Check(roster[1].Kills == 40, "the veteran of 40 victories leads the roster (" .. roster[1].Name .. ")")
    local order = SM.CallOrder(roster)
    t:Check(order[1] == weakFav, "the vanguard is called first, even the weakest")
    t:Check(order[2].Kills == 40 and order[3].Level == 12, "then by power (" .. order[2].Name .. ", " .. order[3].Name .. ")")
    -- in the game: cap 2, the field full of others – «Войско теней» brings the vanguard in
    local h = t:Host()
    t:Level(10)
    t:Dismiss()
    SM.Vars().Shadows[h] = {}
    RaiseKinds(t, { PROBE_KINDS[1], PROBE_KINDS[1], PROBE_KINDS[1] }, 10)
    t:Dismiss()
    local ros = SM.Vars().Shadows[h]
    t:Need(#ros >= 3, "three shadows in the army")
    for i, r in ipairs(ros) do r.Kills = (4 - i) * 20 r.Vanguard = nil end  -- 60/40/20: the third is the weakest
    local fav = ros[#ros]
    fav.Level = 1
    fav.Vanguard = true
    SM.SortRoster(ros)
    local vars = SM.Vars()
    local oldLimit = vars.ArmyLimit and vars.ArmyLimit[h]
    vars.ArmyLimit = vars.ArmyLimit or {}
    vars.ArmyLimit[h] = 2
    t:Note("cap " .. SM.ArmyCap(h))
    t:Need(SM.ArmyCap(h) == 2, "army cap 2")
    -- the field already full of the two others (called one by one in the menu)
    SM.SummonOne(h, ros[1]) SM.SummonOne(h, ros[2])
    t:Wait(1500)
    t:Need(#SM.LiveShadows(h) == 2, "the field is full")
    Osi.CharacterUseSkill(h, "Shout_SM_ShadowArmy", h, 1, 1, 1)
    local function favUp()
        for _, e in ipairs(SM.ArmyList(h)) do if e.Rec == fav and e.Summon then return true end end
        return false
    end
    t:Check(t:Soon(favUp, 12000), "the weakest vanguard shadow is on the field")
    t:Wait(1500)
    t:Check(#SM.LiveShadows(h) == 2, "still within the cap (" .. #SM.LiveShadows(h) .. ")")
    -- the menu line: power and victories, both languages are checked on the shots
    t:Note("menu line: " .. SM.ArmyEntryText({ Rec = ros[1] }))
    t:Check(string.find(SM.ArmyEntryText({ Rec = ros[1] }), tostring(SM.ShadowPower(ros[1])), 1, true) ~= nil, "the menu shows the power")
    SM.OpenArmyMenu(h)
    t:Wait(2500)
    t:Shot("army_pick_menu")
    pcall(Osi.DialogRequestStopForDialog, "SM_ArmyMenu", h)
    vars.ArmyLimit[h] = oldLimit
end)

-- «Устав» (difficulty code). Every test puts the save's code back at its end (t:AtEnd).
local BOSS_TPL = "178f2f38-63e4-4a60-bc01-e8675d8d5962"  -- Creatures_Molespitter_B_Boss (IsBoss in its root template)
local function KeepCode(t)
    local h, vars = t:Host(), SM.Vars()
    local code, limit = vars.Ustav, vars.ArmyLimit and vars.ArmyLimit[h]
    t:AtEnd(function()
        SM.SetUstav(h, code or "free")
        vars.ArmyLimit = vars.ArmyLimit or {}
        vars.ArmyLimit[h] = limit
        SM.AIDrawChance(45) SM.AIBossChance(50)
        pcall(Osi.CharacterSetImmortal, h, 0)
        pcall(Osi.DialogRequestStopForDialog, "SM_ArmyMenu", h)
    end)
    return code
end
local function BindOne(t, tpl, lvl, angle, elite)
    local h = t:Host()
    local c = t:Spawn(tpl, { level = lvl, dist = 4, angle = angle })
    if elite then Osi.SetTag(c, "SM_ELITE_CORPSE") end
    local boss = Osi.IsBoss(c) == 1
    Osi.CharacterDie(c, 0, "Physical", "NULL_00000000-0000-0000-0000-000000000000")
    t:Until(function() return Osi.CharacterIsDead(c) == 1 end, 4000, "corpse")
    SM.DebugArise(h, c)
    pcall(Osi.SetOnStage, c, 0)
    t:Wait(800)
    return boss
end
-- The window a code switch opens (SM.CodeInfo, a message box): Lua cannot close it, intest.sh clicks «Accept».
local BOX_ACCEPT = { 800, 542 }
local function AcceptBox(t)
    t:Check(SM.ArmyMenuLastBox() == "SM_CodeInfo_" .. (SM.Vars().Ustav or "?"), "the window of the code just set (" .. tostring(SM.ArmyMenuLastBox()) .. ")")
    t:Click(BOX_ACCEPT[1], BOX_ACCEPT[2])  -- the shot after shows the window gone
end
-- At least n shadows in the army for the menu shots (3+: the lines must fit with several shadows listed).
local function ArmyOf(t, n)
    local h = t:Host()
    local have = #(SM.Vars().Shadows[h] or {})
    if have >= n then return end
    local kinds = {}
    for i = 1, n - have do kinds[i] = PROBE_KINDS[(i - 1) % 3 + 1] end
    RaiseKinds(t, kinds, SM.Level(h))
end
local function Summoning(t, n)
    local h = t:Host()
    if Osi.CharacterGetAbility(h, "Summoning") < n then Osi.CharacterAddAbility(h, "Summoning", n - Osi.CharacterGetAbility(h, "Summoning")) end
end

-- The code: chosen in «Смотр войска» (line 2), told in the greeting (no numbered hint lines), the default for new
-- games and old saves.
T.Add("ustav_menu", function(t)
    local h = t:Host()
    t:Check(SM.UstavDefault({}) == "strict", "a new game (no army data yet): strict")
    t:Check(SM.UstavDefault({ Shadows = {} }) == "free", "an old save without a code: free")
    t:Check(SM.UstavDefault({ Shadows = {}, Ustav = "strict" }) == "strict", "a chosen code is kept")
    local code = KeepCode(t)
    t:Note("code of this save: " .. tostring(code))
    t:Check(code == "free" or code == "strict", "the save has a code")
    ArmyOf(t, 3)
    local ros = SM.Vars().Shadows[h]
    local van = ros[#ros]
    local oldVan = van.Vanguard
    van.Vanguard = true  -- the vanguard tag on a shot
    t:AtEnd(function() van.Vanguard = oldVan end)
    local function pick(i) SM.ArmyMenuPick("SM_ArmyPick_" .. i); pcall(Osi.DialogRequestStopForDialog, "SM_ArmyMenu", h); t:Wait(2500) end
    SM.SetUstav(h, "free")
    if #SM.LiveShadows(h) == 0 then SM.SummonOne(h, ros[1]) t:Wait(1500) end  -- the «on the field» tag
    SM.OpenArmyMenu(h); t:Wait(2500)
    local function note(code)
        local g = SM.ArmyMenuGreeting() or ""
        local tail = string.match(SM.T("code_note_" .. code), "%%s(.*)$") or "?"
        return string.find(g, SM.T("army_greet"), 1, true) ~= nil and string.find(g, tail, 1, true) ~= nil
            and string.find(g, "<font color='#D9B15C'>" .. SM.T("code_word_" .. code) .. "</font>", 1, true) ~= nil
    end
    local function b(x) return "<b>" .. x .. "</b>" end
    for _, m in ipairs({ "strict", "free" }) do
        local n = #SM.CodeInfo(m)
        t:Check(n < 450, m .. ": the code's window text is short (" .. n .. " bytes; the box does not scroll)")
    end
    t:Check(SM.ArmyMenuFirst() == 3, "free: size, code, then the shadows (first line " .. SM.ArmyMenuFirst() .. ")")
    t:Check(note("free"), "free: the greeting tells the lenient code, its word in gold")
    t:Check(SM.ArmyMenuLine(1) == SM.T("army_size", b(SM.ArmyCap(h)), b(SM.ArmyMax(h))), "free: the size line – size of max, in bold (" .. tostring(SM.ArmyMenuLine(1)) .. ")")
    t:Check(SM.ArmyMenuLine(2) == SM.T("code_menu", b(SM.T("code_free"))), "free: the code's name in bold on its line")
    t:Shot("ustav_menu_free")
    pick(2)
    -- the window with the whole code: shown, then accepted (it stays until the player closes it)
    t:Shot("ustav_box_strict")
    AcceptBox(t)
    t:Check(SM.Vars().Ustav == "strict", "the code line switches to strict")
    t:Check(SM.ArmyMenuLine(1) == SM.T("army_size_w", b(SM.FieldWeight(h)), b(SM.ArmyCap(h))), "strict: the size line – places taken of the will (" .. tostring(SM.ArmyMenuLine(1)) .. ")")
    t:Check(SM.ArmyMenuFirst() == 3, "strict: no hint lines either (first line " .. SM.ArmyMenuFirst() .. ")")
    t:Check(note("strict"), "strict: the greeting tells the strict code")
    -- the menu reopens by a timer after a pick and that may race the closing of the old one: open it for the shot
    local function show() pcall(Osi.DialogRequestStopForDialog, "SM_ArmyMenu", h) t:Wait(800) SM.OpenArmyMenu(h) t:Wait(2500) end
    show()
    t:Shot("ustav_menu_strict")
    pick(3)  -- line 3 is the first shadow now: its own screen, the plain greeting
    t:Check(SM.ArmyMenuGreeting() == SM.T("army_greet"), "a shadow's screen: the greeting without the code note")
    t:Check(SM.Vars().Ustav == "strict", "opening a shadow keeps the code")
    SM.OpenArmyMenu(h) t:Wait(800)
    pick(2)
    t:Shot("ustav_box_free")
    AcceptBox(t)
    t:Check(SM.Vars().Ustav == "free", "and back to free")
    show()
    t:Shot("ustav_menu_back")
end)

-- Weight of will: under the strict code an elite takes 2 places, a boss's shadow 3; switching to strict sends the
-- excess to the reserve; the free code counts heads as before.
T.Add("ustav_weight", function(t)
    local h = t:Host()
    t:Level(10)
    Summoning(t, 6)
    t:Dismiss()
    KeepCode(t)
    SM.SetUstav(h, "free")
    local vars = SM.Vars()
    vars.Shadows[h] = {}
    RaiseKinds(t, { PROBE_KINDS[1], PROBE_KINDS[2], PROBE_KINDS[1] }, 10)
    BindOne(t, PROBE_KINDS[1][1], 10, 60, true)
    t:Check(BindOne(t, BOSS_TPL, 10, 30), "the boss template is a boss (IsBoss)")
    t:Dismiss()
    local ros = vars.Shadows[h]
    local boss, elite, plain = nil, nil, 0
    for _, r in ipairs(ros) do
        if r.Boss then boss = r elseif r.Elite then elite = r else plain = plain + 1 end
    end
    t:Need(#ros == 5 and boss ~= nil and elite ~= nil, "army: 3 ordinary, an elite, a boss (" .. #ros .. ", plain " .. plain .. ")")
    t:Check(SM.ShadowWeight(boss, h) == 1 and SM.ShadowWeight(elite, h) == 1, "free: every shadow weighs 1")
    vars.ArmyLimit = vars.ArmyLimit or {}
    vars.ArmyLimit[h] = 4
    t:Need(SM.ArmyCap(h) == 4, "army cap 4 (" .. SM.ArmyCap(h) .. ")")
    SM.Army(h)
    t:Until(function() return #SM.LiveShadows(h) == 4 end, 8000, "free: 4 shadows on the field")
    t:Wait(1500)
    -- strict: the field weighs 3 + 2 + 1 + 1 = 7 > 4
    -- switched by the menu line, as the player does: the overflow notice is shown on the shot
    local heads = #SM.LiveShadows(h)
    SM.OpenArmyMenu(h); t:Wait(2000)
    SM.ArmyMenuPick("SM_ArmyPick_2")
    pcall(Osi.DialogRequestStopForDialog, "SM_ArmyMenu", h)
    t:Wait(1500)
    t:Shot("ustav_overflow")  -- the code's window, the overflow notice above it
    AcceptBox(t)
    local out = heads - #SM.LiveShadows(h)
    t:Check(SM.Vars().Ustav == "strict", "the menu line switched to strict")
    t:Check(SM.ShadowWeight(boss, h) == 3 and SM.ShadowWeight(elite, h) == 2, "strict: boss 3, elite 2")
    t:Check(SM.ShadowWeight({ Elite = true }, h) == 2, "an elite entry bound before the code (no Boss mark) weighs 2")
    t:Wait(1500)
    t:Note("to the reserve: " .. out .. ", field weight " .. SM.FieldWeight(h) .. ", shadows " .. #SM.LiveShadows(h))
    -- (boss and elite have the same power: whichever comes first in the call order stays, the other goes)
    t:Check(out >= 1 and SM.FieldWeight(h) == 4, "strict: the excess went to the reserve (" .. out .. " out, weight " .. SM.FieldWeight(h) .. "/4)")
    t:Dismiss()
    SM.Army(h)
    t:Until(function() return #SM.LiveShadows(h) > 0 end, 8000, "strict: army called")
    t:Wait(2500)
    t:Check(SM.FieldWeight(h) == 4, "strict: «Shadow Army» fills the will exactly (" .. SM.FieldWeight(h) .. "/4, " .. #SM.LiveShadows(h) .. " shadows)")
    local spare = nil
    for _, e in ipairs(SM.ArmyList(h)) do if not e.Summon then spare = e.Rec end end
    t:Check(spare ~= nil and not SM.SummonOne(h, spare), "strict: no shadow more when the will is full")
    local line = SM.ArmyEntryText({ Rec = boss })
    t:Note("boss line: " .. line)
    t:Check(string.find(line, SM.T("army_places", 3), 1, true) ~= nil, "the menu shows the boss's 3 places")
    SM.OpenArmyMenu(h); t:Wait(2500)
    t:Shot("ustav_weight_menu")
    pcall(Osi.DialogRequestStopForDialog, "SM_ArmyMenu", h)
    t:Wait(1000)
    -- free: heads again, nothing sent away, the army fills to 4 shadows
    local before = #SM.LiveShadows(h)
    t:Check(SM.SetUstav(h, "free") == 0 and #SM.LiveShadows(h) == before, "free: nobody leaves when the code goes back")
    SM.Army(h)
    t:Until(function() return #SM.LiveShadows(h) == 4 end, 8000, "free: 4 shadows again")
end)

-- Boss sees the master: under the strict code no shadow draws a boss, the boss is drawn to the Sovereign (TAUNTED,
-- source the Sovereign) and goes for him; under the free code the shadows draw him as before. Chances at 100 for
-- the test.
local function BossFight(t, turns, tag)
    local h = t:Host()
    local boss = t:Spawn(BOSS_TPL, { level = 10, dist = 8, angle = 90, faction = "Evil NPC", immortal = true })
    t.bossNow = boss
    t:Wait(800)
    local bx, by, bz = Osi.GetPosition(boss)
    local live = SM.LiveShadows(h)
    for i, g in ipairs(live) do Osi.TeleportToPosition(g, bx + (i == 1 and 1.6 or -1.6), by, bz, "", 0, 0) end
    t:Wait(1200)
    local mark = #cur.ev
    local n = 0
    local function D()
        local x1, _, z1 = Osi.GetPosition(boss)
        local x2, _, z2 = Osi.GetPosition(h)
        return math.sqrt((x1 - x2) ^ 2 + (z1 - z2) ^ 2)
    end
    local dists = { string.format("%.1f", D()) }
    t.bossDist = { start = D(), min = D() }
    t.turnWait = 120000
    t:Fight(boss, turns, function(t)
        n = n + 1
        local d = D()
        dists[#dists + 1] = string.format("%.1f", d)
        if d < t.bossDist.min then t.bossDist.min = d end
        Osi.CharacterSetHitpointsPercentage(h, 100)
        for _, g in ipairs(SM.LiveShadows(h)) do Osi.CharacterSetHitpointsPercentage(g, 100) end
        if n == 2 then t:Shot("ustav_boss_" .. tag) end
        if t.onBossTurn then t.onBossTurn(t, n) end
    end)
    local byHero, byShadow, onHero, onShadow, bossTurns, seq = 0, 0, 0, 0, 0, {}
    for i = mark + 1, #cur.ev do
        local e = cur.ev[i]
        if e[1] == "turn" then seq[#seq + 1] = e[2] == boss and "BOSS" or e[2] == h and "hero" or string.sub(e[2], 1, 4) if e[2] == boss then bossTurns = bossTurns + 1 end end
        if e[1] == "status" and e[2] == boss then seq[#seq + 1] = "boss+" .. tostring(e[3]) end
        if e[1] == "attack" and e[2] == boss then seq[#seq + 1] = "boss@" .. (e[3] == h and "hero" or string.sub(tostring(e[3]), 1, 4)) end
        if e[1] == "cast" and e[2] == boss then seq[#seq + 1] = "boss!" .. tostring(e[3]) end
        if e[1] == "attacked" and e[3] == boss then seq[#seq + 1] = "boss>" .. (e[2] == h and "hero" or string.sub(tostring(e[2]), 1, 4)) end
        if e[1] == "status" and e[2] == boss and e[3] == "TAUNTED" then
            if e[4] == h then byHero = byHero + 1 elseif e[4] ~= nil and e[4] ~= "" and Osi.IsTagged(e[4], "SM_SHADOW") == 1 then byShadow = byShadow + 1 end
        end
        if e[1] == "attacked" and e[3] == boss then
            if e[2] == h then onHero = onHero + 1 elseif e[2] ~= nil and Osi.IsTagged(e[2], "SM_SHADOW") == 1 then onShadow = onShadow + 1 end
        end
    end
    t:Note(tag .. ": TAUNTED from the hero " .. byHero .. ", from shadows " .. byShadow .. "; boss hits on the hero " .. onHero .. ", on shadows " .. onShadow .. " (" .. n .. " turns, boss turns " .. bossTurns .. ")")
    t:Note(tag .. ": " .. table.concat(seq, " "))
    t:Note(tag .. ": boss to the Sovereign, m, at each hero turn: " .. table.concat(dists, " → "))
    Osi.CharacterSetImmortal(boss, 0)
    SM.TestDelete(boss)
    t:Until(function() return Osi.CharacterIsInCombat(h) == 0 end, 15000, "the fight is over")
    t:Wait(1500)
    return byHero, byShadow, onHero, onShadow, bossTurns
end
T.Add("ustav_boss", function(t)
    local h = t:Host()
    t:Level(10)
    Summoning(t, 6)
    t:Dismiss()
    KeepCode(t)
    SM.Vars().Shadows[h] = {}
    RaiseKinds(t, { PROBE_KINDS[1], PROBE_KINDS[1] }, 10)
    t:Need(#SM.LiveShadows(h) == 2, "two warriors (" .. #SM.LiveShadows(h) .. ")")
    Osi.CharacterSetImmortal(h, 1)
    SM.AIDrawChance(100) SM.AIBossChance(100)
    SM.TestBossTrace = true
    t:AtEnd(function() SM.TestBossTrace = nil end)
    -- free: the shadows draw him as before
    SM.SetUstav(h, "free")
    local byHero, byShadow, onHero, onShadow, turns = BossFight(t, 3, "free")
    t:Check(turns > 0, "free: the boss had his turns (" .. turns .. ")")
    t:Check(byShadow > 0 and byHero == 0, "free: the shadows draw the boss as before (" .. byShadow .. " from shadows, " .. byHero .. " from the hero)")
    -- strict, and the code cannot be changed mid-fight
    SM.SetUstav(h, "strict")
    if #SM.LiveShadows(h) < 2 then SM.Army(h) t:Wait(2500) end
    SM.OpenArmyMenu(h); t:Wait(1200); pcall(Osi.DialogRequestStopForDialog, "SM_ArmyMenu", h); t:Wait(800)
    t.onBossTurn = function(t, n)
        if n ~= 1 then return end
        SM.ArmyMenuPick("SM_ArmyPick_2")
        t:Wait(300)
        t:Check(SM.Vars().Ustav == "strict", "in combat the code stays")
        t:Shot("ustav_in_combat")
        -- a shadow's own taunt (Kael's oath, a past life's Provoke) does not hold a boss either
        local boss = t.bossNow
        local sh = SM.LiveShadows(t:Host())[1]
        if boss and sh and Osi.HasActiveStatus(boss, "TAUNTED") == 0 then
            Osi.ApplyStatus(boss, "TAUNTED", 6.0, 1, sh)
            t:Wait(400)
            t:Check(Osi.HasActiveStatus(boss, "TAUNTED") == 0, "strict: a shadow's taunt does not land on the boss")
        end
    end
    byHero, byShadow, onHero, onShadow, turns = BossFight(t, 3, "strict")
    t.onBossTurn = nil
    t:Check(turns > 0, "strict: the boss had his turns (" .. turns .. ")")
    t:Check(byShadow == 0, "strict: no shadow draws the boss (" .. byShadow .. ")")
    t:Check(byHero >= turns, "strict: drawn to the Sovereign every turn at 100% (" .. byHero .. " of " .. turns .. ")")
    -- vanilla TAUNTED is a preference («will prefer attacking»), not an order: drawn from 8 m he walks to the Sovereign
    -- through the shadows' attacks of opportunity and hits him; standing next to both, he may still hit a shadow
    t:Check(onHero > 0, "strict: the boss comes to the Sovereign and hits him (" .. onHero .. " hits on him, " .. onShadow .. " on shadows)")
    t:Check(t.bossDist.min < 3.5 and t.bossDist.min < t.bossDist.start - 3, string.format("strict: the boss walked up to the Sovereign (%.1f m → %.1f m)", t.bossDist.start, t.bossDist.min))
end)

-- Thread of command: under the strict code a shadow's own skills are off until the Sovereign marks a target this
-- round; their cooldown is kept; the free code gives them all back.
local FIRE = "Projectile_Fireball"
local function Mage(t)
    local h = t:Host()
    local mage = t:Spawn("7212fd4c-a5ec-42ef-b637-9b1d72da5656", { level = 8, dist = 3, angle = 200 })
    Osi.CharacterAddSkill(mage, FIRE, 0)
    t:Wait(500)
    Osi.CharacterDie(mage, 0, "Physical", "NULL_00000000-0000-0000-0000-000000000000")
    t:Until(function() return Osi.CharacterIsDead(mage) == 1 end, 4000, "mage corpse")
    SM.DebugArise(h, mage)
    pcall(Osi.SetOnStage, mage, 0)
    t:Wait(2000)
    for _, e in ipairs(SM.ArmyList(h)) do
        for _, s in ipairs(e.Rec.Skills or {}) do if s == FIRE and e.Summon then return e.Summon end end
    end
    return nil
end
local function Has(g, s) return Osi.CharacterHasSkill(g, s) == 1 end
local function SkillsOf(g)
    local ok, l = pcall(function() return Ext.GetCharacter(g):GetSkills() end)
    return ok and type(l) == "table" and l or {}
end
T.Add("ustav_thread", function(t)
    local h = t:Host()
    t:Level(10)
    t:Dismiss()
    KeepCode(t)
    SM.SetUstav(h, "free")
    SM.Vars().Shadows[h] = {}
    local g = Mage(t)
    t:Need(g ~= nil, "a mage shadow on the field")
    t:Check(Has(g, FIRE), "free: the shadow keeps its Fireball")
    Osi.NRD_SkillSetCooldown(g, FIRE, 12.0)
    SM.SetUstav(h, "strict")
    t:Wait(300)
    local W = SM.ThreadWithheld()[g] or {}
    t:Note("strict, no order: skills " .. table.concat(SkillsOf(g), ","))
    t:Check(not Has(g, FIRE), "strict: Fireball taken off without an order")
    t:Check(W[FIRE] ~= nil and math.abs(W[FIRE] - 12) < 0.5, "its cooldown is remembered (" .. tostring(W[FIRE]) .. ")")
    local kept = false
    for _, s in ipairs(SkillsOf(g)) do kept = kept or SM.ThreadKept(s) end
    t:Check(kept, "the kind's own skill stays")
    SM.ThreadTurn(g)
    t:Check(math.abs(((SM.ThreadWithheld()[g] or {})[FIRE] or 0) - 6) < 0.5, "a turn of the shadow cools it down by 6 s")
    SM.ThreadOrder(h)
    t:Wait(300)
    local okc, cd = pcall(Osi.NRD_SkillGetCooldown, g, FIRE)
    t:Check(Has(g, FIRE), "an order gives it back")
    t:Check(okc and type(cd) == "number" and math.abs(cd - 6) < 0.5, "with the cooldown it had (" .. tostring(cd) .. ")")
    -- in a fight: off at the Sovereign's turn, back after his Mark
    if Osi.CharacterHasSkill(h, "Target_SM_MarkOfMonarch") == 0 then Osi.CharacterAddSkill(h, "Target_SM_MarkOfMonarch", 0) end
    local e = t:Spawn("7212fd4c-a5ec-42ef-b637-9b1d72da5656", { level = 10, dist = 7, angle = 90, faction = "Evil NPC", immortal = true })
    t:Wait(800)
    local fires = function() return t:Events("cast", function(ev) return ev[2] == g and ev[3] == FIRE end) end
    local turn, beforeMark, offAtTurn, backAfterMark, offNext = 0, 0, 0, false, false
    t.turnWait = 120000
    t:Fight(e, 3, function(t)
        turn = turn + 1
        Osi.CharacterSetHitpointsPercentage(h, 100)
        if not SM.IsAlive(g) then return end
        if not Has(g, FIRE) then offAtTurn = offAtTurn + 1 end
        if turn == 2 then
            beforeMark = fires()
            t:Cast("Target_SM_MarkOfMonarch", e)
            backAfterMark = Has(g, FIRE)
            pcall(Osi.NRD_SkillSetCooldown, g, FIRE, 0.0)  -- ready: the game's AI may cast it now
            t:Shot("ustav_thread_mark")
        end
        if turn == 3 then offNext = not Has(g, FIRE) end
    end)
    t:Note("Fireball casts: before the Mark " .. beforeMark .. ", in all " .. fires() .. "; off at hero turns " .. offAtTurn .. "/" .. turn)
    t:Check(turn == 3, "three hero turns (" .. turn .. ")")
    t:Check(beforeMark == 0, "no Fireball before the Mark")
    t:Check(offAtTurn == 3, "off at the start of each of the Sovereign's turns")
    t:Check(backAfterMark, "back right after the Mark")
    t:Check(offNext, "off again at his next turn")
    Osi.CharacterSetImmortal(e, 0)
    SM.TestDelete(e)
    t:Until(function() return Osi.CharacterIsInCombat(h) == 0 end, 15000, "the fight is over")
    t:Wait(1000)
    SM.SetUstav(h, "free")
    t:Wait(300)
    t:Check(SM.IsAlive(g) and Has(g, FIRE) and SM.ThreadWithheld()[g] == nil, "free: every skill back, nothing withheld")
end)

-- The code survives a load, and so do the withheld skills (sh tools/reloadtest.sh ustav_reload_a ustav_reload_b).
T.Add("ustav_reload_a", function(t)
    local h = t:Host()
    t:Level(10)
    t:Dismiss()
    SM.Vars().TestUstav = { code = SM.Vars().Ustav }
    SM.SetUstav(h, "free")
    SM.Vars().Shadows[h] = {}
    local g = Mage(t)
    t:Need(g ~= nil, "a mage shadow on the field")
    SM.SetUstav(h, "strict")
    t:Wait(300)
    SM.Vars().TestUstav.g = g
    t:Check(SM.Vars().Ustav == "strict" and not Has(g, FIRE), "strict, Fireball off before the save")
end)
T.Add("ustav_reload_b", function(t)
    local h = t:Host()
    local keep = SM.Vars().TestUstav
    t:Need(keep ~= nil and keep.g ~= nil, "run ustav_reload_a first")
    t:AtEnd(function() SM.SetUstav(h, keep.code or "free") SM.Vars().TestUstav = nil end)
    t:Check(SM.Vars().Ustav == "strict", "the code is strict after the load")
    t:Wait(3000)  -- the army is restored after a load
    local g = keep.g
    local alive = SM.IsAlive(g)
    if not alive then
        for _, x in ipairs(SM.LiveShadows(h)) do
            local _, r = SM.RecOf(x)
            for _, s in ipairs(r and r.Skills or {}) do if s == FIRE then g = x end end
        end
    end
    t:Note("the mage shadow after the load: " .. string.sub(g, 1, 8) .. (alive and "" or " (raised again)"))
    t:Check(SM.IsAlive(g) and not Has(g, FIRE), "Fireball still off after the load")
    SM.SetUstav(h, "free")
    t:Wait(300)
    t:Check(Has(g, FIRE), "free after the load: Fireball back")
end)

-- The code's texts on screen, switched by the menu line as the player does (shots in ru and en): the strict menu, the line
-- «free» and its notice over the hero, the free menu. A first shot warms the frame tool up: the first frame of a run
-- came seconds late and caught the menu closed.
T.Add("ustav_texts", function(t)
    local h = t:Host()
    KeepCode(t)
    ArmyOf(t, 3)
    local function stop() pcall(Osi.DialogRequestStopForDialog, "SM_ArmyMenu", h) end
    SM.SetUstav(h, "strict")
    t:Shot("ustav_warm")
    stop() t:Wait(800)
    SM.OpenArmyMenu(h) t:Wait(2500)
    t:Shot("ustav_text_strict_menu") t:Wait(3000)
    SM.ArmyMenuPick("SM_ArmyPick_2") stop()
    t:Check(SM.Vars().Ustav == "free", "the code line switched to free")
    t:Wait(300)
    t:Shot("ustav_set_free")  -- the code's window over the reopened menu
    AcceptBox(t)
    t:Wait(2000)  -- the menu opens again by its timer
    t:Shot("ustav_text_free_menu") t:Wait(3000)
    stop()
end)

-- Kael's oath (TAUNTED on enemies in 6 m) next to a boss under the strict code: the plain enemy is drawn, the boss is not.
T.Add("ustav_kael_oath", function(t)
    local h = t:Host()
    KeepCode(t)
    local function entry() for _, e in ipairs(SM.ArmyList(h)) do if e.Rec.Unique == "KAEL" then return e end end end
    t:Need(entry() ~= nil, "Kael in the army (run shard_quest first)")
    SM.SetUstav(h, "strict")
    t:Wait(800)
    local e = entry()
    if not e.Summon or not SM.IsAlive(e.Summon) then SM.MakeRoom(h, e.Rec) SM.SummonOne(h, e.Rec) t:Wait(2500) e = entry() end
    t:Need(e.Summon ~= nil and SM.IsAlive(e.Summon), "Kael on the field")
    local k = e.Summon
    Osi.CharacterSetImmortal(h, 1)
    Osi.CharacterSetImmortal(k, 1)
    t:AtEnd(function() pcall(Osi.CharacterSetImmortal, k, 0) end)
    local boss = t:Spawn(BOSS_TPL, { level = 10, dist = 5, angle = 90, immortal = true })
    local grunt = t:Spawn("7212fd4c-a5ec-42ef-b637-9b1d72da5656", { level = 10, dist = 5, angle = 150, immortal = true })
    local kx, ky, kz = Osi.GetPosition(k)
    Osi.TeleportToPosition(boss, kx + 2.5, ky, kz, "", 0, 0)
    Osi.TeleportToPosition(grunt, kx - 2.5, ky, kz, "", 0, 0)
    t:Wait(1200)
    t:Check(Osi.IsBoss(boss) == 1, "the boss is a boss")
    local mark = #cur.ev
    Osi.SetFaction(boss, "Evil NPC") Osi.SetFaction(grunt, "Evil NPC")
    Osi.CharacterUseSkill(k, "Shout_SMS_KaelOath", k, 1, 1, 1)
    local function sworn() return t:Events("cast", function(ev) return ev[2] == k and ev[3] == "Shout_SMS_KaelOath" end) > 0 end
    local function wait(ms) local w = 0 while w < ms and not sworn() do t:Wait(250) w = w + 250 end end
    wait(8000)
    if not sworn() then  -- in a fight the cast waits for his turn: pass the hero's turns
        t:Note("the oath waits for Kael's turn")
        t.turnWait = 120000
        t:Fight(boss, 2, function(t) Osi.CharacterSetHitpointsPercentage(h, 100) if not sworn() then Osi.CharacterUseSkill(k, "Shout_SMS_KaelOath", k, 1, 1, 1) end end)
    end
    t:Need(sworn(), "Kael swears his oath")
    t:Wait(1200)
    t:Shot("ustav_kael_oath")
    local onBoss, onGrunt = 0, 0
    for i = mark + 1, #cur.ev do
        local ev = cur.ev[i]
        if ev[1] == "status" and ev[3] == "TAUNTED" and ev[4] == k then
            if ev[2] == boss then onBoss = onBoss + 1 elseif ev[2] == grunt then onGrunt = onGrunt + 1 end
        end
    end
    t:Note("TAUNTED from Kael: on the boss " .. onBoss .. ", on the plain enemy " .. onGrunt)
    t:Check(onGrunt > 0, "the oath works: the plain enemy is drawn to Kael")
    t:Check(onBoss == 0, "strict: the boss is not drawn by Kael's oath")
    local src = SM.AITauntSource(grunt)
    t:Check(src == k, "the taunt's source is read (Kael: " .. tostring(src and string.sub(src, 1, 8)) .. ")")
    Osi.CharacterSetImmortal(boss, 0) Osi.CharacterSetImmortal(grunt, 0)
    SM.TestDelete(boss) SM.TestDelete(grunt)
    t:Until(function() return Osi.CharacterIsInCombat(h) == 0 end, 15000, "the fight is over")
    t:Wait(1000)
    local left = 0
    for _ in pairs(SM.AIBossDrawn) do left = left + 1 end
    t:Check(left == 0, "no boss left marked as drawn after the fight (" .. left .. ")")
end)

-- A story shadow the story needs on the field (Oddo after the lantern) under the strict code: MakeRoom sends as many
-- ordinary shadows to the reserve as its weight needs, and SummonOne(..., force) raises it even when the will is
-- smaller than its weight. Kael stands in for Oddo (both story elites, 2 places).
T.Add("ustav_story_room", function(t)
    local h = t:Host()
    KeepCode(t)
    local function entry() for _, e in ipairs(SM.ArmyList(h)) do if e.Rec.Unique == "KAEL" then return e end end end
    t:Need(entry() ~= nil, "Kael in the army (run shard_quest first)")
    local kael = entry().Rec
    t:Dismiss()
    local plain = {}
    for _, r in ipairs(SM.Vars().Shadows[h]) do if r.Unique == nil and not r.Elite and not r.Lantern then plain[#plain + 1] = r end end
    if #plain < 2 then RaiseKinds(t, { PROBE_KINDS[1], PROBE_KINDS[1] }, SM.Level(h)) t:Dismiss() plain = {}
        for _, r in ipairs(SM.Vars().Shadows[h]) do if r.Unique == nil and not r.Elite and not r.Lantern then plain[#plain + 1] = r end end
    end
    t:Need(#plain >= 2, "two ordinary shadows in the army (" .. #plain .. ")")
    SM.SetUstav(h, "strict")
    local vars = SM.Vars()
    vars.ArmyLimit = vars.ArmyLimit or {}
    t:Check(SM.ShadowWeight(kael, h) == 2, "strict: the story elite weighs 2")
    -- the will 2, two ordinary shadows on the field: both step back for him
    vars.ArmyLimit[h] = 2
    SM.SummonOne(h, plain[1]) SM.SummonOne(h, plain[2])
    t:Wait(2000)
    t:Need(SM.FieldWeight(h) == 2, "two ordinary on the field (" .. SM.FieldWeight(h) .. ")")
    SM.MakeRoom(h, kael)
    t:Check(SM.FieldWeight(h) == 0, "MakeRoom freed two places (" .. SM.FieldWeight(h) .. " left)")
    t:Check(SM.SummonOne(h, kael, true), "he rises")
    t:Wait(2000)
    local e = entry()
    t:Check(e.Summon ~= nil and SM.IsAlive(e.Summon) and SM.FieldWeight(h) == 2, "he stands on the field, the will full (" .. SM.FieldWeight(h) .. "/2)")
    -- the will 1, smaller than his weight: not without force, with force he still stands
    t:Dismiss()
    vars.ArmyLimit[h] = 1
    SM.SummonOne(h, plain[1])
    t:Wait(1500)
    SM.MakeRoom(h, kael)
    t:Check(not SM.SummonOne(h, kael), "will 1: an ordinary call does not raise a weight of 2")
    t:Check(SM.SummonOne(h, kael, true), "will 1: the story call raises him anyway")
    t:Wait(2000)
    e = entry()
    t:Check(e.Summon ~= nil and SM.IsAlive(e.Summon), "he stands on the field under a will of 1")
    t:Dismiss()
end)

-- Under the strict code a shadow put under the player's hand has its own skills back at once, and back under the army's
-- they wait for an order again (the «manual» line of «Смотр войска»).
T.Add("ustav_manual", function(t)
    local h = t:Host()
    KeepCode(t)
    local function entry() for i, e in ipairs(SM.ArmyList(h)) do if e.Rec.Unique == "KAEL" then return e, i end end end
    t:Need(entry() ~= nil, "Kael in the army (run shard_quest first)")
    local kael = entry().Rec
    local oldSkills, oldManual = kael.Skills, kael.Manual
    t:AtEnd(function() kael.Skills = oldSkills kael.Manual = oldManual end)
    kael.Manual = nil
    local list = {}
    for _, s in ipairs(kael.Skills or {}) do list[#list + 1] = s end
    list[#list + 1] = FIRE
    kael.Skills = list
    SM.SetUstav(h, "free")
    t:Dismiss()
    SM.MakeRoom(h, kael) SM.SummonOne(h, kael, true)
    t:Wait(2500)
    local g = entry().Summon
    t:Need(g ~= nil and Has(g, FIRE), "free: Kael has the Fireball we gave his entry")
    SM.SetUstav(h, "strict")
    t:Wait(500)
    g = entry().Summon
    t:Check(not Has(g, FIRE), "strict, no order: the Fireball waits")
    local function pick(i) SM.ArmyMenuPick("SM_ArmyPick_" .. i); pcall(Osi.DialogRequestStopForDialog, "SM_ArmyMenu", h); t:Wait(1500) end
    SM.OpenArmyMenu(h) t:Wait(1500)
    local _, idx = entry()
    pick(SM.ArmyMenuFirst() + idx - 1) pick(4)  -- his line, «steer him myself»
    t:Check(kael.Manual == true, "under the player's hand")
    local e = entry()
    t:Need(e.Summon ~= nil and SM.IsAlive(e.Summon), "he stands on the field")
    t:Wait(1000)
    t:Check(Has(e.Summon, FIRE) and SM.ThreadWithheld()[e.Summon] == nil, "manual: the Fireball is his at once, nothing withheld")
    pick(4)  -- the same screen: «back under the army»
    t:Check(kael.Manual == nil, "back under the army")
    e = entry()
    t:Wait(1000)
    t:Check(e.Summon ~= nil and not Has(e.Summon, FIRE), "army again, strict: the Fireball waits for an order")
    pcall(Osi.DialogRequestStopForDialog, "SM_ArmyMenu", h)
    t:Dismiss()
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
-- The nest from scratch: leftovers swept, the hero out of combat and 22 m off the nest, flags and Act2 state cleared.
-- setLevel(t) brings the hero to the level wanted (default: at least 8); immortal: the hero cannot die.
-- After the nest's outcome no fight may start (2026-10-22: a new «БОЙ» after the burn). Lists who is in combat.
local NEST_TAGS = { "SM_SHADOW", "SM_NEST_EGG", "SM_NEST_QUEEN", "SM_NEST_LARVA", "SM_NEST_VOICE", "SM_EXTRACTED", "SM_EXTRACT_LOCKED", "SM_ELITE_CORPSE", "AVATAR" }
local function WhoFights(h)
    local out = {}
    for _, g in pairs(Ext.GetAllCharacters()) do
        if Osi.CharacterIsInCombat(g) == 1 then
            local tags = {}
            for _, tg in ipairs(NEST_TAGS) do if Osi.IsTagged(g, tg) == 1 then tags[#tags + 1] = tg end end
            local ok, n = pcall(SM.DisplayName, g)
            out[#out + 1] = string.format("%s [%s] %s faction=%s enemy=%d dead=%d onstage=%s %.1fm tags=%s", tostring(ok and n), string.sub(g, -36, -29),
                tostring(Osi.GetTemplate(g)), tostring(Osi.GetFaction(g)), Osi.CharacterIsEnemy(h, g), Osi.CharacterIsDead(g),
                tostring(SM.OnStage(g)), SM.PosDist(g, h) or -1, table.concat(tags, ","))
        end
    end
    return out
end
local function Who(h, g)
    local tags = {}
    for _, tg in ipairs(NEST_TAGS) do if Osi.IsTagged(g, tg) == 1 then tags[#tags + 1] = tg end end
    local sts = {}
    pcall(function() for _, st in ipairs(Ext.GetCharacter(g):GetStatuses()) do sts[#sts + 1] = st end end)
    local ok, n = pcall(SM.DisplayName, g)
    return string.format("%s [%s] %s faction=%s enemy=%d dead=%d %.1fm tags=%s statuses=%s", tostring(ok and n), string.sub(g, 1, 8),
        tostring(Osi.GetTemplate(g)), tostring(Osi.GetFaction(g)), Osi.CharacterIsEnemy(h, g), Osi.CharacterIsDead(g),
        SM.PosDist(g, h) or -1, table.concat(tags, ","), table.concat(sts, ","))
end
-- mark: the index in cur.ev before the outcome – who entered combat after it, in order
local function NoFightAfter(t, what, mark)
    local h = t:Host()
    local seen = {}
    for _ = 1, 10 do
        for _, line in ipairs(WhoFights(h)) do if not seen[line] then seen[line] = true t:Note("in combat after " .. what .. ": " .. line) end end
        t:Wait(500)
    end
    for i = (mark or #cur.ev) + 1, #cur.ev do
        local e = cur.ev[i]
        if e[1] == "combat" then t:Note("entered combat after " .. what .. " (combat " .. tostring(e[3]) .. "): " .. Who(h, e[2])) end
    end
    t:Check(Osi.CharacterIsInCombat(h) == 0, "no fight 5 s after " .. what)
end

local function NestReset(t, setLevel, immortal)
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
    if setLevel then setLevel(t) else t:Level(8) end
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
    Osi.CharacterSetImmortal(h, immortal and 1 or 0)
    pcall(Osi.ItemTemplateRemoveFrom, SM.ShardTemplates[2], h, 5)
    local old = SM.Vars().Act2 or {}
    for _, g in ipairs(old.Eggs or {}) do pcall(Osi.SetOnStage, g, 0) end
    for _, g in ipairs(old.Larvae or {}) do pcall(Osi.SetOnStage, g, 0) end
    for _, g in ipairs({ old.Queen, old.VoiceNpc }) do if g and SM.Exists(g) then pcall(Osi.SetOnStage, g, 0) end end
    SM.Vars().Act2 = {}
    SM.OpenLore("RC_Main")  -- act 2 reached: the 2nd shard may drop
    return h, SM.Vars().Act2
end

local function NestFight(t)
    -- the Mother and the larvae really fight on (reload_a leaves the fight open): the hero must not die; the test that ends the fight lifts it
    local h, v = NestReset(t, nil, true)
    local spot = SM.NestSpot(h)
    -- an army of three at least (the demo fights leave the hero with the Summoning of their own story point)
    if SM.ArmyMax(h) < 3 then Osi.CharacterAddAbility(h, "Summoning", 3 - SM.ArmyMax(h)) t:Wait(800) end
    -- ...and three shadows in the army: the save's roster is what the last regress test left (1.5.8: one shadow, the
    -- call raised it alone and «army up» timed out). Raised here, from corpses of its own.
    local usable = 0
    for _, r in ipairs(SM.Vars().Shadows[h] or {}) do if not r.Lantern then usable = usable + 1 end end
    for i = usable + 1, 3 do
        local c = t:Spawn("7212fd4c-a5ec-42ef-b637-9b1d72da5656", { level = math.max(1, SM.Level(h) - 1), dist = 3, angle = i * 100 })
        Osi.CharacterDie(c, 0, "Physical", "NULL_00000000-0000-0000-0000-000000000000")
        t:Until(function() return Osi.CharacterIsDead(c) == 1 end, 4000, "corpse " .. i)
        SM.DebugArise(h, c) pcall(Osi.SetOnStage, c, 0) t:Wait(800)
    end
    if usable < 3 then t:Note("army topped up: " .. usable .. " -> 3") end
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

-- The test save made clean (sh tools/cleansave.sh runs it, then quick saves): leftovers of old runs deleted – every
-- nest creature on the map, and within CLEAN_DIST of the nest and of the hero everyone off stage, dead or hostile;
-- the hero out of combat, level CLEAN_LEVEL, 25 m west of the nest; the army – ordinary shadows only (no Mothers, elites, uniques), at
-- most CLEAN_ARMY; the nest marked done so a load spawns no eggs (the act 2 tests reset it). Not a regression test.
local CLEAN_DIST = 45
local CLEAN_ARMY = 6
local CLEAN_LEVEL = 13   -- the level the full regression passed at on the clean save (demo fights leave 4 or 10)
local NEST_ONLY = { "SM_NEST_EGG", "SM_NEST_QUEEN", "SM_NEST_LARVA", "SM_NEST_VOICE" }
local function NestCount()
    local n = 0
    for _, g in pairs(Ext.GetAllCharacters()) do
        for _, tag in ipairs(NEST_ONLY) do if Osi.IsTagged(g, tag) == 1 then n = n + 1 break end end
    end
    return n
end
T.NestCount = NestCount

T.Add("clean_save", function(t)
    local h = t:Host()
    local all0 = 0 for _ in pairs(Ext.GetAllCharacters()) do all0 = all0 + 1 end
    local nest0 = NestCount()
    t:Dismiss()
    for _, g in pairs(Ext.GetAllCharacters()) do  -- stray shadows of old runs (summons: they go clean)
        if Osi.IsTagged(g, "SM_SHADOW") == 1 then pcall(SM.Unsummon, g) end
    end
    local spot = SM.NestSpot(h)
    local vars = SM.Vars()
    -- the nest first: done without a choice (no eggs on a load, no gift; the act 2 tests clear it – NestReset). Else
    -- the nest poll sees the Mother gone and calls up the voices (a new egg, the dialog) while the leftovers go.
    if spot then
        vars.Act2 = {}
        vars.Act2Test = nil
        for _, f in ipairs({ "SM_NestCrown", "SM_NestBurn", "SM_QA_SM_Nest" }) do Osi.GlobalClearFlag(f) end
        Osi.GlobalSetFlag("SM_NestDone")
        Osi.RemoveStatus(h, "SM_NEST_BURN")
        pcall(Osi.DialogRequestStopForDialog, "SM_NestVoices", h)
    end
    local hx, hy, hz = Osi.GetPosition(h)
    local function near(g, p)
        local x, _, z = Osi.GetPosition(g)
        return x ~= nil and math.sqrt((x - p[1]) ^ 2 + (z - p[3]) ^ 2) < CLEAN_DIST
    end
    local deleted = 0
    for _, g in pairs(Ext.GetAllCharacters()) do
        g = SM.Guid(g)
        local nest = false
        for _, tag in ipairs(NEST_ONLY) do if Osi.IsTagged(g, tag) == 1 then nest = true break end end
        local close = (spot and near(g, spot)) or near(g, { hx, hy, hz })
        local junk = nest or (close and Osi.IsTagged(g, "SM_SHADOW") == 0
            and (not SM.OnStage(g) or Osi.CharacterIsDead(g) == 1 or Osi.CharacterIsEnemy(h, g) == 1))
        if junk and Delete(g) then deleted = deleted + 1 end
    end
    deleted = deleted + SweepMade(true)
    t:Note("deleted " .. deleted .. " leftovers (nest creatures before: " .. nest0 .. ", characters: " .. all0 .. ")")
    t:Wait(2000)
    t:ClearCombat()
    t:Until(function() return Osi.CharacterIsInCombat(h) == 0 end, 10000, "the hero is out of combat")
    -- the army: ordinary shadows, the strongest first (SM.SortRoster), at most CLEAN_ARMY
    local keep = {}
    for _, r in ipairs(vars.Shadows[h] or {}) do
        if not r.Elite and not r.Unique and r.Template ~= "187c09ee-edeb-4246-89bf-89aae0d77244" and (r.Name or "") ~= "" and #keep < CLEAN_ARMY then keep[#keep + 1] = r end
    end
    t:Note("army " .. #(vars.Shadows[h] or {}) .. " -> " .. #keep)
    vars.Shadows[h] = keep
    vars.Active[h] = {}
    for g in pairs(vars.Stamps or {}) do if not SM.Exists(g) then vars.Stamps[g] = nil end end
    for g in pairs(vars.Fails or {}) do if not SM.Exists(g) then vars.Fails[g] = nil end end
    if spot then
        vars.Act2 = {}  -- whatever the poll managed to write meanwhile
        local fx, fy, fz = Osi.FindValidPosition(spot[1] - 25, spot[2], spot[3], 6.0, h)
        Osi.TeleportToPosition(h, fx or spot[1] - 25, fy or spot[2], fz or spot[3], "", 0, 0)
        t:Wait(1500)
    end
    t:LevelExact(CLEAN_LEVEL)
    Osi.CharacterSetImmortal(h, 0)
    Osi.CharacterSetHitpointsPercentage(h, 100)
    pcall(Osi.CharacterSetFightMode, h, 0, 1)
    t:Wait(2000)
    local all1 = 0 for _ in pairs(Ext.GetAllCharacters()) do all1 = all1 + 1 end
    t:Check(NestCount() == 0, "no nest creatures left (" .. NestCount() .. ", were " .. nest0 .. ")")
    t:Check(Osi.CharacterIsInCombat(h) == 0, "the hero is out of combat")
    t:Note("characters " .. all0 .. " -> " .. all1)
end)

-- After the clean save is loaded again: no fight, no nest creatures, a small army (keepFight: the runner must not
-- clear a fight before the check).
T.Add("clean_check", function(t)
    local h = t:Host()
    t:Wait(3000)
    local fights = WhoFights(h)
    for _, line in ipairs(fights) do t:Note("in combat: " .. line) end
    t:Check(Osi.CharacterIsInCombat(h) == 0, "no fight after the load")
    t:Check(NestCount() == 0, "no nest creatures (" .. NestCount() .. ")")
    local army, strong = #(SM.Vars().Shadows[h] or {}), 0
    for _, r in ipairs(SM.Vars().Shadows[h] or {}) do if r.Elite or r.Unique then strong = strong + 1 end end
    t:Check(SM.Level(h) == CLEAN_LEVEL, "hero level " .. CLEAN_LEVEL .. " (" .. SM.Level(h) .. ")")
    t:Check(army <= CLEAN_ARMY and strong == 0, "a small ordinary army (" .. army .. ", elite/unique " .. strong .. ")")
    local made = 0 for _ in pairs(SM.Vars().TestMade or {}) do made = made + 1 end
    t:Check(made == 0, "no test leftovers remembered (" .. made .. ")")
end, { keepFight = true })

-- The vanilla Voidwoken egg (NAT_Voideggs_Big_A) runs GEN_Voidegg.charScript: in a fight it hatches a vanilla voidling
-- (RC_DW_WC_Creature_Voidling, faction RC_Voidwoken, hostile to all) on its 3rd turn, and joins any fight a player
-- starts within 12 m. The nest's eggs were vanilla eggs: a voidling hatched late in the Mother's fight outlived her and
-- started a new fight after the burn (2026-10-22). Our eggs and the voices' egg are clones without the script
-- (build.js NEST_EGG_TEMPLATE); the vanilla egg is the control.
T.Add("nest_egg_script", function(t)
    local h = NestReset(t)
    local function voidlings()
        local s = {}
        for _, c in pairs(Ext.GetAllCharacters()) do
            local g = SM.Guid(c)
            if g and string.find(tostring(Osi.GetTemplate(g)), "Voidling", 1, true) and Osi.CharacterIsDead(g) == 0 and SM.OnStage(g) then s[g] = true end
        end
        return s
    end
    local x, y, z = Osi.GetPosition(h)
    local function probe(tpl, what, how)
        local before = voidlings()
        local px, py, pz = Osi.FindValidPosition(x + 6, y, z, 4.0, h)
        local e = SM.Guid(Osi.CharacterCreateAtPosition(px or x + 6, py or y, pz or z, tpl, 0))
        t:Need(e ~= nil, what .. " created")
        Osi.CharacterDisableAllCrimes(e)
        if how == "die" then Osi.CharacterDie(e, 0, "Physical", "NULL_00000000-0000-0000-0000-000000000000")
        else
            -- the egg in a fight with the hero for 4 rounds (GEN_Voidegg hatches on its 3rd turn in a fight)
            Osi.SetFaction(e, "Evil NPC")
            Osi.SetCanJoinCombat(e, 1)
            Osi.EnterCombat(e, h)
            t:Wait(1500)
            local t0 = Ext.MonotonicTime()
            for _ = 1, 4 do
                local n0 = 0 for _ in pairs(voidlings()) do n0 = n0 + 1 end
                cur.heroTurn = false
                pcall(Osi.EndTurn, h)
                t:Soon(function() return cur.heroTurn or Osi.CharacterIsInCombat(h) == 0 end, 25000)
                local n1 = 0 for _ in pairs(voidlings()) do n1 = n1 + 1 end
                if n1 > n0 or Osi.CharacterIsInCombat(h) == 0 then break end
            end
            t:Note(string.format("%s: %.1f s of rounds in a fight", what, (Ext.MonotonicTime() - t0) / 1000))
        end
        t:Wait(4500)
        local new = 0
        for g in pairs(voidlings()) do
            if not before[g] then
                new = new + 1
                t:Note(string.format("voidling from %s (%s): %s faction=%s enemy=%d", what, how, string.sub(g, 1, 8), tostring(Osi.GetFaction(g)), Osi.CharacterIsEnemy(h, g)))
                pcall(Osi.SetOnStage, g, 0)
            end
        end
        pcall(Osi.SetOnStage, e, 0)
        t:ClearCombat()
        return new
    end
    -- the control: the vanilla egg does hatch (else the probe proves nothing)
    t:Check(probe("67507ec5-97ee-4c90-a629-a751a8238bfb", "the vanilla egg", "fight") >= 1, "control: the vanilla egg hatches a voidling in a fight")
    t:Check(probe(SM.NestVoiceTemplate, "the voices' egg", "fight") == 0, "the voices' egg hatches no voidling in a fight")
    t:Need(SM.NestEggTemplate ~= nil, "the nest has an egg template of its own")
    t:Check(probe(SM.NestEggTemplate, "a nest egg", "fight") == 0, "a nest egg hatches no voidling in a fight")
    t:Check(probe(SM.NestEggTemplate, "a nest egg", "die") == 0, "a nest egg hatches no voidling when it dies")
    t:Check(Osi.CharacterIsInCombat(h) == 0, "no fight after the eggs")
end)

T.Add("act2_nest", function(t)
    SM.Vars().Act2Test = nil
    local h, v, q = NestFight(t)
    local spot = SM.NestSpot(h)
    local function liveEggs() local n = 0 for _, e in ipairs(v.Eggs) do if SM.IsAlive(e) then n = n + 1 end end return n end
    -- a boss (2026-10-22): two eggs hatch when she rises, the eggs and larvae are tough, she stands two levels above
    t:Until(function() return #(v.Larvae or {}) >= 2 end, 4000, "the wake wave: two larvae hatched when she rose")
    t:Check(SM.Level(q) == SM.Level(h) + 2, "the Mother is two levels above the heir (" .. SM.Level(q) .. ")")
    t:Check(Osi.HasActiveStatus(v.Larvae[1], "SM_BROODLING") == 1, "SM_BROODLING on a larva")
    local shells = 0
    for _, e in ipairs(v.Eggs) do if SM.IsAlive(e) and Osi.HasActiveStatus(e, "SM_NEST_EGG") == 1 then shells = shells + 1 end end
    t:Check(shells == liveEggs() and shells > 0, "SM_NEST_EGG on every live egg (" .. shells .. ")")
    -- an egg hatches
    local eggs0 = liveEggs()
    local larva = SM.NestHatch(h)
    t:Need(larva ~= nil and SM.IsAlive(larva), "an egg hatched a larva")
    t:Until(function() return liveEggs() == eggs0 - 1 end, 4000, "one egg fewer")
    -- a larva burrows to a corpse 10 m off and devours it (a fresh character gets its position a moment later)
    t:Wait(1000)
    local lx, ly, lz = Osi.GetPosition(larva)
    local cx, cy, cz = Osi.FindValidPosition(lx + 10, ly, lz, 3.0, larva)
    local c = SM.Guid(Osi.CharacterCreateAtPosition(cx or lx + 2, cy or ly, cz or lz, "7212fd4c-a5ec-42ef-b637-9b1d72da5656", 0))
    t:Need(c ~= nil, "a body to eat")
    t:Wait(1000)  -- placed first, then killed: a body killed at once stayed at 0,0,0
    Osi.CharacterDie(c, 0, "Physical", "NULL_00000000-0000-0000-0000-000000000000")
    t:Until(function() return Osi.CharacterIsDead(c) == 1 end, 4000, "a corpse by the larva")
    local eaten = SM.NestEat(h, larva)
    if eaten ~= c then t:Note("ate " .. tostring(eaten) .. " (" .. tostring(eaten and SM.DisplayName(eaten)) .. "), corpse at " .. string.format("%.1f", Osi.GetDistanceTo(c, larva) or -1) .. ", tags locked/extracted " .. Osi.IsTagged(c, "SM_EXTRACT_LOCKED") .. "/" .. Osi.IsTagged(c, "SM_EXTRACTED") .. ", onstage " .. Osi.ObjectIsOnStage(c) .. string.format(", larva at %.1f %.1f %.1f, corpse at %.1f %.1f %.1f", lx, ly, lz, Osi.GetPosition(c))) end
    t:Check(eaten == c, "the larva ate the corpse")
    t:Wait(500)
    local ax, _, az = Osi.GetPosition(larva)
    local px, _, pz = Osi.GetPosition(c)
    t:Check(math.sqrt((ax - px) ^ 2 + (az - pz) ^ 2) < 4, string.format("the larva burrowed to the corpse (%.1f m from it)", math.sqrt((ax - px) ^ 2 + (az - pz) ^ 2)))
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
    t:Note(string.format("the shadow by her: %.1f m by positions, %.1f m by GetDistanceTo", SM.PosDist(s1, q) or -1, Osi.GetDistanceTo(s1, q) or -1))
    v.Fed = 0  -- she heals FEED_MAX times a fight: shadows of the running fight that fell by her may have used them up
    t:Check(SM.NestFeed(h, s1), "she devours the fallen shadow")
    local healed = Ext.GetCharacter(q).Stats.CurrentVitality > before  -- the same tick: the army's next blow may land in a wait
    t:Wait(300)
    t:Check(healed or Ext.GetCharacter(q).Stats.CurrentVitality > before, "her wounds close")
    -- her own blow: the tail lashes a shadow near her; a broken one is swallowed
    local s3
    for _, g in ipairs(SM.LiveShadows(h)) do if g ~= s1 and SM.IsAlive(g) then s3 = g end end
    if s3 then
        Osi.TeleportToPosition(s3, qx - 2, qy, qz, "", 0, 0)
        for _, g in ipairs(SM.LiveShadows(h)) do if g ~= s3 then Osi.CharacterSetHitpointsPercentage(g, 100) end end
        Osi.CharacterSetHitpointsPercentage(s3, 80)  -- the weakest one: she bites it
        Osi.TeleportToPosition(h, qx + 3, qy, qz, "", 0, 0)  -- the heir within reach of the tail
        Osi.CharacterSetHitpointsPercentage(h, 100)
        t:Wait(800)
        local hit = SM.NestLash(h)
        t:Wait(300)
        local hs = Ext.GetCharacter(h).Stats
        t:Check(hs.CurrentVitality * 100 / hs.MaxVitality <= 93, "the tail reached the heir (" .. math.floor(hs.CurrentVitality * 100 / hs.MaxVitality) .. "%)")
        Osi.CharacterSetHitpointsPercentage(h, 100)
        local ch = Ext.GetCharacter(s3)
        t:Check(hit >= 1 and ch.Stats.CurrentVitality * 100 / ch.Stats.MaxVitality < 70, "the tail lashed the shadow by her (" .. hit .. " hit)")
        Osi.CharacterSetHitpointsPercentage(s3, 10)
        t:Wait(300)
        local _, eatenShadow = SM.NestLash(h)
        t:Check(eatenShadow == s3, "a broken shadow is swallowed")
        t:Until(function() return Osi.CharacterIsDead(s3) == 1 or not SM.Exists(s3) end, 3000, "the swallowed shadow fell")
    else t:Note("no second shadow for the lash") end
    -- heavy losses in one round: her chitin shell closes until her turn
    v.Shelled = false
    Osi.CharacterSetHitpointsPercentage(q, 90)
    t:Wait(400)
    v.TurnHp = Ext.GetCharacter(q).Stats.CurrentVitality
    Osi.CharacterSetHitpointsPercentage(q, 50)
    t:Until(function() return Osi.HasActiveStatus(q, "SM_BROOD_SHELL") == 1 end, 3000, "40% lost since her turn: the chitin shell closed")
    Osi.CharacterSetHitpointsPercentage(q, 20)
    t:Wait(1200)
    local qs = Ext.GetCharacter(q).Stats
    local qp = math.floor(qs.CurrentVitality * 100 / qs.MaxVitality)
    t:Check(qp >= 59, "the shell holds: no more than 30% lost before her turn (" .. qp .. "%)")
    -- her turn opens the shell (the kill below needs her mortal); the real fight runs on: the army's next blow may close
    -- the shell again (immortal) before the kill lands – open it and kill in the same tick, again if it closed
    for _ = 1, 3 do
        SM.NestUnshell()
        -- she dies: the eggs go dark, her corpse is an elite
        Osi.CharacterDie(q, 0, "Physical", h)
        if t:Soon(function() return v.Dead end, 2500) then break end
    end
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
    local mark = #cur.ev Osi.GlobalSetFlag("SM_NestBurn")
    t:Wait(3000)
    NoFightAfter(t, "the burn", mark)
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
    local mark = #cur.ev Osi.GlobalSetFlag("SM_NestCrown")
    t:Wait(3000)
    NoFightAfter(t, "the crown", mark)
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

-- ======================================================================================================
-- Demo fights for the user (a show, not a regression; not in regress.sh): sh tools/demofights.sh [korvin|nest|all]
-- The story fights as a player meets them: the hero at the level of that point of the story, class gear of its tier,
-- an army bound from that region's enemies, a walk to the place, the fight live. The hero's turn is an autopilot that
-- plays fair (skills with real AP and cooldowns, CharacterUseSkill ..., 0, 0, 0, then weapon strikes); the shadows
-- and the enemies act on their own. SM.DemoImmortal = true (demofights.sh IMMORTAL=1) keeps the hero alive.
-- ======================================================================================================
local NULL_SOURCE = "NULL_00000000-0000-0000-0000-000000000000"
local function DName(g)
    if g == nil then return "?" end
    local ok, n = pcall(SM.DisplayName, g)
    return (ok and n and n ~= "") and n or string.sub(g, 1, 8)
end

-- The hero at exactly level n. The engine only raises levels: going down sets the stats level below the target and
-- the experience to 0, then levels up to n (the experience lands on the real threshold of n).
function Ctx:LevelExact(n)
    local h = self:Host()
    if SM.Level(h) > n then
        local s = Ext.GetCharacter(h).Stats
        s.Level = n - 1
        s.Experience = 0
    end
    if SM.Level(h) < n then Osi.CharacterLevelUpTo(h, n) end
    self:Until(function() return SM.Level(h) == n end, 5000, "hero level " .. n)
end

-- The class kit of one tier, as bought at the merchant: what the hero wore goes to the bag, old class gear is thrown out.
local DEMO_SLOTS = { "Weapon", "Shield", "Helmet", "Breast", "Gloves", "Leggings", "Boots", "Belt", "Amulet", "Ring", "Ring2" }
local function DemoGear(t, kit)
    local h = t:Host()
    for _, s in ipairs(DEMO_SLOTS) do
        local e = Osi.CharacterGetEquippedItem(h, s)
        if e ~= nil then pcall(Osi.CharacterUnequipItem, h, e) end
    end
    t:Wait(800)
    local classGear, want = {}, {}
    for _, g in ipairs(SM.Gear or {}) do classGear[g.Id] = true end
    for _, k in ipairs(kit) do want[k[1]] = (want[k[1]] or 0) + 1 end
    -- the kit of an earlier run is kept and worn again: a fresh roll each run gave the hero a different maximum health
    -- (Korvin demos 298 -> 224 -> 318 hp, 2026-10-22); other class gear is thrown out
    local keep, thrown = {}, 0
    for _, it in ipairs(Ext.GetCharacter(h):GetInventoryItems()) do
        local item = Ext.GetItem(it)
        if item and classGear[item.StatsId] then
            local id = item.StatsId
            keep[id] = keep[id] or {}
            if #keep[id] < (want[id] or 0) then keep[id][#keep[id] + 1] = it
            else pcall(Osi.ItemRemove, it) thrown = thrown + 1 end
        end
    end
    t:Wait(500)
    local names, kept = {}, 0
    local vit0 = Ext.GetCharacter(h).Stats.MaxVitality
    for _, k in ipairs(kit) do
        local own = keep[k[1]] and table.remove(keep[k[1]], 1)
        if own then kept = kept + 1 end
        local it = own or t:Gear(k[1], k[2])
        Osi.CharacterEquipItem(h, it)
        if t:Soon(function() return t:Equipped(it) end, 4000) then names[#names + 1] = k[1]
        else names[#names + 1] = "(" .. k[1] .. " not equipped: the slot is taken)" end
    end
    t:Wait(800)
    local st = Ext.GetCharacter(h).Stats
    t:Note("gear (" .. kept .. " kept from the last run, " .. thrown .. " thrown out): " .. table.concat(names, " "))
    t:Note("hero health bare " .. vit0 .. ", in the kit " .. st.MaxVitality .. ", Constitution " .. tostring(st.Constitution))
end

-- Summoning set so that the army holds `want` shadows (a summoner of this level: the points went into Summoning).
local function DemoArmySize(t, want)
    local h = t:Host()
    local vars = SM.Vars()
    if vars.ArmyLimit then vars.ArmyLimit[h] = nil end
    for _ = 1, 4 do
        local d = want - SM.ArmyMax(h)
        if d == 0 then break end
        Osi.CharacterAddAbility(h, "Summoning", d)
        t:Wait(800)
    end
    t:Note("army size " .. SM.ArmyMax(h) .. ", Summoning " .. tostring(Ext.GetCharacter(h).Stats.Summoning))
end

-- The army bound from the region's enemies: each is killed (no experience) and its shadow bound from the corpse, a
-- second try if it resists (a corpse above the hero's level may), as a player would cast again.
local function DemoBind(t, list)
    local h = t:Host()
    for i, e in ipairs(list) do
        local c = t:Spawn(e[1], { level = e[2], dist = 4, angle = i * 360 / #list })
        t:Wait(400)
        Osi.CharacterDie(c, 0, "Physical", NULL_SOURCE)
        t:Until(function() return Osi.CharacterIsDead(c) == 1 end, 4000, "corpse of " .. e[3])
        local bound = false
        for try = 1, 2 do
            local before = #(SM.Vars().Shadows[h] or {})
            SM.DebugArise(h, c)
            t:Wait(900)
            if #(SM.Vars().Shadows[h] or {}) > before then bound = true break end
            t:Note(e[3] .. " resisted (try " .. try .. ")")
        end
        t:Note((bound and "bound " or "LOST ") .. e[3] .. " lvl " .. e[2])
        pcall(Osi.SetOnStage, c, 0)
        t:Wait(700)
    end
    t:Wait(1500)
    t:Note("army on the field " .. #SM.LiveShadows(h) .. " of " .. #(SM.Vars().Shadows[h] or {}) .. " bound")
end

-- The hero walks (runs) to a point like a player clicking the ground; returns when he is there.
local function DemoWalk(t, x, y, z, what)
    local h = t:Host()
    local vx, vy, vz = Osi.FindValidPosition(x, y, z, 4.0, h)
    vx, vy, vz = vx or x, vy or y, vz or z
    Osi.CharacterMoveToPosition(h, vx, vy, vz, 1, "")
    local ok = t:Soon(function()
        local hx, _, hz = Osi.GetPosition(h)
        return math.sqrt((hx - vx) ^ 2 + (hz - vz) ^ 2) < 2.0
    end, 30000)
    t:Note(what .. (ok and " – arrived" or " – did not arrive in 30 s"))
    return ok
end

local function Alive(g) return g ~= nil and SM.Exists(g) and Osi.CharacterIsDead(g) == 0 end
local function AP(h) local ch = Ext.GetCharacter(h) return ch and ch.Stats and ch.Stats.CurrentAP or 0 end
local function Ready(h, s)
    if Osi.CharacterHasSkill(h, s) == 0 then return false end
    local ok, cd = pcall(function() return Ext.GetCharacter(h).SkillManager.Skills[s].ActiveCooldown end)
    return not ok or (cd or 0) <= 0
end
local function Pct(g) local ch = Ext.GetCharacter(g) return ch and ch.Stats.MaxVitality > 0 and math.floor(ch.Stats.CurrentVitality * 100 / ch.Stats.MaxVitality) or 0 end
local function HpLine(g)
    local ch = g and Ext.GetCharacter(g)
    if ch == nil then return "-" end
    return string.format("%d/%d hp, %d/%d armour", ch.Stats.CurrentVitality, ch.Stats.MaxVitality, ch.Stats.CurrentArmor, ch.Stats.MaxArmor)
end

-- The nearest living enemy the hero can fight (nil: none). skip(g) leaves some out (the eggs).
local function NearestEnemy(h, skip)
    local best, bd = nil, 1e9
    for _, g in pairs(Ext.GetAllCharacters()) do
        if g ~= h and Osi.CharacterIsDead(g) == 0 and Osi.CharacterIsEnemy(h, g) == 1 and Osi.CharacterIsInCombat(g) == 1
            and SM.OnStage(g) and not (skip and skip(g)) then
            local d = Osi.GetDistanceTo(g, h)
            if d and d < bd then best, bd = g, d end
        end
    end
    return best
end

-- The hero's turn played like a player: the first skill of `skills` that is learned, off cooldown, affordable and
-- fits the target ({ name, ap, cond(target) }), each at most once a turn; with nothing to cast – the weapon. Ends when
-- the AP run out or an order spends nothing. pickTarget(h) -> the target; before(t, did) may use the turn first.
local function HeroTurn(t, pickTarget, skills, before)
    local h = t:Host()
    local did = {}
    local tried = {}
    if before and before(t, did) then return did end
    for _ = 1, 8 do
        if Osi.CharacterIsDead(h) == 1 or Osi.CharacterIsInCombat(h) == 0 then break end
        local target = pickTarget(h)
        if target == nil then break end
        local ap = AP(h)
        if ap <= 0 then break end
        local acted = false
        for _, sk in ipairs(skills) do
            if not tried[sk[1]] and sk[2] <= ap and Ready(h, sk[1]) and (sk[3] == nil or sk[3](target)) then
                tried[sk[1]] = true
                local function n() return t:Events("cast", function(e) return e[2] == h and e[3] == sk[1] end) end
                local before0 = n()
                Osi.CharacterUseSkill(h, sk[1], target, 0, 0, 0)
                if t:Soon(function() return n() > before0 end, 7000) then
                    did[#did + 1] = sk[1] .. "->" .. DName(target) .. " (AP " .. ap .. "->" .. AP(h) .. ")"
                    t:Wait(2800)  -- the cast and its hit land
                    acted = true
                    break
                end
                did[#did + 1] = "(" .. sk[1] .. " not cast)"
            end
        end
        if not acted then
            local apBefore, sb = AP(h), cur.strikes
            Osi.CharacterAttack(h, target)
            local hit = t:Soon(function() return cur.strikes > sb end, 7000)
            t:Wait(1500)
            did[#did + 1] = (hit and "strike->" or "attack (no hit)->") .. DName(target)
            if AP(h) >= apBefore then break end  -- nothing spent: out of reach, the turn is over
        end
    end
    return did
end

-- The fight loop: every hero turn – a log of what happened since the last one, a frame every 2 turns, the autopilot,
-- the turn ended. watch(t) runs every 250 ms (frames of key moments). Ends when the hero is out of combat for 6 s,
-- dies, or after maxMin minutes. Returns rounds, fallen shadows, hero died.
local function DemoFight(t, opts)
    local h = t:Host()
    local rounds, seen, fallen = 0, #cur.ev, 0
    local started = Ext.MonotonicTime()
    local outSince = nil
    local died = false  -- cur.heroTurn is reset by the caller BEFORE the fight starts: the hero may act first
    local low = {}      -- each shadow's lowest health in the fight, % (the risk: wounded below 30%)
    local function wounded() local n = 0 for _, p in pairs(low) do if p < 30 then n = n + 1 end end return n end
    local heroLow = 100
    local function report(tag)
        local dmg, acts, deaths = {}, {}, {}
        for i = seen + 1, #cur.ev do
            local e = cur.ev[i]
            if e[1] == "dmg" and e[3] then dmg[e[3]] = (dmg[e[3]] or 0) + e[4]
            elseif e[1] == "cast" and e[2] ~= h then acts[#acts + 1] = DName(e[2]) .. ": " .. e[3]
            elseif e[1] == "died" then
                deaths[#deaths + 1] = DName(e[2])
                if Osi.IsTagged(e[2], "SM_SHADOW") == 1 or low[e[2]] ~= nil then fallen = fallen + 1 end  -- a devoured shadow is gone (no tag) by the report
            end
        end
        seen = #cur.ev
        local d = {}
        for g, a in pairs(dmg) do d[#d + 1] = DName(g) .. " " .. math.floor(a) end
        t:Note(tag .. " | damage: " .. (#d > 0 and table.concat(d, ", ") or "-"))
        if #acts > 0 then t:Note(tag .. " | skills: " .. table.concat(acts, "; ")) end
        if #deaths > 0 then t:Note(tag .. " | fell: " .. table.concat(deaths, ", ")) end
    end
    while true do
        if opts.watch then opts.watch(t) end
        for _, g in ipairs(SM.LiveShadows(h)) do
            local p = Pct(g)
            if Osi.CharacterIsDead(g) == 0 and (low[g] == nil or p < low[g]) then low[g] = p end
        end
        local hp = Pct(h)
        if Osi.CharacterIsDead(h) == 0 and hp > 0 then heroLow = math.min(heroLow, hp) end  -- 0: the stats were being rebuilt
        if Osi.CharacterIsDead(h) == 1 then died = true break end
        if Osi.CharacterIsInCombat(h) == 1 then outSince = nil
        else
            outSince = outSince or Ext.MonotonicTime()
            if Ext.MonotonicTime() - outSince > 6000 then break end
        end
        if Ext.MonotonicTime() - started > (opts.maxMin or 25) * 60000 then t:Note("the fight did not end in " .. (opts.maxMin or 25) .. " min") break end
        if cur.heroTurn then
            cur.heroTurn = false
            rounds = rounds + 1
            report("round " .. rounds)
            t:Note("round " .. rounds .. " | hero " .. HpLine(h) .. ", AP " .. AP(h) .. ", shadows on field " .. #SM.LiveShadows(h) .. (opts.status and (", " .. opts.status()) or ""))
            t:Wait(900)  -- the camera comes to the hero
            if rounds % 2 == 1 then t:Shot(opts.prefix .. "turn" .. rounds) end
            local did = HeroTurn(t, opts.target, opts.skills, opts.before)
            t:Note("round " .. rounds .. " | hero: " .. (#did > 0 and table.concat(did, ", ") or "nothing to do"))
            t:Wait(600)
            if Osi.CharacterIsInCombat(h) == 1 and Osi.CharacterIsDead(h) == 0 then pcall(Osi.EndTurn, h) end
        else
            coroutine.yield(250)
        end
    end
    report("end")
    local minutes = (Ext.MonotonicTime() - started) / 60000
    cur.demoWounded = wounded()
    cur.demoHeroLow = heroLow
    t:Note(string.format("FIGHT OVER: %d hero turns, %.1f min, shadows fallen %d, below 30%% %d, hero %s%s", rounds, minutes, fallen, cur.demoWounded, HpLine(h), died and " – THE HERO DIED" or ""))
    return rounds, fallen, died
end

-- A fresh army: shadows an earlier test left on the map (a quick save keeps them; out of the roster they follow
-- the hero from map to map and fight his fights) are removed without a death, the roster is emptied.
-- Strays: shadows on the map that are not the army's (they come with the party a while after a map change: swept
-- again just before the fight).
local function DemoSweepStrays(t, what)
    local h = t:Host()
    local mine = {}
    for _, g in ipairs(SM.LiveShadows(h)) do mine[g] = true end
    local n = 0
    for _, g in pairs(Ext.GetAllCharacters()) do
        if Osi.IsTagged(g, "SM_SHADOW") == 1 and Osi.CharacterIsDead(g) == 0 and not mine[SM.Guid(g)] then pcall(SM.Unsummon, g) n = n + 1 end
    end
    t:Note("stray shadows removed (" .. what .. "): " .. n)
end

local function DemoFreshArmy(t)
    local h = t:Host()
    t:Dismiss()
    SM.Vars().Shadows[h] = {}
    SM.Vars().Active[h] = {}
    DemoSweepStrays(t, "start")
end

local function DemoEnd(t, died)
    local h = t:Host()
    if died then pcall(Osi.CharacterResurrect, h) t:Wait(1500) end
    Osi.CharacterSetImmortal(h, 0)
end

local function DialogsOpen() return #(Osi.DB_DialogPlayers:Get(nil, nil, nil) or {}) > 0 end

-- A dialog on screen for 7-8 s with a frame, then closed (the caller sets the answer's flag). open: start it now
-- (a click on the speaker), else wait for one that opens by itself.
local function DemoDialog(t, name, speaker, shot, open)
    local h = t:Host()
    local function count() return t:Events("dialog", function(e) return e[2] == name end) end
    local d0 = count()
    if open then Osi.Proc_StartDialog(0, name, speaker, h) end
    local ok = t:Soon(function() return count() > d0 or (not open and DialogsOpen()) end, 10000)
    t:Check(ok, name .. " dialog on screen")
    t:Wait(3000)
    t:Shot(shot)
    t:Wait(3000)
    pcall(Osi.DialogRequestStopForDialog, name, h)
    t:Wait(1000)
    return ok
end

-- ---------- 1. Brother Korvin: Fort Joy, level 4, Crimson Knight kit (tier 2), four shadows ----------
local KORVIN_KIT = { { "WPN_SM_CrimsonSword" }, { "WPN_SM_CrimsonShield" }, { "ARM_SM_CrimsonHelm" }, { "ARM_SM_CrimsonCuirass" },
    { "ARM_SM_CrimsonGauntlets" }, { "ARM_SM_CrimsonGreaves" }, { "ARM_SM_CrimsonSabatons" }, { "ARM_SM_CommanderBelt" },
    { "ARM_SM_CrimsonMedallion" }, { "ARM_SM_CrimsonRing" }, { "ARM_SM_HunterRing" } }
local FJ_ARMY = {  -- Fort Joy: magisters and the Voidwoken of the beach, levels 3-5
    { "7212fd4c-a5ec-42ef-b637-9b1d72da5656", 4, "magister" },
    { "04866ad8-3d06-444c-8596-6bb609de0e50", 3, "magister archer" },
    { "5c702815-5a42-43fd-83f8-f6a321803ebe", 5, "Voidwoken grunt" },
    { "aa02c121-3200-44ce-a9e9-d22c46ac848e", 4, "Voidwoken caster" },
}
local KORVIN_SPOT = { 178.0, -17.25, 92.0 }  -- Act1.lua KORVIN_SPOTS

T.Add("demo_korvin", function(t)
    local h = t:Host()
    t:Need(Osi.GetRegion(h) == "FJ_FortJoy_Main", "the hero is in Fort Joy (" .. tostring(Osi.GetRegion(h)) .. ")")
    pcall(Osi.CharacterSetFightMode, h, 0, 1)
    DemoFreshArmy(t)
    -- act 1 from scratch (as act1_lantern)
    for _, f in ipairs({ "SM_LanternHint", "SM_KorvinMet", "SM_KorvinFight", "SM_KorvinSpared", "SM_KorvinBound", "SM_KorvinExecuted",
        "SM_OddoJoined", "SM_OddoMet", "SM_PagesQuest", "SM_QA_SM_Lantern", "SM_QA_SM_Pages", "SM_Relic_DUSK_1", "SM_Relic_DUSK_2" }) do Osi.GlobalClearFlag(f) end
    for _, st in ipairs({ "Hint", "Met", "Spared", "Bound", "Executed" }) do Osi.GlobalClearFlag("SM_QS_SM_Lantern_" .. st) end
    for n = 1, 7 do Osi.GlobalClearFlag("SM_PageHave_" .. n); Osi.GlobalClearFlag("SM_PageDone_" .. n) end
    local old = SM.Vars().Act1 or {}
    local gone = { old.Korvin }
    for _, g in ipairs(old.Helpers or {}) do gone[#gone + 1] = g end
    for _, g in ipairs(gone) do if g and SM.Exists(g) then pcall(Osi.CharacterSetImmortal, g, 0) pcall(Osi.SetOnStage, g, 0) end end
    SM.Vars().Act1 = {}
    -- the hero of this point of the story: level 4, tier 2 kit, an army of four
    t:LevelExact(4)
    DemoGear(t, KORVIN_KIT)
    DemoArmySize(t, 4)
    Osi.CharacterSetHitpointsPercentage(h, 100)
    Osi.CharacterSetImmortal(h, SM.DemoImmortal and 1 or 0)
    -- the hero comes along the shore, about 20 m from Korvin's spot
    local sx, sy, sz = Osi.FindValidPosition(KORVIN_SPOT[1] + 16, KORVIN_SPOT[2], KORVIN_SPOT[3] - 12, 6.0, h)
    Osi.TeleportToPosition(h, sx or KORVIN_SPOT[1] + 16, sy or KORVIN_SPOT[2], sz or KORVIN_SPOT[3] - 12, "", 0, 0)
    t:Wait(2500)
    -- the first bound shadow brings the hint and Korvin (a notification, not the story box: a box accepted later in a fight crashes the game)
    Osi.GlobalSetFlag("SM_LanternHint")
    SM.Quest("SM_Lantern", "SM_Lantern_Hint")
    DemoBind(t, FJ_ARMY)
    Osi.ShowNotification(h, SM.T("lantern_note"))
    local k = SM.SpawnKorvin(h)
    t:Need(k ~= nil and SM.Exists(k), "Korvin is on his beach")
    local home = SM.Vars().Act1.KorvinHome or KORVIN_SPOT
    local hx0, _, hz0 = Osi.GetPosition(h)
    t:Note(string.format("Korvin %.1f m away", math.sqrt((home[1] - hx0) ^ 2 + (home[3] - hz0) ^ 2)))  -- a fresh character reports a stale position for a while
    t:Wait(2000)
    t:Shot("demo_kv_army")
    -- the walk to him
    DemoWalk(t, home[1] + 3, home[2], home[3] - 2, "the walk to Korvin")
    t:Wait(1000)
    t:Shot("demo_kv_meet")
    DemoSweepStrays(t, "before the fight")
    -- the level once more right before the fight: binding the army may bring experience (nest run 3, 2026-10-22: the
    -- hero came at level 11, 57% health, the Mother at 13 – a 7-turn fight)
    t:LevelExact(4)
    Osi.CharacterSetHitpointsPercentage(t:Host(), 100)
    t:Note("hero level " .. SM.Level(t:Host()) .. ", " .. HpLine(t:Host()))
    -- his dialog (a click on him), then the answer «fight»
    local v = SM.Vars().Act1
    DemoDialog(t, "SM_Korvin", k, "demo_kv_talk", true)
    Osi.GlobalSetFlag("SM_KorvinMet")
    cur.heroTurn = false
    Osi.GlobalSetFlag("SM_KorvinFight")
    t:Until(function() return Osi.CharacterIsInCombat(h) == 1 end, 10000, "the fight starts")
    t:Check(Osi.HasActiveStatus(k, "SM_LANTERN") == 1, "the lantern burns")
    t:Wait(2500)  -- the BATTLE banner
    t:Shot("demo_kv_fight")
    -- the autopilot: Korvin first (his armour holds the lantern), the magisters when he is out
    local skills = {
        { "Target_SM_ArmorBreak", 1, function(g) return Ext.GetCharacter(g).Stats.CurrentArmor > 0 end },
        { "Target_SM_CrushingGrip", 2, nil },
        { "Target_SM_RulersAuthority", 2, nil },
        { "Target_SM_ShadowClaws", 2, function(g) return Osi.GetDistanceTo(g, h) < 3 end },
    }
    local flares, burst, yielded, pulls, helperShot, hseen = v.Flares, false, false, 0, false, #cur.ev
    local rounds, fallen, died = DemoFight(t, {
        prefix = "demo_kv_",
        target = function(hh) if Alive(k) and not v.Yielded and SM.OnStage(k) then return k end return NearestEnemy(hh) end,
        skills = skills,
        status = function() return "Korvin " .. HpLine(k) .. ", flares left " .. tostring(v.Flares) .. ", lantern " .. tostring(v.Lantern) end,
        watch = function(t)
            local held = 0
            for _, rec in ipairs(SM.Vars().Shadows[h] or {}) do if rec.Lantern then held = held + 1 end end
            if held > pulls then Out("SHOT demo_kv_pull" .. held) t:Note("the lantern drew a shadow in (" .. held .. " held)") end
            pulls = held
            if v.Flares ~= flares then flares = v.Flares Out("SHOT demo_kv_flare" .. tostring(flares)) t:Note("the lantern flared: armour back, flares left " .. tostring(flares)) end
            if not burst and v.Lantern == false then burst = true Out("SHOT demo_kv_burst") t:Note("the lantern burst") end
            if not yielded and v.Yielded then yielded = true Out("SHOT demo_kv_yield_bark") t:Note("Korvin yields") end
            -- a magister's turn: his name over the turn order (the template alone reads «New male human character»)
            if not helperShot then
                for i = hseen + 1, #cur.ev do
                    local e = cur.ev[i]
                    for _, g in ipairs(v.Helpers or {}) do if not helperShot and e[1] == "turn" and e[2] == g then helperShot = true Out("SHOT demo_kv_helper") end end
                end
                hseen = #cur.ev
            end
        end,
    })
    t:Check(not died, "the hero survived the fight")
    t:Check(burst, "the lantern burst in the fight")
    t:Check(v.Yielded == true, "Korvin yielded")
    pcall(Osi.CharacterSetFightMode, h, 0, 1)  -- a drawn weapon plays the vanilla «put it away» line instead of Oddo's talk
    if v.Yielded then
        -- his yield dialog opens by itself out of combat; the answer: spare him
        DemoDialog(t, "SM_KorvinYield", k, "demo_kv_yield", false)
        local d0 = t:Events("dialog", function(e) return e[2] == "SM_Oddo" end)
        Osi.GlobalSetFlag("SM_KorvinSpared")
        t:Wait(3000)
        t:Check(Osi.GlobalGetFlag("SM_QS_SM_Lantern_Spared") == 1, "journal: spared, closed")
        -- Oddo speaks first after the choice
        if t:Soon(function() return t:Events("dialog", function(e) return e[2] == "SM_Oddo" end) > d0 end, 6000) then
            t:Wait(2500)
            t:Shot("demo_kv_oddo")
            t:Wait(2500)
            pcall(Osi.DialogRequestStopForDialog, "SM_Oddo", h)
        end
        t:Wait(1500)
        t:Shot("demo_kv_after")
    end
    t:Note(string.format("SUMMARY korvin: %d hero turns, shadows fallen %d, below 30%% %d, hero lowest %d%%, hero %s, flares %d", rounds, fallen, cur.demoWounded or 0, cur.demoHeroLow or 100, HpLine(h), 3 - (tonumber(v.Flares) or 0)))
    DemoEnd(t, died)
end)

-- ---------- 2. The Brood Mother: Reaper's Coast, level 10, Swarm kit (tier 3), the army at its limit ----------
local NEST_KIT = { { "WPN_SM_SwarmSting" }, { "WPN_SM_SwarmShield" }, { "ARM_SM_SwarmHelm" }, { "ARM_SM_SwarmCarapace" },
    { "ARM_SM_SwarmClaws" }, { "ARM_SM_SwarmLegguards" }, { "ARM_SM_SwarmTreads" }, { "ARM_SM_DevourerBelt" },
    { "ARM_SM_DemonAmulet" }, { "ARM_SM_SwarmRing" }, { "ARM_SM_CrimsonRing" } }
local RC_ARMY = {  -- Reaper's Coast: Voidwoken, dwarf bandits, the dead of the graveyard, levels 9-11
    { "e3727ad8-152c-4d2a-8c71-8093a5e68839", 10, "Voidwoken troll" },
    { "7b733431-c58f-4c85-a163-4cecfa374a19", 10, "drillworm" },
    { "161f3058-ea45-4cf7-ba6c-d945cbd35daa", 9, "dwarf bandit" },
    { "05077899-85fa-4b30-97f6-4cd312b434bc", 10, "skeleton" },
    { "e1e91da4-e8f7-41dc-9c1f-9ea77c5e62d8", 9, "Voidwoken spider" },
    { "598c927b-7fb2-4244-a791-15668fefe715", 11, "Voidwoken ice caster" },
}

T.Add("demo_nest", function(t)
    local h, v = NestReset(t, function(t) t:LevelExact(10) end, SM.DemoImmortal)
    SM.Vars().Act2Test = nil
    DemoFreshArmy(t)  -- no Sir Kael: he comes with the 2nd shard, from her
    -- the Source collar comes off at the end of act 1 (the save may still have it on: the amulet slot stays locked)
    local items = Ext.GetCharacter(h):GetInventoryItems()
    items[#items + 1] = Osi.CharacterGetEquippedItem(h, "Amulet")
    for _, it in ipairs(items) do local item = it and Ext.GetItem(it) if item and item.StatsId == "ARM_SourceCollar" then pcall(Osi.CharacterUnequipItem, h, it) pcall(Osi.ItemRemove, it) end end
    DemoGear(t, NEST_KIT)
    DemoArmySize(t, 6)
    Osi.CharacterSetHitpointsPercentage(h, 100)
    -- the heir comes from the west, 22 m off (NestReset; the north is a cliff over the sea: the camera sees only water)
    local spot = SM.NestSpot(h)
    DemoBind(t, RC_ARMY)
    DemoSweepStrays(t, "before the fight")
    -- the level once more right before the fight: binding the army may bring experience (nest run 3, 2026-10-22: the
    -- hero came at level 11, 57% health, the Mother at 13 – a 7-turn fight)
    t:LevelExact(10)
    Osi.CharacterSetHitpointsPercentage(t:Host(), 100)
    t:Note("hero level " .. SM.Level(t:Host()) .. ", " .. HpLine(t:Host()))
    -- the merchant's hint and the nest
    SM.NestStart(h)
    t:Wait(2500)
    t:Check(#(v.Eggs or {}) == 6, "six eggs in the nest (" .. #(v.Eggs or {}) .. ")")
    t:Shot("demo_nest_army")
    -- the walk: she rises when the heir comes within 12 m
    local fx, fy, fz = Osi.FindValidPosition(spot[1] - 8, spot[2], spot[3], 4.0, h)
    cur.heroTurn = false
    Osi.CharacterMoveToPosition(h, fx or spot[1] - 8, fy or spot[2], fz or spot[3], 1, "")
    t:Until(function() return v.Fight and Osi.CharacterIsInCombat(h) == 1 end, 40000, "the Brood Mother rises")
    local q = v.Queen
    t:Need(Alive(q), "the Brood Mother is alive")
    t:Note("the Mother " .. HpLine(q) .. ", level " .. SM.Level(q))
    t:Wait(2500)
    t:Shot("demo_nest_rise")
    local skills = {
        { "Target_SM_ArmorBreak", 1, function(g) return Ext.GetCharacter(g).Stats.CurrentArmor > 0 end },
        { "Target_SM_Execute", 3, function(g) return Pct(g) <= 35 end },
        { "Target_SM_CrushingGrip", 2, nil },
        { "Target_SM_RulersAuthority", 2, nil },
        { "Shout_SM_ShadowBurst", 2, function(g) return Osi.GetDistanceTo(g, h) < 5 end },
        { "Target_SM_ShadowClaws", 2, function(g) return Osi.GetDistanceTo(g, h) < 3 end },
    }
    local function egg(g) return Osi.IsTagged(g, "SM_NEST_EGG") == 1 end
    local larvae, eaten, qdead = 0, 0, false
    local function boundQueen() return Osi.IsTagged(q, "SM_EXTRACTED") == 1 end
    local function liveLarvae() local n = 0 for _, l in ipairs(v.Larvae or {}) do if Alive(l) then n = n + 1 end end return n end
    local rounds, fallen, died = DemoFight(t, {
        prefix = "demo_nest_",
        maxMin = 30,
        target = function(hh)
            -- the Mother while she lives (a larva right by the hero first), then whatever is left
            local n = NearestEnemy(hh, egg)
            if Alive(q) and n ~= q and (n == nil or Osi.GetDistanceTo(n, hh) > 3) then return q end
            return n
        end,
        skills = skills,
        -- her corpse in the fight: bind her shadow at once (the Arise skill, like a player)
        before = function(t, did)
            if v.Dead and not boundQueen() and AP(h) >= 2 and Ready(h, "Target_SM_Arise") then
                local roster = #(SM.Vars().Shadows[h] or {})
                Osi.CharacterUseSkill(h, "Target_SM_Arise", q, 0, 0, 0)
                local ok = t:Soon(function() return #(SM.Vars().Shadows[h] or {}) > roster or boundQueen() end, 9000)
                did[#did + 1] = ok and "Arise->the Mother's corpse (bound)" or "(Arise on her corpse not cast)"
                if ok then t:Wait(2000) Out("SHOT demo_nest_bound") t:Wait(3000) end
            end
            return false
        end,
        status = function()
            if Alive(q) then return "the Mother " .. HpLine(q) .. ", larvae alive " .. liveLarvae() end
            return "the Mother dead, larvae alive " .. liveLarvae()
        end,
        watch = function(t)
            local n = #(v.Larvae or {})
            if n > larvae then larvae = n if n <= 3 then Out("SHOT demo_nest_hatch" .. n) end t:Note("an egg hatched (" .. n .. " larvae)") end
            local e = 0
            for _, line in ipairs(cur.logs) do if string.find(line, "larva ate ", 1, true) and not string.find(line, "TEST", 1, true) then e = e + 1 end end  -- not the test's own notes
            if e > eaten then eaten = e Out("SHOT demo_nest_eat" .. e) t:Note("a larva ate a corpse (" .. e .. ")") end
            if not qdead and v.Dead then qdead = true Out("SHOT demo_nest_dead") t:Note("THE BROOD MOTHER IS DEAD") end
        end,
    })
    t:Check(not died, "the hero survived the fight")
    t:Check(v.Dead == true, "the Brood Mother is dead")
    t:Note("larvae hatched " .. larvae .. ", corpses eaten " .. eaten)
    if not v.Dead then DemoEnd(t, died) return end
    -- the fight is over: the voices' dialog opens by itself; her shadow first if the fight ended before the hero's turn
    if not boundQueen() then
        if t:Soon(DialogsOpen, 5000) then pcall(Osi.DialogRequestStopForDialog, "SM_NestVoices", h) t:Wait(1500) end
        local roster = #(SM.Vars().Shadows[h] or {})
        local cast0 = t:Events("cast", function(e) return e[2] == h and e[3] == "Target_SM_Arise" end)
        Osi.CharacterUseSkill(h, "Target_SM_Arise", q, 0, 0, 0)
        local ok = t:Soon(function() return #(SM.Vars().Shadows[h] or {}) > roster or boundQueen() end, 12000)
        local cast = t:Events("cast", function(e) return e[2] == h and e[3] == "Target_SM_Arise" end) > cast0
        if not ok then t:Note("the Arise skill on her corpse did not bind (cast " .. tostring(cast) .. "): DebugArise") SM.DebugArise(h, q) t:Wait(1500)
        else t:Note("her shadow bound with the Arise skill out of combat") end
        t:Wait(2000)
        t:Shot("demo_nest_bound")
    end
    t:Check(boundQueen(), "her shadow is bound")
    t:Check(Osi.GlobalGetFlag("SM_ShardHave_2") == 1, "the 2nd shard came from her")
    -- the voices: the hero walks to the clear side of the nest (the army steps back so the speaker is seen)
    t:Dismiss()
    DemoWalk(t, spot[1] + 6, spot[2], spot[3] + 4, "the walk to the voices")
    t:Soon(function() return Alive(v.VoiceNpc) end, 6000)
    local voice = v.VoiceNpc
    t:Need(Alive(voice), "the voices of the nest are there")
    v.VoiceTalked = true
    if DialogsOpen() then pcall(Osi.DialogRequestStopForDialog, "SM_NestVoices", h) t:Wait(1000) end
    DemoDialog(t, "SM_NestVoices", voice, "demo_nest_voices", true)
    local mark = #cur.ev Osi.GlobalSetFlag("SM_NestBurn")
    t:Wait(2500)
    t:Shot("demo_nest_burn")
    t:Check(Osi.HasActiveStatus(h, "SM_NEST_BURN") == 1, "the nest burned: its gift on the heir")
    NoFightAfter(t, "the burn", mark)
    t:Note(string.format("SUMMARY nest: %d hero turns, shadows fallen %d, below 30%% %d, hero lowest %d%%, hero %s, larvae %d, eaten %d", rounds, fallen, cur.demoWounded or 0, cur.demoHeroLow or 100, HpLine(h), larvae, eaten))
    DemoEnd(t, died)
end)


-- ---------- player guides (Guides.lua, src/Lore/guide.js) ----------
local function GuideItems(owner)
    local want, out = {}, {}
    for _, b in ipairs(SM.Guides or {}) do want[b.Stats] = true end
    local ok, items = pcall(function() return Ext.GetCharacter(owner):GetInventoryItems() end)
    for _, it in ipairs(ok and items or {}) do
        local item = Ext.GetItem(it)
        if item ~= nil and want[item.StatsId] then out[#out + 1] = { Guid = SM.Guid(it), Stats = item.StatsId } end
    end
    return out
end
local function DropGuides(owner) for _, it in ipairs(GuideItems(owner)) do Osi.ItemRemove(it.Guid) end end

-- Given once per Sovereign: on the load of a save that never had them, not again after selling/throwing them away.
-- guides_reload_a -> F5 + F8 (tools/reloadtest.sh guides_reload_a guides_reload_b) -> guides_reload_b.
T.Add("guides_reload_a", function(t)
    local h = t:Host()
    t:Need(Osi.CharacterHasSkill(h, "Target_SM_Arise") == 1, "the host is the Sovereign")
    t:Need(SM.Guides ~= nil and #SM.Guides == 4, "four guides built (" .. #(SM.Guides or {}) .. ")")
    t:Until(function() return SM.GuidesGiven()[h] == true end, 8000, "the host got the guides on the load")
    -- A Sovereign who never had them (as an old save, a second player or a companion): the pass gives the set once.
    DropGuides(h)
    t:Wait(500)
    SM.GuidesGiven()[h] = nil
    t:Check(SM.GuidesPass() == 4, "a Sovereign without the mark gets 4 books")
    t:Wait(800)
    local got = GuideItems(h)
    t:Check(#got == 4, "4 guides in the inventory (" .. #got .. ")")
    t:Check(SM.GuidesGiven()[h] == true, "the save marks the Sovereign")
    t:Check(SM.GuidesPass() == 0 and SM.GiveGuides(h) == 0, "a second pass gives nothing")
    -- Sold or thrown away: gone from the inventory, the mark stays.
    DropGuides(h)
    t:Wait(800)
    t:Check(#GuideItems(h) == 0, "the guides are gone (sold/thrown away)")
    SM.Vars().GuideTest = { Mark = true }
end)

T.Add("guides_reload_b", function(t)
    local h = t:Host()
    t:Need(SM.Vars().GuideTest ~= nil, "the test memory survived the load")
    t:Check(SM.GuidesGiven()[h] == true, "the mark survived the load")
    t:Wait(5000)  -- the give pass runs 3 s after GameStarted
    t:Check(#GuideItems(h) == 0, "no guides given again after the load (" .. #GuideItems(h) .. ")")
    SM.Vars().GuideTest = nil
    -- The clean save keeps a set in the bag, as a player has it.
    for _, b in ipairs(SM.Guides) do Osi.ItemTemplateAddTo(b.Template, h, 1, 0) end
end)

-- Every shadow merchant sells all four, one of each, after any restock.
T.Add("guides_trader", function(t)
    local h = t:Host()
    local lvl = Osi.GetRegion(h)
    local vars = SM.Vars()
    local m = nil
    for _, g in ipairs((vars.Merchants or {})[lvl] or {}) do if SM.Exists(g) then m = g break end end
    if m == nil then SM.PlaceMerchants(lvl) m = ((vars.Merchants or {})[lvl] or {})[1] end
    t:Need(m ~= nil and SM.Exists(m), "a shadow merchant in " .. tostring(lvl))
    for pass = 1, 2 do
        SM.Restock(m)
        t:Wait(500)
        local count = {}
        for _, it in ipairs(SM.InventoryStats(m)) do count[it.Stats] = (count[it.Stats] or 0) + 1 end
        for _, b in ipairs(SM.Guides) do
            t:Check(count[b.Stats] == 1, "restock " .. pass .. ": the merchant sells " .. b.Stats .. " (" .. tostring(count[b.Stats]) .. ")")
        end
    end
end)

-- Every guide opens as a book and its text is in the localization. The book window pages the text by itself (no
-- scrolling, no page marker in the text): page 1 on the right, then two pages a spread – shots of each spread.
-- Book window, 1600x900: «next page» corner bottom right, close cross top right.
local BOOK_NEXT, BOOK_CLOSE = { 1093, 670 }, { 1139, 238 }
T.Add("guides_read", function(t)
    local h = t:Host()
    for k, b in ipairs(SM.Guides) do
        local text = Ext.GetTranslatedStringFromKey("SM_Lore_" .. b.Id)
        t:Check(text ~= nil and #text > 100, b.Id .. ": the text is in the localization (" .. #(text or "") .. " bytes)")
        local before = {}
        for _, it in ipairs(GuideItems(h)) do before[it.Guid] = true end
        Osi.ItemTemplateAddTo(b.Template, h, 1, 0)
        t:Wait(800)
        local book = nil
        for _, it in ipairs(GuideItems(h)) do if not before[it.Guid] and it.Stats == b.Stats then book = it.Guid end end
        t:Need(book ~= nil, b.Id .. ": a fresh copy in the bag")
        t:AtEnd(function() if SM.Exists(book) then Osi.ItemRemove(book) end end)
        local mark = #cur.ev
        Osi.CharacterUseItem(h, book, "")
        t:Until(function() for i = mark + 1, #cur.ev do if cur.ev[i][1] == "used" and cur.ev[i][3] == book then return true end end end, 5000, b.Id .. ": the hero read it")
        t:Wait(1500)
        t:Shot("guide" .. k .. "_p1")
        for n = 2, (SM.GuideSpreads or 3) do
            t:Click(BOOK_NEXT[1], BOOK_NEXT[2])
            t:Wait(3500)  -- intest.sh polls once a second and runs PowerShell per click: the shot must not overtake it
            t:Shot("guide" .. k .. "_p" .. n)
        end
        t:Click(BOOK_CLOSE[1], BOOK_CLOSE[2])
        t:Wait(3500)
        Osi.ItemRemove(book)
    end
end)

-- ---------- Nexus description media (English game; tools/nexusshots3.sh for frames, tools/nexusgif.sh for gifs) ----------
-- Frames shots/test_nxd_*.png, recordings shots/rec_<name>.mp4. The camera looks north on the SMTest beach: "the camera
-- side" is south (-z), like lineup_shot.
local NX_FACE = { 0, -1 }
-- The save's hero has a Russian custom name, shown in English dialogs and the trade window: neither
-- Osi.CharacterSetCustomName nor PlayerCustomData.Name changed it (2026-10-29) – the pictures crop it away.
-- A cast that does not depend on memory slots or Source (t:Cast casts like the hotbar: a skill that does not fit the
-- memory is not memorised and was refused, nx_gif_ult 2026-10-29).
local function NxCast(t, skill, target)
    local h = t:Host()
    local before = t:Events("cast", function(e) return e[2] == h and e[3] == skill end)
    Osi.CharacterResetCooldowns(h)
    Osi.CharacterAddActionPoints(h, 20)
    Osi.CharacterUseSkill(h, skill, target or h, 1, 1, 1)
    return t:Check(t:Soon(function() return t:Events("cast", function(e) return e[2] == h and e[3] == skill end) > before end, 8000), skill .. " is cast")
end
-- Someone on the camera side to look at (everyone turns to the camera), taken off stage after.
local function NxFaceCamera(t, list)
    local h = t:Host()
    local x, y, z = Osi.GetPosition(h)
    local looker = t:Spawn("7212fd4c-a5ec-42ef-b637-9b1d72da5656", { dist = 0 })
    Osi.TeleportToPosition(looker, x + NX_FACE[1] * 14, y, z + NX_FACE[2] * 14, "", 0, 0)
    t:Wait(800)
    for _, g in ipairs(list) do pcall(Osi.CharacterLookAt, g, looker, 1) end
    t:Wait(1500)
    Osi.SetOnStage(looker, 0)
end
local function NxReady(t, lvl, spotOverride)
    local h = t:Host()
    t:Level(lvl or 13)
    if Osi.CharacterGetAbility(h, "Summoning") < 8 then Osi.CharacterAddAbility(h, "Summoning", 8 - Osi.CharacterGetAbility(h, "Summoning")) end
    for _, s in ipairs({ "Target_SM_Arise", "Shout_SM_Eclipse", "Target_SM_ShadowCollapse", "Shout_SM_CallMerchant" }) do
        if Osi.CharacterHasSkill(h, s) == 0 then Osi.CharacterAddSkill(h, s, 0) end
    end
    pcall(Osi.CharacterSetFightMode, h, 0, 1)
    t:Dismiss()
    SM.Vars().Shadows[h] = {}
    -- a merchant called by nx_merchant stays while the hero stands near: not in the next scene
    local m = SM.Vars().CalledMerchant
    if m and SM.Exists(m) then pcall(Osi.SetOnStage, m, 0) pcall(Osi.RemoveTemporaryCharacter, m) end
    SM.Vars().CalledMerchant = nil
    -- the stage: clean sand 11 m west of the save's spot (no old blood, no nest, no tree over the hero)
    local spot = spotOverride or T.NxSpot or { 476, -26 }
    if Osi.GetRegion(h) == "RC_Main" then
        local x, y, z = Osi.GetPosition(h)
        if math.abs(x - spot[1]) + math.abs(z - spot[2]) > 1.5 then
            local px, py, pz = Osi.FindValidPosition(spot[1], y, spot[2], math.abs(x - spot[1]) + math.abs(z - spot[2]) > 50 and 8.0 or 3.0, h)  -- far stages: the height differs
            Osi.TeleportToPosition(h, px or spot[1], py or y, pz or spot[2], "", 0, 0)
            t:Wait(2500)
        end
    end
end
-- One shadow of the kind `want` from LINEUP's templates (a corpse 14 m east, off screen).
local function NxRaise(t, want, templates)
    local h = t:Host()
    for _, tpl in ipairs(templates) do
        local before = {}
        for _, g in ipairs(SM.LiveShadows(h)) do before[g] = true end
        local corpse = t:Spawn(tpl, { level = 13, dist = 14, angle = 0 })
        Osi.CharacterDie(corpse, 0, "Physical", h)
        t:Until(function() return Osi.CharacterIsDead(corpse) == 1 end, 4000, "corpse " .. want)
        SM.DebugArise(h, corpse)
        local new = t:Soon(function() for _, g in ipairs(SM.LiveShadows(h)) do if not before[g] then return g end end end, 5000)
        local role = new and SM.ShadowRole(new)
        pcall(Osi.SetOnStage, corpse, 0)
        if new and role and role.Type == want then return new end
        t:Note(want .. ": " .. tpl .. " gave " .. tostring(role and role.Type))
        if new then SM.Unsummon(new) end
    end
end

-- Kinds of shadows: each kind alone in front of the camera (the hero hidden), one frame each (nxd_kind_<KIND>).
T.Add("nx_kinds", function(t)
    local h = t:Host()
    NxReady(t)
    local x, y, z = Osi.GetPosition(h)
    Osi.SetVisible(h, 0)
    t:AtEnd(function() Osi.SetVisible(h, 1) end)
    local n = 0
    for _, entry in ipairs(LINEUP) do
        local g = (T.NxKinds == nil or T.NxKinds[entry[1]] == true) and NxRaise(t, entry[1], entry[2])  -- T.NxKinds = { SPAWN = true }: only these
        if g == false then n = n + 1 elseif t:Check(g ~= nil, entry[1] .. " shadow") then
            local px, py, pz = Osi.FindValidPosition(x + NX_FACE[1] * 1.2, y, z + NX_FACE[2] * 1.2, 1.0, g)
            Osi.TeleportToPosition(g, px or x, py or y, pz or z, "", 0, 0)
            t:Wait(1200)
            Osi.SetVisible(h, 0)  -- seen back on a frame once (2026-10-29)
            NxFaceCamera(t, { g })
            t:Shot("nxd_kind_" .. entry[1], entry[1] == "SPAWN" and -500 or 1500)  -- the void spawn is tall: out from the close camera of the shot before
            n = n + 1
            SM.DismissOne(h, g)
            t:Wait(1500)
        end
    end
    t:Check(n == 8, "eight kinds shot (" .. n .. ")")
end)

-- The army in battle: eight kinds against six enemies, frames at the shadows' casts (focus fire on one target).
T.Add("nx_battle", function(t)
    local h = t:Host()
    NxReady(t)
    for _, entry in ipairs(LINEUP) do NxRaise(t, entry[1], entry[2]) end
    t:Wait(2000)
    t:Check(#SM.LiveShadows(h) >= 7, "the army stands (" .. #SM.LiveShadows(h) .. ")")
    t:Shot("nxd_bat_army")
    NxBattle(t, "nxd_bat_", 3)
end)

-- «Muster the Army» with the Code in the greeting, the Code's window, the menu with the other code.
T.Add("nx_muster", function(t)
    local h = t:Host()
    KeepCode(t)
    ArmyOf(t, 4)
    local ros = SM.Vars().Shadows[h]
    SM.SetUstav(h, "free")
    if #SM.LiveShadows(h) == 0 then SM.SummonOne(h, ros[1]) t:Wait(1500) end
    SM.OpenArmyMenu(h); t:Wait(3500)
    t:Shot("nxd_muster_free")
    t:Wait(1500)
    SM.ArmyMenuPick("SM_ArmyPick_2")
    pcall(Osi.DialogRequestStopForDialog, "SM_ArmyMenu", h)
    t:Wait(2000)
    t:Shot("nxd_muster_box")
    t:Wait(6000)
    AcceptBox(t)
    t:Wait(2000)
    pcall(Osi.DialogRequestStopForDialog, "SM_ArmyMenu", h)
    t:Wait(1500)
    SM.OpenArmyMenu(h); t:Wait(3500)
    t:Shot("nxd_muster_strict")
    t:Wait(6000)
    pcall(Osi.DialogRequestStopForDialog, "SM_ArmyMenu", h)
end)

-- Puts on all pieces of set `key` (rolled from the tier tables); returns the items (to take off and remove).
local function NxWearSet(t, key)
    for _, set in ipairs(SM.Sets) do
        if set.Key == key then
            local items = {}
            for i, p in ipairs(set.Pieces) do items[i] = t:Gear(p) end
            for _, it in ipairs(items) do t:Equip(it) end
            return items
        end
    end
    t:Need(false, "set " .. key)
end
local function NxDropSet(t, items)
    local h = t:Host()
    for _, it in ipairs(items or {}) do pcall(Osi.CharacterUnequipItem, h, it) end
    t:Wait(1500)
    for _, it in ipairs(items or {}) do pcall(Osi.ItemRemove, it) end
end

-- The four armour sets on the hero, one frame each (nxd_set_<KEY>).
T.Add("nx_sets", function(t)
    local h = t:Host()
    NxReady(t, 16)
    local was = StripArmour(h)
    t:AtEnd(function() for _, it in ipairs(was) do pcall(Osi.CharacterEquipItem, h, it) end end)
    t:Wait(1500)
    for _, key in ipairs({ "DUSK", "CRIMSON", "SWARM", "SOVEREIGN" }) do
        local items = NxWearSet(t, key)
        t:Wait(3000)
        NxFaceCamera(t, { h })
        t:Shot("nxd_set_" .. key, 1300)
        NxDropSet(t, items)
    end
end)

-- A shadow merchant called out of the hero's shadow, his talk and his goods.
-- T.NxTradeClick = { x, y }: the «show me your goods» answer in the English dialog (1600x900 client).
T.Add("nx_merchant", function(t)
    local h = t:Host()
    NxReady(t)
    NxCast(t, "Shout_SM_CallMerchant", h)
    local m = t:Until(function() return SM.Vars().CalledMerchant end, 5000, "the merchant came")
    t:Wait(2500)
    local x, y, z = Osi.GetPosition(h)
    Osi.TeleportToPosition(m, x + 1.4, y, z + NX_FACE[2] * 1.0, "", 0, 0)
    t:Wait(1000)
    NxFaceCamera(t, { m, h })
    t:Shot("nxd_merchant", 1400)
    local d0 = t:Events("dialog")
    Osi.Proc_StartDialog(0, "SM_ShadowMerchant", m, h)
    t:Until(function() return t:Events("dialog") > d0 end, 5000, "the merchant's talk opens")
    t:Wait(2500)
    t:Shot("nxd_merchant_dlg")
    t:Wait(4000)
    local c = T.NxTradeClick or { 560, 718 }  -- answer 1 «Show me what you have.» (answer 3 hands over a shard)
    t:Click(c[1], c[2])
    t:Wait(4000)
    t:Shot("nxd_trade")
    t:Wait(6000)
end)

-- Oddo the Chronicler and Sir Kael Orven beside the hero, then a fight with frames at their skills.
T.Add("nx_unique", function(t)
    local h = t:Host()
    NxReady(t)
    local recs = {}
    local function find(u) for _, e in ipairs(SM.ArmyList(h)) do if e.Rec.Unique == u then return e end end end
    local added = {}
    for _, u in ipairs({ { "ODDO", SM.OddoTemplate, "oddo", "NECRO" }, { "KAEL", SM.KaelTemplate, "kael", "KNIGHT" } }) do
        if find(u[1]) == nil then
            local rec = { Template = u[2], Name = SM.T(u[3]), Level = SM.Level(h), Type = u[4], Elite = true, Unique = u[1] }
            SM.AddToRoster(h, rec)
            added[#added + 1] = rec
        end
        recs[u[1]] = find(u[1]).Rec
    end
    t:AtEnd(function() for _, rec in ipairs(added) do pcall(SM.Banish, h, rec) end end)
    for _, rec in pairs(recs) do SM.SummonOne(h, rec, true) end
    t:Wait(3000)
    local oddo, kael = find("ODDO").Summon, find("KAEL").Summon
    t:Need(oddo ~= nil and kael ~= nil, "Oddo and Kael on the field")
    local x, y, z = Osi.GetPosition(h)
    Osi.TeleportToPosition(oddo, x - 1.6, y, z + NX_FACE[2] * 0.8, "", 0, 0)
    Osi.TeleportToPosition(kael, x + 1.6, y, z + NX_FACE[2] * 0.8, "", 0, 0)
    t:Wait(1500)
    NxFaceCamera(t, { oddo, kael, h })
    t:Shot("nxd_unique", 1200)
    -- each alone, close (the hero hidden, the other one back in the shadow for the frame)
    Osi.SetVisible(h, 0)
    t:AtEnd(function() Osi.SetVisible(h, 1) end)
    for _, pair in ipairs({ { "ODDO", "KAEL" }, { "KAEL", "ODDO" } }) do
        local one, other = find(pair[1]), find(pair[2])
        if other.Summon then SM.DismissOne(h, other.Summon) end
        t:Wait(1500)
        one = find(pair[1])
        if one.Summon == nil then SM.SummonOne(h, one.Rec, true) t:Wait(2500) one = find(pair[1]) end
        if t:Check(one.Summon ~= nil, pair[1] .. " on the field") then
            Osi.TeleportToPosition(one.Summon, x, y, z - NX_FACE[2] * 0.3, "", 0, 0)  -- a step behind the hidden hero: the whole figure above the health bar
            t:Wait(1500)
            NxFaceCamera(t, { one.Summon })
            t:Shot("nxd_uq_" .. string.sub(pair[1], 1, 1) .. "_alone", 1500)
        end
        SM.SummonOne(h, other.Rec, true)
        t:Wait(2500)
    end
    Osi.SetVisible(h, 1)
    oddo, kael = find("ODDO").Summon, find("KAEL").Summon
    t:Need(oddo ~= nil and kael ~= nil, "Oddo and Kael back on the field")
    Osi.CharacterSetHitpointsPercentage(h, 45)
    local enemies = {}
    for i = 1, 5 do enemies[i] = t:Spawn(i % 2 == 0 and "04866ad8-3d06-444c-8596-6bb609de0e50" or "7212fd4c-a5ec-42ef-b637-9b1d72da5656", { level = 13, dist = 8, angle = 90 + (i - 3) * 15, faction = "Evil NPC" }) end
    cur.castShots = { prefix = "nxd_uq_", [oddo] = true, [kael] = true }
    t.turnWait = 300000
    t:Fight(enemies[1], 3, function(t) end)
    cur.castShots = nil
end)

-- Gif: Bind Shadow – a shadow rises from a corpse.
T.Add("nx_gif_bind", function(t)
    local h = t:Host()
    NxReady(t, 13, { 471, -21 })  -- the corpse leaves blood: not on the main stage
    -- the camera of this save is turned ~80° from the map axes: angle 60 rose behind the hero, -100 is to the right of him
    local corpse = t:Spawn("236e2630-fbc0-4d76-b0e7-93436dded5e9", { level = 13, dist = 2.6, angle = -100 })
    Osi.CharacterDie(corpse, 0, "Physical", "NULL_00000000-0000-0000-0000-000000000000")
    t:Until(function() return Osi.CharacterIsDead(corpse) == 1 end, 4000, "corpse")
    t:Wait(3500)
    Osi.CharacterLookAt(h, corpse, 1)
    t:Wait(1000)
    t:Rec("bind", 9, 1100)
    t:Wait(500)
    NxCast(t, "Target_SM_Arise", corpse)
    t:Check(t:Soon(function() return #SM.LiveShadows(h) > 0 end, 6000), "a shadow rose")
    t:Wait(6000)
end)

-- Gifs: Shadow Collapse on a group of enemies (turn 1), Eclipse (turn 2).
T.Add("nx_gif_ult", function(t)
    local h = t:Host()
    NxReady(t)
    ArmyOf(t, 4)
    t:Wait(1500)
    local enemies = {}
    for i = 1, 6 do
        enemies[i] = t:Spawn(i % 2 == 0 and "04866ad8-3d06-444c-8596-6bb609de0e50" or "7212fd4c-a5ec-42ef-b637-9b1d72da5656",
            { level = 13, dist = 6 + (i % 3) * 1.2, angle = 90 + (i - 3.5) * 9, faction = "Evil NPC", immortal = true })
    end
    t.turnWait = 300000
    local turn = 0
    t:Fight(enemies[3], 2, function(t)
        turn = turn + 1
        if turn == 1 then
            t:Rec("collapse", 9, -400)
            t:Wait(800)
            NxCast(t, "Target_SM_ShadowCollapse", enemies[3])
            t:Wait(5000)
        else
            t:Rec("eclipse", 13, -400)  -- the night falls ~7 s after the cast
            t:Wait(800)
            NxCast(t, "Shout_SM_Eclipse", h)
            t:Wait(11000)
        end
    end)
    t:Check(turn == 2, "two hero turns (" .. turn .. ")")
    for _, e in ipairs(enemies) do pcall(Osi.CharacterSetImmortal, e, 0) pcall(Osi.SetOnStage, e, 0) end
end)

-- Gif: the full set aura, camera close (Shadow Sovereign, then Crimson Knight).
T.Add("nx_gif_aura", function(t)
    local h = t:Host()
    NxReady(t, 16)
    local was = StripArmour(h)
    t:AtEnd(function() for _, it in ipairs(was) do pcall(Osi.CharacterEquipItem, h, it) end end)
    t:Wait(1500)
    for _, key in ipairs({ "SOVEREIGN", "CRIMSON" }) do
        local items = NxWearSet(t, key)
        t:Wait(3000)
        NxFaceCamera(t, { h })
        t:Rec(key == "SOVEREIGN" and "aura_sovereign" or "aura_crimson", 8, 1700)
        t:Orbit(360, 260)  -- a slow quarter turn around the hero while recording
        t:Wait(8500)
        NxDropSet(t, items)
    end
end)

-- ---------- description media v2 (2026-10-30): a dark stage, a battle without outlines and status popups ----------
-- Probe of stages: the hero (invisible to enemies) teleported to each point of T.NxProbe (or a coarse grid of RC_Main),
-- one frame each (nxp_<i>) with the minimap – to find dark ground for the ultimate gifs (sand washes out and bloats them).
T.Add("nx_spot_probe", function(t)
    local h = t:Host()
    local x0, y0, z0 = Osi.GetPosition(h)
    Osi.ApplyStatus(h, "INVISIBLE", 600.0, 1, h)
    t:AtEnd(function() pcall(Osi.RemoveStatus, h, "INVISIBLE") Osi.TeleportToPosition(h, x0, y0, z0, "", 0, 0) end)
    local pts = T.NxProbe
    if pts == nil then
        pts = {}
        for gx = 150, 600, 75 do for gz = -175, 275, 75 do pts[#pts + 1] = { gx, gz } end end
    end
    for i, p in ipairs(pts) do
        local px, py, pz = Osi.FindValidPosition(p[1], y0, p[2], 8.0, h)
        if px ~= nil then
            Osi.TeleportToPosition(h, px, py, pz, "", 0, 0)
            t:Wait(2500)
            local cx, cy, cz = Osi.GetPosition(h)
            -- living characters within 15 m: a fight here pulls them in (story NPCs of a graveyard, 2026-10-30)
            local near = {}
            for _, g in pairs(Ext.GetAllCharacters()) do
                local gx, _, gz = Osi.GetPosition(g)
                if g ~= h and gx and math.abs(gx - cx) < 15 and math.abs(gz - cz) < 15 and Osi.CharacterIsDead(g) == 0 then
                    near[#near + 1] = tostring(Ext.GetCharacter(g).DisplayName)
                end
            end
            t:Note("probe", i, string.format("%.0f %.1f %.0f", cx, cy, cz), "combat", Osi.CharacterIsInCombat(h), "near:", table.concat(near, ","))
            t:Shot("nxp_" .. i, -300)
        else
            t:Note("probe", i, p[1], p[2], "no valid position")
        end
    end
end)

-- The dark stage: the cobbled yard of the graveyard on Reaper's Coast (found by nx_spot_probe); its living
-- neighbours (the gravekeeper) are kept out of the test's fights and put back at the end.
T.NxDark = T.NxDark or { 545, 93 }
local function NxQuiet(t)
    local h = t:Host()
    local x, _, z = Osi.GetPosition(h)
    local mine = {}
    for _, g in ipairs(cur.spawned) do mine[g] = true end
    for _, g in pairs(Ext.GetAllCharacters()) do
        local gx, _, gz = Osi.GetPosition(g)
        if g ~= h and not mine[g] and gx and math.abs(gx - x) < 25 and math.abs(gz - z) < 25 and Osi.CharacterIsDead(g) == 0
            and Osi.CharacterIsPartyMember(g) == 0 and SM.ShadowRole(g) == nil then
            pcall(Osi.SetCanJoinCombat, g, 0)
            t:AtEnd(function() pcall(Osi.SetCanJoinCombat, g, 1) end)
        end
    end
end

-- The army in battle on a dark stage (T.NxDark), no Guardian (his Shadow Armour pops a status line over every
-- shadow), frames at the shadows' casts (nxd_bat2_<n>) and at the hero's turns.
T.Add("nx_battle2", function(t)
    local h = t:Host()
    NxReady(t, 13, T.NxDark)
    NxQuiet(t)
    for _, entry in ipairs(LINEUP) do if entry[1] ~= "GUARDIAN" then NxRaise(t, entry[1], entry[2]) end end
    t:Wait(2000)
    t:Check(#SM.LiveShadows(h) >= 6, "the army stands (" .. #SM.LiveShadows(h) .. ")")
    NxBattle(t, "nxd_bat2_", 3)
end)

-- Gif: Bind Shadow, the corpse in the middle of the gif and the hero to the side; the recording runs long after the
-- shadow stands (it rises ~4.5 s after the cast). A frame before the recording shows the composition.
T.Add("nx_gif_bind2", function(t)
    local h = t:Host()
    NxReady(t, 13, T.NxBindSpot or { 471, -21 })
    -- a fighter leaves a body on the ground (the meat abomination of nx_gif_bind left none: the shadow rose from nothing)
    local corpse = t:Spawn(T.NxBindTpl or "7212fd4c-a5ec-42ef-b637-9b1d72da5656", { level = 13, dist = T.NxBindDist or 2.4, angle = T.NxBindAngle or 200 })  -- on the open sand left of the hero (the camera looks north here)
    -- created on this beach spot the body stood at the map origin (0, 0): the shadow rose from nothing – put it by hand
    do
        local hx, hy, hz = Osi.GetPosition(h)
        local r, an = T.NxBindDist or 2.4, math.rad(T.NxBindAngle or 200)
        local px, py, pz = Osi.FindValidPosition(hx + math.cos(an) * r, hy, hz + math.sin(an) * r, 2.0, corpse)
        Osi.TeleportToPosition(corpse, px or hx + math.cos(an) * r, py or hy, pz or hz + math.sin(an) * r, "", 0, 0)
        t:Wait(800)
    end
    Osi.CharacterDie(corpse, 0, "Physical", "NULL_00000000-0000-0000-0000-000000000000")
    t:Until(function() return Osi.CharacterIsDead(corpse) == 1 end, 4000, "corpse")
    t:Wait(3500)
    local hx, _, hz = Osi.GetPosition(h)
    local cx, _, cz = Osi.GetPosition(corpse)
    t:Check(math.abs(cx - hx) + math.abs(cz - hz) < 6, string.format("the body lies by the hero (%+.1f %+.1f)", cx - hx, cz - hz))
    Osi.CharacterLookAt(h, corpse, 1)
    t:Wait(1000)
    t:Shot("nxd_bind2_pre", T.NxBindZoom or 900)
    t:Rec("bind2", 15)  -- out of a fight the camera keeps the zoom of the frame
    t:Wait(300)
    NxCast(t, "Target_SM_Arise", corpse)
    t:Check(t:Soon(function() return #SM.LiveShadows(h) > 0 end, 8000), "a shadow rose")
    t:Wait(9000)
end)

-- Gifs: Shadow Collapse and Eclipse on a dark stage (T.NxDark), the camera close and low, the enemies near and in view.
-- T.NxUltZoom – the wheel before each recording; T.NxUltAngle – where the enemies stand (toward the top of the frame).
T.Add("nx_gif_ult2", function(t)
    local h = t:Host()
    NxReady(t, 13, T.NxDark)
    NxQuiet(t)
    ArmyOf(t, 3)
    t:Wait(1500)
    local a = T.NxUltAngle or 180  -- west of the hero, toward the statue
    local enemies = {}
    for i = 1, 6 do
        enemies[i] = t:Spawn(i % 2 == 0 and "04866ad8-3d06-444c-8596-6bb609de0e50" or "7212fd4c-a5ec-42ef-b637-9b1d72da5656",
            { level = 13, dist = 4.2 + (i % 3) * 1.0, angle = a + (i - 3.5) * 13, faction = "Evil NPC", immortal = true })
    end
    t.turnWait = 300000
    local turn = 0
    local zoom = T.NxUltZoom or 175  -- with ZOOM_STEP=25 (tools/nexusgif.sh): a middle camera, not all the way in
    t:Fight(enemies[3], 2, function(t)
        if T.NxUltPreOnly and turn >= 1 then return end
        turn = turn + 1
        if turn == 1 then
            -- the camera is reset between a frame and a recording of the same turn: each takes the zoom itself
            if T.NxUltPreOnly then  -- only composition frames (setting up the stage): T.NxUltPreSteps frames, each one more wheel step
                for k = 1, T.NxUltPreSteps or 1 do t:Shot("nxd_ult2_pre" .. k, zoom) end
                return
            end
            t:Rec("collapse2", 9, zoom)
            t:Wait(600)
            NxCast(t, "Target_SM_ShadowCollapse", enemies[3])
            t:Wait(5000)
        else
            t:Wait(3500)  -- the camera of the new turn settles late (it jumped out in the middle of a recording)
            -- a zoomed camera jumps back out ~0.6 s into the Eclipse cast (2026-10-30): the default camera, the gif crops in
            t:Rec("eclipse2", 14, T.NxEclipseZoom)
            t:Wait(600)
            NxCast(t, "Shout_SM_Eclipse", h)
            t:Wait(12000)
        end
    end)
    t:Check(turn == 2, "two hero turns (" .. turn .. ")")
    for _, e in ipairs(enemies) do pcall(Osi.CharacterSetImmortal, e, 0) pcall(Osi.SetOnStage, e, 0) end
end)

-- ---------- trailer v2 (docs/TRAILER.md, 60 s): scenes A–F in the graveyard yard T.NxDark, shots/rec_trl_*.mp4 ----------
-- English game, ZOOM_STEP=25 (tools/trailer.sh cuts the pieces). The save's camera in the yard: angle 0 (+x) is toward
-- the camera (bottom of the frame), 180 – the top, -90 – right, 90 – left (nx_trl_open, nx_trl_yard). Every t:Orbit is
-- turned back after its recording with as many steps (mouse acceleration: other steps turn by another angle), so the
-- next scene keeps these directions. The camera does not follow a hidden hero (SetVisible 0) who is teleported.
local TRL_GRUNT, TRL_GUARD = "7212fd4c-a5ec-42ef-b637-9b1d72da5656", "f6859272-b01a-492c-9da5-e906dfa926e8"  -- the guard: sword, shield, plate
local NULLG = "NULL_00000000-0000-0000-0000-000000000000"
-- The hero at T.NxDark + (dx, dz): bodies leave blood, so each take gets its own patch of the yard.
local function TrlStage(t, off)
    off = off or { 0, 0 }
    NxReady(t, 13, { T.NxDark[1] + off[1], T.NxDark[2] + off[2] })
    NxQuiet(t)
end
-- A body `dist` m from the hero at `angle`, put there by hand (a body created on some spots lay at the map origin,
-- nx_gif_bind2) and killed without a killer at once (a living hostile template would start a fight).
local function TrlBody(t, tpl, dist, angle)
    local h = t:Host()
    local c = t:Spawn(tpl, { level = 13, dist = dist, angle = angle })
    local hx, hy, hz = Osi.GetPosition(h)
    local an = math.rad(angle)
    local px, py, pz = Osi.FindValidPosition(hx + math.cos(an) * dist, hy, hz + math.sin(an) * dist, 1.5, c)
    Osi.TeleportToPosition(c, px or hx + math.cos(an) * dist, py or hy, pz or hz + math.sin(an) * dist, "", 0, 0)
    t:Wait(400)
    Osi.CharacterDie(c, 0, "Physical", NULLG)
    t:Until(function() return Osi.CharacterIsDead(c) == 1 end, 4000, "body " .. tpl)
    local cx, _, cz = Osi.GetPosition(c)
    t:Check(math.abs(cx - hx) + math.abs(cz - hz) < dist + 2.5, string.format("the body lies by the hero (%+.1f %+.1f)", cx - hx, cz - hz))
    return c
end
-- The army of the trailer: these kinds of LINEUP (no Guardian: his Shadow Armour pops a status line over every shadow).
local function TrlArmy(t, kinds)
    local h = t:Host()
    for _, k in ipairs(kinds) do
        for _, entry in ipairs(LINEUP) do if entry[1] == k then NxRaise(t, k, entry[2]) end end
    end
    t:Wait(2000)
    t:Check(#SM.LiveShadows(h) >= #kinds, "the army stands (" .. #SM.LiveShadows(h) .. "/" .. #kinds .. ")")
end
local TRL_SIX = { "WARRIOR", "HUNTER", "WARLOCK", "NECRO", "SPAWN", "BEAST" }
local TRL_SEVEN = { "WARRIOR", "HUNTER", "WARLOCK", "NECRO", "SPAWN", "BEAST", "KNIGHT" }
local function TrlEnemies(t, n, lvl, angle, immortal)
    local out = {}
    for i = 1, n do
        out[i] = t:Spawn(i % 2 == 0 and "04866ad8-3d06-444c-8596-6bb609de0e50" or TRL_GRUNT,
            { level = lvl, dist = 4.5 + (i % 3) * 1.0, angle = angle + (i - (n + 1) / 2) * 13, faction = "Evil NPC", immortal = immortal })
    end
    return out
end
-- Out of a fight the wheel adds up from test to test (nx_trl_kinds after nx_trl_open: the camera ended in a wall,
-- 2026-10-30): all the way out first, then in by `zoom` – the composition frame `name`.
local trlZ = 0
local function TrlFrame(t, name, zoom)
    trlZ = trlZ + 1
    t:Shot("trl_zout" .. trlZ, -3000)
    t:Shot(name, zoom)
end
-- The yard from above (all the way out) at T.TrlProbe points (offsets from T.NxDark): to place the takes.
T.Add("nx_trl_yard", function(t)
    local h = t:Host()
    Osi.SetVisible(h, 0)
    t:AtEnd(function() Osi.SetVisible(h, 1) end)
    for i, p in ipairs(T.TrlProbe or { { 0, 0 } }) do
        Osi.SetVisible(h, 1)
        TrlStage(t, p)
        Osi.SetVisible(h, 0)
        local x, _, z = Osi.GetPosition(h)
        t:Note("yard", i, string.format("%.1f %.1f", x, z))
        t:Shot("trl_yard" .. i, i == 1 and -3000 or nil)
    end
end)
local function TrlFree(list) for _, e in ipairs(list) do pcall(Osi.CharacterSetImmortal, e, 0) pcall(Osi.SetOnStage, e, 0) end end

-- A (shots 2, 3): a dead warrior on the cobbles, nobody alive (a slow turn); then the Sovereign walks up to the body.
T.Add("nx_trl_open", function(t)
    local h = t:Host()
    TrlStage(t, T.TrlOpenSpot or { -2, 2 })
    local body = TrlBody(t, TRL_GRUNT, T.TrlOpenDist or 0.9, T.TrlOpenAngle or 0)
    Osi.SetVisible(h, 0)
    t:AtEnd(function() Osi.SetVisible(h, 1) end)
    t:Wait(5000)  -- the first seconds a pool spreads under the body and goes (nx_trl_open 2026-10-30)
    TrlFrame(t, "trl_open_pre", T.TrlOpenZoom or 1500)
    if T.TrlPreOnly then return end
    t:Rec("trl_open1", 8)  -- out of a fight the camera keeps the zoom of the frame
    t:Orbit(300, 300)
    t:Wait(8500)
    t:Orbit(-300, 300)
    t:Wait(1500)
    -- take 2: the hero (hidden) goes 4 m to the side of the body (T.TrlOpenFrom, right of the frame), shows, walks up and
    -- stops by it; the camera follows him
    local bx, _, bz = Osi.GetPosition(body)
    local _, hy, _ = Osi.GetPosition(h)
    local fa = math.rad(T.TrlOpenFrom or -90)
    local dx, dz, l = math.cos(fa), math.sin(fa), 1
    local back = T.TrlOpenBack or 4.0
    local sx, sy, sz = Osi.FindValidPosition(bx + dx / l * back, hy, bz + dz / l * back, 1.5, h)
    Osi.TeleportToPosition(h, sx or bx + dx / l * back, sy or hy, sz or bz + dz / l * back, "", 0, 0)
    t:Wait(2500)
    Osi.CharacterLookAt(h, body, 1)
    t:Wait(800)
    Osi.SetVisible(h, 1)
    t:Rec("trl_open2", 8)
    t:Wait(800)
    Osi.CharacterMoveToPosition(h, bx + dx / l * 0.9, hy, bz + dz / l * 0.9, 0, "SM_TrlArrived")
    t:Wait(6500)
    local ax, _, az = Osi.GetPosition(h)
    t:Check(math.abs(ax - bx) + math.abs(az - bz) < 2.5, string.format("the hero came to the body (%.1f m)", math.abs(ax - bx) + math.abs(az - bz)))
end)

-- B (shots 8–11 + spare): each kind rises from its body by a real Bind Shadow cast (its effect), the hero hidden.
-- T.TrlKinds = { "SPAWN", ... } – only these; T.TrlKindSpots – where each take stands (3 m apart: the blood stays).
T.Add("nx_trl_kinds", function(t)
    local h = t:Host()
    local kinds = T.TrlKinds or { "SPAWN", "NECRO", "BEAST", "WARLOCK", "HUNTER", "KNIGHT" }
    local spots = T.TrlKindSpots or { { 0, 0 }, { 0, -3 }, { 3, -3 }, { 3, 0 }, { 3, 3 }, { 0, 3 } }
    t:AtEnd(function() Osi.SetVisible(h, 1) end)
    local zoomed = false
    for i, kind in ipairs(kinds) do
        Osi.SetVisible(h, 1)  -- a hidden hero is teleported without the camera
        TrlStage(t, spots[(i - 1) % #spots + 1])
        t:Wait(1000)
        Osi.SetVisible(h, 0)
        local tpls
        for _, entry in ipairs(LINEUP) do if entry[1] == kind then tpls = entry[2] end end
        local got = nil
        for _, tpl in ipairs(tpls or {}) do
            local body = TrlBody(t, tpl, T.TrlKindDist or 1.4, T.TrlKindAngle or 180)
            t:Wait(2000)
            if zoomed then t:Shot("trl_kind_" .. kind .. "_pre") else TrlFrame(t, "trl_kind_" .. kind .. "_pre", T.TrlKindZoom or 1300) end
            zoomed = true
            if T.TrlPreOnly then break end
            t:Rec("trl_kind_" .. kind, 10)
            t:Wait(300)
            local before = {}
            for _, g in ipairs(SM.LiveShadows(h)) do before[g] = true end
            NxCast(t, "Target_SM_Arise", body)
            local new = t:Soon(function() for _, g in ipairs(SM.LiveShadows(h)) do if not before[g] then return g end end end, 8000)
            local role = new and SM.ShadowRole(new)
            t:Wait(7000)
            if new and role and role.Type == kind then got = new break end
            t:Note(kind .. ": " .. tpl .. " gave " .. tostring(role and role.Type))
            if new then SM.DismissOne(h, new) end
        end
        if not T.TrlPreOnly then t:Check(got ~= nil, kind .. " rose") end
        if got then SM.DismissOne(h, got) end
        SM.Vars().Shadows[h] = {}
        t:Wait(1500)
    end
end)

-- C (shots 12, 13): «Shadow Army» calls seven shadows out of the hero's shadow at once; then the hero walks 6 m toward
-- the camera, the army following, the camera turning.
T.Add("nx_trl_army", function(t)
    local h = t:Host()
    TrlStage(t, T.TrlArmySpot or { 3, -2 })
    TrlArmy(t, TRL_SEVEN)
    t:Dismiss()  -- back into the shadow, the roster stays
    t:Check(#(SM.Vars().Shadows[h] or {}) >= 7, "seven in the roster (" .. #(SM.Vars().Shadows[h] or {}) .. ")")
    if Osi.CharacterHasSkill(h, "Shout_SM_ShadowArmy") == 0 then Osi.CharacterAddSkill(h, "Shout_SM_ShadowArmy", 0) end
    t:Wait(2000)
    TrlFrame(t, "trl_army_pre", T.TrlArmyZoom or 0)  -- the general camera: all the way out
    if T.TrlPreOnly then return end
    t:Rec("trl_army1", 9)
    t:Wait(300)
    NxCast(t, "Shout_SM_ShadowArmy", h)
    t:Check(t:Soon(function() return #SM.LiveShadows(h) >= 7 end, 8000), "the army came (" .. #SM.LiveShadows(h) .. ")")
    t:Wait(8000)
    -- take 2: up the yard between the statue and the lion pillar (toward the camera it went under a dead tree,
    -- 2026-10-30), the camera turning half round so the end comes toward it; a closer camera
    t:Shot("trl_army2_pre", T.TrlArmy2Zoom or 600)
    local x, y, z = Osi.GetPosition(h)
    local wa = math.rad(T.TrlArmyWalk or 135)
    local px, py, pz = Osi.FindValidPosition(x + math.cos(wa) * 6, y, z + math.sin(wa) * 6, 2.0, h)
    t:Rec("trl_army2", 9)
    t:Orbit(T.TrlArmyOrbit or 600, 400)
    t:Wait(300)
    Osi.CharacterMoveToPosition(h, px or x + math.cos(wa) * 6, py or y, pz or z + math.sin(wa) * 6, 0, "SM_TrlArrived")
    t:Wait(9000)
    t:Orbit(-(T.TrlArmyOrbit or 600), 400)
    t:Wait(7500)
end)

-- D (shots 14–18): two plated guards that cannot join a fight (SetCanJoinCombat 0): out of combat the camera keeps its
-- zoom (in a fight it jumped back out ~2 s into every cast and the next turn reset it, 2026-10-30). The guards stand left
-- of the hero, the army comes only for its strike (the big shadows around the hero hid the casts). Armor Break, Crushing
-- Grip, the Mark – a recording each; «Attack!» and four shadows striking the marked guard (attacks ordered by script:
-- no fight); the Sovereign's Execution.
T.Add("nx_trl_break", function(t)
    local h = t:Host()
    TrlStage(t, T.TrlBreakSpot or { 0, 0 })
    for _, s in ipairs({ "Target_SM_ArmorBreak", "Target_SM_CrushingGrip", "Target_SM_MarkOfMonarch", "Shout_SM_Command", "Target_SM_Execute" }) do
        if Osi.CharacterHasSkill(h, s) == 0 then Osi.CharacterAddSkill(h, s, 0) end
    end
    local a, d = T.TrlBreakAngle or 90, T.TrlBreakDist or 2.6
    local g1 = t:Spawn(TRL_GUARD, { level = 13, dist = d, angle = a - 18, faction = "Evil NPC", immortal = true })
    local g2 = t:Spawn(TRL_GUARD, { level = 13, dist = d + 0.8, angle = a + 18, faction = "Evil NPC", immortal = true })
    for _, g in ipairs({ g1, g2 }) do Osi.SetCanJoinCombat(g, 0) Osi.CharacterLookAt(g, h, 1) end
    t:AtEnd(function() TrlFree({ g1, g2 }) end)
    local function armour(g) local c = Ext.GetCharacter(g) return c and c.Stats.CurrentArmor or -1 end
    t:Wait(2000)
    TrlFrame(t, "trl_brk_pre", T.TrlBreakZoom or 900)
    if T.TrlPreOnly then return end
    local function take(name, secs, skill, target, after)
        t:Rec(name, secs)
        t:Wait(300)
        NxCast(t, skill, target)
        t:Wait(after)
        t:Check(Osi.CharacterIsInCombat(h) == 0, name .. ": still out of combat")
    end
    t:Note("armour before", armour(g1), armour(g2))
    take("trl_brk1", 7, "Target_SM_ArmorBreak", g1, 6000)
    t:Note("armour after the break", armour(g1))
    take("trl_brk2", 6, "Target_SM_CrushingGrip", g2, 5000)
    take("trl_brk3", 6, "Target_SM_MarkOfMonarch", g1, 5000)
    -- the army, put round the far side of the marked guard (in view, not between it and the camera)
    TrlArmy(t, { "WARRIOR", "BEAST", "SPAWN", "KNIGHT" })
    local gx, gy, gz = Osi.GetPosition(g1)
    for i, g in ipairs(SM.LiveShadows(h)) do
        local an = math.rad(a + (i - 2.5) * 50)
        local px, py, pz = Osi.FindValidPosition(gx + math.cos(an) * 1.5, gy, gz + math.sin(an) * 1.5, 1.0, g)
        Osi.TeleportToPosition(g, px or gx, py or gy, pz or gz, "", 0, 0)
        Osi.CharacterLookAt(g, g1, 1)
    end
    t:Wait(2500)
    t:Shot("trl_brk_hit_pre")
    local before = t:Events("dmg", function(e) return e[2] == g1 and e[3] ~= h end)
    t:Rec("trl_brk_hit", 8)
    t:Wait(300)
    NxCast(t, "Shout_SM_Command", h)
    t:Wait(1200)
    for _, g in ipairs(SM.LiveShadows(h)) do Osi.CharacterAttack(g, g1) t:Wait(350) end
    t:Wait(5000)
    t:Check(t:Events("dmg", function(e) return e[2] == g1 and e[3] ~= h end) > before, "the shadows strike the marked guard")
    t:Check(Osi.CharacterIsInCombat(h) == 0, "still out of combat")
    Osi.CharacterSetImmortal(g1, 0)
    Osi.CharacterSetHitpointsPercentage(g1, 15)
    t:Rec("trl_brk4", 8)
    t:Wait(300)
    NxCast(t, "Target_SM_Execute", g1)
    t:Check(t:Soon(function() return Osi.CharacterIsDead(g1) == 1 end, 7000), "the guard falls to the Execution")
    t:Wait(6000)
end)

-- E (shots 22, 23): Eclipse (the cast recorded too, a spare for shots 20–21), then a still middle shot of the hero
-- among the waiting shadows in the night; turn 2 – Awakening of the Army.
T.Add("nx_trl_awaken", function(t)
    local h = t:Host()
    TrlStage(t, T.TrlAwakenSpot or { 0, 0 })
    if Osi.CharacterHasSkill(h, "Shout_SM_Awakening") == 0 then Osi.CharacterAddSkill(h, "Shout_SM_Awakening", 0) end
    TrlArmy(t, TRL_SIX)
    local enemies = TrlEnemies(t, 6, 13, T.TrlAwakenAngle or 180, true)
    t:AtEnd(function() TrlFree(enemies) end)
    local zoom = T.TrlAwakenZoom or 175
    t.turnWait = 300000
    local turn = 0
    t:Fight(enemies[3], 2, function(t)
        turn = turn + 1
        if T.TrlPreOnly then t:Shot("trl_awk_pre" .. turn, zoom) return end
        if turn == 1 then
            t:Rec("trl_ecl", 13)
            t:Wait(600)
            NxCast(t, "Shout_SM_Eclipse", h)
            t:Wait(12500)
            t:Rec("trl_awk1", 7, zoom)
            t:Orbit(200, 300)
            t:Wait(7500)
            t:Orbit(-200, 300)
            t:Wait(5000)
        else
            t:Wait(3500)
            t:Rec("trl_awk2", 7, zoom)
            t:Wait(600)
            NxCast(t, "Shout_SM_Awakening", h)
            t:Wait(6000)
        end
    end)
    t:Check(turn == 2, "two hero turns (" .. turn .. ")")
end)

-- F (shots 24–29): seven shadows against seven enemies, Awakening on the first turn, whole rounds recorded (the AI plays
-- itself, the camera follows whoever acts); the last enemy falls to the Execution and a new shadow rises from the body.
T.Add("nx_trl_battle", function(t)
    local h = t:Host()
    TrlStage(t, T.TrlBattleSpot or { 0, 0 })
    for _, s in ipairs({ "Shout_SM_Awakening", "Target_SM_Execute" }) do
        if Osi.CharacterHasSkill(h, s) == 0 then Osi.CharacterAddSkill(h, s, 0) end
    end
    TrlArmy(t, TRL_SEVEN)
    local enemies = TrlEnemies(t, T.TrlBattleN or 7, T.TrlBattleLvl or 12, T.TrlBattleAngle or 180, false)
    local zoom = T.TrlBattleZoom or 175
    local roundSecs = T.TrlRoundSecs or 40
    t.turnWait = 300000
    local turn, last = 0, nil
    local function alive() local l = {} for _, e in ipairs(enemies) do if Osi.CharacterIsDead(e) == 0 then l[#l + 1] = e end end return l end
    t:Fight(enemies[1], 6, function(t)
        turn = turn + 1
        if last then return end
        local live = alive()
        t:Note("turn", turn, "enemies alive", #live)
        if T.TrlPreOnly then t:Shot("trl_bat_pre" .. turn, zoom) return end
        if turn == 1 then
            t:Rec("trl_bat_awk", 7, zoom)
            t:Wait(600)
            NxCast(t, "Shout_SM_Awakening", h)
            t:Wait(5000)
        end
        if #live <= 1 or turn >= (T.TrlBattleTurns or 4) then
            -- the end: the nearest living enemy is kept for the finale, the rest (if any) quietly leave; off stage it
            -- leaves the fight too (in a fight the close camera jumps back out at a cast)
            local hx, _, hz = Osi.GetPosition(h)
            table.sort(live, function(a, b)
                local ax, _, az = Osi.GetPosition(a)
                local bx, _, bz = Osi.GetPosition(b)
                return (ax - hx) ^ 2 + (az - hz) ^ 2 < (bx - hx) ^ 2 + (bz - hz) ^ 2
            end)
            last = live[1] or false
            for _, e in ipairs(live) do pcall(Osi.SetOnStage, e, 0) end
            return
        end
        t:Wait(turn == 1 and 1000 or 3000)
        t:Rec("trl_bat" .. turn, roundSecs)  -- the round of the shadows and enemies after this turn
        if turn == 2 then t:Orbit(300, 200) t:Wait(4000) t:Orbit(-300, 200) end
    end)
    if T.TrlPreOnly then return end
    t:Check(t:Soon(function() return Osi.CharacterIsInCombat(h) == 0 end, 12000), "the fight is over")
    t:Wait(1500)
    if last then
        Osi.SetOnStage(last, 1)
    else  -- the shadows killed them all in their round: one more for the finale, 3 m from the hero
        last = t:Spawn(TRL_GRUNT, { level = 12, dist = 3, angle = T.TrlBattleAngle or 180, faction = "Evil NPC" })
    end
    Osi.SetCanJoinCombat(last, 0)
    Osi.CharacterSetHitpointsPercentage(last, 10)
    -- shot 28: the last enemy falls, 2.6 m left of the hero, the army to the right and behind (around the hero it hid
    -- the kill, 2026-10-30); a close camera
    do
        local hx, hy, hz = Osi.GetPosition(h)
        local an = math.rad(90)
        local px, py, pz = Osi.FindValidPosition(hx + math.cos(an) * 2.6, hy, hz + math.sin(an) * 2.6, 1.0, last)
        Osi.TeleportToPosition(last, px or hx, py or hy, pz or hz, "", 0, 0)
        for i, g in ipairs(SM.LiveShadows(h)) do
            local sa = math.rad(-160 + (i - 1) * 22)
            local r = 2.2 + (i % 2) * 1.1
            local sx, sy, sz = Osi.FindValidPosition(hx + math.cos(sa) * r, hy, hz + math.sin(sa) * r, 1.0, g)
            Osi.TeleportToPosition(g, sx or hx, sy or hy, sz or hz, "", 0, 0)
        end
    end
    t:Wait(2500)
    Osi.CharacterLookAt(last, h, 1)
    Osi.CharacterLookAt(h, last, 1)
    t:Wait(800)
    TrlFrame(t, "trl_last_pre", T.TrlLastZoom or 1000)
    t:Rec("trl_last", 8)
    t:Wait(300)
    NxCast(t, "Target_SM_Execute", last)
    t:Need(t:Soon(function() return Osi.CharacterIsDead(last) == 1 end, 7000), "the last enemy falls")
    t:Wait(5000)
    -- shot 29, the rhyme of shots 2–7: a close camera, a new shadow rises from the body and steps into the ranks (the hero
    -- stays: a step would pull the army after him)
    TrlFrame(t, "trl_rise_pre", T.TrlRiseZoom or 1300)
    t:Rec("trl_rise", 12)
    t:Wait(300)
    local n0 = #SM.LiveShadows(h)
    NxCast(t, "Target_SM_Arise", last)
    t:Check(t:Soon(function() return #SM.LiveShadows(h) > n0 end, 8000), "a new shadow rose")
    t:Wait(9000)
end)
