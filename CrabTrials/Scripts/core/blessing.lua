--[[
    Portal blessings (Death Wish). A portal's blessing is PortalInfo.Blessing (ECrabBlessing); the
    island you go to through it gets that blessing, shown on the portal prompt and the island's
    challenge panel (measured in game, Dec 2026). Death Wish: "Get a bonus legendary chest but an
    elite enemy and 10 random challenge modifiers are active on this island".

    shouldBless(dest, inLobby) -> bool: whether a portal to dest (ECrabIslandType name) gets it.
      In the lobby only the New Run portal (so island 1 has it too); in a run every portal except
      shops and the ones that leave the run.
--]]
local blessing = {}

blessing.DEATH_WISH = 6   -- ECrabBlessing: None, Flawless, Rush, Bountiful, Gilded, Forged, DeathWish, ...

local NEVER = { Shop = true, Lobby = true, None = true, ContinueRun = true, Arcade = true, Holdout = true }

function blessing.shouldBless(dest, inLobby)
    if dest == nil then return false end
    if inLobby then return dest == "NewRun" end
    return not NEVER[dest]
end

return blessing
