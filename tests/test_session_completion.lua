local t = require("lib.t")
local F = require("lib.fixtures")
local config = require("config")
local S = F.S

local LOBBY = S("Lobby", "WaitingToStart", 0, "Gold")

-- A challenge whose activate/deactivate calls are counted.
local function spy(id, scope, goal, failActivate)
    local c = { id = id, name = "Spy " .. id, description = "d", scope = scope, goal = goal, on = 0, off = 0 }
    c.activate = function(ctx)
        c.on = c.on + 1
        assert(type(ctx.log) == "function" and type(ctx.notify) == "function" and ctx.state)
        if failActivate then error("boom") end
    end
    c.deactivate = function() c.off = c.off + 1 end
    return c
end

local function startRun(env, ids, difficulty)
    difficulty = difficulty or "Gold"
    env.session:update(S("Lobby", "WaitingToStart", 0, difficulty))
    for _, id in ipairs(ids) do env.session:setOn(id, true) end
    env.session:update(S("Arena", "PortalCountdown", 1, difficulty))
end

t.test("active islands effect follows the island fight", function()
    local c = spy("a", "active_islands")
    local env = F.newSession({ c })
    startRun(env, { "a" })
    t.eq(c.on, 0)
    env.session:update(S("Arena", "StartedIsland", 1, "Gold"))
    env.session:update(S("Arena", "StartedIsland", 1, "Gold"))
    t.eq(c.on, 1)
    env.session:update(S("Arena", "ClearedIsland", 1, "Gold"))
    t.eq(c.off, 1)
    env.session:update(S("Shop", "StartedIsland", 2, "Gold"))
    t.eq(c.on, 1)
    env.session:update(S("Elite", "StartedIsland", 3, "Gold"))
    t.eq(c.on, 2)
    env.session:update(LOBBY)
    t.eq(c.off, 2)
end)

t.test("whole run effect is on from start to death", function()
    local c = spy("w", "whole_run")
    local env = F.newSession({ c })
    startRun(env, { "w" })
    t.eq(c.on, 1)
    env.session:update(S("Shop", "StartedIsland", 2, "Gold"))
    t.eq(c.on, 1)
    env.session:update(S("Arena", "AllPlayersEliminated", 3, "Gold"))
    t.eq(c.off, 1)
    env.session:update(LOBBY)
    t.eq(c.off, 1)
end)

t.test("switched-off challenges get no effect calls", function()
    local c = spy("w", "whole_run")
    local env = F.newSession({ c })
    startRun(env, {})
    env.session:update(S("Arena", "StartedIsland", 1, "Gold"))
    t.eq(c.on, 0)
end)

t.test("a failing activate is logged and the session keeps working", function()
    local bad = spy("bad", "whole_run", nil, true)
    local good = spy("good", "whole_run")
    local env = F.newSession({ bad, good })
    startRun(env, { "bad", "good" })
    t.eq(good.on, 1)
    t.eq(F.countMatching(env.logs, "bad"), 1)
end)

t.test("clearing the target island completes and saves the record", function()
    local env = F.newSession()
    startRun(env, { "placeholder_island1" })
    env.session:update(S("Arena", "StartedIsland", 1, "Gold"))
    env.session:update(S("Arena", "ClearedIsland", 1, "Gold"))
    t.eq(env.records:has("placeholder_island1", "Gold"), true)
    t.eq(env.store:peek("records"), { placeholder_island1 = { Gold = true, stats = { Gold = { attempts = 1, wins = 1, bestIsland = 1 } } } })
    t.eq(env.notes, { "Challenge complete: Placeholder: Clear Island 1 (Gold)" })
end)

t.test("repeated clears notify once per run", function()
    local env = F.newSession()
    startRun(env, { "placeholder_island1" })
    for _ = 1, 5 do env.session:update(S("Arena", "ClearedIsland", 1, "Gold")) end
    env.session:update(S("Arena", "StartedIsland", 2, "Gold"))
    env.session:update(S("Arena", "ClearedIsland", 2, "Gold"))
    t.eq(#env.notes, 1)
end)

t.test("victory on Diamond needs island 56 and marks the saved run as won", function()
    local env = F.newSession()
    startRun(env, { "placeholder_victory" }, "Diamond")
    env.session:update(S("Boss", "ClearedIsland", 28, "Diamond"))
    t.eq(env.records:has("placeholder_victory", "Diamond"), false)
    t.eq(env.store:peek("run").victory, false)
    env.session:update(S("Boss", "StartedIsland", 56, "Diamond"))
    env.session:update(S("Boss", "ClearedIsland", 56, "Diamond"))
    t.eq(env.records:has("placeholder_victory", "Diamond"), true)
    t.eq(env.store:peek("run").victory, true)
    -- the game offers to continue a won run (it can loop), so it's kept
    env.session:update(S("Lobby", "WaitingToStart", 0, "Diamond"))
    t.eq(env.store:peek("run").victory, true)
    t.eq(env.store:peek("run").credited, { placeholder_victory = true })
end)

t.test("victory on Gold at island 28", function()
    local env = F.newSession()
    startRun(env, { "placeholder_victory_run" })
    env.session:update(S("Boss", "ClearedIsland", 28, "Gold"))
    t.eq(env.records:has("placeholder_victory_run", "Gold"), true)
end)

t.test("unknown difficulty never records and logs once", function()
    local env = F.newSession()
    startRun(env, { "placeholder_victory", "placeholder_island1" }, "None")
    for island = 1, 3 do
        env.session:update(S("Arena", "StartedIsland", island, "None"))
        env.session:update(S("Arena", "ClearedIsland", island, "None"))
    end
    t.eq(env.records:data(), {})
    t.eq(#env.notes, 0)
    t.eq(F.countMatching(env.logs, "difficulty None"), 1)
end)

t.test("credit uses the island when it was first cleared", function()
    local env = F.newSession()
    startRun(env, { "placeholder_island3" })
    env.session:update(S("Arena", "StartedIsland", 2, "Gold"))
    env.session:update(S("Arena", "ClearedIsland", 2, "Gold"))
    env.session:update(S("Arena", "ClearedIsland", 3, "Gold")) -- counter moved on before the state did
    t.eq(env.records:has("placeholder_island3", "Gold"), false)
    env.session:update(S("Arena", "StartedIsland", 3, "Gold"))
    env.session:update(S("Arena", "ClearedIsland", 3, "Gold"))
    t.eq(env.records:has("placeholder_island3", "Gold"), true)
end)

t.test("continued run does not re-credit earlier completions", function()
    local store = F.memoryStore()
    store:save("run", { difficulty = "Gold", ids = { "placeholder_island1" }, victory = false,
        credited = { placeholder_island1 = true } })
    local env = F.newSession(nil, store)
    env.session:update(LOBBY)
    env.session:update(S("Arena", "StartedIsland", 4, "Gold"))
    env.session:update(S("Arena", "ClearedIsland", 4, "Gold"))
    t.eq(#env.notes, 0)
end)

t.test("completion is remembered in the saved run", function()
    local env = F.newSession()
    startRun(env, { "placeholder_island1" })
    env.session:update(S("Arena", "ClearedIsland", 1, "Gold"))
    t.eq(env.store:peek("run").credited, { placeholder_island1 = true })
end)

t.test("completions go to onCompleted (the popup) instead of the chat notify", function()
    local config = require("config")
    local records = require("core.records")
    local session = require("core.session")
    local popups, notes = {}, {}
    local s = session.new {
        challenges = F.placeholders(), config = config, records = records.new(nil, config.Ranks),
        store = F.memoryStore(), log = function() end,
        notify = function(text) notes[#notes + 1] = text end,
        onCompleted = function(challenge, rank) popups[#popups + 1] = { challenge.id, rank } end,
    }
    s:update(S("Lobby", "WaitingToStart", 0, "Gold"))
    s:setOn("placeholder_island1", true)
    s:update(S("Arena", "StartedIsland", 1, "Gold"))
    s:update(S("Arena", "ClearedIsland", 1, "Gold"))
    t.eq(popups, { { "placeholder_island1", "Gold" } })
    t.eq(notes, {})
end)

t.test("effects receive the services passed to the session", function()
    local config = require("config")
    local records = require("core.records")
    local session = require("core.session")
    local got
    local c = { id = "svc", name = "Svc", description = "d", scope = "whole_run",
        activate = function(ctx) got = ctx.services end, deactivate = function() end }
    local services = { damage = {} }
    local s = session.new {
        challenges = { c }, config = config, records = records.new(nil, config.Ranks),
        store = F.memoryStore(), log = function() end, notify = function() end, services = services,
    }
    s:update(S("Lobby", "WaitingToStart", 0, "Gold"))
    s:setOn("svc", true)
    s:update(S("Arena", "StartedIsland", 1, "Gold"))
    t.ok(got == services)
end)

local FLEX = { "ImpossibleModeI", "ImpossibleModeII", "ImpossibleModeIII", "WanderingElites",
    "EternalPunishment", "Countdown", "ManualCollection", "Snailed" }

local function flexState(islandType, matchState, island, difficulty, modifiers)
    local st = S(islandType, matchState, island, difficulty)
    st.modifiers = modifiers
    return st
end

local function popupSession()
    local config = require("config")
    local records = require("core.records")
    local session = require("core.session")
    local env = { popups = {}, store = F.memoryStore() }
    env.records = records.new(nil, config.Medals)
    env.session = session.new {
        challenges = F.placeholders(), config = config, records = env.records, store = env.store,
        log = function() end, notify = function() end,
        onCompleted = function(c, medal) env.popups[#env.popups + 1] = medal end,
    }
    return env
end

local function flexRun(env, difficulty, modifiers)
    env.session:update(flexState("Lobby", "WaitingToStart", 0, difficulty, modifiers))
    env.session:setOn("placeholder_island1", true)
    env.session:update(flexState("Arena", "StartedIsland", 1, difficulty, modifiers))
    env.session:update(flexState("Arena", "ClearedIsland", 1, difficulty, modifiers))
end

t.test("full flex Prismatic earns Prismatic and Full Flex, and the popup shows Full Flex", function()
    local env = popupSession()
    local mods = { "Nightmare" }
    for _, m in ipairs(FLEX) do mods[#mods + 1] = m end
    flexRun(env, "Prismatic", mods)
    t.eq(env.records:has("placeholder_island1", "Prismatic"), true)
    t.eq(env.records:has("placeholder_island1", "FullFlex"), true)
    t.eq(env.popups, { "FullFlex" })
end)

t.test("Prismatic missing one flex modifier earns only Prismatic", function()
    local env = popupSession()
    local mods = {}
    for i = 1, #FLEX - 1 do mods[i] = FLEX[i] end
    flexRun(env, "Prismatic", mods)
    t.eq(env.records:has("placeholder_island1", "FullFlex"), false)
    t.eq(env.popups, { "Prismatic" })
end)

t.test("all flex modifiers on Diamond earn no Full Flex", function()
    local env = popupSession()
    flexRun(env, "Diamond", FLEX)
    t.eq(env.records:has("placeholder_island1", "FullFlex"), false)
    t.eq(env.popups, { "Diamond" })
end)

t.test("a continued full flex run remembers it was full flex", function()
    local env = popupSession()
    env.session:update(flexState("Lobby", "WaitingToStart", 0, "Prismatic", FLEX))
    env.session:setOn("placeholder_island3", true)
    env.session:update(flexState("Arena", "StartedIsland", 1, "Prismatic", FLEX))
    t.eq(env.store:peek("run").fullFlex, true)
    env.session:update(flexState("Arena", "StartedIsland", 3, "Prismatic", FLEX))
    env.session:update(flexState("Lobby", "WaitingToStart", 0, "Prismatic", {}))
    env.session:update(flexState("Arena", "StartedIsland", 3, "Prismatic", {}))
    env.session:update(flexState("Arena", "ClearedIsland", 3, "Prismatic", {}))
    t.eq(env.records:has("placeholder_island3", "FullFlex"), true)
end)

t.test("effects receive their own challenge in ctx.challenge", function()
    local config = require("config")
    local records = require("core.records")
    local session = require("core.session")
    local got
    local c = { id = "me", name = "Me", description = "d", scope = "whole_run",
        activate = function(ctx) got = ctx.challenge end, deactivate = function() end }
    local s = session.new {
        challenges = { c }, config = config, records = records.new(nil, config.Medals),
        store = F.memoryStore(), log = function() end, notify = function() end,
    }
    s:update(S("Lobby", "WaitingToStart", 0, "Gold"))
    s:setOn("me", true)
    s:update(S("Arena", "StartedIsland", 1, "Gold"))
    t.ok(got == c)
end)

t.test("a completion that couldn't be saved says so instead of only celebrating", function()
    local store = F.memoryStore()
    local save = store.save
    store.save = function(self, name, tbl)
        if name == "records" then return false, "disk full" end
        return save(self, name, tbl)
    end
    local env = F.newSession(nil, store)
    startRun(env, { "placeholder_island1" })
    env.session:update(S("Arena", "ClearedIsland", 1, "Gold"))
    t.eq(env.records:has("placeholder_island1", "Gold"), true)
    t.eq(#env.notes, 2)
    t.ok(env.notes[2]:find("couldn't be saved", 1, true), env.notes[2])
    store.save = save
    env.session:update(S("Arena", "StartedIsland", 2, "Gold"))
    env.session:update(S("Arena", "ClearedIsland", 2, "Gold"))
    t.eq(env.store:peek("records"), { placeholder_island1 = { Gold = true, stats = { Gold = { attempts = 1, wins = 1, bestIsland = 2 } } } })
end)

local function st(env, id, rank) return env.records:stats(id, rank or "Gold") end

t.test("starting a new run counts an attempt on its difficulty for every challenge on (and saves it)", function()
    local env = F.newSession({ spy("a", "whole_run"), spy("b", "whole_run"), spy("c", "whole_run") })
    startRun(env, { "a", "b" })
    t.eq({ st(env, "a").attempts, st(env, "b").attempts, st(env, "c").attempts }, { 1, 1, 0 })
    t.eq(st(env, "a", "Silver").attempts, 0, "other difficulties untouched")
    t.eq(env.store:load("records").a.stats.Gold.attempts, 1, "saved")
    env.session:update(S("Arena", "StartedIsland", 1, "Gold"))
    env.session:update(S("Arena", "StartedIsland", 2, "Gold"))
    t.eq(st(env, "a").attempts, 1, "once per run")
end)

t.test("a continued run is not a new attempt", function()
    local env = F.newSession({ spy("a", "whole_run") })
    startRun(env, { "a" })
    env.session:update(S("Arena", "StartedIsland", 5, "Gold"))
    env.session:update(LOBBY)
    env.session:update(S("Arena", "StartedIsland", 4, "Gold"))   -- continue the saved run
    t.eq(env.session:onIds(), { "a" })
    t.eq(st(env, "a").attempts, 1)
end)

t.test("winning counts a win on its difficulty for every challenge on, once per run", function()
    local env = F.newSession({ spy("a", "whole_run"), spy("b", "whole_run") })
    startRun(env, { "a", "b" })
    env.session:update(S("Arena", "ClearedIsland", 28, "Gold"))
    env.session:update(S("Arena", "ClearedIsland", 28, "Gold"))
    t.eq({ st(env, "a").wins, st(env, "b").wins }, { 1, 1 })
    t.eq(env.store:load("records").b.stats.Gold.wins, 1, "saved")
    startRun(env, { "a" })
    env.session:update(S("Arena", "ClearedIsland", 28, "Gold"))
    t.eq({ st(env, "a").wins, st(env, "a").attempts }, { 2, 2 }, "the second run counts again")
end)

t.test("dying counts no win", function()
    local env = F.newSession({ spy("a", "whole_run") })
    startRun(env, { "a" })
    env.session:update(S("Arena", "StartedIsland", 9, "Gold"))
    env.session:update(S("Arena", "AllPlayersEliminated", 9, "Gold"))
    t.eq({ st(env, "a").attempts, st(env, "a").wins }, { 1, 0 })
end)

t.test("best island: the highest island reached on that difficulty, saved", function()
    local env = F.newSession({ spy("a", "whole_run"), spy("b", "whole_run") })
    startRun(env, { "a" })
    env.session:update(S("Arena", "StartedIsland", 1, "Gold"))
    env.session:update(S("Arena", "StartedIsland", 7, "Gold"))
    env.session:update(S("Arena", "AllPlayersEliminated", 7, "Gold"))
    t.eq({ st(env, "a").bestIsland, st(env, "b").bestIsland }, { 7, nil })
    t.eq(env.store:load("records").a.stats.Gold.bestIsland, 7)
    startRun(env, { "a" })
    env.session:update(S("Arena", "StartedIsland", 3, "Gold"))
    t.eq(st(env, "a").bestIsland, 7, "a worse run doesn't lower it")
end)

t.test("fastest win: the game's time taken when the win is credited", function()
    local env = F.newSession({ spy("a", "whole_run") })
    startRun(env, { "a" })
    local win = S("Arena", "ClearedIsland", 28, "Gold")
    win.timeTaken = 2400
    env.session:update(win)
    t.eq(st(env, "a").bestTime, 2400)
    startRun(env, { "a" })
    win = S("Arena", "ClearedIsland", 28, "Gold")
    win.timeTaken = 2700
    env.session:update(win)
    t.eq(st(env, "a").bestTime, 2400, "slower: kept")
end)

t.test("a full-flex Prismatic run also counts under Full Flex", function()
    local env = F.newSession({ spy("a", "whole_run") })
    env.session:update(S("Lobby", "WaitingToStart", 0, "Prismatic"))
    env.session:setOn("a", true)
    local start = S("Arena", "PortalCountdown", 1, "Prismatic")
    start.modifiers = config.FullFlex.modifiers
    env.session:update(start)
    local win = S("Arena", "ClearedIsland", 56, "Prismatic")
    win.timeTaken = 9000
    env.session:update(win)
    t.eq(st(env, "a", "Prismatic"), { attempts = 1, wins = 1, bestIsland = 56, bestTime = 9000 })
    t.eq(st(env, "a", "FullFlex"), { attempts = 1, wins = 1, bestIsland = 56, bestTime = 9000 })
end)

t.test("the chat message for a full-flex completion says Full Flex", function()
    local env = F.newSession({ spy("a", "whole_run") })
    env.session:update(S("Lobby", "WaitingToStart", 0, "Prismatic"))
    env.session:setOn("a", true)
    local start = S("Arena", "PortalCountdown", 1, "Prismatic")
    start.modifiers = config.FullFlex.modifiers
    env.session:update(start)
    env.session:update(S("Arena", "ClearedIsland", 56, "Prismatic"))
    t.eq(env.notes, { "Challenge complete: Spy a (Full Flex)" })
end)

return t.run()
