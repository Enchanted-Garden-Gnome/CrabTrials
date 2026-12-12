--[[
    Diagnostic (only when debug_damage_log.txt is in the mod folder): logs every hit the player
    lands (CrabPC:ClientNotifyDamageDealt, after the damage is applied) and every damaging actor the
    player owns (beams, damage areas, projectiles in flight), so we can see which hits get past the
    damage blocks and what dealt them. For each new kind of hit it also writes out every field of
    the hit (FCrabDamageInfo) and of the actor that dealt it.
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

-- "name=value" for every property of a struct or object, walking up its parent classes.
-- structType: the UStruct / UClass describing value. Object values are shown by name.
local function fmt(v)
    local t = type(v)
    if t == "number" or t == "boolean" or t == "string" then return tostring(v) end
    if t == "userdata" then
        local ok, s = pcall(function()
            if v.IsValid and v:IsValid() then
                if v.GetFName then return v:GetClass():GetFName():ToString() .. ":" .. v:GetFName():ToString() end
            end
            if v.ToString then return '"' .. v:ToString() .. '"' end
            return nil
        end)
        if ok and s then return s end
        return "<" .. t .. ">"
    end
    return "<" .. t .. ">"
end

-- The tag names in a FGameplayTagContainer, and "type x stacks" for each debuff.
local function tagsOf(container)
    local out = {}
    pcall(function()
        container.GameplayTags:ForEach(function(_, e)
            pcall(function() out[#out + 1] = e:get().TagName:ToString() end)
        end)
    end)
    return "[" .. table.concat(out, " ") .. "]"
end

function DamageLog:debuffsOf(list)
    local out = {}
    pcall(function()
        list:ForEach(function(_, e)
            pcall(function()
                local d = e:get()
                local parts = {}
                for _, f in ipairs({ "DebuffType", "DebuffStack", "Stacks", "Type" }) do
                    local ok, v = pcall(function() return d[f] end)
                    if ok and v ~= nil and type(v) ~= "userdata" then parts[#parts + 1] = f .. "=" .. tostring(v) end
                end
                out[#out + 1] = table.concat(parts, " ")
            end)
        end)
    end)
    return "[" .. table.concat(out, "; ") .. "]"
end

function DamageLog:fields(value, structType)
    local out = {}
    local cls = structType
    local guard = 0
    while cls and cls:IsValid() and guard < 12 do
        guard = guard + 1
        pcall(function()
            cls:ForEachProperty(function(prop)
                local name = prop:GetFName():ToString()
                local ok, v = pcall(function() return value[name] end)
                out[#out + 1] = name .. "=" .. (ok and fmt(v) or "?")
            end)
        end)
        local okSuper, super = pcall(function() return cls:GetSuperStruct() end)
        cls = okSuper and super or nil
        if cls and cls:IsValid() and cls:GetFName():ToString() == "Object" then break end
    end
    return table.concat(out, ", ")
end

-- Everything about a hit and what dealt it, once per kind of dealer (the log stays readable).
function DamageLog:dumpHit(tag, i)
    local dealer = i.DamagingC
    local key = tag .. ":" .. (valid(dealer) and dealer:GetClass():GetFName():ToString() or "none")
        .. ":" .. tostring(i.CrabDamageType) .. ":" .. tagsOf(i.DamageTags)
    if self.seen[key] then return end
    self.seen[key] = true
    local infoType = StaticFindObject("/Script/CrabChampions.CrabDamageInfo")
    self:say(string.format("%s INFO %s", tag, self:fields(i, infoType)))
    self:say(string.format("%s TAGS %s DEBUFFS %s", tag, tagsOf(i.DamageTags), self:debuffsOf(i.Debuffs)))
    if valid(dealer) then
        self:say(string.format("%s DEALER %s %s", tag, dealer:GetFullName(), self:fields(dealer, dealer:GetClass())))
    end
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
            self:say(string.format("HIT %s %s on %s (ability %s, blocked: weapon %s melee %s ability %s)", self:info(i),
                tagsOf(i.DamageTags),
                valid(target) and target:GetClass():GetFName():ToString() or "?", ability,
                tostring(self.blocklist:isBlocked("weapon")), tostring(self.blocklist:isBlocked("melee")),
                tostring(self.blocklist:isBlocked("ability"))))
            self:dumpHit("NOTIFY", i)
        end)
    end)
    -- Hits the client reports (guns, abilities, projectiles): the same detail, before damage applies.
    RegisterHook("/Script/CrabChampions.CrabPlayerC:ServerDealDamage", function(_, arr)
        pcall(function()
            arr:get():ForEach(function(_, e) pcall(function() self:dumpHit("DEAL", e:get()) end) end)
        end)
    end)
end

-- Called from main's tick: player-owned damaging actors that are new or changed.
function DamageLog:tick()
    local pawn = self.gamestate.localPlayer()
    if not pawn then return end
    local me = pawn:GetAddress()
    for _, cls in ipairs({ "CrabBeam", "CrabDamageArea", "CrabProjectile", "CrabStrike" }) do
        for _, a in ipairs(FindAllOf(cls) or {}) do
            if valid(a) then
                local owner
                pcall(function() owner = a.OwningC end)
                if not valid(owner) then pcall(function() owner = a.ProjectileInfo.OwningC end) end
                if not valid(owner) then pcall(function() owner = a.StrikeInfo.OwningC end) end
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
                    -- the first time a kind of effect object shows up: every field it has
                    local className = a:GetClass():GetFName():ToString()
                    if not self.seen["class:" .. className] then
                        self.seen["class:" .. className] = true
                        self:say("FIELDS " .. className .. " " .. self:fields(a, a:GetClass()))
                        pcall(function()
                            self:say("FIELDS " .. className .. ".ProjectileInfo " .. self:fields(a.ProjectileInfo,
                                StaticFindObject("/Script/CrabChampions.CrabProjectileInfo")))
                        end)
                        pcall(function()
                            self:say("FIELDS " .. className .. ".StrikeInfo " .. self:fields(a.StrikeInfo,
                                StaticFindObject("/Script/CrabChampions.CrabStrikeInfo")))
                        end)
                    end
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
