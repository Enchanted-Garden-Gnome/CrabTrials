--[[
    "Challenge complete" popup: a card at the top of the screen with the medal, the
    challenge name and the difficulty. It never takes mouse or keyboard input.
--]]
local W = require("ui.widgets")

local C, T = W.COLORS, W.TEXT
local margin = W.margin

local Toast = {}
Toast.__index = Toast

local toast = {}

-- opts: { gamestate, log }
function toast.new(opts)
    return setmetatable({ gamestate = opts.gamestate, log = opts.log, built = nil }, Toast)
end

function Toast:build()
    local gameInstance = W.owner()
    if not gameInstance then return nil end

    local root = W.new("UserWidget", gameInstance, "Toast")
    local tree = W.new("WidgetTree", root, "ToastTree")
    root.WidgetTree = tree
    local canvas = W.new("CanvasPanel", tree, "ToastCanvas")
    tree.RootWidget = canvas

    local b = { root = root }
    local row = W.new("HorizontalBox", tree, "ToastRow")
    b.medal = W.icon(tree, 72)
    W.addH(row, b.medal.box, W.SIZE_AUTO, margin(0, 0, 18, 0))
    local text = W.new("VerticalBox", tree, "ToastText")
    W.addV(text, W.label(tree, 15, T.accent, "CHALLENGE COMPLETE").frame)
    b.name = W.label(tree, 26)
    b.name.text:SetAutoWrapText(true)
    W.addV(text, b.name.frame, margin(0, 2, 0, 2), W.HAlign.Fill)
    b.rank = W.label(tree, 15, T.dim)
    W.addV(text, b.rank.frame)
    W.addH(row, text, W.SIZE_FILL)

    -- thin accent line on top of the card
    local card = W.new("VerticalBox", tree, "ToastCard")
    W.addV(card, W.sized(tree, nil, 3, W.box(tree, C.accent)), nil, W.HAlign.Fill)
    local body = W.box(tree, C.panel, margin(22, 16, 30, 16), row)
    body:SetVerticalAlignment(W.VAlign.Center)
    W.addV(card, body, nil, W.HAlign.Fill):SetSize(W.SIZE_FILL)

    local slot = canvas:AddChildToCanvas(card)
    local layout = slot.LayoutData
    layout.Anchors.Minimum.X = 0.5
    layout.Anchors.Minimum.Y = 0.14
    layout.Anchors.Maximum.X = 0.5
    layout.Anchors.Maximum.Y = 0.14
    layout.Alignment.X = 0.5
    layout.Alignment.Y = 0.0
    layout.Offsets.Left = 0.0
    layout.Offsets.Top = 0.0
    layout.Offsets.Right = 700
    layout.Offsets.Bottom = 145

    root:SetVisibility(W.Visibility.HitTestInvisible)
    root:AddToViewport(1002)
    return b
end

function Toast:alive()
    return self.built ~= nil and self.built.root:IsValid() and self.built.root:IsInViewport()
end

-- item = { name = "Challenge name", medal = "Gold", subtitle = "Gold difficulty" }
function Toast:show(item)
    if not self:alive() then
        self.built = self:build()
        if not self.built then return end
    end
    local b = self.built
    W.setIcon(b.medal, self.gamestate.medal(item.medal))
    W.setText(b.name, item.name)
    W.setText(b.rank, item.subtitle)
    b.root:SetVisibility(W.Visibility.HitTestInvisible)
end

function Toast:hide()
    if self:alive() then self.built.root:SetVisibility(W.Visibility.Collapsed) end
end


-- Remove the widget entirely before a map change; it's rebuilt fresh when next needed.
function Toast:discard()
    if self.built then W.discard(self.built.root) end
    self.built = nil
end

return toast
