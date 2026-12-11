-- game/challengefiles.lua against a fake IterateGameDirectories (shape as UE4SS documents it:
-- directories by name, files in __files with __name).
local t = require("lib.t")

local function files(...)
    local out = {}
    for i, n in ipairs({ ... }) do out[i] = { __name = n } end
    return out
end

local function fakeGame(modsPath, challengesDir)
    local root = {}
    local dir = root
    for _, part in ipairs(modsPath) do dir[part] = {} dir = dir[part] end
    dir.CrabTrials = { Scripts = { challenges = challengesDir } }
    return function() return { Game = root } end
end

local function load()
    package.loaded["game.challengefiles"] = nil
    return require("game.challengefiles")
end

t.test("challenge files: .lua files and folders with main.lua; not index.lua, other files or helper folders", function()
    IterateGameDirectories = fakeGame({ "Binaries", "Win64", "ue4ss", "Mods" }, {
        __files = files("ninja.lua", "index.lua", "notes.txt", "aura.lua"),
        big_one = { __files = files("main.lua", "parts.lua") },
        helpers = { __files = files("util.lua") },
    })
    local names, why = load().list("CrabTrials")
    t.eq(names, { "aura", "big_one", "ninja" }, tostring(why))
end)

t.test("challenge files: the older Mods layout is found too", function()
    IterateGameDirectories = fakeGame({ "Binaries", "Win64", "Mods" }, { __files = files("ninja.lua") })
    t.eq((load().list("CrabTrials")), { "ninja" })
end)

t.test("challenge files: nil and a reason when the folder can't be listed", function()
    IterateGameDirectories = nil
    local names, why = load().list("CrabTrials")
    t.eq(names, nil)
    t.ok(why:find("isn't available", 1, true), why)
    IterateGameDirectories = function() error("boom") end
    names, why = load().list("CrabTrials")
    t.eq(names, nil)
    t.ok(why:find("boom", 1, true), why)
    IterateGameDirectories = fakeGame({ "Binaries", "Win64", "ue4ss", "Mods" }, nil)
    names, why = load().list("CrabTrials")
    t.eq(names, nil)
    t.ok(why:find("not found", 1, true), why)
end)

return t.run()
