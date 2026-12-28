--[[
    The run state machine. Fed a plain game-state table on every poll:
      { islandType = "Arena", matchState = "StartedIsland", island = 3, difficulty = "Gold" }

    Lobby: the player's switches are editable and set up the next NEW run.
    New run (first island <= 1): switches lock; the run's challenges + difficulty are saved
      to the "run" data file so the run remembers them.
    Continued run (first island > 1): the saved challenges are restored instead of the
      switches; if there's no matching saved run, the run has no challenges. The saved run must
      have the same difficulty and, once the island is up, fit the island it's continued on
      (Session:isSavedRun); if not, it's another run and the saved challenges are dropped.
    The saved run is deleted on death / game over and replaced by the next new run. Going back to
      the lobby keeps it, also after a win: the game lets you continue past the victory island.
      Its victory and credited stay with it, so nothing is credited twice.
--]]
local registry = require("core.registry")
local startloadout = require("core.startloadout")

local Session = {}
Session.__index = Session

local session = {}

------------------------------------------------------------------------
-- A challenge's start check and effects, including its declared loadout. The session calls these;
-- tests call them too, so they check exactly what the game does.
------------------------------------------------------------------------

-- ok, message. The loadout requirement first, then canStart. canStart may throw (callers pcall).
function session.startCheck(challenge, ctx)
    if challenge.loadout then
        local current = ctx.services.loadout and ctx.services.loadout:current()
        local message = startloadout.blocker(challenge.loadout, current)
        if message then return false, challenge.name .. ": " .. message end
    end
    if challenge.canStart then return challenge.canStart(ctx) end
    return true
end

local function loadoutOwner(challenge) return challenge.id .. ":loadout" end

function session.activateEffect(challenge, ctx)
    if challenge.activate then challenge.activate(ctx) end
    if challenge.loadout then
        local candidates = {}
        for slot in pairs(startloadout.SLOTS) do
            if challenge.loadout[slot] then
                local ok, list = pcall(function() return ctx.services.loadout:candidates(slot) end)
                candidates[slot] = ok and list or {}
            end
        end
        local rule = startloadout.itemRule(challenge.loadout, candidates)
        if rule then ctx.services.items:add(loadoutOwner(challenge), challenge.name, rule) end
    end
end

function session.deactivateEffect(challenge, ctx)
    if challenge.loadout then ctx.services.items:remove(loadoutOwner(challenge)) end
    if challenge.deactivate then challenge.deactivate(ctx) end
end

local EFFECT = { activate = session.activateEffect, deactivate = session.deactivateEffect }

-- The game autosaves on entering the 1st and 4th island of every 7, and Continue Run goes back to that
-- island: at most this many islands before the one the run had reached.
local MAX_ISLANDS_BACK = 3

local RUN_ENDERS = { AllPlayersEliminated = true, GameOver = true }

function session.new(opts)
    local self = setmetatable({
        challenges = opts.challenges,
        byId = registry.byId(opts.challenges),
        conflicts = registry.conflicts(opts.challenges, opts.log),
        config = opts.config,
        records = opts.records,
        store = opts.store,
        notify = opts.notify,
        onCompleted = opts.onCompleted,   -- optional fn(challenge, rank): the completion popup
        services = opts.services or {},   -- handed to challenges as ctx.services (e.g. damage)
        log = opts.log,
        selection = {},     -- [id] = true, lobby switches
        mode = "lobby",     -- "lobby" | "run"
        run = nil,          -- { difficulty, ids, restored, victory, credited, savedIsland, ended }
        seenFirst = false,
        waitLogged = false,
        rankIndex = {},
    }, Session)
    for _, rank in ipairs(opts.config.Ranks) do self.rankIndex[rank] = true end
    return self
end

function Session:phase() return self.mode end

function Session:isLocked() return self.mode == "run" end

function Session:isOn(id)
    if self.mode == "run" then
        for _, runId in ipairs(self.run.ids) do
            if runId == id then return true end
        end
        return false
    end
    return self.selection[id] == true
end

-- Names of switched-on challenges that can't be combined with this one (in list order).
function Session:clashes(id)
    local names, with = {}, self.conflicts[id]
    if not with then return names end
    for _, c in ipairs(self.challenges) do
        if with[c.id] and self.selection[c.id] then names[#names + 1] = c.name end
    end
    return names
end

-- Names of every challenge this one can't be combined with (in list order).
function Session:incompatibleNames(id)
    local names, with = {}, self.conflicts[id] or {}
    for _, c in ipairs(self.challenges) do
        if with[c.id] then names[#names + 1] = c.name end
    end
    return names
end

function Session:setOn(id, on)
    if self:isLocked() or self.byId[id] == nil then return false end
    on = on and true or false
    if on and not self:isOn(id) then
        local clash = self:clashes(id)
        if #clash > 0 then
            if self.notify then
                self.notify(string.format("%s can't be combined with %s", self.byId[id].name,
                    table.concat(clash, " or ")))
            end
            return false
        end
    end
    if self:isOn(id) ~= on and not self:callSwitch(self.byId[id], on) then return false end
    self.selection[id] = on or nil
    self.blockersCache = nil
    self:syncLobby()
    return true
end

-- Challenges with lobby = true are in effect in the lobby while switched on; the run takes over
-- once it starts, and they come back in the lobby afterwards.
function Session:syncLobby()
    self.lobbyActive = self.lobbyActive or {}
    for _, c in ipairs(self.challenges) do
        if c.lobby then
            local want = self.mode == "lobby" and self.selection[c.id] == true
            local isOn = self.lobbyActive[c.id] == true
            if want ~= isOn then
                self.lobbyActive[c.id] = want or nil
                local ctx = { log = self.log, notify = self.notify, state = {}, services = self.services, challenge = c,
                    run = { isNew = false, restored = false, lobby = true } }
                local ok, err = pcall(EFFECT[want and "activate" or "deactivate"], c, ctx)
                if not ok then self.log(string.format("challenge %s lobby %s failed: %s", c.id,
                    want and "activate" or "deactivate", tostring(err))) end
            end
        end
    end
end

-- A lobby map has just loaded (back from a run, or "Quit to lobby" while in the lobby): the game
-- has reset your items, so every switched-on challenge starts over - its lobby effect off,
-- onSwitch(on) again (lobby gifts come back), its lobby effect on. One that can't be applied
-- again (no room, an error) is switched off, and chat says so.
function Session:restartLobby()
    self.lobbyActive = self.lobbyActive or {}
    for _, c in ipairs(self.challenges) do
        if self.lobbyActive[c.id] then
            self.lobbyActive[c.id] = nil
            local ctx = { log = self.log, notify = self.notify, state = {}, services = self.services, challenge = c,
                run = { isNew = false, restored = false, lobby = true } }
            local ok, err = pcall(EFFECT.deactivate, c, ctx)
            if not ok then self.log(string.format("challenge %s lobby deactivate failed: %s", c.id, tostring(err))) end
        end
    end
    local again = 0
    for _, c in ipairs(self.challenges) do
        if self.selection[c.id] then
            if self:callSwitch(c, true) then
                again = again + 1
            else
                self.selection[c.id] = nil
                self.log(string.format("challenge %s switched off: it couldn't be applied again in the lobby", c.id))
                if self.notify then self.notify(c.name .. " was switched off: it couldn't be applied again") end
            end
        end
    end
    if again > 0 then self.log(string.format("lobby loaded - %d switched-on challenge(s) applied again", again)) end
    self.blockersCache = nil
    self:syncLobby()
end

-- Lobby switch callback (challenge.onSwitch). Switching on is refused when it errors or
-- returns false; switching off always goes through.
function Session:callSwitch(challenge, on)
    local fn = challenge.onSwitch
    if not fn then return true end
    local ctx = { log = self.log, notify = self.notify, services = self.services, challenge = challenge }
    local ok, result = pcall(fn, ctx, on)
    if not ok then
        self.log(string.format("challenge %s onSwitch(%s) failed: %s", challenge.id, tostring(on), tostring(result)))
        return not on
    end
    return (not on) or result ~= false
end

-- Start requirements (challenge.canStart) of the switched-on challenges that aren't met:
-- { { id, name, message }, ... }. Empty during a run. A failing check never blocks.
-- Worked out once per poll (update) or switch change and shared by every caller in between (main's
-- tick, the New Run prompt, the menu): the checks read names from the game, which is slow.
function Session:startBlockers()
    if not self.blockersCache then self.blockersCache = self:computeStartBlockers() end
    return self.blockersCache
end

function Session:computeStartBlockers()
    local list = {}
    if self:isLocked() then return list end
    for _, c in ipairs(self.challenges) do
        if (c.canStart or c.loadout) and self.selection[c.id] then
            local ctx = { log = self.log, notify = self.notify, services = self.services, challenge = c }
            local ok, allowed, message = pcall(session.startCheck, c, ctx)
            if not ok then
                self.log(string.format("challenge %s canStart failed: %s", c.id, tostring(allowed)))
            elseif not allowed then
                list[#list + 1] = { id = c.id, name = c.name,
                    message = type(message) == "string" and message or (c.name .. ": you can't start the run yet") }
            end
        end
    end
    return list
end

-- Switched-on ids in registry order (the run's set while in a run).
function Session:onIds()
    local ids = {}
    for _, c in ipairs(self.challenges) do
        if self:isOn(c.id) then ids[#ids + 1] = c.id end
    end
    return ids
end

function Session:runInfo()
    if not self.run then return nil end
    local ids = {}
    for i, id in ipairs(self.run.ids) do ids[i] = id end
    return { difficulty = self.run.difficulty, ids = ids, restored = self.run.restored }
end

function Session:saveRun()
    local credited = {}
    for id in pairs(self.run.credited) do credited[id] = true end
    self.store:save("run", {
        difficulty = self.run.difficulty,
        ids = self.run.ids,
        victory = self.run.victory,
        credited = credited,
        fullFlex = self.run.fullFlex == true,
        keep = self.run.keep,            -- what its challenges want to remember (ctx.run.keep), by id
        island = self.run.savedIsland,   -- the island the run is on (nil until its first one is up)
    })
end

-- Is this the full flex difficulty with every flex modifier on? (config.FullFlex)
function Session:isFullFlex(state)
    local flex = self.config.FullFlex
    if not flex or state.difficulty ~= flex.difficulty then return false end
    local on = {}
    for _, m in ipairs(state.modifiers or {}) do on[m] = true end
    for _, m in ipairs(flex.modifiers) do
        if not on[m] then return false end
    end
    return true
end

function Session:startNewRun(state)
    local ids = {}
    for _, c in ipairs(self.challenges) do
        if self.selection[c.id] then ids[#ids + 1] = c.id end
    end
    self.run = { difficulty = state.difficulty, ids = ids, restored = false, victory = false, credited = {}, active = {},
        fullFlex = self:isFullFlex(state), isNew = true, keep = {} }
    self:saveRun()
    if #ids > 0 then
        for _, id in ipairs(ids) do
            for _, rank in ipairs(self:statRanks()) do self.records:addAttempt(id, rank) end
        end
        self:saveRecords()
    end
    self.log(string.format("new run on %s%s with %d challenge(s)", tostring(state.difficulty),
        self.run.fullFlex and " (full flex)" or "", #ids))
end

function Session:continueRun(state)
    local saved = self.store:load("run")
    if type(saved) ~= "table" or saved.difficulty ~= state.difficulty or type(saved.ids) ~= "table" then
        self.log("continued run has no saved challenges (or they belong to another run) - no challenges this run")
        self.run = { difficulty = state.difficulty, ids = {}, restored = false, victory = false, credited = {}, active = {} }
        return
    end
    local ids = {}
    for _, id in ipairs(saved.ids) do
        if self.byId[id] then ids[#ids + 1] = id end
    end
    local credited = {}
    if type(saved.credited) == "table" then
        for id in pairs(saved.credited) do credited[id] = true end
    end
    self.run = {
        difficulty = state.difficulty, ids = ids, restored = true,
        victory = saved.victory == true, credited = credited, active = {}, fullFlex = saved.fullFlex == true,
        keep = type(saved.keep) == "table" and saved.keep or {},
        savedIsland = tonumber(saved.island), unchecked = true,   -- see checkContinued
    }
    self.log(string.format("continued run on %s with %d saved challenge(s)", tostring(state.difficulty), #ids))
end

-- Can the restored run be the one that is now on this island? The game doesn't say which run it
-- continues, and the saved run may be another one (a run played without the mod in between, or
-- someone else's game you joined).
function Session:isSavedRun(island)
    local reached = self.run.savedIsland
    -- one more: the game saves on the way to an island, we save once it's up
    if reached then return island >= reached - MAX_ISLANDS_BACK and island <= reached + 1 end
    -- Saved by 1.4.0 or older, without the island: it can't have come further than its
    -- challenges' best island.
    for _, id in ipairs(self.run.ids) do
        local best = self.records:stats(id, self.run.difficulty).bestIsland
        if best and island > best + 1 then return false end
    end
    return true
end

-- Every poll, before anything is recorded. Once the island is up its number can be trusted: check a
-- restored run against it, then keep the saved run's island up to date.
function Session:checkContinued(state)
    if state.matchState ~= "StartedIsland" and state.matchState ~= "ClearedIsland" then return end
    local run, island = self.run, tonumber(state.island) or 0
    if island < 1 then return end
    if run.unchecked then
        run.unchecked = nil
        if not self:isSavedRun(island) then
            self.log(string.format("continued on island %d, but the saved run (%s) belongs to another run - no challenges this run",
                island, run.savedIsland and ("on island " .. run.savedIsland) or "from an older version"))
            self:syncEffects(state, false)
            self.run = { difficulty = run.difficulty, ids = {}, restored = false, victory = false, credited = {}, active = {} }
        end
    end
    if self.run.savedIsland ~= island then
        self.run.savedIsland = island
        self:saveRun()
    end
end

------------------------------------------------------------------------
-- Effects: activate/deactivate are only called on transitions.
------------------------------------------------------------------------

function Session:isCombat(state)
    if state.matchState ~= "StartedIsland" then return false end
    for _, t in ipairs(self.config.NonCombatIslandTypes) do
        if t == state.islandType then return false end
    end
    return true
end

function Session:callEffect(challenge, which, state)
    local fn = EFFECT[which]   -- activate / deactivate also handle the declared loadout
    if not fn then
        if not challenge[which] then return end
        fn = function(c, ctx) return c[which](ctx) end
    elseif not challenge[which] and not challenge.loadout then
        return
    end
    local run = self.run
    if type(run.keep[challenge.id]) ~= "table" then run.keep[challenge.id] = {} end
    local ctx = { log = self.log, notify = self.notify, state = state, services = self.services, challenge = challenge,
        run = { isNew = run.isNew == true, restored = run.restored == true, difficulty = run.difficulty,
            keep = run.keep[challenge.id] } }
    local ok, err = pcall(fn, challenge, ctx)
    if not ok then
        self.log(string.format("challenge %s %s failed: %s", challenge.id, which, tostring(err)))
    end
end

-- wanted: should effects be on right now (false once the run has ended)
function Session:syncEffects(state, wanted)
    local combat = wanted and self:isCombat(state)
    for _, id in ipairs(self.run.ids) do
        local c = self.byId[id]
        local shouldBeOn = wanted and (c.scope == "whole_run" or combat)
        local isOn = self.run.active[id] == true
        if shouldBeOn and not isOn then
            self.run.active[id] = true
            self:callEffect(c, "activate", state)
        elseif isOn and not shouldBeOn then
            self.run.active[id] = nil
            self:callEffect(c, "deactivate", state)
        end
    end
end

-- onIsland: active challenges hear about each new island number. The island the run
-- starts (or continues) on is the baseline and gets no call - activate covers it.
function Session:checkIsland(state)
    local island = tonumber(state.island)
    if island == nil then return end
    local last = self.run.island
    self.run.island = island
    if last == nil or last == island then return end
    for _, id in ipairs(self.run.ids) do
        if self.run.active[id] then self:callEffect(self.byId[id], "onIsland", state) end
    end
end

------------------------------------------------------------------------
-- Completion: checked whenever the game says the island is cleared.
------------------------------------------------------------------------

-- The difficulties this run's stats count under: its own, plus the full flex medal for a
-- full-flex run.
function Session:statRanks()
    local ranks = { self.run.difficulty }
    local flex = self.config.FullFlex
    if self.run.fullFlex and flex and self.run.difficulty == flex.difficulty then ranks[2] = flex.medal end
    return ranks
end

-- Best island for every challenge in the run (saved only when one improves).
function Session:noteBestIsland(state)
    if state.matchState ~= "StartedIsland" and state.matchState ~= "ClearedIsland" then return end
    if (tonumber(state.island) or 0) < 1 or state.island == self.run.notedIsland then return end
    self.run.notedIsland = state.island
    local improved = false
    for _, id in ipairs(self.run.ids) do
        for _, rank in ipairs(self:statRanks()) do
            if self.records:noteIsland(id, rank, state.island) then improved = true end
        end
    end
    if improved then self:saveRecords() end
end

-- Writes the records file; if that fails it's kept in memory and retried on the next island clear.
function Session:saveRecords()
    local saved, err = self.store:save("records", self.records:data())
    if not saved then
        self.recordsUnsaved = true
        self.log("couldn't save records yet (" .. tostring(err) .. ") - will retry")
    end
    return saved
end

function Session:checkCompletion(state)
    if self.recordsUnsaved then
        -- a completion that couldn't be written earlier: try again
        if self.store:save("records", self.records:data()) then
            self.recordsUnsaved = false
            self.log("records saved (retry)")
        end
    end
    local run = self.run
    local island = tonumber(state.island) or 0
    local victoryIsland = self.config.VictoryIsland[run.difficulty]
    if victoryIsland == nil then
        if not run.warnedRank then
            run.warnedRank = true
            self.log(string.format("no victory island for difficulty %s - challenges can't complete this run",
                tostring(run.difficulty)))
        end
        return
    end
    local changed = false
    if island >= victoryIsland and not run.victory then
        run.victory = true
        changed = true
    end
    for _, id in ipairs(run.ids) do
        local c = self.byId[id]
        local goal = registry.goalIsland(c, run.difficulty, self.config.VictoryIsland)
        if not run.credited[id] and goal and island >= goal then
            run.credited[id] = true
            changed = true
            for _, rank in ipairs(self:statRanks()) do
                self.records:addWin(id, rank)
                self.records:noteWinTime(id, rank, state.timeTaken)
            end
            self.records:add(id, run.difficulty)
            local medal = run.difficulty
            local flex = self.config.FullFlex
            if run.fullFlex and flex and run.difficulty == flex.difficulty then
                self.records:add(id, flex.medal)
                medal = flex.medal
            end
            local saved, saveErr = self.store:save("records", self.records:data())
            if not saved then
                -- Kept in memory and retried on the next island clear; say so now.
                self.recordsUnsaved = true
                self.log("couldn't save records: " .. tostring(saveErr))
            end
            if self.onCompleted then
                local ok, err = pcall(self.onCompleted, c, medal)
                if not ok then self.log("completion popup failed: " .. tostring(err)) end
            else
                local flexLabel = flex and medal == flex.medal and flex.label
                self.notify(string.format("Challenge complete: %s (%s)", c.name, flexLabel or medal))
            end
            if not saved then
                self.notify(string.format("%s: completion couldn't be saved yet - it will be retried", c.name))
            end
            self.log(string.format("completed %s on %s at island %d (medal: %s)", id, run.difficulty, island, medal))
        end
    end
    if changed then self:saveRun() end
end

------------------------------------------------------------------------

function Session:endRun(state)
    self:syncEffects(state, false)
    self.run.ended = true
    self.store:delete("run")
    self.log(string.format("run ended: %s at island %s (victory: %s)", tostring(state.matchState),
        tostring(state.island), self.run.victory and "yes" or "no"))
end

function Session:backToLobby(state)
    if self.run then self:syncEffects(state, false) end
    self.run = nil
    self.mode = "lobby"
    self.waitLogged = false
end

-- Can a run be started from this state? Freshly loaded maps can briefly report defaults.
function Session:decidable(state)
    if state.islandType == "None" then return false end
    if not self.rankIndex[state.difficulty] then
        if not self.waitLogged then
            self.waitLogged = true
            self.log(string.format("difficulty %s isn't a known rank (yet) - waiting before starting the run",
                tostring(state.difficulty)))
        end
        return false
    end
    return true
end

function Session:isNewRun(state, first)
    if state.islandType == "NewRun" then return true end
    if state.islandType == "ContinueRun" then return false end
    if first then return false end
    return (tonumber(state.island) or 0) <= 1
end

function Session:update(state)
    self.blockersCache = nil   -- the loadout may have changed since the last poll
    if type(state) ~= "table" then return end
    local inLobby = state.islandType == "Lobby"
    -- state.mapLoad counts loaded maps (main.lua; nil until the player is ready): a new count in the
    -- lobby means a freshly loaded lobby map.
    local newLobbyMap = inLobby and state.mapLoad ~= nil and state.mapLoad ~= self.lobbyMapLoad

    if self.mode == "lobby" then
        if not inLobby then
            if not self:decidable(state) then return end
            if self:isNewRun(state, not self.seenFirst) then
                self:startNewRun(state)
            else
                self:continueRun(state)
            end
            self.mode = "run"
            self.waitLogged = false
            self:syncLobby()   -- lobby effects off; the run's own effects take over
        end
    elseif inLobby then
        self:backToLobby(state)
        if not newLobbyMap then self:syncLobby() end   -- restartLobby below does it otherwise
    end
    if newLobbyMap then
        self.lobbyMapLoad = state.mapLoad
        self:restartLobby()
    end
    self.seenFirst = true

    if self.mode ~= "run" or self.run.ended then return end
    if RUN_ENDERS[state.matchState] then
        self:endRun(state)
        return
    end
    self:checkContinued(state)
    self:syncEffects(state, true)
    self:checkIsland(state)
    self:noteBestIsland(state)
    -- Only the poll where the island first becomes cleared counts, with that poll's island.
    local justCleared = state.matchState == "ClearedIsland" and self.run.lastMatch ~= "ClearedIsland"
    self.run.lastMatch = state.matchState
    if justCleared then
        self:saveRun()   -- what the challenges keep, up to the end of the island
        self:checkCompletion(state)
    end
end

return session
