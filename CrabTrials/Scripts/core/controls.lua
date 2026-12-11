--[[
    What the control challenges want done to your keys, collected per owner (challenge id).
    Pure logic: game/controls.lua reads wanted() every tick and makes the key bindings match.

    Challenges use it as ctx.services.controls:
      blockAction(owner, "Reload")                 -- that input action does nothing
      setMovement(owner, { layout = <core/rebind layout>, blocked = { forward = true },
                           stick = true })         -- stick: the gamepad stick may follow too
      setUnstuck(owner, { action = "Jump", uses = 3, seconds = 3, label = "Grounded" })
      resetUnstuck(owner)                          -- uses back to full (new island)
      release(owner)                               -- drop everything this owner asked for
    Several movement claims compose in claim order; blocked directions are applied last,
    so "can't walk forward" holds whichever key ends up going forward.
--]]
local rebind = require("core.rebind")

local Controls = {}
Controls.__index = Controls

local controls = {}

local DEFAULT_KEYS = { forward = "W", back = "S", left = "A", right = "D" }

-- opts: { clock = fn() -> seconds }
function controls.new(opts)
    return setmetatable({
        clock = (opts and opts.clock) or os.clock,
        blocks = {},        -- [owner] = { [action] = true }
        moves = {},         -- ordered { { owner, spec } }
        unstucks = {},      -- ordered { { owner, action, uses, seconds, label, used, untilTime } }
        keys = {},
    }, Controls)
end

function Controls:blockAction(owner, action)
    self.blocks[owner] = self.blocks[owner] or {}
    self.blocks[owner][action] = true
end

function Controls:setMovement(owner, spec)
    for _, m in ipairs(self.moves) do
        if m.owner == owner then m.spec = spec return end
    end
    self.moves[#self.moves + 1] = { owner = owner, spec = spec }
end

function Controls:setUnstuck(owner, spec)
    self:clearUnstuck(owner)
    self.unstucks[#self.unstucks + 1] = { owner = owner, action = spec.action, uses = spec.uses,
        seconds = spec.seconds, label = spec.label, used = 0, untilTime = nil }
end

function Controls:clearUnstuck(owner)
    for i = #self.unstucks, 1, -1 do
        if self.unstucks[i].owner == owner then table.remove(self.unstucks, i) end
    end
end

function Controls:resetUnstuck(owner)
    for _, u in ipairs(self.unstucks) do
        if u.owner == owner then u.used = 0 end
    end
end

function Controls:release(owner)
    self.blocks[owner] = nil
    for i = #self.moves, 1, -1 do
        if self.moves[i].owner == owner then table.remove(self.moves, i) end
    end
    self:clearUnstuck(owner)
end

function Controls:isEmpty()
    return next(self.blocks) == nil and #self.moves == 0 and #self.unstucks == 0
end

--[[
    The unstuck key was pressed. Returns nil when no challenge offers one, else
      { status = "granted", left, seconds, label, action }   -- action works again for seconds
      { status = "active" }                                  -- already on; no use spent
      { status = "out", uses, label, action }                -- none left this island
--]]
function Controls:pressUnstuck()
    local u = self.unstucks[1]
    if not u then return nil end
    local now = self.clock()
    if u.untilTime and now < u.untilTime then return { status = "active" } end
    if u.used >= u.uses then
        return { status = "out", uses = u.uses, label = u.label, action = u.action }
    end
    u.used = u.used + 1
    u.untilTime = now + u.seconds
    return { status = "granted", left = u.uses - u.used, seconds = u.seconds, label = u.label, action = u.action }
end

function controls.unstuckMessage(result)
    if not result then return nil end
    if result.status == "granted" then
        return string.format("%s: %s on for %ss (%d left this island)", result.label, result.action,
            tostring(result.seconds), result.left)
    elseif result.status == "out" then
        return result.label .. ": no unstucks left this island"
    end
    return nil
end

-- { actions = { [action] = true }, movement = { layout, blocked, stick } or nil }
function Controls:wanted()
    local now = self.clock()
    local lifted = {}
    for _, u in ipairs(self.unstucks) do
        if u.untilTime and now < u.untilTime then lifted[u.action] = true end
    end
    local actions = {}
    for _, set in pairs(self.blocks) do
        for action in pairs(set) do
            if not lifted[action] then actions[action] = true end
        end
    end
    local movement = nil
    if #self.moves > 0 then
        local layout, blocked, stick = rebind.identity(), {}, true
        for _, m in ipairs(self.moves) do
            if m.spec.layout then layout = rebind.compose(layout, m.spec.layout) end
            for d in pairs(m.spec.blocked or {}) do blocked[d] = true end
            if m.spec.stick ~= true then stick = false end
        end
        if not (rebind.isIdentity(layout) and next(blocked) == nil) then
            movement = { layout = layout, blocked = blocked, stick = stick }
        end
    end
    return { actions = actions, movement = movement }
end

-- Movement key names for messages ("W", "A", ...), learned from the game's bindings.
function Controls:keyNames()
    local out = {}
    for d, k in pairs(DEFAULT_KEYS) do out[d] = self.keys[d] or k end
    return out
end

function Controls:setKeyNames(keys)
    for d, k in pairs(keys or {}) do self.keys[d] = k end
end

controls.EMPTY = { actions = {}, movement = nil }

function controls.hasEffect(state)
    return state ~= nil and (next(state.actions) ~= nil or state.movement ~= nil)
end

-- What should actually be applied: nothing while a game menu is open, so the game's
-- settings screen only ever sees (and could only ever save) your real bindings.
function controls.effective(wanted, menuOpen)
    if menuOpen then return { actions = {}, movement = nil } end
    return wanted
end

local function movementKey(m)
    if not m then return "" end
    local parts = {}
    for _, d in ipairs(rebind.DIRECTIONS) do parts[#parts + 1] = d .. ">" .. tostring(m.layout[d]) end
    local blocked = {}
    for d in pairs(m.blocked or {}) do blocked[#blocked + 1] = d end
    table.sort(blocked)
    return table.concat(parts, ",") .. "|" .. table.concat(blocked, ",") .. "|" .. tostring(m.stick == true)
end

local function sortedMissing(from, notIn)
    local out = {}
    for k in pairs(from) do
        if not notIn[k] then out[#out + 1] = k end
    end
    table.sort(out)
    return out
end

-- Changes needed to go from prev to next:
-- { disable = { actions }, enable = { actions }, movement = nil | "apply" | "restore" }
function controls.diff(prev, nextState)
    prev = prev or controls.EMPTY
    local movement = nil
    if movementKey(prev.movement) ~= movementKey(nextState.movement) then
        movement = nextState.movement and "apply" or "restore"
    end
    return {
        disable = sortedMissing(nextState.actions, prev.actions),
        enable = sortedMissing(prev.actions, nextState.actions),
        movement = movement,
    }
end

return controls
