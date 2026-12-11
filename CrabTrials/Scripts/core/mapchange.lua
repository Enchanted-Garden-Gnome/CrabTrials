-- When the map is changing. A portal countdown, a new island type or a new island number (and the
-- very first poll) start a change; it ends on the first poll with none of those once the island is
-- up (StartedIsland / ClearedIsland / WaitingToStart). main.lua takes our widgets down at "start"
-- and pauses item checks until "end".
local mapchange = {}

local Detector = {}
Detector.__index = Detector

local UP = { StartedIsland = true, ClearedIsland = true, WaitingToStart = true }

function mapchange.new()
    return setmetatable({ changing = false, lastType = nil, lastIsland = nil }, Detector)
end

-- "start" | "end" | nil
function Detector:update(state)
    local moving = state.matchState == "PortalCountdown" or state.islandType ~= self.lastType
        or state.island ~= self.lastIsland
    self.lastType, self.lastIsland = state.islandType, state.island
    if moving and not self.changing then
        self.changing = true
        return "start"
    elseif self.changing and not moving and UP[state.matchState] then
        self.changing = false
        return "end"
    end
    return nil
end

return mapchange
