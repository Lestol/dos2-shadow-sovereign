-- Shadow tactics: at the start of a shadow's turn pick the one action that matters most right now,
-- then let the game AI play the rest of the turn (attacks, movement, its own native skills).
--   NECRO     heals the most wounded ally (Monarch first) under 60% HP
--   GUARDIAN  raises Bulwark when 2+ allies stand close and nobody has it yet
--   WARLOCK   cracks the armour of the toughest enemy that is not shattered yet
--   WARRIOR/KNIGHT/SPAWN  focus a marked or shattered enemy in reach
--   HUNTER    shoots a marked/shattered enemy first, otherwise the weakest in range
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

local function Around(shadow, radius, wantEnemy)
    local out = {}
    for _, g in pairs(Ext.GetAllCharacters()) do
        if g ~= shadow and Osi.CharacterIsDead(g) == 0 and Dist(shadow, g) <= radius then
            local enemy = Osi.CharacterIsEnemy(shadow, g) == 1
            if enemy == wantEnemy then out[#out + 1] = g end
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
        return Pick(Around(shadow, range, true), function(g)
            if Osi.HasActiveStatus(g, "SM_SHATTERED") == 1 then return nil end
            return Armor(g)
        end)
    else
        local enemies = Around(shadow, range, true)
        local exposed = Pick(enemies, function(g) return Exposed(g) and (100 - HpPct(g)) or nil end)
        if exposed then return exposed end
        if role == "HUNTER" then
            return Pick(enemies, function(g) return 100 - HpPct(g) end)
        end
        return nil  -- melee without a priority target: the game AI knows best
    end
end

local function Act(shadow)
    local key = SM.ShadowRole and SM.ShadowRole(shadow)
    if key == nil then return end
    local role, owner = key.Type, key.Owner
    local skill = SKILL_BY_ROLE[role]
    if skill == nil or Osi.CharacterHasSkill(shadow, skill) ~= 1 then return end
    local target = ChooseTarget(shadow, role, skill, owner)
    if target == nil then return end
    -- No forced cooldown reset and no ignored checks: AP, cooldown and range still apply.
    Osi.CharacterUseSkill(shadow, skill, target, 0, 0, 0)
    SM.Log("AI", role, string.sub(shadow, 1, 8), skill, "->", string.sub(target, 1, 8))
end

Ext.RegisterOsirisListener("ObjectTurnStarted", 1, "after", function(obj)
    local g = SM.Guid(obj)
    if Osi.IsTagged(g, "SM_SHADOW") ~= 1 then return end
    local ok, err = pcall(Act, g)
    if not ok then SM.Log("AI error:", err) end
end)
