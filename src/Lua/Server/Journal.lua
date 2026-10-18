-- The game's quest journal (texts: src/Lore/lore.js JOURNAL, files: build.js → Story/Journal/*.lsx, like the official
-- ArmorSets mod). SM.Quest(quest, state) adds the quest on its first state and moves it on; each state is written once
-- (Global SM_QS_<state>), so a load or a repeated event never doubles an entry. close = true closes the quest.
function SM.Quest(quest, state, close)
    if Osi.GlobalGetFlag("SM_QS_" .. state) == 1 then return false end
    local owner = SM.Customer and SM.Customer() or SM.Monarch()
    if owner == nil then return false end
    if Osi.GlobalGetFlag("SM_QA_" .. quest) == 0 then
        Osi.QuestAdd(owner, quest)
        Osi.GlobalSetFlag("SM_QA_" .. quest)
    end
    Osi.QuestUpdate(owner, quest, state)
    Osi.GlobalSetFlag("SM_QS_" .. state)
    if close then Osi.QuestClose(owner, quest) end
    SM.Log("journal", quest, state)
    return true
end
