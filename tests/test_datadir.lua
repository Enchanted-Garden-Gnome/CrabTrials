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

t.test("adopt copies the old files that the new folder doesn't have yet", function()
    local old, new = root .. "old/", root .. "new/"
    mkdir(old) mkdir(new)
    writeFile(old .. "records.lua", "return { a = 1 }")
    writeFile(old .. "run.lua", "return { island = 3 }")
    writeFile(new .. "run.lua", "return { island = 9 }")   -- newer, already there: kept
    local copied = datadir.adopt(old, new, { "records", "run", "settings" })
    t.eq(copied, { "records" })
    t.eq(readFile(new .. "records.lua"), "return { a = 1 }")
    t.eq(readFile(new .. "run.lua"), "return { island = 9 }")
    t.eq(readFile(old .. "records.lua"), "return { a = 1 }")   -- the old copy stays as it was
    -- a second start copies nothing
    t.eq(datadir.adopt(old, new, { "records", "run", "settings" }), {})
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
