--[[
    Applies the damage blocklist inside the game.
      - Gun / ability hits: the client reports hits through CrabPlayerC:ServerDealDamage (a list
        of FCrabDamageInfo). A pre-hook zeroes Damage on hits that land on an enemy and whose
        type is blocked. Hits the player takes go through the same function and are left alone.
      - Melee: the game works out claw hits itself after ServerMelee, so while melee is blocked
        every melee weapon's Damage stat is set to 0, and put back when it's allowed again.
        (These data assets are shared, so in a lobby you host this applies to everyone.)
      - Abilities: the ability's projectile hits come through ServerDealDamage, but several
        abilities (Laser Beam, Black Hole, Ice Blast, ...) leave a damage area that hits directly
        (measured with the damage log). While abilities are blocked, the areas / beams the ability
        projectiles spawn get Damage 0 on their class defaults, and any of the player's areas or
        beams in the world dealing Ability damage are zeroed every tick.
      - A blocked hit also loses its debuffs (Ice Blast's ice stacks otherwise burst for damage).
      - Mods: every projectile carries the mods of what fired it (WeaponMods for the gun, AbilityMods
        for the ability), and their on-hit effects (Fire Strike, Bubble Shot, Fire Explosion, burn
        stacks, ...) come from those lists. A new projectile from a blocked source loses its weapon /
        ability mods, and a mod's own projectile (bubble, spark) also its damage. Its perks stay.
        Melee has no projectile: while melee is blocked, every melee mod's strength is set to 0.
    When nothing is blocked the hook returns immediately and changes nothing.
--]]
local effectsources = require("core.effectsources")

local Damage = {}
Damage.__index = Damage

local damage = {}

local DEAL_DAMAGE = "/Script/CrabChampions.CrabPlayerC:ServerDealDamage"
local MELEE = "/Script/CrabChampions.CrabPlayerC:ServerMelee"

-- opts: { gamestate, log }
function damage.new(opts)
    return setmetatable({
        gamestate = opts.gamestate,
        log = opts.log,
        blocklist = nil,
        enemyClass = nil,
        meleeOriginal = {},   -- [asset full name] = original Damage while zeroed
        meleeZeroed = false,
        sourceZeroed = {},    -- [source] = { { owner, set, value }, ... } values zeroed while blocked
        sourceClasses = {},   -- [source] = { [spawned class full name] = true }
        blockedHits = 0,
        step = "",
    }, Damage)
end

function Damage:errText(err)
    return (type(err) == "string" and err or (type(err) .. " error")) .. " (step: " .. self.step .. ")"
end

function Damage:anyBlocked()
    local b = self.blocklist
    return b ~= nil and (b:isBlocked("weapon") or b:isBlocked("ability") or b:isBlocked("melee"))
end

function Damage:isEnemy(actor)
    if actor == nil or not actor:IsValid() then return false end
    if not (self.enemyClass and self.enemyClass:IsValid()) then
        self.enemyClass = StaticFindObject("/Script/CrabChampions.CrabEnemyC")
        if not (self.enemyClass and self.enemyClass:IsValid()) then return false end
    end
    return actor:IsA(self.enemyClass)
end

function Damage:filterHit(info)
    self.step = "read hit"
    local typeName = self.gamestate.enumName("ECrabDamageType", info.CrabDamageType)
    if not self.blocklist:blocksHit(typeName, true) then return end -- cheap check first
    self.step = "check target"
    if not self:isEnemy(info.DamagedActor) then return end
    self.step = "zero hit"
    info.Damage = 0
    pcall(function() info.Debuffs:ForEach(function(_, e) e:get().DebuffStack = 0 end) end)
    pcall(function() info.Debuffs:Empty() end)
    self.blockedHits = self.blockedHits + 1
    if self.blockedHits <= 3 or self.blockedHits % 100 == 0 then
        self.log(string.format("blocked a %s hit on an enemy (%d so far)", typeName, self.blockedHits))
    end
end

function Damage:onDealDamage(...)
    if not self:anyBlocked() then return end
    for _, param in ipairs({ ... }) do
        self.step = "read params"
        local value = param:get()
        if type(value) == "userdata" then
            local ok = pcall(function() return value.ForEach end)
            if ok then
                value:ForEach(function(_, elem)
                    local info = elem:get()
                    if type(info) == "userdata" then self:filterHit(info) end
                end)
            end
        end
    end
end

-- Zero (want = true) or restore (want = false) every melee weapon's Damage stat.
function Damage:syncMelee(want)
    if not want and not self.meleeZeroed then return end
    self.step = "melee weapons"
    local changed = 0
    for _, da in ipairs(FindAllOf("CrabMeleeDA") or {}) do
        if da:IsValid() then
            local key = da:GetFullName()
            if not key:find("Default__", 1, true) then
                if want then
                    if self.meleeOriginal[key] == nil and type(da.Damage) == "number" then
                        self.meleeOriginal[key] = da.Damage
                    end
                    if self.meleeOriginal[key] ~= nil and da.Damage ~= 0 then
                        da.Damage = 0
                        changed = changed + 1
                    end
                elseif self.meleeOriginal[key] ~= nil then
                    da.Damage = self.meleeOriginal[key]
                    changed = changed + 1
                end
            end
        end
    end
    -- melee mods (Fire Claws' burn, Arcane Claws, ...): their strength values, the same way
    self.meleeModOriginal = self.meleeModOriginal or {}
    for _, da in ipairs(FindAllOf("CrabMeleeModDA") or {}) do
        if da:IsValid() then
            local key = da:GetFullName()
            if not key:find("Default__", 1, true) then
                if want then
                    if self.meleeModOriginal[key] == nil and type(da.BaseBuff) == "number" then
                        self.meleeModOriginal[key] = { buff = da.BaseBuff, debuff = da.BaseDebuff }
                    end
                    if self.meleeModOriginal[key] ~= nil and (da.BaseBuff ~= 0 or da.BaseDebuff ~= 0) then
                        da.BaseBuff = 0
                        da.BaseDebuff = 0
                        changed = changed + 1
                    end
                elseif self.meleeModOriginal[key] ~= nil then
                    da.BaseBuff = self.meleeModOriginal[key].buff
                    da.BaseDebuff = self.meleeModOriginal[key].debuff
                    changed = changed + 1
                end
            end
        end
    end
    if want ~= self.meleeZeroed then
        self.log(string.format("melee weapons and mods %s (%d changed)", want and "set to 0" or "restored", changed))
    end
    self.meleeZeroed = want
    if not want then self.meleeOriginal = {} self.meleeModOriginal = {} end
end

-- Side effects of each damage source (measured with the damage log: these hit enemies directly,
-- never through ServerDealDamage): the damage areas / beams / strikes its weapons spawn, and the
-- debuff stacks its projectiles apply (Poison Cannon, Ice Staff, Flamethrower). While a source is
-- blocked, their class defaults and data assets are zeroed (put back afterwards), and the player's
-- spawned ones in the world are zeroed as they appear.
local SPAWN_FIELDS = { "ExplosionDamageAreaToSpawn", "ExplosionBeamToSpawn", "AttachedBeamToSpawn" }
local SOURCE_DA = { weapon = "CrabWeaponDA", ability = "CrabAbilityDA", melee = "CrabMeleeDA" }

-- obj[field] for an object reference; nil when missing, unreadable or a null object.
local function get(obj, field)
    local v = nil
    local ok = pcall(function()
        v = obj[field]
        if v ~= nil and type(v) == "userdata" and not v:IsValid() then v = nil end
    end)
    if not ok then return nil end
    return v
end

-- Remember a number field and set it to 0.
function Damage:zeroNumber(rec, owner, key, setter, getter)
    local ok, value = pcall(getter)
    if not ok or type(value) ~= "number" then return end
    rec[#rec + 1] = { owner = owner, set = setter, value = value, key = key }
    pcall(setter, 0)
end

-- Zero the damage and debuffs of an area / beam / strike (class default or a spawned one).
function Damage:zeroDamageActor(obj, rec)
    local key = tostring(obj:GetAddress())
    self:zeroNumber(rec, obj, key, function(v) obj.Damage = v end, function() return obj.Damage end)
    self:zeroNumber(rec, obj, key, function(v) obj.DamageInfo.Damage = v end, function() return obj.DamageInfo.Damage end)
    self:zeroNumber(rec, obj, key, function(v) obj.Debuff.DebuffStack = v end, function() return obj.Debuff.DebuffStack end)
    pcall(function()
        obj.DamageInfo.Debuffs:ForEach(function(_, e)
            local d = e:get()
            self:zeroNumber(rec, obj, key, function(v) d.DebuffStack = v end, function() return d.DebuffStack end)
        end)
    end)
end

function Damage:spawnClassesOf(source, da)
    local out = {}
    local function addClass(cls)
        if cls and cls:IsValid() then out[#out + 1] = cls end
    end
    if source == "melee" then
        addClass(get(da, "ExplosionDamageAreaToSpawn"))
        local action = get(da, "ExplosionLineStrikeAction")
        if action then addClass(get(action, "StrikeToSpawn")) end
    else
        local pda = get(da, "ProjectileDA")
        if pda then for _, f in ipairs(SPAWN_FIELDS) do addClass(get(pda, f)) end end
    end
    return out
end

-- Zero (want) or restore (not want) everything a source spawns.
function Damage:syncSource(source, want)
    self.sourceZeroed = self.sourceZeroed or {}
    self.sourceClasses = self.sourceClasses or {}
    if not want then
        local rec = self.sourceZeroed[source]
        if rec then
            for i = #rec, 1, -1 do
                local e = rec[i]
                if e.owner:IsValid() then pcall(e.set, e.value) end
            end
            self.log(string.format("%s side effects restored (%d values)", source, #rec))
        end
        self.sourceZeroed[source], self.sourceClasses[source] = nil, nil
        return
    end
    self.step = source .. " side effects"
    local rec = self.sourceZeroed[source] or {}
    local classes = self.sourceClasses[source] or {}
    local done = self.sourceDone and self.sourceDone[source] or {}
    local before = #rec
    for _, da in ipairs(FindAllOf(SOURCE_DA[source]) or {}) do
        if da:IsValid() and not da:GetFullName():find("Default__", 1, true) and not done[da:GetAddress()] then
            done[da:GetAddress()] = true
            -- the projectile's own debuff (poison / ice / fire stacks on hit)
            local pda = source ~= "melee" and get(da, "ProjectileDA") or nil
            if pda then
                self:zeroNumber(rec, pda, "pda", function(v) pda.ExplosionDebuff.DebuffStack = v end,
                    function() return pda.ExplosionDebuff.DebuffStack end)
            end
            for _, cls in ipairs(self:spawnClassesOf(source, da)) do
                local name = cls:GetFullName()
                if not classes[name] then
                    classes[name] = true
                    local cdo = nil
                    pcall(function() cdo = cls:GetCDO() end)
                    if cdo and cdo:IsValid() then
                        self:zeroDamageActor(cdo, rec)
                        -- a strike can spawn a damage area of its own
                        local sub = get(cdo, "DamageAreaToSpawn")
                        if sub and sub:IsValid() and not classes[sub:GetFullName()] then
                            classes[sub:GetFullName()] = true
                            local subCdo = nil
                            pcall(function() subCdo = sub:GetCDO() end)
                            if subCdo and subCdo:IsValid() then self:zeroDamageActor(subCdo, rec) end
                        end
                    end
                end
            end
        end
    end
    self.sourceDone = self.sourceDone or {}
    self.sourceDone[source] = done
    self.sourceZeroed[source], self.sourceClasses[source] = rec, classes
    if #rec > before then
        self.log(string.format("%s side effects zeroed (%d values, %d spawned classes)", source, #rec - before,
            (function() local n = 0 for _ in pairs(classes) do n = n + 1 end return n end)()))
    end
end

-- [effect class full name] = its name in the game's spawnables table ("FireStrike", ...), read once.
function Damage:effectNames()
    if self.effectNameMap and next(self.effectNameMap) then return self.effectNameMap end
    local map = {}
    pcall(function()
        local da = FindFirstOf("CrabSpawnablesDA")
        if not (da and da:IsValid()) then return end
        da:GetClass():ForEachProperty(function(prop)
            local name = prop:GetFName():ToString()
            pcall(function()
                local v = da[name]
                if v and v.IsValid and v:IsValid() and v:GetClass():GetFName():ToString():find("Class", 1, true) then
                    map[v:GetFullName()] = name
                end
            end)
        end)
    end)
    self.effectNameMap = map
    return map
end

-- The names of the player's equipped mods: { weapon = {...}, ability = {...}, melee = {...} }
-- (read at most once a second: names are strings, and the checks run every tick).
function Damage:equippedMods()
    local now = os.clock()
    if self.modsCache and now - self.modsCacheAt < 1 then return self.modsCache end
    local out = { weapon = {}, ability = {}, melee = {} }
    self.modsCache, self.modsCacheAt = out, now
    local ps
    pcall(function() ps = self.gamestate.localController().PlayerState end)
    if not ps then return out end
    for source, spec in pairs({ weapon = { "WeaponMods", "WeaponModDA" }, ability = { "AbilityMods", "AbilityModDA" },
        melee = { "MeleeMods", "MeleeModDA" } }) do
        pcall(function()
            local arr = ps[spec[1]]
            for i = 1, #arr do
                pcall(function()
                    local da = arr[i][spec[2]]
                    if da and da:IsValid() then out[source][#out[source] + 1] = da.Name:ToString() end
                end)
            end
        end)
    end
    return out
end

-- Is this spawned actor one of the player's, from a blocked source?
function Damage:blockedSpawn(a, me)
    local owner = get(a, "OwningC")
    if not owner then pcall(function() owner = a.StrikeInfo.OwningC end) end
    if not (owner and owner:IsValid() and owner:GetAddress() == me) then return false end
    local clsName = a:GetClass():GetFullName()
    for source, classes in pairs(self.sourceClasses or {}) do
        if self.blocklist:isBlocked(source) and classes[clsName] then return true end
    end
    -- a mod's effect (Fire Strike, Fire Explosion's area, ...) when every source that could have made it
    -- is blocked
    local clsFull = a:GetClass():GetFullName()
    self.effectChildren = self.effectChildren or {}
    local effect = self:effectNames()[clsFull] or self.effectChildren[clsFull]
    if effect and effectsources.blocked(effectsources.sources(effect, self:equippedMods()), self.blocklist) then
        -- what this effect leaves behind (Fire Strike's fire area) belongs to the same mod
        for _, field in ipairs({ "DamageAreaToSpawn", "ExplosionDamageAreaToSpawn" }) do
            local child = get(a, field)
            if child then pcall(function() self.effectChildren[child:GetFullName()] = effect end) end
        end
        return true
    end
    if self.blocklist:isBlocked("ability") then
        local typeName = "?"
        pcall(function() typeName = self.gamestate.enumName("ECrabDamageType", a.DamageInfo.CrabDamageType) end)
        if typeName == "Ability" then return true end
    end
    return false
end

function Damage:zeroSpawned(a, me)
    if a and a:IsValid() and self:blockedSpawn(a, me) then self:zeroDamageActor(a, {}) end
end

local SPAWNED = { "CrabDamageArea", "CrabBeam", "CrabStrike" }

-- The player's projectile, described for blocklist:blocksProjectile; nil when it isn't the player's.
function Damage:projectileFacts(a, me)
    local owner   -- (ProjectileInfo is a struct: read through it, not with get())
    pcall(function() owner = a.ProjectileInfo.OwningC end)
    if not (owner and owner:IsValid() and owner:GetAddress() == me) then return nil end
    local p = { weaponMods = 0, abilityMods = 0 }
    pcall(function() p.weaponMods = #a.WeaponMods end)
    pcall(function() p.abilityMods = #a.AbilityMods end)
    pcall(function() p.lesser = (tonumber(a.ProjectileInfo.LesserProjectileType) or 0) ~= 0 end)
    local da
    pcall(function() da = a.ProjectileInfo.ProjectileDA end)
    if da and da:IsValid() then
        local ps
        pcall(function() ps = self.gamestate.localController().PlayerState end)
        local function same(field)
            local ok, yes = pcall(function()
                local own = ps[field].ProjectileDA
                return own and own:IsValid() and own:GetAddress() == da:GetAddress()
            end)
            return ok and yes == true
        end
        if ps then p.fromWeapon, p.fromAbility = same("WeaponDA"), same("AbilityDA") end
    end
    return p
end

-- A projectile from a blocked source: no weapon / ability mods (so no on-hit mod effects), and a
-- mod's own projectile deals nothing. Perks on it are left alone.
function Damage:stripProjectile(a, me)
    local p = self:projectileFacts(a, me)
    if not (p and self.blocklist:blocksProjectile(p)) then return end
    if p.weaponMods > 0 then pcall(function() a.WeaponMods:Empty() end) end
    if p.abilityMods > 0 then pcall(function() a.AbilityMods:Empty() end) end
    if p.lesser then
        for _, field in ipairs({ "ExplosionDamageInfo", "ProximityDamageInfo", "AuraDamageInfo" }) do
            pcall(function()
                local info = a[field]
                info.Damage = 0
                pcall(function() info.Debuffs:ForEach(function(_, e) e:get().DebuffStack = 0 end) end)
            end)
        end
    end
    self.strippedProjectiles = (self.strippedProjectiles or 0) + 1
    if self.strippedProjectiles <= 3 or self.strippedProjectiles % 100 == 0 then
        self.log(string.format("stripped a projectile's mods (%d weapon, %d ability%s) - %d so far", p.weaponMods,
            p.abilityMods, p.lesser and ", a mod's own projectile" or "", self.strippedProjectiles))
    end
end

-- Every tick while anything is blocked: catch data loaded later, and the player's spawned
-- areas / beams / strikes from a blocked source (safety net for the new-object hook).
function Damage:tick()
    if not self:anyBlocked() then return end
    local pawn = self.gamestate.localPlayer()
    if not pawn then return end
    local me = pawn:GetAddress()
    self.sideTicks = (self.sideTicks or 0) + 1
    if self.sideTicks % 8 == 0 then
        for source in pairs(SOURCE_DA) do
            if self.blocklist:isBlocked(source) then pcall(self.syncSource, self, source, true) end
        end
    end
    for _, cls in ipairs(SPAWNED) do
        for _, a in ipairs(FindAllOf(cls) or {}) do self:zeroSpawned(a, me) end
    end
    for _, a in ipairs(FindAllOf("CrabProjectile") or {}) do
        if a:IsValid() then self:stripProjectile(a, me) end
    end
end

-- New areas / beams / strikes: zeroed on the next frame, once the spawner has filled them in.
function Damage:onNewDamageActor(obj)
    if not self:anyBlocked() then return end
    ExecuteInGameThread(function()
        local ok, err = pcall(function()
            local pawn = self.gamestate.localPlayer()
            if pawn then self:zeroSpawned(obj, pawn:GetAddress()) end
        end)
        if not ok then self.log("damage actor hook error: " .. tostring(err)) end
    end)
end

-- Called by the blocklist when a source switches on or off (on the game thread).
function Damage:onSourceChanged(source, blocked)
    self.log(string.format("%s damage %s", source, blocked and "blocked" or "allowed"))
    if source == "melee" then
        local ok, err = pcall(self.syncMelee, self, blocked)
        if not ok then self.log("error: " .. self:errText(err)) end
    end
    if blocked then self.sourceDone = self.sourceDone or {} self.sourceDone[source] = {} end
    local ok, err = pcall(self.syncSource, self, source, blocked)
    if not ok then self.log("error: " .. self:errText(err)) end
end

function Damage:install(blocklist)
    self.blocklist = blocklist
    RegisterHook(DEAL_DAMAGE, function(context, ...)
        local ok, err = pcall(self.onDealDamage, self, ...)
        if not ok then self.log("damage hook error: " .. self:errText(err)) end
    end)
    for _, cls in ipairs({ "/Script/CrabChampions.CrabDamageArea", "/Script/CrabChampions.CrabBeam",
        "/Script/CrabChampions.CrabStrike" }) do
        NotifyOnNewObject(cls, function(obj)
            local ok, err = pcall(self.onNewDamageActor, self, obj)
            if not ok then self.log("new damage actor error: " .. tostring(err)) end
        end)
    end
    -- New projectiles: stripped on the next frame, once the spawner has filled them in.
    NotifyOnNewObject("/Script/CrabChampions.CrabProjectile", function(obj)
        if not self:anyBlocked() then return end
        ExecuteInGameThread(function()
            local ok, err = pcall(function()
                local pawn = self.gamestate.localPlayer()
                if pawn and obj:IsValid() then self:stripProjectile(obj, pawn:GetAddress()) end
            end)
            if not ok then self.log("projectile hook error: " .. tostring(err)) end
        end)
    end)
    -- Catch melee weapons that were loaded after melee got blocked.
    RegisterHook(MELEE, function()
        if not (self.blocklist and self.blocklist:isBlocked("melee")) then return end
        local ok, err = pcall(self.syncMelee, self, true)
        if not ok then self.log("melee hook error: " .. self:errText(err)) end
    end)
end

return damage
