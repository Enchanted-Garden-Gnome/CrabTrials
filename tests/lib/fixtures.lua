-- Shared helpers for session/viewmodel tests.
local config = require("config")
local registry = require("core.registry")
local records = require("core.records")
local serialize = require("core.serialize")
local session = require("core.session")

local F = {}

-- In-memory store with the same interface as core.store (copies through serialize).
function F.memoryStore()
    local files = {}
    return {
        files = files,
        load = function(_, name)
            local text = files[name]
            return text and serialize.parse(text) or nil
        end,
        save = function(_, name, tbl) files[name] = serialize.dump(tbl) return true end,
        delete = function(_, name) files[name] = nil end,
        peek = function(_, name) return files[name] and serialize.parse(files[name]) or nil end,
    }
end

-- Test-only challenges with no effect (tests/challenges/), in a fixed order.
F.PLACEHOLDERS = { "placeholder_island1", "placeholder_island3", "placeholder_victory",
    "placeholder_victory_run", "placeholder_folder" }

function F.placeholders()
    return registry.load(F.PLACEHOLDERS, require, function(s) error("unexpected log: " .. s) end)
end

function F.S(islandType, matchState, island, difficulty)
    return { islandType = islandType, matchState = matchState, island = island, difficulty = difficulty }
end

-- Builds a session; returns session plus the recorded notify/log lines, store and records.
function F.newSession(challenges, store, services)
    local env = { notes = {}, logs = {} }
    env.store = store or F.memoryStore()
    env.records = records.new(nil, config.Medals)
    env.session = session.new {
        challenges = challenges or F.placeholders(),
        config = config,
        records = env.records,
        store = env.store,
        notify = function(s) env.notes[#env.notes + 1] = s end,
        log = function(s) env.logs[#env.logs + 1] = s end,
        services = services,
    }
    return env
end

function F.countMatching(lines, needle)
    local n = 0
    for _, l in ipairs(lines) do if l:find(needle, 1, true) then n = n + 1 end end
    return n
end

return F
