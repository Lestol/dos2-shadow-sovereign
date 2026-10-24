-- Ranks of shadows (user decision 2026-10-18, docs/IDEAS.md 1): victories add up – a shadow with RANK_KILLS[1] kills
-- becomes a veteran (SM_RANK_VETERAN), with RANK_KILLS[2] it remembers a name from its past life (SM_RANK_NAMED):
-- a humanoid gets a name by the body's sex + an epithet, a beast or void spawn a creature name (pools: lore.js RANKS,
-- texts rn_*/re_*). Kept in the army record: rec.Kills, rec.Rank (1/2), rec.PastName = { k = "m"|"f"|"c", n, e }.
-- Unique shadows (Sir Kael) have their own story and no ranks.
SM.RANK_KILLS = { 30, 60 }  -- user decision 2026-10-20 (was 15/30 since 2026-10-18, 5/15 before: too easy)
local RANK_STATUS = { "SM_RANK_VETERAN", "SM_RANK_NAMED" }

function SM.RankName(rec)
    local p = rec.PastName
    if p == nil then return SM.RecName(rec) end
    if p.k == "c" then return SM.T("rn_c_" .. p.n) end
    return SM.T("rn_" .. p.k .. "_" .. p.n) .. " " .. SM.T("re_" .. p.k .. "_" .. p.e)
end

-- The rank status on a risen shadow (Dress) or after a rank-up on the field.
function SM.ApplyRank(g, rec)
    for i, s in ipairs(RANK_STATUS) do
        if rec.Rank == i then Osi.ApplyStatus(g, s, -1.0, 1, g) else Osi.RemoveStatus(g, s) end
    end
end

local function PickName(g, rec)
    local N = SM.RankNames or { m = 1, f = 1, c = 1, e = 1 }
    if rec.Type == "BEAST" or rec.Type == "SPAWN" then return { k = "c", n = math.random(1, N.c) } end
    local female = Osi.CharacterIsFemale(g) == 1
    return { k = female and "f" or "m", n = math.random(1, female and N.f or N.m), e = math.random(1, N.e) }
end

-- One more victory of shadow g; promotes it when a threshold is reached. Returns the new rank or nil.
function SM.AddKill(g, extra)
    local owner, rec = SM.RecOf(g)
    if rec == nil or rec.Unique ~= nil then return nil end
    rec.Kills = (rec.Kills or 0) + (extra or 0) + 1
    SM.SortRoster(SM.Vars().Shadows[owner] or {})  -- victories add power (SM.ShadowPower)
    local rank = rec.Rank or 0
    if rank < 2 and rec.Kills >= SM.RANK_KILLS[rank + 1] then
        local was = SM.ShadowTitle(rec)  -- «X – теперь ветеран», not «X-ветеран – теперь ветеран»
        rank = rank + 1
        rec.Rank = rank
        if rank == 2 then rec.PastName = PickName(g, rec) end
        SM.ApplyRank(g, rec)
        SM.SortRoster(SM.Vars().Shadows[owner] or {})  -- a higher rank: called earlier, kept longer
        pcall(Osi.CharacterSetCustomName, g, SM.ShadowTitle(rec))
        Osi.PlayEffect(g, "SM_FX_Rise", "")  -- the binding flash: the shadow rises anew
        if rank == 1 then
            SM.Notify(owner, SM.T("rank_vet_up", was))
        else
            SM.Notify(owner, SM.T("rank_named_up", SM.RankName(rec)))
        end
        SM.Log("rank up", rank, rec.Kills, SM.ShadowTitle(rec))
        if SM.OnRankUp then pcall(SM.OnRankUp, owner) end  -- a torn page of the Code may come back (Act1.lua)
        return rank
    end
    return nil
end

Ext.RegisterOsirisListener("CharacterKilledBy", 3, "after", function(defender, attackOwner, attacker)
    local g = SM.Guid(attacker)
    if g == nil or Osi.IsTagged(g, "SM_SHADOW") ~= 1 then return end
    -- Page VI of the Code (Act1.lua): a victory over an elite or a boss counts twice.
    local extra = 0
    if Osi.GlobalGetFlag("SM_PageDone_6") == 1 then
        local d = SM.Guid(defender)
        local okb, boss = pcall(Osi.IsBoss, d)
        if d and ((okb and boss == 1) or SM.Level(d) >= SM.Level(g) + 2) then extra = 1 end
    end
    -- Oddo on the field (user 2026-10-18): the Chronicler writes the deeds down – every 4th victory counts double.
    local owner, rec = SM.RecOf(g)
    if rec ~= nil and rec.Unique == nil and ((rec.Kills or 0) + 1) % 4 == 0 then
        for _, s in ipairs(SM.LiveShadows(owner)) do
            local _, r = SM.RecOf(s)
            if r ~= nil and r.Unique == "ODDO" then extra = extra + 1 break end
        end
    end
    local ok, err = pcall(SM.AddKill, g, extra)
    if not ok then SM.Log("rank error:", err) end
end)
