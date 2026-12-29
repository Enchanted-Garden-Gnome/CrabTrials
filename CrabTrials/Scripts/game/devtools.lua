--[[
    Development hooks, switched on by flag files in the mod folder (tools/ingame_check.sh and the
    self-test runner drop them in). Players never have these files, so devtools.new returns nil and
    none of this runs. Safe to leave out of a release package along with game/selftest.lua and
    game/damagelog.lua.

    Flag files:
      debug_selftest.txt (+ debug_selftest_<mode>.txt)  in-game self-test, see game/selftest.lua
      debug_damage_log.txt   log every hit and damaging actor (game/damagelog.lua)
      debug_open_menu.txt    open the menu in the lobby; with debug_menu_sort.txt the sort is cycled
                             once (debug_menu_completed.txt: the Completed sort), debug_menu_records.txt
                             opens the Records tab (debug_menu_settings.txt: the Settings tab), and
                             debug_switch_on.txt (one id per line) switches challenges on first
      debug_toast.txt        show a completion popup
      debug_bar.txt          show the damage bar
      debug_kill.txt         kill the player in the lobby
      debug_newrun.txt       switch Teflon on and try the New Run portal
      debug_portal.txt       lock the Arcade portal and try to enter it; try buying a slot while blocked
--]]
local devtools = {}

local Dev = {}
Dev.__index = Dev

local SELFTEST_MODES = { "rocks", "controls", "autoloot", "alcraft", "alcraft2", "alexp", "almax", "alfaulty",
    "altakeover", "albig", "short", "dmgkeys", "sidefx", "prompt", "lobbycontrols", "hoard", "assets", "timer", "modfx", "random", "looter",
    "reload", "tags", "medals", "deathwish", "dwshot", "dwgauntlet", "dwoff", "masher", "mashlong", "loose", "polish", "gallery", "continue", "snail", "armor", "keys" }

-- deps: { modDir, log, gamestate, session, challenges, menu, config, worldGame, worldRules, itemRules,
--         itemGate, loadout, blocklist, player, damageMeter, popups, popupItem, startBlockedMessage }
-- Returns nil when no flag file is present.
function devtools.new(deps)
    local function flagFile(name)
        local f = io.open(deps.modDir .. name, "rb")
        if f then f:close() return true end
        return false
    end
    local self = setmetatable({ deps = deps, flagFile = flagFile, log = deps.log }, Dev)
    self.openPending = flagFile("debug_open_menu.txt")
    self.toastPending = flagFile("debug_toast.txt")
    self.barPending = flagFile("debug_bar.txt")
    self.killPending = flagFile("debug_kill.txt")
    self.newRunPending = flagFile("debug_newrun.txt")
    self.portalPending = flagFile("debug_portal.txt")
    local selftestOn = flagFile("debug_selftest.txt")
    local damageLogOn = flagFile("debug_damage_log.txt")
    if not (selftestOn or damageLogOn or self.openPending or self.toastPending or self.barPending
        or self.killPending or self.newRunPending or self.portalPending) then
        return nil
    end
    self.ticks = { toast = 0, kill = 0, newRun = 0, portal = 0 }
    if self.portalPending then self.lockedPortal = "Arcade" end
    if selftestOn then self:armSelftest() end
    if damageLogOn then
        self.damageLog = require("game.damagelog").new { log = deps.log, gamestate = deps.gamestate,
            blocklist = deps.blocklist }
        self.damageLog:install()
        deps.log("damage log armed")
    end
    return self
end

function Dev:armSelftest()
    local d, flag = self.deps, {}
    for _, mode in ipairs(SELFTEST_MODES) do flag[mode] = self.flagFile("debug_selftest_" .. mode .. ".txt") end
    self.selfTest = require("game.selftest").new { log = d.log, gamestate = d.gamestate, session = d.session,
        itemRules = d.itemRules, worldRules = d.worldRules, worldGame = d.worldGame, loadout = d.loadout,
        items = d.itemGate,
        rocksOnly = flag.rocks, controlsOnly = flag.controls,
        autolootResearch = flag.autoloot or flag.alcraft or flag.alexp or flag.almax or flag.alfaulty or flag.altakeover,
        alCraft = flag.alcraft or flag.altakeover or flag.almax or flag.alcraft2,
        alTakeover = flag.altakeover,
        alExp = flag.alexp,
        alMax = flag.almax,
        alFaulty = flag.alfaulty,
        dmgKeys = flag.dmgkeys,
        sideFx = flag.sidefx,
        promptTest = flag.prompt,
        lobbyControls = flag.lobbycontrols,
        hoardTest = flag.hoard,
        assetsTest = flag.assets,
        timerProbe = flag.timer,
        modFx = flag.modfx,
        randomTest = flag.random,
        looterTest = flag.looter,
        masherTest = flag.masher,
        masherLong = flag.mashlong,
        looseTest = flag.loose,
        polishTest = flag.polish, galleryTest = flag.gallery, continueTest = flag["continue"], snailTest = flag.snail, armorTest = flag.armor, keysTest = flag.keys,
        player = d.player, damageMeter = d.damageMeter, menu = d.menu, challenges = d.challenges, dataDir = d.dataDir,
        reloadTest = flag.reload,
        tagsProbe = flag.tags,
        medalsProbe = flag.medals,
        deathWishTest = flag.deathwish or flag.dwshot or flag.dwgauntlet,
        dwGauntlet = flag.dwgauntlet,
        dwOff = flag.dwoff,
        dwShot = flag.dwshot,
        alBig = flag.albig,
        alMaxIsland = (flag.short or flag.albig) and 7 or nil }
    self.selfTest:install()
    d.worldGame.traceAuto = true
    d.log("self-test armed")
end

-- For game/world.lua's testLock: the portal the portal test keeps locked.
function Dev:portalLock(islandType)
    if self.lockedPortal and islandType == self.lockedPortal then return "Locked by the portal test" end
    return nil
end

-- Every tick, after the world and damage ticks. setStep(name) names the part running, for error reports.
function Dev:tick(state, mapChanging, setStep)
    local d = self.deps
    if self.damageLog then
        setStep("damage log")
        self.damageLog:tick()
    end
    if self.selfTest then
        setStep("self-test")
        self.selfTest:tick(state, os.clock())
    end
    local lobby = state.islandType == "Lobby"
    if self.openPending and lobby then
        self.openPending = false
        setStep("debug open")
        local viewmodel = require("core.viewmodel")
        if self.flagFile("debug_menu_sort.txt") then viewmodel.cycleSort(d.menu.ui, d.challenges, d.menu.records) end
        if self.flagFile("debug_menu_completed.txt") then d.menu.ui.sort = "completed" end
        if self.flagFile("debug_menu_records.txt") then viewmodel.setTab(d.menu.ui, "records") end
        if self.flagFile("debug_menu_settings.txt") then viewmodel.setTab(d.menu.ui, "settings") end
        local f = io.open(d.modDir .. "debug_switch_on.txt", "rb")
        if f then
            for id in f:read("a"):gmatch("[%w_]+") do
                d.session:setOn(id, true)
                viewmodel.selectId(d.menu.ui, d.challenges, id, d.menu.records)
            end
            f:close()
        end
        d.menu:setOpen(true)
        d.log("menu opened (debug)")
    end
    if self.portalPending and lobby and not mapChanging then
        setStep("debug portal")
        self:portalTest(state)
    end
    if self.newRunPending and lobby and not mapChanging then
        setStep("debug new run")
        self:newRunTest()
    end
    if self.killPending and lobby and not mapChanging then
        setStep("debug kill")
        self:killTest(state)
    end
    if self.barPending and lobby and not mapChanging then
        self.barPending = false
        d.damageMeter:show(777, 1000)
        d.log("damage bar shown (debug)")
    end
    if self.toastPending and lobby then self.ticks.toast = self.ticks.toast + 1 end
    if self.toastPending and self.ticks.toast >= 16 then
        self.toastPending = false
        d.popups:push(d.popupItem("Aura Rizzler", d.config.FullFlex.medal))
        d.log("popup queued (debug)")
    end
end

function Dev:portalTest(state)
    local d = self.deps
    self.ticks.portal = self.ticks.portal + 1
    local n = self.ticks.portal
    if n == 12 then
        local target
        for _, p in ipairs(FindAllOf("CrabPortal") or {}) do
            if p:IsValid() then
                local it = d.gamestate.enumName("ECrabIslandType", p.IslandType)
                d.log("portal test: lobby portal " .. p:GetFName():ToString() .. " = " .. it)
                if it == "Arcade" then target = p end
            end
        end
        local player = d.gamestate.localPlayer()
        if target and player then
            player:ServerInteract(target)
            d.log("portal test: asked to enter the Arcade portal")
        else
            d.log("portal test: no Arcade portal found")
            self.portalPending = false
        end
    elseif n == 16 then
        -- slot purchase block
        d.worldRules:block("debug", "slots", "Locked by the slot test")
        local pc = d.gamestate.localController()
        local ps = pc and pc.PlayerState
        local before = ps.NumWeaponModSlots
        ps:ServerIncrementNumInventorySlots(d.gamestate.enumValue("ECrabPickupType", "WeaponMod") or 4, 0)
        d.log(string.format("slot test: weapon mod slots %s -> %s (should not change)", tostring(before),
            tostring(ps.NumWeaponModSlots)))
        d.worldRules:remove("debug")
    elseif n == 24 then
        d.log(string.format("portal test: 3 s later state is %s / %s", state.islandType, state.matchState))
        d.log("portal test done")
        self.portalPending = false
        self.lockedPortal = nil
    end
end

function Dev:newRunTest()
    local d = self.deps
    self.ticks.newRun = self.ticks.newRun + 1
    if self.ticks.newRun == 12 then
        d.worldGame.trace = true
        d.log("newrun test: switching Teflon on")
        d.session:setOn("teflon", true)
        d.log("newrun test: start blockers = " .. tostring(d.startBlockedMessage()))
        local target
        for _, p in ipairs(FindAllOf("CrabPortal") or {}) do
            if p:IsValid() and d.gamestate.enumName("ECrabIslandType", p.IslandType) == "NewRun" then target = p end
        end
        d.log("newrun test: calling ServerInteract on " .. (target and target:GetFName():ToString() or "nothing"))
        if target then d.gamestate.localPlayer():ServerInteract(target) end
        d.log("newrun test: ServerInteract returned")
    elseif self.ticks.newRun == 40 then
        d.log("newrun test done")
        self.newRunPending = false
    end
end

function Dev:killTest(state)
    local d = self.deps
    self.ticks.kill = self.ticks.kill + 1
    if self.ticks.kill == 12 then
        d.log("kill test: killing the player in the lobby")
        d.player:kill()
    elseif self.ticks.kill == 20 then
        local pawn = d.gamestate.localPlayer()
        local hp = "?"
        pcall(function() hp = tostring(pawn.HC.HealthInfo.CurrentHealth) end)
        d.log(string.format("kill test: 2 s later dead=%s health=%s state=%s/%s", tostring(d.player:isDead()),
            hp, state.islandType, state.matchState))
        d.player:stopKill()
        self.killPending = false
        d.log("kill test done")
    end
end

return devtools
