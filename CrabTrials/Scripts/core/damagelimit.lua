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

    Over the limit (taken > limit): kill = true on that poll, then again every retryPolls polls
    while the player is still alive, so a kill that didn't take (or a revive) is retried.
--]]
local Limit = {}
Limit.__index = Limit

local damagelimit = {}

function damagelimit.new(limit, retryPolls)
    return setmetatable({ limit = limit, retry = retryPolls or 4, baseline = 0, taken = 0,
        doomed = false, sinceKill = 0 }, Limit)
end

function Limit:start(isNew, current)
    self.baseline = (isNew and tonumber(current)) or 0
    self.taken = 0
    self.doomed = false
    self.sinceKill = 0
end

-- current: the game's counter (nil if unreadable); dead: is the player eliminated right now.
-- Returns { taken, left, doomed, kill }.
function Limit:observe(current, dead)
    local kill = false
    current = tonumber(current)
    if current then
        if current < self.baseline then self.baseline = 0 end
        self.taken = current - self.baseline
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
