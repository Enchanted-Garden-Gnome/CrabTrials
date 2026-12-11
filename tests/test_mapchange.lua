-- core/mapchange.lua: when the map is changing (our widgets come down, item checks pause).
local t = require("lib.t")
local mapchange = require("core.mapchange")
local S = require("lib.fixtures").S

local function run(states)
    local d, out = mapchange.new(), {}
    for i, s in ipairs(states) do out[i] = d:update(s) or "-" end
    return out, d
end

t.test("mapchange: the first poll, a portal countdown or a new island starts a change; a quiet poll ends it", function()
    local out = run({
        S("Lobby", "WaitingToStart", 0, "Gold"),   -- first poll: start
        S("Lobby", "WaitingToStart", 0, "Gold"),   -- nothing changed and the island is up: end
        S("Lobby", "PortalCountdown", 0, "Gold"),  -- countdown: start
        S("Arena", "StartedIsland", 1, "Gold"),    -- still changing (new island type)
        S("Arena", "StartedIsland", 1, "Gold"),    -- end
        S("Arena", "ClearedIsland", 1, "Gold"),    -- nothing
        S("Arena", "PortalCountdown", 1, "Gold"),  -- start
        S("Arena", "PortalCountdown", 1, "Gold"),  -- still counting down
        S("Arena", "StartedIsland", 2, "Gold"),    -- new number: still changing
        S("Arena", "StartedIsland", 2, "Gold"),    -- end
    })
    t.eq(out, { "start", "end", "start", "-", "end", "-", "start", "-", "-", "end" })
end)

t.test("mapchange: a change ends only once the island is up", function()
    local out, d = run({
        S("Arena", "StartedIsland", 1, "Gold"),
        S("Arena", "PortalCountdown", 1, "Gold"),
        S("Arena", "WaitingForPlayers", 2, "Gold"),
        S("Arena", "WaitingForPlayers", 2, "Gold"),   -- quiet, but not up yet
    })
    t.eq(out, { "start", "-", "-", "-" })
    t.eq(d.changing, true)
end)

return t.run()
