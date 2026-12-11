-- Turns plain data tables into Lua source text and back, for the mod's data files.
-- Only strings, numbers, booleans and nested tables are allowed. Parsing runs with an
-- empty environment, so a data file can't call anything.
local serialize = {}

local function sortedKeys(tbl)
    local keys = {}
    for k in pairs(tbl) do
        local kt = type(k)
        if kt ~= "string" and kt ~= "number" then error("unsupported key type: " .. kt) end
        keys[#keys + 1] = k
    end
    table.sort(keys, function(a, b)
        local ta, tb = type(a), type(b)
        if ta ~= tb then return ta == "number" end
        return a < b
    end)
    return keys
end

local function literal(value, indent)
    local vt = type(value)
    if vt == "string" then return string.format("%q", value) end
    if vt == "number" then
        if math.type(value) == "integer" then return tostring(value) end
        return string.format("%.17g", value)
    end
    if vt == "boolean" then return tostring(value) end
    if vt ~= "table" then error("unsupported value type: " .. vt) end

    local keys = sortedKeys(value)
    if #keys == 0 then return "{}" end
    local inner = indent .. "    "
    local lines = {}
    for _, k in ipairs(keys) do
        local keyText
        if type(k) == "number" then
            keyText = "[" .. literal(k, inner) .. "]"
        else
            keyText = "[" .. string.format("%q", k) .. "]"
        end
        lines[#lines + 1] = inner .. keyText .. " = " .. literal(value[k], inner) .. ","
    end
    return "{\n" .. table.concat(lines, "\n") .. "\n" .. indent .. "}"
end

function serialize.dump(value)
    if type(value) ~= "table" then error("serialize.dump expects a table") end
    return "return " .. literal(value, "") .. "\n"
end

function serialize.parse(text)
    if type(text) ~= "string" then return nil, "not a string" end
    local chunk, err = load(text, "data", "t", {})
    if not chunk then return nil, err end
    local ok, result = pcall(chunk)
    if not ok then return nil, tostring(result) end
    if type(result) ~= "table" then return nil, "data file did not return a table" end
    return result
end

return serialize
