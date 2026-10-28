-- «Смотр войска»: out of combat, a one-speaker dialog of generic lines (SM.ArmyMenu.Slots from build.js). Before it
-- opens each line's text is rewritten (Ext.L10N.CreateTranslatedStringHandle) and only filled lines are shown (Global
-- flag SM_ArmySlot_<i>). A picked line sets SM_ArmyPick_<i>; the menu reopens with fresh lines. The same lines serve
-- three screens (after a Nexus player's request, 1.5.4):
--   main    – line 1: army size on the field (cycles 1..max; under the strict code: the places taken of the will),
--             line 2: «Устав» (free / strict, switched here, never in combat; a switch opens a window with the whole
--             code, SM.CodeInfo), then the shadows (from menu.first); «call all» / «dismiss all». What the code does
--             is told in the greeting above the lines (a numbered hint line looked like something to pick – user's
--             note 2026-10-28)
--   shadow  – call / return, vanguard on/off, banish, back
--   confirm – yes, banish forever / no
local SKILL_MENU = "Shout_SM_ArmyMenu"
local REOPEN_TIMER = "SM_ArmyMenuReopen"
local menu = { owner = nil, list = {}, mode = "main", entry = nil, actions = {}, first = 2 }
local greeting = nil  -- tests: the greeting text shown last

local function SetLine(i, text)
    local handle = SM.ArmyMenu.Slots[i]
    pcall(Ext.L10N.CreateTranslatedStringHandle, handle, text)
end

local function SetGreeting(text)
    greeting = text
    if SM.ArmyMenu.Greeting then pcall(Ext.L10N.CreateTranslatedStringHandle, SM.ArmyMenu.Greeting, text) end
end
SM.ArmyMenuGreeting = function() return greeting end

local function ShowLines(lines)
    for i = 1, #SM.ArmyMenu.Slots do
        if lines[i] ~= nil then
            SetLine(i, lines[i])
            Osi.GlobalSetFlag("SM_ArmySlot_" .. i)
        else
            Osi.GlobalClearFlag("SM_ArmySlot_" .. i)
        end
    end
end

-- Highlights. The greeting and the message box take <font color>; the answer lines do not (the game paints them grey
-- / white itself, probe 2026-10-28) but take <b> – there the highlight is bold.
local GOLD = "#D9B15C"
local function Color(c, s) return "<font color='" .. c .. "'>" .. s .. "</font>" end
local function Bold(s) return "<b>" .. s .. "</b>" end

-- "{name} – {power}, {kills}{vanguard}{places}{field}": the order and the words of a shadow's line live in the texts
-- (army_entry, army_entry_story); an empty part is "" (the tags carry their own leading ", ").
local function Fill(text, parts) return (string.gsub(text, "{(%w+)}", function(k) return parts[k] or "" end)) end

local function EntryText(e)
    -- power, not the enemy's level: every shadow fights at the Sovereign's level, the power decides who is called
    local w = SM.ShadowWeight(e.Rec, menu.owner)
    local parts = {
        name = SM.ShadowTitle(e.Rec),
        power = SM.T("army_power", SM.ShadowPower(e.Rec)),
        kills = SM.T("army_kills", e.Rec.Kills or 0),
        vanguard = e.Rec.Vanguard and SM.T("army_vanguard") or "",
        places = w > 1 and SM.T("army_places", w) or "",  -- the strict code: an elite 2, a boss 3
        field = e.Summon ~= nil and Bold(SM.T("army_field")) or "",
    }
    return Fill(SM.T(e.Rec.Unique == nil and "army_entry" or "army_entry_story"), parts)
end

SM.ArmyEntryText = EntryText  -- tests

-- The window on a switch: the code's name in gold and its rules (the box text itself is built the same way by build.js,
-- key SM_CodeInfo_<code>). The box shows the title and 4 lines and does not scroll – keep code_info_* short.
function SM.CodeInfo(mode)
    return Color(GOLD, SM.T("code_title_" .. mode)) .. "<br>" .. SM.T("code_info_" .. mode)
end
SM.ArmyMenuFirst = function() return menu.first end  -- tests: the main screen's line of the first shadow
SM.ArmyMenuLastBox = function() return menu.lastBox end  -- tests: the key of the last code window
SM.ArmyMenuLine = function(i) return menu.lines and menu.lines[i] end  -- tests: a line's text as shown last

local function Open(owner)
    local list = SM.ArmyList(owner)
    if #list == 0 then
        Osi.CharacterStatusText(owner, SM.T("armyNone"))
        return
    end
    menu.owner, menu.list = owner, list
    local lines = {}
    if menu.mode == "main" then
        -- free: the size of the army out of the most it can be; strict: the places taken out of the will (one number
        -- that matters – the size line under the strict code once had four)
        if SM.Strict(owner) then
            lines[1] = SM.T("army_size_w", Bold(SM.FieldWeight(owner)), Bold(SM.ArmyCap(owner)))
        else
            lines[1] = SM.T("army_size", Bold(SM.ArmyCap(owner)), Bold(SM.ArmyMax(owner)))
        end
        local code = SM.Strict(owner) and "strict" or "free"
        lines[2] = SM.T("code_menu", Bold(SM.T("code_" .. code)))
        -- the code's word in the note (%s) is gold
        SetGreeting(SM.T("army_greet") .. "<br>" .. SM.T("code_note_" .. code, Color(GOLD, SM.T("code_word_" .. code))))
        menu.first = #lines + 1
        for i, e in ipairs(list) do lines[menu.first + i - 1] = EntryText(e) end
        Osi.GlobalSetFlag("SM_ArmyMain")
    else
        Osi.GlobalClearFlag("SM_ArmyMain")
        SetGreeting(SM.T("army_greet"))
        -- The chosen shadow, found again by its record (the list may have changed).
        local e = nil
        for _, x in ipairs(list) do if x.Rec == menu.entry then e = x end end
        if e == nil then menu.mode = "main" return Open(owner) end
        menu.actions = {}
        local function add(text, act) lines[#lines + 1] = text; menu.actions[#lines] = act end
        if menu.mode == "shadow" then
            add(EntryText(e), "back")
            add(SM.T(e.Summon ~= nil and "act_return" or "act_summon"), "toggle")
            add(SM.T(e.Rec.Vanguard and "act_vanguard_off" or "act_vanguard_on"), "vanguard")
            if e.Rec.Unique ~= nil then add(SM.T(e.Rec.Manual and "act_manual_off" or "act_manual_on"), "manual") end
            -- Sir Kael cannot be banished by mistake: only set free in his own dialog (ShadowQuest.lua).
            if e.Rec.Unique == "KAEL" then add(SM.T("kael_nobanish"), "shadow")
            elseif e.Rec.Unique ~= nil then add(SM.T("unique_nobanish", SM.ShadowTitle(e.Rec)), "shadow")
            else add(SM.T("act_banish"), "banish") end
            add(SM.T("act_back"), "back")
        else
            add(SM.T("banish_yes", SM.ShadowTitle(e.Rec)), "banish_yes")
            add(SM.T("banish_no"), "shadow")
        end
    end
    menu.lines = lines
    ShowLines(lines)
    Osi.Proc_StartDialog(0, SM.ArmyMenu.Dialog, owner)  -- one-speaker story dialog (DialogStartOneSpeakerDialog is not callable)
end
SM.OpenArmyMenu = function(owner)
    menu.mode, menu.entry = "main", nil
    Open(owner)
end

local function ShadowAction(owner, act)
    local e = nil
    for _, x in ipairs(SM.ArmyList(owner)) do if x.Rec == menu.entry then e = x end end
    if e == nil then menu.mode = "main" return end
    if act == "back" then
        menu.mode = "main"
    elseif act == "shadow" then
        menu.mode = "shadow"
    elseif act == "toggle" then
        if e.Summon ~= nil and SM.IsAlive(e.Summon) then
            SM.DismissOne(owner, e.Summon)
        elseif not SM.SummonOne(owner, e.Rec) then
            Osi.CharacterStatusText(owner, SM.T("armyFull"))
        end
    elseif act == "manual" then
        -- story shadows only: switch who steers it; on the field it rises again under the new hand
        e.Rec.Manual = (not e.Rec.Manual) or nil
        if e.Summon ~= nil and SM.IsAlive(e.Summon) then SM.DismissOne(owner, e.Summon) SM.SummonOne(owner, e.Rec, true) end
        -- the strict code: a shadow under the player's hand has all its skills at once, back under the army's – waits again
        for _, x in ipairs(SM.ArmyList(owner)) do
            if x.Rec == e.Rec and x.Summon ~= nil and SM.ThreadApply then pcall(SM.ThreadApply, x.Summon, owner) end
        end
        Osi.CharacterStatusText(owner, SM.T(e.Rec.Manual and "manual_on" or "manual_off", SM.ShadowTitle(e.Rec)))
    elseif act == "vanguard" then
        e.Rec.Vanguard = (not e.Rec.Vanguard) or nil
    elseif act == "banish" then
        menu.mode = "confirm"
    elseif act == "banish_yes" then
        SM.Banish(owner, e.Rec)
        Osi.CharacterStatusText(owner, SM.T("banished", SM.ShadowTitle(e.Rec)))
        menu.mode, menu.entry = "main", nil
    end
end

local function Pick(flag)
    local owner = menu.owner
    if owner == nil or not SM.IsAlive(owner) then return end
    if flag == "SM_ArmyPick_All" then
        SM.Army(owner)
        return
    elseif flag == "SM_ArmyPick_None" then
        SM.Dismiss(owner)
        return
    end
    local i = tonumber(string.match(flag, "^SM_ArmyPick_(%d+)$"))
    if i == nil then return end
    if menu.mode == "main" then
        if i == 1 then
            Osi.CharacterStatusText(owner, SM.T("army_limit", SM.CycleArmyLimit(owner)))
        elseif i == 2 then
            if Osi.CharacterIsInCombat(owner) == 1 then
                Osi.CharacterStatusText(owner, SM.T("code_in_combat"))
                return
            end
            local mode = SM.Strict(owner) and "free" or "strict"
            local out = SM.SetUstav(owner, mode)
            Osi.CharacterStatusText(owner, SM.T("code_set_" .. mode))
            if out > 0 then SM.Notify(owner, SM.T("code_overflow")) end
            -- the whole code in a window that stays until read (out of combat only: the switch is refused in a fight);
            -- the menu reopens under it. The box gets a key of the localization (build.js SM_CodeInfo_*), not the
            -- text: with the whole text as its message the game fell on «Accept» (2026-10-29)
            -- (MessageBoxClosed does not come for it: the menu cannot wait for the window)
            menu.lastBox = "SM_CodeInfo_" .. mode
            pcall(Osi.OpenMessageBox, owner, menu.lastBox)
        else
            local e = menu.list[i - menu.first + 1]
            if e == nil then return end
            menu.mode, menu.entry = "shadow", e.Rec
        end
    else
        local act = menu.actions[i]
        if act == nil then return end
        ShadowAction(owner, act)
    end
    Osi.TimerLaunch(REOPEN_TIMER, 400)
end
SM.ArmyMenuPick = Pick  -- tests

Ext.RegisterOsirisListener("GlobalFlagSet", 1, "after", function(flag)
    if string.sub(flag, 1, 12) ~= "SM_ArmyPick_" then return end
    Osi.GlobalClearFlag(flag)
    local ok, err = pcall(Pick, flag)
    if not ok then SM.Log("army menu error:", err) end
end)

Ext.RegisterOsirisListener("TimerFinished", 1, "after", function(timer)
    if timer ~= REOPEN_TIMER or menu.owner == nil then return end
    if Osi.CharacterIsInCombat(menu.owner) == 1 then return end
    local ok, err = pcall(Open, menu.owner)
    if not ok then SM.Log("army menu error:", err) end
end)

-- Not in the middle of a story scene: our dialog opened over the Hall of Echoes scene (the gods on the tree) left its
-- purple lighting on for the rest of the game – every shadow on the ground of act 2 tinted purple (Nexus 1.5.8,
-- not reproduced: the scene's script did not get to switch it back). region: tests.
local SCENE_REGIONS = { LV_HoE_Main = true }  -- the Hall of Echoes
local function SceneOn(owner, region)
    if SCENE_REGIONS[region or Osi.GetRegion(owner) or ""] then return true end
    local ok, rows = pcall(function() return Osi.DB_DialogPlayers:Get(nil, nil, nil) end)
    return ok and rows ~= nil and #rows > 0  -- any dialog going on in the party (a story scene is one)
end
SM.ArmyMenuSceneOn = SceneOn
SM.ArmyMenuSceneRegions = SCENE_REGIONS  -- tests: the refusal shown where the hero stands

Ext.RegisterOsirisListener("SkillCast", 4, "after", function(char, skill)
    if skill ~= SKILL_MENU then return end
    local owner = SM.Guid(char)
    if Osi.CharacterIsInCombat(owner) == 1 then
        Osi.CharacterStatusText(owner, SM.T("notInCombat"))
        return
    end
    if SceneOn(owner) then
        Osi.CharacterStatusText(owner, SM.T("notInScene"))
        return
    end
    local ok, err = pcall(SM.OpenArmyMenu, owner)
    if not ok then SM.Log("army menu error:", err) end
end)
