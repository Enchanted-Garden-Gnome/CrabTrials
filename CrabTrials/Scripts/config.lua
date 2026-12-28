-- Crab Trials settings. Restart the game after editing.

-- Difficulty ranks, lowest to highest.
local RANKS = { "Bronze", "Silver", "Gold", "Sapphire", "Emerald", "Ruby", "Diamond", "Prismatic" }

-- A full flex run: this difficulty with every one of these flex modifiers switched on
-- (game names from ECrabDifficultyModifier). It earns this extra medal on top of the rank's:
-- "FullFlex" in records, "Full Flex" on screen.
local FULL_FLEX = {
    difficulty = "Prismatic",
    medal = "FullFlex",
    label = "Full Flex",
    modifiers = { "ImpossibleModeI", "ImpossibleModeII", "ImpossibleModeIII", "WanderingElites",
        "EternalPunishment", "Countdown", "ManualCollection", "Snailed" },
}

-- Medals shown in the menu and kept in records: every rank, then the full flex medal.
local MEDALS = {}
for i, rank in ipairs(RANKS) do MEDALS[i] = rank end
MEDALS[#MEDALS + 1] = FULL_FLEX.medal

return {
    -- Key that opens and closes the menu (a UE4SS Key name).
    Hotkey = "F5",

    Ranks = RANKS,
    Medals = MEDALS,
    FullFlex = FULL_FLEX,

    -- Island you must clear to win on each difficulty. One loop = 28 islands; Diamond and
    -- Prismatic are two loops.
    VictoryIsland = {
        Bronze = 28, Silver = 28, Gold = 28, Sapphire = 28, Emerald = 28, Ruby = 28,
        Diamond = 56, Prismatic = 56,
    },

    -- Island types where "active islands" challenges stay switched off even mid-island.
    NonCombatIslandTypes = { "None", "Lobby", "NewRun", "ContinueRun", "Shop", "Arcade", "Holdout" },

    -- Which game damage types (ECrabDamageType names) count as each of your damage sources.
    -- Gun hits arrive as "Radial". Melee hits are computed by the game separately, so melee
    -- is blocked by setting your melee weapon's damage to 0 instead.
    DamageTypes = {
        weapon = { "None", "Radial" },
        melee = { "Melee" },
        ability = { "Ability" },
    },

    -- Loadout challenges (Spin Cycle, Teflon). ------------------------------------------
    -- Spin Cycle: a weapon is "slow" when its projectile Speed (CrabProjectileDA.Speed) is
    -- below this. Speeds in the game data (Dec 2026 dump):
    --   Arcane Wand 6500, Lightning Scepter 6500, Blade Launcher 9000, Cluster Launcher 10000,
    --   Ice Staff 10000, Poison Cannon 10000 | Flamethrower 15000, Orb Launcher 16000,
    --   Rocket Launcher 20000, Crossbow 30000, Popcorn Shotgun 30000, Dual Shotguns 40000,
    --   Burst Pistol 50000, Minigun 50000, Auto Rifle / Auto Shotgun / Dual Pistols 75000,
    --   Seagle 85000, Laser Cannons / Marksman Rifle / Sniper 100000.
    SpinCycle = {
        SlowProjectileSpeed = 12000,
        Shots = { "Spiral Shot", "Chaotic Shot" },   -- weapon mods given while switched on
    },
    -- Teflon: taking more than this much damage to your health in a run kills you (armor hits don't count).
    Teflon = {
        DamageLimit = 1000,
        Banned = { weapon = "Lightning Scepter", ability = "Grappling Hook", melee = "Hammer" },
        SalvageOnly = { "Ring Of Gravity" },
    },
    -- Realist: "military" weapons (conventional guns); weapon mods that add projectiles are listed
    -- here (enhanceable mods are banned automatically).
    Realist = {
        Weapons = { "Auto Rifle", "Dual Shotguns", "Dual Pistols", "Auto Shotgun", "Burst Pistol", "Sniper",
            "Flamethrower", "Seagle", "Crossbow", "Minigun", "Marksman Rifle" },
        ProjectileMods = { "Double Shot", "Triple Shot", "Arc Shot", "X Shot", "Square Shot", "Split Shot",
            "Scatter Shot", "Targeting Shot", "Firepower", "Reload Arc", "Link Shot" },
    },

    -- Dragon's Hoard: every Greed-rarity relic in the game (9; the relic cap is 10).
    DragonsHoard = {
        Relics = { "Ring Of Tankiness", "Crushing Blow", "Overspill Goblet", "Trigger Ring", "Ring Of Favoritism",
            "High Roller", "Hoarder Backpack", "Upgrade Ring", "Mega Greed" },
    },

    -- Looter Shooter: the perks you start with (chests are locked, so these are your loot).
    LooterShooter = {
        Perks = { "Rare Treasure", "Bounty Hunter", "Driller" },
    },

    -- How long the "Challenge complete" popup stays on screen.
    PopupSeconds = 5,

    -- How often (milliseconds) the mod checks the game's state.
    PollIntervalMs = 250,

    -- Log a line to UE4SS.log every time the island, match state or difficulty changes.
    LogState = false,

    -- Grounded challenge: the unstuck key (a UE4SS Key name) gives Jump back for a few
    -- seconds, a few times per island, so a level can never trap you.
    Grounded = {
        UnstuckKey = "J",
        UnstuckSeconds = 3,
        UnstuckUsesPerIsland = 3,
    },
}
