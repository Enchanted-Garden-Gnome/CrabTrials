-- Named data files (records, saved run) in one directory, written as Lua data.
-- A file that can't be parsed is moved aside to <name>.bad.lua so it is never overwritten.
-- Saving writes <name>.new.lua first and only swaps it in once it was written completely, so a
-- crash or a full disk mid-save never leaves a cut-off file behind.
local serialize = require("core.serialize")

local Store = {}
Store.__index = Store

local store = {}

-- dir must end with "/" and already exist. log (optional) reports quarantined files.
function store.new(dir, log)
    return setmetatable({ dir = dir, log = log or function() end, blocked = {} }, Store)
end

local function exists(path)
    local f = io.open(path, "rb")
    if f then f:close() return true end
    return false
end

function Store:path(name)
    return self.dir .. name .. ".lua"
end

local function readAll(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local text = f:read("a")
    f:close()
    return text
end

function Store:newPath(name)
    return self.dir .. name .. ".new.lua"
end

function Store:load(name)
    local path = self:path(name)
    -- A save that stopped between removing the old file and renaming the new one: the new one is complete.
    if not exists(path) and exists(self:newPath(name)) then
        if os.rename(self:newPath(name), path) then
            self.log(string.format("%s.lua: finished an interrupted save", name))
        end
    end
    local text = readAll(path)
    if text == nil then return nil end
    local data = serialize.parse(text)
    if data then return data end
    -- Keep every quarantined copy: records.bad.lua, then records.bad.2.lua, ...
    local bad = self.dir .. name .. ".bad.lua"
    local n = 1
    while exists(bad) do
        n = n + 1
        bad = string.format("%s%s.bad.%d.lua", self.dir, name, n)
    end
    local moved, err = os.rename(path, bad)
    if moved then
        self.log(string.format("%s.lua was unreadable - moved it to %s and started fresh", name, bad))
    else
        -- Never write over a file we couldn't read or move.
        self.blocked[name] = true
        self.log(string.format("%s.lua is unreadable and couldn't be moved (%s) - it won't be saved this session",
            name, tostring(err)))
    end
    return nil
end

function Store:save(name, tbl)
    if self.blocked[name] then return false, "blocked" end
    local ok, text = pcall(serialize.dump, tbl)
    if not ok then return false, text end
    local path, newPath = self:path(name), self:newPath(name)
    local f, err = io.open(newPath, "wb")
    if not f then return false, err end
    local wrote, werr = f:write(text)
    local closed, cerr = f:close()
    if not wrote or not closed then
        os.remove(newPath)
        return false, tostring(werr or cerr)
    end
    -- os.rename won't replace an existing file on Windows, so the old one goes first.
    os.remove(path)
    local moved, merr = os.rename(newPath, path)
    if not moved then return false, tostring(merr) end
    return true
end

function Store:delete(name)
    os.remove(self:path(name))
    os.remove(self:newPath(name))
end

return store
