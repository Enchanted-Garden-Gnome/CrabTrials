-- The challenge names the mod would load, in menu order: challenges/index.lua first, then every
-- other file in the challenges folder (as game/challengefiles.lua finds them in the game).
local registry = require("core.registry")

local function folderNames()
    local dir = (TEST_ROOT .. "/CrabTrials/Scripts/challenges"):gsub("/", "\\")
    local names = {}
    local p = assert(io.popen('dir /b "' .. dir .. '"'))
    for line in p:lines() do
        local base = line:match("^(.+)%.lua$")
        if base and base ~= "index" then names[#names + 1] = base end
        if not line:find(".", 1, true) then   -- a folder: a challenge if it has main.lua
            local f = io.open(dir .. "\\" .. line .. "\\main.lua", "rb")
            if f then f:close() names[#names + 1] = line end
        end
    end
    p:close()
    return names
end

return function()
    return registry.order(require("challenges.index"), folderNames())
end
