-- Shadow merchants: a hooded shadow that sells the class goods, standing in the hubs of every act.
-- Templates (one per act, own dialog and shop table) come from build.js via SM.MerchantTemplates (Generated.lua).
-- Spawned by script, not placed in the level files, so they also appear in saves started before the mod.

local SKILL_ARISE = "Target_SM_Arise"
local MERCHANT_TAG = "SM_MERCHANT"

-- Spots near the act hubs (validated walkable positions; FindValidPosition snaps them).
local SPOTS = {
    FJ_FortJoy_Main = { act = 1, { 464.6, -9.67, 18.1 }, { 184.5, -10.16, 205.4 } },
    RC_Main = { act = 2, { 378.9, 2.84, 148.4 }, { 255.8, 16.99, -42.0 } },
    CoS_Main = { act = 3, { -2.1, 16.66, 653.4 } },
    ARX_Main = { act = 4, { 274.2, 7.92, 292.3 } },
}

local function Monarch()
    for _, g in pairs(Ext.GetAllCharacters()) do
        local ch = Ext.GetCharacter(g)
        if ch ~= nil and ch.IsPlayer and Osi.CharacterHasSkill(g, SKILL_ARISE) == 1 then return SM.Guid(g) end
    end
    return nil
end

local function Dress(m, monarch)
    Osi.SetTag(m, MERCHANT_TAG)
    Osi.ApplyStatus(m, "SM_MERCHANT", -1.0, 1)
    Osi.CharacterSetCanTrade(m, 1)
    Osi.CharacterDisableAllCrimes(m)
    local lvl = SM.Level(monarch)
    if SM.Level(m) < lvl then Osi.CharacterLevelUpTo(m, lvl) end
end

function SM.SpawnMerchant(act, x, y, z, near)
    local tpl = SM.MerchantTemplates and SM.MerchantTemplates[act]
    if tpl == nil then return nil end
    local fx, fy, fz = Osi.FindValidPosition(x, y, z, 4.0, near)
    local m = Osi.CharacterCreateAtPosition(fx or x, fy or y, fz or z, tpl, 0)
    if m == nil then return nil end
    m = SM.Guid(m)
    Dress(m, near)
    return m
end

local function PlaceMerchants(level)
    local spots = SPOTS[level]
    if spots == nil then return end
    local monarch = Monarch()
    if monarch == nil then return end
    local vars = SM.Vars()
    vars.Merchants = vars.Merchants or {}
    local placed = vars.Merchants[level] or {}
    for i, p in ipairs(spots) do
        local m = placed[i]
        if SM.Exists(m) then
            Dress(m, monarch)
        else
            placed[i] = SM.SpawnMerchant(spots.act, p[1], p[2], p[3], monarch)
            SM.Log("merchant act", spots.act, level, "#" .. i, tostring(placed[i]))
        end
    end
    vars.Merchants[level] = placed
end

Ext.RegisterOsirisListener("GameStarted", 2, "after", function(level)
    local ok, err = pcall(PlaceMerchants, level)
    if not ok then SM.Log("merchants error:", err) end
end)

function SM.IsMerchant(g)
    return Osi.IsTagged(g, MERCHANT_TAG) == 1
end
