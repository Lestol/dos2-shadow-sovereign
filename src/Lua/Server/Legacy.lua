-- «Наследие Первого Повелителя» (user note 2026-10-18: a permanent icon per gift would bury the portrait in icons).
-- Each gift (shard of memory, later pages of the Code, relics...) is a status WITHOUT an icon – it works but is not
-- shown. One visible status, SM_LEGACY, carries the list: its description is rewritten here with every gift the heir
-- has (SM.Legacy from Generated.lua: { status, name handle, description handle }).
local function Text(handle)
    local s = Ext.GetTranslatedString(handle, "")
    return s ~= nil and s or ""
end

function SM.LegacyRefresh(owner)
    if owner == nil or SM.Legacy == nil then return end
    local lines = {}
    for _, g in ipairs(SM.Legacy.Gifts) do
        if Osi.HasActiveStatus(owner, g[1]) == 1 then
            lines[#lines + 1] = "<font color=\"#B48CFF\">" .. Text(g[2]) .. "</font>: " .. Text(g[3])
        end
    end
    if #lines == 0 then
        Osi.RemoveStatus(owner, "SM_LEGACY")
        return
    end
    pcall(Ext.L10N.CreateTranslatedStringHandle, SM.Legacy.Desc, SM.T("legacy_head") .. "<br>" .. table.concat(lines, "<br>"))
    if Osi.HasActiveStatus(owner, "SM_LEGACY") == 0 then Osi.ApplyStatus(owner, "SM_LEGACY", -1.0, 1, owner) end
end

-- A status just applied is not active yet in the same tick: refresh a moment later (gifts call this).
local REFRESH_TIMER = "SM_LegacyRefreshTimer"
local pendingOwner = nil
function SM.LegacyRefreshSoon(owner)
    pendingOwner = owner
    Osi.TimerLaunch(REFRESH_TIMER, 600)
end
Ext.RegisterOsirisListener("TimerFinished", 1, "after", function(timer)
    if timer ~= REFRESH_TIMER or pendingOwner == nil then return end
    local owner = pendingOwner
    pendingOwner = nil
    local ok, err = pcall(SM.LegacyRefresh, owner)
    if not ok then SM.Log("legacy error:", err) end
end)
