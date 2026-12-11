local t = require("lib.t")
local registry = require("core.registry")
local config = require("config")
local function F_count(lines, needle) return require("lib.fixtures").countMatching(lines, needle) end

local function fakeRequire(modules)
    return function(name)
        local v = modules[name]
        if v == nil then error("module '" .. name .. "' not found") end
        if type(v) == "function" then return v() end
        return v
    end
end

local function def(id, extra)
    local d = { id = id, name = "Name " .. id, description = "Desc", scope = "whole_run" }
    for k, v in pairs(extra or {}) do d[k] = v end
    return d
end

t.test("placeholders load in order, file and folder forms", function()
    local logs = {}
    local names = require("lib.fixtures").PLACEHOLDERS
    local list = registry.load(names, require, function(s) logs[#logs + 1] = s end)
    local ids = {}
    for _, c in ipairs(list) do ids[#ids + 1] = c.id end
    t.eq(ids, { "placeholder_island1", "placeholder_island3", "placeholder_victory",
        "placeholder_victory_run", "placeholder_folder" })
    t.eq(logs, {})
end)

t.test("broken and invalid challenges are skipped with one log line each", function()
    local logs = {}
    local modules = {
        ["challenges.good1"] = def("good1"),
        ["challenges.boom"] = function() error("kaboom") end,
        ["challenges.noscope"] = def("noscope", { scope = false }),
        ["challenges.fights"] = def("fights", { scope = "fights_only" }),
        ["challenges.zero"] = def("zero", { goal = { island = 0 } }),
        ["challenges.dupe"] = def("good1"),
        ["challenges.badfn"] = def("badfn", { activate = 5 }),
        ["challenges.good2.main"] = def("good2", { goal = { island = 4 }, scope = "active_islands" }),
    }
    local names = { "good1", "boom", "noscope", "fights", "zero", "dupe", "badfn", "missing", "good2" }
    local list = registry.load(names, fakeRequire(modules), function(s) logs[#logs + 1] = s end)
    t.eq(#list, 2)
    t.eq(list[1].id, "good1")
    t.eq(list[2].id, "good2")
    t.eq(#logs, 7)
    for i, name in ipairs({ "boom", "noscope", "fights", "zero", "dupe", "badfn", "missing" }) do
        t.ok(logs[i]:find(name, 1, true), "log line " .. i .. " names " .. name .. ": " .. logs[i])
    end
end)

t.test("goal island for victory and target challenges", function()
    local v = def("v")
    local target = def("tgt", { goal = { island = 3 } })
    t.eq(registry.goalIsland(v, "Diamond", config.VictoryIsland), 56)
    t.eq(registry.goalIsland(v, "Gold", config.VictoryIsland), 28)
    t.eq(registry.goalIsland(v, "None", config.VictoryIsland), nil)
    t.eq(registry.goalIsland(target, "Diamond", config.VictoryIsland), 3)
    t.eq(registry.goalIsland(target, "None", config.VictoryIsland), 3)
end)

t.test("goal and scope texts", function()
    t.eq(registry.goalText(def("v")), "Goal: win the run")
    t.eq(registry.goalText(def("g", { goal = { island = 3 } })), "Goal: clear island 3")
    t.eq(registry.scopeText(def("a", { scope = "active_islands" })), "active islands")
    t.eq(registry.scopeText(def("w")), "whole run")
end)

t.test("byId", function()
    local list = { def("a"), def("b") }
    t.eq(registry.byId(list).b.id, "b")
end)

t.test("activate without deactivate, unknown keys and non-string names are rejected", function()
    local logs = {}
    local modules = {
        ["challenges.halfon"] = def("halfon", { activate = function() end }),
        ["challenges.typo"] = def("typo", { activate = function() end, deActivate = function() end }),
        ["challenges.ok"] = def("ok", { activate = function() end, deactivate = function() end }),
    }
    local list = registry.load({ "halfon", "typo", 42, "ok" }, fakeRequire(modules), function(s) logs[#logs + 1] = s end)
    t.eq(#list, 1)
    t.eq(list[1].id, "ok")
    t.eq(#logs, 3)
    t.ok(logs[1]:find("deactivate", 1, true), logs[1])
    t.ok(logs[2]:find("deActivate", 1, true), logs[2])
end)


t.test("incompatible: must be a list of other ids; conflicts go both ways, unknown ids logged", function()
    local logs = {}
    local list = registry.load({ "a", "b", "c", "bad1", "bad2" }, fakeRequire({
        ["challenges.a"] = def("a", { incompatible = { "b", "ghost" } }),
        ["challenges.b"] = def("b"),
        ["challenges.c"] = def("c"),
        ["challenges.bad1"] = def("bad1", { incompatible = "a" }),
        ["challenges.bad2"] = def("bad2", { incompatible = { "bad2" } }),
    }), function(s) logs[#logs + 1] = s end)
    t.eq(#list, 3)
    t.eq(F_count(logs, "incompatible must be"), 2)
    local conflicts = registry.conflicts(list, function(s) logs[#logs + 1] = s end)
    t.eq(conflicts.a, { b = true })
    t.eq(conflicts.b, { a = true })
    t.eq(conflicts.c, nil)
    t.ok(logs[#logs]:find("unknown challenge ghost", 1, true), logs[#logs])
end)

t.test("a challenge with loadout conflicts with rerollsLoadout challenges", function()
    local spec = { weapon = { allow = function() return true end, reason = "r" }, need = "n" }
    local list = registry.load({ "luck", "gang", "free" }, fakeRequire({
        ["challenges.luck"] = def("luck", { rerollsLoadout = true }),
        ["challenges.gang"] = def("gang", { loadout = spec }),
        ["challenges.free"] = def("free"),
    }), function() end)
    local conflicts = registry.conflicts(list)
    t.eq(conflicts.luck, { gang = true })
    t.eq(conflicts.gang, { luck = true })
    t.eq(conflicts.free, nil)
end)

t.test("registry rejects a bad loadout or rerollsLoadout", function()
    local logs = {}
    local list = registry.load({ "a", "b" }, fakeRequire({
        ["challenges.a"] = def("a", { loadout = { weapon = {}, need = "x" } }),
        ["challenges.b"] = def("b", { rerollsLoadout = "yes" }),
    }), function(s) logs[#logs + 1] = s end)
    t.eq(#list, 0)
    t.ok(logs[1]:find("loadout: weapon.allow must be a function", 1, true), logs[1])
    t.ok(logs[2]:find("rerollsLoadout must be true or false", 1, true), logs[2])
end)

t.test("order: index.lua's names first, then files it doesn't list (A-Z)", function()
    t.eq(registry.order({ "b", "a" }, { "a", "zed", "b", "new" }), { "b", "a", "new", "zed" })
end)

t.test("order: without a folder listing, index.lua alone", function()
    t.eq(registry.order({ "b", "a" }, nil), { "b", "a" })
end)

t.test("order: no index.lua, files A-Z; a name is never loaded twice", function()
    t.eq(registry.order(nil, { "b", "a" }), { "a", "b" })
    t.eq(registry.order({ "a", "a" }, { "a" }), { "a" })
end)

t.test("order: a listed name whose file is gone is kept (loading it logs why it's missing)", function()
    t.eq(registry.order({ "gone", "a" }, { "a" }), { "gone", "a" })
end)

return t.run()
