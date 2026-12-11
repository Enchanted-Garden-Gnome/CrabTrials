-- Queue for on-screen popups: shows each pushed item for `durationMs`, one at a time.
local Queue = {}
Queue.__index = Queue

local toastqueue = {}

function toastqueue.new(durationMs)
    return setmetatable({ duration = durationMs, items = {}, shown = nil, left = 0 }, Queue)
end

function Queue:push(item)
    self.items[#self.items + 1] = item
end

function Queue:current()
    return self.shown
end

-- Advances time; returns true when the shown item changed (so the widget must redraw).
function Queue:tick(dtMs)
    local before = self.shown
    if self.shown ~= nil then
        self.left = self.left - dtMs
        if self.left <= 0 then self.shown = nil end
    end
    if self.shown == nil and #self.items > 0 then
        self.shown = table.remove(self.items, 1)
        self.left = self.duration
    end
    return before ~= self.shown
end

return toastqueue
