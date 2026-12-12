--[[
    Which of the player's damage sources ("weapon", "melee", "ability") are currently blocked.
    Challenges call block/unblock from activate/deactivate. Counts are kept per source, so
    two challenges blocking the same source don't undo each other.
    Only hits on enemies are ever blocked - damage the player takes is never touched.
--]]
local Blocklist = {}
Blocklist.__index = Blocklist

local blocklist = {}

-- damageTypes: { source = { "ECrabDamageType name", ... } }  (config.DamageTypes)
-- onChange (optional): fn(source, blocked) called when a source switches on or off
function blocklist.new(damageTypes, onChange)
    local self = setmetatable({
        counts = {},          -- [source] = number of active blocks
        strict = {},          -- [source] = blocks that ignore the shield exception
        onlyShieldedLeft = false,
        sourceOfType = {},
        onChange = onChange,
    }, Blocklist)
    for source, typeNames in pairs(damageTypes) do
        self.counts[source] = 0
        self.strict[source] = 0
        for _, typeName in ipairs(typeNames) do self.sourceOfType[typeName] = source end
    end
    return self
end

-- True when enemies remain and every one of them is shielded. enemies = { { shielded = bool }, ... }
function blocklist.onlyShielded(enemies)
    if #enemies == 0 then return false end
    for _, e in ipairs(enemies) do
        if not e.shielded then return false end
    end
    return true
end

local function check(self, source)
    if self.counts[source] == nil then error("unknown damage source: " .. tostring(source), 3) end
end

function Blocklist:isBlocked(source)
    local count = self.counts[source] or 0
    if count == 0 then return false end
    -- Blocks made with exceptWhenOnlyShielded step aside while only shielded enemies are left.
    return self.strict[source] > 0 or not self.onlyShieldedLeft
end

-- Runs fn, then reports any source whose blocked state changed. Returns true if `watch` changed.
-- Does this projectile belong to a blocked source? p = { weaponMods = n, abilityMods = n,
-- fromWeapon = bool, fromAbility = bool } - a projectile carries the mods of what fired it (the gun's
-- weapon mods, the ability's ability mods), and the mods' own projectiles (bubbles, sparks) carry them
-- too. A projectile with neither (a perk's) is never blocked.
function Blocklist:blocksProjectile(p)
    if ((p.weaponMods or 0) > 0 or p.fromWeapon) and self:isBlocked("weapon") then return true end
    if ((p.abilityMods or 0) > 0 or p.fromAbility) and self:isBlocked("ability") then return true end
    return false
end

-- No source blocked by anyone.
function Blocklist:isClear()
    for _, count in pairs(self.counts) do if count > 0 then return false end end
    return true
end

function Blocklist:tracked(watch, fn)
    local before = {}
    for source in pairs(self.counts) do before[source] = self:isBlocked(source) end
    fn()
    local watchedChanged = false
    for source in pairs(self.counts) do
        local now = self:isBlocked(source)
        if now ~= before[source] then
            if source == watch then watchedChanged = true end
            if self.onChange then self.onChange(source, now) end
        end
    end
    return watchedChanged
end

-- opts.exceptWhenOnlyShielded: allow this source again while every enemy left is shielded.
-- Returns true if this call switched the source from allowed to blocked.
function Blocklist:block(source, opts)
    check(self, source)
    local strict = not (opts and opts.exceptWhenOnlyShielded)
    return self:tracked(source, function()
        self.counts[source] = self.counts[source] + 1
        if strict then self.strict[source] = self.strict[source] + 1 end
    end)
end

-- Pass the same opts that were given to block. Returns true if the source became allowed.
function Blocklist:unblock(source, opts)
    check(self, source)
    if self.counts[source] == 0 then return false end
    local strict = not (opts and opts.exceptWhenOnlyShielded)
    return self:tracked(source, function()
        self.counts[source] = self.counts[source] - 1
        if strict and self.strict[source] > 0 then self.strict[source] = self.strict[source] - 1 end
        if self.strict[source] > self.counts[source] then self.strict[source] = self.counts[source] end
    end)
end

-- Does any active block want to know about shields? (Lets the game skip the enemy scan.)
function Blocklist:wantsShieldInfo()
    for source, count in pairs(self.counts) do
        if count > self.strict[source] then return true end
    end
    return false
end

-- Fed by the game: are only shielded enemies left on the island?
function Blocklist:setOnlyShieldedLeft(value)
    value = value and true or false
    if value == self.onlyShieldedLeft then return end
    self:tracked(nil, function() self.onlyShieldedLeft = value end)
end

-- Should a hit of this ECrabDamageType name be zeroed?
function Blocklist:blocksHit(typeName, onEnemy)
    if not onEnemy then return false end
    local source = self.sourceOfType[typeName]
    return source ~= nil and self:isBlocked(source)
end

-- Unblocks everything; returns the sources that were blocked.
function Blocklist:clear()
    local changed = {}
    for source in pairs(self.counts) do
        if self:isBlocked(source) then changed[#changed + 1] = source end
    end
    self:tracked(nil, function()
        for source in pairs(self.counts) do
            self.counts[source] = 0
            self.strict[source] = 0
        end
    end)
    return changed
end

return blocklist
