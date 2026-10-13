-- Shared helpers: logging to the SE console and to a file the developer can read.
SM = SM or {}

local logLines = {}

function SM.Log(...)
    local parts = {}
    for i = 1, select("#", ...) do
        parts[#parts + 1] = tostring(select(i, ...))
    end
    local line = "[ShadowMonarch] " .. table.concat(parts, " ")
    Ext.Print(line)
    logLines[#logLines + 1] = line
    if #logLines > 300 then
        table.remove(logLines, 1)
    end
    -- Saved to Documents\Larian Studios\Divinity Original Sin 2 Definitive Edition\Osiris Data\
    pcall(Ext.SaveFile, "ShadowMonarch_log.txt", table.concat(logLines, "\n"))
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
        if s ~= nil and s ~= "" then return s end
    end
    return ref or "Тень"
end

Ext.RegisterListener("SessionLoaded", function()
    SM.Vars()
    SM.Log("loaded; Lua OK")
end)
