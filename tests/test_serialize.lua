local t = require("lib.t")
local serialize = require("core.serialize")

t.test("round trip nested", function()
    local v = { b = { Gold = true, Bronze = true }, a = 1, list = { "x", "y" }, flag = false }
    t.eq(serialize.parse(serialize.dump(v)), v)
end)

t.test("deterministic order", function()
    t.eq(serialize.dump({ b = 1, a = 2 }), serialize.dump({ a = 2, b = 1 }))
end)

t.test("parse rejects code", function()
    local v, err = serialize.parse("os.exit()")
    t.eq(v, nil)
    t.ok(err)
end)

t.test("parse rejects non-table", function()
    t.eq((serialize.parse("return 5")), nil)
end)

t.test("parse rejects syntax errors", function()
    local v, err = serialize.parse("return {")
    t.eq(v, nil)
    t.ok(err)
end)

t.test("strings with quotes and newlines survive", function()
    local v = { s = 'a "q"\nb' }
    t.eq(serialize.parse(serialize.dump(v)), v)
end)

t.test("dump refuses functions", function()
    t.ok(not pcall(serialize.dump, { f = function() end }))
end)

return t.run()
