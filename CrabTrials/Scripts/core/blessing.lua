--[[
    Portal blessings (Death Wish). A portal's blessing is PortalInfo.Blessing (ECrabBlessing); the
    island you go to through it gets that blessing, shown on the portal prompt and the island's
    challenge panel (measured in game, Dec 2026). Death Wish: "Get a bonus legendary chest but an
    elite enemy and 10 random challenge modifiers are active on this island".

    shouldBless(dest, inLobby) -> bool: whether a portal to dest (ECrabIslandType name) gets it.
      In the lobby only the New Run portal (so island 1 has it too); in a run every portal except
      shops and the ones that leave the run.

    The Death Wish challenge takes the blessing's bonus Legendary chest away again: after a Death
    Wish island is cleared, one Legendary chest is locked (a boss's own Legendary chest stays open).
    givesBonusChest(islandType) -> bool: the game gives the bonus there (seen on Arena, Horde,
      Demolition, Elite and Boss; a Gauntlet, started and ended by hand, gives only its wave
      reward, the same with or without Death Wish).
    bonusChest(classNames) -> index of the chest to take away (the first Legendary one) or nil.
--]]
local blessing = {}

blessing.DEATH_WISH = 6   -- ECrabBlessing: None, Flawless, Rush, Bountiful, Gilded, Forged, DeathWish, ...

local NEVER = { Shop = true, Lobby = true, None = true, ContinueRun = true, Arcade = true, Holdout = true }

function blessing.shouldBless(dest, inLobby)
    if dest == nil then return false end
    if inLobby then return dest == "NewRun" end
    return not NEVER[dest]
end

local NO_BONUS = { Gauntlet = true, Shop = true, Lobby = true, None = true }

function blessing.givesBonusChest(islandType)
    return islandType ~= nil and not NO_BONUS[islandType]
end

function blessing.bonusChest(classNames)
    for i, name in ipairs(classNames or {}) do
        if name:find("Legendary", 1, true) then return i end
    end
    return nil
end

return blessing
