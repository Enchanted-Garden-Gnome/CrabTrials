-- Where the mod keeps its records, saved run and settings.
--
-- Since 1.4.0 that's the game's own save folder (%LOCALAPPDATA%/CrabChampions/Saved/CrabTrials/),
-- so deleting or replacing the mod folder to update it never takes your medals with it. Older
-- versions kept them in the mod's data/ folder: adopt() copies those over, once and never again.
local datadir = {}

-- "C:\Users\me\AppData\Local" -> "C:/Users/me/AppData/Local/CrabChampions/Saved/CrabTrials/"
-- (nil when there's no LOCALAPPDATA).
function datadir.saveFolder(localAppData)
    if type(localAppData) ~= "string" or localAppData == "" then return nil end
    local base = localAppData:gsub("\\", "/"):gsub("/+$", "")
    return base .. "/CrabChampions/Saved/CrabTrials/"
end

-- The folder as shown in the menu: "%LOCALAPPDATA%\CrabChampions\Saved\CrabTrials\" rather than
-- the full path, so a screenshot doesn't show your Windows user name (and it still works pasted
-- into Explorer's address bar).
function datadir.shown(dir, localAppData)
    local path = tostring(dir):gsub("\\", "/")
    if type(localAppData) == "string" and localAppData ~= "" then
        local base = localAppData:gsub("\\", "/"):gsub("/+$", "")
        if path:sub(1, #base + 1):lower() == (base .. "/"):lower() then
            path = "%LOCALAPPDATA%/" .. path:sub(#base + 2)
        end
    end
    return (path:gsub("/", "\\"))
end

local function readAll(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local text = f:read("a")
    f:close()
    return text
end

local function writeAll(path, text)
    local f = io.open(path, "wb")
    if not f then return false end
    local wrote = f:write(text)
    return f:close() and wrote and true or false
end

-- In the new folder: the old files were dealt with. Whatever goes missing after that (the run once
-- it's over, records deleted by hand) stays gone instead of coming back from the old folder.
datadir.MARKER = "old data copied.txt"
local MARKER_TEXT = "Crab Trials copies the records of versions before 1.4.0 into this folder once.\r\n"
    .. "This file tells it that's done. Leave it here.\r\n"

-- The first time only: copies <name>.lua from fromDir to toDir for each name. A toDir that already
-- has any of them is in use (1.4.0 left no marker), so nothing is copied into it. The old files
-- stay where they are.
-- Returns the names that were copied; or nil and what went wrong, with nothing left in toDir, so
-- the next start tries again.
function datadir.adopt(fromDir, toDir, names)
    local copied = {}
    if fromDir == toDir or readAll(toDir .. datadir.MARKER) then return copied end
    for _, name in ipairs(names) do
        for _, ending in ipairs({ ".lua", ".new.lua", ".bad.lua" }) do   -- (see core/store.lua)
            if readAll(toDir .. name .. ending) then
                writeAll(toDir .. datadir.MARKER, MARKER_TEXT)
                return copied
            end
        end
    end
    for _, name in ipairs(names) do
        local text = readAll(fromDir .. name .. ".lua")
        if text then
            if not writeAll(toDir .. name .. ".lua", text) then
                copied[#copied + 1] = name
                for _, done in ipairs(copied) do os.remove(toDir .. done .. ".lua") end
                return nil, "couldn't write " .. name .. ".lua"
            end
            copied[#copied + 1] = name
        end
    end
    if #copied > 0 then writeAll(toDir .. datadir.MARKER, MARKER_TEXT) end
    return copied
end

return datadir
