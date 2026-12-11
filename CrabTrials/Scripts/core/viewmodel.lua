-- What the menu shows, as plain data. The UMG layer only draws this.
local registry = require("core.registry")

local viewmodel = {}

viewmodel.ROWS = 16   -- challenge rows per page (fills the list down to the pager)

function viewmodel.new()
    return { selected = 1, listPage = 1, sort = "stars" }
end

-- Sort orders: by difficulty (stars, easiest first, ties A-Z) - the default - or A-Z (ties by stars).
viewmodel.SORTS = { "stars", "name" }
local SORT_TEXT = { stars = "Sort: Difficulty", name = "Sort: A-Z" }

local function starsOf(c) return tonumber(c.stars) or 0 end
local function nameOf(c) return (c.name or ""):lower() end

-- The challenges in the menu's current order (a new list; the original is left alone).
function viewmodel.ordered(ui, challenges)
    local list = {}
    for i, c in ipairs(challenges) do list[i] = { c = c, i = i } end
    local sort = ui.sort or "stars"
    do
        table.sort(list, function(a, b)
            local sa, sb, na, nb = starsOf(a.c), starsOf(b.c), nameOf(a.c), nameOf(b.c)
            if sort == "stars" then
                if sa ~= sb then return sa < sb end
                if na ~= nb then return na < nb end
            else
                if na ~= nb then return na < nb end
                if sa ~= sb then return sa < sb end
            end
            return a.i < b.i
        end)
    end
    local out = {}
    for i, e in ipairs(list) do out[i] = e.c end
    return out
end

function viewmodel.selectedId(ui, challenges)
    local c = viewmodel.ordered(ui, challenges)[ui.selected]
    return c and c.id
end

-- Next sort order; the selection stays on the same challenge.
function viewmodel.cycleSort(ui, challenges)
    local id = viewmodel.selectedId(ui, challenges)
    local idx = 1
    for i, s in ipairs(viewmodel.SORTS) do if s == (ui.sort or "stars") then idx = i end end
    ui.sort = viewmodel.SORTS[idx % #viewmodel.SORTS + 1]
    if id then viewmodel.selectId(ui, challenges, id) end
end

local function pageCount(count, per)
    return math.max(1, math.ceil(count / per))
end

local function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

function viewmodel.select(ui, delta, count)
    ui.selected = clamp(ui.selected + delta, 1, math.max(1, count))
    ui.listPage = math.floor((ui.selected - 1) / viewmodel.ROWS) + 1
end

function viewmodel.page(ui, delta, count)
    viewmodel.select(ui, delta * viewmodel.ROWS, count)
end

function viewmodel.selectId(ui, challenges, id)
    challenges = viewmodel.ordered(ui, challenges)
    for i, c in ipairs(challenges) do
        if c.id == id then
            ui.selected = 1
            viewmodel.select(ui, i - 1, #challenges)
            return
        end
    end
end

-- 2472 -> "41:12", 7509 -> "2:05:09"
local function clock(seconds)
    seconds = math.floor(seconds + 0.5)
    local h, m, s = seconds // 3600, (seconds % 3600) // 60, seconds % 60
    if h > 0 then return string.format("%d:%02d:%02d", h, m, s) end
    return string.format("%d:%02d", m, s)
end

-- The details chart: one row per medal (every difficulty, then the full-flex medal) with the
-- challenge's wins, attempts, best island and fastest win there. Never played there: dashes.
local function chartOf(records, config, id)
    local chart = {}
    for i, rank in ipairs(config.Medals) do
        local st = records:stats(id, rank)
        local played = st.attempts > 0 or st.wins > 0 or st.bestIsland ~= nil
        local flex = config.FullFlex
        chart[i] = {
            rank = rank,
            label = (flex and rank == flex.medal and flex.label) or rank,   -- "Full Flex"
            lit = records:has(id, rank),
            wins = played and tostring(st.wins) or "-",
            attempts = played and tostring(st.attempts) or "-",
            island = st.bestIsland and tostring(st.bestIsland) or "-",
            time = st.bestTime and clock(st.bestTime) or "-",
        }
    end
    return chart
end

function viewmodel.build(ui, session, challenges, records, config)
    challenges = viewmodel.ordered(ui, challenges)
    local count = #challenges
    ui.selected = clamp(ui.selected, 1, math.max(1, count))
    ui.listPage = math.floor((ui.selected - 1) / viewmodel.ROWS) + 1

    local vm = { rows = {}, sortText = SORT_TEXT[ui.sort or "stars"] }

    -- Start requirements of switched-on challenges that aren't met yet (empty during a run).
    local needs = {}
    local blockers = session:startBlockers()
    for _, b in ipairs(blockers) do needs[b.id] = b.message end

    local first = (ui.listPage - 1) * viewmodel.ROWS + 1
    for i = first, math.min(count, first + viewmodel.ROWS - 1) do
        local c = challenges[i]
        local on = session:isOn(c.id)
        vm.rows[#vm.rows + 1] = { id = c.id, name = c.name, on = on, selected = i == ui.selected,
            needs = needs[c.id] ~= nil, stars = c.stars,
            beaten = records:best(c.id) ~= nil,   -- won on at least one difficulty
            -- can't be switched on right now: a switched-on challenge it can't be combined with
            clashes = not on and not session:isLocked() and #session:clashes(c.id) > 0 }
    end
    vm.listPageText = string.format("Page %d / %d", ui.listPage, pageCount(count, viewmodel.ROWS))

    local c = challenges[ui.selected]
    if c then
        vm.detail = {
            name = c.name,
            scopeText = registry.scopeText(c),
            description = c.description,
            goalText = registry.goalText(c),
            -- "Gangster: equip the Minigun ..." -> "equip the Minigun ..." (the name is the title)
            requirement = needs[c.id] and (needs[c.id]:gsub("^" .. c.name:gsub("%p", "%%%0") .. ":%s*", "")),
            chart = chartOf(records, config, c.id),
        }
        local others = session:incompatibleNames(c.id)
        if #others > 0 then vm.detail.incompatibleText = "Can't be combined with " .. table.concat(others, ", ") end
    end

    local ids = {}
    for i, ch in ipairs(challenges) do ids[i] = ch.id end
    vm.activeText = string.format("%d active", #session:onIds())
    vm.footerText = string.format("%s    %d / %d beaten", vm.activeText, records:countCompleted(ids), count)

    vm.locked = session:isLocked()
    if #blockers > 0 then
        vm.lockedText = string.format("%d start requirement%s not met - New Run won't open", #blockers,
            #blockers == 1 and "" or "s")
    end
    if vm.locked then
        local info = session:runInfo()
        vm.lockedText = (info and info.restored) and "Locked during run - continued run's challenges"
            or "Locked during run"
    end
    vm.hint = string.format("%s close  |  Click switch or Space to toggle  |  Up/Down select  |  Left/Right page",
        (config and config.Hotkey) or "F5")
    return vm
end

return viewmodel
