-- Area skills that found nobody to act on: a line over the Sovereign says why, and the cast is not spent
-- (cooldown reset; in combat its AP and Source come back). Targeted skills need no hint: the game itself does not
-- let them pick an invalid target.
local SHADOW_SKILLS = {  -- act on the caster's shadows within the radius
    Shout_SM_Command = 25, Shout_SM_Awakening = 25, Shout_SM_Devotion = 25,
}
local ENEMY_SKILLS = {   -- act on enemies within the radius
    Shout_SM_ShadowBurst = 4, Shout_SM_KillingIntent = 5, Shout_SM_DarkVeil = 6,
}

local function AnyShadowNear(owner, radius)
    for _, g in ipairs(SM.LiveShadows(owner)) do
        if Osi.GetDistanceTo(g, owner) <= radius then return true end
    end
    return false
end

local function AnyEnemyNear(owner, radius)
    for _, g in pairs(Ext.GetAllCharacters()) do
        if g ~= owner and SM.IsAlive(g) and SM.OnStage(g) and Osi.CharacterIsEnemy(g, owner) == 1 and Osi.GetDistanceTo(g, owner) <= radius then
            return true
        end
    end
    return false
end

local function Refund(char, skill)
    pcall(Osi.NRD_SkillSetCooldown, char, skill, 0.0)
    if Osi.CharacterIsInCombat(char) ~= 1 then return end
    local ap = tonumber(Ext.StatGetAttribute(skill, "ActionPoints")) or 0
    local sp = tonumber(Ext.StatGetAttribute(skill, "Magic Cost")) or 0
    if ap > 0 then Osi.CharacterAddActionPoints(char, ap) end
    if sp > 0 then Osi.CharacterAddSourcePoints(char, sp) end
end

local function OnCast(char, skill)
    local key = nil
    if SHADOW_SKILLS[skill] and not AnyShadowNear(char, SHADOW_SKILLS[skill]) then key = "noShadowsNear"
    elseif ENEMY_SKILLS[skill] and not AnyEnemyNear(char, ENEMY_SKILLS[skill]) then key = "noEnemiesNear" end
    if key == nil then return end
    Osi.CharacterStatusText(char, SM.T(key))
    Refund(char, skill)
    SM.Log("hint", key, skill)
end

Ext.RegisterOsirisListener("SkillCast", 4, "after", function(char, skill)
    if SHADOW_SKILLS[skill] == nil and ENEMY_SKILLS[skill] == nil then return end
    local ok, err = pcall(OnCast, SM.Guid(char), skill)
    if not ok then SM.Log("skill hint error:", err) end
end)
