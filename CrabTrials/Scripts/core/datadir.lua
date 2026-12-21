-- Where the mod keeps its records, saved run and settings.
--
-- Since 1.4.0 that's the game's own save folder (%LOCALAPPDATA%/CrabChampions/Saved/CrabTrials/),
-- so deleting or replacing the mod folder to update it never takes your medals with it. Older
-- versions kept them in the mod's data/ folder: adopt() copies those over once.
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

-- Copies <name>.lua from fromDir to toDir for each name toDir doesn't have yet. The old files
-- stay where they are. Returns the names that were copied.
function datadir.adopt(fromDir, toDir, names)
    local copied = {}
    if fromDir == toDir then return copied end
    for _, name in ipairs(names) do
        local text = readAll(fromDir .. name .. ".lua")
        if text and readAll(toDir .. name .. ".lua") == nil then
            local f = io.open(toDir .. name .. ".lua", "wb")
            if f then
                local ok = f:write(text)
                f:close()
                if ok then copied[#copied + 1] = name end
            end
        end
    end
    return copied
end

return datadir
