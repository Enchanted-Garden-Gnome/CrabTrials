-- Which difficulties each challenge has been completed on, plus stats per difficulty.
-- data shape: { [challengeId] = { [rankName] = true,
--                 stats = { [rankName] = { attempts = n, wins = n, bestIsland = n, bestTime = seconds } } } }
-- (files from before the stats simply have none: they read as 0)
local Records = {}
Records.__index = Records

local records = {}

function records.new(data, ranks)
    local self = setmetatable({ map = data or {}, ranks = ranks, rankIndex = {} }, Records)
    for i, rank in ipairs(ranks) do self.rankIndex[rank] = i end
    return self
end

-- Returns true only when this completion is new. Ranks outside the list are rejected.
function Records:add(id, rank)
    if not self.rankIndex[rank] then return false end
    local entry = self.map[id]
    if entry == nil then
        entry = {}
        self.map[id] = entry
    end
    if entry[rank] then return false end
    entry[rank] = true
    return true
end

local function entryOf(self, id)
    local entry = self.map[id]
    if entry == nil then
        entry = {}
        self.map[id] = entry
    end
    return entry
end

-- The stats table for one challenge on one difficulty (created when write is true).
local function statsOf(self, id, rank, write)
    if not self.rankIndex[rank] then return nil end
    local entry = write and entryOf(self, id) or self.map[id]
    if not entry then return nil end
    if type(entry.stats) ~= "table" then
        if not write then return nil end
        entry.stats = {}
    end
    local s = entry.stats[rank]
    if type(s) ~= "table" then
        if not write then return nil end
        s = {}
        entry.stats[rank] = s
    end
    return s
end

-- A new run on this difficulty started with the challenge on.
function Records:addAttempt(id, rank)
    local s = statsOf(self, id, rank, true)
    if s then s.attempts = (tonumber(s.attempts) or 0) + 1 end
end

-- A run on this difficulty with the challenge on was won (or reached its goal).
function Records:addWin(id, rank)
    local s = statsOf(self, id, rank, true)
    if s then s.wins = (tonumber(s.wins) or 0) + 1 end
end

-- Highest island reached on this difficulty. True when it's a new best.
function Records:noteIsland(id, rank, island)
    island = tonumber(island) or 0
    local old = statsOf(self, id, rank, false)
    if not self.rankIndex[rank] or island <= ((old and tonumber(old.bestIsland)) or 0) then return false end
    statsOf(self, id, rank, true).bestIsland = island
    return true
end

-- Fastest win on this difficulty, in seconds (the game's time taken). True when it's a new best.
function Records:noteWinTime(id, rank, seconds)
    seconds = tonumber(seconds) or 0
    if not self.rankIndex[rank] or seconds <= 0 then return false end
    local old = statsOf(self, id, rank, false)
    local oldTime = old and tonumber(old.bestTime)
    if oldTime and oldTime <= seconds then return false end
    statsOf(self, id, rank, true).bestTime = seconds
    return true
end

-- { attempts, wins, bestIsland (or nil), bestTime (or nil) } for one challenge on one difficulty.
function Records:stats(id, rank)
    local s = statsOf(self, id, rank, false) or {}
    return { attempts = tonumber(s.attempts) or 0, wins = tonumber(s.wins) or 0,
        bestIsland = tonumber(s.bestIsland), bestTime = tonumber(s.bestTime) }
end

function Records:has(id, rank)
    local entry = self.map[id]
    return entry ~= nil and entry[rank] == true
end

-- Highest completed rank, or nil if never completed.
function Records:best(id)
    local entry = self.map[id]
    if not entry then return nil end
    for i = #self.ranks, 1, -1 do
        if entry[self.ranks[i]] then return self.ranks[i] end
    end
    return nil
end

function Records:countCompleted(ids)
    local n = 0
    for _, id in ipairs(ids) do
        if self:best(id) then n = n + 1 end
    end
    return n
end

function Records:data()
    return self.map
end

return records
