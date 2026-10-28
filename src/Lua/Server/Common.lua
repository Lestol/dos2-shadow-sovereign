-- Shared helpers: logging to the SE console and to a file the developer can read.
SM = SM or {}

local logLines = {}

function SM.Log(...)
    local parts = {}
    for i = 1, select("#", ...) do
        parts[#parts + 1] = tostring(select(i, ...))
    end
    local line = "[ShadowSovereign] " .. table.concat(parts, " ")
    Ext.Print(line)
    logLines[#logLines + 1] = line
    -- The whole file is rewritten on every line: players keep it short; a dev run (tests) keeps 3000 so a full
    -- regression fits (300 lost the start of a cascade).
    if #logLines > (SM.DevMode and 3000 or 300) then
        table.remove(logLines, 1)
    end
    -- Saved to Documents\Larian Studios\Divinity Original Sin 2 Definitive Edition\Osiris Data\
    pcall(Ext.SaveFile, "ShadowSovereign_log.txt", table.concat(logLines, "\n"))
end

function SM.Vars()
    PersistentVars.Shadows = PersistentVars.Shadows or {}   -- [ownerGuid] = { {Template, Name, Level}, ... }
    PersistentVars.Active = PersistentVars.Active or {}     -- [ownerGuid] = { summonGuid, ... }
    PersistentVars.Fails = PersistentVars.Fails or {}       -- [corpseGuid] = failed attempts
    return PersistentVars
end

-- Osiris returns GUIDSTRINGs as "Name_xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"; keep the GUID part.
function SM.Guid(s)
    if s == nil then return nil end
    return string.sub(s, -36)
end

function SM.Level(char)
    local lvl = Osi.CharacterGetLevel(char)
    return lvl or 1
end

function SM.Exists(obj)
    return obj ~= nil and Osi.ObjectExists(obj) == 1
end

function SM.IsAlive(char)
    return SM.Exists(char) and Osi.CharacterIsDead(char) == 0
end

function SM.DisplayName(char)
    local handle, ref = Osi.CharacterGetDisplayName(char)
    if handle ~= nil then
        local s = Ext.GetTranslatedString(handle, ref or "")
        if s ~= nil and s ~= "" then return s, handle end
    end
    return ref or SM.T("shadow"), handle
end

-- Name of the enemy a shadow was made from, in the current game language (the roster keeps the localization
-- handle; plain Name is the text from the language the shadow was bound in, used as fallback).
function SM.RecName(rec)
    if rec.NameHandle ~= nil then
        local s = Ext.GetTranslatedString(rec.NameHandle, "")
        if s ~= nil and s ~= "" then return s end
    end
    return tostring(rec.Name)
end

-- A text in the game's language: SM.Texts (Generated.lua) holds its localization handle and the Russian fallback.
function SM.T(key, ...)
    local e = SM.Texts and SM.Texts[key]
    local text = key
    if e ~= nil then
        local ok, s = pcall(Ext.GetTranslatedString, e[1], e[2])
        text = (ok and s ~= nil and s ~= "") and s or e[2]
    end
    if select("#", ...) > 0 then return string.format(text, ...) end
    return text
end

-- Messages that must be read (user report 2026-10-20: the game's notification fades before it can be read).
--   SM.Notify(char, text)          – the notification, shown three times in a row (queued: ~9 s instead of ~3)
--   SM.Notify(char, text, "story") – a story turn: a message box that stays until the player closes it
SM.NotifyRepeat = 3
function SM.Notify(char, text, kind)
    if char == nil or text == nil then return end
    -- a box accepted during a fight crashes the game (2026-10-21): in combat only the notification
    if kind == "story" and Osi.CharacterIsInCombat(char) ~= 1 and pcall(Osi.OpenMessageBox, char, text) then return end
    for _ = 1, SM.NotifyRepeat do Osi.ShowNotification(char, text) end
end

-- Can shadows hurt it at all? Invulnerable things, totems and objects posing as characters (orbs, crystals: physical
-- resistance 100+, no armour to crack) are not targets – hitting them wastes the turn and "Shattered Armour" fails on
-- them with an engine error.
-- Characters taken off the stage (story NPCs, removed ones) still exist and keep a position: a shadow ordered to
-- attack one stood idle the whole turn (2026-10-18). Unknown → treat as on stage.
function SM.OnStage(g)
    local ok, on = pcall(Osi.ObjectIsOnStage, g)
    return not ok or on ~= 0
end

-- A boss's scripted blow: a share of the maximum vitality, never below floorPct (a scripted blow does not kill), with
-- an effect and a line over the victim. Returns true if it landed.
function SM.HurtPct(g, pct, floorPct, fx, barkKey)
    local ch = g and Ext.GetCharacter(g)
    if ch == nil or ch.Stats == nil or ch.Stats.MaxVitality <= 0 or Osi.CharacterIsDead(g) == 1 then return false end
    local cur = ch.Stats.CurrentVitality * 100 / ch.Stats.MaxVitality
    Osi.CharacterSetHitpointsPercentage(g, math.max(floorPct, cur - pct))
    if fx then Osi.PlayEffect(g, fx, "") end
    if barkKey then Osi.CharacterStatusText(g, SM.T(barkKey)) end
    return true
end

-- Distance by positions (Osi.GetDistanceTo reports a stale place for a freshly summoned shadow for seconds).
function SM.PosDist(a, b)
    local ok, ax, _, az = pcall(Osi.GetPosition, a)
    local ok2, bx, _, bz = pcall(Osi.GetPosition, b)
    if not ok or not ok2 or ax == nil or bx == nil then return nil end
    return math.sqrt((ax - bx) ^ 2 + (az - bz) ^ 2)
end

function SM.Hurtable(g)
    local ch = Ext.GetCharacter(g)
    if ch == nil or ch.Stats == nil then return false end
    if Osi.HasActiveStatus(g, "INVULNERABLE") == 1 then return false end
    if not SM.OnStage(g) then return false end
    local totem = false
    pcall(function() totem = ch.Totem == true end)
    if totem then return false end
    local st = ch.Stats
    if (st.MaxVitality or 0) <= 1 then return false end
    if (st.PhysicalResistance or 0) >= 100 and (st.MaxArmor or 0) == 0 then return false end
    return true
end

-- The Monarch: the player character who knows "Пленение тени".
function SM.Monarch()
    for _, g in pairs(Ext.GetAllCharacters()) do
        local ch = Ext.GetCharacter(g)
        if ch ~= nil and ch.IsPlayer and Osi.CharacterHasSkill(g, "Target_SM_Arise") == 1 then return SM.Guid(g) end
    end
    return nil
end

-- Whom the shadow merchants serve: the Sovereign, or – before anyone has learned Bind Shadow (the mod added to a game
-- in progress, the books are still to be bought) – the host character.
function SM.Customer()
    local m = SM.Monarch()
    if m ~= nil then return m end
    local h = Osi.CharacterGetHostCharacter()
    return h and SM.Guid(h) or nil
end

-- Sales tier (1..4) of class goods at a level; SM.TierLevel comes from Generated.lua.
function SM.Tier(level)
    local tier = 1
    for t, from in ipairs(SM.TierLevel or { 1 }) do
        if level >= from then tier = t end
    end
    return tier
end

-- «Устав» (the difficulty code, ArmyMenu.lua): "free" (as before) or "strict". The mod has no "new game" flag: a save
-- that never held the mod's data has no Shadows key yet (SM.Vars() below creates it) – a new game, strict; an old save
-- without the key is free. pv: PersistentVars before SM.Vars() (tests pass their own table).
function SM.UstavDefault(pv)
    if pv.Ustav ~= nil then return pv.Ustav end
    return pv.Shadows == nil and "strict" or "free"
end
function SM.Strict(owner) return SM.Vars().Ustav == "strict" end

Ext.RegisterListener("SessionLoaded", function()
    PersistentVars.Ustav = SM.UstavDefault(PersistentVars)
    SM.Vars()
    SM.Log("loaded; Lua OK")
    SM.Log("ustav", PersistentVars.Ustav)
end)
