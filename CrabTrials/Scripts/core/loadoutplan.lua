--[[
    Works out the run-start loadout from what the switched-on challenges want.

    Items (entries) are plain tables built by game/loadout.lua:
      { key = "<asset full name>", name = "Minigun", unlocked = true, speed = 50000 (weapons) }
    current    = { weapon = entry|nil, ability = entry|nil, melee = entry|nil }
    candidates = { weapon = { entry, ... }, ability = {...}, melee = {...} }
    wants      = { { owner, label, slots = { weapon = rule, ability = rule, melee = rule } }, ... }
      rule = { allow = fn(entry) -> bool   -- optional: which items are allowed
               reroll = true               -- optional: pick at random even if the current one is fine
               unlockedOnly = true }       -- optional: never pick a locked item
    rng(n) returns an integer 1..n.

    Per slot: every rule on it must agree. The current item is kept if all rules allow it
    (and none rerolls). Otherwise a random allowed item is picked, unlocked ones first.
    If the rules can't all be met, the latest challenge's rule is dropped (reported as a conflict).
--]]
local plan = {}

plan.SLOTS = { "weapon", "ability", "melee" }

local function allowedBy(rules)
    return function(x)
        for _, r in ipairs(rules) do
            if r.rule.allow and not r.rule.allow(x) then return false end
            if r.rule.unlockedOnly and not x.unlocked then return false end
        end
        return true
    end
end

local function filter(list, fn)
    local out = {}
    for _, x in ipairs(list or {}) do
        if fn(x) then out[#out + 1] = x end
    end
    return out
end

local function labels(rules)
    local out = {}
    for _, r in ipairs(rules) do out[#out + 1] = r.label end
    return out
end

function plan.resolve(current, candidates, wants, rng)
    local target, changes, problems = {}, {}, {}
    for _, slot in ipairs(plan.SLOTS) do
        local cur = current[slot]
        target[slot] = cur
        local rules = {}
        for _, w in ipairs(wants) do
            local rule = w.slots and w.slots[slot]
            if rule then rules[#rules + 1] = { label = w.label, rule = rule } end
        end
        if #rules > 0 then
            local active = {}
            for i, r in ipairs(rules) do active[i] = r end
            local pool = filter(candidates[slot], allowedBy(active))
            local dropped = {}
            while #pool == 0 and #active > 1 do
                dropped[#dropped + 1] = active[#active].label
                active[#active] = nil
                pool = filter(candidates[slot], allowedBy(active))
            end
            if #pool == 0 then
                problems[#problems + 1] = { slot = slot, kind = "nothing", labels = labels(rules) }
            else
                if #dropped > 0 then
                    problems[#problems + 1] = { slot = slot, kind = "conflict", labels = dropped, kept = labels(active) }
                end
                local reroller
                for _, r in ipairs(active) do
                    if r.rule.reroll then reroller = r break end
                end
                local fits = cur ~= nil and allowedBy(active)(cur)
                if reroller or not fits then
                    local unlocked = filter(pool, function(x) return x.unlocked end)
                    local from = #unlocked > 0 and unlocked or pool
                    local pick = from[rng(#from)]
                    local who = reroller
                    if not who then
                        for _, r in ipairs(active) do
                            if cur == nil or not allowedBy({ r })(cur) then who = r break end
                        end
                    end
                    target[slot] = pick
                    if cur == nil or pick.key ~= cur.key then
                        changes[#changes + 1] = { slot = slot, label = (who or active[1]).label, from = cur, to = pick,
                            reroll = reroller ~= nil }
                    end
                end
            end
        end
    end
    return { target = target, changes = changes, problems = problems }
end

-- Chat lines for the changes, one per challenge, in order of first appearance.
-- skip: set of labels that announce their whole loadout instead.
function plan.announcements(changes, skip)
    local order, parts = {}, {}
    for _, c in ipairs(changes) do
        if not (skip and skip[c.label]) then
            if not parts[c.label] then
                parts[c.label] = {}
                order[#order + 1] = c.label
            end
            local text
            if c.reroll then
                text = c.to.name
            elseif c.from then
                text = c.from.name .. " swapped for " .. c.to.name
            else
                text = c.to.name .. " equipped"
            end
            local list = parts[c.label]
            list[#list + 1] = text
        end
    end
    local out = {}
    for _, label in ipairs(order) do out[#out + 1] = label .. ": " .. table.concat(parts[label], ", ") end
    return out
end

function plan.describe(loadout)
    local names = {}
    for i, slot in ipairs(plan.SLOTS) do
        names[i] = loadout[slot] and loadout[slot].name or "?"
    end
    return table.concat(names, " / ")
end

function plan.same(a, b)
    for _, slot in ipairs(plan.SLOTS) do
        local x, y = a[slot], b[slot]
        if (x and x.key) ~= (y and y.key) then return false end
    end
    return true
end

return plan
