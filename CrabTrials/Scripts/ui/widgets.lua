--[[
    Small helpers for building UMG widgets from Lua at runtime (same technique as the
    Perk Spawner menu). UE4SS quirks handled here (found on 3.0.1; the workarounds are kept for 4.0):
      - Font / LayoutData structs are written field by field before first draw
        (SetFont / SetAnchors lose data when the struct round-trips through UE4SS).
      - Text color goes through a parent Border's content color, because UE4SS mangles
        TextBlock's FSlateColor.
--]]
local W = {}

W.Visibility = { Visible = 0, Collapsed = 1, Hidden = 2, HitTestInvisible = 3, SelfHitTestInvisible = 4 }
W.HAlign = { Fill = 0, Left = 1, Center = 2, Right = 3 }
W.VAlign = { Fill = 0, Top = 1, Center = 2, Bottom = 3 }
W.SIZE_AUTO = { SizeRule = 0, Value = 1.0 }
W.SIZE_FILL = { SizeRule = 1, Value = 1.0 }
W.CLIP_TO_BOUNDS = 1
W.JUSTIFY_LEFT = 0
W.JUSTIFY_CENTER = 1

-- UMG takes linear colors; these are written as sRGB hex (as in the mockup) and converted.
local function toLinear(c)
    if c <= 0.04045 then return c / 12.92 end
    return ((c + 0.055) / 1.055) ^ 2.4
end

function W.hex(hex, alpha)
    local r, g, b = hex:match("^#?(%x%x)(%x%x)(%x%x)$")
    return {
        R = toLinear(tonumber(r, 16) / 255), G = toLinear(tonumber(g, 16) / 255),
        B = toLinear(tonumber(b, 16) / 255), A = alpha or 1,
    }
end

-- Dark panels with a cool blue accent. No yellow / orange highlights.
W.COLORS = {
    panel     = W.hex("#12151c", 0.97),
    section   = W.hex("#1b202b"),
    tab       = W.hex("#232836"),
    tabActive = W.hex("#2b3242"),
    accent    = W.hex("#8fb4ff"),
    rowSel    = W.hex("#26304a"),
    tile      = W.hex("#1b202b"),
    button    = W.hex("#2b3242"),
    switchOn  = W.hex("#3fbf6f"),
    switchOff = W.hex("#3a4152"),
    tag       = W.hex("#2b3242"),
    clear     = { R = 0, G = 0, B = 0, A = 0 },
}

W.TEXT = {
    white  = W.hex("#e8e8e8"),
    dim    = W.hex("#9aa3b5"),
    faint  = W.hex("#6b7385"),
    accent = W.hex("#8fb4ff"),
    green  = W.hex("#6fe08f"),
    warn   = W.hex("#ff8c8c"),
    star   = W.hex("#ffd166"),
}

local counter = 0
local function uniqueName(base)
    counter = counter + 1
    return FName(string.format("CrabTrials_%s_%d", base, counter))
end

function W.new(className, outer, base)
    return StaticConstructObject(StaticFindObject("/Script/UMG." .. className), outer, uniqueName(base or className))
end

-- Outer for our UserWidgets: the local player controller, so a widget belongs to the
-- current map and is cleaned up with it (falls back to the GameInstance).
function W.owner()
    for _, pc in ipairs(FindAllOf("CrabPC") or {}) do
        if pc:IsValid() and pc:IsLocalController() then return pc end
    end
    local gi = FindFirstOf("GameInstance")
    if gi and gi:IsValid() then return gi end
    return nil
end

-- Takes a built widget off screen for good (used before map changes).
function W.discard(root)
    if root and root:IsValid() then
        pcall(function() root:SetVisibility(W.Visibility.Collapsed) end)
        pcall(function() root:RemoveFromParent() end)
    end
end

function W.margin(left, top, right, bottom)
    top = top or left
    return { Left = left, Top = top, Right = right or left, Bottom = bottom or top }
end

local FONT_PATHS = { "/Game/UI/Font/Bold_Font.Bold_Font", "/Engine/EngineFonts/Roboto.Roboto" }

local function findFont()
    for _, path in ipairs(FONT_PATHS) do
        local font = StaticFindObject(path)
        if font and font:IsValid() then return font end
    end
    return nil
end

local function setFontSize(textBlock, size)
    pcall(function()
        local font = findFont()
        if font then textBlock.Font.FontObject = font end
        textBlock.Font.Size = size
    end)
end

-- label = { frame = Border, text = TextBlock }
function W.label(tree, size, color, text)
    local frame = W.new("Border", tree, "LabelFrame")
    frame:SetBrushColor(W.COLORS.clear)
    frame:SetPadding(W.margin(0))
    local tb = W.new("TextBlock", tree, "Label")
    setFontSize(tb, size)
    frame:SetContent(tb)
    local label = { frame = frame, text = tb }
    W.setColor(label, color or W.TEXT.white)
    if text then W.setText(label, text) end
    return label
end

function W.setText(label, text) label.text:SetText(FText(text or "")) end

function W.setColor(label, color) label.frame:SetContentColorAndOpacity(color) end

function W.box(tree, color, padding, content)
    local box = W.new("Border", tree, "Box")
    box:SetBrushColor(color)
    box:SetPadding(padding or W.margin(0))
    if content then box:SetContent(content) end
    return box
end

function W.sized(tree, width, height, content)
    local box = W.new("SizeBox", tree, "Size")
    if width then box:SetWidthOverride(width) end
    if height then box:SetHeightOverride(height) end
    if content then box:SetContent(content) end
    return box
end

-- button = { frame = Border, label = label }
function W.button(tree, text, size, color, padding)
    local label = W.label(tree, size, W.TEXT.white, text)
    local frame = W.box(tree, color, padding or W.margin(12, 6), label.frame)
    frame:SetHorizontalAlignment(W.HAlign.Center)
    frame:SetVerticalAlignment(W.VAlign.Center)
    frame:SetVisibility(W.Visibility.Visible)
    return { frame = frame, label = label }
end

-- icon = { box = SizeBox, image = Image }
function W.icon(tree, size)
    local image = W.new("Image", tree, "Icon")
    return { box = W.sized(tree, size, size, image), image = image }
end

-- image: a Texture2D or a Material (e.g. the game's rainbow Prismatic medal).
-- tint: FLinearColor multiplied over it (dim / silhouette); nil = full color
function W.setIcon(icon, image, tint)
    local texture = image
    if texture and texture:IsValid() then
        if texture:GetClass():GetFName():ToString():find("Material") then
            icon.image:SetBrushFromMaterial(texture)
        else
            icon.image:SetBrushFromTexture(texture, false)
        end
        icon.image:SetColorAndOpacity(tint or { R = 1, G = 1, B = 1, A = 1 })
        icon.image:SetVisibility(W.Visibility.HitTestInvisible)
    else
        icon.image:SetVisibility(W.Visibility.Hidden)
    end
end

function W.addV(box, widget, padding, hAlign)
    local slot = box:AddChildToVerticalBox(widget)
    if padding then slot:SetPadding(padding) end
    if hAlign then slot:SetHorizontalAlignment(hAlign) end
    return slot
end

function W.addH(box, widget, size, padding, vAlign)
    local slot = box:AddChildToHorizontalBox(widget)
    slot:SetSize(size or W.SIZE_AUTO)
    if padding then slot:SetPadding(padding) end
    slot:SetVerticalAlignment(vAlign or W.VAlign.Center)
    return slot
end

function W.show(widget, visible)
    widget:SetVisibility(visible and W.Visibility.SelfHitTestInvisible or W.Visibility.Collapsed)
end

return W
