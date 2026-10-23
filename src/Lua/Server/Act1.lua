-- Act 1 (docs/UNIQUE_SHADOWS.md; texts src/Lore/act1.js): «Фонарь дозора» and Oddo the Chronicler.
--   hint    – the first bound shadow: the merchant hears a quill; brother Korvin appears near the act's first merchant spot
--   talk    – his dialog (SM_Korvin); the «fight» answer sets Global SM_KorvinFight
--   fight   – Korvin + 2 magisters; while his physical armour holds, the lantern (SM_LANTERN) draws one shadow of the army
--             into it each turn; armour broken → the lantern bursts: the shadows come back, Oddo is free, the letter page
--   yield   – at 20% health he gives up (immortal till then); out of combat his dialog SM_KorvinYield: spare/bind/execute
--   Oddo    – unique shadow (rec.Unique = "ODDO"): skills, chronicle of the army, the torn pages of the Code
-- Flags (Global, kept in the save): SM_LanternHint, SM_KorvinMet, SM_KorvinFight, SM_KorvinSpared/Bound/Executed,
-- SM_OddoJoined, SM_PageHave_<n>, SM_PageDone_<n>.
local HELPER = "7212fd4c-a5ec-42ef-b637-9b1d72da5656"  -- a magister
local POLL = "SM_KorvinPoll"
local WANDER = "SM_KorvinWander"
local WANDER_RADIUS = 6   -- he walks the beach around his spot ("бродит на берегу")
local WANDER_STOP = 5     -- the heir closer than this: he stops and looks at him (easy to click)
local OUTCOME = "SM_KorvinOutcome"
local KORVIN_GESTURES = { "use_inspect", "use_loot", "skill_cast_aoe_divine_01_cast" }  -- reads, searches the sand, lantern up
local PAGES = 7
local LANTERN_FLARES = 3  -- armour broken three times: the lantern bursts on the third (Poll)
local LANTERN_HOLDS = 2  -- never the whole army: the player must keep someone to break the armour with
-- A real boss (user 2026-10-22: the fight was over in 2 turns): one flare between two of his turns – after a flare his
-- armour may break again, but it counts only after his next turn, which gives the armour back (the three flares span
-- three rounds); each flare burns the shadows near him; his magisters are zealous (SM_WATCH_ZEAL).
local SCORCH_DIST = 8     -- m around Korvin
local SCORCH_PCT = 40     -- % of a shadow's maximum vitality per flare (never below SCORCH_FLOOR)
local SCORCH_FLOOR = 5
-- The heir is in it too (user 2026-10-22: «пусть боссы бьют и героя»): the flare burns him if he stands near, and on
-- each of Korvin's turns while the lantern burns its beam strikes him wherever he is.
local SCORCH_HERO_PCT = 15
local BEAM_PCT = 10
local HERO_FLOOR = 10     -- % : a scripted blow never takes the heir lower
local AFFLICTIONS = { "BLEEDING", "POISONED", "BURNING", "CRIPPLED", "CURSED", "DISEASED", "ACID", "SM_SHATTERED", "WEAK", "SLOWED", "BLIND" }

SM.ShadowBaseOf = SM.ShadowBaseOf or {}
SM.ShadowBaseOf[SM.KorvinTemplate] = HELPER  -- Shadows.lua OnArise

local function V() local v = SM.Vars() v.Act1 = v.Act1 or {} return v.Act1 end
local function Alive(g) return g ~= nil and SM.Exists(g) and Osi.CharacterIsDead(g) == 0 end
local function Bark(g, key) if g ~= nil and SM.Exists(g) then Osi.CharacterStatusText(g, SM.T(key)) end end

function SM.HasAffliction(g)
    for _, s in ipairs(AFFLICTIONS) do if Osi.HasActiveStatus(g, s) == 1 then return true end end
    return false
end

-- ---------- Korvin appears ----------
-- Fort Joy: the quiet beach with the anchor outside the walls (the hideout and the fort are full of NPCs who would join
-- the fight – checked in game 2026-10-18). Other maps (the mod added later): near the act's first merchant spot.
local KORVIN_SPOTS = { FJ_FortJoy_Main = { 178.0, -17.25, 92.0 } }

local function KorvinSpot(owner)
    local level = Osi.GetRegion(owner)
    local own = KORVIN_SPOTS[level]
    if own then
        local x, y, z = Osi.FindValidPosition(own[1], own[2], own[3], 6.0, owner)
        return x or own[1], y or own[2], z or own[3]
    end
    local spots = SM.MerchantSpots and SM.MerchantSpots[level]
    if spots == nil or spots[1] == nil then return nil end
    local p = spots[1]
    local x, y, z = Osi.FindValidPosition(p[1] + 6, p[2], p[3] + 4, 6.0, owner)
    return x or p[1], y or p[2], z or p[3]
end

function SM.SpawnKorvin(owner)
    local v = V()
    if Alive(v.Korvin) or Osi.GlobalGetFlag("SM_KorvinFight") == 1 then return v.Korvin end
    local x, y, z = KorvinSpot(owner)
    if x == nil then v.KorvinPending = true return nil end  -- no hub on this map: try on the next one
    local k = SM.Guid(Osi.CharacterCreateAtPosition(x, y, z, SM.KorvinTemplate, 0))
    if k == nil then return nil end
    Osi.SetTag(k, "SM_KORVIN")
    Osi.SetCanJoinCombat(k, 0)  -- he stays out of other fights on his beach until his own (StartFight)
    Osi.CharacterLevelUpTo(k, math.max(1, SM.Level(owner)))
    Osi.CharacterDisableAllCrimes(k)
    v.Korvin, v.KorvinPending = k, nil
    v.KorvinHome = { x, y, z }
    Osi.TimerLaunch(WANDER, 4000)
    SM.Log("Korvin at", x, y, z)
    return k
end

-- The first shadow the heir binds: the merchant hears a quill (Shadows.lua OnArise calls this).
function SM.OnShadowBound(owner)
    if Osi.GlobalGetFlag("SM_LanternHint") == 1 then return end
    Osi.GlobalSetFlag("SM_LanternHint")
    SM.Quest("SM_Lantern", "SM_Lantern_Hint")
    SM.Notify(owner, SM.T("lantern_note"), "story")
    SM.SpawnKorvin(owner)
end

-- While he waits (no fight yet): a slow walk around his spot, a pause, again; the heir near – he stops and turns.
local function InDialog(g)
    local ok, rows = pcall(function() return Osi.DB_DialogNPCs:Get(nil, g, nil) end)
    return ok and rows ~= nil and #rows > 0
end
local function Wander()
    local v = V()
    local k, home = v.Korvin, v.KorvinHome
    if not Alive(k) or home == nil or Osi.GlobalGetFlag("SM_KorvinFight") == 1 then return end  -- the walk is over
    local owner = SM.Customer()
    if owner ~= nil and Osi.CharacterIsInCombat(k) == 0 and not InDialog(k) then
        if Osi.GetDistanceTo(k, owner) < WANDER_STOP then
            pcall(Osi.CharacterPurgeQueue, k)
            pcall(Osi.CharacterLookAt, k, owner, 0)
        elseif v.KorvinWalked then
            -- A pause between walks is a moment of his duty, not standing still (user note 2026-10-18): he checks his
            -- book of forms, looks over the sand, raises the lantern to the dark.
            v.KorvinWalked = false
            pcall(Osi.PlayAnimation, k, KORVIN_GESTURES[math.random(#KORVIN_GESTURES)], "")
            v.Gestures = (v.Gestures or 0) + 1
        else
            local a, r = math.random() * 2 * math.pi, math.random(2, WANDER_RADIUS)
            local x, y, z = Osi.FindValidPosition(home[1] + math.cos(a) * r, home[2], home[3] + math.sin(a) * r, 3.0, k)
            if x then pcall(Osi.CharacterMoveToPosition, k, x, y, z, 0, "") v.KorvinWalked = true end
        end
    end
    Osi.TimerLaunch(WANDER, math.random(6000, 10000))
end

-- ---------- the fight ----------
local function StartFight(owner)
    local v = V()
    local k = v.Korvin
    if not Alive(k) then return end
    Osi.CharacterLevelUpTo(k, math.max(1, SM.Level(owner)))  -- the hero may come much later than he appeared
    Osi.SetCanJoinCombat(k, 1)
    Osi.SetFaction(k, "Evil NPC")
    Osi.CharacterSetImmortal(k, 1)
    Osi.ApplyStatus(k, "SM_LANTERN", -1.0, 1, k)
    v.Lantern, v.Yielded, v.Helpers, v.Flares, v.Warded = true, false, {}, LANTERN_FLARES, false
    local x, y, z = Osi.GetPosition(k)
    for i = 1, 2 do
        local hx, hy, hz = Osi.FindValidPosition(x + (i == 1 and 2.5 or -2.5), y, z + 1.5, 4.0, k)
        local h = SM.Guid(Osi.CharacterCreateAtPosition(hx or x, hy or y, hz or z, HELPER, 0))
        if h then
            Osi.CharacterLevelUpTo(h, math.max(1, SM.Level(owner)))
            Osi.ApplyStatus(h, "SM_WATCH_ZEAL", -1.0, 1, h)
            Osi.SetFaction(h, "Evil NPC")
            Osi.SetTag(h, "SM_KORVIN_HELPER")
            pcall(Osi.CharacterSetCustomName, h, SM.T("korvin_helper"))  -- the template's own name reads «New male human character»
            -- loot (act1.js LOOT): a magister may carry the Order's report to Korvin
            if SM.Loot and math.random(100) <= SM.Loot.ReportChance then pcall(Osi.ItemTemplateAddTo, SM.Loot.OrderReport, h, 1, 0) end
            v.Helpers[#v.Helpers + 1] = h
        end
    end
    Osi.EnterCombat(k, owner)
    Bark(k, "korvin_fight")
    Bark(owner, "lantern_hint")
    Osi.TimerLaunch(POLL, 700)
    SM.Log("Korvin fight")
end

local function JoinOddo(owner)
    if Osi.GlobalGetFlag("SM_OddoJoined") == 1 then return end
    Osi.GlobalSetFlag("SM_OddoJoined")
    local rec = { Template = SM.OddoTemplate, Name = SM.T("oddo"), Level = SM.Level(owner), Type = "NECRO", Elite = true, Unique = "ODDO" }
    SM.AddToRoster(owner, rec)
    -- a full army (the held shadows came back first): one steps back into the heir's shadow, so the freed chronicler
    -- stands on the field – his first talk after the choice needs him there (demo_korvin 2026-10-22: never opened)
    local live = SM.LiveShadows(owner)
    if #live >= SM.ArmyCap(owner) then
        for i = #live, 1, -1 do
            local _, r = SM.RecOf(live[i])
            if r ~= nil and r.Unique == nil then SM.DismissOne(owner, live[i]) break end
        end
    end
    SM.SummonOne(owner, rec)
    for _, e in ipairs(SM.ArmyList(owner)) do if e.Rec == rec and e.Summon then Bark(e.Summon, "oddo_free") end end
    SM.Log("Oddo joins")
end

local function GivePage(owner, n)
    if Osi.GlobalGetFlag("SM_PageHave_" .. n) == 1 or Osi.GlobalGetFlag("SM_PageDone_" .. n) == 1 then return false end
    Osi.ItemTemplateAddTo(SM.PageTemplates[n], owner, 1, 1)
    Osi.GlobalSetFlag("SM_PageHave_" .. n)
    SM.Quest("SM_Pages", "SM_Pages_Start")  -- the journal tells where the rest come from
    SM.Log("page found", n)
    return true
end
SM.GivePage = GivePage

-- Armour broken (or the fight ends some other way): the lantern bursts.
local function BreakLantern(owner)
    local v = V()
    if not v.Lantern then return end
    v.Lantern = false
    Osi.RemoveStatus(v.Korvin, "SM_LANTERN")
    Bark(v.Korvin, "korvin_broken")
    Osi.PlayEffect(v.Korvin, "SM_FX_Rise", "")
    for _, rec in ipairs(SM.Vars().Shadows[owner] or {}) do
        if rec.Lantern then rec.Lantern = nil; SM.SummonOne(owner, rec) end
    end
    JoinOddo(owner)
    GivePage(owner, 7)  -- the letter was in the lantern with him
    SM.Log("lantern broken")
end
SM.BreakLantern = BreakLantern

-- Each of Korvin's turns while the lantern burns: one shadow of the army (never a unique one) is drawn in.
local function Pull(owner)
    local held = 0
    for _, rec in ipairs(SM.Vars().Shadows[owner] or {}) do if rec.Lantern then held = held + 1 end end
    if held >= LANTERN_HOLDS then return false end
    for _, g in ipairs(SM.LiveShadows(owner)) do
        local _, rec = SM.RecOf(g)
        if rec ~= nil and rec.Unique == nil then
            rec.Lantern = true
            SM.DismissOne(owner, g)
            Bark(V().Korvin, "korvin_pull")
            Bark(owner, "oddo_inside" .. math.random(1, 3))
            SM.Log("lantern pulls", rec.Name)
            return true
        end
    end
    return false
end
SM.LanternPull = Pull

local function Yield(owner)
    local v = V()
    if v.Yielded then return end
    v.Yielded = true
    BreakLantern(owner)
    Osi.SetFaction(v.Korvin, "Neutral NPC")
    for _, h in ipairs(v.Helpers or {}) do
        if Alive(h) then Osi.PlayEffect(h, "SM_FX_Emerge", "") pcall(Osi.SetOnStage, h, 0) end
    end
    SM.Log("Korvin yields")
end

-- The flare burns the shadows of the army near him (a share of their vitality; it does not kill on its own).
local function Scorch(owner)
    local k = V().Korvin
    local n = 0
    for _, g in ipairs(SM.LiveShadows(owner)) do
        local d = SM.PosDist(g, k)
        local ch = Ext.GetCharacter(g)
        if d ~= nil and d <= SCORCH_DIST and ch and ch.Stats and ch.Stats.MaxVitality > 0 then
            local pct = ch.Stats.CurrentVitality * 100 / ch.Stats.MaxVitality
            Osi.CharacterSetHitpointsPercentage(g, math.max(SCORCH_FLOOR, pct - SCORCH_PCT))
            Osi.PlayEffect(g, "RS3_FX_Skills_Fire_Impact_02", "")
            Bark(g, "lantern_scorch")
            n = n + 1
        end
    end
    local hd = SM.PosDist(owner, k)
    if hd ~= nil and hd <= SCORCH_DIST then SM.HurtPct(owner, SCORCH_HERO_PCT, HERO_FLOOR, "RS3_FX_Skills_Fire_Impact_02", "lantern_scorch_hero") end
    SM.Log("lantern scorches", n, "heir", hd ~= nil and hd <= SCORCH_DIST)
    return n
end
SM.LanternScorch = Scorch

-- His turn: the armour broken after a flare comes back (it did not count), the lantern draws a shadow in.
local function KorvinTurn(owner)
    local v = V()
    if v.Warded then
        v.Warded = false
        local ch = Ext.GetCharacter(v.Korvin)
        if ch and ch.Stats and ch.Stats.CurrentArmor < ch.Stats.MaxArmor then
            pcall(function() ch.Stats.CurrentArmor = ch.Stats.MaxArmor end)
            Osi.PlayEffect(v.Korvin, "RS3_FX_GP_Status_Blessed_01", "")
        end
    end
    pcall(Pull, owner)
    -- the beam: he turns the lantern on the heir
    if v.Lantern and Alive(v.Korvin) then
        pcall(Osi.CharacterLookAt, v.Korvin, owner, 0)
        Bark(v.Korvin, "korvin_beam")
        SM.HurtPct(owner, BEAM_PCT, HERO_FLOOR, "RS3_FX_GP_Status_Blessed_01", "lantern_beam")
        SM.Log("lantern beam on the heir")
    end
end
SM.KorvinTurn = KorvinTurn

Ext.RegisterOsirisListener("ObjectTurnStarted", 1, "after", function(obj)
    local v = V()
    if v.Lantern and SM.Guid(obj) == v.Korvin then
        local owner = SM.Customer()
        if owner then KorvinTurn(owner) end
    end
end)

local function Poll()
    local v = V()
    local owner = SM.Customer()
    local k = v.Korvin
    if owner == nil or not Alive(k) then return end
    local ch = Ext.GetCharacter(k)
    -- after a flare the next break waits for his turn (v.Warded): the armour stays broken, the blows reach his body
    if v.Lantern and not v.Warded and ch and ch.Stats and ch.Stats.CurrentArmor <= 0 then
        -- the lantern flares: his armour comes back and it snatches a shadow – the third break bursts it
        v.Flares = (v.Flares or 1) - 1
        if v.Flares > 0 then
            pcall(function() ch.Stats.CurrentArmor = ch.Stats.MaxArmor end)
            Osi.PlayEffect(k, "RS3_FX_GP_Status_Blessed_01", "")
            Bark(k, "korvin_flare")
            Bark(owner, "lantern_flares_" .. v.Flares)
            Pull(owner)
            Scorch(owner)
            v.Warded = true
            SM.Log("lantern flares, left", v.Flares)
        else
            BreakLantern(owner)
        end
    end
    local pct = ch and ch.Stats and ch.Stats.MaxVitality > 0 and ch.Stats.CurrentVitality * 100 / ch.Stats.MaxVitality or 100
    if not v.Yielded and not v.Lantern and pct <= 20 then Yield(owner) end  -- the lantern first: he yields only after it bursts
    if v.Yielded and Osi.CharacterIsInCombat(owner) == 0 then
        Osi.Proc_StartDialog(0, "SM_KorvinYield", k, owner)
        return  -- done polling
    end
    Osi.TimerLaunch(POLL, 700)
end

-- After the yield dialog: act on the answer a moment later (the dialog must close first).
local function Outcome(owner)
    local v = V()
    local k = v.Korvin
    if not Alive(k) then return end
    -- His keepsake for each ending (act1.js LOOT; gengear.js ARM_SM_WatchLantern, WPN_SM_KorvinStaff).
    local function Keepsake(what)
        if what == "book" then pcall(Osi.ItemTemplateAddTo, SM.Loot.KorvinBook, owner, 1, 1)
        else pcall(SM.GiveGoods, owner, what, SM.Level(owner)) end
    end
    if Osi.GlobalGetFlag("SM_KorvinSpared") == 1 then
        Keepsake("ST_SM_WatchLantern")  -- he leaves the lantern to the one who opened it
        Osi.PlayEffect(k, "SM_FX_Emerge", "")
        pcall(Osi.SetOnStage, k, 0)
        SM.Quest("SM_Lantern", "SM_Lantern_Spared", true)
    elseif Osi.GlobalGetFlag("SM_KorvinBound") == 1 then
        Osi.CharacterSetImmortal(k, 0)
        Osi.CharacterDie(k, 0, "Physical", "NULL_00000000-0000-0000-0000-000000000000")
        v.BindCorpse = k
        Keepsake("book")  -- his book of forms falls from the robe
        Osi.TimerLaunch("SM_KorvinBind", 1200)
        SM.Quest("SM_Lantern", "SM_Lantern_Bound", true)
    elseif Osi.GlobalGetFlag("SM_KorvinExecuted") == 1 then
        Osi.CharacterSetImmortal(k, 0)
        Keepsake("ST_SM_KorvinStaff")
        Osi.CharacterDie(k, 0, "Physical", owner)
        SM.Quest("SM_Lantern", "SM_Lantern_Executed", true)
    end
    -- Oddo speaks first: his dialog opens on its own after the choice.
    for _, e in ipairs(SM.ArmyList(owner)) do
        if e.Rec.Unique == "ODDO" and e.Summon then v.OddoTalk = e.Summon Osi.TimerLaunch("SM_OddoFirstTalk", 2500) end
    end
end

-- ---------- pages ----------
-- A shadow rank-up (Ranks.lua) may bring back a page: pages 1–6 in order, at most two per act reached.
-- found/given count all 7 (the letter too); room = pages 1–6 the shadows may still remember in the lands reached.
local function PageState()
    local act = 1
    for n = 1, 4 do if Osi.GlobalGetFlag("SM_LoreAct_" .. n) == 1 then act = n end end
    local found, given, articles = 0, 0, 0
    for n = 1, PAGES do
        local done = Osi.GlobalGetFlag("SM_PageDone_" .. n) == 1
        if done or Osi.GlobalGetFlag("SM_PageHave_" .. n) == 1 then
            found = found + 1
            if n <= 6 then articles = articles + 1 end
        end
        if done then given = given + 1 end
    end
    return found, given, math.max(0, math.min(6, act * 2) - articles), articles
end
SM.PageState = PageState

-- «ещё N в этих землях» / «следующие – в новых землях» / «найдены все»
local function PagesLeft()
    local found, _, room, articles = PageState()
    if found >= PAGES or articles >= 6 then return SM.T("pages_all") end
    if room > 0 then return SM.T("pages_here", room) end
    return SM.T("pages_later")
end

function SM.OnRankUp(owner)
    if Osi.GlobalGetFlag("SM_OddoJoined") == 0 then return end
    local _, _, room, articles = PageState()
    if articles >= 6 then return end
    if room <= 0 then SM.Notify(owner, SM.T("page_slip")) return end
    for n = 1, 6 do
        if GivePage(owner, n) then SM.Notify(owner, SM.T("page_found", (PageState()))) return end
    end
end

-- Oddo's answer «Где искать страницы?»: the rule (texts act1.js pages_where) and the count, rewritten before he speaks.
local function PagesWhere()
    local found, given = PageState()
    local text = SM.T("pages_where") .. "<br><br>" .. SM.T("pages_tally", found, given, PagesLeft())
    if SM.DlgHandles and SM.DlgHandles.od_a_where then pcall(Ext.L10N.CreateTranslatedStringHandle, SM.DlgHandles.od_a_where, text) end
    return text
end
SM.PagesWhere = PagesWhere

local function HandOverPage(owner, n)
    if Osi.GlobalGetFlag("SM_PageDone_" .. n) == 1 then return end
    pcall(Osi.ItemTemplateRemoveFrom, SM.PageTemplates[n], owner, 1)
    Osi.GlobalSetFlag("SM_PageDone_" .. n)
    if n <= 6 then Osi.ApplyStatus(owner, "SM_PAGE_" .. n, -1.0, 1, owner) end
    if n == PAGES then SM.Quest("SM_Pages", "SM_Pages_Letter") end
    local done = 0
    for i = 1, PAGES do done = done + Osi.GlobalGetFlag("SM_PageDone_" .. i) end
    if done == PAGES then SM.Quest("SM_Pages", "SM_Pages_Done", true) end
    SM.Notify(owner, SM.T("page_given", done))
    SM.LegacyRefreshSoon(owner)
    SM.Log("page handed over", n)
end
SM.HandOverPage = HandOverPage

-- Oddo's chronicle: the line «Что пишешь о моём войске?» is rewritten with the army's veterans and named shadows.
local function Chronicle(owner)
    local list = {}
    for _, rec in ipairs(SM.Vars().Shadows[owner] or {}) do
        if rec.Unique == nil and (rec.Kills or 0) > 0 then list[#list + 1] = rec end
    end
    table.sort(list, function(a, b) return (a.Kills or 0) > (b.Kills or 0) end)
    local text
    if #list == 0 then
        text = SM.T("chron_empty")
    else
        local lines = {}
        for i = 1, math.min(5, #list) do lines[#lines + 1] = SM.T("chron_line", SM.ShadowTitle(list[i]), list[i].Kills or 0) end
        text = SM.T("chron_head") .. "<br>" .. table.concat(lines, "<br>") .. "<br>" .. SM.T(#list >= 3 and "chron_foot_many" or "chron_foot_few")
    end
    if SM.DlgHandles and SM.DlgHandles.od_a_chronicle then pcall(Ext.L10N.CreateTranslatedStringHandle, SM.DlgHandles.od_a_chronicle, text) end
end

-- ---------- events ----------
Ext.RegisterOsirisListener("GlobalFlagSet", 1, "after", function(flag)
    local owner = SM.Customer()
    if owner == nil then return end
    local ok, err = pcall(function()
        if flag == "SM_KorvinMet" then
            SM.Quest("SM_Lantern", "SM_Lantern_Hint")
            SM.Quest("SM_Lantern", "SM_Lantern_Met")
        elseif flag == "SM_KorvinFight" then
            StartFight(owner)
        elseif flag == "SM_KorvinSpared" or flag == "SM_KorvinBound" or flag == "SM_KorvinExecuted" then
            Osi.TimerLaunch(OUTCOME, 1500)
        elseif flag == "SM_PagesQuest" then
            SM.Quest("SM_Pages", "SM_Pages_Start")
        elseif flag == "SM_PagesWhere" then
            Osi.GlobalClearFlag(flag)
            SM.Quest("SM_Pages", "SM_Pages_Start")
            local found, given = PageState()
            SM.Notify(owner, SM.T("pages_count", found, given, PagesLeft()))
        else
            local n = tonumber(string.match(flag, "^SM_PageGive_(%d)$"))
            if n then Osi.GlobalClearFlag(flag) HandOverPage(owner, n) end
        end
    end)
    if not ok then SM.Log("act1 error:", err) end
end)

Ext.RegisterOsirisListener("TimerFinished", 1, "after", function(timer)
    local owner = SM.Customer()
    if owner == nil then return end
    local ok, err = pcall(function()
        if timer == POLL then Poll()
        elseif timer == WANDER then Wander()
        elseif timer == OUTCOME then Outcome(owner)
        elseif timer == "SM_KorvinBind" then
            local corpse = V().BindCorpse
            V().BindCorpse = nil
            if corpse then SM.DebugArise(owner, corpse) pcall(Osi.SetOnStage, corpse, 0) end
        elseif timer == "SM_OddoFirstTalk" then
            local g = V().OddoTalk
            V().OddoTalk = nil
            if g and Alive(g) then Chronicle(owner) pcall(PagesWhere) Osi.Proc_StartDialog(0, "SM_Oddo", g, owner) end
        end
    end)
    if not ok then SM.Log("act1 error:", err) end
end)

Ext.RegisterOsirisListener("DialogStarted", 2, "before", function(dialog, inst)
    if dialog ~= "SM_Oddo" then return end
    local owner = SM.Customer()
    if owner then pcall(Chronicle, owner) pcall(PagesWhere) end
end)

-- «Переписать начисто»: the heal is in the stats; the afflictions are erased here.
Ext.RegisterOsirisListener("CharacterUsedSkillOnTarget", 5, "after", function(char, target, skill, _, _)
    if skill ~= "Target_SMS_OddoRewrite" then return end
    local g = SM.Guid(target)
    if g == nil then return end
    for _, s in ipairs(AFFLICTIONS) do Osi.RemoveStatus(g, s) end
end)

-- Loads: the page gifts are permanent (put back if lost); a pending Korvin appears on a map with a hub.
Ext.RegisterOsirisListener("GameStarted", 2, "after", function()
    local owner = SM.Customer()
    if owner == nil then return end
    for n = 1, 6 do
        if Osi.GlobalGetFlag("SM_PageDone_" .. n) == 1 and Osi.HasActiveStatus(owner, "SM_PAGE_" .. n) == 0 then
            Osi.ApplyStatus(owner, "SM_PAGE_" .. n, -1.0, 1, owner)
        end
    end
    if V().KorvinPending and Osi.GlobalGetFlag("SM_LanternHint") == 1 then pcall(SM.SpawnKorvin, owner) end
    if V().Korvin and V().KorvinHome == nil and Alive(V().Korvin) then V().KorvinHome = { Osi.GetPosition(V().Korvin) } end
    Osi.TimerLaunch(WANDER, 3000)  -- the walk does not survive a load
    -- a fight interrupted by a load: keep watching it
    if V().Korvin and Osi.GlobalGetFlag("SM_KorvinFight") == 1 and not V().Yielded then Osi.TimerLaunch(POLL, 1500) end
    SM.LegacyRefreshSoon(owner)
end)
