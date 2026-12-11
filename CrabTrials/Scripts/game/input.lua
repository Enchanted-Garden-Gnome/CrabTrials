--[[
    Turns game input actions (InputSettings action mappings, e.g. "Interact" = E,
    "Salvage" = X) off and back on, in memory only. The mod never calls SaveKeyMappings,
    so your real key bindings are never written; a crash or restart resets everything.

    Also changes axis mappings (MoveForward / MoveRight: which axis each key drives and with
    what Scale) from a plan made by core/rebind.lua. Only AxisName and Scale are written,
    never the key; restoreAxes / restoreAll put every changed entry back.
--]]
local Input = {}
Input.__index = Input

local input = {}

local NONE = "None"

-- opts: { log }
function input.new(opts)
    return setmetatable({ log = opts.log, disabled = {}, original = {}, axisOriginal = nil }, Input)
end

local function settings()
    local s = StaticFindObject("/Script/Engine.Default__InputSettings")
    if s and s:IsValid() then return s end
    return nil
end

-- Calls fn(entry) for every mapping of this action name.
local function eachMapping(actionName, fn)
    local s = settings()
    if not s then return end
    s.ActionMappings:ForEach(function(_, elem)
        local m = elem:get()
        if m.ActionName:ToString() == actionName then fn(m) end
    end)
end

-- Key names bound to an action right now (e.g. { "E", "Gamepad_FaceButton_Top" }).
function Input:keysOf(actionName)
    if self.original[actionName] then return self.original[actionName] end
    local keys = {}
    pcall(eachMapping, actionName, function(m)
        local name = m.Key.KeyName:ToString()
        if name ~= NONE then keys[#keys + 1] = name end
    end)
    return keys
end

-- Game actions bound to this key name (e.g. "SpaceBar" -> { "Jump" }).
function Input:actionsOnKey(keyName)
    local found = {}
    local s = settings()
    if not s then return found end
    s.ActionMappings:ForEach(function(_, elem)
        local m = elem:get()
        if m.Key.KeyName:ToString() == keyName then found[#found + 1] = m.ActionName:ToString() end
    end)
    return found
end

local function rebuild()
    local s = settings()
    if s then s:ForceRebuildKeymaps() end
end

function Input:setEnabled(actionName, enabled)
    if enabled == not self.disabled[actionName] then return end -- already in that state
    if not enabled then
        local keys = {}
        eachMapping(actionName, function(m)
            keys[#keys + 1] = m.Key.KeyName:ToString()
            m.Key.KeyName = FName(NONE)
        end)
        self.original[actionName] = keys
        self.disabled[actionName] = true
    else
        local keys = self.original[actionName] or {}
        local i = 0
        eachMapping(actionName, function(m)
            i = i + 1
            if keys[i] then m.Key.KeyName = FName(keys[i]) end
        end)
        self.original[actionName] = nil
        self.disabled[actionName] = nil
    end
    rebuild()
end

function Input:isEnabled(actionName)
    return not self.disabled[actionName]
end

------------------------------------------------------------------------
-- Axis mappings
------------------------------------------------------------------------

-- Calls fn(i, entry) for every axis mapping, i counting from 1 in array order.
local function eachAxis(fn)
    local s = settings()
    if not s then return end
    local i = 0
    s.AxisMappings:ForEach(function(_, elem)
        i = i + 1
        fn(i, elem:get())
    end)
end

local function readAxes()
    local entries = {}
    eachAxis(function(i, m)
        entries[i] = { axis = m.AxisName:ToString(), key = m.Key.KeyName:ToString(), scale = m.Scale }
    end)
    return entries
end

local function copyEntries(list)
    local out = {}
    for i, e in ipairs(list) do out[i] = { axis = e.axis, key = e.key, scale = e.scale } end
    return out
end

local function fmt(axis, scale)
    return string.format("%s %.1f", axis, scale)
end

-- The axis mappings as the player set them: { { axis, key, scale }, ... }. While a plan
-- is applied this is still the original bindings, so plans are always made from those.
function Input:axisEntries()
    if self.axisOriginal then return copyEntries(self.axisOriginal) end
    return readAxes()
end

function Input:axesChanged()
    return self.axisOriginal ~= nil
end

-- Writes every entry to `wanted[i]` (or its original), skipping entries whose key isn't the
-- one we recorded (the list changed under us). Returns nothing; logs each change.
function Input:writeAxes(wanted)
    local original = self.axisOriginal
    eachAxis(function(i, m)
        local orig = original[i]
        if not orig then return end
        local key = m.Key.KeyName:ToString()
        if key ~= orig.key then
            self.log(string.format("not restoring axis entry %d: key is %s now, was %s", i, key, orig.key))
            return
        end
        local want = wanted[i] or orig
        local axis, scale = m.AxisName:ToString(), m.Scale
        if axis ~= want.axis or scale ~= want.scale then
            if axis ~= want.axis then m.AxisName = FName(want.axis) end
            if scale ~= want.scale then m.Scale = want.scale end
            self.log(string.format("axis %s: %s -> %s", key, fmt(axis, scale), fmt(want.axis, want.scale)))
        end
    end)
end

-- plan: { { index, axis, scale }, ... } from core/rebind.axisPlan(self:axisEntries(), ...).
-- Replaces any earlier plan; an empty plan just restores.
function Input:applyAxes(plan)
    if #plan == 0 then return self:restoreAxes() end
    if not self.axisOriginal then self.axisOriginal = readAxes() end
    local wanted = {}
    for _, change in ipairs(plan) do wanted[change.index] = { axis = change.axis, scale = change.scale } end
    self:writeAxes(wanted)
    rebuild()
end

function Input:restoreAxes()
    if not self.axisOriginal then return end
    local ok, err = pcall(self.writeAxes, self, {})
    self.axisOriginal = nil
    if not ok then self.log("couldn't restore movement keys: " .. tostring(err)) end
    rebuild()
end

-- Put every action and axis back (run end, menus, errors).
function Input:restoreAll()
    for actionName in pairs(self.disabled) do
        local ok, err = pcall(self.setEnabled, self, actionName, true)
        if not ok then self.log("couldn't restore key " .. actionName .. ": " .. tostring(err)) end
    end
    local ok, err = pcall(self.restoreAxes, self)
    if not ok then self.log("couldn't restore movement keys: " .. tostring(err)) end
end

return input
