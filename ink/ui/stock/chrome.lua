--[[
What floats over the page in the KOReader theme: the zoom and Pan buttons, the tabs
that fold a toolbar, the pens and the layers at hand, the way back from a link, the
map of a pan, and the buttons beside a text box. They are where they always are and as
big, but plain as KOReader's own: white boxes with a thin black line, black where
something is on, nothing in grey. Each function has the arguments of the classic one it
stands in for (ink/view/toolbar.lua, layers.lua, viewport.lua, textedit.lua,
textformat.lua, ink/reader/inkview.lua, ink/ui/pentestscreen.lua) and works in the
same rectangles, so taps never have to know. The toolbars themselves are Classic's,
with a square under the tool in hand (see Accent.paintRounded).
]]

local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local Font = require("ui/font")
local Size = require("ui/size")
local TextWidget = require("ui/widget/textwidget")
local _ = require("ink/l10n")
local Layers = require("ink/layers")
local Theme = require("ink/ui/theme")

local BLACK, WHITE = Blitbuffer.COLOR_BLACK, Blitbuffer.COLOR_WHITE
local floor, max, min = math.floor, math.max, math.min

local Chrome = {}

local function S(n) return Device.screen:scaleBySize(n) end

-- A white box with a thin line around it.
local function box(bb, x, y, w, h)
    bb:paintRect(x, y, w, h, WHITE)
    bb:paintBorder(x, y, w, h, Size.border.button, BLACK)
end

-- `text` in the middle of a box.
local function words(bb, text, size, bold, color, x, y, w, h)
    local t = TextWidget:new{ text = text, face = Font:getFace("cfont", size), bold = bold, fgcolor = color, max_width = w }
    local sz = t:getSize()
    t:paintTo(bb, x + floor((w - sz.w) / 2), y + floor((h - sz.h) / 2))
    t:free()
end

-- An arrowhead in the middle of a box, pointing "up", "down", "left" or "right".
local function arrow(bb, x, y, w, h, way)
    local s, t = S(7), max(2, S(2))
    local cx, cy = x + floor(w / 2), y + floor(h / 2)
    local d = (way == "up" or way == "left") and 1 or -1
    for i = 0, s do
        local a = d * (i - floor(s / 2))
        if way == "up" or way == "down" then
            bb:paintRect(cx - i, cy + a, t, t, BLACK)
            bb:paintRect(cx + i, cy + a, t, t, BLACK)
        else
            bb:paintRect(cx + a, cy - i, t, t, BLACK)
            bb:paintRect(cx + a, cy + i, t, t, BLACK)
        end
    end
end

-- A plus, or a minus, in the middle of a box.
local function sign(bb, x, y, w, h, plus)
    local s, t = S(15), max(2, S(2))
    local cx, cy = x + floor(w / 2), y + floor(h / 2)
    bb:paintRect(cx - floor(s / 2), cy - floor(t / 2), s, t, BLACK)
    if plus then bb:paintRect(cx - floor(t / 2), cy - floor(s / 2), t, s, BLACK) end
end

------------------------------------------------------------------------------
-- Over a drawing or a notebook
------------------------------------------------------------------------------

-- The zoom buttons in one box, or the arrow that folds a bar, bare as it always is.
function Chrome.stampFab(_self, bb, name, x, y, w, h)
    if name ~= "zoom" then return arrow(bb, x, y, w, h, name == "chev_up" and "up" or "down") end
    local half = floor(h / 2)
    box(bb, x, y, w, h)
    bb:paintRect(x, y + half, w, Size.line.medium, BLACK)
    sign(bb, x, y, w, half, true)
    sign(bb, x, y + half, w, half, false)
end

-- The Pan button, turned over while Pan is the tool.
function Chrome.drawPanFab(self, bb, x, y, w, on)
    local isz = floor(w * 0.56)
    if on then bb:paintRect(x, y, w, w, BLACK) else box(bb, x, y, w, w) end
    local icon = self:panFabIcon(isz, on)
    if icon then icon:paintTo(bb, x + floor((w - isz) / 2), y + floor((w - isz) / 2)) end
end

function Chrome.drawBackFab(_self, bb, x, y, w, h)
    box(bb, x, y, w, h)
    words(bb, "\u{2039} " .. _("Back"), 15, true, BLACK, x, y, w, h)
end

-- The tab of a toolbar down a side.
function Chrome.drawVbarTab(self, bb, ox, oy, r)
    box(bb, ox + r.x, oy + r.y, r.w, r.h)
    arrow(bb, ox + r.x, oy + r.y, r.w, r.h,
        (self._vb_side == "left") ~= (self._toolbar_hidden and true or false) and "left" or "right")
end

-- The same over a book, whose toolbar runs along any side.
function Chrome.drawBarTab(self, bb, r)
    local side = self._bar_side or "left"
    if self._toolbar_hidden then side = ({ left = "right", right = "left", top = "bottom", bottom = "top" })[side] end
    box(bb, r.x, r.y, r.w, r.h)
    arrow(bb, r.x, r.y, r.w, r.h, ({ top = "up", bottom = "down" })[side] or side)
end

-- The first saved pens, each drawn as it writes, a line under the one in hand.
function Chrome.drawPenStrip(self, bb, ox, oy, r)
    box(bb, ox + r.x, oy + r.y, r.w, r.h)
    local case, zoom, inset = self:penset(), self.view.zoom or 1, S(3)
    local line = max(3, S(3))
    local tw, th = r.slot - 2 * inset, r.sh - 3 * inset - line   -- (a gap over the line, seen at night)
    for i = 1, r.n do
        local x, y = ox + r.x + r.pad + (i - 1) * (r.slot + r.pad) + inset, oy + r.y + r.pad
        local p = case.favs[i]
        local sample = self:cachedPenSample(p, tw, th, max(1, min(p.width * zoom, floor(th * 0.4))))
        if sample then
            bb:blitFrom(sample, x, y + inset, 0, 0, tw, th)
            -- (KOReader's night mode turns the screen over: turned so it shows as painted)
            if Theme.nightMode() then bb:invertRect(x, y + inset, tw, th) end
        end
        if case.sel == i then bb:paintRect(x, y + r.sh - line, tw, line, BLACK) end
    end
end

-- A drawing's layers from the top one down, the one drawn on turned over, a hidden
-- one struck through.
function Chrome.drawLayerStrip(self, bb, ox, oy, r)
    local c = self.canvas
    local x, y = ox + r.x, oy + r.y
    local ry = y + r.pad
    box(bb, x, y, r.w, r.h)
    if r.plus then
        sign(bb, x, ry, r.w, r.rh, true)
        ry = ry + r.rh
    end
    for pos = #c.layers, 1, -1 do
        local l = c.layers[pos]
        local on = l.id == c.active_layer
        if on then bb:paintRect(x, ry, r.w, pos == 1 and y + r.h - ry or r.rh, BLACK) end
        words(bb, self.layerShortName(Layers.label(c, l.id)), 17, on, on and WHITE or BLACK, x, ry, r.w, r.rh)
        if not Layers.shown(c, l.id) then
            local t = max(2, S(2))
            bb:paintRect(x + S(8), ry + floor((r.rh - t) / 2), r.w - 2 * S(8), t, on and WHITE or BLACK)
        end
        ry = ry + r.rh
    end
end

-- The map of a pan: the page as an outline, the part in view filled.
function Chrome.paintPanMap(self, bb, x, y)
    local m, i, line, card = self:panMapRects()
    local ox, oy = x + self.view.area_x, y + self.view.area_y
    box(bb, ox + card.x, oy + card.y, card.w, card.h)
    bb:paintBorder(ox + m.x, oy + m.y, m.w, m.h, line, BLACK)
    bb:paintRect(ox + i.x, oy + i.y, i.w, i.h, BLACK)
end

------------------------------------------------------------------------------
-- Around a text box, and the pen test
------------------------------------------------------------------------------

-- The box of Format or Done.
function Chrome.paintTextButton(_self, bb, x, y, r) box(bb, x, y, r.w, r.h) end

-- The Paste bubble: a button of KOReader's.
function Chrome.clipBubbleWidget(self)
    self._clip_widget = self._clip_widget or require("ui/widget/button"):new{ text = _("Paste"),
        padding_h = Size.padding.fullscreen, padding_v = Size.padding.large, callback = function() end }
    return self._clip_widget
end

-- The top of the pen test: KOReader's title bar.
function Chrome.paintHead(self, bb, x, y)
    self.title_bar = self.title_bar or require("ui/widget/titlebar"):new{ width = self.sw, fullscreen = true,
        title = _("Test pen and touch"), with_bottom_line = true, close_callback = function() end }
    self.title_bar:paintTo(bb, x, y)
    local h = self.title_bar:getHeight()
    self._close = { x = x + self.sw - 2 * h, y = y, w = 2 * h, h = h }
end

return Chrome
