--[[
    Run-start loadout ("Your loadout is set to W when the run starts").
    Challenges ask for what they need in activate (new runs only) and release it in deactivate:
      ctx.services.equip:want(ctx.challenge.id, ctx.challenge.name, {
          announce = "loadout",                        -- optional: chat shows the whole loadout
          slots = { weapon = rule, ability = rule, melee = rule },   -- see core/loadoutplan.lua
      })
      ctx.services.equip:release(ctx.challenge.id)
    main.lua calls job:tick(state) on every poll. On the first tick after wants arrive (all
    whole-run challenges activate in the same poll, so their wants are combined) the job
    works out the loadout, equips it once and announces it. Then, until island 1 has started,
    it checks the loadout is still what it set and equips it again if the game put the old one
    back (a few tries at most).

    game = { current() -> {weapon, ability, melee}, candidates(slot) -> {entry...},
             equip(target) }   (game/loadout.lua; errors are caught and logged)
--]]
local plan = require("core.loadoutplan")

local Job = {}
Job.__index = Job

local loadoutjob = {}

function loadoutjob.new(opts)
    return setmetatable({
        game = opts.game,
        log = opts.log or function() end,
        notify = opts.notify or function() end,
        rng = opts.rng or function(n) return math.random(n) end,
        maxWaitTicks = opts.maxWaitTicks or 20,
        maxAttempts = opts.maxAttempts or 6,
        wants = {},
        state = "idle",   -- idle | resolve | verify | done
        waited = 0,
        attempts = 0,
        target = nil,
    }, Job)
end

function Job:phase() return self.state end

function Job:want(owner, label, spec)
    self:release(owner)
    self.wants[#self.wants + 1] = { owner = owner, label = label, slots = spec.slots or {}, announce = spec.announce }
    self.state = "resolve"
    self.waited = 0
end

function Job:release(owner)
    for i = #self.wants, 1, -1 do
        if self.wants[i].owner == owner then table.remove(self.wants, i) end
    end
    if #self.wants == 0 then
        self.state = "idle"
        self.target = nil
    end
end

function Job:call(what, ...)
    local ok, result = pcall(self.game[what], ...)
    if not ok then
        self.log(string.format("loadout: %s failed: %s", what, tostring(result)))
        return nil, false
    end
    return result, true
end

local function islandStarted(state)
    return state.matchState == "StartedIsland" and (tonumber(state.island) or 0) >= 1
end

function Job:equip()
    self.attempts = self.attempts + 1
    local _, ok = self:call("equip", self.target)
    return ok
end

function Job:resolve()
    local current = self:call("current") or {}
    local candidates, missing = {}, false
    for _, slot in ipairs(plan.SLOTS) do
        local needed = false
        for _, w in ipairs(self.wants) do
            if w.slots[slot] then needed = true end
        end
        candidates[slot] = (self:call("candidates", slot)) or {}
        if needed and #candidates[slot] == 0 then missing = true end
    end
    if missing and self.waited < self.maxWaitTicks then
        self.waited = self.waited + 1
        return
    end

    local result = plan.resolve(current, candidates, self.wants, self.rng)
    for _, p in ipairs(result.problems) do
        if p.kind == "conflict" then
            local msg = string.format("%s and %s want different %ss - %s wins", table.concat(p.kept, ", "),
                table.concat(p.labels, ", "), p.slot, p.kept[1])
            self.log("loadout: " .. msg)
            self.notify(msg)
        else
            self.log(string.format("loadout: no %s allowed by %s - keeping %s", p.slot, table.concat(p.labels, ", "),
                current[p.slot] and current[p.slot].name or "the current one"))
        end
    end
    self.target = result.target
    self.attempts = 0
    if #result.changes == 0 then
        self.log("loadout: already fits the challenges (" .. plan.describe(current) .. ")")
    else
        for _, c in ipairs(result.changes) do
            self.log(string.format("loadout: %s %s -> %s (%s)", c.slot, c.from and c.from.name or "?", c.to.name, c.label))
        end
        self:equip()
    end
    local whole = {}
    for _, w in ipairs(self.wants) do
        if w.announce == "loadout" then
            whole[w.label] = true
            self.notify(w.label .. ": " .. plan.describe(result.target))
        end
    end
    for _, line in ipairs(plan.announcements(result.changes, whole)) do self.notify(line) end
    self.state = (#result.changes == 0) and "done" or "verify"
end

function Job:verify(state)
    local current = self:call("current")
    if current and plan.same(current, self.target) then
        if islandStarted(state) then
            self.state = "done"
            self.log("loadout confirmed: " .. plan.describe(current))
        end
        return
    end
    if self.attempts >= self.maxAttempts then
        self.state = "done"
        self.log(string.format("loadout: gave up after %d tries - wanted %s, have %s", self.attempts,
            plan.describe(self.target), current and plan.describe(current) or "unreadable"))
        return
    end
    self.log(string.format("loadout: the game changed it to %s - equipping again",
        current and plan.describe(current) or "unreadable"))
    self:equip()
end

function Job:tick(state)
    if self.state == "resolve" then
        self:resolve()
    elseif self.state == "verify" then
        self:verify(state or {})
    end
end

return loadoutjob
