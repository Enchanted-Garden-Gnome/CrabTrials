--[[
    Per-poll callbacks for challenges that need to look at the game while a run is on
    (e.g. Teflon's damage meter). main.lua calls watchers:run(state) on every poll of a run.
      ctx.services.watch:add(ctx.challenge.id, function(state) ... end)   -- in activate
      ctx.services.watch:remove(ctx.challenge.id)                          -- in deactivate
    A watcher that returns true is done and removed. Errors are caught and logged
    (the first few per watcher only, so a broken one can't flood the log).
--]]
local Watchers = {}
Watchers.__index = Watchers

local watchers = {}

local MAX_ERROR_LOGS = 3

function watchers.new(log)
    return setmetatable({ list = {}, log = log or function() end }, Watchers)
end

function Watchers:add(owner, fn)
    self:remove(owner)
    self.list[#self.list + 1] = { owner = owner, fn = fn, errors = 0 }
end

function Watchers:remove(owner)
    for i = #self.list, 1, -1 do
        if self.list[i].owner == owner then table.remove(self.list, i) end
    end
end

function Watchers:isEmpty()
    return #self.list == 0
end

function Watchers:run(state)
    -- Copy first: watchers may add or remove watchers while running.
    local snapshot = {}
    for i, w in ipairs(self.list) do snapshot[i] = w end
    for _, w in ipairs(snapshot) do
        local still = false
        for _, cur in ipairs(self.list) do
            if cur == w then still = true break end
        end
        if still then
            local ok, result = pcall(w.fn, state)
            if not ok then
                w.errors = w.errors + 1
                if w.errors <= MAX_ERROR_LOGS then
                    self.log(string.format("watcher %s failed: %s", tostring(w.owner), tostring(result)))
                end
            elseif result == true then
                for i = #self.list, 1, -1 do
                    if self.list[i] == w then table.remove(self.list, i) end
                end
            end
        end
    end
end

return watchers
