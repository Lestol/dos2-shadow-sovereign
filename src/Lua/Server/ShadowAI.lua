-- Shadow tactics: at the start of a shadow's turn pick the one action that matters most right now,
-- then let the game AI play the rest of the turn (attacks, movement, its own native skills).
--   NECRO     heals the most wounded ally (Monarch first) under 60% HP
--   GUARDIAN  raises Bulwark when 2+ allies stand close and nobody has it yet
--   WARLOCK   cracks the armour of the toughest enemy that is not shattered yet
--   WARRIOR/KNIGHT/SPAWN  hit a worthy enemy in reach: the Monarch's target, marked/shattered, armourless,
--             a caster/healer or nearly dead
--   HUNTER    shoots the most valuable enemy in range (same order)
-- Before that: hunters/necromancers step out of melee reach; guardians/knights cover the Monarch from an enemy at
-- his side. Melee shadows skip targets standing in fire, poison and other hazards.
local SKILL_BY_ROLE = {
    NECRO = "Target_SMS_Mend",
    GUARDIAN = "Shout_SMS_Bulwark",
    WARLOCK = "Target_SMS_Corrode",
    WARRIOR = "Target_SMS_Cleave",
    KNIGHT = "Target_SMS_Cleave",
    SPAWN = "Target_SMS_Devour",
    HUNTER = "Target_SMS_Arrow",
}
local RANGE = { Target_SMS_Mend = 10, Target_SMS_Corrode = 11, Target_SMS_Arrow = 13, Target_SMS_Cleave = 2.5, Target_SMS_Devour = 2.5 }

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
        if g ~= shadow and Osi.CharacterIsDead(g) == 0 and Dist(shadow, g) <= radius then
            local enemy = Osi.CharacterIsEnemy(shadow, g) == 1
            if enemy == wantEnemy and not (enemy and defendAround and Dist(defendAround, g) > 8) then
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
local function Value(g, owner)
    local hp = HpPct(g)
    local v = 100 - hp
    if IsFocus(g, owner) then v = v + 200 end
    if Exposed(g) then v = v + 100 end
    if Armor(g) == 0 then v = v + 60 end
    if Dangerous(g) then v = v + 50 end
    if hp < 25 then v = v + 40 end
    return v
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
        -- Melee uses its skill only on a target worth it; otherwise the game AI knows best.
        return Pick(enemies, function(g)
            if InHazard(g) then return nil end
            local worth = IsFocus(g, owner) or Exposed(g) or Armor(g) == 0 or HpPct(g) < 25 or Dangerous(g)
            return worth and Value(g, owner) or nil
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
local GUARDS = { GUARDIAN = true, KNIGHT = true }
local pending = {}  -- [timer] = shadow: act again after a move

local function MoveThen(shadow, x, y, z)
    local vx, vy, vz = Osi.FindValidPosition(x, y, z, 2.0, shadow)
    if vx == nil then return false end
    Osi.CharacterMoveToPosition(shadow, vx, vy, vz, 1, "")
    local timer = "SM_AI_" .. string.sub(shadow, 1, 8)
    pending[timer] = shadow
    Osi.TimerLaunch(timer, 2500)
    return true
end

local Act

-- Positioning before the action. Returns true when the shadow moves first (it acts again when the move is done).
local function Position(shadow, role, owner)
    local mode = SM.OrderMode and owner and SM.OrderMode(owner) or "ATTACK"
    if mode == "HOLD" then return false end  -- SM_HOLD keeps them in place; act from where they stand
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
        end
    elseif GUARDS[role] and owner ~= nil and SM.IsAlive(owner) then
        -- Guards step between the Monarch and an enemy at his side, then strike it.
        local threat = Nearest(owner, Around(owner, 3, true))
        if threat ~= nil and Dist(shadow, threat) > 2.5 and Dist(shadow, owner) < 15 and not InHazard(threat) then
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

Act = function(shadow, moved)
    local key = SM.ShadowRole and SM.ShadowRole(shadow)
    if key == nil then return end
    local role, owner = key.Type, key.Owner
    if not moved and Position(shadow, role, owner) then return end
    local skill = SKILL_BY_ROLE[role]
    if skill == nil or Osi.CharacterHasSkill(shadow, skill) ~= 1 then return end
    defendAround = (SM.OrderMode and owner and SM.OrderMode(owner) == "DEFEND") and owner or nil
    local target = ChooseTarget(shadow, role, skill, owner)
    defendAround = nil
    if target == nil then return end
    -- No forced cooldown reset and no ignored checks: AP, cooldown and range still apply.
    Osi.CharacterUseSkill(shadow, skill, target, 0, 0, 0)
    SM.Log("AI", role, string.sub(shadow, 1, 8), skill, "->", string.sub(target, 1, 8))
end

-- Remember what the Monarch hits (attacks and skills alike).
Ext.RegisterOsirisListener("AttackedByObject", 5, "after", function(defender, attackerOwner, attacker)
    local a = SM.Guid(attacker)
    if a == nil or Osi.CharacterHasSkill(a, "Target_SM_Arise") ~= 1 then return end
    local d = SM.Guid(defender)
    if d ~= nil and d ~= focus[a] and Osi.CharacterIsEnemy(a, d) == 1 then
        focus[a] = d
        SM.Log("AI focus", string.sub(d, 1, 8))
    end
end)

Ext.RegisterOsirisListener("TimerFinished", 1, "after", function(timer)
    local p = pending[timer]
    if p == nil then return end
    pending[timer] = nil
    local ok, err = pcall(function()
        if type(p) == "table" then
            if SM.IsAlive(p.attack) and Osi.CharacterIsInCombat(p.shadow) == 1 then Osi.CharacterAttack(p.shadow, p.attack) end
        elseif Osi.CharacterIsInCombat(p) == 1 then
            Act(p, true)
        end
    end)
    if not ok then SM.Log("AI error:", err) end
end)

Ext.RegisterOsirisListener("ObjectTurnStarted", 1, "after", function(obj)
    local g = SM.Guid(obj)
    if Osi.IsTagged(g, "SM_SHADOW") ~= 1 then return end
    local ok, err = pcall(Act, g)
    if not ok then SM.Log("AI error:", err) end
end)
