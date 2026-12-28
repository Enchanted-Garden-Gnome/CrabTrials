--[[
    Damage budget for a run (Teflon). Fed the game's DamageTaken counter (ACrabPS.DamageTaken)
    on every poll; says how much is left and when the player must be killed.

    Where counting starts:
      - New run: from the counter's value when the run starts (in case the game hasn't reset
        it yet). If the counter later drops below that (the game reset it for the new run),
        counting restarts from 0.
      - Continued run: from 0. The game restores DamageTaken from its auto-save, so the counter
        already holds the damage of the earlier islands. (The auto-save is made at island start,
        so damage taken on an island you quit in the middle of is forgotten, like the game itself
        forgets that island. If the game ever stops restoring the counter, a continued run simply
        gets a fresh budget - lenient, never unfair.)

    Only damage to your health counts. The game's counter includes what armor plates absorbed, so
    every armor hit is noted (hit) as { damage = the counter after it, total = all armor damage so
    far }: the latest note at or below a counter value says how much of that value was armor. The
    notes live in the table given to start, which is saved with the run - a continued run can go
    back several islands, and the restored counter still finds the right note.

    Over the limit (taken > limit): kill = true on that poll, then again every retryPolls polls
    while the player is still alive, so a kill that didn't take (or a revive) is retried.
--]]
local Limit = {}
Limit.__index = Limit

local damagelimit = {}

function damagelimit.new(limit, retryPolls)
    return setmetatable({ limit = limit, retry = retryPolls or 4, baseline = 0, taken = 0,
        doomed = false, sinceKill = 0, last = 0, armor = {} }, Limit)
end

-- keep (optional): a table saved with the run, for the armor notes.
function Limit:start(isNew, current, keep)
    self.baseline = (isNew and tonumber(current)) or 0
    self.last = tonumber(current) or 0
    local notes = {}
    if not isNew and keep and type(keep.armor) == "table" then
        for _, n in ipairs(keep.armor) do
            if type(n) == "table" and tonumber(n.damage) and tonumber(n.total) then notes[#notes + 1] = n end
        end
    end
    self.armor = notes
    if keep then keep.armor = notes end
    self.taken = 0
    self.doomed = false
    self.sinceKill = 0
end

-- How much of this counter value was absorbed by armor.
function Limit:armorAt(current)
    for i = #self.armor, 1, -1 do
        if self.armor[i].damage <= current then return self.armor[i].total end
    end
    return 0
end

-- A hit was taken: current is the game's counter after it, armor whether a plate absorbed it.
function Limit:hit(current, armor)
    current = tonumber(current)
    if not current then return end
    local before = self.last <= current and self.last or 0   -- (lower: the game reset it)
    self.last = current
    -- Notes from beyond this point are from before the run was continued further back.
    while #self.armor > 0 and self.armor[#self.armor].damage > before do table.remove(self.armor) end
    if armor then
        self.armor[#self.armor + 1] = { damage = current, total = self:armorAt(before) + current - before }
    end
end

-- current: the game's counter (nil if unreadable); dead: is the player eliminated right now.
-- Returns { taken, left, doomed, kill }.
function Limit:observe(current, dead)
    local kill = false
    current = tonumber(current)
    if current then
        if current < self.baseline then self.baseline = 0 end
        self.last = current
        self.taken = current - self.baseline - self:armorAt(current)
        if self.taken > self.limit and not self.doomed then
            self.doomed = true
            self.sinceKill = 0
            kill = true
        elseif self.doomed and not dead then
            self.sinceKill = self.sinceKill + 1
            kill = self.sinceKill % self.retry == 0
        end
    end
    local left = self.limit - self.taken
    if left < 0 then left = 0 end
    return { taken = self.taken, left = left, doomed = self.doomed, kill = kill }
end

return damagelimit
