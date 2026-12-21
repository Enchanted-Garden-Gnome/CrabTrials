--[[
    Loads challenge definitions: every file in challenges/ (found by game/challengefiles.lua),
    in the order registry.order gives - challenges/index.lua's names first, then the rest A-Z.
    (Load order only: the menu sorts by difficulty or A-Z.)

    A challenge is either challenges/<name>.lua or challenges/<name>/main.lua and returns:
      {
        id          = "stable_unique_id",   -- records are keyed by this; never reuse or change it
        name        = "Display Name",
        description = "One or two sentences.",
        scope       = "active_islands" | "whole_run",
        goal        = { island = 10 },      -- omit for "win the run"
        activate    = function(ctx) end,    -- optional: switch the effect on
        deactivate  = function(ctx) end,    -- optional: switch the effect off
        onIsland    = function(ctx) end,    -- optional: called while active when the island
                                            -- number changes (not for the run's first island)
        describe    = function() end,       -- optional: returns the description when it's shown (text that changes)
        onSwitch    = function(ctx, on) end, -- optional: the lobby switch changed (return false to refuse "on")
        canStart    = function(ctx) end,    -- optional: start requirement, returns ok, "why not"
        stars       = 2,                    -- optional: difficulty rating 1-5 (shown and sortable in the menu)
        lobby       = true,                 -- optional: also in effect in the lobby while switched on
                                            -- (activate gets ctx.run.lobby = true there)
        incompatible = { "other_id" },      -- optional: can't be switched on together with these
                                            -- challenges (listing it on one side is enough)
        loadout     = { weapon = {...}, need = "..." }, -- optional: required starting loadout
                                            -- (core/startloadout.lua): start requirement + pickup lock
        rerollsLoadout = true,              -- optional: changes the loadout after the start check
                                            -- (Lady Luck) - can't be combined with any loadout challenge
      }
    ctx.run (activate/deactivate) = { isNew = bool, restored = bool, difficulty = "Gold" }.
    A challenge that fails to load or has bad fields is skipped and logged.
--]]
local startloadout = require("core.startloadout")

local registry = {}

local SCOPES = { active_islands = "active islands", whole_run = "whole run" }
local KNOWN_KEYS = { id = true, name = true, description = true, scope = true, goal = true,
    activate = true, deactivate = true, onIsland = true, describe = true,
    onSwitch = true, canStart = true,    -- lobby switch callback / start requirement
    lobby = true,                        -- also in effect in the lobby
    stars = true,                        -- difficulty rating
    incompatible = true,                 -- challenges it can't be combined with
    loadout = true,                      -- declared starting loadout (core/startloadout.lua)
    rerollsLoadout = true }              -- rerolls the loadout after the start check (Lady Luck)

local function validate(c, seen)
    if type(c) ~= "table" then return "did not return a table" end
    if type(c.id) ~= "string" or c.id == "" then return "id must be a non-empty string" end
    if seen[c.id] then return "duplicate id " .. c.id end
    if type(c.name) ~= "string" then return "name must be a string" end
    if type(c.description) ~= "string" then return "description must be a string" end
    if SCOPES[c.scope] == nil then return "scope must be \"active_islands\" or \"whole_run\"" end
    if c.goal ~= nil then
        local island = type(c.goal) == "table" and c.goal.island or nil
        if math.type(island) ~= "integer" or island < 1 then
            return "goal must be nil or { island = <integer >= 1> }"
        end
    end
    for _, key in ipairs({ "activate", "deactivate", "onIsland", "onSwitch", "canStart", "describe" }) do
        if c[key] ~= nil and type(c[key]) ~= "function" then return key .. " must be a function" end
    end
    for key in pairs(c) do
        if not KNOWN_KEYS[key] then return "unknown field " .. tostring(key) .. " (typo?)" end
    end
    if c.lobby ~= nil and type(c.lobby) ~= "boolean" then return "lobby must be true or false" end
    if c.stars ~= nil and (math.type(c.stars) ~= "integer" or c.stars < 1 or c.stars > 5) then
        return "stars must be a whole number from 1 to 5"
    end
    if c.incompatible ~= nil then
        if type(c.incompatible) ~= "table" then return "incompatible must be a list of challenge ids" end
        for _, other in ipairs(c.incompatible) do
            if type(other) ~= "string" or other == c.id then
                return "incompatible must be a list of other challenges' ids"
            end
        end
    end
    if c.loadout ~= nil then
        local problem = startloadout.validate(c.loadout)
        if problem then return "loadout: " .. problem end
    end
    if c.rerollsLoadout ~= nil and type(c.rerollsLoadout) ~= "boolean" then
        return "rerollsLoadout must be true or false"
    end
    if c.lobby and not c.activate then return "lobby = true needs activate and deactivate" end
    if (c.activate == nil) ~= (c.deactivate == nil) then
        return "activate and deactivate must come together (an effect that is switched on must be switchable off)"
    end
    return nil
end

local function loadOne(name, requireFn)
    local ok, result = pcall(requireFn, "challenges." .. name)
    if ok then return true, result end
    local firstErr = result
    ok, result = pcall(requireFn, "challenges." .. name .. ".main")
    if ok then return true, result end
    -- Report the folder error only when the single-file form simply doesn't exist.
    if tostring(firstErr):find("not found", 1, true) then return false, result end
    return false, firstErr
end

function registry.load(names, requireFn, log)
    local list, seen = {}, {}
    for _, name in ipairs(names) do
      if type(name) ~= "string" then
        log("skipped challenge entry " .. tostring(name) .. ": names in challenges/index.lua must be strings")
      else
        local ok, result = loadOne(name, requireFn)
        local problem
        if not ok then
            problem = "failed to load: " .. tostring(result)
        else
            problem = validate(result, seen)
        end
        if problem then
            log("skipped challenge " .. tostring(name) .. ": " .. problem)
        else
            seen[result.id] = true
            list[#list + 1] = result
        end
      end
    end
    return list
end

-- Which challenge files to load, in load order: the names in challenges/index.lua first,
-- in its order, then every other file found in the challenges folder, A-Z. found = nil when the
-- folder couldn't be listed (index.lua alone). Each name once.
function registry.order(listed, found)
    local out, seen = {}, {}
    local function add(name)
        if type(name) == "string" and not seen[name] then
            seen[name] = true
            out[#out + 1] = name
        end
    end
    for _, name in ipairs(listed or {}) do add(name) end
    if found then
        local extra = {}
        for _, name in ipairs(found) do
            if not seen[name] then extra[#extra + 1] = name end
        end
        table.sort(extra)
        for _, name in ipairs(extra) do add(name) end
    end
    return out
end

function registry.byId(list)
    local map = {}
    for _, c in ipairs(list) do map[c.id] = c end
    return map
end

-- Which challenges can't be combined: [id] = { [otherId] = true }, both ways round.
-- From incompatible lists, and every rerollsLoadout challenge against every loadout challenge.
-- Ids that aren't loaded are logged and ignored.
function registry.conflicts(list, log)
    local byId, map = registry.byId(list), {}
    local function link(a, b)
        map[a] = map[a] or {}
        map[b] = map[b] or {}
        map[a][b] = true
        map[b][a] = true
    end
    for _, c in ipairs(list) do
        if c.rerollsLoadout then
            for _, other in ipairs(list) do
                if other.loadout and other.id ~= c.id then link(c.id, other.id) end
            end
        end
        for _, other in ipairs(c.incompatible or {}) do
            if byId[other] then
                link(c.id, other)
            elseif log then
                log(string.format("challenge %s: incompatible lists unknown challenge %s (ignored)", c.id, other))
            end
        end
    end
    return map
end

function registry.goalIsland(challenge, rank, victoryIsland)
    if challenge.goal then return challenge.goal.island end
    return victoryIsland[rank]
end

function registry.goalText(challenge)
    if challenge.goal then return "Goal: clear island " .. challenge.goal.island end
    return "Goal: win the run"
end

function registry.scopeText(challenge)
    return SCOPES[challenge.scope]
end

return registry
