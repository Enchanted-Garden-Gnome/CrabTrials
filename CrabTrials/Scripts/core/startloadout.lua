--[[
    A challenge's declared starting loadout:

      loadout = {
          weapon = { allow = function(entry) return entry.name == "Minigun" end, reason = "Minigun only" },
          need = "equip the Minigun to start the run",       -- or function(bad) -> text
      }

    Slots: weapon, ability, melee. entry = { name, speed? } (speed: weapons, when the game has it).
    From one declaration the session makes:
      - the start requirement (New Run stays locked, the menu shows need in red);
      - a pickup lock for the run: items of that slot that allow rejects are locked with reason
        (lockPickups = false on a slot turns this off - Teflon only bans the start);
      - "can't be combined" with every challenge that has rerollsLoadout = true (Lady Luck).
    A slot that can't be read (no player yet, unknown speed) never blocks: allow decides with what
    is known, and a missing entry passes.
--]]
local startloadout = {}

startloadout.SLOTS = { weapon = "Weapon", ability = "Ability", melee = "Melee" }
local ORDER = { "weapon", "ability", "melee" }

function startloadout.validate(spec)
    if type(spec) ~= "table" then return "must be a table" end
    local any = false
    for key, slot in pairs(spec) do
        if key ~= "need" then
            if not startloadout.SLOTS[key] then return "unknown slot " .. tostring(key) .. " (weapon, ability or melee)" end
            if type(slot) ~= "table" or type(slot.allow) ~= "function" then return key .. ".allow must be a function" end
            if slot.reason ~= nil and type(slot.reason) ~= "string" then return key .. ".reason must be a string" end
            any = true
        end
    end
    if not any then return "needs at least one slot" end
    if type(spec.need) ~= "string" and type(spec.need) ~= "function" then return "need must be text or a function" end
    return nil
end

-- What's wrong with the current loadout, or nil. The text has no challenge name in front.
function startloadout.blocker(spec, current)
    if not current then return nil end
    local bad, any = {}, false
    for _, slot in ipairs(ORDER) do
        local rule, entry = spec[slot], current[slot]
        if rule and entry and not rule.allow(entry) then
            bad[slot] = entry
            any = true
        end
    end
    if not any then return nil end
    if type(spec.need) == "function" then return spec.need(bad) end
    return spec.need
end

-- The run's pickup lock (an itemrules rule), or nil when no slot locks pickups.
-- candidatesBySlot: { [slot] = { { name, speed }, ... } } - only used to look up what allow needs.
function startloadout.itemRule(spec, candidatesBySlot)
    local byCategory = {}
    local any = false
    for slot, category in pairs(startloadout.SLOTS) do
        local rule = spec[slot]
        if rule and rule.lockPickups ~= false then
            local known = {}
            for _, e in ipairs((candidatesBySlot or {})[slot] or {}) do known[e.name] = e end
            byCategory[category] = { rule = rule, known = known }
            any = true
        end
    end
    if not any then return nil end
    return function(item)
        local s = byCategory[item.category]
        if not s then return nil end
        local known = s.known[item.name]
        local entry = { name = item.name, speed = known and known.speed }
        if s.rule.allow(entry) then return nil end
        return "locked", s.rule.reason
    end
end

return startloadout
