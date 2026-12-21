-- What the menu shows, as plain data. The UMG layer only draws this.
local registry = require("core.registry")

local viewmodel = {}

viewmodel.ROWS = 15   -- challenge rows per page (fills the list down to the pager)
viewmodel.TILES = 16  -- record tiles per page (4 columns)

function viewmodel.new()
    return { tab = "challenges", selected = 1, listPage = 1, tilePage = 1, sort = "stars", setting = 1 }
end

viewmodel.TABS = { "challenges", "records", "settings" }

-- Sort orders: by difficulty (stars, easiest first, ties A-Z) - the default -, A-Z (ties by stars),
-- or completed first (beaten challenges, then the rest, each part by difficulty).
viewmodel.SORTS = { "stars", "name", "completed" }
local SORT_TEXT = { stars = "Sort: Difficulty", name = "Sort: A-Z", completed = "Sort: Completed" }

local function starsOf(c) return tonumber(c.stars) or 0 end
local function nameOf(c) return (c.name or ""):lower() end

-- The challenges in the menu's current order (a new list; the original is left alone).
-- records (core/records.lua) is only needed for the completed sort; without it nothing counts as beaten.
function viewmodel.ordered(ui, challenges, records)
    local list = {}
    for i, c in ipairs(challenges) do
        list[i] = { c = c, i = i, beaten = records ~= nil and records:best(c.id) ~= nil }
    end
    local sort = ui.sort or "stars"
    do
        table.sort(list, function(a, b)
            local sa, sb, na, nb = starsOf(a.c), starsOf(b.c), nameOf(a.c), nameOf(b.c)
            if sort == "completed" and a.beaten ~= b.beaten then return a.beaten end
            if sort ~= "name" then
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

function viewmodel.selectedId(ui, challenges, records)
    local c = viewmodel.ordered(ui, challenges, records)[ui.selected]
    return c and c.id
end

-- Next sort order; the selection stays on the same challenge and the tab stays open.
function viewmodel.cycleSort(ui, challenges, records)
    local id = viewmodel.selectedId(ui, challenges, records)
    local idx = 1
    for i, s in ipairs(viewmodel.SORTS) do if s == (ui.sort or "stars") then idx = i end end
    ui.sort = viewmodel.SORTS[idx % #viewmodel.SORTS + 1]
    if id then viewmodel.selectId(ui, challenges, id, records) end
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

function viewmodel.setTab(ui, tab)
    ui.tab = tab
end

-- The next (delta 1) or previous (-1) tab; stops at the first and last.
function viewmodel.stepTab(ui, delta)
    local at = 1
    for i, tab in ipairs(viewmodel.TABS) do if tab == ui.tab then at = i end end
    ui.tab = viewmodel.TABS[clamp(at + delta, 1, #viewmodel.TABS)]
end

-- Settings tab: move the selection by delta among count settings.
function viewmodel.selectSetting(ui, delta, count)
    ui.setting = clamp((ui.setting or 1) + delta, 1, math.max(1, count))
end

-- A page forward / back: the list's on the Challenges tab, the tiles' on the Records tab.
function viewmodel.page(ui, delta, count)
    if ui.tab == "records" then
        ui.tilePage = clamp((ui.tilePage or 1) + delta, 1, pageCount(count, viewmodel.TILES))
    else
        viewmodel.select(ui, delta * viewmodel.ROWS, count)
    end
end

function viewmodel.selectId(ui, challenges, id, records)
    challenges = viewmodel.ordered(ui, challenges, records)
    for i, c in ipairs(challenges) do
        if c.id == id then
            ui.selected = 1
            viewmodel.select(ui, i - 1, #challenges)
            return
        end
    end
end

-- 2472 -> "41:12", 7509 -> "2:05:09"
-- The text in a challenge's details: describe() when it has one (text that follows a setting),
-- otherwise its description.
local function describe(c)
    if type(c.describe) == "function" then
        local ok, text = pcall(c.describe)
        if ok and type(text) == "string" then return text end
    end
    return c.description
end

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

-- "Won 1 of 5 runs" / "Not tried yet" (records tile). Counts every difficulty once: a full-flex
-- run is also counted under its difficulty, so the full-flex medal's own stats are left out.
local function tileStats(records, config, id)
    local tries, wins = 0, 0
    for _, rank in ipairs(config.Ranks) do
        local st = records:stats(id, rank)
        tries, wins = tries + st.attempts, wins + st.wins
    end
    if tries == 0 then return "Not tried yet" end
    return string.format("Won %d of %d run%s", wins, tries, tries == 1 and "" or "s")
end

-- A records tile was clicked: show that challenge on the Challenges tab.
function viewmodel.openTile(ui, challenges, records, id)
    viewmodel.selectId(ui, challenges, id, records)
    ui.tab = "challenges"
end

-- HINTS: the key help line under the menu, per tab.
local HINTS = {
    challenges = "%s close  |  Click switch or Space to toggle  |  Up/Down select  |  Left/Right tab  |  PgUp/PgDn page",
    records = "%s close  |  Click a tile to open it  |  Left/Right tab  |  PgUp/PgDn page",
    settings = "%s close  |  Click < > or Space to change  |  Up/Down select  |  Left/Right tab",
}

-- extra (optional): { settings = core/settings object, dataDir = where records are saved,
--   players = how many players are in the game }
function viewmodel.build(ui, session, challenges, records, config, extra)
    extra = extra or {}
    challenges = viewmodel.ordered(ui, challenges, records)
    local count = #challenges
    ui.tab = ui.tab or "challenges"
    ui.selected = clamp(ui.selected, 1, math.max(1, count))
    ui.listPage = math.floor((ui.selected - 1) / viewmodel.ROWS) + 1
    ui.tilePage = clamp(ui.tilePage or 1, 1, pageCount(count, viewmodel.TILES))

    local vm = { tab = ui.tab, rows = {}, tiles = {}, sortText = SORT_TEXT[ui.sort or "stars"] }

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
            description = describe(c),
            goalText = registry.goalText(c),
            -- "Gangster: equip the Minigun ..." -> "equip the Minigun ..." (the name is the title)
            requirement = needs[c.id] and (needs[c.id]:gsub("^" .. c.name:gsub("%p", "%%%0") .. ":%s*", "")),
            chart = chartOf(records, config, c.id),
        }
        local others = session:incompatibleNames(c.id)
        if #others > 0 then vm.detail.incompatibleText = "Can't be combined with " .. table.concat(others, ", ") end
    end

    local tileFirst = (ui.tilePage - 1) * viewmodel.TILES + 1
    for i = tileFirst, math.min(count, tileFirst + viewmodel.TILES - 1) do
        local tc = challenges[i]
        vm.tiles[#vm.tiles + 1] = { id = tc.id, name = tc.name, stars = tc.stars, bestRank = records:best(tc.id),
            statsText = tileStats(records, config, tc.id) }
    end
    vm.tilePageText = string.format("Page %d / %d", ui.tilePage, pageCount(count, viewmodel.TILES))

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
    vm.hint = string.format(HINTS[vm.tab] or HINTS.challenges, (config and config.Hotkey) or "F5")

    -- Settings tab
    vm.settings = {}
    if extra.settings then
        local rows = extra.settings:rows()
        ui.setting = clamp(ui.setting or 1, 1, math.max(1, #rows))
        for i, r in ipairs(rows) do
            vm.settings[i] = { key = r.key, label = r.label, value = r.value, selected = i == ui.setting }
        end
    end
    vm.settingsNote = "Changes take effect at once and are saved." ..
        (extra.dataDir and ("\nYour records and settings are saved in " .. extra.dataDir) or "")

    -- Hosting other players: the rules would apply to them too.
    local others = (tonumber(extra.players) or 1) - 1
    if others > 0 then
        vm.warnText = string.format("%d other player%s in this game: the challenges' rules apply to them too",
            others, others == 1 and " is" or "s are")
    end
    return vm
end

return viewmodel
