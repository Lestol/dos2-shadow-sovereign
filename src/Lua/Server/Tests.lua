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

function T.Add(name, fn) T.tests[name] = fn; T.order[#T.order + 1] = name end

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
function Ctx:Shot(name) Out("SHOT " .. name); self:Wait(1500) end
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
    local h = self:Host()
    cur.heroTurn = false
    Osi.EnterCombat(enemy, h)
    self:Until(function() return Osi.CharacterIsInCombat(h) == 1 end, 8000, "combat started")
    local played = 0
    while played < turns do
        self:Until(function() return cur.heroTurn end, 60000, "hero turn " .. (played + 1))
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

function T.Run(name)
    if cur then return "busy: " .. cur.name end
    if name == "all" then
        for i = 2, #T.order do queue[#queue + 1] = T.order[i] end
        name = T.order[1]
    end
    local fn = T.tests[name]
    if fn == nil then return "no test " .. tostring(name) end
    cur = { name = name, lines = {}, passed = 0, total = 0, ev = {}, spawned = {}, heroTurn = false, strikes = 0 }
    local ctx = setmetatable({}, Ctx)
    cur.co = coroutine.create(function() fn(ctx) end)
    Out("BEGIN " .. name)
    Osi.TimerLaunch(TICK, 50)
    return "started " .. name
end

Ext.RegisterOsirisListener("TimerFinished", 1, "after", function(timer)
    if timer == TICK then Step() end
end)

-- Event recording (only while a test runs).
Ext.RegisterOsirisListener("CharacterStatusApplied", 3, "after", function(char, status, causer)
    if cur then cur.ev[#cur.ev + 1] = { "status", SM.Guid(char), status, SM.Guid(causer or "") } end
end)
Ext.RegisterOsirisListener("ObjectTurnStarted", 1, "after", function(obj)
    if cur and SM.Guid(obj) == SM.Guid(Osi.CharacterGetHostCharacter()) then cur.heroTurn = true end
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
    end)
end)

-- ======================================================================================================
-- Tests
-- ======================================================================================================

-- Hot reload must not duplicate listeners: one timer event reaches exactly one handler, whatever the reload count.
Ext.RegisterOsirisListener("TimerFinished", 1, "after", function(timer)
    if timer == "SM_TestOnce" then SM.OnceHits = (SM.OnceHits or 0) + 1 end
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
