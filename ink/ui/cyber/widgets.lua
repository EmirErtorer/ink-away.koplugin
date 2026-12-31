--[[
The themes' widgets, each a stand-in for the KOReader widget the classic
look is built from, taking the same options and answering the same calls: a line
of text, wrapped text, an icon, a frame and a button. They draw in the theme's
colours, faces and corners (Solar's and Comic's kinds of text and button are in
their style.lua). Classic colours they are given are translated
(Skin.translate); options of their own say more:

  Text    kind = "display" | "title" | "label" | "body" | "small" | "mono" | "micro",
          color = a role; shrink = true makes a long line smaller before cutting it
  Icon    name, size, color, accent (its second layer)
  Frame   corners, cut (px), line, fill (roles), stripes
  Button  variant (see VARIANTS), corners, cut, paint(bb, x, y, w, h)
]]

local Button = require("ui/widget/button")
local FrameContainer = require("ui/widget/container/framecontainer")
local Font = require("ui/font")
local Geom = require("ui/geometry")
local Size = require("ui/size")
local TextBoxWidget = require("ui/widget/textboxwidget")
local UIManager = require("ui/uimanager")
local Widget = require("ui/widget/widget")
local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local Icons = require("ink/ui/cyber/icons")
local Shapes = require("ink/ui/cyber/shapes")
local Skin = require("ink/ui/skin")
local Text = require("ink/ui/cyber/text")

local floor, max, min = math.floor, math.max, math.min
local S = Skin.px

local Widgets = {}

------------------------------------------------------------------------------
-- Text
------------------------------------------------------------------------------

-- How each kind of text is set: role, size, capitals, letter spacing.
local KINDS = {
    display = { "display", 24, true, 2 }, title = { "title", 19, true, 1 }, label = { "title", 14, true, 1 },
    heading = { "title", 16, false, 1 }, body = { "body", 15 }, small = { "body", 13 },
    mono = { "mono", 14 }, micro = { "mono", 11, true }, number = { "mono", 26 },
}

-- How a kind of text is set in the theme in use.
local function kindOf(kind)
    if not kind then return nil end
    return (Skin.style() or { KINDS = KINDS }).KINDS[kind]
end

-- KOReader's own interface faces; any other face is one the reader chose.
local UI_FACES = { cfont = true, tfont = true, ffont = true, hfont = true, infofont = true, smallinfofont = true,
    smallinfofontbold = true, smalltfont = true, x_smallinfofont = true, x_smalltfont = true, xx_smallinfofont = true,
    smallffont = true, largeffont = true, smallinfont = true, scfont = true, infont = true, NotoSans = true }

-- The spec for a text widget's options: its kind, at `size` when given, else
-- the face it was given, in the theme's own type.
local function specFor(o, size)
    local k = kindOf(o.kind)
    if k then
        local caps = k[3]
        if o.caps ~= nil then caps = o.caps end
        return Text.spec(k[1], size or o.size or k[2], caps, k[4])
    end
    local f = o.face
    if f and f.orig_font and not (UI_FACES[f.orig_font] or f.orig_font:find("^NotoSans%-")) then   -- the reader's
        local h, a = f.ftsize:getHeightAndAscender()
        return { face = f, tracking = 0, caps = false, height = math.ceil(h), ascent = math.ceil(a) }
    end
    return Text.spec(o.bold and Skin.exact() or "body", size or f and f.orig_size or 16, o.caps, o.caps and 1 or 0)
end

local Line = Widget:extend{}
Widgets.Line = Line

function Line:init()
    self._size = nil
    self.spec = specFor(self)
    local s = Text.shown(self.spec, self.text)
    if self.max_width and self.shrink ~= false and (self.kind or self.shrink) then
        -- a label too long for its place is set smaller, down to three quarters
        local size = self.spec.size
        local least = size and max(9, floor(size * 0.72))
        while size and size > least and Text.width(self.spec, self.text) > self.max_width do
            size = size - 1
            local k = kindOf(self.kind)
            self.spec = Text.spec(self.spec.role, size / Text.scale(self.spec.role), self.spec.caps,
                k and k[4] and size > least + 2 and k[4] or 0)
            if self.spec.size > size then break end
        end
        s = Text.shown(self.spec, self.text)
    end
    self._line = self.max_width and Text.fit(self.spec, self.text, max(1, self.max_width)) or s
    self._cut = self._line ~= s
    self._w = Text.width(self.spec, self._line)
end

function Line:getSize() return Geom:new{ w = self._w, h = self.forced_height or self.spec.height } end
function Line:getWidth() return self._w end
function Line:getBaseline() return self.forced_baseline or self.spec.ascent end
function Line:isTruncated() return self._cut end

function Line:setText(text)
    if text == self.text then return end
    self.text = text
    self:init()
end

function Line:setMaxWidth(w)
    self.max_width = w
    self:init()
end

function Line:paintTo(bb, x, y)
    self.dimen = Geom:new{ x = x, y = y, w = self._w, h = self:getSize().h }
    local color = self.dim and Skin.c("muted") or self.color and Skin.c(self.color)
        or Skin.translate(self.fgcolor, "text") or Skin.c("ink")
    Text.draw(bb, floor(x), floor(y + self:getBaseline() - self.spec.ascent), self.spec, self._line, color)
end

function Line:free() end

-- Wrapped text: KOReader's own, set in the theme's type and painted in a colour
-- (it is drawn black on white, and that picture turned over is where its ink is).
local function boxPaint(self, bb, x, y)
    self.dimen = self.dimen or self:getSize()
    self.dimen.x, self.dimen.y = x, y
    local own = self._bb
    if not own then return end
    if self._cy_of ~= own then
        if self._cy_mask then self._cy_mask:free() end
        local w, h = own:getWidth(), own:getHeight()
        local m = Blitbuffer.new(w, h, Blitbuffer.TYPE_BB8)
        m:blitFrom(own, 0, 0, 0, 0, w, h)
        m:invertRect(0, 0, w, h)
        self._cy_mask, self._cy_of = m, own
    end
    Icons.blit(bb, self._cy_mask, floor(x), floor(y), self._cy_color)
end

function Widgets.textBox(o)
    local color = o.color and Skin.c(o.color) or Skin.translate(o.fgcolor, "text") or Skin.c("ink")
    local spec = specFor(o)
    local c = {}
    for k, v in pairs(o) do c[k] = v end
    c.face, c.bold, c.fgcolor, c.bgcolor, c.color, c.kind = spec.face, false, nil, nil, nil, nil
    if spec.caps then c.text = Text.shown(spec, o.text) end
    local w = TextBoxWidget:new(c)
    w._cy_color, w.paintTo = color, boxPaint
    local free = w.free
    function w:free(...)
        if self._cy_mask then self._cy_mask:free(); self._cy_mask, self._cy_of = nil, nil end
        return free(self, ...)
    end
    return w
end

------------------------------------------------------------------------------
-- Icon
------------------------------------------------------------------------------

local Icon = Widget:extend{}
Widgets.Icon = Icon

-- The icon's name: as given, or the bundled icon a file is.
function Icon:init()
    self.size = self.size or self.width or S(22)
    if not self.name then
        local file = self.file or ""
        self.name = file:match("/icons/([^/]+)%.svg$") or (self.icon or ""):match("^inkaway%.(.+)$") or file
    end
end
function Icon:getSize() return Geom:new{ w = self.size, h = self.size } end
function Icon:paintTo(bb, x, y)
    self.dimen = Geom:new{ x = x, y = y, w = self.size, h = self.size }
    if self.hide then return end
    local color = self.dim and "muted" or self.color or (self.invert and "on_accent") or "ink"
    Icons.draw(bb, self.name, x, y, self.size, color, not self.dim and self.accent or color)
end
function Icon:free() end

------------------------------------------------------------------------------
-- Frame
------------------------------------------------------------------------------

-- The cut of a box `h` tall that the classic look gives round corners of `radius`.
local function cutOf(o, h)
    if o.cut then return o.cut end
    if not o.radius or o.radius <= 0 then return 0 end
    return min(h >= S(64) and Skin.size("cut") or Skin.size("cut_small"), floor(h / 3))
end

-- Paint a frame's shape in its box.
function Widgets.paintFrame(frame, bb, x, y, w, h, cut, corners, fill, line)
    Shapes.chamferBox(bb, x, y, w, h, cut, corners, max(1, frame.bordersize), fill, line)
end

local Frame = FrameContainer:extend{}
Widgets.Frame = Frame

function Frame:paintTo(bb, x, y)
    local own = self:getSize()
    local w, h = self.width or own.w, self.height or own.h
    self.dimen = self.dimen or Geom:new{}
    self.dimen.x, self.dimen.y, self.dimen.w, self.dimen.h = x, y, w, h
    local m = self.margin
    local bx, by, bw, bh = x + m, y + m, w - 2 * m, h - 2 * m
    local cut = cutOf(self, bh)
    local corners = self.corners or (bh >= S(120) and "tb" or "r")
    local fill = self.fill and Skin.c(self.fill) or Skin.translate(self.background, "fill")
    local line = self.bordersize > 0 and (self.line and Skin.c(self.line) or Skin.translate(self.color or Blitbuffer.COLOR_BLACK, "line"))
    Widgets.paintFrame(self, bb, bx, by, bw, bh, cut, corners, fill, line or nil)
    if self.stripes then
        Shapes.stripes(bb, bx, by, bw, bh, "d", S(10), S(4), Skin.c(self.stripes))
    end
    if self[1] then
        self[1]:paintTo(bb, bx + self.bordersize + self._padding_left, by + self.bordersize + self._padding_top)
    end
    if self.invert then bb:invertRect(bx, by, bw, bh) end
end

------------------------------------------------------------------------------
-- Button
------------------------------------------------------------------------------

-- Fill, line, text colour, cut and cut corners of each kind of button, as in
-- CyberUI: `brackets` for the quiet one, `stripes` for one that does nothing.
local VARIANTS = {
    primary   = { fill = "accent", text = "on_accent", cut = "cut", corners = "rl" },
    secondary = { line = "ink", text = "ink", cut = "cut", corners = "rl" },
    soft      = { fill = "soft", text = "ink", cut = "cut_small", corners = "r" },
    ghost     = { text = "ink", brackets = true },
    chip      = { line = "ink", text = "ink", cut = "cut_small", corners = "r" },
    chip_on   = { fill = "accent", text = "on_accent", cut = "cut_small", corners = "r" },
    icon      = { line = "ink", text = "ink" },
    icon_on   = { fill = "ink", text = "on_ink" },
    seg       = { text = "ink" },
    seg_on    = { fill = "ink", text = "on_ink" },
    danger    = { line = "accent", text = "accent", cut = "cut_small", corners = "r" },
    disabled  = { line = "line", text = "muted", stripes = true },
    plain     = { text = "ink" },
}

-- The colour role of the text and icon on a button of this variant.
function Widgets.textRole(variant)
    local set = (Skin.style() or { VARIANTS = VARIANTS }).VARIANTS
    return (set[variant] or set.soft).text
end

-- Paint a button's shape: (x, y, w, h), its variant, and a cut and corners of
-- its own if it has them.
function Widgets.paintShape(bb, x, y, w, h, variant, corners, cut)
    local look = VARIANTS[variant] or VARIANTS.soft
    x, y, w, h = floor(x), floor(y), floor(w), floor(h)
    local fill, line = look.fill and Skin.c(look.fill), look.line and Skin.c(look.line)
    if look.stripes then Shapes.stripes(bb, x, y, w, h, "d", S(10), S(4), Skin.c("soft")) end
    cut = cut or look.cut and min(Skin.size(look.cut), floor(h * 0.3)) or 0
    Shapes.chamferBox(bb, x, y, w, h, cut, corners or look.corners, Skin.size("stroke"), fill, line)
    if look.brackets then Shapes.sideBrackets(bb, x, y, w, h, floor(h / 4), Skin.size("stroke"), Skin.c(look.text)) end
end

-- The variant a button given classic colours is.
local function variantOf(o)
    if o.enabled == false then return "disabled" end
    local bg = o.background
    if not bg then return (o.bordersize or 1) > 0 and "secondary" or "plain" end
    local t = Skin.translate(bg, "fill")
    if t == Skin.c("accent") then return "primary" elseif t == Skin.c("bg") then return "plain" end
    return "soft"
end

-- The button turned over where it is, and back: how a tap shows.
local function flash(b)
    local d = b[1] and b[1].dimen
    if not (d and d.w and d.w > 0) then return end
    Device.screen.bb:invertRect(d.x, d.y, d.w, d.h)
    UIManager:setDirty(nil, "fast", d)
end

-- KOReader's button (its taps, holds and keys) drawn as the theme's: `o` takes a
-- Button's options and variant, corners, cut and paint. The label is o.content,
-- or its text, or its icon.
function Widgets.button(o)
    local variant = o.variant or variantOf(o)
    local role = Widgets.textRole(variant)
    local c = {}
    for k, v in pairs(o) do c[k] = v end
    local text, icon = o.text, o.icon
    if text == "+" and Skin.comic() then text, icon = nil, "plus" end   -- (a speck in its lettering)
    c.text, c.text_func = "", nil
    c.icon = nil
    if not c.background then c.background = Blitbuffer.COLOR_WHITE end   -- (never painted)
    c.bordersize, c.radius, c.enabled = 0, 0, o.enabled
    c.margin = o.margin or 0
    local pad = o.padding or Size.padding.button
    local label
    if o.content then label = o.content
    elseif text and text ~= "" then
        label = Line:new{ text = text, face = o.kind == nil and o.text_font_face
                and (UI_FACES[o.text_font_face] and { orig_font = "cfont", orig_size = o.text_font_size or 16 }
                    or Font:getFace(o.text_font_face, o.text_font_size or 18)) or nil,
            kind = o.kind or not (o.text_font_face and not UI_FACES[o.text_font_face]) and "label" or nil, bold = true, color = role, shrink = true,
            max_width = o.width and o.width - 2 * pad - S(8) or o.max_width }
    elseif icon then
        label = Icon:new{ icon = icon, name = icon:match("^inkaway%.(.+)$") or icon,
            size = o.icon_width or S(22), color = role }
    end
    if not c.width then c.width = (label and label:getSize().w or 0) + 2 * (pad + S(12)) end
    if not c.height then c.height = max(S(36), (label and label:getSize().h or 0) + 2 * pad) end
    -- the frame is the whole button: its padding is inside the size asked for
    c.padding, c.padding_h, c.padding_v = 0, 0, 0
    c.show_parent = o.show_parent
    local b = Button:new(c)
    b.text = text or ""   -- (what it says, for whoever looks for it)
    b.variant, b.corners, b.cut = variant, o.corners, o.cut
    if label then b.label_widget, b.label_container[1] = label, label end
    local frame = b.frame
    function frame:paintTo(bb, x, y)
        local size = self:getSize()
        self.dimen = self.dimen or Geom:new{}
        self.dimen.x, self.dimen.y, self.dimen.w, self.dimen.h = x, y, size.w, size.h
        -- (the margin is around the shape, and part of the size)
        local m = c.margin
        local bx, by, bw, bh = x + m, y + m, size.w - 2 * m, size.h - 2 * m
        Widgets.paintShape(bb, bx, by, bw, bh, b.enabled == false and "disabled" or b.variant, b.corners, b.cut)
        if o.paint then o.paint(bb, bx, by, bw, bh) end
        if self[1] then self[1]:paintTo(bb, bx, by) end
        if self.invert then bb:invertRect(bx, by, bw, bh) end
    end
    b._doFeedbackHighlight, b._undoFeedbackHighlight = flash, flash
    return b
end

Skin.restyle(Widgets, "ink/ui/solar/widgets", { "paintShape", "paintFrame" })
Skin.restyle(Widgets, "ink/ui/comic/widgets", { "paintShape", "paintFrame" })

return Widgets
