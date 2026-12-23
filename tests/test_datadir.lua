local t = require("lib.t")
local datadir = require("core.datadir")

local base = (os.getenv("TEMP") or "."):gsub("\\", "/")
local root = string.format("%s/crabtrials_datadir_%d_%d/", base, os.time(), math.random(1, 1e9))
local function mkdir(dir) os.execute('mkdir "' .. dir:gsub("/", "\\"):gsub("\\$", "") .. '" 2>nul') end
local function readFile(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local s = f:read("a")
    f:close()
    return s
end
local function writeFile(path, text)
    local f = assert(io.open(path, "wb"))
    f:write(text)
    f:close()
end

t.test("the save folder sits next to the game's own saves", function()
    t.eq(datadir.saveFolder("C:\\Users\\me\\AppData\\Local"), "C:/Users/me/AppData/Local/CrabChampions/Saved/CrabTrials/")
    t.eq(datadir.saveFolder("C:/x/"), "C:/x/CrabChampions/Saved/CrabTrials/")
    t.eq(datadir.saveFolder(nil), nil)
    t.eq(datadir.saveFolder(""), nil)
end)

local NAMES = { "records", "run", "settings" }
local folders = 0
-- A fresh pair of folders: old (the mod's data/ folder) and new (the save folder).
local function pair()
    folders = folders + 1
    local old, new = root .. folders .. "/old/", root .. folders .. "/new/"
    mkdir(old) mkdir(new)
    return old, new
end

t.test("the first update from an older version copies records, run and settings", function()
    local old, new = pair()
    for _, name in ipairs(NAMES) do writeFile(old .. name .. ".lua", "return { " .. name .. " = 1 }") end
    t.eq(datadir.adopt(old, new, NAMES), NAMES)
    for _, name in ipairs(NAMES) do
        t.eq(readFile(new .. name .. ".lua"), "return { " .. name .. " = 1 }")
        t.eq(readFile(old .. name .. ".lua"), "return { " .. name .. " = 1 }")   -- the old copy stays as it was
    end
end)

t.test("after that nothing is ever copied again, whichever file is missing later", function()
    local old, new = pair()
    for _, name in ipairs(NAMES) do writeFile(old .. name .. ".lua", "return {}") end
    datadir.adopt(old, new, NAMES)
    os.remove(new .. "run.lua")   -- the run ended
    t.eq(datadir.adopt(old, new, NAMES), {})
    t.eq(readFile(new .. "run.lua"), nil)
    os.remove(new .. "records.lua")
    os.remove(new .. "settings.lua")
    t.eq(datadir.adopt(old, new, NAMES), {})   -- every file gone (records reset by hand)
    for _, name in ipairs(NAMES) do t.eq(readFile(new .. name .. ".lua"), nil) end
end)

t.test("a save folder 1.4.0 already moved to gets no old run", function()
    local old, new = pair()
    writeFile(old .. "records.lua", "return { a = 1 }")
    writeFile(old .. "run.lua", "return { ids = {} }")
    writeFile(new .. "records.lua", "return { a = 2 }")   -- 1.4.0 left no sign of its own that it copied
    t.eq(datadir.adopt(old, new, NAMES), {})
    t.eq(readFile(new .. "run.lua"), nil)
    t.eq(readFile(new .. "records.lua"), "return { a = 2 }")
    os.remove(new .. "records.lua")
    t.eq(datadir.adopt(old, new, NAMES), {})   -- remembered from now on
end)

t.test("a folder with only an unreadable or half-saved records file is in use too", function()
    for _, name in ipairs({ "records.bad.lua", "records.new.lua" }) do
        local old, new = pair()
        writeFile(old .. "run.lua", "return {}")
        writeFile(new .. name, "x")
        t.eq(datadir.adopt(old, new, NAMES), {})
    end
end)

t.test("a copy that fails half-way leaves nothing behind and is tried again", function()
    local old, new = pair()
    writeFile(old .. "records.lua", "return { a = 1 }")
    writeFile(old .. "run.lua", "return {}")
    mkdir(new .. "run.lua")   -- a folder in the way: run.lua can't be written
    local copied, err = datadir.adopt(old, new, NAMES)
    t.eq(copied, nil)
    t.ok(tostring(err):find("run", 1, true), tostring(err))
    t.eq(readFile(new .. "records.lua"), nil)
    os.execute('rmdir "' .. (new .. "run.lua"):gsub("/", "\\") .. '"')
    t.eq(datadir.adopt(old, new, NAMES), { "records", "run" })
end)

t.test("adopt from a folder that doesn't exist copies nothing", function()
    t.eq(datadir.adopt(root .. "nowhere/", root .. "new/", { "records" }), {})
end)

t.test("adopt into the same folder does nothing", function()
    t.eq(datadir.adopt(root .. "old/", root .. "old/", { "records" }), {})
end)

t.test("the folder is shown with %LOCALAPPDATA% instead of the user's own path", function()
    t.eq(datadir.shown("C:/Users/me/AppData/Local/CrabChampions/Saved/CrabTrials/", "C:\\Users\\me\\AppData\\Local"),
        "%LOCALAPPDATA%\\CrabChampions\\Saved\\CrabTrials\\")
    -- the mod's own data folder (the fallback) is shown as it is
    t.eq(datadir.shown("D:/Games/Mods/CrabTrials/data/", "C:\\Users\\me\\AppData\\Local"),
        "D:\\Games\\Mods\\CrabTrials\\data\\")
    t.eq(datadir.shown("C:/x/y/", nil), "C:\\x\\y\\")
end)

return t.run()
