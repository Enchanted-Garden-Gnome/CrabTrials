--[[
    Teflon's damage bar: a second health bar just above the game's own (bottom-left), draining
    as you take damage. Never takes mouse or keyboard input. Taken down before map changes
    (discard) and rebuilt fresh afterwards (keepAlive).
      meter:show(left, limit)   meter:hide()
--]]
local W = require("ui.widgets")

local C, T = W.COLORS, W.TEXT

local LAYOUT = { left = 48, bottomGap = 118, width = 330, height = 24 }
local FILL = W.hex("#4fc3f7")       -- cool blue, distinct from the game's red health bar
local LOW = W.hex("#ff8c42")        -- under 25 % left

local Meter = {}
Meter.__index = Meter

local meter = {}

-- opts: { log }
function meter.new(opts)
    return setmetatable({ log = opts.log, built = nil, state = nil }, Meter)
end

function Meter:build()
    local outer = W.owner()
    if not outer then return nil end

    local root = W.new("UserWidget", outer, "Meter")
    local tree = W.new("WidgetTree", root, "MeterTree")
    root.WidgetTree = tree
    local canvas = W.new("CanvasPanel", tree, "MeterCanvas")
    tree.RootWidget = canvas

    local bar = W.new("ProgressBar", tree, "MeterBar")
    bar:SetPercent(1.0)
    bar:SetFillColorAndOpacity(FILL)

    local label = W.label(tree, 13, T.white)
    label.text:SetJustification(W.JUSTIFY_CENTER)

    local overlay = W.new("Overlay", tree, "MeterOverlay")
    local barSlot = overlay:AddChildToOverlay(bar)
    barSlot:SetHorizontalAlignment(W.HAlign.Fill)
    barSlot:SetVerticalAlignment(W.VAlign.Fill)
    local textSlot = overlay:AddChildToOverlay(label.frame)
    textSlot:SetHorizontalAlignment(W.HAlign.Center)
    textSlot:SetVerticalAlignment(W.VAlign.Center)

    -- Bottom-left, above the game's health bar (Slate units = pixels at 1080p).
    local slot = canvas:AddChildToCanvas(overlay)
    local layout = slot.LayoutData
    layout.Anchors.Minimum.X = 0.0
    layout.Anchors.Minimum.Y = 1.0
    layout.Anchors.Maximum.X = 0.0
    layout.Anchors.Maximum.Y = 1.0
    layout.Alignment.X = 0.0
    layout.Alignment.Y = 1.0
    layout.Offsets.Left = LAYOUT.left
    layout.Offsets.Top = -LAYOUT.bottomGap
    layout.Offsets.Right = LAYOUT.width
    layout.Offsets.Bottom = LAYOUT.height

    root:SetVisibility(W.Visibility.HitTestInvisible)
    root:AddToViewport(1001)
    return { root = root, bar = bar, label = label }
end

function Meter:alive()
    return self.built ~= nil and self.built.root:IsValid() and self.built.root:IsInViewport()
end

function Meter:show(left, limit)
    self.state = { left = left, limit = limit }
    if not self:alive() then
        self.built = self:build()
        if not self.built then return end
        if self.log then self.log(string.format("damage bar shown: %d / %d", left, limit)) end
    end
    local fraction = (limit and limit > 0) and math.max(0, math.min(1, left / limit)) or 0
    self.built.bar:SetPercent(fraction)
    self.built.bar:SetFillColorAndOpacity(fraction < 0.25 and LOW or FILL)
    W.setText(self.built.label, string.format("TEFLON  %d / %d", left, limit))
    self.built.root:SetVisibility(W.Visibility.HitTestInvisible)
end

function Meter:hide()
    self.state = nil
    if self:alive() then self.built.root:SetVisibility(W.Visibility.Collapsed) end
end

-- Re-adds the bar after a map change took it off screen (call on the poll).
function Meter:keepAlive()
    if self.state and not self:alive() then self:show(self.state.left, self.state.limit) end
end

-- Remove the widget entirely before a map change; it's rebuilt fresh when next needed.
function Meter:discard()
    if self.built then W.discard(self.built.root) end
    self.built = nil
end

return meter
