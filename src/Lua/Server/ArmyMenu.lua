-- «Смотр войска»: out of combat, a one-speaker dialog lists the army (one line per shadow, SM.ArmyMenu.Slots from
-- build.js). Before it opens each line's text is rewritten (Ext.L10N.CreateTranslatedStringHandle) and only filled
-- lines are shown (Global flag SM_ArmySlot_<i>). A picked line sets SM_ArmyPick_<i>: that shadow is summoned or
-- dismissed and the menu opens again with fresh lines.
local SKILL_MENU = "Shout_SM_ArmyMenu"
local REOPEN_TIMER = "SM_ArmyMenuReopen"
local menu = { owner = nil, list = {} }

local function SetLine(i, text)
    local handle = SM.ArmyMenu.Slots[i]
    pcall(Ext.L10N.CreateTranslatedStringHandle, handle, text)
end

local function Open(owner)
    local list = SM.ArmyList(owner)
    if #list == 0 then
        Osi.CharacterStatusText(owner, SM.T("armyNone"))
        return
    end
    menu.owner, menu.list = owner, list
    for i = 1, #SM.ArmyMenu.Slots do
        local e = list[i]
        if e ~= nil then
            local text = SM.ShadowTitle(e.Rec) .. ", " .. SM.T("level_short", e.Rec.Level or 1)
            if e.Summon ~= nil then text = "<font color=\"#B48CFF\">" .. text .. " " .. SM.T("army_field") .. "</font>" end
            SetLine(i, text)
            Osi.GlobalSetFlag("SM_ArmySlot_" .. i)
        else
            Osi.GlobalClearFlag("SM_ArmySlot_" .. i)
        end
    end
    Osi.Proc_StartDialog(0, SM.ArmyMenu.Dialog, owner)  -- one-speaker story dialog (DialogStartOneSpeakerDialog is not callable)
end
SM.OpenArmyMenu = Open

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
    local e = i and menu.list[i]
    if e == nil then return end
    if e.Summon ~= nil and SM.IsAlive(e.Summon) then
        SM.DismissOne(owner, e.Summon)
    elseif not SM.SummonOne(owner, e.Rec) then
        Osi.CharacterStatusText(owner, SM.T("armyFull"))
    end
    Osi.TimerLaunch(REOPEN_TIMER, 400)  -- pick the next one
end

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

Ext.RegisterOsirisListener("SkillCast", 4, "after", function(char, skill)
    if skill ~= SKILL_MENU then return end
    local owner = SM.Guid(char)
    if Osi.CharacterIsInCombat(owner) == 1 then
        Osi.CharacterStatusText(owner, SM.T("notInCombat"))
        return
    end
    local ok, err = pcall(Open, owner)
    if not ok then SM.Log("army menu error:", err) end
end)
