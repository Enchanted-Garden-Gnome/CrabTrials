--[[
    The local player's run counters and Teflon's kill, inside the game (thin).

    damageTaken(): ACrabPS.DamageTaken (the run's damage taken, int32; restored from the game's
    auto-save when a run is continued).

    kill(): there's no "die now" function we can call from Lua, and ServerDealDamage takes a
    TArray<FCrabDamageInfo> that UE4SS 4.0 can't build from a Lua table (it hands the game an
    empty array). So the kill is done in layers, each logged:
      1. Strip protection: bIsInvulnerable off, the health component's one-shot and death
         protection off, armor plates 0, health capped at 1 (HC.HealthInfo and PS.HealthInfo).
      2. Self-hit: call ServerDealDamage with an empty array (all UE4SS can pass). Our own
         pre-hook sees the doomed player's empty call and appends ONE lethal Unblockable hit on the
         player, which the game then applies through its normal damage/elimination path.
         (Fall damage can't kill - verified: it leaves you at 1 HP.)
      3. While doomed, a ServerDealDamage pre-hook makes every hit on the local player lethal
         (Damage 1e7, type Unblockable), and Teflon calls kill() again every second (step 1
         re-caps health, so healing can't undo it).
    stopKill() ends it (run over / challenge off).
--]]
local Player = {}
Player.__index = Player

local player = {}

local DEAL_DAMAGE = "/Script/CrabChampions.CrabPlayerC:ServerDealDamage"
local LETHAL = 10000000

-- opts: { gamestate, log }
function player.new(opts)
    return setmetatable({ gamestate = opts.gamestate, log = opts.log, doomed = false, attempts = 0,
        lethalHits = 0, wantSelfHit = false }, Player)
end

local function valid(obj) return obj ~= nil and obj:IsValid() end

function Player:playerState()
    local pc = self.gamestate.localController()
    local ps = pc and pc.PlayerState
    if valid(ps) then return ps end
    return nil
end

function Player:damageTaken()
    local ps = self:playerState()
    if not ps then return nil end
    return tonumber(ps.DamageTaken)
end

-- No pawn (spectating after death) counts as dead.
function Player:isDead()
    local pawn = self.gamestate.localPlayer()
    if not pawn then return true end
    local ok, dead = pcall(function() return pawn.bIsEliminated == true end)
    return ok and dead or false
end

-- Runs fn and logs whether it worked (one line per step).
function Player:try(label, fn)
    local ok, err = pcall(fn)
    if self.attempts <= 2 then
        self.log(string.format("kill step %s: %s", label, ok and "ok" or ("failed: " .. tostring(err))))
    end
    return ok
end

function Player:capHealth(info)
    info.CurrentArmorPlates = 0
    info.CurrentArmorPlateHealth = 0
    if (tonumber(info.CurrentHealth) or 0) > 1 then info.CurrentHealth = 1 end
end

function Player:kill()
    self.doomed = true
    self.attempts = self.attempts + 1
    local pawn = self.gamestate.localPlayer()
    if not pawn or self:isDead() then return end
    self.log(string.format("killing the player (attempt %d)", self.attempts))
    self:try("vulnerable", function() pawn.bIsInvulnerable = false end)
    self:try("protections", function()
        local hc = pawn.HC
        hc.bHasOneShotProtection = false
        hc.bHasDeathProtection = false
    end)
    self:try("health", function()
        local hc = pawn.HC
        self:capHealth(hc.HealthInfo)
        pcall(function() hc:OnRep_HealthInfo() end)
    end)
    self:try("ps health", function()
        local ps = self:playerState()
        if ps then self:capHealth(ps.HealthInfo) end
    end)
    self:try("self hit", function()
        self.wantSelfHit = true
        pawn:ServerDealDamage({})
        self.wantSelfHit = false
    end)
end

function Player:stopKill()
    if self.doomed then self.log("kill stopped") end
    self.doomed = false
    self.attempts = 0
end

function Player:onDealDamage(...)
    if not self.doomed then return end
    local pawn = self.gamestate.localPlayer()
    if not pawn then return end
    local me = pawn:GetAddress()
    local unblockable = self.gamestate.enumValue("ECrabDamageType", "Unblockable")
    for _, param in ipairs({ ... }) do
        local value = param:get()
        if self.wantSelfHit and type(value) == "userdata" and pcall(function() return value.GetArrayNum end)
            and value:GetArrayNum() == 0 then
            -- Our own empty call from kill(): add one lethal hit on the player.
            local _ = value[1]           -- UE4SS 4.0: touching index 1 grows an empty array to 1
            local info = value[1]
            info.DamagedActor = pawn
            info.DamagingC = pawn
            info.Damage = LETHAL
            if unblockable then info.CrabDamageType = unblockable end
            self.log("added a lethal hit on the doomed player")
        elseif type(value) == "userdata" and pcall(function() return value.ForEach end) then
            value:ForEach(function(_, elem)
                local info = elem:get()
                local target = info.DamagedActor
                if valid(target) and target:GetAddress() == me then
                    info.Damage = LETHAL
                    if unblockable then info.CrabDamageType = unblockable end
                    self.lethalHits = self.lethalHits + 1
                    if self.lethalHits <= 3 then self.log("made a hit on the doomed player lethal") end
                end
            end)
        end
    end
end

-- Registers the ServerDealDamage pre-hook (returns at once unless a kill is pending).
function Player:install()
    RegisterHook(DEAL_DAMAGE, function(context, ...)
        if not self.doomed then return end
        local ok, err = pcall(self.onDealDamage, self, ...)
        if not ok then self.log("kill hook error: " .. tostring(err)) end
    end)
end

return player
