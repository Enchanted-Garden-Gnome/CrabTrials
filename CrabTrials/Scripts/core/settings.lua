-- The settings you can change on the menu's Settings tab. config.lua holds the defaults; what you
-- change in the menu is saved (only what differs from config.lua) and applied over it at startup.
local settings = {}

local function fKeys()
    local keys = {}
    for i = 1, 12 do keys[i] = "F" .. i end
    return keys
end

-- path: where the value lives in config.lua. choices: what cycling steps through.
settings.OPTIONS = {
    { key = "menuKey", label = "Menu key", path = { "Hotkey" }, choices = fKeys() },
    { key = "unstuckKey", label = "Grounded's unstuck key", path = { "Grounded", "UnstuckKey" },
        choices = { "J", "K", "H", "U", "Y", "N", "B", "V", "Z" } },
    { key = "logState", label = "Detailed log (for bug reports)", path = { "LogState" }, choices = { false, true } },
}

local function get(config, path)
    local t = config
    for i = 1, #path - 1 do t = t[path[i]] or {} end
    return t[path[#path]]
end

local function set(config, path, value)
    local t = config
    for i = 1, #path - 1 do
        t[path[i]] = t[path[i]] or {}
        t = t[path[i]]
    end
    t[path[#path]] = value
end

local function indexOf(list, value)
    for i, v in ipairs(list) do if v == value then return i end end
    return nil
end

local function show(value)
    if value == true then return "On" end
    if value == false then return "Off" end
    return tostring(value)
end

local Settings = {}
Settings.__index = Settings

-- config: the config table (changed in place). saved: what an earlier session saved, or nil.
function settings.new(config, saved)
    local self = setmetatable({ config = config, defaults = {}, choiceLists = {} }, Settings)
    for _, opt in ipairs(settings.OPTIONS) do
        local default = get(config, opt.path)
        self.defaults[opt.key] = default
        -- a config.lua value that isn't on the list stays available as the first choice
        local list = { table.unpack(opt.choices) }
        if default ~= nil and not indexOf(list, default) then table.insert(list, 1, default) end
        self.choiceLists[opt.key] = list
        local value = type(saved) == "table" and saved[opt.key] or nil
        if value ~= nil and indexOf(opt.choices, value) then set(config, opt.path, value) end
    end
    return self
end

-- { { key, label, value }, ... } in the menu's order.
function Settings:rows()
    local rows = {}
    for i, opt in ipairs(settings.OPTIONS) do
        rows[i] = { key = opt.key, label = opt.label, value = show(get(self.config, opt.path)) }
    end
    return rows
end

-- The value of setting i moves delta steps through its choices (wrapping around).
function Settings:cycle(i, delta)
    local opt = settings.OPTIONS[i]
    if not opt then return end
    local list = self.choiceLists[opt.key]
    local at = indexOf(list, get(self.config, opt.path)) or 1
    set(self.config, opt.path, list[(at - 1 + delta) % #list + 1])
end

-- Every value a setting can take (for registering each key bind once at startup).
function Settings:choices(key)
    return { table.unpack(self.choiceLists[key] or {}) }
end

-- What to save: only the settings that differ from config.lua.
function Settings:data()
    local out = {}
    for _, opt in ipairs(settings.OPTIONS) do
        local value = get(self.config, opt.path)
        if value ~= self.defaults[opt.key] then out[opt.key] = value end
    end
    return out
end

return settings
