-- Challenges that lock things in the world (portals, totems, shops, rocks) and their portal halves.
local t = require("lib.t")
local config = require("config")
local registry = require("core.registry")
local itemrules = require("core.itemrules")
local worldrules = require("core.worldrules")
local blocklist = require("core.blocklist")

local byId = registry.byId(registry.load(require("challenges.index"), require, function(s) error(s) end))

local function setup(id, opts)
    opts = opts or {}
    local env = { items = itemrules.new(), world = worldrules.new(), notes = {} }
    env.ctx = {
        log = function() end, notify = function(s) env.notes[#env.notes + 1] = s end, state = {},
        challenge = byId[id], run = opts.run or { isNew = true, restored = false, difficulty = "Gold" },
        services = {
            items = env.items, world = env.world, damage = blocklist.new(config.DamageTypes),
            lobby = { modifiers = function() return opts.modifiers or {} end },
            loadout = { current = function() return opts.current or {} end, weaponMods = function() return {} end,
                candidates = function() return {} end, freeWeaponModSlots = function() return 4 end,
                giveWeaponMod = function() return true end, removeWeaponMod = function() return true end },
            watch = { add = function() end, remove = function() end },
            equip = { want = function() end, release = function() end },
            player = { damageTaken = function() return 0 end, isDead = function() return false end,
                kill = function() end, stopKill = function() end },
            meter = { show = function() end, hide = function() end },
        },
    }
    -- any other service (controls, randomizer, ...): a stub whose every method does nothing
    local stub = setmetatable({}, { __index = function() return function() end end })
    setmetatable(env.ctx.services, { __index = function() return stub end })
    for _, service in pairs(env.ctx.services) do
        if getmetatable(service) == nil then setmetatable(service, getmetatable(stub)) end
    end
    require("core.session").activateEffect(byId[id], env.ctx)
    return env
end

local function island(over)
    local w = { island = "Arena", portals = {}, ground = {}, totems = {}, shop = {}, crystals = 0 }
    for k, v in pairs(over or {}) do w[k] = v end
    return { island = w.island, portals = function() return w.portals end, groundItems = function() return w.ground end,
        totems = function() return w.totems end, shopItems = function() return w.shop end,
        crystals = function() return w.crystals end }
end

local function portal(pool) return { kind = "portal", dest = "Arena", pool = pool } end

local function item(over)
    local it = { category = "Perk", rarity = "Common", tag = "None", lootPool = "Damage", name = "Thing", island = "Arena" }
    for k, v in pairs(over or {}) do it[k] = v end
    return it
end

t.test("new challenges are registered", function()
    for _, id in ipairs({ "spiritualist", "spendthrift", "specialist", "miser", "fragile", "iridias_pain",
        "iridias_hell", "button_masher" }) do
        t.ok(byId[id], id)
        t.eq(byId[id].scope, "whole_run", id)
    end
end)

t.test("portal halves: preferred portals lock the others", function()
    local cases = {
        oh_health = "Health", greedy = "Greed", gangster = "Speed", chaos = "Anvil", crab_bender = "Elemental",
    }
    for id, pool in pairs(cases) do
        local env = setup(id)
        local w = island({ portals = { portal(pool), portal("Damage") } })
        t.ok(env.world:check(portal("Damage"), w), id .. " should lock the other portal")
        t.eq(env.world:check(portal(pool), w), nil, id)
        t.eq(env.world:check(portal("Damage"), island({ portals = { portal("Damage"), portal("Luck") } })), nil, id)
    end
    local env = setup("greedy")
    t.ok(env.world:check(portal("Damage"), island({ portals = { portal("Economy"), portal("Damage") } })))
end)

t.test("Gangster also prioritizes Speed items in chests", function()
    local env = setup("gangster")
    local it = item({ name = "Big Shot" })
    it.group, it.siblings = "chest", { item({ lootPool = "Speed" }) }
    t.eq((env.items:verdict(it)), "locked")
    -- the item's Speed label is its loot pool (measured: Fast Shot has no tag, loot pool Speed)
    local fast = item({ name = "Fast Shot", category = "WeaponMod", tag = "None", lootPool = "Speed" })
    fast.group, fast.siblings = "chest", { item({ name = "Big Shot" }) }
    t.eq((env.items:verdict(fast)), "allowed")
    it.siblings = { fast }
    t.eq((env.items:verdict(it)), "locked", "Fast Shot (Speed label, no tag) comes first")
end)

t.test("ground items hold the portals: Greedy, Lumbering, Spin Cycle", function()
    local cases = {
        greedy = item({ rarity = "Greed" }),
        lumbering = item({ name = "Ring Of Power" }),
        spin_cycle = item({ name = "Spiral Shot", category = "WeaponMod" }),
    }
    for id, lying in pairs(cases) do
        local env = setup(id)
        t.ok(env.world:check(portal("Damage"), island({ ground = { lying } })), id)
        t.eq(env.world:check(portal("Damage"), island({ ground = { item() } })), nil, id)
    end
    local env = setup("greedy")
    t.ok(env.world:check(portal("Damage"), island({ ground = { item({ rarity = "Epic", lootPool = "Greed" }) } })),
        "Greedy: an item with the Greed label holds the portals too")
end)

t.test("Chaos: shop items locked while an unused Enhancement totem is on the island", function()
    local env = setup("chaos")
    local shopItem = { kind = "pickup", cost = 40 }
    t.ok(env.world:check(shopItem, island({ island = "Shop", totems = { { totemType = "Enhancement", exploded = false } } })))
    t.eq(env.world:check(shopItem, island({ island = "Shop", totems = { { totemType = "Enhancement", exploded = true } } })), nil)
end)

t.test("Spiritualist: portals locked until every totem but Reroll is used", function()
    local env = setup("spiritualist")
    t.ok(env.world:check(portal("Damage"), island({ totems = { { totemType = "Gamble", exploded = false } } })))
    t.eq(env.world:check(portal("Damage"), island({ totems = { { totemType = "Reroll", exploded = false } } })), nil)
end)

t.test("Spendthrift: shop island portals locked while something's affordable", function()
    local env = setup("spendthrift")
    t.ok(env.world:check(portal("Damage"), island({ island = "Shop", shop = { { cost = 10 } }, crystals = 50 })))
    t.eq(env.world:check(portal("Damage"), island({ island = "Shop", shop = { { cost = 60 } }, crystals = 50 })), nil)
end)

t.test("Specialist: needs Locked Slots to start, and slot buying is blocked", function()
    local env = setup("specialist")
    t.ok(env.world:blocks("slots"))
    local ok, why = byId.specialist.canStart(env.ctx)
    t.eq(ok, false)
    t.ok(why:find("Locked Slots", 1, true), why)
    local env2 = setup("specialist", { modifiers = { "Nightmare", "LockedSlots" } })
    t.eq((byId.specialist.canStart(env2.ctx)), true)
end)

t.test("Miser: shop items and paid totems locked, dropping blocked", function()
    local env = setup("miser")
    t.ok(env.world:check({ kind = "pickup", cost = 30 }, island()))
    t.ok(env.world:check({ kind = "totem", cost = 18 }, island()))
    t.eq(env.world:check({ kind = "totem", cost = 0 }, island()), nil)
    t.ok(env.world:blocks("drop"))
end)

t.test("Fragile: protects the health rocks", function()
    local env = setup("fragile")
    t.eq(env.world:wants("rocks"), true)
end)

t.test("Iridia's Pain: items outside shops salvage-only, totems locked, rocks protected", function()
    local env = setup("iridias_pain")
    t.eq((env.items:verdict(item({ island = "Arena" }))), "salvage")
    t.eq((env.items:verdict(item({ island = "Shop" }))), "allowed")
    t.ok(env.world:check({ kind = "totem", totemType = "Loot", cost = 0 }, island()))
    t.eq(env.world:wants("rocks"), true)
end)

t.test("Iridia's Hell: every item locked everywhere, totems and chests locked, rocks protected", function()
    local env = setup("iridias_hell")
    t.eq((env.items:verdict(item({ island = "Shop" }))), "locked")
    t.eq((env.items:verdict(item({ island = "Arena", category = "Consumable" }))), "locked")
    t.ok(env.world:check({ kind = "totem", totemType = "Loot" }, island()))
    t.ok(env.world:check({ kind = "chest", cost = 0 }, island()))
    t.eq(env.world:wants("rocks"), true)
end)

t.test("Button-Masher: auto-loot after each clear, and nothing is locked", function()
    local env = setup("button_masher")
    t.eq(env.world:wants("autoloot"), true)
    t.eq(env.world:check({ kind = "pickup", cost = 0 }, island({ island = "Arena" })), nil)
    t.eq(env.world:check({ kind = "chest", cost = 0 }, island({ island = "Arena" })), nil)
    t.eq(env.world:blocks("salvage"), nil)
    require("core.session").deactivateEffect(byId.button_masher, env.ctx)
    t.eq(env.world:wants("autoloot"), false)
end)

t.test("Death Wish: wants every portal blessed, in the lobby too (island 1), 5 stars", function()
    local env = setup("death_wish")
    t.eq(env.world:wants("deathwish"), true)
    t.eq(byId.death_wish.lobby, true)
    t.eq(byId.death_wish.scope, "whole_run")
    t.eq(byId.death_wish.stars, 5)
    require("core.session").deactivateEffect(byId.death_wish, env.ctx)
    t.eq(env.world:wants("deathwish"), false)
end)

t.test("deactivate removes every world rule", function()
    for _, id in ipairs({ "spiritualist", "spendthrift", "specialist", "miser", "fragile", "iridias_pain",
        "iridias_hell", "button_masher", "oh_health", "greedy", "gangster", "chaos", "crab_bender", "lumbering",
        "spin_cycle" }) do
        local env = setup(id)
        require("core.session").deactivateEffect(byId[id], env.ctx)
        t.eq(env.world:isEmpty(), true, id)
        t.eq(env.world:blocks("drop"), nil, id)
        t.eq(env.world:blocks("slots"), nil, id)
        t.eq(env.world:wants("rocks"), false, id)
        t.eq(env.items:isEmpty(), true, id)
    end
end)

t.test("Fragile: anything that changes max health is salvage-only (from the item's description)", function()
    local env = setup("fragile")
    local function v(desc) return (env.items:verdict(item({ description = desc }))) end
    t.eq(v("Max health increased"), "salvage")                                        -- Mango
    t.eq(v("Max health multiplier increased but more enemies spawn"), "salvage")       -- Juggernaut
    t.eq(v("Global damage multiplier increased but lose max health when taking damage"), "salvage") -- Damage Seeker
    t.eq(v("Heal when destroying rocks. If you are on high health, gain max health instead"), "salvage") -- Liquid Core
    t.eq(v("Damage increased each time you take damage greater than 5% of your max health"), "allowed") -- Silver Lining
    t.eq(v("Gain crystals but also lose health equal to 10% of your max health"), "allowed")  -- Slippery Slope
    t.eq(v("Shots deal more damage"), "allowed")
    t.eq(v(nil), "allowed")
end)

t.test("Realist: military weapon to start, no enhancement or extra-projectile mods, no Enhancement totems", function()
    t.ok(byId.realist, "registered")
    local env = setup("realist", { current = { weapon = { name = "Popcorn Shotgun" } } })
    local ok, why = require("core.session").startCheck(byId.realist, env.ctx)
    t.eq(ok, false)
    t.ok(why:find("military"), why)
    local env2 = setup("realist", { current = { weapon = { name = "Auto Rifle" } } })
    t.eq((require("core.session").startCheck(byId.realist, env2.ctx)), true)
    local function v(over) return (env.items:verdict(item(over))) end
    t.eq(v({ category = "Weapon", name = "Laser Cannons" }), "locked")
    t.eq(v({ category = "Weapon", name = "Sniper" }), "allowed")
    t.eq(v({ category = "Weapon", name = "Minigun" }), "allowed")
    t.eq(v({ category = "Weapon", name = "Marksman Rifle" }), "allowed")
    t.eq(v({ category = "Weapon", name = "Popcorn Shotgun" }), "locked")
    t.eq(v({ category = "WeaponMod", name = "Torpedo Shot", enhanceable = "EnhanceableNonHoming" }), "salvage")
    t.eq(v({ category = "WeaponMod", name = "Split Shot", enhanceable = "NotEnhanceable" }), "salvage")
    t.eq(v({ category = "WeaponMod", name = "Double Shot", enhanceable = "NotEnhanceable" }), "salvage")
    t.eq(v({ category = "WeaponMod", name = "Damage Shot", enhanceable = "NotEnhanceable" }), "allowed")
    t.eq(v({ category = "Perk", name = "Mango" }), "allowed")
    local totem = function(tt) return { kind = "totem", totemType = tt, cost = 0, exploded = false } end
    t.ok(env.world:check(totem("Enhancement"), island()))
    t.eq(env.world:check(totem("Health"), island()), nil)
    require("core.session").deactivateEffect(byId.realist, env.ctx)
    t.ok(env.items:isEmpty() and env.world:isEmpty(), "cleaned up")
end)

t.test("a challenge that locks reward chests also empties them, so the portals still open", function()
    -- the game only opens the portals once every reward chest has been opened (game/world.lua)
    local rewardChest = { kind = "chest", cost = 0 }
    for id in pairs(byId) do
        -- a continued run: nothing is handed out, only the rules are set up
        local env = setup(id, { run = { isNew = false, restored = true, difficulty = "Gold" } })
        if env.world:check(rewardChest, island()) ~= nil then
            t.ok(env.world:wants("emptychests"), id .. " locks reward chests but doesn't want them emptied")
        end
    end
end)

t.test("the portal holders name the item they wait for", function()
    for _, case in ipairs({ { "greedy", { name = "Mega Greed", rarity = "Greed" }, "Greedy: pick up Mega Greed first" },
        { "lumbering", { name = "Big Shot" }, "Lumbering: take Big Shot first" },
        { "spin_cycle", { name = "Spiral Shot" }, "Spin Cycle: take Spiral Shot first" } }) do
        local env = setup(case[1])
        t.eq(env.world:check(portal("Speed"), island({ ground = { item(case[2]) } })), case[3])
    end
end)

return t.run()
