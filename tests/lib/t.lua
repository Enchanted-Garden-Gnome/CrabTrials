-- Tiny test helpers: t.test(name, fn), t.eq(actual, expected), t.ok(value), t.run().
local t = {}
local cases = {}

local function show(v, depth)
    depth = depth or 0
    if type(v) == "string" then return string.format("%q", v) end
    if type(v) ~= "table" then return tostring(v) end
    if depth > 3 then return "{...}" end
    local keys = {}
    for k in pairs(v) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    local parts = {}
    for _, k in ipairs(keys) do parts[#parts + 1] = tostring(k) .. "=" .. show(v[k], depth + 1) end
    return "{" .. table.concat(parts, ", ") .. "}"
end
t.show = show

local function deepEqual(a, b)
    if type(a) ~= type(b) then return false end
    if type(a) ~= "table" then return a == b end
    for k, v in pairs(a) do
        if not deepEqual(v, b[k]) then return false end
    end
    for k in pairs(b) do
        if a[k] == nil then return false end
    end
    return true
end

function t.test(name, fn) cases[#cases + 1] = { name = name, fn = fn } end

function t.eq(actual, expected, msg)
    if not deepEqual(actual, expected) then
        error((msg and (msg .. ": ") or "") .. "expected " .. show(expected) .. ", got " .. show(actual), 2)
    end
end

function t.ok(value, msg)
    if not value then error(msg or "expected a truthy value", 2) end
end

-- Runs every registered case; prints PASS/FAIL lines; returns the number of failures.
function t.run()
    local failures = 0
    for _, case in ipairs(cases) do
        local okRun, err = pcall(case.fn)
        if okRun then
            print("PASS " .. case.name)
        else
            failures = failures + 1
            print("FAIL " .. case.name .. ": " .. tostring(err))
        end
    end
    cases = {}
    return failures
end

return t
