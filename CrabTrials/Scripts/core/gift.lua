--[[
    Items a challenge hands you: given when it's switched on in the lobby, taken back when it's
    switched off (only what it gave - what you already had stays), topped up on a new run.

      local hoard = gift.new { kind = "relic", names = config.DragonsHoard.Relics }
      onSwitch = function(ctx, on) return hoard:switch(ctx, on) end,
      activate = function(ctx)
          if ctx.run.isNew and island <= 1 then hoard:topUp(ctx) end
          hoard:forget()   -- whatever it gave belongs to the run now
      end,
    (A challenge with lobby = true also activates in the lobby: forget only when not ctx.run.lobby.)

    kind: "weaponMod" | "perk" | "relic" (uses ctx.services.loadout). Optional texts:
      noRoom(challengeName, missingNames) -> chat text when switching on doesn't fit
      gotText(challengeName, gotNames)    -> chat text after giving
--]]
local gift = {}

local KINDS = {
    weaponMod = { list = "weaponMods", free = "freeWeaponModSlots", give = "giveWeaponMod", remove = "removeWeaponMod",
        slot = "weapon mod" },
    perk = { list = "perks", free = "freePerkSlots", give = "givePerk", remove = "removePerk", slot = "perk" },
    relic = { list = "relics", free = "freeRelicSlots", give = "giveRelic", remove = "removeRelic", slot = "relic" },
}

local Gift = {}
Gift.__index = Gift

-- "A", "A and B", "A, B and C"
local function andList(names)
    if #names <= 1 then return names[1] or "" end
    return table.concat(names, ", ", 1, #names - 1) .. " and " .. names[#names]
end

function gift.new(opts)
    local kind = KINDS[opts.kind]
    if not kind then error("gift: unknown kind " .. tostring(opts.kind) .. " (weaponMod, perk or relic)", 2) end
    return setmetatable({
        kind = kind,
        names = opts.names,
        noRoom = opts.noRoom or function(name, missing)
            return string.format("%s needs %d free %s slots for %s", name, #missing, kind.slot, andList(missing))
        end,
        gotText = opts.gotText or function(name, got) return string.format("%s: you got %s", name, andList(got)) end,
        given = {},
    }, Gift)
end

function Gift:missing(loadout)
    local have = {}
    for _, x in ipairs(loadout[self.kind.list](loadout) or {}) do have[x.name] = true end
    local out = {}
    for _, name in ipairs(self.names) do
        if not have[name] then out[#out + 1] = name end
    end
    return out
end

local function takeBack(self, ctx)
    local loadout, name = ctx.services.loadout, ctx.challenge.name
    for item in pairs(self.given) do
        loadout[self.kind.remove](loadout, item)
        ctx.log(string.format("%s: took back %s", name, item))
    end
    self.given = {}
end

-- For onSwitch. On: give everything missing, or nothing (no room, or the game refused one). Off:
-- take back what it gave. Returns false to keep the switch off.
-- On again while already on (a freshly loaded lobby map, core/session.lua): what it gave earlier and
-- you still hold stays its own (switching off takes it back); what went missing is given again.
function Gift:switch(ctx, on)
    if not on then
        takeBack(self, ctx)
        return true
    end
    local loadout, name = ctx.services.loadout, ctx.challenge.name
    local held = {}
    for _, x in ipairs(loadout[self.kind.list](loadout) or {}) do held[x.name] = true end
    local stillGiven = {}
    for item in pairs(self.given) do
        if held[item] then stillGiven[item] = true end
    end
    self.given = stillGiven
    local missing = self:missing(loadout)
    if #missing == 0 then return true end
    if loadout[self.kind.free](loadout) < #missing then
        ctx.notify(self.noRoom(name, missing))
        return false
    end
    for _, item in ipairs(missing) do
        if loadout[self.kind.give](loadout, item) then
            self.given[item] = true
        else
            ctx.log(string.format("%s: couldn't give %s - switch stays off", name, item))
            ctx.notify(string.format("%s: couldn't give you %s", name, item))
            takeBack(self, ctx)
            return false
        end
    end
    ctx.log(string.format("%s: gave %s", name, table.concat(missing, ", ")))
    ctx.notify(self.gotText(name, missing))
    return true
end

-- A new run: give what's missing and fits, and say what didn't fit.
function Gift:topUp(ctx)
    local loadout, name = ctx.services.loadout, ctx.challenge.name
    local got, noRoom = {}, {}
    for _, item in ipairs(self:missing(loadout)) do
        if loadout[self.kind.free](loadout) > 0 and loadout[self.kind.give](loadout, item) then
            got[#got + 1] = item
        else
            noRoom[#noRoom + 1] = item
        end
    end
    if #got > 0 then
        ctx.log(string.format("%s: gave %s at run start", name, table.concat(got, ", ")))
        ctx.notify(self.gotText(name, got))
    end
    if #noRoom > 0 then
        ctx.notify(string.format("%s: no free %s slot for %s", name, self.kind.slot, andList(noRoom)))
    end
end

-- What it gave now belongs to the run: switching off later keeps it.
function Gift:forget()
    self.given = {}
end

return gift
