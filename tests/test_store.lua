local t = require("lib.t")
local store = require("core.store")

local base = (os.getenv("TEMP") or "."):gsub("\\", "/")
local dir = string.format("%s/crabtrials_test_%d_%d/", base, os.time(), math.random(1, 1e9))
os.execute('mkdir "' .. dir:gsub("/", "\\") .. '"')

local function readFile(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local s = f:read("a")
    f:close()
    return s
end

local function writeFile(path, text)
    local f = assert(io.open(path, "wb"))
    f:write(text)
    f:close()
end

t.test("save then load round trips", function()
    local s = store.new(dir)
    t.ok(s:save("records", { a = { Gold = true } }))
    t.eq(s:load("records"), { a = { Gold = true } })
end)

t.test("missing file loads as nil", function()
    t.eq(store.new(dir):load("missing"), nil)
end)

t.test("delete removes the file", function()
    local s = store.new(dir)
    s:save("gone", { x = 1 })
    s:delete("gone")
    t.eq(s:load("gone"), nil)
    t.eq(readFile(dir .. "gone.lua"), nil)
end)

t.test("corrupt file is quarantined, not overwritten", function()
    local s = store.new(dir)
    writeFile(dir .. "broken.lua", "return {")
    t.eq(s:load("broken"), nil)
    t.eq(readFile(dir .. "broken.bad.lua"), "return {")
    t.eq(readFile(dir .. "broken.lua"), nil)
end)

t.test("a second corrupt file keeps the older quarantine", function()
    local logs = {}
    local s = store.new(dir, function(m) logs[#logs + 1] = m end)
    writeFile(dir .. "twice.bad.lua", "old")
    writeFile(dir .. "twice.lua", "nonsense(")
    t.eq(s:load("twice"), nil)
    t.eq(readFile(dir .. "twice.bad.lua"), "old")
    t.eq(readFile(dir .. "twice.lua"), nil)
    t.eq(#logs, 1)
    t.ok(logs[1]:find("twice", 1, true))
end)

t.test("if the corrupt file can't be moved, it is never overwritten", function()
    local logs = {}
    local s = store.new(dir, function(m) logs[#logs + 1] = m end)
    writeFile(dir .. "stuck.lua", "return {")
    local realRename = os.rename
    os.rename = function() return nil, "denied" end
    local loaded = s:load("stuck")
    os.rename = realRename
    t.eq(loaded, nil)
    t.eq(s:save("stuck", { a = 1 }), false)
    t.eq(readFile(dir .. "stuck.lua"), "return {")
    t.ok(#logs >= 1)
end)

t.test("saving over an existing file replaces it and leaves no temp file", function()
    local s = store.new(dir)
    t.ok(s:save("twice", { n = 1 }))
    t.ok(s:save("twice", { n = 2 }))
    t.eq(s:load("twice"), { n = 2 })
    t.eq(readFile(dir .. "twice.new.lua"), nil)
end)

t.test("a save that fails mid-write keeps the old file and cleans up", function()
    local s = store.new(dir)
    t.ok(s:save("full", { n = 1 }))
    local realOpen = io.open
    io.open = function(path, mode)
        if mode == "wb" then
            return { write = function() return nil, "disk full" end, close = function() return true end }
        end
        return realOpen(path, mode)
    end
    local ok, err = s:save("full", { n = 2 })
    io.open = realOpen
    t.eq(ok, false)
    t.eq(err, "disk full")
    t.eq(s:load("full"), { n = 1 })
end)

t.test("a save interrupted between removing and renaming is finished on load", function()
    local logs = {}
    local s = store.new(dir, function(m) logs[#logs + 1] = m end)
    writeFile(dir .. "half.new.lua", "return { n = 3 }")
    t.eq(s:load("half"), { n = 3 })
    t.eq(readFile(dir .. "half.new.lua"), nil)
    t.ok(readFile(dir .. "half.lua") ~= nil)
    t.ok(logs[1] and logs[1]:find("interrupted", 1, true), logs[1])
end)

t.test("a leftover temp file next to a good file is ignored", function()
    local s = store.new(dir)
    t.ok(s:save("both", { n = 1 }))
    writeFile(dir .. "both.new.lua", "return {")   -- a save that died mid-write
    t.eq(s:load("both"), { n = 1 })
    t.ok(s:save("both", { n = 2 }))
    t.eq(s:load("both"), { n = 2 })
end)

local failures = t.run()
os.execute('del /q "' .. dir:gsub("/", "\\") .. '*.lua" 2>nul')
os.execute('rmdir "' .. dir:gsub("/", "\\") .. '"')
return failures
