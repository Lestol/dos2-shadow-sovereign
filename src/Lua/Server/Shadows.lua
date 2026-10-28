-- Shadow Extraction ("Arise!") and the autonomous Shadow Army.
--
-- How shadows fight on their own: a normal NRD_Summon (player-controlled), then CharacterMakeNPC hands it
-- to the AI while it stays the Monarch's summon. Totem summons are AI too, but only one totem may exist
-- per owner (a new one dismisses the old). Verified in game 2026-10-14 (see MODLOG).
local SKILL_ARISE = "Target_SM_Arise"
local SKILL_ARMY = "Shout_SM_ShadowArmy"
local SKILL_RECALL = "Shout_SM_Recall"
local SKILL_SACRIFICE = "Target_SM_Sacrifice"
local SKILL_DISMISS = "Shout_SM_Dismiss"
local SKILL_ORDER = "Shout_SM_Order"

local MAX_ROSTER = 16        -- shadows kept in the army
local MAX_FAILS = 3          -- failed attempts before a corpse is lost
local FAIL_PER_LEVEL = 20    -- % lost per level the corpse had above the caster
local ELITE_LEVELS = 2       -- corpse this many levels above the caster (or a boss) gives an elite shadow
local LIFETIME = 9999.0      -- seconds; topped up every minute

local FX_RISE = "SM_FX_Rise"      -- big: one shadow bound by «Пленение тени»
local FX_EMERGE = "SM_FX_Emerge"  -- light: every shadow of a mass summon, recall or return

-- Shadow types: status (look of the role + its skills), checked in this order.
local TYPES = {
    { id = "SPAWN",    status = "SMT_SPAWN",    tags = { "VOIDWOKEN", "VOIDTAINTED" }, names = { "Voidwoken" } },
    { id = "NECRO",    status = "SMT_NECRO",    tags = { "UNDEAD", "UNDEAD_BEAST" },   names = { "Undead", "Skeleton", "Zombie", "Ghost" } },
    { id = "BEAST",    status = "SMT_BEAST",    tags = { "ANIMAL", "WILD", "LIVESTOCK" }, names = { "Animals_" } },
    { id = "HUNTER",   status = "SMT_HUNTER",   tags = { "ELF", "ELVES" },             names = { "Elves_" } },
    { id = "GUARDIAN", status = "SMT_GUARDIAN", tags = { "DWARF" },                    names = { "Dwarves_" } },
    { id = "WARLOCK",  status = "SMT_WARLOCK",  tags = { "LIZARD", "LIZARDS" },        names = { "Lizards_" } },
    { id = "WARRIOR",  status = "SMT_WARRIOR",  tags = { "HUMAN", "HUMANS" },          names = { "Humans_" } },
}
-- Shadow type names come from the localization (SM.T, keys type_<TYPE>).
local function TypeName(t) return SM.T("type_" .. (t or "KNIGHT")) end
local TYPE_STATUS = { KNIGHT = "SMT_KNIGHT" }
for _, t in ipairs(TYPES) do TYPE_STATUS[t.id] = t.status end

local function Classify(corpse, templateName)
    for _, t in ipairs(TYPES) do
        for _, tag in ipairs(t.tags) do
            if Osi.IsTagged(corpse, tag) == 1 then return t.id end
        end
        for _, n in ipairs(t.names) do
            if templateName and string.find(templateName, n, 1, true) then return t.id end
        end
    end
    return "KNIGHT"
end

-- The game allows one summon; SM_MONARCH lifts MaxSummons by 9. The army size is limited by ArmyCap
-- (Summoning + gear set bonuses, at least 1, at most 10; no free base slots since 1.5.5).
-- Free utility skills of every Monarch. Not in the class skill set: the character creation panel shows only 3 skills
-- (more pushed the icons out of place), so they are granted here (load, and when «Пленение тени» is learned).
local UTILITY = { "Shout_SM_Dismiss", "Shout_SM_Order", "Shout_SM_ArmyMenu" }
function SM.GrantUtility(char)
    for _, s in ipairs(UTILITY) do
        if Osi.CharacterHasSkill(char, s) == 0 then Osi.CharacterAddSkill(char, s, 0) end
    end
end

local function EnsureMonarch(char)
    if Osi.HasActiveStatus(char, "SM_MONARCH") == 0 then
        Osi.ApplyStatus(char, "SM_MONARCH", -1.0, 1, char)
    end
end
SM.EnsureMonarch = EnsureMonarch

-- What the Sovereign can field (Summoning, set bonuses, at most 10).
local function ArmyMax(owner)
    local summoning = 0
    local ch = Ext.GetCharacter(owner)
    if ch ~= nil and ch.Stats ~= nil then
        summoning = ch.Stats.Summoning or 0
    end
    -- No free base slots (user 2026-10-18: «2 for nothing» was too strong early on); one shadow at least.
    return math.max(1, math.min(summoning + (SM.SetArmy and SM.SetArmy(owner) or 0), 10))
end
-- The player may field fewer (a Nexus player with a full party wanted only 2–3 shadows): «Смотр войска» → army size.
local function ArmyLimit(owner)
    local l = SM.Vars().ArmyLimit
    return l and l[owner] or nil
end
local function ArmyCap(owner)
    local max, limit = ArmyMax(owner), ArmyLimit(owner)
    return limit and math.min(max, limit) or max
end
SM.ArmyMax = ArmyMax
SM.ArmyCap = ArmyCap
-- Next army size for the menu: 1, 2, … up to the max, then back to 1 (nil = no own limit = the max).
function SM.CycleArmyLimit(owner)
    local vars = SM.Vars()
    vars.ArmyLimit = vars.ArmyLimit or {}
    local max, cur = ArmyMax(owner), ArmyCap(owner)
    local nextN = cur >= max and 1 or cur + 1
    vars.ArmyLimit[owner] = nextN < max and nextN or nil
    return ArmyCap(owner)
end

-- Active[owner] = { [summonGuid] = rosterKey }
local function ActiveMap(owner)
    local vars = SM.Vars()
    local map = vars.Active[owner]
    if map == nil or map[1] ~= nil then  -- old saves stored a plain list
        local old = map or {}
        map = {}
        for _, g in ipairs(old) do map[g] = "?" end
        vars.Active[owner] = map
    end
    return map
end

local function LiveShadows(owner)
    local map = ActiveMap(owner)
    local live = {}
    for g, key in pairs(map) do
        if SM.IsAlive(g) then
            live[#live + 1] = g
        else
            map[g] = nil
        end
    end
    return live
end

-- Hands a summoned shadow to the AI; safe to call repeatedly.
local function Free(g)
    if SM.IsManual(g) then return end  -- the player steers this one (story shadows, «Смотр войска»)
    local ch = Ext.GetCharacter(g)
    if ch == nil then return end
    if ch.Totem then
        pcall(function() ch.Totem = false end)
    end
    if ch.IsPlayer then
        Osi.CharacterMakeNPC(g)
    end
end

local function RecKey(rec)
    rec.Key = rec.Key or (tostring(rec.Template) .. "#" .. tostring(math.random(100000, 999999)))
    return rec.Key
end

-- «Устав» (Common.lua SM.Strict): under the strict code a shadow weighs on the army – an ordinary one 1 place, an
-- elite 2, a boss's shadow 3 (rec.Boss, bound since the code came; older entries have no mark and count as elites).
-- Under the free code every shadow weighs 1, so the sums below are the old counts.
local W_ELITE, W_BOSS = 2, 3
local function Weight(rec, owner)
    if rec == nil or not SM.Strict(owner) then return 1 end
    if rec.Boss then return W_BOSS end
    return rec.Elite and W_ELITE or 1
end
SM.ShadowWeight = Weight
local function RecByKey(owner, key)
    for _, rec in ipairs(SM.Vars().Shadows[owner] or {}) do
        if rec.Key == key then return rec end
    end
    return nil
end
-- What the shadows on the field weigh (alive only; all: every entry of the map, as a load finds it).
local function FieldWeight(owner, all)
    local sum = 0
    for g, key in pairs(ActiveMap(owner)) do
        if all or SM.IsAlive(g) then sum = sum + Weight(RecByKey(owner, key), owner) end
    end
    return sum
end
SM.FieldWeight = FieldWeight

-- A shadow is a puppet, not the NPC it was made from: no crime reports, no dialogs, no grudges,
-- same side as its Monarch, and it walks after him out of combat.
local function Bind(summon, owner)
    Osi.CharacterDisableAllCrimes(summon)
    Osi.CharacterEnableCrimeWarnings(summon, 0)
    Osi.SetFaction(summon, Osi.GetFaction(owner))
    Osi.CharacterSetRelationIndivFactionToIndivFaction(summon, owner, 100)
    Osi.CharacterSetRelationIndivFactionToIndivFaction(owner, summon, 100)
    -- A shadow of a peaceful NPC (e.g. a monk) inherits "can not join combat" and would never take a turn.
    Osi.SetCanJoinCombat(summon, 1)
    Osi.SetCanFight(summon, 1)
end
SM.Bind = Bind

-- The enemy's own combat skills (user note 2026-10-15: Hemvar's shadow – a mage – only punched). Unique NPCs get
-- their skills personally, not from the template the shadow is summoned from, so they are read off the corpse at
-- binding time and given back to every summon. The engine's AI spends the shadow's AP on them after our order.
local NATIVE_MAX = 4
local NATIVE_SKIP = { "Summon", "Resurrect", "Teleport", "Polymorph", "Suicide", "_SM_", "_SMS_", "Sneak", "Dummy", "Cheat", "Quest" }
-- Creatures the game gives no skills in their template (they get them by level placement or story): their kin's own
-- abilities, matched by a word in the template name, so every variant of a kind is covered (user note 2026-10-17:
-- the drillworm shadow neither burrowed nor used its abilities). Checked on 37 creature templates (test void_survey).
-- Order matters: the first word that matches wins ("Frog_Merman" is a frog, not the Merman boss).
local KIN_SKILLS = {
    { "Drillworm", { "Jump_EnemyDrillwormBurrow", "Projectile_EnemyDrillwormSpit", "Cone_EnemyDrillwormBreath" } },
    { "Alan", { "Projectile_EnemyFire_Alan", "ProjectileStrike_EnemyMeteorShower_Alan", "Jump_EnemyCurseDive_Alan", "Target_EnemyCurse_Alan" } },
    { "GiantInsect", { "Target_InsectShockingTouch", "Projectile_InsectLightningBolt", "Target_InsectFreezingTouch", "Shout_InsectAdrenaline" } },
    { "Frog", { "Projectile_EnemyFrogPoisonBall", "Projectile_EnemyLightningBolt_Frog", "Jump_EnemyTacticalRetreat_Frog" } },
    { "Merman", { "Projectile_EnemyIceShard", "Target_EnemyWinterBlast", "Shout_EnemyIcebreaker" } },
    { "Spider", { "Jump_EnemySpiderBurrow", "Shout_EnemySpiderLegs", "Projectile_EnemySpiderlingExplosion" } },
    { "Voidling", { "Projectile_EnemyGreenVoidlingExplosion" } },
    { "Bear", { "Quake_EnemyEarthquake_Bear" } },
    { "Troll", { "Cone_EnemyGroundSmash_Troll", "Projectile_TrollPyroclasticRock", "Shout_EnemyIgnition_Troll", "Target_EnemyCleanseWounds_Troll" } },
    { "Turtle", { "Rush_EnemyTurtleBatteringRam", "Projectile_EnemyTurtleBubbles", "Target_EnemyTurtleRockSpikes" } },
    { "Salamander", { "Cone_EnemyFlamebreath_Salamander" } },
    { "Molespitter", { "Projectile_MolespitterPyroclasticRock", "Cone_EnemyFlamebreath" } },
    { "ShamblingMound", { "Projectile_EnemyAcidSpores", "Cone_EnemyGroundSmash", "Target_EnemyCripplingBlow_Shambling", "Target_EnemyFortify_Shambling" } },
    { "Boar", { "Rush_BullRush" } },
}
-- A scream of terror over an area (Nexus bug 1.5.7: "every shadow shrieks a fear at the start of its turn"): other
-- mods hand enemies such shouts (OdinCore gives an enemy with Cone_EnemySilencingStare Odinblade's «Horrific Scream»,
-- fear 6 m), the corpse kept it and every summon of the shadow got it back; the engine's AI cast it whenever it was
-- ready. A shadow keeps no fear cry of its past life: a shout, cone or area skill that applies FEAR (itself, through
-- the projectile/skill it fires, or a status of the FEAR type under another name). The name (scream, howl, roar...)
-- counts only together with the area and a status of control (charm, knock-down, stun...), never alone: "Roar" or
-- "Dread" in a harmless buff's name is no cry. Results are cached per skill (Hush runs every turn of every shadow).
local LOUD_WORDS = { "Fear", "Terrif", "Terror", "Scream", "Shriek", "Howl", "Roar", "Dread", "Horrif" }
local CONTROL_TYPES = { FEAR = true, CHARMED = true, KNOCKED_DOWN = true, INCAPACITATED = true, MUTED = true }
local CONTROL_NAMES = { "FEAR", "TERRIF", "HORRIF", "MADNESS", "CHARMED", "STUNNED", "KNOCKED_DOWN", "PETRIFIED", "FROZEN", "SLEEPING" }
local loudCache = {}

-- Status names a skill applies (SkillProperties "Status" actions). Ext.GetStat gives SkillProperties of the entry
-- itself only: an entry "using" a base (Shout_EnemyFear_Wolf using Shout_CauseFear) shows nil – follow Using.
local function Applied(stat)
    local out = {}
    local p
    for _ = 1, 6 do
        if stat == nil then break end
        local ok, v = pcall(function() return stat.SkillProperties end)
        if ok and type(v) == "table" then p = v break end
        local ok2, base = pcall(function() return stat.Using end)
        stat = (ok2 and type(base) == "string" and base ~= "") and Ext.GetStat(base) or nil
    end
    if type(p) ~= "table" then return out end
    local function walk(t, depth)
        if depth > 4 or type(t) ~= "table" then return end
        for k, v in pairs(t) do
            if (k == "Action" or k == "StatusId" or k == "Status") and type(v) == "string" then out[#out + 1] = v
            elseif type(v) == "table" then walk(v, depth + 1) end
        end
    end
    walk(p, 0)
    return out
end

local function StatusType(name)
    local ok, st = pcall(Ext.GetStat, name)
    if not ok or st == nil then return nil end
    local ok2, ty = pcall(function() return st.StatusType end)
    return ok2 and ty or nil
end

local function IsFear(status)
    if string.find(status, "LESS", 1, true) or string.find(status, "IMMUN", 1, true) then return false end  -- FEARLESS, immunity
    return string.find(status, "FEAR", 1, true) ~= nil or StatusType(status) == "FEAR"
end

local function IsControl(status)
    if IsFear(status) or CONTROL_TYPES[StatusType(status) or ""] then return true end
    for _, w in ipairs(CONTROL_NAMES) do if string.find(status, w, 1, true) then return true end end
    return false
end

local function LoudFearRaw(s)
    local st = Ext.GetStat(s)
    if st == nil then return false end
    local kind = s:match("^(%a+)_") or ""
    local area = kind == "Shout" or kind == "Cone" or kind == "Quake" or kind == "Storm" or kind == "Zone"
        or (tonumber(st.AreaRadius) or 0) > 0 or (tonumber(st.ExplodeRadius) or 0) > 0
    if not area then return false end
    local statuses = Applied(st)
    local sub = tostring(st.ProjectileSkill or st.SpawnSkill or "")
    if sub ~= "" and sub ~= s then
        local sst = Ext.GetStat(sub)
        if sst ~= nil then for _, x in ipairs(Applied(sst)) do statuses[#statuses + 1] = x end end
    end
    for _, x in ipairs(statuses) do if IsFear(x) then return true end end
    local named = false
    for _, w in ipairs(LOUD_WORDS) do if string.find(s, w, 1, true) then named = true break end end
    if not named then return false end
    for _, x in ipairs(statuses) do if IsControl(x) then return true end end
    return false
end

local function LoudFear(s)
    if type(s) ~= "string" or string.find(s, "_SM_", 1, true) or string.find(s, "_SMS_", 1, true) then return false end
    local hit = loudCache[s]
    if hit == nil then
        local ok, res = pcall(LoudFearRaw, s)
        hit = ok and res == true
        loudCache[s] = hit
    end
    return hit
end
SM.LoudFear = LoudFear
-- Takes such cries off a risen shadow (its template's own, an old roster entry's, or one another mod just added).
function SM.Hush(g)
    local ok, list = pcall(function() return Ext.GetCharacter(g):GetSkills() end)
    if not ok or type(list) ~= "table" then return 0 end
    local n = 0
    for _, s in ipairs(list) do
        if LoudFear(s) then pcall(Osi.CharacterRemoveSkill, g, s) n = n + 1 end
    end
    return n
end

local function NativeSkills(corpse)
    local ch = Ext.GetCharacter(corpse)
    local ok, list = pcall(function() return ch:GetSkills() end)
    if not ok or type(list) ~= "table" then list = {} end
    local function pick(from)
        local out = {}
        for _, s in ipairs(from) do
            local keep = type(s) == "string" and s:match("^(%a+)_") ~= nil
            for _, bad in ipairs(NATIVE_SKIP) do if keep and string.find(s, bad, 1, true) then keep = false end end
            if keep and LoudFear(s) then keep = false end
            if keep and Ext.GetStat(s) ~= nil and #out < NATIVE_MAX then out[#out + 1] = s end
        end
        return out
    end
    local out = pick(list)
    if #out == 0 then  -- nothing usable of its own: the kin's abilities
        local tpl = Osi.GetTemplate(corpse) or ""
        for _, kin in ipairs(KIN_SKILLS) do
            if string.find(tpl, kin[1], 1, true) then out = pick(kin[2]) break end
        end
    end
    return #out > 0 and out or nil
end
SM.NativeSkills = NativeSkills

-- Sir Kael's arms (user note 2026-10-17: he fought bare-handed – summons of a template carry no equipment): the
-- Crimson Knight's sword and shield (their vanilla models), scaled to the Sovereign's level. Tagged SM_KAEL_GEAR and
-- removed when he leaves the field, so they never become loot.
local KAEL_GEAR = { "374cf6c2-3606-49a9-875b-be0adf103807", "60a82f10-ed3e-417f-b000-5b0a2099d129" }  -- bastard sword, paladin shield
local function Equipped(char, slot)
    local it = Osi.CharacterGetEquippedItem(char, slot)
    return it ~= nil and not string.find(it, "NULL_", 1, true)
end
local function ArmKael(summon, owner)
    if Equipped(summon, "Weapon") then return end
    local x, y, z = Osi.GetPosition(summon)
    for _, tpl in ipairs(KAEL_GEAR) do
        local it = Osi.CreateItemTemplateAtPosition(tpl, x, y, z)
        if it ~= nil then
            Osi.SetTag(it, "SM_KAEL_GEAR")
            pcall(Osi.ItemLevelUpTo, it, SM.Level(owner))
            Osi.ItemToInventory(it, summon, 1, 0, 0)
            Osi.CharacterEquipItem(summon, it)
        end
    end
end
-- Oddo's quill (rolled from its table at the Sovereign's level), removed with him like Kael's arms.
local function ArmOddo(summon, owner)
    -- the body's staff was just taken off, but in this tick the game still counts it equipped: check the tag, not the slot
    local w = Osi.CharacterGetEquippedItem(summon, "Weapon")
    if w ~= nil and not string.find(w, "NULL_", 1, true) and Osi.IsTagged(w, "SM_KAEL_GEAR") == 1 then return end
    local x, y, z = Osi.GetPosition(summon)
    local bag = Osi.CreateItemTemplateAtPosition("244deb74-a42b-44b3-94b1-a7fe3620b98e", x, y - 5, z)
    Osi.GenerateTreasure(bag, "ST_SM_OddoQuill", SM.Level(owner), owner)
    for _, it in ipairs(Ext.GetItem(bag):GetInventoryItems()) do
        Osi.NRD_ItemSetIdentified(it, 1)
        Osi.SetTag(it, "SM_KAEL_GEAR")  -- the tag of a shadow's own gear (removed when it leaves)
        Osi.ItemToInventory(it, summon, 1, 0, 0)
        Osi.CharacterEquipItem(summon, it)
    end
    Osi.ItemRemove(bag)
end
function SM.DisarmKael(g)
    for _, slot in ipairs({ "Weapon", "Shield" }) do
        local it = Osi.CharacterGetEquippedItem(g, slot)
        if it ~= nil and not string.find(it, "NULL_", 1, true) and Osi.IsTagged(it, "SM_KAEL_GEAR") == 1 then Osi.ItemRemove(it) end
    end
end

local function Dress(summon, owner, rec)
    if not rec.Manual then Osi.CharacterMakeNPC(summon) end  -- a summon is the player's until made an NPC
    if rec.Skills then  -- roster entries bound before 1.5.8 may still carry a fear cry
        local keep = {}
        for _, s in ipairs(rec.Skills) do if not LoudFear(s) then keep[#keep + 1] = s end end
        rec.Skills = #keep > 0 and keep or nil
    end
    for _, s in ipairs(rec.Skills or {}) do
        if Osi.CharacterHasSkill(summon, s) == 0 then pcall(Osi.CharacterAddSkill, summon, s, 0) end
    end
    SM.Hush(summon)
    Bind(summon, owner)
    Osi.SetTag(summon, "SM_SHADOW")
    if rec.Unique == "ODDO" then
        -- Oddo the Chronicler (Act1.lua): ink-stained, his own skills (SM_ODDO).
        Osi.ApplyStatus(summon, "SM_ODDO", -1.0, 1, owner)
        Osi.ApplyStatus(summon, "SM_ODDO_LOOK", -1.0, 1, owner)
        Osi.SetTag(summon, "SM_ODDO")
        -- the scribe's body came with a staff and its skill: off with it, his own quill instead
        local w = Osi.CharacterGetEquippedItem(summon, "Weapon")
        if w ~= nil and not string.find(w, "NULL_", 1, true) and Osi.IsTagged(w, "SM_KAEL_GEAR") == 0 then pcall(Osi.ItemRemove, w) end
        ArmOddo(summon, owner)
    elseif rec.Unique == "KAEL" then
        -- Sir Kael Orven: the only crimson shadow (SM_KAEL: crimson skin and flames, his own skills), called by name.
        Osi.ApplyStatus(summon, "SM_KAEL", -1.0, 1, owner)
        -- Crimson fog over the crimson shell: the cube-map tint alone was hardly visible (checked in game).
        Osi.ApplyStatus(summon, "SMSET_CRIMSON_LOOK", -1.0, 1, owner)
        Osi.SetTag(summon, "SM_KAEL")
        ArmKael(summon, owner)
        if SM.KaelRefresh then SM.KaelRefresh(summon) end  -- name, skills and memory of his stage (ShadowQuest.lua)
    else
        Osi.ApplyStatus(summon, rec.Elite and "SM_SHADOW_ELITE" or "SM_SHADOW", -1.0, 1, owner)
        Osi.ApplyStatus(summon, TYPE_STATUS[rec.Type or "KNIGHT"] or "SMT_KNIGHT", -1.0, 1, owner)
    end
    if SM.OrderMode and SM.OrderMode(owner) == "HOLD" then Osi.ApplyStatus(summon, "SM_HOLD", -1.0, 1, owner) end
    if SM.ApplyRank then SM.ApplyRank(summon, rec) end  -- veteran / named (Ranks.lua)
    pcall(Osi.CharacterSetCustomName, summon, SM.ShadowTitle(rec))
    if rec.Manual and SM.CleanBarSoon then SM.CleanBarSoon(summon) end  -- the staff's pin and others the body brought
    -- the strict code: own skills wait for an order (ShadowAI.lua); not a shadow the player steers (it is not on the
    -- field map yet, SM.IsManual would not see it, and CleanBar would drop its pins)
    if SM.ThreadApply and not rec.Manual then pcall(SM.ThreadApply, summon, owner) end
end

-- The statuses a risen shadow always carries (Dress above); Keep.lua puts back what something stripped.
local RANK_STATUS = { "SM_RANK_VETERAN", "SM_RANK_NAMED" }
function SM.ShadowStatuses(rec)
    local o
    if rec.Unique == "ODDO" then o = { "SM_ODDO", "SM_ODDO_LOOK" }
    elseif rec.Unique == "KAEL" then o = { "SM_KAEL", "SMSET_CRIMSON_LOOK" }
    else o = { rec.Elite and "SM_SHADOW_ELITE" or "SM_SHADOW", TYPE_STATUS[rec.Type or "KNIGHT"] or "SMT_KNIGHT" } end
    if RANK_STATUS[rec.Rank or 0] then o[#o + 1] = RANK_STATUS[rec.Rank] end
    return o
end

-- The engine scales a summon by its owner's level and Summoning only when it is created, so every shadow remembers
-- the power it rose with; stale ones are re-summoned (see UpdateStale).
local function Power(owner)
    local ch = Ext.GetCharacter(owner)
    return SM.Level(owner) .. ":" .. tostring(ch and ch.Stats and ch.Stats.Summoning or 0)
end

local function Stamps()
    local vars = SM.Vars()
    vars.Stamps = vars.Stamps or {}  -- [summonGuid] = Power(owner) at summon time
    return vars.Stamps
end

-- fx: effect to play where the shadow rises (FX_RISE, FX_EMERGE) or nil for none (silent re-summon).
local function Summon(owner, rec, x, y, z, fx)
    local lvl = SM.Level(owner)
    local summon = Osi.NRD_Summon(owner, rec.Template, x, y, z, LIFETIME, lvl, 0, 1)
    if summon == nil then
        SM.Log("NRD_Summon failed for", rec.Name, rec.Template)
        return nil
    end
    summon = SM.Guid(summon)
    if rec.NameHandle == nil then
        -- Older roster entries kept only the text: the fresh summon still carries its template's name handle.
        local _, handle = SM.DisplayName(summon)
        rec.NameHandle = handle
    end
    if rec.Type == nil then
        -- Roster entries from old mod versions have no type: read it from the risen body (its template's race tags).
        rec.Type = Classify(summon, nil)
        SM.Log("typed old roster entry", rec.Name, "->", rec.Type)
    end
    -- NRD_Summon may place the summon at the map origin; move it ourselves.
    local vx, vy, vz = Osi.FindValidPosition(x, y, z, 3.0, summon)
    Osi.TeleportToPosition(summon, vx or x, vy or y, vz or z, "", 0, 0)
    Dress(summon, owner, rec)
    -- Mass summons rise one by one with their own effect (SM.QueueReveal); a single bound shadow gets the big one.
    if fx == FX_EMERGE then SM.QueueReveal(summon)
    elseif fx then Osi.PlayEffectAtPosition(fx, vx or x, vy or y, vz or z) end
    ActiveMap(owner)[summon] = RecKey(rec)
    Stamps()[summon] = Power(owner)
    if SM.RefreshSets then pcall(SM.RefreshSets, owner) end  -- set bonuses of the Monarch reach the new shadow
    SM.Log("summoned", rec.Type, rec.Name, "lvl", lvl, "elite", tostring(rec.Elite), "->", summon)
    return summon
end

-- A shadow's strength for the call order and for who leaves a full army: the enemy's level, +5 for an elite, +3 for a
-- veteran and +6 for a named one (user decision 2026-10-20: seasoned shadows were lost behind fresh ones), +1 for
-- every 10 victories (Nexus request 1.5.7: the shadows with more victories should be called). Shown in «Смотр войска».
local RANK_POWER = { 3, 6 }
local KILLS_PER_POWER = 10
function SM.ShadowPower(rec)
    return (rec.Level or 0) + (rec.Elite and 5 or 0) + (RANK_POWER[rec.Rank or 0] or 0) + math.floor((rec.Kills or 0) / KILLS_PER_POWER)
end
function SM.SortRoster(roster)
    table.sort(roster, function(a, b) return SM.ShadowPower(a) > SM.ShadowPower(b) end)
end
-- The order «Войско теней» calls the army in: the vanguard (marked in «Смотр войска») always first, the strongest of
-- it first, then the rest by power. A new list; the roster stays as it is.
function SM.CallOrder(roster)
    local van, rest = {}, {}
    for _, rec in ipairs(roster) do
        if rec.Vanguard then van[#van + 1] = rec else rest[#rest + 1] = rec end
    end
    SM.SortRoster(van)
    SM.SortRoster(rest)
    for _, rec in ipairs(rest) do van[#van + 1] = rec end
    return van
end

local function AddToRoster(owner, rec)
    local vars = SM.Vars()
    local roster = vars.Shadows[owner] or {}
    RecKey(rec)
    roster[#roster + 1] = rec
    SM.SortRoster(roster)
    while #roster > MAX_ROSTER do
        -- the weakest leaves the army – one of the vanguard only when the whole army is vanguard
        local out = #roster
        for i = #roster, 1, -1 do if not roster[i].Vanguard then out = i break end end
        table.remove(roster, out)
    end
    vars.Shadows[owner] = roster
end
SM.AddToRoster = AddToRoster

local function OnArise(caster, corpse)
    local vars = SM.Vars()
    EnsureMonarch(caster)
    if not SM.Exists(corpse) or Osi.CharacterIsDead(corpse) ~= 1 then
        SM.Log("Arise: target is not a corpse", corpse)
        return
    end

    local fullTemplate = Osi.GetTemplate(corpse) or ""
    local template = SM.Guid(fullTemplate)
    -- NPCs with a dialog of our own (brother Korvin) rise from their plain base: a shadow from the dialog template
    -- stood idle in combat (checked in game 2026-10-18).
    if SM.ShadowBaseOf and SM.ShadowBaseOf[template] then template = SM.ShadowBaseOf[template] end
    local name, nameHandle = SM.DisplayName(corpse)
    local corpseLevel = SM.Level(corpse)
    local diff = corpseLevel - SM.Level(caster)
    local chance = 100
    if diff > 0 then
        chance = math.max(5, 100 - diff * FAIL_PER_LEVEL)
    end
    chance = math.min(100, chance + (SM.SetArise and SM.SetArise(caster) or 0))
    -- a story boss (the Brood Mother) is taken always: the 2nd shard and Sir Kael must not be lost to three bad rolls
    if Osi.IsTagged(corpse, "SM_NEST_QUEEN") == 1 then chance = 100 end

    local roll = math.random(1, 100)
    SM.Log("Arise", name, "lvl", corpseLevel, "template", fullTemplate, "chance", chance, "roll", roll)

    if roll > chance then
        local fails = (vars.Fails[corpse] or 0) + 1
        vars.Fails[corpse] = fails
        if fails >= MAX_FAILS then
            Osi.SetTag(corpse, "SM_EXTRACT_LOCKED")
            Osi.CharacterStatusText(caster, SM.T("lost"))
        else
            Osi.CharacterStatusText(caster, SM.T("resist", fails, MAX_FAILS))
        end
        return
    end

    Osi.SetTag(corpse, "SM_EXTRACTED")
    vars.Fails[corpse] = nil
    local rec = {
        Template = template,
        Name = name,
        NameHandle = nameHandle,
        Level = corpseLevel,
        Type = Classify(corpse, fullTemplate),
        Elite = diff >= ELITE_LEVELS or Osi.IsBoss(corpse) == 1 or Osi.IsTagged(corpse, "SM_ELITE_CORPSE") == 1,  -- the Brood Mother (Act2.lua)
        Boss = Osi.IsBoss(corpse) == 1 or nil,  -- weighs 3 under the strict code
        Skills = NativeSkills(corpse),
    }
    AddToRoster(caster, rec)
    if rec.Elite and SM.OnEliteBound then pcall(SM.OnEliteBound, caster, corpse) end  -- quest: a shard of memory may drop
    -- an echo of its past life: a trinket the shadow still held (act1.js LOOT)
    if rec.Elite and SM.Loot and math.random(100) <= SM.Loot.EchoChance then
        pcall(Osi.ItemTemplateAddTo, SM.Loot.Echoes[math.random(#SM.Loot.Echoes)], caster, 1, 1)
    end
    if SM.OnShadowBound then pcall(SM.OnShadowBound, caster) end  -- act 1: the merchant hears a quill (Act1.lua)
    Osi.CharacterStatusText(caster, SM.T("rise"))

    if FieldWeight(caster) + Weight(rec, caster) <= ArmyCap(caster) then
        local x, y, z = Osi.GetPosition(corpse)
        Summon(caster, rec, x, y, z, FX_RISE)
    else
        SM.Notify(caster, SM.T("joins", TypeName(rec.Type)))
    end
end

-- An army rises one shadow at a time: each is summoned at once (logic, positions) but hidden, then shown with its
-- effect every REVEAL_STEP ms. Reads as an army rising and spreads the effects over time (ten at once dropped the FPS).
local REVEAL_TIMER = "SM_ShadowReveal"
local REVEAL_STEP = 200
local revealQueue = {}

function SM.QueueReveal(g)
    Osi.SetVisible(g, 0)
    revealQueue[#revealQueue + 1] = g
    if #revealQueue == 1 then Osi.TimerLaunch(REVEAL_TIMER, 150) end  -- let the portal open first
end

local function RevealNext()
    local g = table.remove(revealQueue, 1)
    if g ~= nil and SM.Exists(g) then
        Osi.SetVisible(g, 1)
        Osi.PlayEffect(g, FX_EMERGE, "")
    end
    if #revealQueue > 0 then Osi.TimerLaunch(REVEAL_TIMER, REVEAL_STEP) end
end

-- room: places free on the field (the weight of the strict code; under the free code a count). A heavy shadow that
-- does not fit is passed over and a lighter one after it may still rise.
local function SummonFromRoster(caster, room, x, y, z)
    local roster = SM.Vars().Shadows[caster] or {}
    local onField = {}
    for g, key in pairs(ActiveMap(caster)) do onField[key] = true end
    local placed, used = 0, 0
    -- The vanguard (marked in «Смотр войска») rises first, then the strongest of the rest.
    for _, rec in ipairs(SM.CallOrder(roster)) do
        if used >= room then break end
        local w = Weight(rec, caster)
        if not onField[RecKey(rec)] and not rec.Lantern and used + w <= room then  -- rec.Lantern: held in Korvin's lantern (Act1.lua)
            local angle = (placed / math.max(room, 1)) * 2 * math.pi
            Summon(caster, rec, x + math.cos(angle) * 2.5, y, z + math.sin(angle) * 2.5, FX_EMERGE)
            placed = placed + 1
            used = used + w
        end
    end
    return placed
end

-- Shadows left behind (another floor, far away, stuck) are pulled back before new ones rise.
-- idle: only shadows out of combat (the follow watch: the Monarch drops out of combat for a moment between rounds,
-- and a shadow fighting on another level must not be pulled back to him then).
local function GatherStragglers(caster, idle)
    local x, y, z = Osi.GetPosition(caster)
    local moved = 0
    for i, g in ipairs(LiveShadows(caster)) do
        local sx, sy, sz = Osi.GetPosition(g)
        local far = sx == nil or (sx - x) ^ 2 + (sz - z) ^ 2 > 15 * 15 or math.abs(sy - y) > 2.5
        if far and idle and Osi.CharacterIsInCombat(g) == 1 then
            far = false
            if SM.AIDebug then SM.Log("AI straggler in combat kept", string.sub(g, 1, 8)) end
        end
        if far then
            local angle = (i / 8) * 2 * math.pi
            local vx, vy, vz = Osi.FindValidPosition(x + math.cos(angle) * 2, y, z + math.sin(angle) * 2, 3.0, g)
            Osi.TeleportToPosition(g, vx or x, vy or y, vz or z, "", 0, 0)
            moved = moved + 1
        end
        Bind(g, caster)
    end
    return moved
end

local function OnArmy(caster)
    EnsureMonarch(caster)
    local roster = SM.Vars().Shadows[caster] or {}
    if #roster == 0 then
        Osi.CharacterStatusText(caster, SM.T("armyEmpty"))
        return
    end
    local moved = GatherStragglers(caster)
    -- The vanguard always fights (Nexus request 1.5.7): with the field full, the weakest ordinary shadows on it make
    -- room for the vanguard ones still in the shadow.
    local map = ActiveMap(caster)
    local onField = {}
    for g, key in pairs(map) do if SM.IsAlive(g) then onField[key] = g end end
    local waiting = 0  -- the weight of the vanguard still in the shadow
    for _, rec in ipairs(roster) do
        if rec.Vanguard and not rec.Lantern and onField[RecKey(rec)] == nil then waiting = waiting + Weight(rec, caster) end
    end
    local over = waiting - (ArmyCap(caster) - FieldWeight(caster))
    if over > 0 then
        local order = SM.CallOrder(roster)
        for i = #order, 1, -1 do
            local rec = order[i]
            local g = onField[RecKey(rec)]
            if over > 0 and g ~= nil and not rec.Vanguard and rec.Unique == nil then
                SM.DismissOne(caster, g)
                over = over - Weight(rec, caster)
                SM.Log("army: makes room for the vanguard", rec.Name)
            end
        end
    end
    local free = ArmyCap(caster) - FieldWeight(caster)
    local x, y, z = Osi.GetPosition(caster)
    local placed = SummonFromRoster(caster, free, x, y, z)
    Osi.CharacterStatusText(caster, (placed + moved) == 0 and SM.T("allHere") or SM.T("riseAll"))
end

-- A shadow leaves the field. Never with the Sovereign as the killer: the engine then pays him experience for it
-- (Nexus bug, 1.5.0: ~850 XP per dismissed shadow).
local UNSUMMON_TIMER = "SM_UnsummonLater"
local unsummonLater = {}  -- [summon] = tries: summons the engine did not remove at once
function SM.Unsummon(g)
    SM.DisarmKael(g)  -- a shadow's own gear (Kael's arms, Oddo's quill) never becomes loot
    -- Removed, not killed: any death leaves a pool of blood – "Physical", "None", "Lifetime", even off stage (measured
    -- on the AI grid 2026-10-20, user report). A summon is a temporary character and goes away clean – but not every
    -- one stays temporary (Nexus bug 1.5.7: pools of blood and acid on recall; a summon with Temporary = false was
    -- ignored by RemoveTemporaryCharacter and the old fallback killed it), so it is marked temporary first.
    pcall(function() Ext.GetCharacter(g).Temporary = true end)
    pcall(Osi.RemoveTemporaryCharacter, g)
    if not (SM.Exists(g) and Osi.ObjectIsOnStage(g) == 1) then return end
    -- Still here: off the stage at once and removed again a moment later. Never killed (blood, acid).
    SM.Log("unsummon: not removed at once", string.sub(g, 1, 8))
    pcall(Osi.SetOnStage, g, 0)
    unsummonLater[g] = 0
    Osi.TimerLaunch(UNSUMMON_TIMER, 1000)
end
Ext.RegisterOsirisListener("TimerFinished", 1, "after", function(timer)
    if timer ~= UNSUMMON_TIMER then return end
    local again = false
    for g, tries in pairs(unsummonLater) do
        pcall(function() Ext.GetCharacter(g).Temporary = true end)
        pcall(Osi.RemoveTemporaryCharacter, g)
        if not SM.Exists(g) or tries >= 5 then
            unsummonLater[g] = nil
            if SM.Exists(g) then SM.Log("unsummon: left off stage", string.sub(g, 1, 8)) end
        else
            unsummonLater[g] = tries + 1
            again = true
        end
    end
    if again then Osi.TimerLaunch(UNSUMMON_TIMER, 1000) end
end)

-- No blood from a shadow's wounds either (the hit flag the game reads before making the surface).
Ext.RegisterListener("BeforeCharacterApplyDamage", function(target, attacker, hit, causeType)
    pcall(function()
        local g = target and target.MyGuid
        if g ~= nil and Osi.IsTagged(g, "SM_SHADOW") == 1 then hit.DontCreateBloodSurface = true end
    end)
end)

-- "Return to my shadow": every shadow on the field dissolves; the army keeps them all.
local function OnDismiss(caster)
    local live = LiveShadows(caster)
    for _, g in ipairs(live) do
        Osi.PlayEffect(g, FX_EMERGE, "")
        ActiveMap(caster)[g] = nil
        SM.Unsummon(g)
    end
    Osi.CharacterStatusText(caster, #live > 0 and SM.T("dismiss") or SM.T("alreadyHidden"))
end

local function OnRecall(caster)
    local x, y, z = Osi.GetPosition(caster)
    for i, g in ipairs(LiveShadows(caster)) do
        local angle = (i / 8) * 2 * math.pi
        local vx, vy, vz = Osi.FindValidPosition(x + math.cos(angle) * 2, y, z + math.sin(angle) * 2, 3.0, g)
        Osi.TeleportToPosition(g, vx or x, vy or y, vz or z, "", 0, 0)
        Osi.PlayEffect(g, FX_EMERGE, "")
    end
end

local function OnSacrifice(caster, shadow)
    if ActiveMap(caster)[shadow] == nil then return end
    ActiveMap(caster)[shadow] = nil
    SM.Unsummon(shadow)
    local ch = Ext.GetCharacter(caster)
    if ch ~= nil and ch.Stats ~= nil then
        local pct = (ch.Stats.CurrentVitality / math.max(ch.Stats.MaxVitality, 1)) * 100
        Osi.CharacterSetHitpointsPercentage(caster, math.min(100, pct + 40))
    end
    Osi.CharacterAddSourcePoints(caster, 1)
    Osi.CharacterStatusText(caster, SM.T("absorbed"))
end

-- After a map change summons are gone: raise the same number of shadows again next to their Monarch.
-- Army sizes taken the moment a map loads, before any timer prunes shadows that were lost on the way.
local armySize = {}

local function RememberArmies()
    armySize = {}
    for owner, map in pairs(SM.Vars().Active) do
        armySize[owner] = FieldWeight(owner, true)  -- places (the strict code's weight), not heads
    end
end

local function RestoreArmies()
    local vars = SM.Vars()
    for owner, map in pairs(vars.Active) do
        if SM.IsAlive(owner) then
            local before = math.max(FieldWeight(owner, true), armySize[owner] or 0)
            -- A shadow that missed the jump stays on the old map, still "alive" for a while; replace it now.
            local region = Osi.GetRegion(owner)
            for g, _ in pairs(map) do
                if SM.Exists(g) and Osi.GetRegion(g) ~= region then map[g] = nil end
            end
            local live = LiveShadows(owner)
            for _, g in ipairs(live) do
                Free(g)
                Bind(g, owner)
                Osi.SetVisible(g, 1)  -- saved halfway through a reveal
            end
            -- No cap here: right after a load the Summoning stat may not be recalculated yet.
            local missing = before - FieldWeight(owner)
            if missing > 0 then
                local x, y, z = Osi.GetPosition(owner)
                SummonFromRoster(owner, missing, x, y, z)
                SM.Log("restored", missing, "shadows for", owner)
            end
            EnsureMonarch(owner)
        end
    end
end

-- Lifetimes tick down in seconds even out of combat; keep topping them up.
local REFRESH_TIMER = "SM_ShadowRefresh"
local FOLLOW_TIMER = "SM_ShadowFollow"

-- Out of combat, shadows that fell behind (ladders, teleports, other floors) jump back to their Monarch.
-- (No CharacterFollowCharacter: a "follow" order can keep an NPC's combat turn from ever ending.)
-- A Sovereign out of the party (a companion left on the Lady Vengeance) takes his shadows into the shadow: following
-- him they stood on his very spot and the player could not click him to talk (Nexus report 1.5.8, Fane).
local function LeftParty(owner)
    -- (a dismissed companion stays a player character: only party membership changes, checked in game)
    return Osi.CharacterIsPartyMember(owner) ~= 1 and SM.Guid(Osi.CharacterGetHostCharacter() or "") ~= owner
end

local function FollowWatch()
    for owner, _ in pairs(SM.Vars().Active) do
        if SM.Exists(owner) and LeftParty(owner) then
            local map = ActiveMap(owner)
            for _, g in ipairs(LiveShadows(owner)) do
                map[g] = nil
                SM.Unsummon(g)
            end
        elseif SM.IsAlive(owner) and Osi.CharacterIsInCombat(owner) == 0 then
            GatherStragglers(owner, true)
            for _, g in ipairs(LiveShadows(owner)) do
                if Osi.CharacterIsInCombat(g) == 0 then
                    local x, _, z = Osi.GetPosition(owner)
                    local sx, _, sz = Osi.GetPosition(g)
                    if sx and (sx - x) ^ 2 + (sz - z) ^ 2 > 4 * 4 then
                        Osi.CharacterMoveTo(g, owner, 1, "", 0)
                    end
                end
            end
        end
    end
end
-- Out of combat, shadows summoned at a lower level or Summoning than their Monarch has now rise again in place,
-- keeping their health percentage (bug: Summoning 1 -> 6 left the shadows on the field at their old stats).
local function UpdateStale()
    local stamps = Stamps()
    for owner, map in pairs(SM.Vars().Active) do
        if SM.Exists(owner) and Osi.CharacterIsInCombat(owner) == 0 then
            local power = Power(owner)
            local roster = SM.Vars().Shadows[owner] or {}
            for _, g in ipairs(LiveShadows(owner)) do
                if stamps[g] ~= power and Osi.CharacterIsInCombat(g) == 0 then
                    local key = map[g]
                    local rec
                    for _, r in ipairs(roster) do
                        if RecKey(r) == key then rec = r end
                    end
                    if rec ~= nil then
                        local x, y, z = Osi.GetPosition(g)
                        local ch = Ext.GetCharacter(g)
                        local pct = 100
                        if ch ~= nil and ch.Stats ~= nil then
                            pct = math.max(1, ch.Stats.CurrentVitality / math.max(ch.Stats.MaxVitality, 1) * 100)
                        end
                        map[g] = nil
                        stamps[g] = nil
                        SM.Unsummon(g)
                        local fresh = Summon(owner, rec, x, y, z, nil)
                        if fresh ~= nil then Osi.CharacterSetHitpointsPercentage(fresh, pct) end
                        SM.Log("shadow updated to", power, rec.Name)
                    else
                        stamps[g] = power  -- not from the roster (old save): leave it as it is
                    end
                end
            end
        end
    end
end

local RESTORE_TIMER = "SM_ShadowRestore"

local function RefreshLifetimes()
    for owner, _ in pairs(SM.Vars().Active) do
        for _, g in ipairs(LiveShadows(owner)) do
            local ch = Ext.GetCharacter(g)
            if ch ~= nil then
                pcall(function() ch.LifeTime = LIFETIME end)
            end
        end
    end
end

Ext.RegisterOsirisListener("TimerFinished", 1, "after", function(timer)
    if timer == REFRESH_TIMER then
        pcall(RefreshLifetimes)
        Osi.TimerLaunch(REFRESH_TIMER, 60000)
    elseif timer == FOLLOW_TIMER then
        local ok, err = pcall(FollowWatch)
        if not ok then SM.Log("follow error:", err) end
        ok, err = pcall(UpdateStale)
        if not ok then SM.Log("update error:", err) end
        Osi.TimerLaunch(FOLLOW_TIMER, 2000)
    elseif timer == REVEAL_TIMER then
        local ok, err = pcall(RevealNext)
        if not ok then SM.Log("reveal error:", err) end
    elseif timer == RESTORE_TIMER then
        local ok, err = pcall(RestoreArmies)
        if not ok then SM.Log("restore error:", err) end
        armySize = {}
    end
end)

Ext.RegisterOsirisListener("GameStarted", 2, "after", function()
    pcall(RememberArmies)
    Osi.TimerLaunch(REFRESH_TIMER, 60000)
    Osi.TimerLaunch(RESTORE_TIMER, 2000)
    Osi.TimerLaunch(FOLLOW_TIMER, 4000)
    for _, g in pairs(Ext.GetAllCharacters()) do
        local ch = Ext.GetCharacter(g)
        if ch ~= nil and ch.IsPlayer and Osi.CharacterHasSkill(g, SKILL_ARISE) == 1 then
            -- Re-apply on every load: a status instance saved by an older mod version keeps stale boosts
            -- (the summon cap silently drops back to 1).
            SM.GrantUtility(g)
            Osi.RemoveStatus(g, "SM_MONARCH")
            Osi.ApplyStatus(g, "SM_MONARCH", -1.0, 1, g)
        end
    end
end)

-- A shadow the player steers keeps only its own skills on the bar (user report 1.5.8: Oddo showed the staff shot of
-- the scribe's body – the engine pins the body's skills, the staff's among them, when the summon becomes the player's,
-- and taking the staff off leaves the pin). Pins of skills it does not have are cleared: on rising, a moment later
-- (the engine fills the bar after the summon), on its turn and on a load (saves made before 1.5.8).
local BAR_SLOTS = 145
local BAR_TIMER = "SM_BarClean"
local barLater = {}
function SM.CleanBar(g)
    local ch = Ext.GetCharacter(g)
    if ch == nil or not ch.IsPlayer then return 0 end
    local known = {}
    local ok, list = pcall(function() return ch:GetSkills() end)
    if not ok or type(list) ~= "table" then return 0 end
    for _, s in ipairs(list) do known[s] = true end
    local n, names = 0, {}
    for slot = 0, BAR_SLOTS - 1 do
        local okq, s = pcall(Osi.NRD_SkillBarGetSkill, g, slot)
        if okq and type(s) == "string" and s ~= "" and not known[s] then
            pcall(Osi.NRD_SkillBarClear, g, slot)
            n = n + 1
            names[#names + 1] = s
        end
    end
    if n > 0 then SM.Log("bar: cleared", table.concat(names, ","), "of", string.sub(g, 1, 8)) end
    return n
end
local function CleanBarSoon(g)
    barLater[g] = true
    Osi.TimerCancel(BAR_TIMER)
    Osi.TimerLaunch(BAR_TIMER, 1500)
end
SM.CleanBarSoon = CleanBarSoon
Ext.RegisterOsirisListener("TimerFinished", 1, "after", function(timer)
    if timer ~= BAR_TIMER then return end
    for g in pairs(barLater) do if SM.Exists(g) then pcall(SM.CleanBar, g) end end
    barLater = {}
end)
Ext.RegisterOsirisListener("GameStarted", 2, "after", function()
    for _, g in pairs(Ext.GetAllCharacters()) do
        g = SM.Guid(g)
        if Osi.IsTagged(g, "SM_SHADOW") == 1 then pcall(SM.CleanBar, g) end
    end
end)

-- A shadow's turn: make sure it is still free to act and walk (the flag may come back after a reload).
Ext.RegisterOsirisListener("ObjectTurnStarted", 1, "before", function(obj)
    local g = SM.Guid(obj)
    if Osi.IsTagged(g, "SM_SHADOW") == 1 then
        Free(g)
        pcall(SM.CleanBar, g)
        local n = SM.Hush(g)  -- a fear cry another mod handed it when the fight began
        if n > 0 then SM.Log("hushed", n, "fear cries of", string.sub(g, 1, 8)) end
        if SM.ThreadTurn then pcall(SM.ThreadTurn, g) end  -- the strict code (ShadowAI.lua)
    end
end)

Ext.RegisterOsirisListener("CharacterLearnedSkill", 2, "after", function(char, skill)
    if skill == SKILL_ARISE then
        EnsureMonarch(SM.Guid(char))
        SM.GrantUtility(SM.Guid(char))
    end
end)

local function Guarded(name, fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then SM.Log(name .. " error:", err) end
end

Ext.RegisterOsirisListener("CharacterUsedSkillOnTarget", 5, "after", function(char, target, skill)
    if skill == SKILL_ARISE then
        Guarded("Arise", OnArise, SM.Guid(char), SM.Guid(target))
    elseif skill == SKILL_SACRIFICE then
        Guarded("Sacrifice", OnSacrifice, SM.Guid(char), SM.Guid(target))
    end
end)

-- «Затмение»: the stats give SM_ECLIPSE to allies in 13 m; enemies there are blinded for 2 turns (ultimate: no save).
local SKILL_ECLIPSE = "Shout_SM_Eclipse"
local function OnEclipse(caster)
    local n = 0
    for _, g in pairs(Ext.GetAllCharacters()) do
        if Osi.CharacterIsDead(g) == 0 and Osi.CharacterIsEnemy(caster, g) == 1 and Osi.GetDistanceTo(g, caster) <= 13 then
            Osi.ApplyStatus(g, "BLIND", 12.0, 1, caster)
            n = n + 1
        end
    end
    SM.Log("Eclipse blinded", n)
end

Ext.RegisterOsirisListener("SkillCast", 4, "after", function(char, skill)
    if skill == SKILL_ARMY then
        Guarded("Army", OnArmy, SM.Guid(char))
    elseif skill == SKILL_RECALL then
        Guarded("Recall", OnRecall, SM.Guid(char))
    elseif skill == SKILL_DISMISS then
        Guarded("Dismiss", OnDismiss, SM.Guid(char))
    elseif skill == SKILL_ORDER then
        Guarded("Order", SM.CycleOrder, SM.Guid(char))
    elseif skill == SKILL_ECLIPSE then
        Guarded("Eclipse", OnEclipse, SM.Guid(char))
    end
end)

-- The Monarch and the army record of a shadow on the field (nil for anything else).
function SM.RecOf(g)
    local vars = SM.Vars()
    for owner, map in pairs(vars.Active) do
        local key = map[g]
        if key ~= nil then
            for _, rec in ipairs(vars.Shadows[owner] or {}) do
                if rec.Key == key then return owner, rec end
            end
        end
    end
    return nil, nil
end

-- A story shadow the player chose to steer himself (rec.Manual): no AI, stays player-controlled.
function SM.IsManual(g)
    local _, rec = SM.RecOf(g)
    return rec ~= nil and rec.Manual == true
end

-- Which Monarch owns this shadow and what type it is (for ShadowAI).
function SM.ShadowRole(g)
    local vars = SM.Vars()
    for owner, map in pairs(vars.Active) do
        local key = map[g]
        if key ~= nil then
            for _, rec in ipairs(vars.Shadows[owner] or {}) do
                if rec.Key == key then return { Type = rec.Type or "KNIGHT", Owner = owner, Unique = rec.Unique } end
            end
            return { Type = "KNIGHT", Owner = owner }
        end
    end
    return nil
end

SM.DebugArise = OnArise
SM.DebugArmy = OnArmy
SM.DebugRecall = OnRecall
SM.LiveShadows = LiveShadows
SM.Classify = Classify

-- When the Monarch sneaks, his shadows melt into the dark: NPCs cannot sneak, so they turn invisible instead
-- (the vanilla status breaks on their own actions) and reappear when he stops sneaking.
local function HideArmy(owner, hide)
    for _, g in ipairs(LiveShadows(owner)) do
        if hide then
            if Osi.CharacterIsInCombat(g) == 0 then Osi.ApplyStatus(g, "INVISIBLE", -1.0, 1, owner) end
        else
            Osi.RemoveStatus(g, "INVISIBLE")
        end
    end
    SM.Log("SNEAK army", hide and "hidden" or "shown")
end

Ext.RegisterOsirisListener("CharacterStatusApplied", 3, "after", function(char, status)
    if status ~= "SNEAKING" then return end
    local g = SM.Guid(char)
    if SM.Vars().Active[g] ~= nil then pcall(HideArmy, g, true) end
end)

Ext.RegisterOsirisListener("CharacterStatusRemoved", 3, "after", function(char, status)
    if status ~= "SNEAKING" then return end
    local g = SM.Guid(char)
    if SM.Vars().Active[g] ~= nil then pcall(HideArmy, g, false) end
end)

-- Army orders, cycled by "Order the Army": ATTACK (default) -> DEFEND -> HOLD. The mode is shown as a status on the
-- Monarch; under HOLD every shadow carries SM_HOLD (no movement), the AI reads the mode (ShadowAI.lua).
local ORDERS = { "ATTACK", "DEFEND", "HOLD" }
local ORDER_STATUS = { DEFEND = "SM_ORDER_DEFEND", HOLD = "SM_ORDER_HOLD" }
SM.ORDER_STATUS = ORDER_STATUS  -- the order's icon on the Sovereign (Keep.lua)

function SM.OrderMode(owner)
    local vars = SM.Vars()
    vars.Order = vars.Order or {}
    return vars.Order[owner] or "ATTACK"
end

local function ApplyOrder(owner, mode)
    for m, st in pairs(ORDER_STATUS) do
        if m == mode then Osi.ApplyStatus(owner, st, -1.0, 1, owner) else Osi.RemoveStatus(owner, st) end
    end
    for _, g in ipairs(LiveShadows(owner)) do
        if mode == "HOLD" then Osi.ApplyStatus(g, "SM_HOLD", -1.0, 1, owner) else Osi.RemoveStatus(g, "SM_HOLD") end
    end
end

function SM.CycleOrder(owner)
    local mode = SM.OrderMode(owner)
    for i, m in ipairs(ORDERS) do
        if m == mode then mode = ORDERS[i % #ORDERS + 1] break end
    end
    SM.Vars().Order[owner] = mode
    ApplyOrder(owner, mode)
    Osi.CharacterStatusText(owner, SM.T("order_" .. mode))
    SM.Log("order", mode)
end
SM.Army = OnArmy
SM.Dismiss = OnDismiss

-- For «Смотр войска» (ArmyMenu.lua): the army in roster order with the summon on the field, if any.
function SM.ArmyList(owner)
    local field = {}
    for g, key in pairs(ActiveMap(owner)) do
        if SM.IsAlive(g) then field[key] = g end
    end
    local list = {}
    for _, rec in ipairs(SM.Vars().Shadows[owner] or {}) do
        list[#list + 1] = { Rec = rec, Summon = field[RecKey(rec)] }
    end
    return list
end

function SM.ShadowTitle(rec)
    if rec.Unique == "KAEL" then return SM.KaelName and SM.KaelName() or SM.T("kael") end
    if rec.Unique == "ODDO" then return SM.T("oddo") end
    local base = TypeName(rec.Type)
    -- Ranks (Ranks.lua): a named shadow is called by its past-life name, a veteran gets the mark.
    if rec.Rank == 2 and SM.RankName then
        local title = SM.T("rank_named", SM.RankName(rec), base)
        return rec.Elite and SM.T("elite", title) or title
    end
    if rec.Rank == 1 then base = SM.T("rank_vet", base) end
    local title = rec.Elite and SM.T("elite", base) or base
    return title .. " (" .. SM.RecName(rec) .. ")"
end

-- One chosen shadow rises next to its Monarch (false when the army is at its cap). force: a story shadow the story
-- needs on the field (Oddo after the lantern, Kael joining) rises even when the will cannot hold its weight.
function SM.SummonOne(owner, rec, force)
    if rec.Lantern then return false end  -- held in Korvin's lantern (Act1.lua)
    if not force and FieldWeight(owner) + Weight(rec, owner) > ArmyCap(owner) then return false end
    local x, y, z = Osi.GetPosition(owner)
    local a = math.random() * 2 * math.pi
    Summon(owner, rec, x + math.cos(a) * 2.5, y, z + math.sin(a) * 2.5, FX_EMERGE)
    return true
end

-- One chosen shadow returns into the Monarch's shadow; the army keeps it.
function SM.DismissOne(owner, g)
    if ActiveMap(owner)[g] == nil then return end
    Osi.PlayEffect(g, FX_EMERGE, "")
    ActiveMap(owner)[g] = nil
    SM.Unsummon(g)
end

-- A shadow leaves the army for good (from the field too): the player frees a place for a better one.
function SM.Banish(owner, rec)
    local key = RecKey(rec)
    for g, k in pairs(ActiveMap(owner)) do
        if k == key and SM.IsAlive(g) then SM.DismissOne(owner, g) end
    end
    local roster = SM.Vars().Shadows[owner] or {}
    for i = #roster, 1, -1 do
        if RecKey(roster[i]) == key then table.remove(roster, i) end
    end
    SM.Log("banished", rec.Name)
end

-- Room for one more shadow (Act1.lua: the freed chronicler must stand on the field): the weakest ordinary shadows on
-- the field step back into the shadow until rec fits (under the strict code it may need two or three of them; other
-- story shadows stay, and when they alone fill the will the caller raises rec with SummonOne(..., force)).
function SM.MakeRoom(owner, rec)
    local order = SM.CallOrder(SM.Vars().Shadows[owner] or {})
    local field = {}
    for g, key in pairs(ActiveMap(owner)) do if SM.IsAlive(g) then field[key] = g end end
    for i = #order, 1, -1 do
        if FieldWeight(owner) + Weight(rec, owner) <= ArmyCap(owner) then return end
        local r = order[i]
        local g = field[RecKey(r)]
        if g ~= nil and r ~= rec and r.Unique == nil then SM.DismissOne(owner, g) end
    end
end

-- Under the strict code the field may weigh more than the will holds (shadows called under the free code): the army is
-- kept as «Войско теней» would call it – the vanguard, the story shadows, then by power – and whoever no longer fits
-- steps back into the shadow (the heavy ones first only when they come last in that order). Returns how many left.
function SM.TrimToWeight(owner)
    local roster = SM.Vars().Shadows[owner] or {}
    local field = {}
    for g, key in pairs(ActiveMap(owner)) do if SM.IsAlive(g) then field[key] = g end end
    local keep = {}
    for _, rec in ipairs(SM.CallOrder(roster)) do
        if rec.Vanguard then keep[#keep + 1] = rec end
    end
    for _, rec in ipairs(SM.CallOrder(roster)) do
        if not rec.Vanguard and rec.Unique ~= nil then keep[#keep + 1] = rec end
    end
    for _, rec in ipairs(SM.CallOrder(roster)) do
        if not rec.Vanguard and rec.Unique == nil then keep[#keep + 1] = rec end
    end
    local cap, used, out = ArmyCap(owner), 0, 0
    for _, rec in ipairs(keep) do
        local g = field[RecKey(rec)]
        if g ~= nil then
            local w = Weight(rec, owner)
            if used + w <= cap then
                used = used + w
            else
                SM.DismissOne(owner, g)
                out = out + 1
                SM.Log("ustav: over the will, to the reserve", rec.Name, "weight", w)
            end
        end
    end
    return out
end

-- «Устав» switched in «Смотр войска» (never in combat): the strict code trims the field to the weight and withholds the
-- shadows' own skills (ShadowAI.lua SM.ThreadApply); the free code gives them back.
function SM.SetUstav(owner, mode)
    local vars = SM.Vars()
    vars.Ustav = mode
    local out = 0
    for o, _ in pairs(vars.Active) do
        if mode == "strict" and SM.Exists(o) then out = out + SM.TrimToWeight(o) end
        for _, g in ipairs(LiveShadows(o)) do if SM.ThreadApply then pcall(SM.ThreadApply, g, o) end end
    end
    SM.Log("ustav set", mode, "to the reserve", out)
    return out
end
