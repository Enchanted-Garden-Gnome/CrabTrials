--[[
    services.randomizer: uses the game's own Randomizer totem for the player (the Randomizer
    challenge). A Random totem (BP_Totem_Random) is spawned just below the player and used through
    the player's own interact, exactly as if they had walked up to it: the game rerolls every mod,
    perk and relic (the weapon, ability and melee stay), the totem explodes, and it costs nothing.
    Measured in the game: a spawned one costs 0 and works at that distance; a used one does nothing.
    The mod's own locks don't apply to this one use (game/world.lua useAsMod), so challenges that
    lock totems don't stop it.

      randomizer:trigger() -> true once the totem was used, false if the game isn't ready (no player
                              yet, or the totem couldn't be found); the caller tries again later.
--]]
local randomizer = {}
local Randomizer = {}
Randomizer.__index = Randomizer

local PACKAGE = "/Game/Blueprint/Totem/BP_Totem_Random"
local CLASS = PACKAGE .. ".BP_Totem_Random_C"
local BELOW = 500   -- spawned this far below the player: out of the way and out of sight

local function valid(o) return o ~= nil and o:IsValid() end

-- deps: { gamestate, log, world (game/world.lua) }
function randomizer.new(deps)
    return setmetatable({ gamestate = deps.gamestate, log = deps.log, world = deps.world, warned = false }, Randomizer)
end

function Randomizer:totemClass()
    local cls = StaticFindObject(CLASS)
    if not valid(cls) then
        pcall(LoadAsset, PACKAGE)
        cls = StaticFindObject(CLASS)
    end
    return valid(cls) and cls or nil
end

local RETRY_SECONDS = 2   -- after a failed use, before trying again

function Randomizer:trigger()
    if self.retryAt and os.clock() < self.retryAt then return false end
    local pawn = self.gamestate.localPlayer()
    if not valid(pawn) then return false end
    local cls = self:totemClass()
    if not cls then
        if not self.warned then self.log("Randomizer: the game's Random totem (" .. CLASS .. ") wasn't found") end
        self.warned = true
        return false
    end
    local l = pawn:K2_GetActorLocation()
    local transform = { Rotation = { X = 0, Y = 0, Z = 0, W = 1 },
        Translation = { X = l.X, Y = l.Y, Z = l.Z - BELOW }, Scale3D = { X = 1, Y = 1, Z = 1 } }
    local statics = StaticFindObject("/Script/Engine.Default__GameplayStatics")
    -- 1 = always spawn, even where it overlaps something
    local totem = statics:BeginDeferredActorSpawnFromClass(pawn, cls, transform, 1, nil)
    if not valid(totem) then return false end
    statics:FinishSpawningActor(totem, transform)
    self.world:useAsMod(pawn, totem)
    local used = totem.bIsExploded == true
    if used then
        self.retryAt = nil
        self.log("Randomizer: used a Random totem")
    else
        self.retryAt = os.clock() + RETRY_SECONDS
        self.log("Randomizer: the Random totem didn't go off; trying again shortly")
        pcall(function() totem:K2_DestroyActor() end)
    end
    return used
end

return randomizer
