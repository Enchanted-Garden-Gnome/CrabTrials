--[[
    Plays the trailer's scenes in the real game. trailer/record.sh puts this file in place of
    game/selftest.lua in the installed copy of the mod while it films, so it is built with the same
    parts of the mod (session, menu, popups ...) as the self-test. Never part of a release.

    film.txt in the mod folder lists the scenes to play. It logs "FILM CLIP <name> start|end" around
    everything worth using, and "FILM DONE" at the end. hold.txt in the mod folder says which keys
    keys.ps1 should hold in the game window ("fire melee ability").
--]]
local Film = {}
Film.__index = Film
local film = {}

local MOD_DIR = debug.getinfo(1, "S").source:gsub("^@", ""):gsub("\\", "/"):match("^(.*/)Scripts/")
local rad, deg, cos, sin = math.rad, math.deg, math.cos, math.sin
local function valid(o) return o ~= nil and o:IsValid() end
local function statics() return StaticFindObject("/Script/Engine.Default__GameplayStatics") end
local function mix(a, b, k) return a + (b - a) * k end
local function smooth(k) k = math.max(0, math.min(1, k)) return k * k * (3 - 2 * k) end

function film.new(opts)
    local self = setmetatable(opts, Film)
    self.i, self.since = 1, nil
    self.steps = {}
    self:build()
    return self
end

function Film:say(fmt, ...) self.log("FILM " .. string.format(fmt, ...)) end
function Film:hold(keys)
    if self.held == keys then return end
    self.held = keys
    local f = io.open(MOD_DIR .. "hold.txt", "wb")
    if f then f:write(keys) f:close() end
end
function Film:pawn() return self.gamestate.localPlayer() end
function Film:pc() return self.gamestate.localController() end
function Film:gs() local gs = FindFirstOf("CrabGS") return valid(gs) and gs or nil end
function Film:console(c) StaticFindObject("/Script/Engine.Default__KismetSystemLibrary"):ExecuteConsoleCommand(self:pc(), c, self:pc()) end
function Film:enemies()
    local list = {}
    for _, e in ipairs(FindAllOf("CrabEnemyC") or {}) do
        if valid(e) and not e.bIsEliminated and not e:GetClass():GetFName():ToString():find("Dummy") then list[#list + 1] = e end
    end
    return list
end

-- Killing through the game's own damage call (an empty ServerDealDamage that the hook fills in).
function Film:install()
    RegisterHook("/Script/CrabChampions.CrabPlayerC:ServerDealDamage", function(_, param)
        if not self.target then return end
        pcall(function()
            local list = param:get()
            if list:GetArrayNum() ~= 0 then return end
            local _ = list[1]
            local hit = list[1]
            hit.DamagedActor, hit.Damage, hit.DamagingC = self.target, 90000, self:pawn()
            hit.CrabDamageType = self.gamestate.enumValue("ECrabDamageType", "Unblockable")
        end)
    end)
    LoopInGameThreadWithDelay(1, function()
        local ok, err = pcall(self.frame, self)
        if not ok and err ~= self.lastError then self.lastError = err self:say("frame error: %s", tostring(err)) end
    end)
end
function Film:kill(e)
    if e.EnemyBuff == 1 then e.EnemyBuff = 0 end -- (shielded)
    self.target = e
    for _ = 1, 30 do
        if e.bIsEliminated then break end
        pcall(function() self:pawn():ServerDealDamage({}) end)
    end
    self.target = nil
end

local function asset(path)
    local full = path .. "." .. path:match("[^/]+$")
    local da = StaticFindObject(full)
    if not valid(da) then pcall(LoadAsset, path) da = StaticFindObject(full) end
    return valid(da) and da or nil
end
function Film:gear(weapon, mods, level)
    local ps = self:pc().PlayerState
    if weapon then
        ps:ServerEquipInventory(asset("/Game/Blueprint/Weapon/" .. weapon .. "/DA_Weapon_" .. weapon), ps.AbilityDA, ps.MeleeDA)
    end
    for _, m in ipairs(mods or {}) do
        local n = #ps.WeaponMods + 1
        local _ = ps.WeaponMods[n]
        ps.WeaponMods[n].WeaponModDA = asset("/Game/Blueprint/Pickup/WeaponMod/" .. m)
        ps.WeaponMods[n].InventoryInfo.Level = level or 3
    end
    ps.NumWeaponModSlots = 24
    ps:OnRep_Inventory()
end

-- Hides everything on the HUD and the names and health bars over the crabs.
function Film:hideHud()
    for _, w in ipairs(FindAllOf("UserWidget") or {}) do
        if valid(w) and w:IsInViewport() then w:SetRenderOpacity(0) end
    end
    for _, w in ipairs(FindAllOf("WidgetComponent") or {}) do
        if valid(w) and not w:GetFullName():find("Default__", 1, true) then w:SetHiddenInGame(true, false) end
    end
end

------------------------------------------------------------------------ every frame: the crab and the camera
function Film:frame()
    local now = os.clock()
    local dt = math.min(now - (self.lastFrame or now), 0.1)
    self.lastFrame = now
    if self.queue and self.queue[1] and now >= self.queue[1][1] then table.remove(self.queue, 1)[2]() end
    local a = self.acting
    local pawn, pc = self:pawn(), self:pc()
    if not (a and pawn and pc) then return end
    pawn.HC.bCanBeEliminated = false
    pawn.bIsInvulnerable = not a.hurt
    if pawn.HC.HealthInfo.CurrentHealth < (a.hurt and 90 or 250) then pawn.HC.HealthInfo.CurrentHealth = 250 end
    if a.tough and now > (a.checked or 0) then -- (the enemies live longer, so there is something to film)
        a.checked, a.seen = now + 0.25, a.seen or {}
        for _, e in ipairs(self:enemies()) do
            local id = e:GetAddress()
            if not a.seen[id] then
                a.seen[id] = true
                local h = e.HC.HealthInfo
                h.CurrentMaxHealth, h.CurrentHealth = h.CurrentMaxHealth * a.tough, h.CurrentHealth * a.tough
            end
        end
    end
    if a.shot then return self:shoot(a, pawn, pc, now, dt) end
    -- circle the nearest enemy and look at it, turning smoothly
    local me, best, near = pawn:K2_GetActorLocation(), nil, math.huge
    for _, e in ipairs(self:enemies()) do
        local l = e:K2_GetActorLocation()
        local d = math.sqrt((l.X - me.X) ^ 2 + (l.Y - me.Y) ^ 2)
        if d < near and d > 1 then best, near = l, d end
    end
    if not best then return end
    if now > (a.flip or 0) then a.side, a.flip = -(a.side or 1), now + (a.flipEvery or 3.5) end
    local dx, dy = (best.X - me.X) / near, (best.Y - me.Y) / near
    local lo, hi = a.range[1], a.range[2]
    local pull = near > hi and 1 or near < lo and -0.7 or 0.15
    local strafe = (a.strafe or 1) * a.side
    if not a.still then pawn:AddMovementInput({ X = dx * pull - dy * strafe, Y = dy * pull + dx * strafe, Z = 0 }, 1, true) end
    local wantYaw = deg(math.atan(dy, dx))
    local wantPitch = deg(math.atan(best.Z - me.Z, near)) - (a.down or 6)
    a.yaw, a.pitch = a.yaw or wantYaw, a.pitch or -8
    local turn, k = (wantYaw - a.yaw + 180) % 360 - 180, 1 - math.exp(-(a.quick or 6) * dt)
    a.yaw, a.pitch = a.yaw + turn * k, a.pitch + (math.max(-25, wantPitch) - a.pitch) * k
    pc:SetControlRotation({ Pitch = a.pitch, Yaw = a.yaw, Roll = 0 })
end

-- The crab runs along a.dir (degrees); the camera flies ahead of it (shot.ahead < 0: behind) and looks back.
function Film:shoot(a, pawn, pc, now, dt)
    local s = a.shot
    a.shotStart = a.shotStart or now
    local p = smooth((now - a.shotStart) / s.seconds)
    local dir = rad(a.dir)
    if s.run ~= false then pawn:AddMovementInput({ X = cos(dir), Y = sin(dir), Z = 0 }, 1, true) end
    pc:SetControlRotation({ Pitch = 0, Yaw = a.dir, Roll = 0 })
    local l = pawn:K2_GetActorLocation()
    a.centre = a.centre or { X = l.X, Y = l.Y, Z = l.Z }
    local k = 1 - math.exp(-9 * dt)
    for _, c in ipairs{ "X", "Y", "Z" } do a.centre[c] = mix(a.centre[c], l[c], k) end
    local ang = dir + rad(mix(s.swing[1], s.swing[2], p))
    local far, high = mix(s.far[1], s.far[2], p), mix(s.high[1], s.high[2], p)
    local at = { X = a.centre.X + cos(ang) * far, Y = a.centre.Y + sin(ang) * far, Z = a.centre.Z + high }
    local to = { X = a.centre.X - cos(dir) * (s.past or 0), Y = a.centre.Y - sin(dir) * (s.past or 0), Z = a.centre.Z + (s.aim or 60) }
    local view = self.camera
    if not valid(view) then
        local tr = { Rotation = { X = 0, Y = 0, Z = 0, W = 1 }, Translation = at, Scale3D = { X = 1, Y = 1, Z = 1 } }
        view = statics():BeginDeferredActorSpawnFromClass(pc, StaticFindObject("/Script/Engine.CameraActor"), tr, 1, nil)
        statics():FinishSpawningActor(view, tr)
        view.CameraComponent.bConstrainAspectRatio = false
        self.camera = view
    end
    pc:SetViewTargetWithBlend(view, 0, 0, 0, false)
    view.CameraComponent.FieldOfView = s.fov or 75
    view:K2_SetActorLocation(at, false, {}, false)
    local flat = math.sqrt((to.X - at.X) ^ 2 + (to.Y - at.Y) ^ 2)
    view:K2_SetActorRotation({ Pitch = deg(math.atan(to.Z - at.Z, flat)), Yaw = deg(math.atan(to.Y - at.Y, to.X - at.X)), Roll = 0 }, false)
end

-- Puts every enemy in a crowd behind the crab.
function Film:crowd(dir, first, gap, perRow)
    local l, i = self:pawn():K2_GetActorLocation(), 0
    local d = rad(dir)
    for _, e in ipairs(self:enemies()) do
        local row, col = math.floor(i / perRow), i % perRow
        local back, side = first + row * gap, (col - (perRow - 1) / 2) * gap * 1.15 + (row % 2) * gap * 0.5
        e:K2_SetActorLocation({ X = l.X - cos(d) * back - sin(d) * side, Y = l.Y - sin(d) * back + cos(d) * side, Z = l.Z + 150 }, false, {}, true)
        e:K2_SetActorRotation({ Pitch = 0, Yaw = dir, Roll = 0 }, false)
        i = i + 1
    end
    self:say("crowd of %d", i)
end

------------------------------------------------------------------------ the scenes
local BIG = { "Epic/DA_WeaponMod_TripleShot", "Epic/DA_WeaponMod_ArcShot", "Common/DA_WeaponMod_RapidFire", "Legendary/DA_WeaponMod_FireballShot" }
-- on: challenges; hop: { island, biome } played instead of island 1; range: how close the crab stays to the enemies
local SCENES = {
    easy = { on = {}, gear = { "AutoRifle", BIG, 4 }, hold = "fire", range = { 900, 1500 }, seconds = 11, tough = 2 },
    noshooting = { on = { "no_shooting" }, hold = "fire melee", range = { 120, 220 }, strafe = 0.35, down = 10, seconds = 14 },
    aura = { on = { "no_attacks" }, aura = 20, ring = true, hold = "fire", range = { 60, 160 }, strafe = 0.2, down = 18, seconds = 9, tough = 6 },
    rebind = { on = { "rebind_roulette" }, hold = "fire", range = { 500, 1200 }, flipEvery = 0.8, seconds = 10, notify = true },
    teflon = { on = { "teflon" }, hold = "fire", hurt = true, range = { 100, 300 }, strafe = 0.3, seconds = 12, hop = { 8, 2 }, tough = 6 },
    spin = { on = { "spin_cycle" }, start = "BladeLauncher", gear = { nil, { "Epic/DA_WeaponMod_TripleShot", "Common/DA_WeaponMod_RapidFire" }, 4 },
        hold = "fire", range = { 700, 1200 }, seconds = 13, hop = { 8, 3 }, tough = 5 },
    deathwish = { on = { "death_wish" }, hold = "fire", gear = { "Minigun", { "Epic/DA_WeaponMod_Supercharged", "Epic/DA_WeaponMod_ArcShot" }, 3 },
        range = { 700, 1300 }, seconds = 18, hop = { 22, 3 }, tough = 2 },
    masher = { on = { "button_masher" }, chest = "masher" },
    locked = { on = { "bff_tony" }, chest = "locked" },
    horde = { on = { "death_wish" }, hop = { 22, 1 }, crowd = true, gear = { "Minigun" } },
    horde2 = { on = { "death_wish" }, hop = { 22, 2 }, crowd = true, gear = { "Minigun" } },
}
local SHOTS = {
    { name = "cover", seconds = 4, swing = { 4, -4 }, far = { 430, 400 }, high = { 20, 25 }, aim = 175, past = 250, fov = 75, first = 330, gap = 260, row = 9 },
    { name = "wide", seconds = 5, swing = { 22, 2 }, far = { 900, 620 }, high = { 280, 130 }, aim = 90, past = 500, fov = 65 },
    { name = "strip", seconds = 4, swing = { 12, 4 }, far = { 560, 520 }, high = { 60, 70 }, aim = 80, past = 300, fov = 60, first = 300, gap = 250, row = 10 },
    { name = "side", seconds = 4, swing = { 55, 25 }, far = { 560, 500 }, high = { 60, 40 }, aim = 70, past = 200, fov = 75 },
    { name = "low", seconds = 4, swing = { -25, 10 }, far = { 400, 360 }, high = { 5, 15 }, aim = 110, past = 300, fov = 85 },
}

function Film:step(name, fn, deadline) self.steps[#self.steps + 1] = { name, fn, deadline or 40 } end

function Film:lobby()
    self:step("lobby", function(_, state) return state.islandType == "Lobby" and self:pawn() ~= nil end, 90)
    self:step("settle", function(t) return t >= 3 end)
end

function Film:switch(ids)
    self:step("switch on " .. table.concat(ids, " "), function()
        for _, c in ipairs(self.challenges) do if self.session:isOn(c.id) then self.session:setOn(c.id, false) end end
        for _, id in ipairs(ids) do self:say("%s on: %s", id, tostring(self.session:setOn(id, true))) end
        return true
    end)
end

function Film:clear(name)
    self:step(name, function(_, state)
        if state.matchState == "ClearedIsland" then return true end
        for _, e in ipairs(self:enemies()) do self:kill(e) end
    end, 90)
end

function Film:back()
    self:step("back to the lobby", function()
        self.acting, self.queue, self.camera = nil, nil, nil
        self:hold("")
        statics():SetGlobalTimeDilation(self:pawn(), 1)
        statics():OpenLevel(self:pawn(), FName(self.lobbyMap), true, "")
        return true
    end)
    self:step("leaving", function(t) return t >= 3 end)
end

function Film:clip(name, seconds, start)
    self:step("clip " .. name, function(t)
        if t == 0 then if start then start() end self:say("CLIP %s start", name) end
        if t < seconds then return end
        self:say("CLIP %s end", name)
        return true
    end, seconds + 5)
end

function Film:scene(name)
    local s = SCENES[name]
    self:lobby()
    self:step("remember the lobby", function()
        self.lobbyMap = self.lobbyMap or statics():GetCurrentLevelName(self:pawn(), true):ToString()
        return true
    end)
    if s.start then self:step("weapon for the start", function(t) if t == 0 then self:gear(s.start) end return t >= 1 end) end
    self:switch(s.on)
    self:step("blessing", function(t) return t >= 2 end)
    self:step("new run", function()
        for _, p in ipairs(FindAllOf("CrabPortal") or {}) do
            if valid(p) and p:GetFName():ToString():find("NewRun", 1, true) then self:pawn():ServerInteract(p) return true end
        end
    end)
    self:step("island 1", function(_, state) return state.island == 1 and state.matchState == "StartedIsland" end, 60)
    self:step("protect", function() self:pawn().bIsInvulnerable = true self:pawn().HC.bCanBeEliminated = false return true end)
    if s.hop then
        self:step("hop", function()
            local g = self:gs()
            for i = 1, #g.BiomeOrder do g.BiomeOrder[i] = s.hop[2] end
            g.CurrentIsland = s.hop[1] - 1
            return true
        end)
        self:clear("clear island 1")
        self:step("portal", function(t)
            if t < 2 then return end
            local best
            for _, p in ipairs(FindAllOf("CrabPortal") or {}) do
                if valid(p) then
                    local kind = self.gamestate.enumName("ECrabIslandType", p.IslandType)
                    if not best or kind == "Arena" or kind == "Horde" then best = p end
                    if kind == "Horde" then break end
                end
            end
            if best then self:pawn():ServerInteract(best) return true end
            self:pawn():ServerAutoLoot()
        end, 60)
        self:step("island " .. s.hop[1], function(_, state) return state.island == s.hop[1] and state.matchState == "StartedIsland" end, 60)
        self:step("protect again", function() self:pawn().bIsInvulnerable = true self:pawn().HC.bCanBeEliminated = false return true end)
    end
    if s.gear then self:step("gear", function() self:gear(s.gear[1], s.gear[2], s.gear[3]) return true end) end
    if s.aura then
        self:step("aura", function()
            local ps = self:pc().PlayerState
            for i = 1, #ps.Perks do if ps.Perks[i].PerkDA.Name:ToString() == "Damage Aura" then ps.Perks[i].InventoryInfo.Level = s.aura end end
            ps:OnRep_Inventory()
            return true
        end)
    end
    if s.chest then
        self:clear("clear")
        if s.chest == "masher" then
            self:clip("masher", 8)
        else
            self:step("open a chest", function(t)
                if t < 2 then return end
                for _, c in ipairs(FindAllOf("CrabChest") or {}) do
                    if valid(c) and not c:GetClass():GetFName():ToString():find("Secret", 1, true) then
                        local l = c:K2_GetActorLocation()
                        self:pawn():K2_TeleportTo({ X = l.X - 260, Y = l.Y, Z = l.Z + 80 }, { Pitch = 0, Yaw = 0, Roll = 0 })
                        self:pc():SetControlRotation({ Pitch = -18, Yaw = 0, Roll = 0 })
                        self.chest = c
                        return true
                    end
                end
            end)
            self:step("look", function(t) return t >= 1 end)
            self:clip("locked", 9, function()
                self:pawn():ServerInteract(self.chest)
                local now = os.clock()
                self.queue = {}
                for n = 1, 3 do
                    self.queue[n] = { now + 1.2 + (n - 1) * 2.4, function()
                        local items = {}
                        self.chest.SpawnedPickups:ForEach(function(_, e) if valid(e:get()) then items[#items + 1] = e:get() end end)
                        local p = items[(n - 1) % math.max(1, #items) + 1]
                        if not p then return end
                        local l = p:K2_GetActorLocation()
                        self:pawn():K2_TeleportTo({ X = l.X - 250, Y = l.Y, Z = l.Z + 40 }, { Pitch = 0, Yaw = 0, Roll = 0 })
                        self:pc():SetControlRotation({ Pitch = -22, Yaw = 0, Roll = 0 })
                    end }
                end
            end)
        end
    elseif s.crowd then
        self:step("camera", function(t) -- (the waves arrive)
            if t < 4 then return end
            self:say("%d enemies", #self:enemies())
            return true
        end)
        for _, shot in ipairs(SHOTS) do
            self:step("place " .. shot.name, function(t)
                if t == 0 then
                    self:hideHud()
                    if not self.home then -- (from the middle of the island back to where the crab arrived)
                        local l, x, y, z, n = self:pawn():K2_GetActorLocation(), 0, 0, -math.huge, 0
                        for _, e in ipairs(self:enemies()) do
                            local q = e:K2_GetActorLocation()
                            x, y, z, n = x + q.X, y + q.Y, math.max(z, q.Z), n + 1
                        end
                        x, y = x / n, y / n
                        self.home = { X = l.X + (x - l.X) * 0.75, Y = l.Y + (y - l.Y) * 0.75, Z = z + 100 }
                        self.homeYaw = deg(math.atan(y - l.Y, x - l.X))
                    end
                    self:pawn():K2_TeleportTo(self.home, { Pitch = 0, Yaw = 0, Roll = 0 })
                    local yaw = self.homeYaw or self:pc():GetControlRotation().Yaw
                    self.homeYaw = yaw
                    self.acting = { shot = shot, dir = yaw + 180 }
                    self:crowd(yaw + 180, shot.first or 380, shot.gap or 290, shot.row or 8)
                    statics():SetGlobalTimeDilation(self:pawn(), 0.45)
                end
                return t >= 0.5
            end)
            self:clip(name .. "_" .. shot.name, shot.seconds, function() self.acting.shotStart = nil self:hideHud() end)
        end
        self:step("done with the camera", function() self.home, self.homeYaw = nil, nil return true end)
    else
        self:step("wait for enemies", function(t) return #self:enemies() > 0 and t >= 1 end, 30)
        self:step("get close", function(t)
            if t == 0 then
                local me, best, near = self:pawn():K2_GetActorLocation(), nil, math.huge
                for _, e in ipairs(self:enemies()) do
                    local l = e:K2_GetActorLocation()
                    local d = math.sqrt((l.X - me.X) ^ 2 + (l.Y - me.Y) ^ 2)
                    if d < near then best, near = l, d end
                end
                local away = 1100
                if near > away then
                    local k = away / near
                    local to = { X = best.X + (me.X - best.X) * k, Y = best.Y + (me.Y - best.Y) * k, Z = best.Z + 120 }
                    self:pawn():K2_TeleportTo(to, { Pitch = 0, Yaw = 0, Roll = 0 })
                end
            end
            return t >= 0.5
        end)
        self:clip(name, s.seconds, function()
            self.acting = { tough = s.tough or 3, range = s.range, hurt = s.hurt, strafe = s.strafe, down = s.down, flipEvery = s.flipEvery }
            self:hold(s.hold or "")
            if s.ring then
                local l, all = self:pawn():K2_GetActorLocation(), self:enemies()
                for i, e in ipairs(all) do
                    local a, r = rad(i * 360 / #all), 650 + (i % 3) * 220
                    e:K2_SetActorLocation({ X = l.X + cos(a) * r, Y = l.Y + sin(a) * r, Z = l.Z + 120 }, false, {}, true)
                end
            end
            self:say("%d enemies", #self:enemies())
        end)
    end
    self:back()
end

function Film:menuScene()
    self:lobby()
    self:switch({})
    self:step("rest", function(t) return t >= 2 end)
    self:clip("menu", 27, function()
        local m, now, q = self.menu, os.clock(), {}
        local function at(t, fn) q[#q + 1] = { now + t, function() fn() end } end
        at(1.0, function() m:setOpen(true) end)
        for i = 1, 35 do at(2.0 + i * 0.09, function() m:key("Down") end) end
        at(5.9, function() m:key("Space") end)                      -- Death Wish
        for i, n in ipairs{ 2, 1, 2 } do                             -- Iridia's Hell, Teflon, Rebind Hell
            for j = 1, n do at(6.3 + i * 0.75 + j * 0.08, function() m:key("Up") end) end
            at(6.3 + i * 0.75 + 0.4, function() m:key("Space") end)
        end
        at(11.5, function() m:key("Right") end)
        at(13.2, function() m:key("PageDown") end)
        at(14.7, function() m:key("PageDown") end)
        at(16.0, function() m:key("PageUp") m:key("PageUp") end)
        at(18.0, function() m:setOpen(false) end)
        at(19.0, function() self.popups:push(self.popupItem("Death Wish", "Prismatic")) end)
        at(19.1, function() self.popups:push(self.popupItem("Teflon", "Gold")) end)
        self.queue = q
    end)
    self:switch({})
end

-- The trailer's words in the game's own fonts, white over black and over white (trailer/text.py cuts them out).
function Film:textScene()
    local W = require("ui.widgets")
    local FONT = { title = "/Game/UI/Font/Chunky_Font.Chunky_Font", text = "/Game/UI/Font/Bold_Font.Bold_Font" }
    local lines = {}
    for line in io.lines(MOD_DIR .. "lines.txt") do
        local font, size, text = line:match("^(%a+)|(%d+)|(.-)%s*$")
        if font then lines[#lines + 1] = { font = font, size = tonumber(size), text = text } end
    end
    self:lobby()
    for page = 1, math.ceil(#lines / 4) do
        for _, bg in ipairs{ "black", "white" } do
            self:step("text " .. page .. " " .. bg, function(t)
                if t == 0 then
                    if self.sheet then W.discard(self.sheet) end
                    local root = W.new("UserWidget", W.owner(), "Text")
                    local tree = W.new("WidgetTree", root, "TextTree")
                    root.WidgetTree = tree
                    local canvas = W.new("CanvasPanel", tree, "TextCanvas")
                    tree.RootWidget = canvas
                    local function put(widget, x, y, w, h)
                        local o = canvas:AddChildToCanvas(widget).LayoutData.Offsets
                        o.Left, o.Top, o.Right, o.Bottom = x, y, w, h
                    end
                    local c = bg == "black" and 0 or 1
                    put(W.box(tree, { R = c, G = c, B = c, A = 1 }), -50, -50, 2100, 1250)
                    for i = 1, 4 do
                        local l = lines[(page - 1) * 4 + i]
                        if l then
                            local label = W.label(tree, l.size, { R = 1, G = 1, B = 1, A = 1 })
                            label.text.Font.FontObject = StaticFindObject(FONT[l.font])
                            label.text.Font.Size = l.size
                            W.setText(label, l.text)
                            put(label.frame, 40, 150 + (i - 1) * 200, 1860, 200)
                        end
                    end
                    root:AddToViewport(5000)
                    self.sheet = root
                end
                if t >= 1 and not self.asked then self.asked = true self:say("SHOT text_%d_%s", page, bg) end
                if t >= 4 then self.asked = nil return true end
            end)
        end
    end
    self:step("take the text down", function() if self.sheet then W.discard(self.sheet) self.sheet = nil end return true end)
end

function Film:build()
    local f = io.open(MOD_DIR .. "film.txt", "rb")
    local wanted = f and f:read("a") or ""
    if f then f:close() end
    self:step("picture", function()
        for _, c in ipairs{ "t.MaxFPS 60", "sg.EffectsQuality 3", "sg.FoliageQuality 3", "sg.PostProcessQuality 3", "sg.ShadowQuality 3", "sg.AntiAliasingQuality 3", "r.MotionBlurQuality 0" } do self:console(c) end
        return true
    end)
    for name in wanted:gmatch("%w+") do
        if name == "menu" then self:menuScene() elseif name == "text" then self:textScene()
        elseif SCENES[name] then self:scene(name) else self:say("no scene %s", name) end
    end
end

-- Called by the mod's own tick, four times a second.
function Film:tick(state, now)
    local s = self.steps[self.i]
    if self.over then return end
    if not s then self.over = true self:hold("") return self:say("DONE") end
    if not self.since then
        self.since = now
        self:say("- %s", s[1])
    end
    local first = self.fresh ~= self.i
    self.fresh = self.i
    local t = first and 0 or math.max(0.001, now - self.since)
    local ok, r = pcall(s[2], t, state)
    if not ok then self.over = true self:hold("") return self:say("FAILED at %s: %s", s[1], tostring(r)) end
    if r then self.i, self.since = self.i + 1, nil
    elseif t > s[3] then self.over = true self:hold("") self:say("FAILED: stuck at %s", s[1]) end
end

return film
