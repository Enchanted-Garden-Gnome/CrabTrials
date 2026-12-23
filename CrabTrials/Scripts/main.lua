--[[
    Crab Trials - a menu of challenges you switch on in the lobby, with a record of which
    ones you've beaten on which difficulty.

    F5 opens / closes the menu (Hotkey in config.lua, or the menu's Settings tab).
    Add a challenge: put challenges/<name>.lua (or challenges/<name>/main.lua) in Scripts.
    See docs/adding-challenges.md and core/registry.lua for the format.
--]]
local LOG_PREFIX = "[CrabTrials] "

local function log(msg) print(LOG_PREFIX .. msg .. "\n") end

-- UE4SS sometimes raises non-string errors; record which step we were on.
local step = "startup"
local function errText(err)
    return (type(err) == "string" and err or (type(err) .. " error")) .. " (step: " .. step .. ")"
end

local config = require("config")
local storeModule = require("core.store")
local recordsModule = require("core.records")
local registry = require("core.registry")
local sessionModule = require("core.session")
local gamestate = require("game.state")

-- Folder of this mod (…/Mods/CrabTrials/), found from this script's own path.
local function modDir()
    local source = debug.getinfo(1, "S").source or ""
    local path = source:gsub("^@", ""):gsub("\\", "/")
    local dir = path:match("^(.*)/Scripts/main%.lua$")
    if dir then return dir .. "/" end
    return "ue4ss/Mods/CrabTrials/"
end

-- A folder we can write to (created if needed), or false.
local function writableFolder(dir)
    local existing = io.open(dir .. ".keep", "rb")
    if existing then
        existing:close()
        return true
    end
    local winPath = dir:gsub("/", "\\"):gsub("\\$", "")
    pcall(os.execute, 'mkdir "' .. winPath .. '" 2>nul')
    local keep = io.open(dir .. ".keep", "wb")
    if keep then keep:close() return true end
    return false
end

-- Records, the saved run and settings live in the game's save folder
-- (%LOCALAPPDATA%/CrabChampions/Saved/CrabTrials/, core/datadir.lua), so replacing the mod folder
-- to update it keeps them. The mod's own data/ folder (where versions before 1.4.0 kept them) is
-- the fallback; its files are copied over once.
step = "data folder"
local datadir = require("core.datadir")
local OLD_DATA_DIR = modDir() .. "data/"
local DATA_DIR = datadir.saveFolder(os.getenv("LOCALAPPDATA"))
if not (DATA_DIR and writableFolder(DATA_DIR)) then
    if DATA_DIR then log("WARNING: can't write to " .. DATA_DIR .. " - keeping records in the mod's data folder") end
    DATA_DIR = OLD_DATA_DIR
    if not writableFolder(DATA_DIR) then log("WARNING: can't write to " .. DATA_DIR .. " - records won't be saved") end
else
    local copied, err = datadir.adopt(OLD_DATA_DIR, DATA_DIR, { "records", "run", "settings" })
    if not copied then
        log("WARNING: " .. err .. " in " .. DATA_DIR .. " - using the mod's data folder until the next start")
        DATA_DIR = OLD_DATA_DIR
    elseif #copied > 0 then
        log("copied " .. table.concat(copied, ", ") .. " from the mod's data folder to " .. DATA_DIR)
        local note = io.open(OLD_DATA_DIR .. "RECORDS MOVED.txt", "wb")
        if note then
            note:write("Crab Trials 1.4.0 and later keep your records in\r\n" .. DATA_DIR:gsub("/", "\\")
                .. "\r\n\r\nThey were copied there. This folder isn't used any more; you can delete it.\r\n")
            note:close()
        end
    end
end
log("records are saved in " .. DATA_DIR)

local storeEarly = storeModule.new(DATA_DIR, log)
-- Settings changed on the menu's Settings tab (core/settings.lua) override config.lua.
local settings = require("core.settings").new(config, storeEarly:load("settings"))

step = "load challenges"
-- Every file in challenges/ is a challenge (game/challengefiles.lua). challenges/index.lua is the
-- fallback list if the folder can't be scanned (and the load order; the menu sorts on its own).
local okIndex, listed = pcall(require, "challenges.index")
if not okIndex or type(listed) ~= "table" then
    log("challenges/index.lua couldn't be read (" .. tostring(listed) .. ") - loading the folder's files A-Z")
    listed = nil
end
local scanStart = os.clock()
local found, notFound = require("game.challengefiles").list(modDir():match("([^/\\]+)[/\\]$") or "CrabTrials")
if found then
    local inIndex = {}
    for _, name in ipairs(listed or {}) do inIndex[name] = true end
    local extra = {}
    for _, name in ipairs(found) do if not inIndex[name] then extra[#extra + 1] = name end end
    log(string.format("found %d challenge files in %.2f s%s", #found, os.clock() - scanStart,
        #extra > 0 and (" - not in index.lua: " .. table.concat(extra, ", ")) or ""))
else
    log("couldn't list the challenges folder (" .. tostring(notFound) .. ") - loading what challenges/index.lua names")
end
local challenges = registry.load(registry.order(listed, found), require, log)
local store = storeEarly
local records = recordsModule.new(store:load("records"), config.Medals)

-- What a "Challenge complete" popup says under the name.
local function popupItem(name, medal)
    local flex = config.FullFlex
    local subtitle = (flex and medal == flex.medal) and ("Full flex " .. flex.difficulty) or (medal .. " difficulty")
    return { name = name, medal = medal, subtitle = subtitle }
end

-- "Challenge complete" popups, shown one at a time.
local popups = require("core.toastqueue").new(config.PopupSeconds * 1000)
local toast = require("ui.toast").new { gamestate = gamestate, log = log }

-- Damage blocking used by the No Shooting / No Melee / No Abilities challenges.
step = "damage"
local damageGame = require("game.damage").new { gamestate = gamestate, log = log }
local blocklistModule = require("core.blocklist")
local blocklist = blocklistModule.new(config.DamageTypes, function(source, blocked)
    damageGame:onSourceChanged(source, blocked)
end)
damageGame:install(blocklist)

-- Item restrictions (salvage-only / locked) used by Ninja, Peasant, Tamotoa, BFF Tony, ...
step = "items"
local itemRules = require("core.itemrules").new()
local keyInput = require("game.input").new { log = log }
local itemGate = require("game.items").new { gamestate = gamestate, rules = itemRules, log = log }
-- World locks (portals, totems, chests, shops, rocks, drop / slots / salvage) - core/worldrules.
local worldRules = require("core.worldrules").new()

-- Control challenges (Feelin' Lucky, Grounded, Backasswards, Rebind Purgatory / Hell / Roulette).
-- Challenges claim keys in core/controls; game/controls applies the claims every tick (in memory
-- only, real bindings while a game menu is open). Grounded's unstuck key is a raw key bind.
step = "controls"
local controls = require("core.controls").new { clock = os.clock }
local controlsGame = require("game.controls").new { input = keyInput, controls = controls, gamestate = gamestate,
    log = log, unstuckKey = config.Grounded.UnstuckKey }
-- Every key the unstuck key can be set to is bound once; only the current one does anything, so
-- a change on the Settings tab works at once.
for _, name in ipairs(settings:choices("unstuckKey")) do
    local key = Key[name]
    if key then
        RegisterKeyBind(key, function()
            ExecuteInGameThread(function()
                if config.Grounded.UnstuckKey ~= name then return end
                local ok, err = pcall(function()
                    local text = require("core.controls").unstuckMessage(controls:pressUnstuck())
                    if text then
                        pcall(gamestate.notify, text)
                        log(text)
                    end
                    controlsGame:tick()
                end)
                if not ok then log("error in unstuck key: " .. errText(err)) end
            end)
        end)
    else
        log("WARNING: unstuck key " .. tostring(name) .. " isn't a UE4SS key name")
    end
end

------------------------------------------------------------------------
-- Loadout challenges (Lady Luck, Gangster, Spin Cycle, Crab Bender, Teflon).
--   services.equip   run-start loadout (core/loadoutjob.lua)
--   services.loadout weapon/ability/melee lists, weapon mods (game/loadout.lua)
--   services.watch   per-poll callbacks during a run (core/watchers.lua)
--   services.player  damage taken + Teflon's kill (game/player.lua)
--   services.meter   on-screen text meter (ui/meter.lua)
-- Nothing here touches the game until a challenge uses it (all calls come from the poll,
-- the menu or hooks). tickLoadout(state) is called from tick().
------------------------------------------------------------------------
step = "loadout"
local loadoutGame = require("game.loadout").new { gamestate = gamestate, log = log }
local playerGame = require("game.player").new { gamestate = gamestate, log = log }
playerGame:install()
local damageMeter = require("ui.meter").new { log = log }
local runWatchers = require("core.watchers").new(log)
local equipJob = require("core.loadoutjob").new {
    game = {
        current = function() return loadoutGame:current() end,
        candidates = function(slot) return loadoutGame:candidates(slot) end,
        equip = function(target) loadoutGame:equip(target) end,
    },
    log = log,
    notify = function(text) pcall(gamestate.notify, text) end,
}
-- The Randomizer challenge's totem (game/randomizer.lua), set up once the world hooks exist below.
local randomizerGame = nil
-- Every service a challenge can use (ctx.services); see docs/adding-challenges.md.
local services = {
    damage = blocklist, items = itemRules, world = worldRules, controls = controls, rng = math.random,
    lobby = { modifiers = function()
        local gs = FindFirstOf("CrabGS")
        return (gs and gs:IsValid()) and gamestate.modifiers(gs) or {}
    end },
    equip = equipJob, loadout = loadoutGame, watch = runWatchers, player = playerGame, meter = damageMeter,
    randomizer = { trigger = function() return randomizerGame ~= nil and randomizerGame:trigger() end },
}

local session = sessionModule.new {
    challenges = challenges,
    config = config,
    records = records,
    store = store,
    notify = function(text) pcall(gamestate.notify, text) end,
    onCompleted = function(challenge, medal) popups:push(popupItem(challenge.name, medal)) end,
    services = services,
    log = log,
}

-- Start requirements: nil when the run may start, otherwise the message explaining what's missing.
-- game/world.lua keeps the New Run portal locked (and its prompt says why) while this returns one.
local function startBlockedMessage()
    local blockers = session:startBlockers()
    if #blockers == 0 then return nil end
    local lines = {}
    for i, b in ipairs(blockers) do lines[i] = b.message end
    return table.concat(lines, "\n")
end

-- Interaction locks (game/world.lua): taking / salvaging / buying / chests / totems / portals,
-- dropping, buying slots, auto-loot, unbreakable rocks. The New Run portal also obeys start
-- requirements. Everything is enforced by cancelling the game's own action - no key changes.
step = "world"
local dev = nil   -- development hooks (game/devtools.lua), only when a debug_*.txt flag file exists
local lastIslandType = "None"
local worldGame = require("game.world").new {
    gamestate = gamestate,
    log = log,
    items = itemGate,
    itemRules = itemRules,
    worldRules = worldRules,
    startBlocked = function() return startBlockedMessage() end,
    testLock = function(islandType) return dev and dev:portalLock(islandType) end,
    island = function() return lastIslandType end,
}
worldGame:install()
randomizerGame = require("game.randomizer").new { gamestate = gamestate, log = log, world = worldGame }

-- True from a portal countdown until the next island is up (see the map change step in tick).
local mapChanging = false

local lastStartBlock = nil
local tickLoadoutBody
local function tickLoadout(state)
    local ok, err = pcall(tickLoadoutBody, state)
    if not ok then log("error in loadout challenges: " .. tostring(err)) end
end
tickLoadoutBody = function(state)
    if session:phase() == "run" then
        equipJob:tick(state)
        runWatchers:run(state)
        if not mapChanging then damageMeter:keepAlive() end
    elseif state.islandType == "Lobby" then
        -- The New Run portal is locked while this returns a message (game/world.lua); log changes.
        local message = startBlockedMessage()
        if message ~= lastStartBlock then
            lastStartBlock = message
            log(message and ("start requirement not met: " .. message) or "start requirements met")
        end
    end
end

step = "menu"
local menu = require("ui.menu").new {
    session = session,
    challenges = challenges,
    records = records,
    config = config,
    gamestate = gamestate,
    log = log,
    settings = settings,
    dataDir = datadir.shown(DATA_DIR, os.getenv("LOCALAPPDATA")),
    onSettingsChanged = function()
        local saved, err = store:save("settings", settings:data())
        if not saved then log("couldn't save the settings: " .. tostring(err)) end
        -- the unstuck key's check against the game's own keys runs again on the next tick
        controlsGame.unstuckKey = config.Grounded.UnstuckKey
        controlsGame.keysLearned = false
        log(string.format("settings: menu key %s, unstuck key %s, detailed log %s", config.Hotkey,
            config.Grounded.UnstuckKey, tostring(config.LogState)))
    end,
}

step = "dev tools"
dev = require("game.devtools").new {
    modDir = modDir(), log = log, gamestate = gamestate, session = session, challenges = challenges, menu = menu,
    config = config, worldGame = worldGame, worldRules = worldRules, itemRules = itemRules, itemGate = itemGate,
    loadout = loadoutGame, blocklist = blocklist, player = playerGame, damageMeter = damageMeter, popups = popups,
    popupItem = popupItem, startBlockedMessage = startBlockedMessage, dataDir = DATA_DIR,
}

local lastStateText = nil
local mapWatch = require("core.mapchange").new()
-- Maps loaded so far (counted by the ClientRestart hook below). The session gets the count as
-- state.mapLoad once the new map has settled and the player is there: a new count in the lobby
-- makes every switched-on challenge apply itself again (core/session.lua, restartLobby).
local mapLoads, mapLoadedAt = 0, 0
local MAP_SETTLE_SECONDS = 1
local function settledMapLoad()
    if mapLoads == 0 or os.clock() - mapLoadedAt < MAP_SETTLE_SECONDS then return nil end
    local pc = gamestate.localController()
    local ps = pc and pc.PlayerState
    if not (ps and ps:IsValid() and gamestate.localPlayer()) then return nil end
    return mapLoads
end
local lastOnlyShielded = false
local shieldTicks = 0
local function tick()
    step = "read state"
    -- Difficulty modifiers only matter when a run starts (full flex), so they're only read
    -- in the lobby phase: every enum read makes UE4SS build a whole new Lua table.
    local state = gamestate.read(session:phase() == "lobby")
    if not state then return end
    if config.LogState then
        local text = string.format("state: %s / %s / island %d / %s", state.islandType, state.matchState,
            state.island, state.difficulty)
        if text ~= lastStateText then
            lastStateText = text
            log(text)
        end
    end
    lastIslandType = state.islandType
    state.mapLoad = settledMapLoad()
    step = "map change"
    -- A map change (core/mapchange.lua): take our on-screen widgets down and pause item checks
    -- until the island is up, then rebuild them fresh for the new map.
    local change = mapWatch:update(state)
    mapChanging = mapWatch.changing
    if change == "start" then
        menu:discard()
        toast:discard()
        damageMeter:discard()
        itemGate:clearCache()
        worldGame:mapChanged()
        log("map change - on-screen widgets removed until the island is up")
    end
    step = "session update"
    session:update(state)
    step = "controls"   -- control challenges: apply key claims (see the controls block above)
    controlsGame:tick()
    step = "loadout challenges"
    tickLoadout(state)   -- loadout challenges block (see above)
    step = "world"
    if session:phase() == "run" and not mapChanging then worldGame:tick(state, os.clock())
    elseif not mapChanging then
        -- lobby: the New Run portal's prompt shows unmet start requirements, and Death Wish
        -- blesses the New Run portal
        local okP, errP = pcall(worldGame.refreshPrompts, worldGame)
        if not okP then log("prompt error: " .. tostring(errP)) end
        worldGame:tickBlessing(state, os.clock())
    end
    step = "ability areas"
    damageGame:tick()
    if dev then dev:tick(state, mapChanging, function(name) step = name end) end
    step = "shield check"
    shieldTicks = shieldTicks + 1
    if blocklist:wantsShieldInfo() and shieldTicks % 4 ~= 0 then
        -- checked once a second (reading every enemy's buff is expensive in UE4SS)
    elseif blocklist:wantsShieldInfo() then
        local onlyShielded = blocklistModule.onlyShielded(gamestate.enemies())
        if onlyShielded ~= lastOnlyShielded then
            lastOnlyShielded = onlyShielded
            log(onlyShielded and "only shielded enemies left - melee allowed" or "unshielded enemies around - melee blocked again")
        end
        blocklist:setOnlyShieldedLeft(onlyShielded)
    else
        lastOnlyShielded = false
        blocklist:setOnlyShieldedLeft(false)
    end
    step = "popup"
    if not mapChanging and popups:tick(config.PollIntervalMs) then
        local item = popups:current()
        if item then
            toast:show(item)
            log("popup shown: " .. item.name)
        else
            toast:hide()
        end
    end
    if menu:isOpen() then
        step = "menu refresh"
        menu:refresh()
    end
end

-- All loops run ON THE GAME THREAD (LoopInGameThreadWithDelay). UE4SS 4.0 runs LoopAsync
-- callbacks on a background thread that shares the Lua state with game-thread hooks without any
-- locking - that data race corrupted Lua memory and crashed the game mid-run (Dec 2026).

local polling = false
local function startPolling()
    if polling then return end
    polling = true
    log("watching the game state")
    LoopInGameThreadWithDelay(config.PollIntervalMs, function()
        local ok, err = pcall(tick)
        if not ok then log("error: " .. errText(err)) end
    end)
end

-- Start watching only once a player exists (after the first map has loaded), to keep startup light.
RegisterHook("/Script/Engine.PlayerController:ClientRestart", function()
    mapLoads, mapLoadedAt = mapLoads + 1, os.clock()
    local ok, err = pcall(startPolling)
    if not ok then log("error: " .. errText(err)) end
end)

-- Keys. Everything runs on the game thread inside pcall.
local function onGameThread(name, fn)
    return function()
        ExecuteInGameThread(function()
            local ok, err = pcall(fn)
            if not ok then log("error in " .. name .. ": " .. errText(err)) end
        end)
    end
end

-- Every key the menu key can be set to is bound once; only the current one opens the menu.
for _, name in ipairs(settings:choices("menuKey")) do
    local key = Key[name]
    if key then
        RegisterKeyBind(key, onGameThread("hotkey", function()
            if config.Hotkey == name then menu:toggle() end
        end))
    else
        log("WARNING: menu key " .. tostring(name) .. " isn't a UE4SS key name")
    end
end
RegisterKeyBind(Key.LEFT_MOUSE_BUTTON, onGameThread("click", function() menu:click() end))
local KEYS = {
    { Key.UP_ARROW, "Up" }, { Key.DOWN_ARROW, "Down" }, { Key.LEFT_ARROW, "Left" }, { Key.RIGHT_ARROW, "Right" },
    { Key.SPACE, "Space" }, { Key.RETURN, "Enter" }, { Key.PAGE_UP, "PageUp" }, { Key.PAGE_DOWN, "PageDown" },
}
for _, k in ipairs(KEYS) do
    RegisterKeyBind(k[1], onGameThread("key " .. k[2], function() menu:key(k[2]) end))
end

log(string.format("Crab Trials %s: loaded %d challenges - press %s in game", require("version"), #challenges,
    config.Hotkey))
