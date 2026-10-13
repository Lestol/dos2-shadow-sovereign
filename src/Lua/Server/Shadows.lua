-- Shadow Extraction ("Arise!") and the Shadow Army.
local SKILL_ARISE = "Target_SM_Arise"
local SKILL_ARMY = "Shout_SM_ShadowArmy"

local MAX_ROSTER = 12        -- shadows kept in the army
local MAX_FAILS = 3          -- failed attempts before a corpse is lost
local FAIL_PER_LEVEL = 20    -- % lost per level the corpse had above the caster
local LIFETIME = 9999.0      -- NRD_Summon lifetime; 9999 keeps them until killed or dismissed

local FX_RISE = "RS3_FX_Skills_Voodoo_Curse_Impact_01"

-- The game keeps one summon per character (MaxSummons 1) and dismisses the old one on a new summon.
-- SM_MONARCH (permanent) adds MaxSummons +7; the army size itself is limited by ArmyCap below.
local function EnsureMonarch(char)
    if Osi.HasActiveStatus(char, "SM_MONARCH") == 0 then
        Osi.ApplyStatus(char, "SM_MONARCH", -1.0, 1, char)
    end
end
SM.EnsureMonarch = EnsureMonarch

local function ArmyCap(owner)
    local summoning = 0
    local ch = Ext.GetCharacter(owner)
    if ch ~= nil and ch.Stats ~= nil then
        summoning = ch.Stats.Summoning or 0
    end
    return math.min(2 + summoning, 8)
end

-- Drops dead or vanished summons from the active list; returns the live ones.
local function LiveShadows(owner)
    local vars = SM.Vars()
    local live = {}
    for _, g in ipairs(vars.Active[owner] or {}) do
        if SM.IsAlive(g) then
            live[#live + 1] = g
        end
    end
    vars.Active[owner] = live
    return live
end

local function Summon(owner, rec, x, y, z)
    local lvl = SM.Level(owner)
    local summon = Osi.NRD_Summon(owner, rec.Template, x, y, z, LIFETIME, lvl, 0, 1)
    if summon == nil then
        SM.Log("NRD_Summon failed for", rec.Name, rec.Template)
        return nil
    end
    summon = SM.Guid(summon)
    -- NRD_Summon ignores the position (summons appear at the map origin), so move it ourselves.
    local vx, vy, vz = Osi.FindValidPosition(x, y, z, 3.0, summon)
    Osi.TeleportToPosition(summon, vx or x, vy or y, vz or z, "", 0, 0)
    Osi.SetTag(summon, "SM_SHADOW")
    Osi.ApplyStatus(summon, "SM_SHADOW", -1.0, 1, owner)
    Osi.PlayEffectAtPosition(FX_RISE, x, y, z)
    local vars = SM.Vars()
    vars.Active[owner] = vars.Active[owner] or {}
    table.insert(vars.Active[owner], summon)
    SM.Log("summoned", rec.Name, "lvl", lvl, "->", summon)
    return summon
end

local function AddToRoster(owner, rec)
    local vars = SM.Vars()
    local roster = vars.Shadows[owner] or {}
    roster[#roster + 1] = rec
    table.sort(roster, function(a, b) return (a.Level or 0) > (b.Level or 0) end)
    while #roster > MAX_ROSTER do
        table.remove(roster)  -- the weakest leaves the army
    end
    vars.Shadows[owner] = roster
end

local function OnArise(caster, corpse)
    local vars = SM.Vars()
    EnsureMonarch(caster)
    if not SM.Exists(corpse) or Osi.CharacterIsDead(corpse) ~= 1 then
        SM.Log("Arise: target is not a corpse", corpse)
        return
    end

    local template = SM.Guid(Osi.GetTemplate(corpse))
    local name = SM.DisplayName(corpse)
    local corpseLevel = SM.Level(corpse)
    local diff = corpseLevel - SM.Level(caster)
    local chance = 100
    if diff > 0 then
        chance = math.max(5, 100 - diff * FAIL_PER_LEVEL)
    end

    local roll = math.random(1, 100)
    SM.Log("Arise", name, "lvl", corpseLevel, "template", template, "chance", chance, "roll", roll)

    if roll > chance then
        local fails = (vars.Fails[corpse] or 0) + 1
        vars.Fails[corpse] = fails
        if fails >= MAX_FAILS then
            Osi.SetTag(corpse, "SM_EXTRACT_LOCKED")
            Osi.CharacterStatusText(caster, "Тень рассеялась...")
        else
            Osi.CharacterStatusText(caster, "Тень сопротивляется (" .. fails .. "/" .. MAX_FAILS .. ")")
        end
        return
    end

    Osi.SetTag(corpse, "SM_EXTRACTED")
    vars.Fails[corpse] = nil
    local rec = { Template = template, Name = name, Level = corpseLevel }
    AddToRoster(caster, rec)
    Osi.CharacterStatusText(caster, "Восстань!")

    -- The fresh shadow rises right away if the army has room.
    if #LiveShadows(caster) < ArmyCap(caster) then
        local x, y, z = Osi.GetPosition(corpse)
        Summon(caster, rec, x, y, z)
    else
        Osi.ShowNotification(caster, "Тень " .. name .. " вступила в войско")
    end
end

local function OnArmy(caster)
    local vars = SM.Vars()
    EnsureMonarch(caster)
    local roster = vars.Shadows[caster] or {}
    if #roster == 0 then
        Osi.CharacterStatusText(caster, "Войско пусто")
        return
    end

    local live = LiveShadows(caster)
    local busy = {}
    for _, g in ipairs(live) do
        busy[SM.Guid(Osi.GetTemplate(g))] = (busy[SM.Guid(Osi.GetTemplate(g))] or 0) + 1
    end

    local free = ArmyCap(caster) - #live
    local x, y, z = Osi.GetPosition(caster)
    local placed = 0
    for _, rec in ipairs(roster) do
        if placed >= free then break end
        if (busy[rec.Template] or 0) > 0 then
            busy[rec.Template] = busy[rec.Template] - 1  -- this one is already on the field
        else
            local angle = (placed / math.max(free, 1)) * 2 * math.pi
            Summon(caster, rec, x + math.cos(angle) * 2.5, y, z + math.sin(angle) * 2.5)
            placed = placed + 1
        end
    end
    if placed == 0 then
        Osi.CharacterStatusText(caster, "Все тени уже здесь")
    else
        Osi.CharacterStatusText(caster, "Восстаньте!")
    end
end

-- NRD_Summon lifetimes tick down in seconds even out of combat; keep topping them up so shadows stay.
local REFRESH_TIMER = "SM_ShadowRefresh"

local function RefreshLifetimes()
    for owner, _ in pairs(SM.Vars().Active) do
        for _, g in ipairs(LiveShadows(owner)) do
            local ch = Ext.GetCharacter(g)
            if ch ~= nil then
                local ok, err = pcall(function() ch.LifeTime = LIFETIME end)
                if not ok then SM.Log("LifeTime not writable:", err) return end
            end
        end
    end
end

Ext.RegisterOsirisListener("TimerFinished", 1, "after", function(timer)
    if timer == REFRESH_TIMER then
        pcall(RefreshLifetimes)
        Osi.TimerLaunch(REFRESH_TIMER, 60000)
    end
end)

Ext.RegisterOsirisListener("GameStarted", 2, "after", function()
    Osi.TimerLaunch(REFRESH_TIMER, 60000)
    -- Players who already know Arise get the Monarch status (old saves, respecs).
    for _, g in pairs(Ext.GetAllCharacters()) do
        local ch = Ext.GetCharacter(g)
        if ch ~= nil and ch.IsPlayer and Osi.CharacterHasSkill(g, SKILL_ARISE) == 1 then
            EnsureMonarch(g)
        end
    end
end)

Ext.RegisterOsirisListener("CharacterLearnedSkill", 2, "after", function(char, skill)
    if skill == SKILL_ARISE then EnsureMonarch(SM.Guid(char)) end
end)

SM.DebugArise = OnArise
SM.DebugArmy = OnArmy

Ext.RegisterOsirisListener("CharacterUsedSkillOnTarget", 5, "after", function(char, target, skill, skillType, element)
    if skill == SKILL_ARISE then
        local ok, err = pcall(OnArise, SM.Guid(char), SM.Guid(target))
        if not ok then SM.Log("Arise error:", err) end
    end
end)

Ext.RegisterOsirisListener("SkillCast", 4, "after", function(char, skill, skillType, element)
    if skill == SKILL_ARMY then
        local ok, err = pcall(OnArmy, SM.Guid(char))
        if not ok then SM.Log("Army error:", err) end
    end
end)

-- Debug console commands (Script Extender console): !sm_roster, !sm_clear
Ext.RegisterConsoleCommand("sm_roster", function()
    for owner, roster in pairs(SM.Vars().Shadows) do
        SM.Log("owner", owner, "shadows", #roster)
        for i, r in ipairs(roster) do
            SM.Log("  ", i, r.Name, "lvl", r.Level, r.Template)
        end
    end
end)
