-- Player guides (src/Lore/guide.js, built by tools/build.js into SM.Guides): four readable books every Sovereign gets
-- once per save. Given on a load / new region (GameStarted) and when «Пленение тени» is learned (the mod added to a game
-- in progress), never on the character creation screen (the creation level is left behind with its inventory state).
-- PersistentVars.Guides[guid] = true marks who got them: sold or thrown away, they are not given again (the shadow
-- merchants always sell them, Traders.lua). Each Sovereign of the party (multiplayer, a companion) gets their own set.

local GIVE_TIMER = "SM_GuidesGive"

local function InCreation(g)
    local ch = Ext.GetCharacter(g)
    return ch ~= nil and string.find(tostring(ch.CurrentLevel), "Character_Creation", 1, true) ~= nil
end

local function Given()
    PersistentVars.Guides = PersistentVars.Guides or {}
    return PersistentVars.Guides
end
SM.GuidesGiven = Given

-- Give the set to one Sovereign if they have never had it. Returns the number of books given.
function SM.GiveGuides(g)
    g = SM.Guid(g)
    if g == nil or Given()[g] or SM.Guides == nil then return 0 end
    if InCreation(g) then return 0 end
    local n = 0
    for _, b in ipairs(SM.Guides) do
        local ok = pcall(Osi.ItemTemplateAddTo, b.Template, g, 1, 1)
        if ok then n = n + 1 end
    end
    Given()[g] = true
    SM.Log("guides given", n, "to", SM.DisplayName(g), string.sub(g, 1, 8))
    return n
end

-- Every Sovereign of the players (knows «Пленение тени»; shadows the player steers are not Sovereigns).
function SM.GuidesPass()
    local total = 0
    for _, g in pairs(Ext.GetAllCharacters()) do
        local ch = Ext.GetCharacter(g)
        g = SM.Guid(g)
        if ch ~= nil and ch.IsPlayer and Osi.IsTagged(g, "SM_SHADOW") == 0 and Osi.CharacterIsDead(g) == 0
            and Osi.CharacterHasSkill(g, "Target_SM_Arise") == 1 then
            local ok, n = pcall(SM.GiveGuides, g)
            if ok then total = total + n else SM.Log("guides error:", n) end
        end
    end
    return total
end

local function Soon(ms)
    Osi.TimerCancel(GIVE_TIMER)  -- Osiris timers live in the save: never stack copies
    Osi.TimerLaunch(GIVE_TIMER, ms)
end

Ext.RegisterOsirisListener("GameStarted", 2, "after", function() Soon(3000) end)
Ext.RegisterOsirisListener("CharacterLearnedSkill", 2, "after", function(char, skill)
    if skill == "Target_SM_Arise" then Soon(1500) end
end)
Ext.RegisterOsirisListener("TimerFinished", 1, "after", function(timer)
    if timer ~= GIVE_TIMER then return end
    local ok, err = pcall(SM.GuidesPass)
    if not ok then SM.Log("guides error:", err) end
end)
