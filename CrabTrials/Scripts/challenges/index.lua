-- A fallback list. Every file in this folder is loaded as a challenge whether it's named here or
-- not (game/challengefiles.lua); this list is only used if the folder can't be scanned, and sets
-- the load order. The menu sorts by difficulty or A-Z. Each name is challenges/<name>.lua or
-- challenges/<name>/main.lua.
-- See core/registry.lua for the file format. Challenge files must not touch the game when
-- loaded - do everything in activate/deactivate, using ctx.services.
return {
    "no_shooting",
    "no_melee",
    "no_abilities",
    "no_attacks",
    "ninja",
    "peasant",
    "tamotoa",
    "bff_tony",
    "oh_health",
    "greedy",
    "lumbering",
    "chaos",
    "feelin_lucky",
    "grounded",
    "backasswards",
    "rebind_purgatory",
    "rebind_hell",
    "rebind_roulette",
    "lady_luck",
    "gangster",
    "spin_cycle",
    "crab_bender",
    "teflon",
    "spiritualist",
    "spendthrift",
    "specialist",
    "miser",
    "fragile",
    "iridias_pain",
    "iridias_hell",
    "button_masher",
    "realist",
    "dragons_hoard",
    "looter_shooter",
    "randomizer",
    "death_wish",
}
