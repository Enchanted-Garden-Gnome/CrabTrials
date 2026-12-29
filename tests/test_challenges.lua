-- The real challenges in CrabTrials/Scripts/challenges, exercised with a real blocklist.
local t = require("lib.t")
local config = require("config")
local registry = require("core.registry")
local blocklist = require("core.blocklist")

local function loadReal()
    local logs = {}
    local list = registry.load(require("lib.challengelist")(), require, function(s) logs[#logs + 1] = s end)
    return registry.byId(list), list, logs
end

local itemrules = require("core.itemrules")
local worldrules = require("core.worldrules")

local function ctxWith(b, items, challenge)
    return { log = function() end, notify = function() end, state = {}, challenge = challenge,
        run = { isNew = false, restored = true, difficulty = "Gold" },
        services = { damage = b, items = items or itemrules.new(), world = worldrules.new() } }
end

-- Every challenge id that has ever shipped. Records are keyed by id, so an id must never disappear
-- or change; add new ids here, never remove one.
local KNOWN_IDS = { "no_shooting", "no_melee", "no_abilities", "no_attacks", "ninja", "peasant", "tamotoa", "bff_tony",
    "oh_health", "greedy", "lumbering", "chaos",
    "feelin_lucky", "grounded", "backasswards", "rebind_purgatory", "rebind_hell", "rebind_roulette",
    "lady_luck", "gangster", "spin_cycle", "crab_bender", "teflon",
    "spiritualist", "spendthrift", "specialist", "miser", "fragile", "iridias_pain", "iridias_hell",
    "button_masher", "realist", "dragons_hoard", "looter_shooter", "randomizer", "death_wish" }

t.test("every challenge file loads cleanly", function()
    local _, list, logs = loadReal()
    t.eq(logs, {})
    t.eq(#list, #require("lib.challengelist")())
    t.ok(#list >= #KNOWN_IDS, "found " .. #list .. " challenges")
end)

t.test("no challenge id ever disappears (records are keyed by id)", function()
    local byId = loadReal()
    for _, id in ipairs(KNOWN_IDS) do t.ok(byId[id] ~= nil, "missing id " .. id) end
end)

t.test("the damage challenges are active-islands; none has an island goal", function()
    local byId, list = loadReal()
    for _, c in ipairs(list) do
        t.eq(c.goal, nil, c.id)
    end
    for _, id in ipairs({ "no_shooting", "no_melee", "no_abilities", "no_attacks" }) do
        t.eq(byId[id].scope, "active_islands", id)
    end
    for _, id in ipairs({ "ninja", "peasant", "tamotoa", "bff_tony", "oh_health", "greedy", "lumbering", "chaos" }) do
        t.eq(byId[id].scope, "whole_run", id)
    end
    t.eq(byId.no_attacks.name, "Aura Rizzler")
end)

local EXPECT = {
    no_shooting = { "weapon" },
    no_melee = { "melee" },
    no_abilities = { "ability" },
    no_attacks = { "ability", "melee", "weapon" },
}

for id, sources in pairs(EXPECT) do
    t.test(id .. " blocks exactly its sources and releases them", function()
        local byId = loadReal()
        local b = blocklist.new(config.DamageTypes)
        local ctx = ctxWith(b)
        byId[id].activate(ctx)
        local blocked = {}
        for _, s in ipairs({ "ability", "melee", "weapon" }) do
            if b:isBlocked(s) then blocked[#blocked + 1] = s end
        end
        t.eq(blocked, sources)
        byId[id].deactivate(ctx)
        for _, s in ipairs(sources) do t.eq(b:isBlocked(s), false, s) end
    end)
end

t.test("No Shooting plus No Attacks: shooting stays blocked until both end", function()
    local byId = loadReal()
    local b = blocklist.new(config.DamageTypes)
    local ctx = ctxWith(b)
    byId.no_shooting.activate(ctx)
    byId.no_attacks.activate(ctx)
    byId.no_attacks.deactivate(ctx)
    t.eq(b:isBlocked("weapon"), true)
    t.eq(b:isBlocked("melee"), false)
    byId.no_shooting.deactivate(ctx)
    t.eq(b:isBlocked("weapon"), false)
end)

t.test("No Melee and No Attacks allow melee when only shielded enemies are left", function()
    local byId = loadReal()
    for _, id in ipairs({ "no_melee", "no_attacks" }) do
        local b = blocklist.new(config.DamageTypes)
        local ctx = ctxWith(b)
        byId[id].activate(ctx)
        t.eq(b:isBlocked("melee"), true, id)
        b:setOnlyShieldedLeft(true)
        t.eq(b:isBlocked("melee"), false, id)
        byId[id].deactivate(ctx)
        b:setOnlyShieldedLeft(false)
        t.eq(b:isBlocked("melee"), false, id .. " released")
    end
end)

local function item(overrides)
    local it = { category = "Perk", rarity = "Common", tag = "None", lootPool = "Damage", name = "Thing", island = "Arena" }
    for k, v in pairs(overrides or {}) do it[k] = v end
    return it
end

-- Activates one challenge and returns the verdict function for items.
local function verdictsFor(id)
    local byId = loadReal()
    local items = itemrules.new()
    local ctx = ctxWith(blocklist.new(config.DamageTypes), items, byId[id])
    byId[id].activate(ctx)
    return function(over) return (items:verdict(item(over))) end, items, ctx, byId[id]
end

t.test("Ninja: weapon mods are salvage-only, nothing else", function()
    local v = verdictsFor("ninja")
    t.eq(v({ category = "WeaponMod" }), "salvage")
    t.eq(v({ category = "Perk" }), "allowed")
    t.eq(v({ category = "AbilityMod" }), "allowed")
end)

t.test("Peasant: better than Common is salvage-only; consumables exempt", function()
    local v = verdictsFor("peasant")
    t.eq(v({ rarity = "Common" }), "allowed")
    t.eq(v({ rarity = "Epic" }), "salvage")
    t.eq(v({ rarity = "Legendary" }), "salvage")
    t.eq(v({ rarity = "Greed" }), "salvage")
    t.eq(v({ rarity = "Legendary", category = "Consumable" }), "allowed")
end)

t.test("Tamotoa: Common is salvage-only; consumables exempt", function()
    local v = verdictsFor("tamotoa")
    t.eq(v({ rarity = "Common" }), "salvage")
    t.eq(v({ rarity = "Epic" }), "allowed")
    t.eq(v({ rarity = "Common", category = "Consumable" }), "allowed")
end)

t.test("BFF Tony: everything outside shops is salvage-only, shops are normal", function()
    local v = verdictsFor("bff_tony")
    t.eq(v({ island = "Arena" }), "salvage")
    t.eq(v({ island = "Elite", category = "WeaponMod", rarity = "Legendary" }), "salvage")
    t.eq(v({ island = "Shop" }), "allowed")
end)

t.test("no challenge keeps you from taking keys or opening key chests", function()
    local _, list = loadReal()
    for _, c in ipairs(list) do
        local items, world = itemrules.new(), require("core.worldrules").new()
        local ctx = ctxWith(blocklist.new(config.DamageTypes), items, c)
        ctx.services.world = world
        pcall(c.activate, ctx)   -- (some need the game; their item rules are what counts here)
        -- as read in the game: Key [Consumable/Common/None/KeyChest]
        for name, rarity in pairs({ ["Key"] = "Common", ["Double Key"] = "Epic", ["Quad Key"] = "Legendary" }) do
            for _, group in ipairs({ "chest", "ground" }) do
                t.eq((items:verdict(item({ category = "Consumable", rarity = rarity, lootPool = "KeyChest", name = name,
                    island = "Elite", group = group, siblings = { item({ lootPool = "Speed" }), item({ rarity = "Greed" }) } }))),
                    "allowed", c.id .. " " .. name)
            end
        end
        t.eq(world:check({ kind = "chest", cost = 0, lootPool = "KeyChest" }, { island = "Elite" }), nil, c.id)
    end
end)

t.test("item challenges remove their rule when switched off", function()
    for _, id in ipairs({ "ninja", "peasant", "tamotoa", "bff_tony" }) do
        local v, items, ctx, challenge = verdictsFor(id)
        challenge.deactivate(ctx)
        t.eq(items:verdict(item({ category = "WeaponMod", rarity = "Epic" })), "allowed", id)
    end
end)

-- Chest priority challenges -------------------------------------------------------------

-- Facts for an item with its group and siblings, as the item gate builds them.
local function grouped(group, over, siblings)
    local it = item(over)
    it.group = group
    it.siblings = {}
    for i, s in ipairs(siblings or {}) do it.siblings[i] = item(s) end
    return it
end

local function priorityVerdicts(id)
    local _, items, ctx, challenge = verdictsFor(id)
    local function v(group, over, siblings) return (items:verdict(grouped(group, over, siblings))) end
    return v, items, ctx, challenge
end

t.test("Oh Health: a health item locks the rest of its chest until none is left", function()
    local v = priorityVerdicts("oh_health")
    local HEAL = { lootPool = "Health", name = "Heal" }
    t.eq(v("chest", { name = "Big Shot" }, { HEAL }), "locked")
    t.eq(v("chest", HEAL, { { name = "Big Shot" } }), "allowed")
    t.eq(v("chest", HEAL, { HEAL }), "allowed")
    t.eq(v("chest", { name = "Big Shot" }, { { tag = "Speed" } }), "allowed")
    t.eq(v("chest", { name = "Big Shot" }, {}), "allowed")
    -- loose items aren't touched
    t.eq(v("ground", { name = "Big Shot" }, { HEAL }), "allowed")
    t.eq(v(nil, { name = "Big Shot" }), "allowed")
end)

t.test("Oh Health: health items are the game's Health loot pool, whatever their tag", function()
    local v = priorityVerdicts("oh_health")
    -- measured in game: Vitality is in the Health pool with the HighHealth tag, Mango has no tag;
    -- a melee mod outside the Health pool must not count as healing just for its tag
    local VITALITY = { category = "Perk", name = "Vitality", tag = "HighHealth", lootPool = "Health" }
    local MANGO = { category = "Perk", name = "Mango", tag = "None", lootPool = "Health" }
    local MELEE = { category = "MeleeMod", name = "Some Melee Mod", tag = "Healing", lootPool = "Damage" }
    t.eq(v("chest", VITALITY, { MELEE }), "allowed", "the health item can be taken")
    t.eq(v("chest", MELEE, { VITALITY }), "locked", "the other item waits")
    t.eq(v("chest", MELEE, { MANGO }), "locked", "an untagged health item counts too")
    t.eq(v("chest", { name = "Big Shot" }, { MELEE }), "allowed", "a Healing tag alone isn't a health item")
end)

t.test("Greedy: Greed rarity or Economy pool locks the rest of its chest", function()
    local v = priorityVerdicts("greedy")
    t.eq(v("chest", {}, { { rarity = "Epic", lootPool = "Greed" } }), "locked", "the Greed label counts too")
    t.eq(v("chest", {}, { { rarity = "Greed" } }), "locked")
    t.eq(v("chest", {}, { { lootPool = "Economy" } }), "locked")
    t.eq(v("chest", { rarity = "Greed" }, { { lootPool = "Economy" } }), "allowed")
    t.eq(v("chest", { lootPool = "Economy" }, { { rarity = "Greed" } }), "allowed")
    t.eq(v("chest", { rarity = "Legendary" }, { { rarity = "Epic", lootPool = "Damage" } }), "allowed")
    t.eq(v("ground", {}, { { rarity = "Greed" } }), "allowed")
end)

t.test("Lumbering: Speed items are salvage-only everywhere", function()
    local v = priorityVerdicts("lumbering")
    local SPEED = { lootPool = "Speed" }
    t.eq(v(nil, SPEED), "salvage")
    t.eq(v("chest", SPEED, {}), "salvage")
    t.eq(v(nil, { island = "Shop", lootPool = "Speed" }), "salvage")
    t.eq(v(nil, { lootPool = "Health" }), "allowed")
    -- the Speed label is the loot pool: Fast Shot has no tag at all
    t.eq(v(nil, { name = "Fast Shot", category = "WeaponMod", tag = "None", lootPool = "Speed" }), "salvage")
end)

t.test("Lumbering: Big Shot, Ring Of Power and Ring Of Tankiness lock the rest of their chest", function()
    local v = priorityVerdicts("lumbering")
    for _, name in ipairs({ "Big Shot", "Ring Of Power", "Ring Of Tankiness", "ring of power" }) do
        t.eq(v("chest", { name = "Other" }, { { name = name } }), "locked", name)
        t.eq(v("chest", { name = name }, { { name = "Other" } }), "allowed", name)
    end
    t.eq(v("chest", { name = "Big Shot" }, { { name = "Ring Of Power" } }), "allowed")
    t.eq(v("chest", { name = "Other" }, { { name = "Big Shots" } }), "allowed")
    t.eq(v("ground", { name = "Other" }, { { name = "Big Shot" } }), "allowed")
    -- a Speed item next to a priority item is locked, not just salvage-only
    t.eq(v("chest", { lootPool = "Speed" }, { { name = "Big Shot" } }), "locked")
end)

t.test("Chaos: non-enhancement weapon mods are locked while an enhancement mod is on offer", function()
    local v = priorityVerdicts("chaos")
    local ENH = { category = "WeaponMod", enhanceable = "Enhanceable", name = "Popcorn Shot" }
    local PLAIN = { category = "WeaponMod", enhanceable = "NotEnhanceable", name = "Big Shot" }
    t.eq(v("chest", PLAIN, { ENH }), "locked")
    t.eq(v("ground", PLAIN, { ENH }), "locked")
    for _, kind in ipairs({ "EnhanceableNonElemental", "EnhanceableNonHoming" }) do
        t.eq(v("chest", PLAIN, { { category = "WeaponMod", enhanceable = kind } }), "locked", kind)
        t.eq(v("chest", { category = "WeaponMod", enhanceable = kind }, { PLAIN }), "allowed", kind)
    end
    t.eq(v("chest", ENH, { ENH, PLAIN }), "allowed")
end)

t.test("Chaos: with no enhancement mod on offer, non-enhancement weapon mods are salvage-only", function()
    local v = priorityVerdicts("chaos")
    local PLAIN = { category = "WeaponMod", enhanceable = "NotEnhanceable" }
    t.eq(v("chest", PLAIN, { PLAIN, { category = "Perk" } }), "salvage")
    t.eq(v("ground", PLAIN, {}), "salvage")
    t.eq(v(nil, PLAIN), "salvage")
    -- unreadable enhancement type counts as not an enhancement mod
    t.eq(v(nil, { category = "WeaponMod" }), "salvage")
end)

t.test("Chaos: anything that isn't a weapon mod is unaffected", function()
    local v = priorityVerdicts("chaos")
    local ENH = { category = "WeaponMod", enhanceable = "Enhanceable" }
    for _, cat in ipairs({ "Perk", "Relic", "AbilityMod", "MeleeMod", "Weapon", "Consumable" }) do
        t.eq(v("chest", { category = cat }, { ENH }), "allowed", cat)
        t.eq(v("ground", { category = cat }, { ENH }), "allowed", cat)
    end
end)

t.test("Oh Health plus Greedy: a chest with both kinds never deadlocks", function()
    local byId = loadReal()
    local items = itemrules.new()
    for _, id in ipairs({ "oh_health", "greedy" }) do
        byId[id].activate(ctxWith(blocklist.new(config.DamageTypes), items, byId[id]))
    end
    local H, G, X = { lootPool = "Health" }, { rarity = "Greed" }, { name = "Other" }
    t.eq(items:verdict(grouped("chest", H, { G, X })), "allowed")
    t.eq(items:verdict(grouped("chest", G, { H, X })), "allowed")
    t.eq(items:verdict(grouped("chest", X, { H, G })), "locked")
end)

t.test("chest priority challenges remove everything when switched off", function()
    for _, id in ipairs({ "oh_health", "greedy", "lumbering", "chaos" }) do
        local _, items, ctx, challenge = verdictsFor(id)
        challenge.deactivate(ctx)
        t.eq(items:isEmpty(), true, id)
    end
end)

t.test("every challenge has a 1-5 star rating", function()
    local byId, list = loadReal()
    for _, c in ipairs(list) do
        t.ok(math.type(c.stars) == "integer" and c.stars >= 1 and c.stars <= 5, c.id .. " stars " .. tostring(c.stars))
    end
end)


t.test("Lady Luck can't be combined with the starting-loadout challenges", function()
    local _, list = loadReal()
    local conflicts = registry.conflicts(list)
    t.eq(conflicts.lady_luck, { gangster = true, realist = true, spin_cycle = true, teflon = true })
    t.eq(conflicts.gangster, { lady_luck = true })
end)

return t.run()
