-- The saved run after a win, and telling whether a continued run is the saved one.
local t = require("lib.t")
local F = require("lib.fixtures")
local config = require("config")
local S = F.S

local function lobby(difficulty) return S("Lobby", "WaitingToStart", 0, difficulty or "Prismatic") end

-- A whole-run challenge won on the victory island whose effect calls are counted.
local function spy(id)
    local c = { id = id, name = "Spy " .. id, description = "d", scope = "whole_run", on = 0, off = 0 }
    c.activate = function() c.on = c.on + 1 end
    c.deactivate = function() c.off = c.off + 1 end
    return c
end

-- Starts a run with the challenge and plays the given islands (starting and clearing each).
local function play(env, id, islands)
    env.session:update(lobby())
    env.session:setOn(id, true)
    env.session:update(S("NewRun", "PortalCountdown", 0, "Prismatic"))
    for _, island in ipairs(islands) do
        env.session:update(S("Arena", "StartedIsland", island, "Prismatic"))
        env.session:update(S("Arena", "ClearedIsland", island, "Prismatic"))
    end
end

-- Continue Run from the lobby: the portal first, then the island itself.
local function continue(env, island)
    env.session:update(lobby())
    env.session:update(S("ContinueRun", "PortalCountdown", 0, "Prismatic"))
    env.session:update(S("Arena", "StartedIsland", island, "Prismatic"))
end

t.test("a won run continued past the victory island keeps its challenge and isn't credited twice", function()
    local env = F.newSession({ spy("a") })
    play(env, "a", { 1, 56, 57 })
    continue(env, 57)
    t.eq(env.session:onIds(), { "a" })
    t.eq(env.session:runInfo().restored, true)
    env.session:update(S("Arena", "ClearedIsland", 57, "Prismatic"))
    t.eq(env.records:stats("a", "Prismatic").wins, 1)
    t.eq(env.records:stats("a", "Prismatic").attempts, 1)
    t.eq(#env.notes, 1)
    t.eq(env.store:peek("run").victory, true)
end)

t.test("dying after continuing a won run deletes it", function()
    local env = F.newSession({ spy("a") })
    play(env, "a", { 1, 56, 57 })
    continue(env, 57)
    env.session:update(S("Arena", "AllPlayersEliminated", 58, "Prismatic"))
    t.eq(env.store:peek("run"), nil)
end)

t.test("a new run replaces a won run", function()
    local env = F.newSession({ spy("a"), spy("b") })
    play(env, "a", { 1, 56 })
    env.session:update(lobby())
    env.session:setOn("a", false)
    env.session:setOn("b", true)
    env.session:update(S("NewRun", "PortalCountdown", 0, "Prismatic"))
    local saved = env.store:peek("run")
    t.eq(saved.ids, { "b" })
    t.eq(saved.victory, false)
    t.eq(saved.credited, {})
end)

t.test("the saved run remembers the island it is on", function()
    local env = F.newSession({ spy("a") })
    play(env, "a", { 1, 2, 3 })
    t.eq(env.store:peek("run").island, 3)
end)

t.test("a run continued on an island the saved run can't have saved is another run", function()
    -- the game autosaves on the 1st and 4th island of every 7: at most 3 islands back
    for _, case in ipairs({ { 56, 53, true }, { 57, 57, true }, { 60, 60, true }, { 63, 60, true },
        { 59, 60, true },    -- the game closed between its autosave and ours
        { 56, 88, false }, { 56, 25, false }, { 56, 58, false }, { 1, 88, false } }) do
        local reached, continued, same = case[1], case[2], case[3]
        local c = spy("a")
        local env = F.newSession({ c })
        play(env, "a", { 1, reached })
        local best, wins = env.records:stats("a", "Prismatic").bestIsland, env.records:stats("a", "Prismatic").wins
        continue(env, continued)
        env.session:update(S("Arena", "ClearedIsland", continued, "Prismatic"))
        local what = reached .. " -> " .. continued
        t.eq(what .. " " .. tostring(#env.session:onIds() == 1), what .. " " .. tostring(same))
        if not same then
            t.eq(c.on - c.off, 0)   -- its effect is off again
            t.eq(env.session:runInfo().restored, false)
            t.eq(env.records:stats("a", "Prismatic").bestIsland, best)
            t.eq(env.records:stats("a", "Prismatic").wins, wins)
            t.eq(F.countMatching(env.logs, "belongs to another run"), 1)
        end
    end
end)

t.test("a run that isn't the saved one can't become it later", function()
    local env = F.newSession({ spy("a") })
    play(env, "a", { 1, 60 })
    continue(env, 32)   -- another run (played without the mod)...
    for island = 33, 60 do env.session:update(S("Arena", "StartedIsland", island, "Prismatic")) end
    continue(env, 60)   -- ...that has now come as far as the old one
    t.eq(env.session:onIds(), {})
end)

-- 1.4.0 and older saved no island: the challenges' best island is as far as that run can have come.
local function oldRun(best)
    local env = F.newSession({ spy("a") })
    env.store:save("run", { difficulty = "Prismatic", ids = { "a" }, victory = false, credited = {}, fullFlex = false })
    if best then env.records:noteIsland("a", "Prismatic", best) end
    continue(env, 88)
    env.session:update(S("Arena", "ClearedIsland", 88, "Prismatic"))
    return env
end

t.test("a run saved by an older version is restored if its challenges have been that far", function()
    t.eq(oldRun(90).session:onIds(), { "a" })
    t.eq(oldRun(nil).session:onIds(), { "a" })   -- no stats to tell: trust it
end)

t.test("a run saved by an older version isn't restored on an island its challenges never reached", function()
    local env = oldRun(1)
    t.eq(env.session:onIds(), {})
    t.eq(env.records:has("a", "Prismatic"), false)
    t.eq(env.records:stats("a", "Prismatic").bestIsland, 1)
end)

-- The bug of 1.4.0, with real files: a won run, back to the lobby, the game restarted while the
-- mod's old data/ folder still has a run with another challenge, Continue Run.
t.test("win, lobby, restart with an old data/run.lua, continue: the run keeps its own challenges", function()
    local datadir, storeModule = require("core.datadir"), require("core.store")
    local records, session = require("core.records"), require("core.session")
    local base = string.format("%s/crabtrials_won_%d_%d/", (os.getenv("TEMP") or "."):gsub("\\", "/"), os.time(),
        math.random(1, 1e9))
    local old, new = base .. "old/", base .. "new/"
    for _, dir in ipairs({ old, new }) do os.execute('mkdir "' .. dir:gsub("/", "\\"):gsub("\\$", "") .. '" 2>nul') end
    local oldStore = storeModule.new(old)
    oldStore:save("records", { iridia = { stats = { Prismatic = { attempts = 1, bestIsland = 1 } } } })
    oldStore:save("run", { difficulty = "Prismatic", ids = { "iridia" }, victory = false, credited = {}, fullFlex = false })

    -- one start of the game
    local function start()
        datadir.adopt(old, new, { "records", "run", "settings" })
        local store = storeModule.new(new)
        local env = { notes = {}, store = store, records = records.new(store:load("records"), config.Medals) }
        env.session = session.new { challenges = { spy("iridia"), spy("other") }, config = config, records = env.records,
            store = store, log = function() end, notify = function(s) env.notes[#env.notes + 1] = s end }
        return env
    end

    local env = start()
    play(env, "other", { 1, 56, 88 })
    env.session:update(lobby())
    env = start()
    continue(env, 88)
    env.session:update(S("Arena", "ClearedIsland", 88, "Prismatic"))
    t.eq(env.session:onIds(), { "other" })
    t.eq(env.notes, {})
    t.eq(env.records:stats("other", "Prismatic").wins, 1)
    t.eq(env.records:has("iridia", "Prismatic"), false)
    t.eq(env.records:stats("iridia", "Prismatic").bestIsland, 1)

    -- and after dying the old run stays away too
    env.session:update(S("Arena", "AllPlayersEliminated", 88, "Prismatic"))
    env = start()
    continue(env, 88)
    t.eq(env.session:onIds(), {})
end)

t.test("what a challenge keeps (ctx.run.keep) is saved with the run and handed back when it's continued", function()
    local c, keep = spy("a"), nil
    c.activate = function(ctx) keep = ctx.run.keep end
    local env = F.newSession({ c })
    env.session:update(lobby())
    env.session:setOn("a", true)
    env.session:update(S("NewRun", "PortalCountdown", 0, "Prismatic"))
    t.eq(keep, {})
    env.session:update(S("Arena", "StartedIsland", 1, "Prismatic"))
    keep.hits = 3
    env.session:update(S("Arena", "ClearedIsland", 1, "Prismatic"))
    t.eq(env.store:peek("run").keep, { a = { hits = 3 } })
    keep.hits = 4
    env.session:update(S("Arena", "StartedIsland", 2, "Prismatic"))
    keep = nil
    continue(env, 2)
    t.eq(keep, { hits = 4 })
    -- a new run starts with nothing kept
    env.session:update(lobby())
    env.session:update(S("NewRun", "PortalCountdown", 0, "Prismatic"))
    t.eq(keep, {})
end)

return t.run()
