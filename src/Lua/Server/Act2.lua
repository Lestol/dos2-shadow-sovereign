-- Act 2 (docs/UNIQUE_SHADOWS.md; texts src/Lore/act2.js): «Гнездо Пожирателя» – the last brood of Xar-Vokht.
--   hint    – the heir comes to Reaper's Coast: the merchant smells vanishing corpses; the nest (eggs) appears on the
--             southern tip of the coast
--   fight   – the heir comes close: the Brood Mother rises (SM_BROOD, two levels above him) and two eggs hatch at once;
--             then each of her turns an egg hatches a larva (SM_BROODLING); the eggs (SM_NEST_EGG) survive stray blasts;
--             a larva on its turn burrows to the nearest corpse and devours it (no shadow from it any more); a shadow
--             of the army falling near her is devoured and heals her; the voices of the eaten speak from her belly
--   shard   – only her shadow brings the 2nd shard (ShadowQuest.lua OnEliteBound) – and with it Sir Kael
--   choice  – after the fight the voices of the nest speak (SM_NestVoices): the Chitin Crown (shadows heal on kills,
--             Kael against) or burn the nest (gift SM_NEST_BURN in «Наследие», Kael approves). Act 4 remembers it.
-- Flags (Global, kept in the save): SM_NestHint, SM_NestKael (Kael was in the army – his lines in the dialog),
-- SM_NestCrown / SM_NestBurn (the choice), SM_NestDone.
local QUEEN = "187c09ee-edeb-4246-89bf-89aae0d77244"  -- Creatures_Voidwoken_GiantInsect_Dominator_A
-- NAT_Voideggs_Big_A (a character: it can be hit) without its vanilla hatching script (build.js NEST_EGG_TEMPLATE):
-- the vanilla egg hatches a vanilla voidling in a fight, one came up after the Mother's death and started a new fight
local EGG = SM.NestEggTemplate or "67507ec5-97ee-4c90-a629-a751a8238bfb"
local LARVA = "1c1ca5fc-19c1-4a52-af88-8ee346d72cfe"  -- Creatures_Voidwoken_Drillworm_A_Hatchling_ABC
-- The southern tip of Reaper's Coast: a slope with ruins and slime by the sea, nobody within 50 m (scouted in game
-- 2026-10-21, shots/act2). Other maps have no nest.
local NEST = { RC_Main = { 512.0, -1.1, -28.0 } }
local EGGS = 6
local WAKE_DIST = 12      -- the heir this close: the Mother rises
local EAT_DIST = 3        -- a larva devours a corpse this close on its turn
local BURROW_DIST = 30    -- a corpse farther than EAT_DIST but within this: the larva burrows to it first
local WAKE_HATCH = 2      -- eggs hatching at once when she rises
local QUEEN_LEVELS = 2    -- her level above the heir's
local FEED_DIST = 15      -- a shadow falling this close to the Mother is devoured
-- Her own blow each turn (the game AI barely used her; user 2026-10-22: the army must be at risk): the tail lashes the
-- shadows near her, and a shadow already broken (DEVOUR_PCT) is swallowed whole – that heals her (Feed).
local LASH_DIST = 9
local LASH_PCT = 30       -- % of a shadow's maximum vitality
local BITE_DIST = 15      -- the weakest shadow this close is bitten
local BITE_PCT = 45
local DEVOUR_PCT = 20
local HERO_LASH_PCT = 9  -- each of her turns the heir is hit too: the tail within BITE_DIST, acid farther (user 2026-10-22)
local HERO_FLOOR = 10     -- % : her scripted blow never takes the heir lower
-- The chitin shell: once she has lost SHELL_PCT % of her vitality since her last turn, she curls up (SM_BROOD_SHELL,
-- strong resistances) until her next turn, and between two of her turns she never loses more than SHELL_CAP % – a
-- strong army cannot burst her in one round (demo 2026-10-22: one ice blast took half of her, the fight lasted 2 turns).
local SHELL_PCT = 20
local SHELL_CAP = 30
local FEED_HEAL = 10      -- % of her vitality back per devoured shadow
local FEED_MAX = 2        -- heals per fight (four fallen shadows healed her 40% – a 6-turn fight, 2026-10-22)
local VOICES = 6
local POLL = "SM_NestPoll"
local WAKE = "SM_NestWake"
local OUTCOME = "SM_NestOutcome"

local function V() local v = SM.Vars() v.Act2 = v.Act2 or {} return v.Act2 end
local function Alive(g) return g ~= nil and SM.Exists(g) and Osi.CharacterIsDead(g) == 0 end
local function Bark(g, key) if g ~= nil and SM.Exists(g) then Osi.CharacterStatusText(g, SM.T(key)) end end
local function Done() return Osi.GlobalGetFlag("SM_NestDone") == 1 end

local function Kael(owner)
    for _, e in ipairs(SM.ArmyList(owner)) do
        if e.Rec.Unique == "KAEL" and e.Summon ~= nil and Alive(e.Summon) then return e.Summon end
    end
    return nil
end

local function Spot(owner)
    return NEST[Osi.GetRegion(owner) or ""]
end
SM.NestSpot = Spot

-- ---------- the nest appears ----------
local function SpawnNest(owner)
    local v = V()
    local p = Spot(owner)
    if p == nil or Done() or v.Fight or v.Dead then return end
    v.Eggs = v.Eggs or {}
    local alive = 0
    for _, e in ipairs(v.Eggs) do if Alive(e) then alive = alive + 1 end end
    if alive > 0 then return end
    v.Eggs = {}
    for i = 1, EGGS do
        local a, r = i * 2 * math.pi / EGGS, 3.5 + (i % 2) * 1.5
        local x, y, z = Osi.FindValidPosition(p[1] + math.cos(a) * r, p[2], p[3] + math.sin(a) * r, 3.0, owner)
        local e = SM.Guid(Osi.CharacterCreateAtPosition(x or p[1], y or p[2], z or p[3], EGG, 0))
        if e then
            Osi.SetTag(e, "SM_NEST_EGG")
            Osi.SetCanJoinCombat(e, 0)
            Osi.CharacterLevelUpTo(e, math.max(1, SM.Level(owner) - 2))
            Osi.ApplyStatus(e, "SM_NEST_EGG", -1.0, 1, e)
            Osi.CharacterDisableAllCrimes(e)
            v.Eggs[#v.Eggs + 1] = e
        end
    end
    SM.Log("nest at", p[1], p[2], p[3], "eggs", #v.Eggs)
end

local function Hint(owner)
    if Osi.GlobalGetFlag("SM_NestHint") == 1 then return end
    Osi.GlobalSetFlag("SM_NestHint")
    SM.Quest("SM_Nest", "SM_Nest_Hint")
    SM.Notify(owner, SM.T("nest_note"))  -- not a message box: accepting one during a fight crashes the game (user 2026-10-21)
end

-- ---------- the fight ----------
local function StartFight(owner)
    local v = V()
    local p = Spot(owner)
    if p == nil or v.Fight or v.Dead or Done() then return end
    v.Fight, v.Larvae, v.Turn, v.Voice, v.Fed = true, {}, 0, 0, 0
    -- She is huge: the nest's centre among the eggs may have no room for her – try around it, then by the heir.
    local q
    local tries = { { 0, 0 }, { 0, 6 }, { 6, 0 }, { 0, -6 }, { -6, 0 } }
    for _, d in ipairs(tries) do
        local x, y, z = Osi.FindValidPosition(p[1] + d[1], p[2], p[3] + d[2], 6.0, owner)
        if x then q = SM.Guid(Osi.CharacterCreateAtPosition(x, y, z, QUEEN, 0)) end
        if q then break end
    end
    if q == nil then
        local x, y, z = Osi.GetPosition(owner)
        q = SM.Guid(Osi.CharacterCreateAtPosition(x + 5, y, z, QUEEN, 0))
    end
    if q == nil then v.Fight = false SM.Log("nest: the Brood Mother could not be created") return end
    v.Queen = q
    Osi.SetTag(q, "SM_NEST_QUEEN")
    Osi.CharacterLevelUpTo(q, math.max(1, SM.Level(owner) + QUEEN_LEVELS))
    pcall(Osi.CharacterSetCustomName, q, SM.T("nest_queen"))
    Osi.ApplyStatus(q, "SM_BROOD", -1.0, 1, q)
    Osi.SetFaction(q, "Evil NPC")
    Osi.PlayEffect(q, "SM_FX_Emerge", "")
    for _, e in ipairs(v.Eggs or {}) do
        if Alive(e) then Osi.SetCanJoinCombat(e, 1) Osi.SetFaction(e, "Evil NPC") end
    end
    Osi.EnterCombat(q, owner)
    for _, e in ipairs(v.Eggs or {}) do if Alive(e) then pcall(Osi.EnterCombat, e, owner) end end
    Bark(q, "nest_wake")
    Bark(owner, "nest_hint")
    SM.Quest("SM_Nest", "SM_Nest_Hint")
    SM.Quest("SM_Nest", "SM_Nest_Found")
    local k = Kael(owner)
    if k then Osi.GlobalSetFlag("SM_NestKael") Bark(k, "kael_nest1") end
    Osi.TimerLaunch(WAKE, 1200)  -- the wake wave: the eggs answer her cry (Hatch is below)
    SM.Log("nest fight, queen", q)
end

-- One egg of the nest hatches (the Mother's turn). Returns the larva.
local function Hatch(owner)
    local v = V()
    for _, e in ipairs(v.Eggs or {}) do
        if Alive(e) and Osi.IsTagged(e, "SM_EXTRACT_LOCKED") == 0 then  -- a shell hatched this tick is not dead yet
            local x, y, z = Osi.GetPosition(e)
            Osi.SetTag(e, "SM_EXTRACT_LOCKED")  -- an empty shell: nothing to bind
            Osi.CharacterDie(e, 0, "Physical", "NULL_00000000-0000-0000-0000-000000000000")
            local l = SM.Guid(Osi.CharacterCreateAtPosition(x, y, z, LARVA, 0))
            if l == nil then return nil end
            Osi.SetTag(l, "SM_NEST_LARVA")
            Osi.CharacterLevelUpTo(l, math.max(1, SM.Level(owner)))
            Osi.ApplyStatus(l, "SM_BROODLING", -1.0, 1, l)
            pcall(Osi.CharacterSetCustomName, l, SM.T("nest_larva"))
            Osi.SetFaction(l, "Evil NPC")
            Osi.EnterCombat(l, owner)
            Bark(l, "nest_hatch")
            v.Larvae[#v.Larvae + 1] = l
            SM.Log("egg hatched", l, string.format("at %.1f %.1f %.1f", x, y, z))
            return l
        end
    end
    return nil
end
SM.NestHatch = Hatch

-- A larva's turn: the nearest corpse within reach is devoured – no shadow will rise from it.
local function Edible(c)
    return Osi.CharacterIsDead(c) == 1 and Osi.ObjectIsOnStage(c) == 1 and Osi.IsTagged(c, "SM_EXTRACTED") == 0
        and Osi.IsTagged(c, "SM_EXTRACT_LOCKED") == 0 and Osi.IsTagged(c, "AVATAR") == 0 and Osi.IsTagged(c, "SM_SHADOW") == 0
        and Osi.IsTagged(c, "SM_NEST_QUEEN") == 0 and Osi.IsTagged(c, "SM_NEST_EGG") == 0  -- her corpse holds the shard
end
-- A corpse farther than EAT_DIST: the larva burrows and comes up by it (drillworms live in the sand).
local function Burrow(larva, c)
    local x, y, z = Osi.GetPosition(c)
    local lx, _, lz = Osi.GetPosition(larva)
    if x == nil or lx == nil then return false end  -- a corpse or larva just gone from the map
    local dx, dz = lx - x, lz - z
    local len = math.sqrt(dx * dx + dz * dz)
    if len > 0.1 then dx, dz = dx / len, dz / len else dx, dz = 1, 0 end
    local vx, vy, vz = Osi.FindValidPosition(x + dx * 1.5, y, z + dz * 1.5, 3.0, larva)
    if vx == nil then return false end
    Osi.PlayEffect(larva, "SM_FX_Emerge", "")
    Bark(larva, "nest_burrow")
    Osi.TeleportToPosition(larva, vx, vy, vz, "", 0, 0)
    Osi.PlayEffect(larva, "SM_FX_Emerge", "")
    SM.Log(string.format("larva burrowed %.1f m", len))
    return true
end
local function Eat(owner, larva)
    local best, bd = nil, BURROW_DIST
    for _, g in pairs(Ext.GetAllCharacters()) do
        local c = SM.Guid(g)
        if c ~= nil and c ~= larva and Osi.CharacterIsDead(c) == 1 then
            local d = Osi.GetDistanceTo(c, larva)
            if d ~= nil and d < bd and Edible(c) then best, bd = c, d end
        end
    end
    if best == nil then return nil end
    if bd > EAT_DIST and not Burrow(larva, best) then return nil end
    Osi.SetTag(best, "SM_EXTRACT_LOCKED")
    Osi.PlayEffect(best, "SM_FX_Emerge", "")
    pcall(Osi.CharacterLookAt, larva, best, 0)
    Bark(larva, "nest_eat")
    Osi.ShowNotification(owner, SM.T("nest_eaten"))
    pcall(Osi.SetOnStage, best, 0)
    SM.Log("larva ate", best)
    return best
end
SM.NestEat = Eat

-- A shadow of the army falls near the Mother: she devours it and her wounds close.
local function Feed(owner, shadow)
    local v = V()
    local q = v.Queen
    local d = SM.PosDist(q, shadow)  -- by positions: GetDistanceTo lags for a shadow just moved
    if not Alive(q) or d == nil or d > FEED_DIST then return false end
    local ch = Ext.GetCharacter(q)
    v.Fed = (v.Fed or 0) + 1
    if ch and ch.Stats and ch.Stats.MaxVitality > 0 and v.Fed <= FEED_MAX then
        local pct = ch.Stats.CurrentVitality * 100 / ch.Stats.MaxVitality
        Osi.CharacterSetHitpointsPercentage(q, math.min(100, pct + FEED_HEAL))
    end
    Osi.PlayEffect(q, "SM_FX_Rise", "")
    Bark(q, "nest_feed")
    v.FedVoice = true
    SM.Log("queen fed on", shadow)
    return true
end
SM.NestFeed = Feed

local function Lash(owner)
    local q = V().Queen
    if not Alive(q) then return 0, nil end
    -- the weakest shadow in reach is bitten (swallowed whole if already broken), the others near her are lashed
    local near, weakest, wp = {}, nil, 101
    for _, g in ipairs(SM.LiveShadows(owner)) do
        local d = SM.PosDist(g, q)
        local ch = Ext.GetCharacter(g)
        if d ~= nil and d <= BITE_DIST and ch and ch.Stats and ch.Stats.MaxVitality > 0 and Osi.CharacterIsDead(g) == 0 then
            local pct = ch.Stats.CurrentVitality * 100 / ch.Stats.MaxVitality
            near[#near + 1] = { g, pct, d }
            if pct < wp then weakest, wp = g, pct end
        end
    end
    local hit, swallowed = 0, nil
    for _, e in ipairs(near) do
        local g, pct, d = e[1], e[2], e[3]
        if g == weakest and pct <= DEVOUR_PCT then swallowed = g
        elseif g == weakest or d <= LASH_DIST then
            Osi.CharacterSetHitpointsPercentage(g, math.max(1, pct - (g == weakest and BITE_PCT or LASH_PCT)))
            Osi.PlayEffect(g, "RS3_FX_GP_Impacts_Void_Dagger_01", "")
            hit = hit + 1
        end
    end
    local hd = SM.PosDist(owner, q)
    -- the heir: the tail if he stands within reach, else a spit of acid – every turn (a hero at range lost almost nothing)
    local near = hd ~= nil and hd <= BITE_DIST
    if SM.HurtPct(owner, HERO_LASH_PCT, HERO_FLOOR, "RS3_FX_GP_Impacts_Void_Dagger_01", near and "nest_lash_hero" or "nest_spit_hero") then hit = hit + 1 end
    if hit > 0 then Bark(q, "nest_lash") end
    if swallowed then
        pcall(Osi.CharacterLookAt, q, swallowed, 0)
        Osi.CharacterDie(swallowed, 0, "Physical", q)  -- the source is hers, not the heir's: no experience (Feed heals her)
    end
    SM.Log("queen lashes", hit, "devours", tostring(swallowed))
    return hit, swallowed
end
SM.NestLash = Lash

local function QueenVit(q)
    local ch = Ext.GetCharacter(q)
    return ch and ch.Stats and ch.Stats.CurrentVitality or 0, ch and ch.Stats and ch.Stats.MaxVitality or 0
end

-- The shell opens: her turn, her death, a fight cut short (the heir walked off) or a load – never left immortal.
local function Unshell()
    local v = V()
    local q = v.Queen
    if q ~= nil and SM.Exists(q) then
        pcall(Osi.RemoveStatus, q, "SM_BROOD_SHELL")
        pcall(Osi.CharacterSetImmortal, q, 0)
    end
    v.Shelled, v.TurnHp = false, nil
end
SM.NestUnshell = Unshell

-- The poll during the fight: she has lost enough since her turn – the shell closes.
local function Shell()
    local v = V()
    local q = v.Queen
    if not Alive(q) then return false end
    local cur, max = QueenVit(q)
    if max <= 0 then return false end
    v.TurnHp = v.TurnHp or cur
    local floor = v.TurnHp - max * SHELL_CAP / 100
    if v.Shelled then
        -- the shell holds: no more than SHELL_CAP % this round (unless that is her last strength)
        if floor > 0 and cur < floor then Osi.CharacterSetHitpointsPercentage(q, floor * 100 / max) end
        return false
    end
    if (v.TurnHp - cur) * 100 / max < SHELL_PCT then return false end
    v.Shelled = true
    if floor > 0 then Osi.CharacterSetImmortal(q, 1) end  -- a blow past the floor cannot kill her this round
    if floor > 0 and cur < floor then Osi.CharacterSetHitpointsPercentage(q, floor * 100 / max) end
    Osi.ApplyStatus(q, "SM_BROOD_SHELL", -1.0, 1, q)
    Osi.PlayEffect(q, "RS3_FX_GP_Status_Blessed_01", "")
    Bark(q, "nest_shell")
    SM.Log("queen shell", math.floor(cur), "of", math.floor(max))
    return true
end
SM.NestShell = Shell

local function QueenTurn(owner)
    local v = V()
    v.Turn = (v.Turn or 0) + 1
    -- her turn: the shell opens, the count of her losses starts again
    Unshell()
    v.TurnHp = QueenVit(v.Queen)
    Hatch(owner)
    pcall(Lash, owner)
    -- the voices from her belly: in order, then at random; a freshly devoured shadow is greeted
    local key
    if v.FedVoice then key, v.FedVoice = "voice_feed", nil
    else
        v.Voice = (v.Voice or 0) + 1
        key = "voice" .. (v.Voice <= VOICES and v.Voice or math.random(1, VOICES))
    end
    Bark(v.Queen, key)
    local k = Kael(owner)
    if k and v.Turn == 2 then Bark(k, "kael_nest2") end
end

-- The brood dies with her: at the outcome the larvae leave. Vanilla voidlings (faction RC_Voidwoken) at the nest leave
-- too: the nest's eggs were vanilla eggs that hatch them in a fight (GEN_Voidegg, fixed by NEST_EGG_TEMPLATE), and a
-- save made mid-fight before the fix still holds such eggs. Our army, the voices and the heir stay.
local SWEEP_DIST = 18
local function SweepBrood(owner, larvae)
    local p = Spot(owner)
    if p == nil then return 0 end
    local n = 0
    for _, c in pairs(Ext.GetAllCharacters()) do
        local g = SM.Guid(c)
        if g ~= nil and Osi.CharacterIsDead(g) == 0 and SM.OnStage(g) and Osi.IsTagged(g, "SM_SHADOW") == 0
            and Osi.IsTagged(g, "AVATAR") == 0 and Osi.IsTagged(g, "SM_NEST_VOICE") == 0 then
            local x, _, z = Osi.GetPosition(g)
            local near = x ~= nil and math.sqrt((x - p[1]) ^ 2 + (z - p[3]) ^ 2) <= SWEEP_DIST
            local voidling = string.find(tostring(Osi.GetTemplate(g)), "Voidling", 1, true) ~= nil or Osi.GetFaction(g) == "RC_Voidwoken"
            local larva = larvae and Osi.IsTagged(g, "SM_NEST_LARVA") == 1
            if near and (voidling or larva) and Osi.IsTagged(g, "SM_NEST_QUEEN") == 0 then
                Osi.PlayEffect(g, "SM_FX_Emerge", "")
                pcall(Osi.SetOnStage, g, 0)
                n = n + 1
                SM.Log("nest sweeps", g, tostring(Osi.GetTemplate(g)), tostring(Osi.GetFaction(g)))
            end
        end
    end
    return n
end
SM.NestSweep = SweepBrood

local function QueenDied(owner)
    local v = V()
    if v.Dead then return end
    v.Dead, v.Fight = true, false
    Unshell()
    Osi.SetTag(v.Queen, "SM_ELITE_CORPSE")  -- her shadow counts as an elite (Shadows.lua): the 2nd shard
    Bark(v.Queen, "nest_dead")
    for _, e in ipairs(v.Eggs or {}) do
        if Alive(e) then
            Osi.SetTag(e, "SM_EXTRACT_LOCKED")
            Osi.CharacterDie(e, 0, "Physical", "NULL_00000000-0000-0000-0000-000000000000")
        end
    end
    SM.Quest("SM_Nest", "SM_Nest_Killed")
    local k = Kael(owner)
    if k then Osi.GlobalSetFlag("SM_NestKael") Bark(k, "kael_nest3") end
    Osi.TimerLaunch(POLL, 1500)
    SM.Log("queen dead")
end

-- After the fight the voices of the eaten speak over the nest.
local function SpawnVoice(owner)
    local v = V()
    if Alive(v.VoiceNpc) or Done() then return v.VoiceNpc end
    local p = Spot(owner)
    if p == nil then return nil end
    local x, y, z = Osi.FindValidPosition(p[1], p[2], p[3], 4.0, owner)
    local g = SM.Guid(Osi.CharacterCreateAtPosition(x or p[1], y or p[2], z or p[3], SM.NestVoiceTemplate, 0))
    if g == nil then return nil end
    Osi.SetTag(g, "SM_NEST_VOICE")
    Osi.SetFaction(g, "Neutral NPC")
    Osi.SetCanJoinCombat(g, 0)
    Osi.CharacterDisableAllCrimes(g)
    Osi.CharacterSetImmortal(g, 1)
    -- the last egg of the nest speaks (build.js: an egg template); the smoke of the elite shadows marks it as a voice
    Osi.ApplyStatus(g, "SM_SHADOW_ELITE", -1.0, 1, g)
    v.VoiceNpc = g
    return g
end

local function Poll()
    local v = V()
    local owner = SM.Customer()
    if owner == nil then return end
    if Done() then
        -- the last sweeps after the outcome, then the poll is over
        if (v.SweepAfter or 0) > 0 then
            v.SweepAfter = v.SweepAfter - 1
            pcall(SweepBrood, owner, true)
            Osi.TimerLaunch(POLL, 1500)
        end
        return
    end
    local p = Spot(owner)
    if p == nil then return end  -- another map: polling starts again on the next load of Reaper's Coast
    if not v.Fight and not v.Dead then
        local x, _, z = Osi.GetPosition(owner)
        if math.sqrt((x - p[1]) ^ 2 + (z - p[3]) ^ 2) < WAKE_DIST and Osi.CharacterIsInCombat(owner) == 0 then StartFight(owner) end
    elseif v.Fight and not Alive(v.Queen) then
        QueenDied(owner)
        return
    elseif v.Fight then
        if v.Shelled and Osi.CharacterIsInCombat(v.Queen) == 0 then pcall(Unshell) end  -- the fight was cut short
        if Osi.CharacterIsInCombat(v.Queen) == 1 then pcall(Shell) end
        Osi.TimerLaunch(POLL, 500)
        return
    elseif v.Dead and Osi.CharacterIsInCombat(owner) == 0 then
        pcall(SweepBrood, owner, true)
        local g = SpawnVoice(owner)
        if g and not v.VoiceTalked then
            v.VoiceTalked = true
            Osi.Proc_StartDialog(0, "SM_NestVoices", g, owner)
        end
        return  -- done polling: the voices stay until the choice
    end
    Osi.TimerLaunch(POLL, 1500)
end

-- After the voices' dialog: act on the choice a moment later (the dialog must close first).
local function Outcome(owner)
    local v = V()
    if Done() then return end
    Osi.GlobalSetFlag("SM_NestDone")
    local k = Kael(owner)
    if Osi.GlobalGetFlag("SM_NestCrown") == 1 then
        pcall(SM.GiveGoods, owner, "ST_SM_ChitinCrown", SM.Level(owner))
        SM.Quest("SM_Nest", "SM_Nest_Crown", true)
        if k then Bark(k, "kael_crown") end
    else
        local p = Spot(owner)
        if p then
            for _, e in ipairs(v.Eggs or {}) do
                if SM.Exists(e) then Osi.PlayEffect(e, "RS3_FX_Skills_Fire_Impact_02", "") pcall(Osi.SetOnStage, e, 0) end
            end
        end
        Osi.ApplyStatus(owner, "SM_NEST_BURN", -1.0, 1, owner)
        SM.LegacyRefreshSoon(owner)
        SM.Quest("SM_Nest", "SM_Nest_Burn", true)
        if k then Bark(k, "kael_burn") end
    end
    if v.VoiceNpc and SM.Exists(v.VoiceNpc) then Osi.PlayEffect(v.VoiceNpc, "SM_FX_Emerge", "") pcall(Osi.SetOnStage, v.VoiceNpc, 0) end
    pcall(SweepBrood, owner, true)
    v.SweepAfter = 20  -- sweeps for 30 s more (an old save's vanilla egg may still be hatching)
    Osi.TimerLaunch(POLL, 1500)
    SM.Log("nest choice", Osi.GlobalGetFlag("SM_NestCrown") == 1 and "crown" or "burn")
end

-- ---------- the crown: shadows heal on kills ----------
local function WearsCrown(owner)
    local ok, it = pcall(Osi.CharacterGetEquippedItem, owner, "Helmet")
    if not ok or it == nil then return false end
    local item = Ext.GetItem(it)
    return item ~= nil and item.StatsId == "ARM_SM_ChitinCrown"
end
SM.WearsCrown = WearsCrown

-- How many hit points the crown gives a shadow per kill: SM.CrownHeal percent of its maximum (nil: not a character).
function SM.CrownHealAmount(g)
    local ch = g and Ext.GetCharacter(g)
    if ch == nil or ch.Stats == nil or ch.Stats.MaxVitality <= 0 then return nil end
    return ch.Stats.MaxVitality * (SM.CrownHeal or 15) / 100
end

function SM.CrownFeed(g)
    local owner = SM.RecOf(g)
    if owner == nil or not WearsCrown(owner) then return false end
    local ch = Ext.GetCharacter(g)
    if ch == nil or ch.Stats == nil or ch.Stats.MaxVitality <= 0 then return false end
    local pct = ch.Stats.CurrentVitality * 100 / ch.Stats.MaxVitality
    Osi.CharacterSetHitpointsPercentage(g, math.min(100, pct + (SM.CrownHeal or 15)))
    return true
end

-- ---------- events ----------
Ext.RegisterOsirisListener("ObjectTurnStarted", 1, "after", function(obj)
    local v = V()
    if not v.Fight then return end
    local g = SM.Guid(obj)
    local owner = SM.Customer()
    if g == nil or owner == nil then return end
    local ok, err = pcall(function()
        if g == v.Queen then QueenTurn(owner)
        elseif Osi.IsTagged(g, "SM_NEST_LARVA") == 1 then Eat(owner, g) end
    end)
    if not ok then SM.Log("act2 error:", err) end
end)

Ext.RegisterOsirisListener("CharacterDied", 1, "before", function(char)
    local v = V()
    local g = SM.Guid(char)
    if g == nil then return end
    if v.Fight and Osi.IsTagged(g, "SM_SHADOW") == 1 then
        local owner = SM.Customer()
        if owner then pcall(Feed, owner, g) end
    end
end)

Ext.RegisterOsirisListener("CharacterDied", 1, "after", function(char)
    local v = V()
    if v.Fight and SM.Guid(char) == v.Queen then
        local owner = SM.Customer()
        if owner then
            local ok, err = pcall(QueenDied, owner)
            if not ok then SM.Log("act2 error:", err) end
        end
    end
end)

Ext.RegisterOsirisListener("CharacterKilledBy", 3, "after", function(defender, attackOwner, attacker)
    local g = SM.Guid(attacker)
    if g == nil or Osi.IsTagged(g, "SM_SHADOW") ~= 1 then return end
    pcall(SM.CrownFeed, g)
end)

Ext.RegisterOsirisListener("GlobalFlagSet", 1, "after", function(flag)
    if flag == "SM_NestCrown" or flag == "SM_NestBurn" then Osi.TimerLaunch(OUTCOME, 1500) end
end)

Ext.RegisterOsirisListener("TimerFinished", 1, "after", function(timer)
    if timer == WAKE then
        local owner = SM.Customer()
        if owner and V().Fight then for _ = 1, WAKE_HATCH do pcall(Hatch, owner) end end
        return
    end
    if timer ~= POLL and timer ~= OUTCOME then return end
    local owner = SM.Customer()
    if owner == nil then return end
    local ok, err = pcall(function()
        if timer == POLL then Poll() else Outcome(owner) end
    end)
    if not ok then SM.Log("act2 error:", err) end
end)

-- Loads: on Reaper's Coast the merchant's hint, the nest (eggs) and the watch for the heir coming close; the burned
-- nest's gift is permanent (put back if lost).
function SM.NestStart(owner)
    if Spot(owner) == nil then return end
    Hint(owner)
    if not Done() then
        SpawnNest(owner)
        V().VoiceTalked = nil  -- the voices speak again after a load if the choice is still open
        Osi.TimerLaunch(POLL, 2000)
    end
end

Ext.RegisterOsirisListener("GameStarted", 2, "after", function()
    local owner = SM.Customer()
    if owner == nil then return end
    if Done() and Osi.GlobalGetFlag("SM_NestBurn") == 1 and Osi.GlobalGetFlag("SM_NestCrown") == 0  -- as Outcome gives it
        and Osi.HasActiveStatus(owner, "SM_NEST_BURN") == 0 then
        Osi.ApplyStatus(owner, "SM_NEST_BURN", -1.0, 1, owner)
        SM.LegacyRefreshSoon(owner)
    end
    pcall(Unshell)  -- a save made with the shell closed: she must not stay immortal (Shell closes it again if needed)
    local ok, err = pcall(SM.NestStart, owner)
    if not ok then SM.Log("act2 error:", err) end
end)
