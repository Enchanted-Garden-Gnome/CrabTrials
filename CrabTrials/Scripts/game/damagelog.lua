--[[
    Temporary diagnostic (only when debug_damage_log.txt is in the mod folder): logs every hit the
    player lands (CrabPC:ClientNotifyDamageDealt, after the damage is applied) and every damaging
    actor the player owns (beams, damage areas, projectiles in flight), so we can see which hits
    get past the damage blocks and what dealt them.
--]]
local DamageLog = {}
DamageLog.__index = DamageLog
local damagelog = {}

local function valid(o) return o ~= nil and o:IsValid() end

function damagelog.new(opts)
    return setmetatable({ log = opts.log, gamestate = opts.gamestate, blocklist = opts.blocklist,
        lines = 0, seen = {} }, DamageLog)
end

function DamageLog:say(text)
    self.lines = self.lines + 1
    if self.lines <= 1500 then self.log("damagelog: " .. text) end
end

function DamageLog:info(i)
    return string.format("%s %.1f", self.gamestate.enumName("ECrabDamageType", i.CrabDamageType), i.Damage)
end

function DamageLog:install()
    RegisterHook("/Script/CrabChampions.CrabPC:ClientNotifyDamageDealt", function(_, info)
        pcall(function()
            local i = info:get()
            local target = i.DamagedActor
            local ability = "?"
            pcall(function() ability = self.gamestate.localPlayer().AbilityDA.Name:ToString() end)
            self:say(string.format("HIT %s on %s (ability %s, blocked: weapon %s melee %s ability %s)", self:info(i),
                valid(target) and target:GetClass():GetFName():ToString() or "?", ability,
                tostring(self.blocklist:isBlocked("weapon")), tostring(self.blocklist:isBlocked("melee")),
                tostring(self.blocklist:isBlocked("ability"))))
        end)
    end)
end

-- Called from main's tick: player-owned damaging actors that are new or changed.
function DamageLog:tick()
    local pawn = self.gamestate.localPlayer()
    if not pawn then return end
    local me = pawn:GetAddress()
    for _, cls in ipairs({ "CrabBeam", "CrabDamageArea", "CrabProjectile" }) do
        for _, a in ipairs(FindAllOf(cls) or {}) do
            if valid(a) then
                local owner
                pcall(function() owner = a.OwningC end)
                if not valid(owner) then pcall(function() owner = a.ProjectileInfo.OwningC end) end
                if valid(owner) and owner:GetAddress() == me then
                    local parts = { a:GetClass():GetFName():ToString() }
                    pcall(function() parts[#parts + 1] = "DamageInfo " .. self:info(a.DamageInfo) end)
                    pcall(function() if type(a.Damage) == "number" then parts[#parts + 1] = "Damage " .. a.Damage end end)
                    pcall(function() parts[#parts + 1] = "Explosion " .. self:info(a.ExplosionDamageInfo) end)
                    pcall(function() parts[#parts + 1] = "Proximity " .. self:info(a.ProximityDamageInfo) end)
                    pcall(function() parts[#parts + 1] = "Aura " .. self:info(a.AuraDamageInfo) end)
                    pcall(function()
                        local da = a.ProjectileInfo.ProjectileDA
                        if valid(da) then parts[#parts + 1] = "projDA " .. da:GetFName():ToString() end
                    end)
                    local line = table.concat(parts, " | ")
                    local key = a:GetAddress()
                    if self.seen[key] ~= line then
                        self.seen[key] = line
                        self:say("ACTOR " .. line)
                    end
                end
            end
        end
    end
end

return damagelog
