-- Gear set bonuses. Count the equipped pieces of every set (SM.Sets from Generated.lua, defined in tools/gengear.js)
-- and keep ONE status per set: SMSET_<KEY>_<count> on the wearer, SMSET_<KEY>_<count>_S on each of his live shadows
-- (each holds the boosts of every bonus reached with that many pieces, tools/gengear.js SET_STATUSES). Equal icons in
-- a row were the user's note 2026-10-23: lower counts, the look and the flame (no icon now) never show beside it.
-- Lua-only effects are read by Shadows.lua: SM.SetArise (extraction chance) and SM.SetArmy (army limit).

local SLOTS = { "Helmet", "Breast", "Gloves", "Leggings", "Boots", "Belt", "Amulet", "Ring", "Ring2", "Weapon", "Shield" }

-- Character creation dresses the hero in "<piece>_Preview" copies without boosts (their stats were counted into the
-- points to distribute – user note 2026-10-15). They count only for the set's look (forLook), never for bonuses.
local function Worn(char, forLook)
    local have = {}
    for _, slot in ipairs(SLOTS) do
        local item = Osi.CharacterGetEquippedItem(char, slot)
        if item ~= nil and not string.find(item, "NULL_", 1, true) then
            local it = Ext.GetItem(item)
            local id = it and it.StatsId
            if id ~= nil then
                local base = string.match(id, "^(.+)_Preview$")
                if base == nil then have[id] = true elseif forLook then have[base] = true end
            end
        end
    end
    return have
end

-- Every bonus the character has reached: { { Set = set, N = n, Bonus = bonus }, ... }.
local function Reached(char)
    local have = Worn(char)
    local out = {}
    for _, set in ipairs(SM.Sets or {}) do
        local count = 0
        for _, p in ipairs(set.Pieces) do
            if have[p] then count = count + 1 end
        end
        for n, b in pairs(set.Bonus) do
            out[#out + 1] = { Set = set, N = n, Bonus = b, On = count >= n }
        end
    end
    return out
end

local function Keep(target, status, on, source)
    local has = Osi.HasActiveStatus(target, status) == 1
    if on and not has then
        Osi.ApplyStatus(target, status, -1.0, 1, source)
    elseif not on and has then
        Osi.RemoveStatus(target, status)
    end
end

-- The set's own look (SMSET_<KEY>_LOOK: a material overlay on the armour) for the set with the most pieces worn,
-- from 2 pieces on; one look at a time so overlays never stack. The full set adds SMSET_<KEY>_FULL (flame aura).
local LOOK_FROM = 2
local creationFx = {}  -- [char] = { fx, handle } of the loop aura shown in character creation
local creationRetry = {}  -- [char] = true while a delayed restart is pending
local CREATION_TIMER = "SM_SetCreationAura"
local CREATION_FX = { DUSK = "SM_FX_SetDusk", CRIMSON = "SM_FX_SetCrimson", SWARM = "SM_FX_SetSwarm", SOVEREIGN = "SM_FX_SetSovereign" }

local function RefreshLook(char)
    local have = Worn(char, true)
    local best, bestCount = nil, LOOK_FROM - 1
    for _, set in ipairs(SM.Sets or {}) do
        local count = 0
        for _, p in ipairs(set.Pieces) do
            if have[p] then count = count + 1 end
        end
        if count > bestCount then best, bestCount = set, count end
    end
    local full = nil
    for _, set in ipairs(SM.Sets or {}) do
        local isFull = set == best and bestCount >= #set.Pieces
        if isFull then full = set end
        Keep(char, "SMSET_" .. set.Key .. "_LOOK", set == best, char)
        Keep(char, "SMSET_" .. set.Key .. "_FULL", isFull, char)  -- full-set aura
    end
    -- Character creation does not draw status visuals: there the full-set aura plays as a plain loop effect instead.
    local ch = Ext.GetCharacter(char)
    local inCreation = ch ~= nil and string.find(tostring(ch.CurrentLevel), "Character_Creation", 1, true) ~= nil
    local want = (inCreation and full) and CREATION_FX[full.Key] or nil
    -- Switching origin or preset rebuilds the model and drops the effect: restart it on every refresh, and once more a
    -- moment later (the equip events come before the new model is ready).
    local cur = creationFx[char]
    if cur ~= nil then
        pcall(Osi.StopLoopEffect, cur.handle)
        creationFx[char] = nil
    end
    if want ~= nil then
        creationFx[char] = { fx = want, handle = Osi.PlayLoopEffect(char, want, "Dummy_BodyFX") }
    end
    if inCreation and not creationRetry[char] then
        creationRetry[char] = true
        Osi.TimerLaunch(CREATION_TIMER, 1200)
    end
end

-- Changing gender or race in character creation rebuilds the model without any equip event, so the creation aura was
-- lost until the preset was switched back and forth (user note 2026-10-15). Watch the look and restart the aura.
local creationSig = {}
local function LookSig(char)
    local ch = Ext.GetCharacter(char)
    if ch == nil then return "" end
    local male, race = "?", "?"
    pcall(function() male = tostring(ch.PlayerCustomData.IsMale) end)
    pcall(function() race = tostring(ch.PlayerCustomData.Race) end)
    return male .. "/" .. race
end
function SM.WatchCreationLook()
    for char, _ in pairs(creationFx) do
        local sig = LookSig(char)
        if creationSig[char] ~= nil and creationSig[char] ~= sig then
            SM.Log("creation look changed", creationSig[char], "->", sig)
            RefreshLook(char)
        end
        creationSig[char] = sig
    end
end

-- Pieces of each set the character wears: { [key] = count }.
local function Counts(char)
    local have = Worn(char)
    local out = {}
    for _, set in ipairs(SM.Sets or {}) do
        local count = 0
        for _, p in ipairs(set.Pieces) do
            if have[p] then count = count + 1 end
        end
        out[set.Key] = count
    end
    return out
end

-- The set status (wearer or "_S" shadow) the target carries now: its piece count, or nil.
local function HeldCount(target, set, suffix)
    for c = (suffix == "_S" and set.ShadowFrom or set.From), #set.Pieces do
        if Osi.HasActiveStatus(target, "SMSET_" .. set.Key .. "_" .. c .. suffix) == 1 then return c end
    end
    return nil
end

-- Keeps only SMSET_<KEY>_<count><suffix> (none below the first count). force: apply the kept one again (load).
local function KeepOne(target, set, suffix, count, source, force)
    local from = suffix == "_S" and set.ShadowFrom or set.From
    for c = from, #set.Pieces do
        local id = "SMSET_" .. set.Key .. "_" .. c .. suffix
        if force and c == count then Osi.ApplyStatus(target, id, -1.0, 1, source) else Keep(target, id, c == count, source) end
    end
end

function SM.RefreshSets(char, force)
    if not SM.Exists(char) then return end
    RefreshLook(char)
    local shadows = SM.LiveShadows and SM.LiveShadows(char) or {}
    local counts = Counts(char)
    for _, set in ipairs(SM.Sets or {}) do
        local n = counts[set.Key]
        KeepOne(char, set, "", n, char, force)
        for _, g in ipairs(shadows) do KeepOne(g, set, "_S", n, char, force) end
    end
end
function SM.SetCounts(char) return Counts(char) end  -- dev: pieces worn per set

local function Sum(char, field)
    local total = 0
    for _, r in ipairs(Reached(char)) do
        if r.On then total = total + (r.Bonus[field] or 0) end
    end
    return total
end

function SM.SetArise(char) return Sum(char, "Arise") end
function SM.SetArmy(char) return Sum(char, "Army") end

local function Guarded(char, force)
    local ok, err = pcall(SM.RefreshSets, SM.Guid(char), force)
    if not ok then SM.Log("set bonus error:", err) end
end

local function OnEquipChange(item, char)
    if Osi.CharacterIsPlayer(char) == 1 then Guarded(char) end
end

Ext.RegisterOsirisListener("ItemEquipped", 2, "after", OnEquipChange)
Ext.RegisterOsirisListener("ItemUnEquipped", 2, "after", OnEquipChange)

-- On-hit set effects: a shadow carrying SMSET_<KEY>_<n>_S rolls the bonus's OnHit statuses on what it hits.
-- Damage over time and surfaces don't count (a poison tick would otherwise keep re-poisoning). NRD_OnHit never fired
-- for shadow hits, so this hooks BeforeCharacterApplyDamage; the statuses are applied by the aura pulse (<= 2 s later):
-- a TimerLaunch made inside the damage hook never fired.
local NOT_A_HIT = { StatusTick = true, StatusEnter = true, SurfaceMove = true, SurfaceCreate = true, SurfaceStatus = true }
local pending = {}

local function GuidOf(obj)
    if obj == nil then return nil end
    local ok, g = pcall(function() return obj.MyGuid end)
    if ok and g ~= nil then return g end
    ok, g = pcall(function() return obj.Character.MyGuid end)
    if ok then return g end
    return nil
end

-- «Клинок первого Повелителя»: its wielder's weapon hits crack armour (SM_SHATTERED, 2 turns) with 25% chance.
local FIRST_BLADE = "WPN_SM_FirstBlade"
local FIRST_BLADE_CHANCE = 25
local function WieldsFirstBlade(char)
    local w = Osi.CharacterGetEquippedItem(char, "Weapon")
    local item = w and Ext.GetItem(w)
    return item ~= nil and item.StatsId == FIRST_BLADE
end

local function OnHit(target, attacker, causeType, withWeapon)
    if target == nil or attacker == nil then return end
    if NOT_A_HIT[causeType] then return end
    if Osi.IsTagged(attacker, "SM_SHADOW") ~= 1 then
        if withWeapon and target ~= attacker and WieldsFirstBlade(attacker) and math.random(1, 100) <= FIRST_BLADE_CHANCE then
            pending[#pending + 1] = { target, "SM_SHATTERED", 12.0, attacker }
        end
        return
    end
    for _, set in ipairs(SM.Sets or {}) do
        for n, b in pairs(set.Bonus) do
            local held = #b.OnHit > 0 and HeldCount(attacker, set, "_S")
            if held and held >= n then
                for _, h in ipairs(b.OnHit) do
                    if math.random(1, 100) <= h.Chance then pending[#pending + 1] = { target, h.Status, h.Seconds, attacker } end
                end
            end
        end
    end
end

Ext.RegisterListener("BeforeCharacterApplyDamage", function(target, attacker, hit, causeType)
    -- The target arrives as an esv::Character, the attacker as its stats object (CDivinityStats_Character).
    local ok, err = pcall(function()
        local withWeapon = false
        pcall(function() withWeapon = hit.HitWithWeapon == true end)
        OnHit(GuidOf(target), GuidOf(attacker), tostring(causeType), withWeapon)
    end)
    if not ok then SM.Log("set on-hit error:", err) end
end)

function SM.SetOnHitPending() return #pending end  -- dev: queued on-hit statuses

local function ApplyPending()
    local list = pending
    pending = {}
    for _, p in ipairs(list) do
        if SM.IsAlive(p[1]) and SM.Hurtable(p[1]) then
            Osi.ApplyStatus(p[1], p[2], p[3], 0, p[4])
        end
    end
end

-- Auras: every AURA_MS, enemies within the radius of a wearer of SMSET_<KEY>_<n> get SMSET_<KEY>_<n>_AURA for a few
-- seconds, so it fades soon after they leave the radius or the set is taken off.
local AURA_TIMER = "SM_SetAura"
local AURA_MS = 2000
local AURA_SECONDS = 6.0

local function PulseAuras()
    local all = Ext.GetAllCharacters()
    local wearers = {}
    for _, c in pairs(all) do
        local ch = Ext.GetCharacter(c)
        if ch ~= nil and ch.IsPlayer then
            local g = SM.Guid(c)
            for _, set in ipairs(SM.Sets or {}) do
                local held = nil
                for n, b in pairs(set.Bonus) do
                    if b.Aura > 0 then
                        held = held or HeldCount(g, set, "") or 0
                        if held >= n then wearers[#wearers + 1] = { g, "SMSET_" .. set.Key .. "_" .. n .. "_AURA", b.Aura } end
                    end
                end
            end
        end
    end
    -- Timed statuses on NPCs did not run out of combat (still there after 20 s), so leaving the radius removes it here.
    local auraIds = {}
    for _, set in ipairs(SM.Sets or {}) do
        for n, b in pairs(set.Bonus) do
            if b.Aura > 0 then auraIds[#auraIds + 1] = "SMSET_" .. set.Key .. "_" .. n .. "_AURA" end
        end
    end
    for _, c in pairs(all) do
        local g = SM.Guid(c)
        if Osi.CharacterIsDead(g) == 0 then
            local inside = {}
            for _, w in ipairs(wearers) do
                if Osi.CharacterIsEnemy(g, w[1]) == 1 and Osi.GetDistanceTo(g, w[1]) <= w[3] then
                    Osi.ApplyStatus(g, w[2], AURA_SECONDS, 1, w[1])
                    inside[w[2]] = true
                end
            end
            for _, id in ipairs(auraIds) do
                if not inside[id] and Osi.HasActiveStatus(g, id) == 1 then Osi.RemoveStatus(g, id) end
            end
        end
    end
end

Ext.RegisterOsirisListener("TimerFinished", 1, "after", function(timer)
    if timer == CREATION_TIMER then
        local chars = creationRetry
        creationRetry = {}
        for char, _ in pairs(chars) do
            creationRetry[char] = "busy"  -- the refresh below must not schedule another retry
            local ok, err = pcall(RefreshLook, char)
            if not ok then SM.Log("creation aura error:", err) end
            creationRetry[char] = nil
        end
        return
    end
    if timer ~= AURA_TIMER then return end
    pcall(SM.WatchCreationLook)
    local ok, err = pcall(ApplyPending)
    if not ok then SM.Log("set on-hit error:", err) end
    ok, err = pcall(PulseAuras)
    if not ok then SM.Log("set aura error:", err) end
    Osi.TimerLaunch(AURA_TIMER, AURA_MS)
end)

Ext.RegisterOsirisListener("GameStarted", 2, "after", function()
    Osi.TimerLaunch(AURA_TIMER, AURA_MS)
end)

Ext.RegisterOsirisListener("GameStarted", 2, "after", function()
    for _, g in pairs(Ext.GetAllCharacters()) do
        local ch = Ext.GetCharacter(g)
        -- force: old saves carried SMSET_<KEY>_2/_3/_5 side by side (one per bonus); KeepOne drops the extra ones and
        -- puts the current one back so it takes the new data.
        if ch ~= nil and ch.IsPlayer then Guarded(g, true) end
    end
end)
