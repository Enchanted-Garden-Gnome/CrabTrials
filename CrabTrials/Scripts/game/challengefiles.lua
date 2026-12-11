--[[
    The challenge files in Scripts/challenges, found through UE4SS's IterateGameDirectories() (plain
    Lua can't list a folder). Returns the names to require - "ninja" for ninja.lua, "my_thing" for a
    folder my_thing/ with a main.lua - or nil and why when the folder can't be listed, in which
    case main.lua falls back to challenges/index.lua alone.
--]]
local challengefiles = {}

-- Where the mod sits under the game's folder: UE4SS 4.0 keeps mods in Binaries/Win64/ue4ss/Mods,
-- older layouts in Binaries/Win64/Mods.
local LAYOUTS = {
    { "Binaries", "Win64", "ue4ss", "Mods" },
    { "Binaries", "Win64", "Mods" },
}

local function child(dir, name)
    local ok, sub = pcall(function() return dir[name] end)
    if ok and type(sub) == "table" then return sub end
    return nil
end

local function walk(dir, path)
    for _, name in ipairs(path) do
        dir = child(dir, name)
        if not dir then return nil end
    end
    return dir
end

local function fileNames(dir)
    local out = {}
    local files = child(dir, "__files") or {}
    for _, f in pairs(files) do
        local ok, name = pcall(function() return f.__name end)
        if ok and type(name) == "string" then out[#out + 1] = name end
    end
    return out
end

-- modName: the mod's folder name ("CrabTrials"). Returns names, or nil and a reason.
function challengefiles.list(modName)
    if type(IterateGameDirectories) ~= "function" then return nil, "IterateGameDirectories isn't available" end
    local ok, dirs = pcall(IterateGameDirectories)
    if not ok or type(dirs) ~= "table" then return nil, "IterateGameDirectories failed: " .. tostring(dirs) end
    local game = child(dirs, "Game")
    if not game then return nil, "no Game directory" end
    local folder
    for _, layout in ipairs(LAYOUTS) do
        local path = { table.unpack(layout) }
        for _, part in ipairs({ modName, "Scripts", "challenges" }) do path[#path + 1] = part end
        folder = walk(game, path)
        if folder then break end
    end
    if not folder then return nil, "challenges folder not found under the game folder" end

    local names = {}
    for _, file in ipairs(fileNames(folder)) do
        local base = file:match("^(.+)%.lua$")
        if base and base ~= "index" then names[#names + 1] = base end
    end
    -- folder challenges: challenges/<name>/main.lua
    for key, sub in pairs(folder) do
        if type(key) == "string" and key:sub(1, 2) ~= "__" and type(sub) == "table" then
            for _, file in ipairs(fileNames(sub)) do
                if file == "main.lua" then names[#names + 1] = key end
            end
        end
    end
    table.sort(names)
    return names
end

return challengefiles
