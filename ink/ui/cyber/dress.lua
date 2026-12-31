--[[
KOReader's own widgets that Ink Away puts on screen, dressed in the theme in use:
the text field, the on-screen keyboard and the file list. They stay KOReader's
(their taps, layouts, languages and refreshes); only how they paint changes.
]]

local Blitbuffer = require("ffi/blitbuffer")
local UIManager = require("ui/uimanager")
local Icons = require("ink/ui/cyber/icons")
local Shapes = require("ink/ui/cyber/shapes")
local Skin = require("ink/ui/skin")
local Text = require("ink/ui/cyber/text")

local floor, max = math.floor, math.max
local S = Skin.px
local fill = Shapes.fill

local Dress = {}

-- Let widget `w` paint itself, black on white, in the box, then turn that into
-- the theme's ink on `ground`: `inset` px at the edge are left to the caller.
local function recolour(paint, w, bb, x, y, bw, bh, ground, inset)
    bb:paintRect(x, y, bw, bh, Blitbuffer.COLOR_WHITE)
    paint(w, bb, x, y)
    local iw, ih = bw - 2 * inset, bh - 2 * inset
    if iw <= 0 or ih <= 0 then return end
    local mask = Blitbuffer.new(iw, ih, Blitbuffer.TYPE_BB8)
    mask:blitFrom(bb, 0, 0, x + inset, y + inset, iw, ih)
    mask:invertRect(0, 0, iw, ih)
    fill(bb, x, y, bw, bh, Skin.c(ground))
    Icons.blit(bb, mask, x + inset, y + inset, Skin.c("ink"))
    mask:free()
end

-- A text field: the theme's ground in an ink frame with one cut corner (a leaf in
-- Solar, a plain box in Comic).
function Dress.field(input)
    local paint = input.paintTo
    function input:paintTo(bb, x, y)
        local sz = self:getSize()
        local cut = Skin.size("cut_small")
        recolour(paint, self, bb, x, y, sz.w, sz.h, "bg", (self.bordersize or 0) + 1)
        local corners = Skin.style() and "tb" or "r"
        Shapes.cutCorners(bb, x, y, sz.w, sz.h, cut, corners, Skin.c("bg"))
        Shapes.chamferFrame(bb, x, y, sz.w, sz.h, cut, corners, Skin.size("stroke"), Skin.c("ink"))
    end
end

-- A full screen list.
function Dress.list(menu)
    local paint = menu.paintTo
    function menu:paintTo(bb, x, y)
        local d = self.dimen
        recolour(paint, self, bb, x, y, d.w, d.h, "bg", 0)
        Shapes.frame(bb, x, y, d.w, d.h, Skin.size("stroke"), Skin.c("ink"))
    end
end

-- The content of a scroll area, which KOReader puts on white.
function Dress.ground(content)
    local paint = content.paintTo
    function content:paintTo(bb, x, y)
        fill(bb, 0, 0, bb:getWidth(), bb:getHeight(), Skin.c("bg"))
        paint(self, bb, x, y)
    end
end

-- One key: a cut plate with its letter, lit while its layer is on.
local function dressKey(key)
    local frame = key[1]
    if not frame or frame._cyber then return end
    frame._cyber = true
    local lit = frame.background == Blitbuffer.COLOR_LIGHT_GRAY
    local label = key.label or ""
    local special = key.skiptap or key.key == "\n"
    function frame:paintTo(bb, x, y)
        self.dimen = self.dimen or self:getSize():copy()
        local w, h = key.width, key.height
        self.dimen.x, self.dimen.y, self.dimen.w, self.dimen.h = x, y, w, h
        local g = max(1, S(1))
        local on = self.background == Blitbuffer.COLOR_LIGHT_GRAY or lit
        local role = on and "on_accent" or special and "accent" or "ink"
        local corners = Skin.solar() and "trbl" or Skin.comic() and "tb" or "r"
        Shapes.chamfer(bb, x + g, y + g, w - 2 * g, h - 2 * g, S(6), corners, Skin.c(on and "accent" or "soft"))
        if (Skin.comic() or Skin.mono() and not on) then Shapes.chamferFrame(bb, x + g, y + g, w - 2 * g, h - 2 * g, S(6), corners, g, Skin.c("ink")) end
        if (self.inner_bordersize or 0) > 0 then Shapes.frame(bb, x + g, y + g, w - 2 * g, h - 2 * g, S(2), Skin.c("ink")) end
        if key.key == " " and Skin.solar() then
            Shapes.strip(bb, x + floor(w * 0.2), y + floor(h / 2) - S(2), floor(w * 0.6), S(4), Skin.c("muted"))
        elseif key.key == " " then
            Shapes.ticks(bb, x + floor(w * 0.2), y + floor(h / 2) - S(4), floor(w * 0.6), S(8), S(10), S(2), Skin.c("muted"))
        else
            local size = floor(h / S(1) * 0.42)
            local spec = Text.spec(Skin.exact(), size)
            while Text.width(spec, label) > w - S(8) and size > 9 do
                size = size - 1
                spec = Text.spec(Skin.exact(), size)
            end
            Text.draw(bb, x + floor((w - Text.width(spec, label)) / 2), y + floor((h - spec.height) / 2), spec,
                Text.shown(spec, label), Skin.c(role))
        end
        if key.alt_label then
            local spec = Text.spec("mono", 11)
            Text.draw(bb, x + w - Text.width(spec, key.alt_label) - S(6), y + S(3), spec, Text.shown(spec, key.alt_label), Skin.c("muted"))
        end
        if self.invert then bb:invertRect(x, y, w, h) end
    end
end

-- The frame a keyboard's rows sit in: the first widget with a ground.
local function frameOf(w)
    for _i = 1, 5 do
        if type(w) ~= "table" then return nil end
        if w.background then return w end
        w = w[1]
    end
end

local function dressBoard(board, popup)
    for _i, row in ipairs(board.layout or {}) do
        for _j, key in ipairs(row) do if type(key) == "table" and key.width then dressKey(key) end end
    end
    local frame = frameOf(board[1])
    if not frame or frame._cyber then return end
    frame._cyber = true
    function frame:paintTo(bb, x, y)
        local sz = self:getSize()
        self.dimen = self.dimen or sz:copy()
        self.dimen.x, self.dimen.y, self.dimen.w, self.dimen.h = x, y, sz.w, sz.h
        fill(bb, x, y, sz.w, sz.h, Skin.c("bg"))
        if popup then Shapes.frame(bb, x, y, sz.w, sz.h, S(2), Skin.c("ink"))
        else fill(bb, x, y, sz.w, S(2), Skin.c("ink")) end
        local off = (self.bordersize or 0) + (self.margin or 0)
        self[1]:paintTo(bb, x + off + (self._padding_left or self.padding or 0), y + off + (self._padding_top or self.padding or 0))
    end
end

-- The other letters of a held key come up in a small keyboard of their own.
local function dressPopups(board)
    for _i, row in ipairs(board.layout or {}) do
        for _j, key in ipairs(row) do
            local hold = type(key) == "table" and key.hold_callback
            if hold and not key._cyber_hold then
                key._cyber_hold = true
                key.hold_callback = function(...)
                    hold(...)
                    local stack = UIManager._window_stack
                    local top = stack and stack[#stack] and stack[#stack].widget
                    if top and top.parent_key and top.layout then dressBoard(top, true) end
                end
            end
        end
    end
end

-- The on-screen keyboard: its keys are made again when its layer or language
-- changes.
function Dress.keyboard(kb)
    if kb._cyber then return end
    kb._cyber = true
    dressBoard(kb); dressPopups(kb)
    local add = kb.addKeys
    if not add then return end
    function kb:addKeys(...)
        local r = add(self, ...)
        dressBoard(self); dressPopups(self)
        return r
    end
end

return Dress
