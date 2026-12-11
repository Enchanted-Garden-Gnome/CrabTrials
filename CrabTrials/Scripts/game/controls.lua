--[[
    Makes the game's key bindings match what the control challenges want (core/controls.lua).
    Called from the game tick (and right after the unstuck key). Changes are in memory only.

    While a game menu is open (pause, settings, ...) the real bindings are put back, so the
    game's settings screen can never show or save the challenge bindings. They come back
    when the menu closes, re-read from the bindings as they are then.
--]]
local controlsMod = require("core.controls")
local rebind = require("core.rebind")

local Game = {}
Game.__index = Game

local game = {}

-- opts: { input (game/input), controls (core/controls), gamestate, log, unstuckKey (optional) }
function game.new(opts)
    return setmetatable({
        input = opts.input,
        controls = opts.controls,
        gamestate = opts.gamestate,
        log = opts.log,
        unstuckKey = opts.unstuckKey,
        applied = controlsMod.EMPTY,
        menuOpen = false,
        keysLearned = false,
    }, Game)
end

function Game:learnKeys()
    local ok, entries = pcall(self.input.axisEntries, self.input)
    if not ok or type(entries) ~= "table" then return end
    local keys = rebind.movementKeys(entries)
    self.controls:setKeyNames(keys)
    if next(keys) == nil then self.log("no movement keys found in the axis mappings (MoveForward/MoveRight)") end
end

function Game:try(what, fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then self.log("couldn't " .. what .. ": " .. tostring(err)) end
    return ok
end

function Game:tick()
    if not self.keysLearned then
        self.keysLearned = true
        self:learnKeys()
        if self.unstuckKey then
            local ok, actions = pcall(self.input.actionsOnKey, self.input, self.unstuckKey)
            for _, action in ipairs(ok and actions or {}) do
                self.log(string.format("WARNING: unstuck key %s is also the game's %s key - pick another in config.lua",
                    self.unstuckKey, action))
            end
        end
    end
    local wanted = self.controls:wanted()
    local menuOpen = false
    if controlsMod.hasEffect(wanted) or controlsMod.hasEffect(self.applied) then
        local ok, open = pcall(self.gamestate.menuOpen)
        menuOpen = ok and open == true
    end
    if menuOpen ~= self.menuOpen then
        self.menuOpen = menuOpen
        self.log(menuOpen and "menu open - real key bindings back while it's open"
            or "menu closed - challenge controls on again")
        if not menuOpen then self:learnKeys() end
    end
    local effective = controlsMod.effective(wanted, menuOpen)
    local d = controlsMod.diff(self.applied, effective)
    for _, action in ipairs(d.disable) do
        if self:try("switch " .. action .. " off", self.input.setEnabled, self.input, action, false) then
            self.log("key off: " .. action)
        end
    end
    for _, action in ipairs(d.enable) do
        if self:try("switch " .. action .. " on", self.input.setEnabled, self.input, action, true) then
            self.log("key on: " .. action)
        end
    end
    if d.movement == "apply" then
        local m = effective.movement
        self:try("change movement keys", function()
            self.input:applyAxes(rebind.axisPlan(self.input:axisEntries(), m))
            self.log("movement: " .. rebind.describe(m.layout, self.controls:keyNames(), m.blocked)
                .. (m.stick and " (stick follows)" or ""))
        end)
    elseif d.movement == "restore" then
        if self:try("restore movement keys", self.input.restoreAxes, self.input) then
            self.log("movement keys back to normal")
        end
    end
    self.applied = effective
end

return game
