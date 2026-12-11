--[[
    Movement layouts for the Rebind / Backasswards challenges. Pure logic, no game access.

    A layout says what each of your movement keys does now, keyed by what it did before:
      { forward = "back", back = "forward", left = "right", right = "left" }   -- inverted
    i.e. "your forward key (W) now walks back". Keys stay where they are on the keyboard;
    only what they do changes. Every layout is a permutation of the four directions.

    The game's movement is two axis mappings (InputSettings.AxisMappings):
      MoveForward: W scale 1, S scale -1, Gamepad_LeftY scale 1
      MoveRight:   A scale -1, D scale 1, Gamepad_LeftX scale 1
    axisPlan turns a layout into new (AxisName, Scale) values for those entries.

    Buttons (keyboard keys, d-pad) follow the layout exactly. A stick is one analog axis for
    two directions, so it can only follow layouts that keep opposite directions paired
    (inversions and axis swaps - see stickPlan); otherwise it is left alone.
--]]
local rebind = {}

rebind.DIRECTIONS = { "forward", "back", "left", "right" }

-- direction -> { axis name, sign }
rebind.AXIS = {
    forward = { "MoveForward", 1 },
    back = { "MoveForward", -1 },
    right = { "MoveRight", 1 },
    left = { "MoveRight", -1 },
}

local MOVE_AXES = { MoveForward = true, MoveRight = true }

-- Order keys are listed in messages: W A S D.
local DESCRIBE_ORDER = { "forward", "left", "back", "right" }

function rebind.identity()
    return { forward = "forward", back = "back", left = "left", right = "right" }
end

function rebind.inverted()
    return { forward = "back", back = "forward", left = "right", right = "left" }
end

function rebind.isIdentity(layout)
    for _, d in ipairs(rebind.DIRECTIONS) do
        if layout[d] ~= d then return false end
    end
    return true
end

-- Apply a, then b: the key that a sends to direction x ends up doing b[x].
function rebind.compose(a, b)
    local out = {}
    for _, d in ipairs(rebind.DIRECTIONS) do out[d] = b[a[d]] end
    return out
end

-- All 24 permutations except the identity, in a fixed order.
local SHUFFLES = {}
do
    local dirs = rebind.DIRECTIONS
    local function permute(prefix, used)
        if #prefix == #dirs then
            local layout = {}
            for i, d in ipairs(dirs) do layout[d] = prefix[i] end
            if not rebind.isIdentity(layout) then SHUFFLES[#SHUFFLES + 1] = layout end
            return
        end
        for _, d in ipairs(dirs) do
            if not used[d] then
                used[d] = true
                prefix[#prefix + 1] = d
                permute(prefix, used)
                prefix[#prefix] = nil
                used[d] = nil
            end
        end
    end
    permute({}, {})
end

local function copy(layout)
    local out = {}
    for k, v in pairs(layout) do out[k] = v end
    return out
end

local function same(a, b)
    if not a or not b then return false end
    for _, d in ipairs(rebind.DIRECTIONS) do
        if a[d] ~= b[d] then return false end
    end
    return true
end

-- A random layout, never the identity (a "shuffle" that changes nothing would look broken)
-- and never `avoid` (optional: the previous layout, so a reshuffle always changes something).
-- rng(n) must return an integer 1..n, like math.random(n).
function rebind.shuffle(rng, avoid)
    local candidates = {}
    for _, layout in ipairs(SHUFFLES) do
        if not same(layout, avoid) then candidates[#candidates + 1] = layout end
    end
    local ok, i = pcall(rng, #candidates)
    if not ok or math.type(i) ~= "integer" or i < 1 or i > #candidates then i = 1 end
    return copy(candidates[i])
end

-- The direction a (axis, scale) mapping moves you, or nil.
function rebind.directionOf(axis, scale)
    if not MOVE_AXES[axis] or type(scale) ~= "number" or scale == 0 then return nil end
    if axis == "MoveForward" then return scale > 0 and "forward" or "back" end
    return scale > 0 and "right" or "left"
end

-- Sticks, triggers and mouse axes: one key covering both directions of an axis.
function rebind.isAnalog(keyName)
    if type(keyName) ~= "string" then return false end
    return keyName:match("^Gamepad_Left[XY]$") ~= nil
        or keyName:match("^Gamepad_Right[XY]$") ~= nil
        or keyName:match("^Mouse[XY]$") ~= nil
        or keyName:find("Thumbstick", 1, true) ~= nil
        or keyName:find("TriggerAxis", 1, true) ~= nil
end

-- entries: { { axis, key, scale }, ... } -> { forward = "W", back = "S", ... } (first button per direction)
function rebind.movementKeys(entries)
    local keys = {}
    for _, e in ipairs(entries) do
        local d = rebind.directionOf(e.axis, e.scale)
        if d and not keys[d] and not rebind.isAnalog(e.key) then keys[d] = e.key end
    end
    return keys
end

-- "W = back, A = right, S = forward, D = left". blocked: set of directions that do nothing.
function rebind.describe(layout, keys, blocked)
    keys, blocked = keys or {}, blocked or {}
    local parts = {}
    for _, d in ipairs(DESCRIBE_ORDER) do
        local does = layout[d] or d
        if blocked[does] then does = "nothing" end
        parts[#parts + 1] = (keys[d] or (d .. " key")) .. " = " .. does
    end
    return table.concat(parts, ", ")
end

-- How each stick axis has to change to follow the layout, or nil if a stick can't
-- (e.g. forward -> left but back -> forward: one stick axis can't split like that).
function rebind.stickPlan(layout)
    local plan = {}
    for axis, pair in pairs({ MoveForward = { "forward", "back" }, MoveRight = { "right", "left" } }) do
        local pos, neg = rebind.AXIS[layout[pair[1]]], rebind.AXIS[layout[pair[2]]]
        if not pos or not neg or pos[1] ~= neg[1] or pos[2] ~= -neg[2] then return nil end
        plan[axis] = { axis = pos[1], sign = pos[2] }
    end
    return plan
end

--[[
    entries:  the original mappings, { { axis, key, scale }, ... } in InputSettings order
    movement: { layout = <layout or nil>, blocked = { forward = true, ... }, stick = bool }
    Returns the entries that must change: { { index, axis, scale }, ... }.
    A button whose new direction is blocked keeps its axis with scale 0.
--]]
function rebind.axisPlan(entries, movement)
    local layout = movement.layout or rebind.identity()
    local blocked = movement.blocked or {}
    local stick = movement.stick and rebind.stickPlan(layout) or nil
    local plan = {}
    for i, e in ipairs(entries) do
        local axis, scale = e.axis, e.scale
        if MOVE_AXES[e.axis] and type(e.scale) == "number" then
            if rebind.isAnalog(e.key) then
                if stick then
                    local p = stick[e.axis]
                    axis, scale = p.axis, e.scale * p.sign
                end
            else
                local d = rebind.directionOf(e.axis, e.scale)
                if d then
                    local to = layout[d] or d
                    if blocked[to] then
                        scale = 0.0
                    else
                        axis, scale = rebind.AXIS[to][1], math.abs(e.scale) * rebind.AXIS[to][2]
                    end
                end
            end
        end
        if axis ~= e.axis or scale ~= e.scale then
            plan[#plan + 1] = { index = i, axis = axis, scale = scale }
        end
    end
    return plan
end

return rebind
