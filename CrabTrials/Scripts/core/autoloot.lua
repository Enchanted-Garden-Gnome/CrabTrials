--[[
    The game's auto-loot choice, measured in the game (Dec 2026, 14-island runs plus crafted chests).
    It also loots every item on the ground that's yours (drops from enemies and rocks; not the ones
    you dropped yourself): all that fit are taken, the rest is salvaged.
    For each reward chest (Secret Chests are skipped) auto-loot takes OR salvages exactly one item:
      1. An item "fits" if there's a free slot for its type, or you already own it (it levels up
         and needs no slot). Consumables always fit; relics fit unless you already have that relic or have 10.
      2. If any item fits: take the rarest item that fits (fit beats rarity); equal rarity -> the
         first in the chest.
      3. If nothing fits: salvage the rarest item; equal rarity -> the first in the chest.
      4. Greed items are never taken, and rank below Epic when salvaging (lowest here: never seen
         next to a Common). An item you own at the maximum level (255) doesn't fit, even with free
         slots. With Faulty Chests the leftovers stay and the same rule repeats until the chest is
         empty (game/world.lua does the repeating).
    Crab Trials applies the same choice, but only among items the challenges allow: an item you may
    not take can't be taken, and a locked item can't be salvaged either.

    choose(items, inv, verdictOf) -> "take" | "salvage" | nil, index
      items: { { name, category, rarity }, ... } in chest order
      inv:   { owned = { [name] = true }, levels = { [name] = level }, free = { WeaponMod = n, AbilityMod = n, MeleeMod = n, Perk = n } }
      verdictOf(i) -> "allowed" | "salvage" | "locked"

    due(seen, chests, now) -> whether to run auto-loot now (Button-Masher; called every tick after a clear)
      seen:   what earlier calls noted, {} at first and for every new island
      chests: { { key, unopened, offers }, ... } (offers: an open chest that still has items,
              or an item on the ground)
--]]
local autoloot = {}

local RANK = { Greed = 0, Common = 1, Epic = 2, Legendary = 3 }
autoloot.MAX_LEVEL = 255
autoloot.MAX_RELICS = 10
local SLOTTED = { WeaponMod = true, AbilityMod = true, MeleeMod = true, Perk = true }
local ALWAYS_FITS = { Relic = true, Consumable = true }

function autoloot.fits(item, inv)
    if item.rarity == "Greed" then return false end
    local owned = inv.owned and inv.owned[item.name]
    if owned and ((inv.levels or {})[item.name] or 0) >= autoloot.MAX_LEVEL then return false end
    if item.category == "Relic" then
        -- relics don't stack, and the game stops at 10 (both seen in-game: the take just fails)
        return not owned and (((inv.free or {}).Relic) or 1) > 0
    end
    if ALWAYS_FITS[item.category] then return true end
    if not SLOTTED[item.category] then return false end   -- weapons / abilities / melees: not seen in chests
    if owned then return true end
    return ((inv.free or {})[item.category] or 0) > 0
end

-- Index of the rarest item that passes ok(i); first wins on equal rarity.
local function best(items, ok)
    local pick, pickRank = nil, -1
    for i, item in ipairs(items) do
        if ok(i) then
            local r = RANK[item.rarity] or 0
            if r > pickRank then pick, pickRank = i, r end
        end
    end
    return pick
end

function autoloot.choose(items, inv, verdictOf)
    verdictOf = verdictOf or function() return "allowed" end
    local take = best(items, function(i) return verdictOf(i) == "allowed" and autoloot.fits(items[i], inv) end)
    if take then return "take", take end
    local salvage = best(items, function(i) return verdictOf(i) ~= "locked" end)
    if salvage then return "salvage", salvage end
    return nil, nil
end

-- Each chest (or item) is looted once, as soon as it's there; a chest that stays shut is tried again.
local RETRY_SECONDS, MAX_TRIES = 1, 5

function autoloot.due(seen, chests, now)
    local due, here = false, {}
    for _, c in ipairs(chests) do
        here[c.key] = true
        local s = seen[c.key]
        if not s then
            seen[c.key] = { tries = 1, at = now }
            due = due or c.unopened or c.offers or false
        elseif c.unopened and s.tries < MAX_TRIES and now - s.at >= RETRY_SECONDS then
            s.tries, s.at = s.tries + 1, now
            due = true
        end
    end
    for key in pairs(seen) do if not here[key] then seen[key] = nil end end   -- a new item can reuse its address
    return due
end

return autoloot
