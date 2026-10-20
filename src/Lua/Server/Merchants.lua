-- Shadow merchants: a hooded shadow that sells the class goods, standing in the hubs of every act.
-- Templates (one per act, own dialog) come from build.js via SM.MerchantTemplates (Generated.lua); the stock is
-- set by Traders.lua from the Monarch's level (ST_SM_Shop_T<tier>).
-- Spawned by script, not placed in the level files, so they also appear in saves started before the mod.

local MERCHANT_TAG = "SM_MERCHANT"

-- Spots near the act hubs (validated walkable positions; FindValidPosition snaps them).
local SPOTS = {
    FJ_FortJoy_Main = { act = 1, { 464.6, -9.67, 18.1 }, { 184.5, -10.16, 205.4 } },
    RC_Main = { act = 2, { 378.9, 2.84, 148.4 }, { 255.8, 16.99, -42.0 } },
    CoS_Main = { act = 3, { -2.1, 16.66, 653.4 } },
    ARX_Main = { act = 4, { 274.2, 7.92, 292.3 } },
}

SM.MerchantSpots = SPOTS  -- act scenes stand near the first spot (Act1.lua: brother Korvin)

local function Dress(m, monarch)
    Osi.SetTag(m, MERCHANT_TAG)
    Osi.ApplyStatus(m, "SM_MERCHANT", -1.0, 1)
    Osi.CharacterSetCanTrade(m, 1)
    Osi.CharacterDisableAllCrimes(m)
    -- Never part of a fight (a hostile nearby pulled him into combat) and never killed.
    Osi.SetCanJoinCombat(m, 0)
    Osi.SetCanFight(m, 0)
    Osi.CharacterSetImmortal(m, 1)
    local lvl = SM.Level(monarch)
    if SM.Level(m) < lvl then Osi.CharacterLevelUpTo(m, lvl) end
end

-- temporary: a called merchant (removable, not kept in the level).
function SM.SpawnMerchant(act, x, y, z, near, temporary)
    local tpl = SM.MerchantTemplates and SM.MerchantTemplates[act]
    if tpl == nil then return nil end
    local fx, fy, fz = Osi.FindValidPosition(x, y, z, 4.0, near)
    local create = temporary and Osi.TemporaryCharacterCreateAtPosition or Osi.CharacterCreateAtPosition
    local m = create(fx or x, fy or y, fz or z, tpl, 0)
    if m == nil then return nil end
    m = SM.Guid(m)
    Dress(m, near)
    return m
end

-- One of our merchants already standing by the spot (on this map).
local function NearSpot(p, except)
    for _, g in pairs(Ext.GetAllCharacters()) do
        if SM.Guid(g) ~= except and SM.Guid(g) ~= SM.Vars().CalledMerchant and Osi.IsTagged(g, MERCHANT_TAG) == 1 and Osi.ObjectIsOnStage(g) == 1 and Osi.CharacterIsDead(g) == 0 then
            local x, _, z = Osi.GetPosition(g)
            if x ~= nil and (x - p[1]) ^ 2 + (z - p[3]) ^ 2 < 36 then return SM.Guid(g) end
        end
    end
    return nil
end

local function PlaceMerchants(level)
    local spots = SPOTS[level]
    if spots == nil then return end
    local monarch = SM.Customer()
    if monarch == nil then return end
    local vars = SM.Vars()
    vars.Merchants = vars.Merchants or {}
    local placed = vars.Merchants[level] or {}
    for i, p in ipairs(spots) do
        local m = placed[i]
        -- The Lady Vengeance carries her crew: the act 2 merchant comes along to the Nameless Isle. One merchant there:
        -- the one already by the spot; a second one placed by 1.5.5 and earlier leaves the stage.
        local here = NearSpot(p, m)
        if here ~= nil then
            if SM.Exists(m) then pcall(Osi.SetOnStage, m, 0) end
            placed[i] = here
            Dress(here, monarch)
            SM.Log("merchant act", spots.act, level, "#" .. i, "already here (came with the ship):", here)
        elseif SM.Exists(m) then
            Dress(m, monarch)
        else
            placed[i] = SM.SpawnMerchant(spots.act, p[1], p[2], p[3], monarch)
            SM.Log("merchant act", spots.act, level, "#" .. i, tostring(placed[i]))
        end
    end
    vars.Merchants[level] = placed
end
SM.PlaceMerchants = PlaceMerchants

-- Lore: the merchants tell more act by act (docs/LORE.md §5). The furthest act reached opens its questions
-- (Global SM_LoreAct_<n>, kept in the save); going back to an earlier map does not close them.
local LORE_ACT = { { "TUT_", 1 }, { "FJ_", 1 }, { "LV_", 2 }, { "RC_", 2 }, { "CoS_", 3 }, { "ARX_", 4 } }
local function OpenLore(level)
    local act = 0
    for _, p in ipairs(LORE_ACT) do
        if string.sub(level, 1, #p[1]) == p[1] then act = p[2] end
    end
    for n = 1, act do Osi.GlobalSetFlag("SM_LoreAct_" .. n) end
    if act > 0 then SM.Log("lore act", act, level) end
end
SM.OpenLore = OpenLore

Ext.RegisterOsirisListener("GameStarted", 2, "after", function(level)
    local ok, err = pcall(PlaceMerchants, level)
    if not ok then SM.Log("merchants error:", err) end
    ok, err = pcall(OpenLore, level)
    if not ok then SM.Log("lore error:", err) end
end)

function SM.IsMerchant(g)
    return Osi.IsTagged(g, MERCHANT_TAG) == 1
end

-- "Зов теневого торговца": a merchant steps out of the Monarch's shadow and sinks back into the dark when the
-- Monarch walks away (> LEAVE_DISTANCE), enters combat, changes map or calls him again.
local SKILL_CALL = "Shout_SM_CallMerchant"
local FX_CALL = "SM_FX_Rise"
local LEAVE_TIMER = "SM_MerchantLeave"
local LEAVE_DISTANCE = 12.0

local function Dismiss(m)
    if not SM.Exists(m) then return end
    Osi.PlayEffectAtPosition(FX_CALL, Osi.GetPosition(m))
    Osi.SetOnStage(m, 0)
    Osi.RemoveTemporaryCharacter(m)
end

local function CallMerchant(monarch)
    local vars = SM.Vars()
    if Osi.CharacterIsInCombat(monarch) == 1 then
        Osi.CharacterStatusText(monarch, SM.T("notInCombat"))
        -- Give back the cooldown (not the AP: a scripted cast costs none, so a refund would be free AP).
        pcall(Osi.NRD_SkillSetCooldown, monarch, SKILL_CALL, 0.0)
        return
    end
    Dismiss(vars.CalledMerchant)
    local x, y, z = Osi.GetPosition(monarch)
    local act = SM.Tier(SM.Level(monarch))  -- the look is the same; only the template differs per act
    local m = SM.SpawnMerchant(act, x + 2.0, y, z + 1.0, monarch, true)
    if m == nil then return end
    Osi.PlayEffectAtPosition(FX_CALL, Osi.GetPosition(m))
    Osi.CharacterLookAt(m, monarch, 0)
    vars.CalledMerchant = m
    vars.CalledBy = monarch
    Osi.TimerLaunch(LEAVE_TIMER, 3000)
    SM.Log("merchant called", m)
end

local function CheckLeave()
    local vars = SM.Vars()
    local m, monarch = vars.CalledMerchant, vars.CalledBy
    if not SM.Exists(m) then vars.CalledMerchant = nil return end
    if not SM.Exists(monarch) or Osi.CharacterIsInCombat(monarch) == 1 or Osi.GetDistanceTo(m, monarch) > LEAVE_DISTANCE then
        Dismiss(m)
        vars.CalledMerchant = nil
        SM.Log("merchant left", m)
        return
    end
    Osi.TimerLaunch(LEAVE_TIMER, 3000)
end

Ext.RegisterOsirisListener("SkillCast", 4, "after", function(char, skill)
    if skill ~= SKILL_CALL then return end
    local ok, err = pcall(CallMerchant, SM.Guid(char))
    if not ok then SM.Log("call merchant error:", err) end
end)

Ext.RegisterOsirisListener("TimerFinished", 1, "after", function(timer)
    if timer ~= LEAVE_TIMER then return end
    local ok, err = pcall(CheckLeave)
    if not ok then SM.Log("merchant leave error:", err) end
end)

-- A called merchant never survives a map change or a reload (the leave timer is not saved).
Ext.RegisterOsirisListener("GameStarted", 2, "after", function()
    local vars = SM.Vars()
    if vars.CalledMerchant ~= nil then
        pcall(Dismiss, vars.CalledMerchant)
        vars.CalledMerchant = nil
    end
end)
