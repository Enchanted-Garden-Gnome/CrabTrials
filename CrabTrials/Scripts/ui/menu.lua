--[[
    The Crab Trials menu, three tabs:
      Challenges - the challenge list (switches) and the selected challenge's details, with a chart
                   of its medals and stats per difficulty;
      Records    - a grid of challenge tiles with the best medal won, the difficulty and the runs played;
      Settings   - the menu key, Grounded's unstuck key and the detailed log (core/settings.lua).
    Draws core/viewmodel.lua output.
--]]
local W = require("ui.widgets")
local viewmodel = require("core.viewmodel")
local settingsModule = require("core.settings")

local C, T = W.COLORS, W.TEXT
local margin = W.margin

local LAYOUT = {
    width = 1000,
    height = 830,
    listWidth = 430,
    rowHeight = 40,
    chartMedal = 20,
    chartRankWidth = 114,
    chartRowHeight = 25,
    tileMedal = 40,
    tileWidth = 222,
    tileHeight = 132,
    columns = 4,
    settingRowHeight = 44,
    settingValueWidth = 130,
}

-- Chart columns (core/viewmodel.lua chart row fields)
local CHART_COLUMNS = {
    { key = "wins", title = "Wins", width = 62 },
    { key = "attempts", title = "Attempts", width = 84 },
    { key = "island", title = "Best island", width = 104 },
    { key = "time", title = "Fastest win", width = 104 },
}

local DIM_MEDAL = { R = 1, G = 1, B = 1, A = 0.18 }
local EMPTY_MEDAL = { R = 0.15, G = 0.17, B = 0.22, A = 0.6 }

local Menu = {}
Menu.__index = Menu

local menu = {}

-- opts: { session, challenges, records, config, gamestate, log,
--         settings (core/settings), onSettingsChanged (called after a setting changed), dataDir }
function menu.new(opts)
    local self = setmetatable(opts, Menu)
    self.ui = viewmodel.new()
    self.open = false
    self.built = nil
    return self
end

------------------------------------------------------------------------
-- Building
------------------------------------------------------------------------

-- A challenge's difficulty: up to 5 small gold diamonds (the game's font has no star glyph).
-- Returns the box and the stars in it; setStars shows the first n.
local function starRow(tree)
    local box = W.new("HorizontalBox", tree, "Stars")
    local stars = {}
    for s = 1, 5 do
        local img = W.new("Image", tree, "Star")
        img:SetColorAndOpacity(T.star)
        img:SetRenderTransformAngle(45)
        -- the sized box is what's hidden: hiding only the image would leave its margins behind
        stars[s] = W.sized(tree, 10, 10, img)
        W.addH(box, stars[s], W.SIZE_AUTO, margin(3, 0, 3, 0))
    end
    return box, stars
end

local function setStars(stars, n)
    for s, star in ipairs(stars) do
        star:SetVisibility(s <= (n or 0) and W.Visibility.HitTestInvisible or W.Visibility.Collapsed)
    end
end

function Menu:build()
    local gameInstance = W.owner()
    if not gameInstance then return nil end

    local root = W.new("UserWidget", gameInstance, "Menu")
    local tree = W.new("WidgetTree", root, "Tree")
    root.WidgetTree = tree
    root.bIsFocusable = true
    local canvas = W.new("CanvasPanel", tree, "Canvas")
    tree.RootWidget = canvas

    local b = { root = root, clickables = {}, rows = {}, chart = {}, tiles = {}, tabs = {}, settingRows = {} }
    local function clickable(widget, action) b.clickables[#b.clickables + 1] = { widget = widget, action = action } end

    local panel = W.box(tree, C.panel, margin(22, 18))
    panel:SetVisibility(W.Visibility.Visible)
    panel:SetClipping(W.CLIP_TO_BOUNDS)
    local slot = canvas:AddChildToCanvas(panel)
    local layout = slot.LayoutData
    layout.Anchors.Minimum.X = 0.5
    layout.Anchors.Minimum.Y = 0.5
    layout.Anchors.Maximum.X = 0.5
    layout.Anchors.Maximum.Y = 0.5
    layout.Alignment.X = 0.5
    layout.Alignment.Y = 0.5
    layout.Offsets.Left = 0.0
    layout.Offsets.Top = 0.0
    layout.Offsets.Right = LAYOUT.width
    layout.Offsets.Bottom = LAYOUT.height

    local main = W.new("VerticalBox", tree, "Main")
    panel:SetContent(main)

    -- Header
    local header = W.new("HorizontalBox", tree, "Header")
    W.addH(header, W.label(tree, 26, T.accent, "CRAB TRIALS").frame, W.SIZE_FILL)
    -- sort: Difficulty -> A-Z -> Completed (both tabs)
    local sortButton = W.button(tree, "Sort: Difficulty", 13, C.button, margin(12, 5))
    W.addH(header, sortButton.frame, W.SIZE_AUTO, margin(0, 0, 8, 0))
    clickable(sortButton.frame, function() viewmodel.cycleSort(self.ui, self.challenges, self.records) end)
    b.sortButton = sortButton
    local close = W.button(tree, "Close  (" .. self.config.Hotkey .. ")", 13, C.button, margin(12, 5))
    W.addH(header, close.frame)
    b.closeButton = close
    clickable(close.frame, function() self:setOpen(false) end)
    W.addV(main, header, margin(0, 0, 0, 12))

    -- Tabs: label box with a thin accent bar under the active one
    local tabRow = W.new("HorizontalBox", tree, "Tabs")
    for i, spec in ipairs({ { "challenges", "Challenges" }, { "records", "Records" }, { "settings", "Settings" } }) do
        local col = W.new("VerticalBox", tree, "TabCol")
        local button = W.button(tree, spec[2], 15, C.tab, margin(22, 7))
        W.addV(col, button.frame, nil, W.HAlign.Fill)
        local bar = W.box(tree, C.clear)
        W.addV(col, W.sized(tree, nil, 2, bar), nil, W.HAlign.Fill)
        W.addH(tabRow, col, W.SIZE_AUTO, margin(0, 0, 6, 0), W.VAlign.Fill)
        b.tabs[i] = { id = spec[1], frame = button.frame, bar = bar }
        clickable(button.frame, function() viewmodel.setTab(self.ui, spec[1]) end)
    end
    W.addV(main, tabRow, margin(0, 0, 0, 12))

    -- Body: both tab pages, only one visible
    local body = W.new("Overlay", tree, "Body")
    b.challengesPage = self:buildChallengesPage(tree, clickable, b)
    b.recordsPage = self:buildRecordsPage(tree, clickable, b)
    b.settingsPage = self:buildSettingsPage(tree, clickable, b)
    for _, pageWidget in ipairs({ b.challengesPage, b.recordsPage, b.settingsPage }) do
        local overlaySlot = body:AddChildToOverlay(pageWidget)
        overlaySlot:SetHorizontalAlignment(W.HAlign.Fill)
        overlaySlot:SetVerticalAlignment(W.VAlign.Fill)
    end
    W.addV(main, body):SetSize(W.SIZE_FILL)

    -- Hosting other players: the rules apply to them too (takes no room otherwise)
    b.warn = W.label(tree, 14, T.warn)
    b.warn.text:SetAutoWrapText(true)
    W.addV(main, b.warn.frame, margin(0, 8, 0, 0), W.HAlign.Fill)

    -- Footer
    local footer = W.new("HorizontalBox", tree, "Footer")
    b.footerLeft = W.label(tree, 14, T.dim)
    W.addH(footer, b.footerLeft.frame, W.SIZE_FILL)
    b.lockedLabel = W.label(tree, 14, T.warn)
    W.addH(footer, b.lockedLabel.frame)
    W.addV(main, footer, margin(0, 10, 0, 0))
    b.hint = W.label(tree, 12, T.faint)
    W.addV(main, b.hint.frame, margin(0, 4, 0, 0), W.HAlign.Center)

    root:AddToViewport(1001)
    return b
end

function Menu:buildChallengesPage(tree, clickable, b)
    local page = W.new("HorizontalBox", tree, "ChallengesPage")

    -- Left: list of rows (switch + name) and a pager
    local list = W.new("VerticalBox", tree, "List")
    for i = 1, viewmodel.ROWS do
        local line = W.new("HorizontalBox", tree, "RowLine")
        local switchLabel = W.label(tree, 11, T.white, "OFF")
        switchLabel.text:SetJustification(W.JUSTIFY_CENTER)
        local switch = W.box(tree, C.switchOff, margin(0, 3), switchLabel.frame)
        switch:SetHorizontalAlignment(W.HAlign.Center)
        switch:SetVerticalAlignment(W.VAlign.Center)
        switch:SetVisibility(W.Visibility.Visible)
        W.addH(line, W.sized(tree, 46, 22, switch), W.SIZE_AUTO, margin(0, 0, 12, 0))
        local name = W.label(tree, 15)
        W.addH(line, name.frame, W.SIZE_FILL)
        local starBox, stars = starRow(tree)   -- right-aligned
        W.addH(line, starBox, W.SIZE_AUTO, margin(8, 0, 2, 0))
        local frame = W.box(tree, C.clear, margin(10, 4), line)
        frame:SetVisibility(W.Visibility.Visible)
        W.addV(list, W.sized(tree, nil, LAYOUT.rowHeight, frame))
        b.rows[i] = { frame = frame, switch = switch, switchLabel = switchLabel, name = name, stars = stars }
        -- the switch is registered first so a click on it toggles instead of just selecting
        clickable(switch, function() self:clickSwitch(i) end)
        clickable(frame, function() self:clickRow(i) end)
    end
    local pager = W.new("HorizontalBox", tree, "Pager")
    local prev = W.button(tree, "<", 13, C.button, margin(12, 4))
    W.addH(pager, prev.frame)
    clickable(prev.frame, function() self:page(-1) end)
    b.listPage = W.label(tree, 13, T.dim)
    b.listPage.text:SetJustification(W.JUSTIFY_CENTER)
    W.addH(pager, b.listPage.frame, W.SIZE_FILL)
    local nextB = W.button(tree, ">", 13, C.button, margin(12, 4))
    W.addH(pager, nextB.frame)
    clickable(nextB.frame, function() self:page(1) end)
    -- the pager sits at the bottom of the panel: a spacer takes the room between it and the rows
    local filler = W.new("Spacer", tree, "ListFiller")
    W.addV(list, filler):SetSize(W.SIZE_FILL)
    W.addV(list, pager)
    W.addH(page, W.sized(tree, LAYOUT.listWidth, nil, list), W.SIZE_AUTO, nil, W.VAlign.Fill)

    -- Right: details
    local detail = W.new("VerticalBox", tree, "Detail")
    b.detailName = W.label(tree, 22)
    b.detailName.text:SetAutoWrapText(true)
    W.addV(detail, b.detailName.frame, margin(0, 0, 0, 6), W.HAlign.Fill)
    b.detailScope = W.label(tree, 12, T.dim)
    W.addV(detail, W.box(tree, C.tag, margin(8, 3), b.detailScope.frame), margin(0, 0, 0, 12), W.HAlign.Left)
    b.detailText = W.label(tree, 15)
    b.detailText.text:SetAutoWrapText(true)
    W.addV(detail, b.detailText.frame, margin(0, 0, 0, 12), W.HAlign.Fill)
    b.detailGoal = W.label(tree, 14, T.accent)
    W.addV(detail, b.detailGoal.frame, margin(0, 0, 0, 16))
    -- Unmet start requirement of the selected challenge (empty otherwise)
    b.detailNeeds = W.label(tree, 14, T.warn)
    b.detailNeeds.text:SetAutoWrapText(true)
    W.addV(detail, b.detailNeeds.frame, margin(0, 0, 0, 16), W.HAlign.Fill)
    -- Challenges the selected one can't be combined with (empty if none)
    b.detailIncompatible = W.label(tree, 13, T.dim)
    b.detailIncompatible.text:SetAutoWrapText(true)
    W.addV(detail, b.detailIncompatible.frame, margin(0, 0, 0, 16), W.HAlign.Fill)
    W.addV(detail, self:buildChart(tree, b))
    local detailBox = W.box(tree, C.section, margin(18, 16), detail)
    detailBox:SetClipping(W.CLIP_TO_BOUNDS)
    W.addH(page, detailBox, W.SIZE_FILL, margin(16, 0, 0, 0), W.VAlign.Fill)
    return page
end

-- The stats chart: a header row, then one row per medal (medal icon + name, then the columns).
function Menu:buildChart(tree, b)
    local chart = W.new("VerticalBox", tree, "Chart")
    local function cell(row, width, label)
        label.text:SetJustification(W.JUSTIFY_CENTER)
        W.addH(row, W.sized(tree, width, nil, label.frame), W.SIZE_AUTO, nil, W.VAlign.Center)
    end
    local head = W.new("HorizontalBox", tree, "ChartHead")
    W.addH(head, W.sized(tree, LAYOUT.chartRankWidth, nil, W.label(tree, 12, T.dim, "Difficulty").frame))
    for _, col in ipairs(CHART_COLUMNS) do cell(head, col.width, W.label(tree, 12, T.dim, col.title)) end
    W.addV(chart, head, margin(0, 0, 0, 4))
    for i = 1, #self.config.Medals do
        local row = W.new("HorizontalBox", tree, "ChartRow")
        local rankBox = W.new("HorizontalBox", tree, "ChartRank")
        local icon = W.icon(tree, LAYOUT.chartMedal)
        W.addH(rankBox, icon.box, W.SIZE_AUTO, margin(0, 0, 6, 0), W.VAlign.Center)
        local rank = W.label(tree, 13)
        W.addH(rankBox, rank.frame, W.SIZE_AUTO, nil, W.VAlign.Center)
        W.addH(row, W.sized(tree, LAYOUT.chartRankWidth, LAYOUT.chartRowHeight, rankBox))
        local cells = {}
        for _, col in ipairs(CHART_COLUMNS) do
            local label = W.label(tree, 13)
            cell(row, col.width, label)
            cells[col.key] = label
        end
        W.addV(chart, row)
        b.chart[i] = { icon = icon, rank = rank, cells = cells }
    end
    return chart
end

-- The Records tab: 4 x 4 tiles (best medal, name, difficulty, runs) and a pager. A click on a
-- tile opens that challenge on the Challenges tab.
function Menu:buildRecordsPage(tree, clickable, b)
    local page = W.new("VerticalBox", tree, "RecordsPage")
    local grid = W.new("VerticalBox", tree, "Grid")
    local per = LAYOUT.columns
    for r = 1, viewmodel.TILES // per do
        local line = W.new("HorizontalBox", tree, "TileLine")
        for c = 1, per do
            local i = (r - 1) * per + c
            local tileBox = W.new("VerticalBox", tree, "Tile")
            local medal = W.icon(tree, LAYOUT.tileMedal)
            W.addV(tileBox, medal.box, margin(0, 0, 0, 6), W.HAlign.Center)
            local name = W.label(tree, 13)
            name.text:SetJustification(W.JUSTIFY_CENTER)
            name.text:SetAutoWrapText(true)
            W.addV(tileBox, name.frame, margin(0, 0, 0, 4), W.HAlign.Fill)
            local starBox, stars = starRow(tree)
            W.addV(tileBox, starBox, margin(0, 2, 0, 6), W.HAlign.Center)
            local stats = W.label(tree, 11, T.dim)
            W.addV(tileBox, stats.frame, nil, W.HAlign.Center)
            local frame = W.box(tree, C.tile, margin(8, 8), tileBox)
            frame:SetClipping(W.CLIP_TO_BOUNDS)
            frame:SetVisibility(W.Visibility.Visible)
            W.addH(line, W.sized(tree, LAYOUT.tileWidth, LAYOUT.tileHeight, frame), W.SIZE_AUTO,
                margin(0, 0, c < per and 10 or 0, 0))
            b.tiles[i] = { frame = frame, medal = medal, name = name, stars = stars, stats = stats }
            clickable(frame, function() self:clickTile(i) end)
        end
        W.addV(grid, line, margin(0, 0, 0, 10))
    end
    W.addV(page, grid)
    local filler = W.new("Spacer", tree, "GridFiller")
    W.addV(page, filler):SetSize(W.SIZE_FILL)
    local pager = W.new("HorizontalBox", tree, "TilePager")
    local prev = W.button(tree, "<", 13, C.button, margin(12, 4))
    W.addH(pager, prev.frame)
    clickable(prev.frame, function() self:page(-1) end)
    b.tilePage = W.label(tree, 13, T.dim)
    b.tilePage.text:SetJustification(W.JUSTIFY_CENTER)
    W.addH(pager, b.tilePage.frame, W.SIZE_FILL)
    local nextB = W.button(tree, ">", 13, C.button, margin(12, 4))
    W.addH(pager, nextB.frame)
    clickable(nextB.frame, function() self:page(1) end)
    W.addV(page, pager, nil, W.HAlign.Fill)
    return page
end

-- The Settings tab: a row per setting (name, then < value >) and a note on where things are saved.
function Menu:buildSettingsPage(tree, clickable, b)
    local page = W.new("VerticalBox", tree, "SettingsPage")
    for i = 1, #settingsModule.OPTIONS do
        local line = W.new("HorizontalBox", tree, "SettingLine")
        local name = W.label(tree, 15)
        W.addH(line, name.frame, W.SIZE_FILL, nil, W.VAlign.Center)
        local prev = W.button(tree, "<", 13, C.button, margin(12, 4))
        W.addH(line, prev.frame, W.SIZE_AUTO, nil, W.VAlign.Center)
        local value = W.label(tree, 15, T.accent)
        value.text:SetJustification(W.JUSTIFY_CENTER)
        W.addH(line, W.sized(tree, LAYOUT.settingValueWidth, nil, value.frame), W.SIZE_AUTO, margin(8, 0), W.VAlign.Center)
        local nextB = W.button(tree, ">", 13, C.button, margin(12, 4))
        W.addH(line, nextB.frame, W.SIZE_AUTO, nil, W.VAlign.Center)
        local frame = W.box(tree, C.clear, margin(12, 4), line)
        frame:SetVisibility(W.Visibility.Visible)
        W.addV(page, W.sized(tree, nil, LAYOUT.settingRowHeight, frame), margin(0, 0, 0, 4))
        b.settingRows[i] = { frame = frame, name = name, value = value }
        -- the buttons first, so a click on one changes the value instead of just selecting the row
        clickable(prev.frame, function() self:changeSetting(i, -1) end)
        clickable(nextB.frame, function() self:changeSetting(i, 1) end)
        clickable(frame, function() self.ui.setting = i end)
    end
    b.settingsNote = W.label(tree, 13, T.dim)
    b.settingsNote.text:SetAutoWrapText(true)
    W.addV(page, b.settingsNote.frame, margin(12, 16, 12, 0), W.HAlign.Fill)
    local filler = W.new("Spacer", tree, "SettingsFiller")
    W.addV(page, filler):SetSize(W.SIZE_FILL)
    return page
end

------------------------------------------------------------------------
-- Drawing
------------------------------------------------------------------------

function Menu:refresh()
    local b = self.built
    if not (b and b.root:IsValid()) then return end
    local vm = viewmodel.build(self.ui, self.session, self.challenges, self.records, self.config,
        { settings = self.settings, dataDir = self.dataDir, players = self.gamestate.playerCount() })
    self.vm = vm

    for _, tab in ipairs(b.tabs) do
        local active = tab.id == vm.tab
        tab.frame:SetBrushColor(active and C.tabActive or C.tab)
        tab.bar:SetBrushColor(active and C.accent or C.clear)
    end
    W.show(b.challengesPage, vm.tab == "challenges")
    W.show(b.recordsPage, vm.tab == "records")
    W.show(b.settingsPage, vm.tab == "settings")
    -- the sort only applies to the Challenges and Records tabs (Hidden keeps the header's layout)
    b.sortButton.frame:SetVisibility(vm.tab == "settings" and W.Visibility.Hidden or W.Visibility.Visible)
    W.setText(b.closeButton.label, "Close  (" .. tostring(self.config.Hotkey) .. ")")

    for i, row in ipairs(b.rows) do
        local r = vm.rows[i]
        if r then
            row.frame:SetVisibility(W.Visibility.Visible)
            W.setText(row.name, r.name)
            setStars(row.stars, r.stars)
            -- red: start requirement not met; grey: can't be switched on now; green: beaten
            local color = T.white
            if r.needs then color = T.warn
            elseif (vm.locked or r.clashes) and not r.on then color = T.dim
            elseif r.beaten then color = T.green end
            W.setColor(row.name, color)
            row.frame:SetBrushColor(r.selected and C.rowSel or C.clear)
            local onColor = r.on and C.switchOn or C.switchOff
            if vm.locked then onColor = { R = onColor.R * 0.6, G = onColor.G * 0.6, B = onColor.B * 0.6, A = 1 } end
            row.switch:SetBrushColor(onColor)
            W.setText(row.switchLabel, r.on and "ON" or "OFF")
        else
            row.frame:SetVisibility(W.Visibility.Hidden)
        end
    end
    W.setText(b.listPage, vm.listPageText)
    W.setText(b.sortButton.label, vm.sortText)

    local d = vm.detail
    W.setText(b.detailName, d and d.name or "No challenges yet")
    W.setText(b.detailScope, d and d.scopeText or "")
    W.setText(b.detailText, d and d.description or "Add challenge files to Scripts/challenges/.")
    W.setText(b.detailGoal, d and d.goalText or "")
    -- these two take no room when empty
    W.setText(b.detailNeeds, (d and d.requirement) and ("Can't start yet - " .. d.requirement) or "")
    W.show(b.detailNeeds.frame, d ~= nil and d.requirement ~= nil)
    W.setText(b.detailIncompatible, d and d.incompatibleText or "")
    W.show(b.detailIncompatible.frame, d ~= nil and d.incompatibleText ~= nil)
    for i, row in ipairs(b.chart) do
        local c = d and d.chart[i]
        if c then
            W.setIcon(row.icon, self.gamestate.medal(c.rank), (not c.lit) and DIM_MEDAL or nil)
            W.setText(row.rank, c.label)
            W.setColor(row.rank, c.lit and T.white or T.dim)
            for key, label in pairs(row.cells) do W.setText(label, c[key]) end
        else
            W.setIcon(row.icon, nil)
            W.setText(row.rank, "")
            for _, label in pairs(row.cells) do W.setText(label, "") end
        end
    end

    for i, tile in ipairs(b.tiles) do
        local tv = vm.tiles[i]
        if tv then
            tile.frame:SetVisibility(W.Visibility.Visible)
            W.setText(tile.name, tv.name)
            W.setColor(tile.name, tv.bestRank and T.green or T.dim)
            setStars(tile.stars, tv.stars)
            W.setText(tile.stats, tv.statsText)
            if tv.bestRank then
                W.setIcon(tile.medal, self.gamestate.medal(tv.bestRank))
            else
                W.setIcon(tile.medal, self.gamestate.medal(self.config.Ranks[1]), EMPTY_MEDAL)
            end
        else
            tile.frame:SetVisibility(W.Visibility.Hidden)
        end
    end
    W.setText(b.tilePage, vm.tilePageText)

    for i, row in ipairs(b.settingRows) do
        local s = vm.settings[i]
        row.frame:SetVisibility(s and W.Visibility.Visible or W.Visibility.Collapsed)
        if s then
            W.setText(row.name, s.label)
            W.setText(row.value, s.value)
            row.frame:SetBrushColor(s.selected and C.rowSel or C.clear)
        end
    end
    W.setText(b.settingsNote, vm.settingsNote)

    W.setText(b.warn, vm.warnText or "")
    W.show(b.warn.frame, vm.warnText ~= nil)

    W.setText(b.footerLeft, vm.footerText)
    W.setText(b.lockedLabel, vm.lockedText or "")
    W.setText(b.hint, vm.hint)
end

------------------------------------------------------------------------
-- Opening, closing, input
------------------------------------------------------------------------

local function widgetLibrary()
    return StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary")
end

function Menu:captureInput()
    local pc = self.gamestate.localController()
    if not pc then return end
    pcall(function() pc:ClientSetIsCharacterInputEnabled(false) end)
    pcall(function() widgetLibrary():SetInputMode_UIOnlyEx(pc, self.built.root, 0) end)
    pcall(function() pc.bShowMouseCursor = true end)
end

function Menu:releaseInput()
    local pc = self.gamestate.localController()
    if not pc then return end
    pcall(function() pc.bShowMouseCursor = false end)
    pcall(function() widgetLibrary():SetInputMode_GameOnly(pc) end)
    pcall(function() pc:ClientSetIsCharacterInputEnabled(true) end)
end

function Menu:isOpen()
    return self.open and self.built ~= nil and self.built.root:IsValid() and self.built.root:IsInViewport()
end

function Menu:setOpen(open)
    if open then
        if not (self.built and self.built.root:IsValid() and self.built.root:IsInViewport()) then
            self.built = self:build()
            if not self.built then return end
        end
        self.built.root:SetVisibility(W.Visibility.SelfHitTestInvisible)
        self.open = true
        self:refresh()
        self:captureInput()
    else
        local wasOpen = self.open
        self.open = false
        if self.built and self.built.root:IsValid() then self.built.root:SetVisibility(W.Visibility.Collapsed) end
        if wasOpen then self:releaseInput() end
    end
end

function Menu:toggle() self:setOpen(not self:isOpen()) end

function Menu:toggleSelected()
    local c = viewmodel.ordered(self.ui, self.challenges, self.records)[self.ui.selected]
    if c then self.session:setOn(c.id, not self.session:isOn(c.id)) end
end

function Menu:rowId(i)
    local r = self.vm and self.vm.rows[i]
    return r and r.id
end

function Menu:clickRow(i)
    local id = self:rowId(i)
    if id then viewmodel.selectId(self.ui, self.challenges, id, self.records) end
end

function Menu:clickSwitch(i)
    local id = self:rowId(i)
    if not id then return end
    viewmodel.selectId(self.ui, self.challenges, id, self.records)
    self.session:setOn(id, not self.session:isOn(id))
end

function Menu:clickTile(i)
    local tv = self.vm and self.vm.tiles[i]
    if tv then viewmodel.openTile(self.ui, self.challenges, self.records, tv.id) end
end

function Menu:page(delta) viewmodel.page(self.ui, delta, #self.challenges) end

function Menu:changeSetting(i, delta)
    if not self.settings then return end
    self.ui.setting = i
    self.settings:cycle(i, delta)
    if self.onSettingsChanged then self.onSettingsChanged() end
end

-- A left click while open: run the first hovered clickable.
function Menu:click()
    if not self:isOpen() then return end
    for _, target in ipairs(self.built.clickables) do
        if target.widget:IsHovered() then
            target.action()
            break
        end
    end
    if self:isOpen() then self:refresh() end
end

-- Keys while open: "Up" "Down" "Left" "Right" "Space" "Enter" "PageUp" "PageDown"
function Menu:key(name)
    if not self:isOpen() then return end
    local n = #self.challenges
    local onSettings = self.ui.tab == "settings"
    if name == "Up" or name == "Down" then
        local delta = name == "Up" and -1 or 1
        if onSettings then viewmodel.selectSetting(self.ui, delta, #settingsModule.OPTIONS)
        else viewmodel.select(self.ui, delta, n) end
    elseif name == "Left" then viewmodel.stepTab(self.ui, -1)
    elseif name == "Right" then viewmodel.stepTab(self.ui, 1)
    elseif name == "Space" or name == "Enter" then
        if onSettings then self:changeSetting(self.ui.setting or 1, 1)
        elseif self.ui.tab ~= "records" then self:toggleSelected() end
    elseif name == "PageUp" then self:page(-1)
    elseif name == "PageDown" then self:page(1)
    end
    self:refresh()
end


-- Remove the widget entirely before a map change; it's rebuilt fresh when next needed.
function Menu:discard()
    if self.open then self:setOpen(false) end
    if self.built then W.discard(self.built.root) end
    self.built = nil
end

return menu
