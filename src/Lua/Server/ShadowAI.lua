-- Shadow tactics: at the start of a shadow's turn pick the one action that matters most right now,
-- then let the game AI play the rest of the turn (attacks, movement, its own native skills).
--   NECRO     heals the most wounded ally (Monarch first) under 60% HP
--   GUARDIAN  raises Bulwark when 2+ allies stand close and nobody has it yet
--   WARLOCK   cracks the armour of the toughest enemy that is not shattered yet
--   WARRIOR/KNIGHT/SPAWN  hit a worthy enemy in reach: the Monarch's target, marked/shattered, armourless,
--             a caster/healer or nearly dead
--   HUNTER    shoots the most valuable enemy in range (same order)
--   BEAST     pounces on enemy casters/healers first (to break their spells), otherwise the most valuable target
-- Before that: a shadow standing in fire/poison steps out; a badly wounded one falls back to a necromancer or the
-- Monarch; hunters/necromancers step out of melee reach, hunters climb to higher ground nearby; guardians/knights
-- cover the Monarch. Melee shadows skip targets in hazards and spread over enemies instead of crowding one.
-- A nearly dead enemy is finished with a plain attack (skills are kept for enemies that still stand).
-- The Monarch's target (hit, «Метка Повелителя», «Раскол брони») is the army's focus.
local SKILL_BY_ROLE = {
    NECRO = "Target_SMS_Mend",
    GUARDIAN = "Shout_SMS_Bulwark",
    WARLOCK = "Target_SMS_Corrode",
    WARRIOR = "Target_SMS_Cleave",
    KNIGHT = "Target_SMS_Cleave",
    SPAWN = "Target_SMS_Devour",
    HUNTER = "Target_SMS_Arrow",
    BEAST = "Rush_SMS_Pounce",
}
local RANGE = { Target_SMS_Mend = 10, Target_SMS_Corrode = 11, Target_SMS_Arrow = 13, Target_SMS_Cleave = 2.5, Target_SMS_Devour = 2.5, Rush_SMS_Pounce = 8,
    Target_SMS_OddoFootnote = 12, Target_SMS_OddoRewrite = 10, Target_SMS_KaelStrike = 2.5 }
local FINISH_HP = 15     -- below this an enemy gets a plain attack, not a skill
local RETREAT_HP = 30    -- below this a shadow falls back to its healers
local MELEE = { WARRIOR = true, KNIGHT = true, SPAWN = true, GUARDIAN = true, BEAST = true }

local function Dist(a, b)
    local ax, ay, az = Osi.GetPosition(a)
    local bx, by, bz = Osi.GetPosition(b)
    if ax == nil or bx == nil then return 999 end
    return math.sqrt((ax - bx) ^ 2 + (az - bz) ^ 2)
end

local function HpPct(g)
    local ch = Ext.GetCharacter(g)
    if ch == nil or ch.Stats == nil or ch.Stats.MaxVitality == 0 then return 100 end
    return ch.Stats.CurrentVitality * 100 / ch.Stats.MaxVitality
end

local defendAround = nil  -- set during a DEFEND turn: enemies must stand within 8 m of this Monarch

local function Around(shadow, radius, wantEnemy)
    local out = {}
    for _, g in pairs(Ext.GetAllCharacters()) do
        if g ~= shadow and Osi.CharacterIsDead(g) == 0 and Dist(shadow, g) <= radius and SM.OnStage(g) then
            local enemy = Osi.CharacterIsEnemy(shadow, g) == 1
            -- Enemies the shadows cannot hurt (invulnerable, orbs/objects) are not targets.
            if enemy == wantEnemy and not (enemy and defendAround and Dist(defendAround, g) > 8) and not (enemy and not SM.Hurtable(g)) then
                out[#out + 1] = g
            end
        end
    end
    return out
end

local function Armor(g)
    local ch = Ext.GetCharacter(g)
    return ch and ch.Stats and ((ch.Stats.CurrentArmor or 0) + (ch.Stats.CurrentMagicArmor or 0)) or 0
end

local function Exposed(g)
    return Osi.HasActiveStatus(g, "SM_MARKED") == 1 or Osi.HasActiveStatus(g, "SM_SHATTERED") == 1
end

-- The Monarch's current target: the last enemy he hit. The army finishes it first.
local focus = {}  -- [owner] = enemy guid
local lastHold = {}  -- [shadow] = the foe it was last logged holding (AI HOLD is logged on a change only)
local rooted = {}    -- [shadow] = true: SM_HOLD put on for one turn (held in melee), taken off when the turn ends
local rootAfter = {} -- [shadow] = its blow skill: rooted after that blow this turn (true: rooted now, see OnArrive)
local function Root(g, stay)  -- stay: rooted even with nobody in reach (OnArrive: no blow from here)
    if not rootAfter[g] then return end
    rootAfter[g] = nil
    -- its blow felled the last foe in reach: it stays free, the game's AI spends the AP left on the next one (Nexus
    -- 1.5.8: "summons stuck in Hold position" – rooted with AP left and nobody next to it)
    local foes = 0
    for _, e in ipairs(SM.AIAdjacent(g)) do if Osi.CharacterGetHitpointsPercentage(e) > 0 then foes = foes + 1 end end
    if foes == 0 and not stay then return end
    if Osi.HasActiveStatus(g, "SM_HOLD") == 0 and Osi.CharacterIsInCombat(g) == 1 then
        Osi.ApplyStatus(g, "SM_HOLD", -1.0, 1, g)
        rooted[g] = true
    end
end
-- Only its own blow roots it: a skill another mod casts on its turn start (Odin's summon scaling: Boon of Chaos)
-- rooted it before it moved and it idled the whole turn (Nexus 1.5.8); so did an AoE hitting foes far off.
Ext.RegisterOsirisListener("SkillCast", 4, "after", function(char, skill)
    local g = SM.Guid(char)
    if rootAfter[g] == skill then pcall(Root, g) end
end)
Ext.RegisterOsirisListener("AttackedByObject", 5, "after", function(defender, attackerOwner, attacker)
    local g = SM.Guid(attacker)
    if g ~= nil and rootAfter[g] and Dist(g, SM.Guid(defender)) <= 3.5 then pcall(Root, g) end
end)
local function Unroot(g)
    rooted[g] = nil
    local owner = SM.ShadowRole(g) and SM.ShadowRole(g).Owner
    if owner == nil or SM.OrderMode(owner) ~= "HOLD" then pcall(Osi.RemoveStatus, g, "SM_HOLD") end
end
Ext.RegisterOsirisListener("ObjectTurnEnded", 1, "after", function(obj)
    local g = SM.Guid(obj)
    rootAfter[g] = nil
    if rooted[g] then Unroot(g) end
end)
Ext.RegisterOsirisListener("ObjectLeftCombat", 2, "after", function(obj)
    local g = SM.Guid(obj)
    if rooted[g] then Unroot(g) end
end)
-- The blow is counted before its foe falls, so a shadow that felled the last one next to it was rooted anyway: freed
-- when that foe dies, the game's AI spends the AP left on the next one.
Ext.RegisterOsirisListener("CharacterDied", 1, "after", function(char)
    for g in pairs(rooted) do
        local alive = 0
        for _, e in ipairs(SM.AIAdjacent(g)) do if Osi.CharacterGetHitpointsPercentage(e) > 0 then alive = alive + 1 end end
        if alive == 0 then
            Unroot(g)
            if SM.AIDebug then SM.Log("AI FREED", string.sub(g, 1, 8), "nobody left in reach") end
        end
    end
end)

local function IsFocus(g, owner)
    return owner ~= nil and focus[owner] == g
end

-- Casters and healers are worth killing first: their best stat is Intelligence, or they heal (Hydro/Necro).
local function DangerousRaw(g)
    local ch = Ext.GetCharacter(g)
    local st = ch and ch.Stats
    if st == nil then return false end
    local int = st.Intelligence or 0
    return int > (st.Strength or 0) and int > (st.Finesse or 0)
        or (st.WaterSpecialist or 0) > 0 or (st.Necromancy or 0) > 0
end

local function Dangerous(g)
    local ok, res = pcall(DangerousRaw, g)
    return ok and res
end

-- Fire, poison, lava, electrified water...: melee shadows do not walk into them.
local HAZARDS = { "Fire", "Poison", "Lava", "Electrified", "Oil", "Deathfog", "Cursed", "Necrofire", "Sulfurium" }
local function InHazard(g)
    local ok, surface = pcall(Osi.GetSurfaceGroundAt, g)
    if not ok or surface == nil then return false end
    for _, h in ipairs(HAZARDS) do
        if string.find(surface, h, 1, true) then return true end
    end
    return false
end

-- Value of an enemy as a damage target: focus > exposed > dangerous > nearly dead > wounded.
-- Enemies that hit the Monarch: when he is badly hurt (<40%) they come first.
local threats = {}  -- [owner] = { [enemy] = true }
local function Threat(g, owner)
    return owner ~= nil and threats[owner] ~= nil and threats[owner][g] and HpPct(owner) < 40
end

-- Enemies that cannot defend themselves right now are free damage.
local HELPLESS = { "KNOCKED_DOWN", "STUNNED", "FROZEN", "PETRIFIED", "ENWEBBED", "SLEEPING", "CHARMED" }
local function Helpless(g)
    for _, st in ipairs(HELPLESS) do
        if Osi.HasActiveStatus(g, st) == 1 then return true end
    end
    return false
end

local function Value(g, owner)
    local hp = HpPct(g)
    local v = 100 - hp
    if Threat(g, owner) then v = v + 400 end
    if IsFocus(g, owner) then v = v + 200 end
    if Helpless(g) then v = v + 80 end
    if Exposed(g) then v = v + 100 end
    if Armor(g) == 0 then v = v + 60 end
    if Dangerous(g) then v = v + 50 end
    if hp < 25 then v = v + 40 end
    return v
end

-- Other shadows already standing at an enemy (melee spreads out instead of queueing behind them).
local function Crowd(g, shadow)
    local n = 0
    local key = SM.ShadowRole and SM.ShadowRole(shadow)
    for _, a in ipairs(key and SM.LiveShadows(key.Owner) or {}) do
        if a ~= shadow and Dist(a, g) <= 2.2 then n = n + 1 end
    end
    return n
end

-- What a plain attack must still chew through (vitality + physical armour), and a rough plain hit of a shadow
-- (vanilla scaling: about 8 per level for a level-matched melee hit).
local function Remaining(g)
    local ch = Ext.GetCharacter(g)
    if ch == nil or ch.Stats == nil then return 999999 end
    return (ch.Stats.CurrentVitality or 0) + (ch.Stats.CurrentArmor or 0)
end
local function PlainHit(shadow)
    local ch = Ext.GetCharacter(shadow)
    return ch and ch.Stats and (ch.Stats.Level or 1) * 8 or 0
end

local function Pick(list, score)
    local best, bestScore = nil, nil
    for _, g in ipairs(list) do
        local s = score(g)
        if s ~= nil and (bestScore == nil or s > bestScore) then best, bestScore = g, s end
    end
    return best
end

local function ChooseTarget(shadow, role, skill, owner)
    local range = RANGE[skill]
    if role == "NECRO" then
        local allies = Around(shadow, range, false)
        return Pick(allies, function(g)
            local hp = HpPct(g)
            if hp >= 60 then return nil end
            return (100 - hp) + (g == owner and 50 or 0)
        end)
    elseif role == "GUARDIAN" then
        local allies = Around(shadow, 5, false)
        if #allies < 2 then return nil end
        for _, g in ipairs(allies) do
            if Osi.HasActiveStatus(g, "SM_SHADOW_ARMOR") == 1 then return nil end
        end
        return shadow
    elseif role == "WARLOCK" then
        -- Combo: crack the Monarch's target first, then the toughest armour; the rest of the army follows up.
        return Pick(Around(shadow, range, true), function(g)
            if Osi.HasActiveStatus(g, "SM_SHATTERED") == 1 or Armor(g) == 0 then return nil end
            return Armor(g) + (IsFocus(g, owner) and 10000 or 0)
        end)
    else
        local enemies = Around(shadow, range, true)
        if role == "HUNTER" then
            return Pick(enemies, function(g) return Value(g, owner) end)
        end
        if role == "BEAST" then
            -- Interrupt: a caster/healer first; otherwise the most valuable target not already surrounded.
            return Pick(enemies, function(g)
                if InHazard(g) then return nil end
                return Value(g, owner) + (Dangerous(g) and 300 or 0) - Crowd(g, shadow) * 40
            end)
        end
        -- Melee uses its skill only on a target worth it; otherwise the game AI knows best.
        return Pick(enemies, function(g)
            if InHazard(g) then return nil end
            local worth = IsFocus(g, owner) or Exposed(g) or Armor(g) == 0 or HpPct(g) < 25 or Dangerous(g)
                or Threat(g, owner) or Helpless(g)
            return worth and (Value(g, owner) - math.max(0, Crowd(g, shadow) - 1) * 40) or nil
        end)
    end
end

local function Nearest(of, list)
    return Pick(list, function(g) return -Dist(of, g) end)
end

-- A point `step` metres from `from` in the direction away from `threat` (or towards it with a negative step).
local function Away(from, threat, step)
    local fx, fy, fz = Osi.GetPosition(from)
    local tx, _, tz = Osi.GetPosition(threat)
    local dx, dz = fx - tx, fz - tz
    local len = math.sqrt(dx * dx + dz * dz)
    if len < 0.1 then dx, dz, len = 1, 0, 1 end
    return fx + dx / len * step, fy, fz + dz / len * step
end

local KITERS = { HUNTER = true, NECRO = true }

-- A hunter is an elf's shadow – but not every elf had a bow (the Silent Monks fight bare-handed): without a ranged
-- weapon it is a melee fighter, or it stood back and only cast its arrow (user report 2026-10-18).
local RANGED = { Bow = true, Crossbow = true, Wand = true, Rifle = true }
local function HasRangedWeapon(g)
    local w = Osi.CharacterGetEquippedItem(g, "Weapon")
    if w == nil or string.find(w, "NULL_", 1, true) then return false end
    local it = Ext.GetItem(w)
    local ok, t = pcall(function() return it.Stats.WeaponType end)
    return ok and RANGED[t] == true
end
SM.AIHasRangedWeapon = HasRangedWeapon
local GUARDS = { GUARDIAN = true, KNIGHT = true }
local pending = {}  -- [timer] = { shadow, again } act again after a move / { shadow, attack } a deferred blow

-- Creatures that travel by their own skill rather than on foot (the drillworm burrows, the Alan bird dives).
local MOVE_SKILLS = { "Jump_EnemyDrillwormBurrow", "Jump_EnemyCurseDive_Alan" }
local function SkillReady(g, s)
    if Osi.CharacterHasSkill(g, s) ~= 1 then return false end
    local ok, cd = pcall(Osi.NRD_SkillGetCooldown, g, s)
    return not ok or cd == nil or cd <= 0
end

local MOVED = "SM_AI_Moved"  -- StoryEvent on arrival: the game ends the turn of an NPC that stands idle, so it acts at once
local function MoveThen(shadow, x, y, z)
    local vx, vy, vz = Osi.FindValidPosition(x, y, z, 2.0, shadow)
    if vx == nil then return false end
    local moved = false
    for _, s in ipairs(MOVE_SKILLS) do
        if not moved and SkillReady(shadow, s) then
            moved = pcall(Osi.CharacterUseSkillAtPosition, shadow, s, vx, vy, vz, 0, 0)
            if moved then SM.Log("AI MOVE-SKILL", string.sub(shadow, 1, 8), s) end
        end
    end
    if not moved then Osi.CharacterMoveToPosition(shadow, vx, vy, vz, 1, MOVED) end
    local timer = "SM_AI_" .. string.sub(shadow, 1, 8)
    -- it acts again once it stands: on the arrival event, else when the watch below sees it still (a climb up a slope
    -- takes longer than 2.5 s: the shot ordered mid-walk was lost; a look 0.5 s after it stopped came after the game had
    -- ended its turn – regress 1.5.8 shooter_ranged on the Reaper's Coast hillside)
    pending[timer] = { shadow = shadow, again = true, looks = 0 }
    Osi.TimerLaunch(timer, 2500)
    return true
end

local Act

-- Positioning before the action. Returns true when the shadow moves first (it acts again when the move is done).
-- A free spot within 4 m that is not a hazard (8 directions, first that fits).
local function SafeSpot(shadow)
    local x, y, z = Osi.GetPosition(shadow)
    for i = 0, 7 do
        local a = i * math.pi / 4
        local vx, vy, vz = Osi.FindValidPosition(x + math.cos(a) * 3.5, y, z + math.sin(a) * 3.5, 1.5, shadow)
        if vx ~= nil then
            local ok, surface = pcall(Osi.GetSurfaceGroundAtPosition or function() return nil end, vx, vz)
            local bad = false
            if ok and surface ~= nil then
                for _, h in ipairs(HAZARDS) do if string.find(surface, h, 1, true) then bad = true end end
            end
            if not bad then return vx, vy, vz end
        end
    end
    return nil
end

-- Higher ground for a hunter (DOS2 gives a damage bonus from height): a spot within 4 m at least 1.2 m higher.
local regrouped = {}
local startSize = {}  -- [owner] = live shadows at the start of the fight
local Broken
local climbed = {}  -- [hunter] = true after it climbed in this fight
Ext.RegisterOsirisListener("ObjectLeftCombat", 2, "after", function(obj)
    local g = SM.Guid(obj)
    climbed[g] = nil
    if SM.Vars().Active[g] ~= nil then startSize[g], regrouped[g], threats[g] = nil, nil, nil end
end)

-- Formation when a fight starts: guards and warriors step 2 m towards the enemy, hunters, necromancers and warlocks
-- 2 m behind the Monarch. Only a short step (out of combat they follow him in a loose crowd).
local FRONT = { GUARDIAN = true, KNIGHT = true, WARRIOR = true, SPAWN = true, BEAST = true }
Ext.RegisterOsirisListener("ObjectEnteredCombat", 2, "after", function(obj, combatId)
    local g = SM.Guid(obj)
    local ok, err = pcall(function()
        if SM.Vars().Active[g] ~= nil and startSize[g] == nil then startSize[g] = #SM.LiveShadows(g) end  -- the Monarch
        if Osi.IsTagged(g, "SM_SHADOW") ~= 1 then return end
        local key = SM.ShadowRole(g)
        if key == nil or not SM.IsAlive(key.Owner) or SM.OrderMode(key.Owner) == "HOLD" then return end
        local enemy = Nearest(key.Owner, Around(key.Owner, 20, true))
        if enemy == nil then return end
        -- A rank across the line to the enemy, not one spot for all (user report 2026-10-20: every fight began with the
        -- army in one heap): the n-th shadow of its row stands 1.5 m aside from the previous one, alternating sides.
        local front = FRONT[key.Type] == true
        local slot = 0
        for _, o in ipairs(SM.LiveShadows(key.Owner)) do
            if o == g then break end
            local k = SM.ShadowRole(o)
            if k ~= nil and (FRONT[k.Type] == true) == front then slot = slot + 1 end
        end
        local side = (slot % 2 == 0 and 1 or -1) * math.ceil(slot / 2) * 1.5
        local ox, oy, oz = Osi.GetPosition(key.Owner)
        local ex, _, ez = Osi.GetPosition(enemy)
        local dx, dz = ex - ox, ez - oz
        local len = math.sqrt(dx * dx + dz * dz)
        if len < 0.1 then dx, dz, len = 1, 0, 1 end
        dx, dz = dx / len, dz / len
        local depth = front and 2.5 or -2.5
        local x, y, z = ox + dx * depth - dz * side, oy, oz + dz * depth + dx * side
        local vx, vy, vz = Osi.FindValidPosition(x, y, z, 1.2, g)
        if vx ~= nil then
            Osi.CharacterMoveToPosition(g, vx, vy, vz, 1, "")
            SM.Log("AI FORM", key.Type, string.sub(g, 1, 8), FRONT[key.Type] and "front" or "back")
        end
    end)
    if not ok then SM.Log("AI error:", err) end
end)

local function HighGround(shadow)
    local x, y, z = Osi.GetPosition(shadow)
    local best, bx, bz = y + 1.2, nil, nil
    for i = 0, 7 do
        local a = i * math.pi / 4
        local vx, vy, vz = Osi.FindValidPosition(x + math.cos(a) * 4, y + 3, z + math.sin(a) * 4, 1.5, shadow)
        if vx ~= nil and vy > best then best, bx, bz = vy, vx, vz end
    end
    if bx ~= nil then return bx, best, bz end
    return nil
end

-- Army size when the fight began; with half of it lost the rest regroup around the Monarch (as in «Защита»).
Broken = function(owner)
    if owner == nil or startSize[owner] == nil or startSize[owner] < 2 then return false end
    return #SM.LiveShadows(owner) * 2 <= startSize[owner]
end

-- Attacks of opportunity (user note 2026-10-17: shadows kept stepping in and out of enemy reach and took free hits).
-- A shadow next to an enemy with the talent stays and fights it; it leaves only by a jump/burrow (no attack).
local AOO_REACH = 2.6
local function Engaged(shadow)
    local out = {}
    for _, g in pairs(Ext.GetAllCharacters()) do
        if g ~= shadow and Osi.CharacterIsDead(g) == 0 and Dist(shadow, g) <= AOO_REACH and Osi.CharacterIsEnemy(shadow, g) == 1
            and SM.Hurtable(g) then
            local ok, has = pcall(Osi.CharacterHasTalent, g, "AttackOfOpportunity")
            if not ok or has == 1 then out[#out + 1] = g end
        end
    end
    return out
end
-- Every living enemy within reach (Nexus bug 1.5.7: melee shadows already fighting walked off to spread out and took
-- attacks of opportunity – from enemies the talent check missed, modded ones among them). A melee shadow with
-- anyone in reach keeps fighting there: no spreading, no walk to a farther target, no guard step.
local function Adjacent(shadow)
    local out = {}
    for _, g in pairs(Ext.GetAllCharacters()) do
        if g ~= shadow and Osi.CharacterIsDead(g) == 0 and Dist(shadow, g) <= AOO_REACH and Osi.CharacterIsEnemy(shadow, g) == 1
            and SM.Hurtable(g) and SM.OnStage(g) then
            out[#out + 1] = g
        end
    end
    return out
end
SM.AIAdjacent = Adjacent
local function CanDisengage(shadow)
    for _, s in ipairs(MOVE_SKILLS) do if SkillReady(shadow, s) then return true end end
    return false
end
SM.AIEngaged = Engaged

local function Position(shadow, role, owner)
    local mode = SM.OrderMode and owner and SM.OrderMode(owner) or "ATTACK"
    if mode == "ATTACK" and Broken(owner) then
        mode = "DEFEND"
        if not regrouped[owner] then
            regrouped[owner] = true
            SM.Log("AI REGROUP", "half the army is lost: defend the Monarch")
        end
    end
    -- Standing in fire, poison...: step out first (even when holding position).
    if InHazard(shadow) then
        local x, y, z = SafeSpot(shadow)
        if x ~= nil and MoveThen(shadow, x, y, z) then
            SM.Log("AI ESCAPE", role, string.sub(shadow, 1, 8))
            return true
        end
    end
    if mode == "HOLD" then return false end  -- SM_HOLD keeps them in place; act from where they stand
    -- Held in melee by an enemy who strikes those who leave: no retreat, kiting or regrouping on foot.
    if #Engaged(shadow) > 0 and not CanDisengage(shadow) then
        SM.Log("AI ENGAGED", role, string.sub(shadow, 1, 8), "stays")
        return false
    end
    -- Badly wounded: fall back to a necromancer shadow, else to the Monarch (the necromancer heals the weakest first).
    if role ~= "NECRO" and HpPct(shadow) < RETREAT_HP and Osi.CharacterIsInCombat(shadow) == 1 then
        local healer = nil
        for _, g in ipairs(owner and SM.LiveShadows(owner) or {}) do
            local k = SM.ShadowRole(g)
            if g ~= shadow and k ~= nil and k.Type == "NECRO" and (healer == nil or Dist(shadow, g) < Dist(shadow, healer)) then healer = g end
        end
        local to = healer or owner
        if to ~= nil and SM.IsAlive(to) and Dist(shadow, to) > 3 then
            local x, y, z = Away(to, shadow, -1.5)
            if MoveThen(shadow, x, y, z) then
                SM.Log("AI RETREAT", role, string.sub(shadow, 1, 8), "to", string.sub(to, 1, 8))
                return true
            end
        end
    end
    if mode == "DEFEND" and owner ~= nil and SM.IsAlive(owner) and Dist(shadow, owner) > 6 then
        -- Defend: fall back to the Monarch first.
        local x, y, z = Away(owner, shadow, -2)  -- 2 m from the Monarch, on the shadow's side
        if MoveThen(shadow, x, y, z) then
            SM.Log("AI DEFEND", role, string.sub(shadow, 1, 8), "back to the Monarch")
            return true
        end
    end
    if KITERS[role] then
        -- Hunters and necromancers step back out of melee reach, then shoot/heal.
        local threat = Nearest(shadow, Around(shadow, 3, true))
        if threat ~= nil then
            local x, y, z = Away(shadow, threat, 5)
            if MoveThen(shadow, x, y, z) then
                SM.Log("AI KITE", role, string.sub(shadow, 1, 8), "from", string.sub(threat, 1, 8))
                return true
            end
        elseif role == "HUNTER" and not climbed[shadow] and #Around(shadow, RANGE.Target_SMS_Arrow, true) > 0 then
            climbed[shadow] = true  -- once per fight: no climbing every turn instead of shooting
            local x, y, z = HighGround(shadow)
            if x ~= nil and MoveThen(shadow, x, y, z) then
                SM.Log("AI HIGH", role, string.sub(shadow, 1, 8))
                return true
            end
        end
    elseif GUARDS[role] and owner ~= nil and SM.IsAlive(owner) then
        -- Guards step between the Monarch and an enemy at his side, then strike it.
        local threat = Nearest(owner, Around(owner, 3, true))
        if threat ~= nil and Dist(shadow, threat) > 2.5 and Dist(shadow, owner) < 15 and not InHazard(threat) and #Adjacent(shadow) == 0 then
            local x, y, z = Away(threat, owner, -1.5)  -- 1.5 m from the enemy, on the Monarch's side
            if MoveThen(shadow, x, y, z) then
                pending["SM_AI_" .. string.sub(shadow, 1, 8)] = { shadow = shadow, attack = threat }
                SM.Log("AI GUARD", role, string.sub(shadow, 1, 8), "->", string.sub(threat, 1, 8))
                return true
            end
        end
    end
    return false
end

-- ---------- melee: one target per turn, by the walking distance ----------
-- Bug Nexus 1.5.7: "shadows run back and forth, up and down the stairs, through attacks of opportunity and do nothing
-- all turn". The trace on the hillside above the nest beach (test hill_fight, SM.AIDebug) showed two causes: with
-- nobody worth a skill within 2.5 m the turn was left to the game's own AI, which walked a warrior 10 m towards one
-- enemy, then another, and ended the turn with AP left and no blow ("closed in on: A>B>C, hits: none"); and the SPREAD
-- walk re-chose its target 2.5 s later (A>B>A). Now a melee shadow picks its target itself: by the length of the real
-- path over the AI grid (a foe on a ledge 3 m up is a long walk round), one it can reach and hit this turn first, the
-- one it went for last turn kept unless another is clearly better; it walks there, strikes on arrival and then stays
-- (rooted for the rest of its turn) instead of wandering off with the AP left.
local lock = {}      -- [shadow] = the enemy it goes for (kept across turns while it lives and can be reached)
local arrive = {}    -- [shadow] = { target, role, skill, owner }: walking next to it, acts on arrival (StoryEvent)
local ARRIVE = "SM_AI_Arrive"
local SWITCH_MARGIN = 120  -- a new target must score this much more than the kept one
local REACH_BONUS = 300    -- reachable and hit this turn: beats any value but the Monarch's danger
local PATH_MAX = 32        -- m of walking searched at most
local PATH_SPARE = 10      -- m searched beyond the reach of this turn (farther: "no path", the engine walks there)
local NODE_MAX = 2500      -- cells settled per search
local GRID_STEP = 1.0
-- AI grid cells, shared by all shadows (world-aligned 1 m cells: height, or false = a wall). Only "movement blocked"
-- is read – characters standing there do not matter – so the cache lives for a fight; cleared after CELL_TTL ms.
local cells, cellsAt, cellsRegion = {}, 0, nil
local CELL_TTL = 60000
SM.AICellStats = { calls = 0, hits = 0 }

local function MovePerAP(g)
    local ch = Ext.GetCharacter(g)
    local m = 0
    for i = 1, 12 do
        local ok, d = pcall(function() return ch.Stats.DynamicStats[i] end)
        if not ok or d == nil then break end
        m = m + (d.Movement or 0)
    end
    return m > 0 and m / 100 or 5
end
local function CurAP(g) local ch = Ext.GetCharacter(g) return ch and ch.Stats and ch.Stats.CurrentAP or 0 end

-- Walking distances from a shadow to enemies over the AI grid (cell Flags bit 1 = movement blocked; Height): Dijkstra
-- over 1 m cells, a step up or down of more than 1.1 m is a wall. An enemy counts as reached 1.6 m from it on its own
-- level. Enemies with no path within PATH_MAX m are left out. nil: no AI grid.
local function PathLengths(from, targets, maxLen)
    local out = {}
    maxLen = math.min(PATH_MAX, maxLen or PATH_MAX)
    local okGrid, grid = pcall(Ext.GetAiGrid)
    local px, fy, pz = Osi.GetPosition(from)
    if not okGrid or grid == nil or px == nil then return nil end
    local now, region = Ext.MonotonicTime(), Osi.GetRegion(from)
    if now - cellsAt > CELL_TTL or region ~= cellsRegion then cells, cellsAt, cellsRegion = {}, now, region end
    local ox, oz = math.floor(px / GRID_STEP), math.floor(pz / GRID_STEP)  -- the world cell of the shadow
    local fx, fz = (ox + 0.5) * GRID_STEP, (oz + 0.5) * GRID_STEP
    local goals, left = {}, 0
    for _, g in ipairs(targets) do
        local x, y, z = Osi.GetPosition(g)
        if x ~= nil and (x - fx) ^ 2 + (z - fz) ^ 2 <= maxLen * maxLen then
            goals[#goals + 1] = { g = g, x = x, y = y, z = z }
            left = left + 1
        end
    end
    if left == 0 then return out end
    local R = math.floor(maxLen / GRID_STEP)
    local function key(i, j) return (i + R + 1) * 4096 + (j + R + 1) end
    local stats = SM.AICellStats
    local function height(i, j)
        if i == 0 and j == 0 then return fy end  -- its own cell is never a wall
        local wk = (ox + i) * 65536 + (oz + j)
        local v = cells[wk]
        stats.calls = stats.calls + 1
        if v == nil then
            local ok, c = pcall(function() return grid:GetCellInfo(fx + i * GRID_STEP, fz + j * GRID_STEP) end)
            if ok and c ~= nil and c.Height ~= nil and ((c.Flags or 0) & 1) == 0 then v = c.Height else v = false end
            cells[wk] = v
        else
            stats.hits = stats.hits + 1
        end
        return v
    end
    local heap, n = {}, 0  -- binary heap of { cost, i, j }
    local function push(c, i, j)
        n = n + 1
        heap[n] = { c, i, j }
        local k = n
        while k > 1 do
            local pk = k // 2
            if heap[pk][1] <= heap[k][1] then break end
            heap[pk], heap[k] = heap[k], heap[pk]
            k = pk
        end
    end
    local function pop()
        local top = heap[1]
        heap[1] = heap[n]
        heap[n] = nil
        n = n - 1
        local k = 1
        while true do
            local l, r, m = k * 2, k * 2 + 1, k
            if l <= n and heap[l][1] < heap[m][1] then m = l end
            if r <= n and heap[r][1] < heap[m][1] then m = r end
            if m == k then break end
            heap[m], heap[k] = heap[k], heap[m]
            k = m
        end
        return top
    end
    local best, done = { [key(0, 0)] = 0 }, {}
    push(0, 0, 0)
    local DIRS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }
    local visited = 0
    while n > 0 and left > 0 and visited < NODE_MAX do
        local node = pop()
        local c, i, j = node[1], node[2], node[3]
        local k = key(i, j)
        if not done[k] then
            done[k] = true
            visited = visited + 1
            local h = height(i, j)
            local x, z = fx + i * GRID_STEP, fz + j * GRID_STEP
            for _, gl in ipairs(goals) do
                if out[gl.g] == nil and (gl.x - x) ^ 2 + (gl.z - z) ^ 2 <= 1.6 * 1.6 and math.abs(gl.y - h) <= 1.5 then
                    out[gl.g] = c
                    left = left - 1
                end
            end
            for _, d in ipairs(DIRS) do
                local ni, nj = i + d[1], j + d[2]
                if math.abs(ni) <= R and math.abs(nj) <= R then
                    local nh = height(ni, nj)
                    local diag = d[1] ~= 0 and d[2] ~= 0
                    if nh and math.abs(nh - h) <= (diag and 1.5 or 1.1) then
                        local nc = c + (diag and 1.414 or 1) * GRID_STEP + math.abs(nh - h) * 0.5
                        local nk = key(ni, nj)
                        if nc <= maxLen and (best[nk] == nil or nc < best[nk]) then
                            best[nk] = nc
                            push(nc, ni, nj)
                        end
                    end
                end
            end
        end
    end
    return out
end
SM.AIPathLengths = PathLengths

local function Worth(g, owner)
    return IsFocus(g, owner) or Exposed(g) or Armor(g) == 0 or HpPct(g) < 25 or Dangerous(g) or Threat(g, owner) or Helpless(g)
end
local function Usable(g) return g ~= nil and SM.IsAlive(g) and SM.OnStage(g) and SM.Hurtable(g) end

-- The target of a melee shadow: value - 40 per shadow already there - 3 per metre of walking, +REACH_BONUS when it can
-- walk there and still strike this turn; last turn's target is kept unless another beats it by SWITCH_MARGIN.
-- Returns target, its path, the reach of this turn and "kept"/"new"/"switched".
local function MeleePlan(shadow, owner)
    local enemies = {}
    for _, g in ipairs(Around(shadow, PATH_MAX, true)) do if not InHazard(g) then enemies[#enemies + 1] = g end end
    if #enemies == 0 then return nil end
    local t0 = Ext.MonotonicTime()
    local reach = MovePerAP(shadow) * math.max(0, CurAP(shadow) - 2) + 0.5
    -- searched as far as this turn's reach, and as far as last turn's target (or it would be lost from sight)
    local far = reach + PATH_SPARE
    if Usable(lock[shadow]) then far = math.max(far, Dist(shadow, lock[shadow]) + PATH_SPARE) end
    local paths = PathLengths(shadow, enemies, far)
    if paths == nil then  -- no AI grid: straight lines
        paths = {}
        for _, g in ipairs(enemies) do paths[g] = Dist(shadow, g) end
    end
    -- the crowd counts for a new target only: others joining the one it fights is no reason to leave it
    local function score(g, kept)
        local p = paths[g]
        if p == nil then return nil end
        return Value(g, owner) - (kept and 0 or Crowd(g, shadow) * 40) - p * 3 + (p <= reach and REACH_BONUS or 0)
    end
    local best = Pick(enemies, score)
    local prev = lock[shadow]
    if not Usable(prev) or paths[prev] == nil then prev = nil end
    local target, how = best, "new"
    if prev ~= nil and best ~= nil then
        if best == prev or score(best) < score(prev, true) + SWITCH_MARGIN then target, how = prev, "kept" else how = "switched" end
    end
    if SM.AIDebug then
        local list = {}
        for _, g in ipairs(enemies) do list[#list + 1] = string.sub(g, 1, 8) .. "=" .. (paths[g] and string.format("%.0f", paths[g]) or "x") end
        local ms = Ext.MonotonicTime() - t0
        SM.AIPathMs = (SM.AIPathMs or 0) + ms
        SM.AIPathMax = math.max(SM.AIPathMax or 0, ms)
        SM.Log("AI PATHS", string.sub(shadow, 1, 8), table.concat(list, " "), string.format("reach %.1f, %d ms", reach, ms))
    end
    return target, target and paths[target], reach, how
end

local function Attack(shadow, target, ms)
    local timer = "SM_AI_" .. string.sub(shadow, 1, 8)
    pending[timer] = { shadow = shadow, attack = target }
    Osi.TimerLaunch(timer, ms or 300)
end

-- Walk next to the target, act when it arrives (StoryEvent ARRIVE). The event may never come (the walk cut short by
-- the AP, blocked, stunned, the fight over): a watchdog looks every second and acts once the shadow has stood still
-- for 2 looks in a row or ARRIVE_MAX ms have passed – one action, never a second walk.
local ARRIVE_MAX = 12000
local OnArrive
local function WalkTo(shadow, x, y, z, a, noMove)  -- noMove: tests – the watchdog alone (a refused walk still sends ARRIVE)
    a.t0, a.still = Ext.MonotonicTime(), 0
    arrive[shadow] = a
    if not noMove then Osi.CharacterMoveToPosition(shadow, x, y, z, 1, ARRIVE) end
    Osi.TimerLaunch("SM_AIW_" .. string.sub(shadow, 1, 8), 1000)
end
SM.AIWalkTo = WalkTo
local function WalkWatch(g)
    local a = arrive[g]
    if a == nil then return end
    local x, _, z = Osi.GetPosition(g)
    if a.lx ~= nil and x ~= nil and (x - a.lx) ^ 2 + (z - a.lz) ^ 2 < 0.04 then a.still = a.still + 1 else a.still = 0 end
    a.lx, a.lz = x, z
    if a.still >= 2 or Ext.MonotonicTime() - a.t0 > ARRIVE_MAX or not SM.IsAlive(g) or Osi.CharacterIsInCombat(g) ~= 1 then
        SM.Log("AI WALK", string.sub(g, 1, 8), a.still >= 2 and "stopped" or "timeout", "(no arrival event)")
        OnArrive(g)
    else
        Osi.TimerLaunch("SM_AIW_" .. string.sub(g, 1, 8), 1000)
    end
end

-- Strike the target: its skill when the target is worth it, else a plain attack (deferred: an attack ordered in the
-- tick the turn starts is dropped). Farther off: walk next to it first, the blow on arrival (arrived: no second walk).
local function Strike(shadow, target, role, skill, owner, arrived)
    local _, y = Osi.GetPosition(shadow)
    local tx, ty, tz = Osi.GetPosition(target)
    local d = Dist(shadow, target)
    local near = d <= 2.5 and math.abs((ty or 0) - (y or 0)) <= 1.5
    local finish = HpPct(target) < FINISH_HP or Remaining(target) <= PlainHit(shadow)
    local useSkill = skill ~= nil and not finish and Worth(target, owner) and Osi.CharacterHasSkill(shadow, skill) == 1 and SkillReady(shadow, skill)
    if near or arrived then
        if useSkill and d <= (RANGE[skill] or 2.5) then
            Osi.CharacterUseSkill(shadow, skill, target, 0, 0, 0)
            SM.Log("AI", role, string.sub(shadow, 1, 8), skill, "->", string.sub(target, 1, 8))
        else
            Attack(shadow, target, arrived and 100 or 300)
            SM.Log(finish and "AI FINISH" or "AI PLAIN", role, string.sub(shadow, 1, 8), "->", string.sub(target, 1, 8))
        end
        return
    end
    -- A burrower travels by its skill (it acts again when it lands).
    for _, s in ipairs(MOVE_SKILLS) do
        if SkillReady(shadow, s) then
            local ax, ay, az = Away(target, shadow, -1.5)
            if MoveThen(shadow, ax, ay, az) then return end
        end
    end
    local ax, ay, az = Away(target, shadow, -1.3)  -- next to it, on our side, on its level
    local vx, vy, vz = Osi.FindValidPosition(ax, ay, az, 1.5, shadow)
    WalkTo(shadow, vx or tx, vy or ty, vz or tz, { target = target, role = role, skill = skill, owner = owner })
end

local function MeleeTurn(shadow, role, skill, owner)
    local target, path, reach, how = MeleePlan(shadow, owner)
    if SM.OrderMode(owner) ~= "HOLD" then rootAfter[shadow] = skill end  -- after its blow it stays (see HOLD in Act)
    if target == nil then
        -- nobody within PATH_MAX m of walking: towards the nearest one (the engine finds the way), and no wandering
        local near = Nearest(shadow, Around(shadow, 60, true))
        if near == nil then
            if SM.AIDebug then SM.Log("AI NONE", role, string.sub(shadow, 1, 8), "(no enemy)") end
            return
        end
        lock[shadow] = near
        local x, y, z = Away(near, shadow, -1.3)
        WalkTo(shadow, x, y, z, { target = near, role = role, skill = skill, owner = owner })
        SM.Log("AI APPROACH", role, string.sub(shadow, 1, 8), "->", string.sub(near, 1, 8), "(no path found)")
        return
    end
    lock[shadow] = target
    SM.Log("AI MELEE", role, string.sub(shadow, 1, 8), "->", string.sub(target, 1, 8),
        string.format("walk %.1f m, reach %.1f m, %s", path or -1, reach, how))
    Strike(shadow, target, role, skill, owner, false)
end

-- Arrived next to the target: strike; nothing to strike from here (AP spent, it is out of reach) – stay.
OnArrive = function(g)
    local a = arrive[g]
    arrive[g] = nil
    if a == nil then return end
    pcall(Osi.TimerCancel, "SM_AIW_" .. string.sub(g, 1, 8))
    local ok, err = pcall(function()
        if not SM.IsAlive(g) or Osi.CharacterIsInCombat(g) ~= 1 then return end
        if Usable(a.target) and CurAP(g) >= 1 and Dist(g, a.target) <= 3.0 then
            Strike(g, a.target, a.role, a.skill, a.owner, true)
        elseif not Usable(a.target) and CurAP(g) >= 1 then
            -- its target fell while it walked: not rooted, the game's AI spends the AP on another foe
            if SM.AIDebug then SM.Log("AI ARRIVED", string.sub(g, 1, 8), "target gone: free") end
        else
            rootAfter[g] = true
            Root(g, true)
            if SM.AIDebug then SM.Log("AI ARRIVED", string.sub(g, 1, 8), "no blow from here: stays") end
        end
    end)
    if not ok then SM.Log("AI error:", err) end
end
Ext.RegisterOsirisListener("StoryEvent", 2, "after", function(obj, event)
    if event == ARRIVE then OnArrive(SM.Guid(obj)) end
end)
Ext.RegisterOsirisListener("TimerFinished", 1, "after", function(timer)
    if string.sub(timer, 1, 7) ~= "SM_AIW_" then return end
    local g8 = string.sub(timer, 8)
    for g in pairs(arrive) do
        if string.sub(g, 1, 8) == g8 then
            local ok, err = pcall(WalkWatch, g)
            if not ok then SM.Log("AI error:", err) end
            break
        end
    end
end)
local function Forget(g)
    lock[g], arrive[g], lastHold[g] = nil, nil, nil
    pcall(Osi.TimerCancel, "SM_AIW_" .. string.sub(g, 1, 8))
end
Ext.RegisterOsirisListener("ObjectTurnEnded", 1, "after", function(obj)
    local g = SM.Guid(obj)
    if arrive[g] then
        arrive[g] = nil
        pcall(Osi.TimerCancel, "SM_AIW_" .. string.sub(g, 1, 8))
    end
end)
Ext.RegisterOsirisListener("ObjectLeftCombat", 2, "after", function(obj) Forget(SM.Guid(obj)) end)
-- A shadow that fell forgets its target; an enemy that fell is nobody's target any more.
Ext.RegisterOsirisListener("CharacterDied", 1, "after", function(char)
    local g = SM.Guid(char)
    if g == nil then return end
    Forget(g)
    for s, e in pairs(lock) do if e == g then lock[s] = nil end end
end)

Act = function(shadow, moved)
    local key = SM.ShadowRole and SM.ShadowRole(shadow)
    if key == nil then return end
    if SM.IsManual and SM.IsManual(shadow) then return end  -- the player steers it
    local role, owner = key.Type, key.Owner
    local skill = SKILL_BY_ROLE[role]  -- the kind's own skill stays (a monk still casts its arrow)
    local fistHunter = role == "HUNTER" and not HasRangedWeapon(shadow)
    if fistHunter then role = "WARRIOR" end
    -- …and the other way round: a melee kind holding a bow, crossbow or wand (a crossbow magister's shadow) keeps its
    -- distance like a hunter and shoots; its melee skill only for an enemy already within reach.
    local shooter = MELEE[role] and HasRangedWeapon(shadow)
    if shooter then role = "HUNTER" end
    if not moved and Position(shadow, role, owner) then return end
    if key.Unique == "ODDO" then
        -- Oddo (Act1.lua): «Переписать начисто» on a hurt (< 60%) or afflicted ally within 10 m, the most hurt first;
        -- otherwise «Сноска на полях» on the enemy.
        if not moved and SkillReady(shadow, "Target_SMS_OddoRewrite") then
            local best, worst = nil, 101
            for _, a in ipairs(Around(shadow, 10, false)) do
                local hp = HpPct(a)
                if (hp < 60 or SM.HasAffliction(a)) and hp < worst and Osi.CharacterIsAlly(shadow, a) == 1 then best, worst = a, hp end
            end
            if best then
                Osi.CharacterUseSkill(shadow, "Target_SMS_OddoRewrite", best, 0, 0, 0)
                SM.Log("AI ODDO rewrite")
                return
            end
        end
        skill = "Target_SMS_OddoFootnote"
    end
    if key.Unique == "KAEL" then
        -- Sir Kael: «Ни шагу назад» when the Sovereign is hurt and enemies are near; «Знамя Иссара» when the army is
        -- around him and the enemy in sight; otherwise «Алый удар».
        if not moved then
            local nearOwner = owner and #Around(owner, 6, true) > 0
            if SkillReady(shadow, "Shout_SMS_KaelOath") and owner and HpPct(owner) < 50 and nearOwner then
                Osi.CharacterUseSkill(shadow, "Shout_SMS_KaelOath", shadow, 0, 0, 0)
                SM.Log("AI KAEL oath")
                return
            end
            if SkillReady(shadow, "Shout_SMS_KaelBanner") and #Around(shadow, 8, false) >= 3 and #Around(shadow, 12, true) > 0 then
                Osi.CharacterUseSkill(shadow, "Shout_SMS_KaelBanner", shadow, 0, 0, 0)
                SM.Log("AI KAEL banner")
                return
            end
        end
        skill = "Target_SMS_KaelStrike"
    end
    if skill == nil or Osi.CharacterHasSkill(shadow, skill) ~= 1 then return end
    defendAround = (SM.OrderMode and owner and (SM.OrderMode(owner) == "DEFEND" or Broken(owner))) and owner or nil
    if shooter and key.Unique == nil then
        local aim = Pick(Around(shadow, 13, true), function(g) return Value(g, owner) end)
        if aim == nil then return end
        if SkillReady(shadow, skill) and Dist(shadow, aim) <= (RANGE[skill] or 2.5) then
            Osi.CharacterUseSkill(shadow, skill, aim, 0, 0, 0)
        else
            local timer = "SM_AI_" .. string.sub(shadow, 1, 8)
            pending[timer] = { shadow = shadow, attack = aim }
            Osi.TimerLaunch(timer, 300)
        end
        SM.Log("AI SHOOT", key.Type, string.sub(shadow, 1, 8), "->", string.sub(aim, 1, 8))
        return
    end
    local target = ChooseTarget(shadow, role, skill, owner)
    -- Held in melee (attacks of opportunity): a melee shadow strikes one of those holding it, not someone further off
    -- (walking there would give each of them a free hit), and does not spread out.
    local engaged = MELEE[role] and Adjacent(shadow) or Engaged(shadow)
    local isHeld = #engaged > 0 and MELEE[role] and not CanDisengage(shadow)
    if isHeld then
        -- the one it already fights (lock) first, then one worth its skill, then the most valuable of them
        local held, kept = false, false
        for _, g in ipairs(engaged) do
            if g == target then held = true end
            if g == lock[shadow] then kept = true end
        end
        if kept then target = lock[shadow]
        elseif not held then target = Pick(engaged, function(g) return Value(g, owner) end) or target end
        moved = true  -- no SPREAD walk below
        local said = target and string.sub(target, 1, 8) or "-"
        if SM.AIDebug or lastHold[shadow] ~= said then  -- once per new foe, not every turn (SM.AIDebug: every turn)
            SM.Log("AI HOLD", role, string.sub(shadow, 1, 8), "fights", said, "in reach:", #engaged)
        end
        lastHold[shadow] = said
        if target ~= nil then lock[shadow] = target end
        -- ...nor after its blow: the game's own AI spends the AP left and walked it to the free enemy (regress 1.5.8,
        -- melee_hold: 6.5 -> 2.6 m from it after a Cleave). Once the blow is struck (skill cast or hit), it is rooted
        -- for the rest of this turn (the HOLD order's status); not before – a foe at the edge of reach needs a step.
        if SM.OrderMode(owner) ~= "HOLD" then rootAfter[shadow] = skill end
    else
        lastHold[shadow] = nil
    end
    -- Not held: a melee shadow picks and walks to its own target (MeleeTurn) instead of the old SPREAD walk or leaving
    -- the turn to the game's AI. A beast with its pounce ready on a target in leap range keeps the pounce.
    if MELEE[role] and not isHeld and SM.OrderMode(owner) ~= "HOLD"
        and not (role == "BEAST" and target ~= nil and SkillReady(shadow, skill)) then
        MeleeTurn(shadow, role, skill, owner)
        defendAround = nil
        return
    end
    defendAround = nil
    if target == nil then
        if SM.AIDebug then SM.Log("AI NONE", role, string.sub(shadow, 1, 8), "(the game AI plays the turn)") end
        return
    end
    if target ~= shadow and role ~= "NECRO" and Osi.CharacterIsEnemy(shadow, target) == 1
        and (HpPct(target) < FINISH_HP or Remaining(target) <= PlainHit(shadow)) then
        -- A plain attack ordered in the very tick the turn starts is dropped by the game (the shadow then idled the
        -- whole turn – seen when an engaged shadow did not step first, 2026-10-18): order it a moment later.
        local timer = "SM_AI_" .. string.sub(shadow, 1, 8)
        pending[timer] = { shadow = shadow, attack = target }
        Osi.TimerLaunch(timer, 300)
        SM.Log("AI FINISH", role, string.sub(shadow, 1, 8), "->", string.sub(target, 1, 8))
        return
    end
    -- A burrower far from its melee target travels by its skill first (it acts again when it lands).
    if not moved and MELEE[role] and Dist(shadow, target) > 3 then
        for _, s in ipairs(MOVE_SKILLS) do
            if SkillReady(shadow, s) then
                local x, y, z = Away(target, shadow, -1.5)
                if MoveThen(shadow, x, y, z) then return end
            end
        end
    end
    -- No forced cooldown reset and no ignored checks: AP, cooldown and range still apply.
    -- The skill on cooldown – or a bare-handed hunter with the enemy within reach (its arrow is for those far away;
    -- it shot point-blank every turn and never fought hand to hand): a plain attack (deferred – see FINISH).
    if (not SkillReady(shadow, skill) and role ~= "NECRO") or (fistHunter and Dist(shadow, target) <= 3) then
        local timer = "SM_AI_" .. string.sub(shadow, 1, 8)
        pending[timer] = { shadow = shadow, attack = target }
        Osi.TimerLaunch(timer, 300)
        SM.Log("AI PLAIN", role, string.sub(shadow, 1, 8), "->", string.sub(target, 1, 8), "(" .. skill .. " not ready)")
        return
    end
    Osi.CharacterUseSkill(shadow, skill, target, 0, 0, 0)
    SM.Log("AI", role, string.sub(shadow, 1, 8), skill, "->", string.sub(target, 1, 8), MELEE[role] and ("crowd " .. Crowd(target, shadow)) or "")
end

-- Remember what the Monarch hits (attacks and skills alike).
Ext.RegisterOsirisListener("AttackedByObject", 5, "after", function(defender, attackerOwner, attacker)
    local a = SM.Guid(attacker)
    local victim = SM.Guid(defender)
    -- Who hits the Monarch is remembered (his guard turns on them when he is in danger).
    if victim ~= nil and a ~= nil and SM.Vars().Active[victim] ~= nil and Osi.CharacterIsEnemy(victim, a) == 1 then
        threats[victim] = threats[victim] or {}
        if not threats[victim][a] then SM.Log("AI threat", string.sub(a, 1, 8)) end
        threats[victim][a] = true
    end
    if a == nil or Osi.CharacterHasSkill(a, "Target_SM_Arise") ~= 1 then return end
    local d = SM.Guid(defender)
    if d ~= nil and d ~= focus[a] and Osi.CharacterIsEnemy(a, d) == 1 then
        focus[a] = d
        SM.Log("AI focus", string.sub(d, 1, 8))
    end
end)

-- «Метка Повелителя» and «Раскол брони» do no damage hit event of their own worth relying on: they set the focus too.
local FOCUS_SKILLS = { Target_SM_MarkOfMonarch = true, Target_SM_ArmorBreak = true }
Ext.RegisterOsirisListener("CharacterUsedSkillOnTarget", 5, "after", function(char, target, skill)
    if not FOCUS_SKILLS[skill] then return end
    local a, d = SM.Guid(char), SM.Guid(target)
    if a ~= nil and d ~= nil and Osi.CharacterIsEnemy(a, d) == 1 then
        focus[a] = d
        SM.Log("AI focus", string.sub(d, 1, 8), "(" .. skill .. ")")
        if SM.ThreadOrder then pcall(SM.ThreadOrder, a) end
    end
end)

-- «Нить приказа» (the strict code, «Устав»): a shadow is an NPC and the game's own AI casts every skill it has, so
-- under the strict code a shadow's own skills (its past life's, its body's) are taken off until the Sovereign gives
-- an order – a focus («Метка Повелителя», «Раскол брони») in this round. Then the army has them back till the start
-- of his next turn. Kept always: the kind's skill our AI casts (SKILL_BY_ROLE), the burrows it travels by, and the
-- mod's own (_SM_, _SMS_: Kael, Oddo, gear). Taken-off skills are remembered with their cooldown (PersistentVars
-- Withheld, so a load keeps them) and cool down by a turn's worth with each of the shadow's turns – putting a skill
-- back never resets it. Once-per-combat skills spent in this fight stay off till it ends.
local THREAD_TICK = 6.0  -- s of cooldown a withheld skill loses with each turn of its shadow
local orders = {}        -- [owner] = true: the Sovereign gave an order this round
local spent = {}         -- [shadow] = { [skill] = true }: cast in this fight (once-per-combat skills)
local KEPT = {}
for _, s in pairs(SKILL_BY_ROLE) do KEPT[s] = true end
for _, s in ipairs(MOVE_SKILLS) do KEPT[s] = true end
for _, s in ipairs({ "Target_SMS_OddoFootnote", "Target_SMS_OddoRewrite", "Target_SMS_KaelStrike" }) do KEPT[s] = true end
local function Kept(s)
    return KEPT[s] or string.find(s, "_SM_", 1, true) ~= nil or string.find(s, "_SMS_", 1, true) ~= nil
end
SM.ThreadKept = Kept  -- tests
local function Withheld()
    local v = SM.Vars()
    v.Withheld = v.Withheld or {}  -- [shadow] = { [skill] = cooldown left (s; -1 once per combat) }
    return v.Withheld
end
local function Withhold(g)
    local ok, list = pcall(function() return Ext.GetCharacter(g):GetSkills() end)
    if not ok or type(list) ~= "table" then return 0 end
    local W = Withheld()
    local mine, n = W[g] or {}, 0
    for _, s in ipairs(list) do
        if type(s) == "string" and not Kept(s) then
            local okc, cd = pcall(Osi.NRD_SkillGetCooldown, g, s)
            mine[s] = (okc and type(cd) == "number") and cd or 0
            pcall(Osi.CharacterRemoveSkill, g, s)
            n = n + 1
        end
    end
    if next(mine) ~= nil then W[g] = mine end
    if n > 0 then SM.Log("ustav: withheld", n, "skills of", string.sub(g, 1, 8)) end
    return n
end
local function Release(g)
    local W = Withheld()
    local mine = W[g]
    if mine == nil then return 0 end
    local n, left = 0, {}
    for s, cd in pairs(mine) do
        if cd < 0 and spent[g] and spent[g][s] then
            left[s] = cd
        elseif not (SM.LoudFear and SM.LoudFear(s)) then
            if Osi.CharacterHasSkill(g, s) == 0 then pcall(Osi.CharacterAddSkill, g, s, 0) end
            if cd > 0 then pcall(Osi.NRD_SkillSetCooldown, g, s, cd) end
            n = n + 1
        end
    end
    W[g] = next(left) ~= nil and left or nil
    if n > 0 then SM.Log("ustav: released", n, "skills of", string.sub(g, 1, 8)) end
    return n
end
function SM.ThreadHolds(owner) return owner ~= nil and SM.Strict(owner) and not orders[owner] end
-- Puts a shadow's skills where the code and the order say; safe to call any time.
function SM.ThreadApply(g, owner)
    if owner == nil then
        local key = SM.ShadowRole(g)
        owner = key and key.Owner
    end
    if owner == nil then return 0 end
    if SM.ThreadHolds(owner) and not SM.IsManual(g) then return Withhold(g) end
    return Release(g)
end
local function ApplyAll(owner)
    for _, g in ipairs(SM.LiveShadows(owner)) do pcall(SM.ThreadApply, g, owner) end
end
function SM.ThreadOrder(owner)
    if SM.Vars().Active[owner] == nil or not SM.Strict(owner) then return end
    if not orders[owner] then SM.Log("ustav: order given") end
    orders[owner] = true
    ApplyAll(owner)
end
SM.ThreadOrders = orders  -- tests
SM.ThreadWithheld = Withheld

-- A shadow's turn: withheld skills cool down, then they are put as the code says (ObjectTurnStarted in Shadows.lua).
function SM.ThreadTurn(g)
    local mine = Withheld()[g]
    if mine then
        for s, cd in pairs(mine) do if cd > 0 then mine[s] = math.max(0, cd - THREAD_TICK) end end
    end
    SM.ThreadApply(g)
end

Ext.RegisterOsirisListener("ObjectTurnStarted", 1, "before", function(obj)
    local g = SM.Guid(obj)
    if g == nil or SM.Vars().Active[g] == nil then return end
    -- the Sovereign's turn: the order of the last round is spent
    if orders[g] then orders[g] = nil SM.Log("ustav: order spent") end
    if SM.Strict(g) then pcall(ApplyAll, g) end
end)
Ext.RegisterOsirisListener("SkillCast", 4, "after", function(char, skill)
    local g = SM.Guid(char)
    if g ~= nil and Osi.IsTagged(g, "SM_SHADOW") == 1 and Osi.CharacterIsInCombat(g) == 1 then
        spent[g] = spent[g] or {}
        spent[g][skill] = true
    end
end)
-- A dead body's withheld skills are of no use (the next one is dressed from its entry); a dismissed one is swept at the
-- next load (GameStarted below).
Ext.RegisterOsirisListener("CharacterDied", 1, "after", function(obj)
    local g = SM.Guid(obj)
    local W = SM.Vars().Withheld
    if g ~= nil and W ~= nil and W[g] ~= nil then W[g] = nil spent[g] = nil end
end)
Ext.RegisterOsirisListener("ObjectLeftCombat", 2, "after", function(obj)
    local g = SM.Guid(obj)
    if g == nil then return end
    spent[g] = nil
    if orders[g] then orders[g] = nil if SM.Strict(g) then pcall(ApplyAll, g) end end
end)
Ext.RegisterOsirisListener("GameStarted", 2, "after", function()
    local W = Withheld()
    for g in pairs(W) do if not SM.Exists(g) then W[g] = nil end end
    for _, g in pairs(Ext.GetAllCharacters()) do
        g = SM.Guid(g)
        if Osi.IsTagged(g, "SM_SHADOW") == 1 and SM.IsAlive(g) then pcall(SM.ThreadApply, g) end
    end
end)

Ext.RegisterOsirisListener("TimerFinished", 1, "after", function(timer)
    local p = pending[timer]
    if p == nil then return end
    pending[timer] = nil
    local ok, err = pcall(function()
        if type(p) == "table" and p.again then
            if Osi.CharacterIsInCombat(p.shadow) ~= 1 then return end
            local x, _, z = Osi.GetPosition(p.shadow)
            local walking = p.x ~= nil and x ~= nil and (x - p.x) ^ 2 + (z - p.z) ^ 2 >= 0.04
            if (p.x == nil or walking) and p.looks < 8 then  -- still walking: look again in 0.5 s (at most 4 s more)
                p.x, p.z, p.looks = x, z, p.looks + 1
                pending[timer] = p
                Osi.TimerLaunch(timer, 500)
                return
            end
            Act(p.shadow, true)
        elseif type(p) == "table" then
            if SM.IsAlive(p.attack) and Osi.CharacterIsInCombat(p.shadow) == 1 then Osi.CharacterAttack(p.shadow, p.attack) end
        elseif Osi.CharacterIsInCombat(p) == 1 then
            Act(p, true)
        end
    end)
    if not ok then SM.Log("AI error:", err) end
end)

Ext.RegisterOsirisListener("StoryEvent", 2, "after", function(obj, event)
    if event ~= MOVED then return end
    local g = SM.Guid(obj)
    local timer = "SM_AI_" .. string.sub(g, 1, 8)
    local p = pending[timer]
    if type(p) ~= "table" or not p.again then return end
    pending[timer] = nil
    pcall(Osi.TimerCancel, timer)
    local ok, err = pcall(function() if Osi.CharacterIsInCombat(g) == 1 then Act(g, true) end end)
    if not ok then SM.Log("AI error:", err) end
end)

-- SM.AIDebug: every shadow turn is traced – metres walked, AP spent, which enemies it closed in on (in order) and
-- its blows; one "AI TRACE" line at the turn's end (bug Nexus 1.5.7: "shadows run back and forth and do nothing").
local trace = {}  -- [shadow] = { x, y, z, path, ap, seq, last = { [enemy] = dist }, hits }
local TRACE_TIMER = "SM_AI_Trace"
local function AP(g) local ch = Ext.GetCharacter(g) return ch and ch.Stats and ch.Stats.CurrentAP or -1 end
local function TraceSample(g, tr)
    local x, y, z = Osi.GetPosition(g)
    if x == nil then return end
    tr.path = tr.path + math.sqrt((x - tr.x) ^ 2 + (y - tr.y) ^ 2 + (z - tr.z) ^ 2)
    tr.x, tr.y, tr.z = x, y, z
    local best, bestGain = nil, 0.25
    for _, e in pairs(Ext.GetAllCharacters()) do
        if e ~= g and Osi.CharacterIsDead(e) == 0 and Osi.CharacterIsEnemy(g, e) == 1 and SM.OnStage(e) then
            local d = Dist(g, e)
            if d < 30 then
                local before = tr.last[e]
                if before and before - d > bestGain then best, bestGain = e, before - d end
                tr.last[e] = d
            end
        end
    end
    if best and tr.seq[#tr.seq] ~= string.sub(best, 1, 8) then tr.seq[#tr.seq + 1] = string.sub(best, 1, 8) end
end
local function TraceTick()
    local any = false
    for g, tr in pairs(trace) do any = true pcall(TraceSample, g, tr) end
    if any then Osi.TimerLaunch(TRACE_TIMER, 250) end
end
local function TraceStart(g)
    if not SM.AIDebug then return end
    local x, y, z = Osi.GetPosition(g)
    local empty = next(trace) == nil
    trace[g] = { x = x, y = y, z = z, path = 0, ap = AP(g), seq = {}, last = {}, hits = {} }
    pcall(TraceSample, g, trace[g])
    if empty then Osi.TimerLaunch(TRACE_TIMER, 250) end
end
local function TraceEnd(g)
    local tr = trace[g]
    if tr == nil then return end
    trace[g] = nil
    pcall(TraceSample, g, tr)
    local hits = {}
    for e, n in pairs(tr.hits) do hits[#hits + 1] = string.sub(e, 1, 8) .. "x" .. n end
    SM.Log("AI TRACE", string.sub(g, 1, 8), string.format("walked %.1f m, AP %d -> %d, y %.1f", tr.path, tr.ap, AP(g), tr.y),
        "closed in on: " .. (#tr.seq > 0 and table.concat(tr.seq, ">") or "-"), "hits: " .. (#hits > 0 and table.concat(hits, " ") or "none"))
end
SM.AITraceEnd = TraceEnd
Ext.RegisterOsirisListener("TimerFinished", 1, "after", function(timer) if timer == TRACE_TIMER then pcall(TraceTick) end end)
Ext.RegisterOsirisListener("ObjectTurnEnded", 1, "after", function(obj) pcall(TraceEnd, SM.Guid(obj)) end)
Ext.RegisterListener("BeforeCharacterApplyDamage", function(target, attacker, hit, causeType)
    if next(trace) == nil then return end
    pcall(function()
        local a = nil
        pcall(function() a = attacker.MyGuid end)
        if a == nil then pcall(function() a = attacker.Character.MyGuid end) end
        local tr = a and trace[SM.Guid(a)]
        if tr and target and target.MyGuid then
            local d = SM.Guid(target.MyGuid)
            tr.hits[d] = (tr.hits[d] or 0) + 1
        end
    end)
end)

Ext.RegisterOsirisListener("ObjectTurnStarted", 1, "after", function(obj)
    local g = SM.Guid(obj)
    if Osi.IsTagged(g, "SM_SHADOW") ~= 1 then return end
    pcall(TraceStart, g)
    if Osi.HasActiveStatus(g, "SM_HOLD") == 1 then  -- a one-turn root left by a load or a missed turn end
        local key = SM.ShadowRole(g)
        if key == nil or SM.OrderMode(key.Owner) ~= "HOLD" then pcall(Unroot, g) end
    end
    local ok, err = pcall(Act, g)
    if not ok then SM.Log("AI error:", err) end
end)

-- The army draws the enemy (user decision 2026-10-18, balance «Б»): the game's AI sent every blow at the Sovereign
-- and the shadows fought untouched (benchmark: 0 hits on shadows in a whole fight). At the start of an enemy's turn
-- a shadow standing near him provokes him for that turn (vanilla TAUNTED) – not always, so the Sovereign is not safe.
local DRAW_CHANCE = 45   -- % (60 kept every blow off the Sovereign in the benchmark)
local DRAW_RADIUS = 6    -- m: a shadow this close to the enemy can draw him
-- «Босс видит хозяина» (the strict code): no shadow draws a boss; instead, at the start of his turn he may be drawn to
-- the Sovereign himself (vanilla TAUNTED, the Sovereign its source) – alive, in the fight and near enough.
local BOSS_CHANCE = 50   -- %
local BOSS_RADIUS = 15   -- m
-- Our taunt is for this one turn of his: left on, it showed 0 s at the start of his next turn and ran out in it, and
-- put on again then it no longer steered him (2026-10-28: drawn, he still hit the shadows that turn). So it is taken
-- off when his turn ends and the next turn rolls anew. Someone else's taunt (a hero's Provoke) is left alone.
local bossDrawn = {}  -- [boss] = the Sovereign: the TAUNTED on him is ours
local function BossTurn(e)
    if Osi.HasActiveStatus(e, "TAUNTED") == 1 or math.random(1, 100) > BOSS_CHANCE then return end
    local best, bestD = nil, BOSS_RADIUS + 0.01
    for owner, _ in pairs(SM.Vars().Active) do
        if SM.IsAlive(owner) and Osi.CharacterIsInCombat(owner) == 1 and Osi.CharacterIsEnemy(e, owner) == 1 then
            local d = Dist(e, owner)
            if d < bestD then best, bestD = owner, d end
        end
    end
    if best then
        Osi.ApplyStatus(e, "TAUNTED", 6.0, 1, best)
        bossDrawn[e] = best
        SM.Log("AI BOSS", string.sub(e, 1, 8), "goes for the Sovereign", string.format("%.1f", bestD))
    end
end
-- Whose is the TAUNTED on him now (nil: cannot tell). A hero's Provoke put over ours makes him its source.
local function TauntSource(e)
    local ok, src = pcall(function()
        local st = Ext.GetCharacter(e):GetStatus("TAUNTED")
        if st == nil then return nil end
        local c = Ext.GetCharacter(st.StatusSourceHandle)
        return c and c.MyGuid
    end)
    return ok and src and SM.Guid(src) or nil
end
SM.AITauntSource = TauntSource  -- tests
Ext.RegisterOsirisListener("ObjectTurnEnded", 1, "after", function(obj)
    local e = SM.Guid(obj)
    if e == nil or not bossDrawn[e] then return end
    local mine = bossDrawn[e]
    bossDrawn[e] = nil
    local src = TauntSource(e)
    if src ~= nil and src ~= mine then return end  -- someone else's taunt now: leave it
    pcall(Osi.RemoveStatus, e, "TAUNTED")
end)
-- He died or the fight ended before his turn did: forget it, a later RemoveStatus must not take a hero's Provoke.
Ext.RegisterOsirisListener("ObjectLeftCombat", 2, "after", function(obj) local e = SM.Guid(obj) if e then bossDrawn[e] = nil end end)
Ext.RegisterOsirisListener("CharacterDied", 1, "after", function(obj) local e = SM.Guid(obj) if e then bossDrawn[e] = nil end end)
SM.AIBossDrawn = bossDrawn  -- tests
-- Nor does any shadow's own provocation hold a boss under the strict code: Kael's oath (TAUNTED in 6 m), a taunt the
-- shadow brought from its past life after an order. Stopped before it lands (the status is never applied).
Ext.RegisterOsirisListener("NRD_OnStatusAttempt", 4, "after", function(target, status, handle, instigator)
    if status ~= "TAUNTED" or not SM.Strict() then return end
    local e, src = SM.Guid(target), SM.Guid(instigator)
    if e == nil or src == nil or Osi.ObjectIsCharacter(e) ~= 1 or Osi.IsBoss(e) ~= 1 then return end
    if Osi.IsTagged(src, "SM_SHADOW") ~= 1 then return end
    pcall(Osi.NRD_StatusPreventApply, e, handle, 1)
    SM.Log("AI BOSS", string.sub(e, 1, 8), "ignores the taunt of", string.sub(src, 1, 8))
end)
SM.AIBossChance = function(n) if n then BOSS_CHANCE = n end return BOSS_CHANCE end  -- tests
SM.AIDrawChance = function(n) if n then DRAW_CHANCE = n end return DRAW_CHANCE end  -- tests
Ext.RegisterOsirisListener("ObjectTurnStarted", 1, "before", function(obj)
    local ok, err = pcall(function()
        local e = SM.Guid(obj)
        if e == nil or Osi.IsTagged(e, "SM_SHADOW") == 1 or Osi.CharacterIsInCombat(e) == 0 then return end
        if SM.Strict() and Osi.IsBoss(e) == 1 then BossTurn(e) return end
        if Osi.HasActiveStatus(e, "TAUNTED") == 1 or math.random(1, 100) > DRAW_CHANCE then return end
        local best, bestD = nil, DRAW_RADIUS + 0.01
        for _, g in ipairs(Around(e, DRAW_RADIUS, true)) do
            if Osi.IsTagged(g, "SM_SHADOW") == 1 and SM.Hurtable(g) and not SM.IsManual(g) then
                local d = Dist(e, g)
                if d < bestD then best, bestD = g, d end
            end
        end
        if best then
            Osi.ApplyStatus(e, "TAUNTED", 6.0, 1, best)
            SM.Log("AI DRAW", string.sub(best, 1, 8), "draws", string.sub(e, 1, 8))
        end
    end)
    if not ok then SM.Log("AI error:", err) end
end)
