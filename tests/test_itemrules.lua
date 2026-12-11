local t = require("lib.t")
local itemrules = require("core.itemrules")

local function item(overrides)
    local it = { category = "Perk", rarity = "Common", tag = "None", lootPool = "Damage", name = "Thing", island = "Arena" }
    for k, v in pairs(overrides or {}) do it[k] = v end
    return it
end

t.test("no rules: everything allowed", function()
    local r = itemrules.new()
    t.eq(r:verdict(item()), "allowed")
end)

t.test("a rule's verdict applies and remembers who set it", function()
    local r = itemrules.new()
    r:add("ninja", "Ninja", function(it) if it.category == "WeaponMod" then return "salvage" end end)
    local v, who = r:verdict(item({ category = "WeaponMod" }))
    t.eq(v, "salvage")
    t.eq(who, "Ninja")
    t.eq(r:verdict(item({ category = "Perk" })), "allowed")
end)

t.test("the most restrictive rule wins", function()
    local r = itemrules.new()
    r:add("a", "A", function() return "salvage" end)
    r:add("b", "B", function() return "locked" end)
    local v, who = r:verdict(item())
    t.eq(v, "locked")
    t.eq(who, "B")
end)

t.test("removing a rule lifts it", function()
    local r = itemrules.new()
    r:add("a", "A", function() return "locked" end)
    r:remove("a")
    t.eq(r:verdict(item()), "allowed")
end)

t.test("a rule that errors or returns junk counts as allowed", function()
    local r = itemrules.new()
    r:add("bad", "Bad", function() error("boom") end)
    r:add("junk", "Junk", function() return "maybe" end)
    t.eq(r:verdict(item()), "allowed")
end)

t.test("message explains the restriction", function()
    t.eq(itemrules.message("salvage", "Ninja"), "Ninja: salvage only")
    t.eq(itemrules.message("locked", "Iridia's Hell"), "Iridia's Hell: locked")
    -- labels that already say why
    t.eq(itemrules.message("locked", "Oh Health: healing items first"), "Oh Health: healing items first")
    t.eq(itemrules.message("salvage", "Ninja: no weapon mods"), "Ninja: no weapon mods (salvage OK)")
end)

-- Chest priority ------------------------------------------------------------------------

local function healing(it) return it.tag == "Healing" end

-- An item in a chest (group "chest") next to the given sibling items.
local function inChest(over, siblings)
    local it = item(over)
    it.group = "chest"
    it.siblings = {}
    for i, s in ipairs(siblings or {}) do it.siblings[i] = item(s) end
    return it
end

local function onGround(over, siblings)
    local it = inChest(over, siblings)
    it.group = "ground"
    return it
end

t.test("priority: a preferred item in the chest locks the others", function()
    local r = itemrules.new()
    r:addPriority("oh", "Oh Health", healing)
    local v, who = r:verdict(inChest({ name = "Big Shot" }, { { tag = "Healing" } }))
    t.eq(v, "locked")
    t.eq(who, "Oh Health")
end)

t.test("priority: the preferred item itself stays allowed", function()
    local r = itemrules.new()
    r:addPriority("oh", "Oh Health", healing)
    t.eq(r:verdict(inChest({ tag = "Healing" }, { { tag = "None" }, { tag = "Healing" } })), "allowed")
end)

t.test("priority: nothing preferred left in the chest -> the rest unlock", function()
    local r = itemrules.new()
    r:addPriority("oh", "Oh Health", healing)
    t.eq(r:verdict(inChest({}, { { tag = "Speed" } })), "allowed")
    t.eq(r:verdict(inChest({}, {})), "allowed")
end)

t.test("priority: loose items (no group) are never affected", function()
    local r = itemrules.new()
    r:addPriority("oh", "Oh Health", healing)
    t.eq(r:verdict(item()), "allowed")
end)

t.test("priority: ground groups count only for priorities that ask for them", function()
    local r = itemrules.new()
    r:addPriority("oh", "Oh Health", healing)
    t.eq(r:verdict(onGround({}, { { tag = "Healing" } })), "allowed")
    r:addPriority("g", "Ground", healing, { ground = true })
    local v, who = r:verdict(onGround({}, { { tag = "Healing" } }))
    t.eq(v, "locked")
    t.eq(who, "Ground")
end)

t.test("priority: appliesTo limits which items it can lock", function()
    local r = itemrules.new()
    r:addPriority("c", "Chaos", function(it) return it.enhanceable == "Enhanceable" end,
        { appliesTo = function(it) return it.category == "WeaponMod" end })
    local sib = { { category = "WeaponMod", enhanceable = "Enhanceable" } }
    t.eq(r:verdict(inChest({ category = "WeaponMod", enhanceable = "NotEnhanceable" }, sib)), "locked")
    t.eq(r:verdict(inChest({ category = "Perk" }, sib)), "allowed")
end)

t.test("priority: a preferred sibling that another rule locks isn't on offer", function()
    local r = itemrules.new()
    r:add("hell", "Hell", function(it) if it.tag == "Healing" then return "locked" end end)
    r:addPriority("oh", "Oh Health", healing)
    t.eq(r:verdict(inChest({}, { { tag = "Healing" } })), "allowed")
end)

t.test("priority: a preferred sibling that's only salvage-only still counts (salvage it to move on)", function()
    local r = itemrules.new()
    r:add("p", "Peasant", function(it) if it.rarity ~= "Common" then return "salvage" end end)
    r:addPriority("g", "Greedy", function(it) return it.rarity == "Greed" end)
    t.eq(r:verdict(inChest({}, { { rarity = "Greed" } })), "locked")
end)

t.test("priority: two priorities never lock each other's preferred items (no deadlock)", function()
    local r = itemrules.new()
    r:addPriority("oh", "Oh Health", healing)
    r:addPriority("g", "Greedy", function(it) return it.rarity == "Greed" end)
    local H, G, X = { tag = "Healing" }, { rarity = "Greed" }, { name = "Other" }
    t.eq(r:verdict(inChest(H, { G, X })), "allowed")
    t.eq(r:verdict(inChest(G, { H, X })), "allowed")
    t.eq(r:verdict(inChest(X, { H, G })), "locked")
end)

t.test("priority and plain rules: the strictest wins", function()
    local r = itemrules.new()
    r:add("ninja", "Ninja", function(it) if it.category == "WeaponMod" then return "salvage" end end)
    r:addPriority("oh", "Oh Health", healing)
    t.eq(r:verdict(inChest({ category = "WeaponMod" }, {})), "salvage")
    local v, who = r:verdict(inChest({ category = "WeaponMod" }, { { tag = "Healing" } }))
    t.eq(v, "locked")
    t.eq(who, "Oh Health")
end)

t.test("priority: errors in prefer/appliesTo are ignored", function()
    local r = itemrules.new()
    r:addPriority("bad", "Bad", function() error("boom") end)
    r:addPriority("bad2", "Bad2", healing, { appliesTo = function() error("boom") end })
    t.eq(r:verdict(inChest({}, { { tag = "Healing" } })), "allowed")
end)

t.test("priority: add and addPriority share an owner; remove lifts both", function()
    local r = itemrules.new()
    r:add("lum", "Lumbering", function(it) if it.tag == "Speed" then return "salvage" end end)
    r:addPriority("lum", "Lumbering", function(it) return it.name == "Big Shot" end)
    t.eq(r:verdict(inChest({ tag = "Speed" }, {})), "salvage")
    t.eq(r:verdict(inChest({}, { { name = "Big Shot" } })), "locked")
    t.eq(r:isEmpty(), false)
    r:remove("lum")
    t.eq(r:verdict(inChest({ tag = "Speed" }, { { name = "Big Shot" } })), "allowed")
    t.eq(r:isEmpty(), true)
end)

t.test("priority alone makes the rule set non-empty", function()
    local r = itemrules.new()
    r:addPriority("oh", "Oh Health", healing)
    t.eq(r:isEmpty(), false)
end)

t.test("groupNeeds: only look up siblings when a priority could lock this item", function()
    local r = itemrules.new()
    t.eq({ r:groupNeeds(item()) }, { false, false })
    r:add("ninja", "Ninja", function() return "salvage" end)
    t.eq({ r:groupNeeds(item()) }, { false, false })
    r:addPriority("oh", "Oh Health", healing)
    t.eq({ r:groupNeeds(item()) }, { true, false })
    t.eq({ r:groupNeeds(item({ tag = "Healing" })) }, { false, false })
    r:addPriority("c", "Chaos", function(it) return it.enhanceable == "Enhanceable" end,
        { appliesTo = function(it) return it.category == "WeaponMod" end, ground = true })
    t.eq({ r:groupNeeds(item()) }, { true, false })
    t.eq({ r:groupNeeds(item({ category = "WeaponMod" })) }, { true, true })
    -- preferred by any priority -> never priority-locked -> no lookup
    t.eq({ r:groupNeeds(item({ category = "WeaponMod", tag = "Healing" })) }, { false, false })
end)

t.test("add after addPriority keeps the owner's priority (Gangster adds both)", function()
    local r = itemrules.new()
    r:addPriority("g", "Gangster", function(it) return it.tag == "Speed" end)
    r:add("g", "Gangster", function(it) if it.category == "Weapon" then return "salvage" end end)
    local it = item({ name = "Big Shot" })
    it.group, it.siblings = "chest", { item({ tag = "Speed" }) }
    t.eq((r:verdict(it)), "locked")
end)

t.test("weapons, abilities and melees can't be salvaged in the game: salvage-only becomes locked", function()
    local r = itemrules.new()
    r:add("bff", "BFF Tony", function() return "salvage" end)
    for _, cat in ipairs({ "Weapon", "Ability", "Melee" }) do
        local v, who = r:verdict(item({ category = cat }))
        t.eq(v, "locked", cat)
        t.eq(who, "BFF Tony", cat)
    end
    t.eq((r:verdict(item({ category = "WeaponMod" }))), "salvage")
    t.eq((r:verdict(item({ category = "Perk" }))), "salvage")
end)

t.test("a rule can give its reason: it ends up in the label", function()
    local r = itemrules.new()
    r:add("ninja", "Ninja", function(i) if i.category == "WeaponMod" then return "salvage", "no weapon mods" end end)
    r:add("gangster", "Gangster", function(i) if i.category == "Weapon" then return "salvage", "Minigun only" end end)
    local v, who = r:verdict(item({ category = "WeaponMod" }))
    t.eq({ v, who }, { "salvage", "Ninja: no weapon mods" })
    t.eq(itemrules.message(v, who), "Ninja: no weapon mods (salvage OK)")
    v, who = r:verdict(item({ category = "Weapon" }))
    t.eq({ v, who }, { "locked", "Gangster: Minigun only" })
    t.eq(itemrules.message(v, who), "Gangster: Minigun only")
end)

return t.run()
