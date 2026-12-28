-- Everything that touches the game's objects: reading the run state, popups, medal icons.
-- Only used inside the game (UE4SS); the logic modules never call this directly.
local gamestate = {}

-- Live order (dumped from the game, Dec 2026); used only if the live enum can't be read.
local FALLBACK_ENUMS = {
    ECrabCurrencyType = { "Crystal", "Key", "Health", "MaxHealth" },
    ECrabDamageHitType = { "None", "Armor", "ArmorBreak", "Health", "Crit", "Elimination" },
    ECrabDamageType = { "None", "Radial", "Ability", "Melee", "Lesser", "Knockback", "DOT", "Ice", "Fire",
        "Lightning", "Arcane", "Hazard", "Unblockable" },
    ECrabDifficultyModifier = { "Nightmare", "UltraChaos", "AmbushingElites", "BuffedEnemies", "LockedSlots",
        "UnfairBosses", "NoSafetyNet", "SlowRecovery", "LastRedModifier", "ImpossibleModeI",
        "ImpossibleModeII", "ImpossibleModeIII", "WanderingElites", "EternalPunishment", "Countdown",
        "ManualCollection", "Snailed", "LastFlexModifier" },
    ECrabEnemyBuff = { "None", "Shielded", "Armored", "Healthy", "Regenerating", "Resurrecting", "Angered",
        "Frenzied", "Speedy", "Jumpy", "Last" },
    ECrabEnhanceableType = { "NotEnhanceable", "Enhanceable", "EnhanceableNonElemental",
        "EnhanceableNonHoming" },
    ECrabIslandType = { "None", "Lobby", "NewRun", "ContinueRun", "Arena", "Horde", "Demolition", "Gauntlet",
        "Parkour", "Shop", "Elite", "Boss", "Biome", "CrabIsland", "Loop", "Arcade", "Holdout" },
    ECrabLootPool = { "None", "Damage", "Critical", "Elemental", "Speed", "Luck", "Health", "Economy",
        "Skill", "Greed", "Upgrade", "Random", "Anvil", "RelicChest", "SpikedChest", "EpicChest",
        "LegendaryChest", "RegenerationChest", "KeyChest", "Lesser", "NoRelicsOrConsumables" },
    ECrabMatchState = { "None", "WaitingToStart", "PortalCountdown", "StartedIsland", "ClearedIsland",
        "AllPlayersEliminated", "GameOver", "Restarting" },
    ECrabPickupTag = { "None", "Armor", "Healing", "HighHealth", "Block", "DamageOverTime", "Critical",
        "Speed", "Bounce", "Ice", "Fire", "Lightning", "Poison", "Arcane", "Turret", "Combo", "AuraShot",
        "Charger" },
    ECrabPickupType = { "None", "Weapon", "Ability", "Melee", "WeaponMod", "AbilityMod", "MeleeMod", "Perk",
        "Relic", "Consumable", "Random" },
    ECrabRank = { "None", "Bronze", "Silver", "Gold", "Sapphire", "Emerald", "Ruby", "Diamond", "Prismatic" },
    ECrabRarity = { "None", "Common", "Epic", "Legendary", "Greed" },
    ECrabTotemType = { "None", "Cosmetics", "Difficulty", "Key", "Multiplayer", "Health", "Crystal",
        "Chance", "Gamble", "Loot", "Gold", "Glass", "Fuse", "Greed", "Upgrade", "Enhancement", "Random",
        "Contract", "XL", "Reroll" },
}

local enumCache = {}

-- value number -> name without the "ECrabX::" prefix
local function enumNames(enumName)
    if enumCache[enumName] then return enumCache[enumName] end
    local names = {}
    local ok = pcall(function()
        local enum = StaticFindObject("/Script/CrabChampions." .. enumName)
        if not (enum and enum:IsValid()) then error("missing") end
        enum:ForEachName(function(name, value)
            local text = name:ToString():gsub("^.*::", "")
            names[value] = text
        end)
    end)
    if not ok or next(names) == nil then
        names = {}
        for i, n in ipairs(FALLBACK_ENUMS[enumName]) do names[i - 1] = n end
    end
    enumCache[enumName] = names
    return names
end

local function nameOf(enumName, value)
    local n = tonumber(value)
    return enumNames(enumName)[n] or ("#" .. tostring(value))
end

-- Name of an enum value, e.g. enumName("ECrabDamageType", 1) == "Radial".
function gamestate.enumName(enumName, value)
    return nameOf(enumName, value)
end

-- Value of an enum name, e.g. enumValue("ECrabDamageType", "Unblockable") == 12 (nil if unknown).
function gamestate.enumValue(enumName, name)
    for value, n in pairs(enumNames(enumName)) do
        if n == name then return value end
    end
    return nil
end

-- Names of the run's active difficulty modifiers (CrabGS.DifficultyModifiers).
function gamestate.modifiers(gs)
    local list = {}
    pcall(function()
        gs.DifficultyModifiers:ForEach(function(_, elem)
            list[#list + 1] = nameOf("ECrabDifficultyModifier", elem:get())
        end)
    end)
    return list
end

-- Is this the game state of a replay that's being watched (Unreal's own replays, e.g. from a replay
-- mod)? The same test as the engine's UDemoNetDriver::IsPlaying; recording one doesn't count.
local function inReplay(gs)
    local ok, playing = pcall(function()
        local driver = gs:GetWorld().DemoNetDriver
        return driver:IsValid() and driver.ServerConnection:IsValid()
    end)
    return ok and playing or false
end

-- Returns { islandType, matchState, island, difficulty, modifiers, timeTaken } or nil when there's no
-- game state yet. timeTaken: the run's time in seconds as of the last island clear (CrabPS.TotalTimeTaken,
-- measured in game: it's set on each clear, while the on-screen clock, CrabGS.CurrentTime, keeps going).
-- withModifiers: also read the run's difficulty modifiers (only needed when a run starts).
function gamestate.read(withModifiers)
    local gs = FindFirstOf("CrabGS")
    if not (gs and gs:IsValid()) then return nil end
    -- A replay looks just like a continued run. Report it like a map that's still loading, so no
    -- run starts and the saved run stays as it is.
    if inReplay(gs) then return { islandType = "None", matchState = "None", island = 0, difficulty = "None" } end
    return {
        islandType = nameOf("ECrabIslandType", gs.CurrentIslandType),
        matchState = nameOf("ECrabMatchState", gs.MatchState),
        island = tonumber(gs.CurrentIsland) or 0,
        difficulty = nameOf("ECrabRank", gs.Difficulty),
        modifiers = withModifiers and gamestate.modifiers(gs) or nil,
        timeTaken = gamestate.timeTaken(),
    }
end

-- How many players are in the game (1 when playing alone).
function gamestate.playerCount()
    local gs = FindFirstOf("CrabGS")
    if not (gs and gs:IsValid()) then return 1 end
    local ok, n = pcall(function() return gs.PlayerArray:GetArrayNum() end)
    n = ok and tonumber(n) or 1
    return n > 0 and n or 1
end

function gamestate.timeTaken()
    local pc = gamestate.localController()
    local ok, t = pcall(function() return pc and pc.PlayerState and pc.PlayerState.TotalTimeTaken end)
    return ok and tonumber(t) or nil
end

-- Not enemies you have to beat: the lobby's target dummies, and immortal snails (nothing can kill them).
local function isSpecialEnemy(className)
    return className:find("TargetDummy", 1, true) ~= nil or className:find("ImmortalSnail", 1, true) ~= nil
end

-- Enemies still alive on the island that can be beaten: { { shielded = bool }, ... }.
function gamestate.enemies()
    local list = {}
    for _, e in ipairs(FindAllOf("CrabEnemyC") or {}) do
        if e:IsValid() and not e.bIsEliminated then
            local className = e:GetClass():GetFName():ToString()
            if not isSpecialEnemy(className) then
                list[#list + 1] = { shielded = nameOf("ECrabEnemyBuff", e.EnemyBuff) == "Shielded" }
            end
        end
    end
    return list
end

-- Found once and reused while it stays valid (searching all controllers many times a second
-- is wasteful and churns UE4SS's object wrappers).
local cachedController = nil
function gamestate.localController()
    if cachedController and cachedController:IsValid() then return cachedController end
    cachedController = nil
    for _, pc in ipairs(FindAllOf("CrabPC") or {}) do
        if pc:IsValid() and pc:IsLocalController() then
            cachedController = pc
            return pc
        end
    end
    return nil
end

-- The local player's crab (CrabPlayerC), or nil.
function gamestate.localPlayer()
    local pc = gamestate.localController()
    local pawn = pc and pc.Pawn
    if pawn and pawn:IsValid() then return pawn end
    return nil
end

-- Is a game menu (pause, inventory, ...) open right now?
function gamestate.menuOpen()
    local pc = gamestate.localController()
    if not pc then return false end
    local ok, open = pcall(function()
        local menu = pc.ActiveFocusMenuUI
        return menu ~= nil and menu:IsValid()
    end)
    return ok and open or false
end

-- In-game popup text (the same one the game uses for item pickups).
function gamestate.notify(text)
    local pc = gamestate.localController()
    if pc then pc:ClientInventoryEvent(text) end
end

local medalCache = {}

-- The game's icon file for the full flex medal has its own name (the purple medal).
local MEDAL_ICON_FILE = { FullFlex = "Opal" }

-- The game draws the Prismatic medal through its rainbow UI material (the one next to the player's
-- name), not the plain texture, which is much paler.
local MEDAL_MATERIAL = { Prismatic = "/Game/UI/Material/M_UI_Prismatic.M_UI_Prismatic" }

local function findOrLoad(path)
    local obj = StaticFindObject(path)
    if not (obj and obj:IsValid()) then
        local ok, loaded = pcall(LoadAsset, path)
        obj = ok and loaded or nil
    end
    if obj and obj:IsValid() then return obj end
    return nil
end

-- The medal icon for a rank: a Texture2D, or for Prismatic a Material (ui/widgets.lua W.setIcon
-- takes either). nil if the game has none.
function gamestate.medal(rank)
    local cached = medalCache[rank]
    if cached and cached:IsValid() then return cached end
    local icon = MEDAL_MATERIAL[rank] and findOrLoad(MEDAL_MATERIAL[rank])
    if not icon then
        local file = MEDAL_ICON_FILE[rank] or rank
        icon = findOrLoad(string.format("/Game/UI/Icon/Medal/T_Icon_Medal_%s.T_Icon_Medal_%s", file, file))
    end
    medalCache[rank] = icon
    return icon
end

return gamestate
