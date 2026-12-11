local t = require("lib.t")
local rebind = require("core.rebind")

-- The live game's movement axis mappings (Dec 2026 dump).
local function gameEntries()
    return {
        { axis = "MoveForward", key = "W", scale = 1.0 },
        { axis = "MoveForward", key = "S", scale = -1.0 },
        { axis = "MoveForward", key = "Gamepad_LeftY", scale = 1.0 },
        { axis = "MoveRight", key = "A", scale = -1.0 },
        { axis = "MoveRight", key = "D", scale = 1.0 },
        { axis = "MoveRight", key = "Gamepad_LeftX", scale = 1.0 },
        { axis = "LookRight", key = "MouseX", scale = 1.0 },
        { axis = "LookUp", key = "MouseY", scale = -1.0 },
    }
end

local function seq(...)
    local values, i = { ... }, 0
    return function(n)
        i = i + 1
        local v = values[i]
        assert(v and v >= 1 and v <= n, "rng asked for 1.." .. n)
        return v
    end
end

local function isPermutation(layout)
    local seen = {}
    for _, d in ipairs(rebind.DIRECTIONS) do
        local to = layout[d]
        if not rebind.AXIS[to] or seen[to] then return false end
        seen[to] = true
    end
    return true
end

t.test("identity and inverted layouts", function()
    t.eq(rebind.identity(), { forward = "forward", back = "back", left = "left", right = "right" })
    t.eq(rebind.inverted(), { forward = "back", back = "forward", left = "right", right = "left" })
    t.eq(rebind.isIdentity(rebind.identity()), true)
    t.eq(rebind.isIdentity(rebind.inverted()), false)
end)

t.test("shuffle picks one of the 23 non-identity permutations using the rng", function()
    local seen = {}
    for i = 1, 23 do
        local layout = rebind.shuffle(seq(i))
        t.ok(isPermutation(layout), "permutation " .. i)
        t.eq(rebind.isIdentity(layout), false, "never the identity")
        local key = layout.forward .. layout.back .. layout.left .. layout.right
        t.eq(seen[key], nil, "distinct " .. key)
        seen[key] = true
    end
end)

t.test("shuffle survives a bad rng value", function()
    local layout = rebind.shuffle(function() return 99 end)
    t.ok(isPermutation(layout))
    t.eq(rebind.isIdentity(layout), false)
    layout = rebind.shuffle(function() error("broken") end)
    t.ok(isPermutation(layout))
end)

t.test("shuffle can avoid the previous layout", function()
    local inv = rebind.inverted()
    for i = 1, 22 do
        local layout = rebind.shuffle(seq(i), inv)
        t.ok(isPermutation(layout))
        t.eq(rebind.isIdentity(layout), false)
        t.ok(not (layout.forward == inv.forward and layout.back == inv.back and layout.left == inv.left),
            "not the avoided layout")
    end
end)

t.test("shuffle with math.random is always a full permutation", function()
    for _ = 1, 200 do
        local layout = rebind.shuffle(math.random)
        t.ok(isPermutation(layout))
        t.eq(rebind.isIdentity(layout), false)
    end
end)

t.test("compose applies the first layout then the second", function()
    local inv = rebind.inverted()
    t.eq(rebind.compose(inv, inv), rebind.identity())
    local swap = { forward = "left", back = "right", left = "forward", right = "back" }
    -- forward key -> left (swap) -> right (inverted)
    t.eq(rebind.compose(swap, inv), { forward = "right", back = "left", left = "back", right = "forward" })
end)

t.test("directionOf reads axis and sign", function()
    t.eq(rebind.directionOf("MoveForward", 1.0), "forward")
    t.eq(rebind.directionOf("MoveForward", -1.0), "back")
    t.eq(rebind.directionOf("MoveRight", 1.0), "right")
    t.eq(rebind.directionOf("MoveRight", -1.0), "left")
    t.eq(rebind.directionOf("MoveRight", 0), nil)
    t.eq(rebind.directionOf("LookUp", 1.0), nil)
end)

t.test("analog keys are sticks and mouse axes, not buttons", function()
    for _, k in ipairs({ "Gamepad_LeftX", "Gamepad_LeftY", "Gamepad_RightX", "MouseX", "MouseY",
        "MotionController_Left_Thumbstick_X", "Gamepad_LeftTriggerAxis" }) do
        t.eq(rebind.isAnalog(k), true, k)
    end
    for _, k in ipairs({ "W", "A", "Up", "Gamepad_DPad_Up", "X", "Y", "LeftShift" }) do
        t.eq(rebind.isAnalog(k), false, k)
    end
end)

t.test("movementKeys finds the first digital key per direction", function()
    t.eq(rebind.movementKeys(gameEntries()), { forward = "W", back = "S", left = "A", right = "D" })
    local custom = {
        { axis = "MoveForward", key = "Gamepad_LeftY", scale = 1.0 },
        { axis = "MoveForward", key = "Up", scale = 1.0 },
        { axis = "MoveForward", key = "W", scale = 1.0 },
        { axis = "MoveRight", key = "D", scale = 1.0 },
    }
    t.eq(rebind.movementKeys(custom), { forward = "Up", right = "D" })
end)

t.test("describe lists keys in W A S D order", function()
    local keys = { forward = "W", back = "S", left = "A", right = "D" }
    t.eq(rebind.describe(rebind.inverted(), keys), "W = back, A = right, S = forward, D = left")
    t.eq(rebind.describe(rebind.identity(), keys, { forward = true }),
        "W = nothing, A = left, S = back, D = right")
    -- a missing key name falls back to the direction's own name
    t.eq(rebind.describe(rebind.inverted(), { forward = "Up" }),
        "Up = back, left key = right, back key = forward, right key = left")
end)

t.test("stickPlan: inversions and axis swaps work on a stick, other shuffles don't", function()
    t.eq(rebind.stickPlan(rebind.identity()), {
        MoveForward = { axis = "MoveForward", sign = 1 }, MoveRight = { axis = "MoveRight", sign = 1 } })
    t.eq(rebind.stickPlan(rebind.inverted()), {
        MoveForward = { axis = "MoveForward", sign = -1 }, MoveRight = { axis = "MoveRight", sign = -1 } })
    t.eq(rebind.stickPlan({ forward = "left", back = "right", left = "forward", right = "back" }), {
        MoveForward = { axis = "MoveRight", sign = -1 }, MoveRight = { axis = "MoveForward", sign = -1 } })
    t.eq(rebind.stickPlan({ forward = "left", back = "forward", left = "back", right = "right" }), nil)
end)

local function byKey(entries, plan)
    local out = {}
    for _, change in ipairs(plan) do
        local e = entries[change.index]
        out[e.key] = { axis = change.axis, scale = change.scale }
    end
    return out
end

t.test("axisPlan for inverted movement without the stick", function()
    local entries = gameEntries()
    local plan = rebind.axisPlan(entries, { layout = rebind.inverted(), blocked = {}, stick = false })
    t.eq(byKey(entries, plan), {
        W = { axis = "MoveForward", scale = -1.0 },
        S = { axis = "MoveForward", scale = 1.0 },
        A = { axis = "MoveRight", scale = 1.0 },
        D = { axis = "MoveRight", scale = -1.0 },
    })
end)

t.test("axisPlan for inverted movement with the stick", function()
    local entries = gameEntries()
    local plan = rebind.axisPlan(entries, { layout = rebind.inverted(), blocked = {}, stick = true })
    local got = byKey(entries, plan)
    t.eq(got.Gamepad_LeftY, { axis = "MoveForward", scale = -1.0 })
    t.eq(got.Gamepad_LeftX, { axis = "MoveRight", scale = -1.0 })
    t.eq(got.MouseX, nil)
end)

t.test("axisPlan moves keys across axes and only lists changes", function()
    local entries = gameEntries()
    local layout = { forward = "left", back = "back", left = "forward", right = "right" }
    local plan = rebind.axisPlan(entries, { layout = layout, blocked = {}, stick = true })
    -- not stick-expressible -> stick untouched; S and D unchanged -> not listed
    t.eq(byKey(entries, plan), {
        W = { axis = "MoveRight", scale = -1.0 },
        A = { axis = "MoveForward", scale = 1.0 },
    })
end)

t.test("axisPlan blocks a direction by zeroing the keys that would do it", function()
    local entries = gameEntries()
    local plan = rebind.axisPlan(entries, { layout = rebind.identity(), blocked = { forward = true } })
    t.eq(byKey(entries, plan), { W = { axis = "MoveForward", scale = 0 } })
    -- with inverted movement the S key is the one that goes forward
    plan = rebind.axisPlan(entries, { layout = rebind.inverted(), blocked = { forward = true } })
    local got = byKey(entries, plan)
    t.eq(got.S, { axis = "MoveForward", scale = 0 })
    t.eq(got.W, { axis = "MoveForward", scale = -1.0 })
end)

t.test("axisPlan keeps a key's scale magnitude", function()
    local entries = { { axis = "MoveForward", key = "W", scale = 0.5 } }
    local plan = rebind.axisPlan(entries, { layout = rebind.inverted(), blocked = {} })
    t.eq(plan, { { index = 1, axis = "MoveForward", scale = -0.5 } })
end)

return t.run()
