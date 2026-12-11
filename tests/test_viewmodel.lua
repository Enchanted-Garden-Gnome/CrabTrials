local t = require("lib.t")
local F = require("lib.fixtures")
local config = require("config")
local viewmodel = require("core.viewmodel")
local S = F.S

local function build(env, ui)
    return viewmodel.build(ui, env.session, env.session.challenges, env.records, config)
end

-- The row for this challenge id (rows follow the sort, not the list order).
local function rowOf(vm, id)
    for _, r in ipairs(vm.rows) do if r.id == id then return r end end
end

local function manyChallenges(n)
    local list = {}
    for i = 1, n do
        list[i] = { id = "c" .. i, name = string.format("Challenge %02d", i), description = "d", scope = "whole_run" }
    end
    return list
end

t.test("rows and paging with the placeholders", function()
    local env = F.newSession()
    env.session:update(S("Lobby", "WaitingToStart", 0, "Gold"))
    local vm = build(env, viewmodel.new())
    t.eq(#vm.rows, 5)
    t.eq(vm.rows[1].selected, true)
    t.eq(vm.rows[2].selected, false)
    t.eq(vm.listPageText, "Page 1 / 1")
    t.eq(vm.footerText, "0 active    0 / 5 beaten")
    t.eq(vm.locked, false)
    t.eq(vm.lockedText, nil)
end)

t.test("detail shows the texts and a row per medal in the chart, lit when earned", function()
    local env = F.newSession()
    env.records:add("placeholder_victory", "Bronze")
    env.records:add("placeholder_victory", "Gold")
    local ui = viewmodel.new()
    viewmodel.selectId(ui, env.session.challenges, "placeholder_victory")
    local vm = build(env, ui)
    t.eq(vm.detail.name, "Placeholder: Win (active islands)")
    t.eq(vm.detail.scopeText, "active islands")
    t.eq(vm.detail.goalText, "Goal: win the run")
    t.eq(vm.detail.description, "Test challenge with no effect.")
    local chart = vm.detail.chart
    t.eq(#chart, 9)
    t.eq({ chart[1].rank, chart[1].lit }, { "Bronze", true })
    t.eq({ chart[2].rank, chart[2].lit }, { "Silver", false })
    t.eq({ chart[3].rank, chart[3].lit }, { "Gold", true })
    t.eq({ chart[9].rank, chart[9].label, chart[9].lit }, { "FullFlex", "Full Flex", false })
    t.eq(chart[8].label, "Prismatic")
end)

t.test("the chart shows each difficulty's wins, attempts, best island and fastest win", function()
    local function c(id) return { id = id, name = "C " .. id, description = "d", scope = "whole_run" } end
    local env = F.newSession({ c("a") })
    local r = env.records
    for _ = 1, 5 do r:addAttempt("a", "Gold") end
    r:addWin("a", "Gold")
    r:add("a", "Gold")
    r:noteIsland("a", "Gold", 28)
    r:noteWinTime("a", "Gold", 41 * 60 + 12)
    r:addAttempt("a", "Diamond")
    r:noteIsland("a", "Diamond", 9)
    r:addAttempt("a", "Prismatic")
    r:noteIsland("a", "Prismatic", 56)
    r:noteWinTime("a", "Prismatic", 2 * 3600 + 5 * 60 + 9)
    local chart = build(env, viewmodel.new()).detail.chart
    local function row(i) local x = chart[i] return { x.rank, x.wins, x.attempts, x.island, x.time } end
    t.eq(row(3), { "Gold", "1", "5", "28", "41:12" })
    t.eq(row(7), { "Diamond", "0", "1", "9", "-" })
    t.eq(row(8), { "Prismatic", "0", "1", "56", "2:05:09" })
    t.eq(row(1), { "Bronze", "-", "-", "-", "-" }, "never played: dashes")
end)

t.test("a challenge with a medal is marked beaten on its row and counted in the footer", function()
    local env = F.newSession()
    env.records:add("placeholder_victory", "Bronze")
    local vm = build(env, viewmodel.new())
    t.eq(rowOf(vm, "placeholder_victory").beaten, true)
    t.eq(rowOf(vm, "placeholder_island1").beaten, false)
    t.eq(vm.footerText, "0 active    1 / 5 beaten")
end)

t.test("active count and on flags follow the session", function()
    local env = F.newSession()
    env.session:update(S("Lobby", "WaitingToStart", 0, "Gold"))
    env.session:setOn("placeholder_island1", true)
    env.session:setOn("placeholder_victory", true)
    local vm = build(env, viewmodel.new())
    t.eq(vm.activeText, "2 active")
    t.eq(vm.rows[1].on, true)
    t.eq(vm.rows[2].on, false)
end)

t.test("locked texts for new and continued runs", function()
    local env = F.newSession()
    env.session:update(S("Lobby", "WaitingToStart", 0, "Gold"))
    env.session:update(S("Arena", "StartedIsland", 1, "Gold"))
    local vm = build(env, viewmodel.new())
    t.eq(vm.locked, true)
    t.eq(vm.lockedText, "Locked during run")

    local store = F.memoryStore()
    store:save("run", { difficulty = "Gold", ids = { "placeholder_island3" }, victory = false, credited = {} })
    local env2 = F.newSession(nil, store)
    env2.session:update(S("Lobby", "WaitingToStart", 0, "Gold"))
    env2.session:update(S("Arena", "StartedIsland", 5, "Gold"))
    t.eq(build(env2, viewmodel.new()).lockedText, "Locked during run - continued run's challenges")
end)

t.test("paging through 33 challenges, 16 per page", function()
    local env = F.newSession(manyChallenges(33))
    local ui = viewmodel.new()
    local vm = build(env, ui)
    t.eq(vm.listPageText, "Page 1 / 3")
    t.eq(#vm.rows, 16)
    viewmodel.select(ui, 16, 33)
    vm = build(env, ui)
    t.eq(vm.listPageText, "Page 2 / 3")
    t.eq(vm.rows[1].id, "c17")
    t.eq(vm.rows[1].selected, true)
    viewmodel.select(ui, 100, 33)
    t.eq(ui.selected, 33)
    viewmodel.select(ui, -100, 33)
    t.eq(ui.selected, 1)
    viewmodel.page(ui, 1, 33)
    t.eq(build(env, ui).listPageText, "Page 2 / 3")
end)

t.test("selectId jumps to the challenge", function()
    local env = F.newSession(manyChallenges(33))
    local ui = viewmodel.new()
    viewmodel.selectId(ui, env.session.challenges, "c17")
    t.eq(ui.selected, 17)
    local vm = build(env, ui)
    t.eq(vm.listPageText, "Page 2 / 3")
    t.eq(vm.detail.name, "Challenge 17")
end)

t.test("no challenges at all", function()
    local env = F.newSession({})
    local vm = build(env, viewmodel.new())
    t.eq(#vm.rows, 0)
    t.eq(vm.detail, nil)
    t.eq(vm.listPageText, "Page 1 / 1")
    t.eq(vm.footerText, "0 active    0 / 0 beaten")
end)

t.test("the hint names the configured hotkey", function()
    local env = F.newSession()
    local old = config.Hotkey
    config.Hotkey = "F8"
    local vm = build(env, viewmodel.new())
    config.Hotkey = old
    t.ok(vm.hint:find("^F8 close"), vm.hint)
end)

t.test("unmet start requirements show on the row, in the detail and in the footer", function()
    local function c(id, extra)
        local ch = { id = id, name = "C " .. id, description = "d", scope = "whole_run" }
        for k, v in pairs(extra or {}) do ch[k] = v end
        return ch
    end
    local env = F.newSession({
        c("free"),
        c("needs", { canStart = function() return false, "C needs: equip the Minigun to start the run" end }),
    })
    local ui = viewmodel.new()
    local vm = build(env, ui)
    t.eq(vm.rows[2].needs, false, "switched off: nothing to meet")
    t.eq(vm.lockedText, nil)
    env.session:setOn("needs", true)
    ui.selected = 2
    vm = build(env, ui)
    t.eq(vm.rows[1].needs, false)
    t.eq(vm.rows[2].needs, true)
    t.eq(vm.detail.requirement, "equip the Minigun to start the run")
    t.ok(vm.lockedText and vm.lockedText:find("1 start requirement", 1, true), vm.lockedText)
    ui.selected = 1
    vm = build(env, ui)
    t.eq(vm.detail.requirement, nil)
end)

local function rated()
    local function c(id, name, stars) return { id = id, name = name, description = "d", scope = "whole_run", stars = stars } end
    return { c("a", "Ninja", 2), c("b", "Chaos", 1), c("c", "Apex", 3), c("d", "Greedy", 1), c("e", "Peasant", 2) }
end
local function ids(vm) local out = {} for i, r in ipairs(vm.rows) do out[i] = r.id end return out end

t.test("rows show each challenge's stars", function()
    local env = F.newSession(rated())
    local vm = build(env, viewmodel.new())
    t.eq(vm.rows[1].stars, 1)
    t.eq(vm.rows[5].stars, 3)
end)

t.test("sorting: by difficulty by default (ties A-Z), then A-Z (ties by stars), then back", function()
    local env = F.newSession(rated())
    local ui = viewmodel.new()
    local vm = build(env, ui)
    t.eq(vm.sortText, "Sort: Difficulty")
    t.eq(ids(vm), { "b", "d", "a", "e", "c" })   -- 1: Chaos, Greedy; 2: Ninja, Peasant; 3: Apex
    viewmodel.cycleSort(ui, env.session.challenges)
    vm = build(env, ui)
    t.eq(vm.sortText, "Sort: A-Z")
    t.eq(ids(vm), { "c", "b", "d", "a", "e" })   -- Apex, Chaos, Greedy, Ninja, Peasant
    viewmodel.cycleSort(ui, env.session.challenges)
    vm = build(env, ui)
    t.eq(vm.sortText, "Sort: Difficulty")
    t.eq(ids(vm), { "b", "d", "a", "e", "c" })
end)

t.test("A-Z breaks name ties by stars", function()
    local function c(id, stars) return { id = id, name = "Same", description = "d", scope = "whole_run", stars = stars } end
    local env = F.newSession({ c("x", 3), c("y", 1), c("z", 2) })
    local ui = viewmodel.new()
    viewmodel.cycleSort(ui, env.session.challenges)
    t.eq(ids(build(env, ui)), { "y", "z", "x" })
end)

t.test("the selection stays on the same challenge when the sort changes", function()
    local env = F.newSession(rated())
    local ui = viewmodel.new()
    viewmodel.selectId(ui, env.session.challenges, "c")   -- Apex: 5th by difficulty
    t.eq(ui.selected, 5)
    viewmodel.cycleSort(ui, env.session.challenges)      -- A-Z: Apex is 1st
    local vm = build(env, ui)
    t.eq(ui.selected, 1)
    t.eq(vm.detail.name, "Apex")
    t.eq(viewmodel.selectedId(ui, env.session.challenges), "c")
end)

t.test("can't-be-combined: the detail lists them, a clashing row is flagged", function()
    local function c(id, extra)
        local ch = { id = id, name = "C " .. id, description = "d", scope = "whole_run" }
        for k, v in pairs(extra or {}) do ch[k] = v end
        return ch
    end
    local env = F.newSession({ c("luck", { incompatible = { "gang", "real" } }), c("gang"), c("real"), c("free") })
    local ui = viewmodel.new()
    viewmodel.selectId(ui, env.session.challenges, "luck")
    local vm = build(env, ui)
    t.eq(vm.detail.incompatibleText, "Can't be combined with C gang, C real")
    t.eq(rowOf(vm, "luck").clashes, false)
    viewmodel.selectId(ui, env.session.challenges, "free")
    t.eq(build(env, ui).detail.incompatibleText, nil)
    env.session:setOn("gang", true)
    vm = build(env, ui)
    t.eq({ rowOf(vm, "luck").clashes, rowOf(vm, "gang").clashes, rowOf(vm, "real").clashes, rowOf(vm, "free").clashes },
        { true, false, false, false })
end)

return t.run()
