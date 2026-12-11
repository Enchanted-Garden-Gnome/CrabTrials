-- A fake Default__InputSettings for testing game/input.lua outside the game.
-- Installs the UE4SS globals it uses (StaticFindObject, FName) and returns the fake.
local U = {}

local function fname(s)
    return { s = s, ToString = function(self) return self.s end }
end

local function tarray(list)
    return {
        list = list,
        ForEach = function(self, fn)
            for i, v in ipairs(self.list) do fn(i, { get = function() return v end }) end
        end,
    }
end

local function action(name, key) return { ActionName = fname(name), Key = { KeyName = fname(key) } } end
local function axis(name, key, scale) return { AxisName = fname(name), Key = { KeyName = fname(key) }, Scale = scale } end

-- The live game's bindings (the parts the mod touches).
function U.install()
    local s = {
        rebuilds = 0,
        ActionMappings = tarray {
            action("Interact", "E"), action("Jump", "SpaceBar"), action("Jump", "Gamepad_FaceButton_Bottom"),
            action("Reload", "R"), action("Reload", "Gamepad_FaceButton_Right"), action("Fire", "LeftMouseButton"),
        },
        AxisMappings = tarray {
            axis("MoveForward", "W", 1.0), axis("MoveForward", "S", -1.0), axis("MoveForward", "Gamepad_LeftY", 1.0),
            axis("MoveRight", "A", -1.0), axis("MoveRight", "D", 1.0), axis("MoveRight", "Gamepad_LeftX", 1.0),
            axis("LookUp", "MouseY", -1.0),
        },
    }
    function s:IsValid() return true end
    function s:ForceRebuildKeymaps() self.rebuilds = self.rebuilds + 1 end
    _G.FName = fname
    _G.StaticFindObject = function(path)
        assert(path == "/Script/Engine.Default__InputSettings", path)
        return s
    end
    return s
end

-- "W MoveForward 1.0" lines for every axis mapping, for easy comparison.
function U.axes(s)
    local out = {}
    for _, m in ipairs(s.AxisMappings.list) do
        out[#out + 1] = string.format("%s %s %s", m.Key.KeyName:ToString(), m.AxisName:ToString(), tostring(m.Scale))
    end
    return out
end

function U.actionKeys(s, name)
    local out = {}
    for _, m in ipairs(s.ActionMappings.list) do
        if m.ActionName:ToString() == name then out[#out + 1] = m.Key.KeyName:ToString() end
    end
    return out
end

return U
