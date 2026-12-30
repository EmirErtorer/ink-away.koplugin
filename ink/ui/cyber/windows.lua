--[[
The Cyber theme's version of the windows that paint themselves: the colour
wheel (ink/ui/colorpicker.lua), the brush maker (ink/ui/brushmaker.lua) and the
pen test (ink/ui/pentestscreen.lua). Where things lie comes from the classic
ones, so a touch means the same.
]]

local Blitbuffer = require("ffi/blitbuffer")
local _ = require("ink/l10n")
local Controls = require("ink/ui/cyber/controls")
local Draw = require("ink/ui/cyber/draw")
local Shapes = require("ink/ui/cyber/shapes")
local Skin = require("ink/ui/skin")
local Text = require("ink/ui/cyber/text")
local Theme = require("ink/ui/theme")

local floor, max, min = math.floor, math.max, math.min
local S = Skin.px
local fill = Shapes.fill

local Windows = { ColorPicker = {}, BrushMaker = {}, PenTest = {} }

------------------------------------------------------------------------------
-- The colour wheel
------------------------------------------------------------------------------

-- The wheel on the theme's ground, kept while the look stays the same.
local function wheelFor(D)
    local Device = require("device")
    local typ, key = Device.screen.bb:getType(), Skin.get().key
    local held = Windows._wheel
    if held and held.d == D and held.key == key and held.typ == typ then return held.bb end
    if held then held.bb:free() end
    local bb = Blitbuffer.new(D, D, typ)
    local bg = Skin.get().rgb.bg
    require("ink/ui/colorpicker").paintWheel(bb, D, Blitbuffer.ColorRGB32(bg[1], bg[2], bg[3], 0xFF))
    if Theme.nightMode() then bb:invertRect(0, 0, D, D) end
    Windows._wheel = { bb = bb, d = D, key = key, typ = typ }
    return bb
end

function Windows.ColorPicker.freeCache()
    if Windows._wheel then Windows._wheel.bb:free(); Windows._wheel = nil end
end

function Windows.ColorPicker.paintTo(self, bb, x, y)
    local bx, by = self.box_x + x, self.box_y + y
    local ink = Skin.c("ink")
    Draw.panel(bb, bx, by, self.box_w, self.box_h, "tb", Skin.size("cut"))
    Draw.title(bb, self.title or _("Custom colour"), bx + self.pad, by, self.box_w - 2 * self.pad, self.title_h, 19)
    local wx, wy, D = self:wheelRect()
    wx, wy = wx + x, wy + y
    bb:blitFrom(wheelFor(D), wx, wy, 0, 0, D, D)
    -- brightness: cells from black to the full colour, a marker where it is
    local sx, cy, sw = self:sliderRect()
    sx, cy = sx + x, cy + y
    local th, n, gap = S(18), 24, Skin.size("gap")
    for i = 0, n - 1 do
        local x0, x1 = floor(i * (sw + gap) / n), floor((i + 1) * (sw + gap) / n) - gap
        fill(bb, sx + x0, cy - floor(th / 2), x1 - x0, th, Skin.show({ self.hsv2rgb(self.h, self.s, i / (n - 1)) }))
    end
    Shapes.frame(bb, sx - 1, cy - floor(th / 2) - 1, sw + 2, th + 2, 1, Skin.c("line"))
    local kx = sx + floor(self.v * (sw - S(5)))
    fill(bb, kx - S(2), cy - floor(th / 2) - S(6), S(9), th + S(12), Skin.c("bg"))
    fill(bb, kx, cy - floor(th / 2) - S(5), S(5), th + S(10), ink)
    -- the colour, and its values
    local pr = self:previewRect()
    local px, py = pr.x + x, pr.y + y
    local r, g, b = self:selectedRGB()
    local sww = pr.w - S(120)
    Shapes.chamferBox(bb, px, py, sww, pr.h, Skin.size("cut_small"), "r", Skin.size("stroke"), Skin.show({ r, g, b }), ink)
    local mono = Text.spec("mono", 14)
    for i, v in ipairs({ { "R", r }, { "G", g }, { "B", b } }) do
        local rh = floor(pr.h / 3)
        local ry = py + (i - 1) * rh
        Draw.left(bb, mono, v[1], px + sww + S(12), ry, S(16), rh, "muted")
        Draw.left(bb, mono, string.format("%03d", v[2]), px + sww + S(30), ry, S(40), rh, "ink")
        fill(bb, px + sww + S(64), ry + floor((rh - S(5)) / 2), floor(S(54) * v[2] / 255), S(5), Skin.c("accent"))
    end
    for _i, e in ipairs(self:buttons()) do
        local rr = e.rect
        Draw.button(bb, rr.x + x, rr.y + y, rr.w, rr.h, e.label, nil,
            e.action == "use" and "primary" or e.action == "save" and "secondary" or "soft")
    end
    -- where the colour is on the wheel: a square ring
    local R = D / 2
    local mx = floor(wx + R + math.cos(self.h * 2 * math.pi) * self.s * R)
    local my = floor(wy + R + math.sin(self.h * 2 * math.pi) * self.s * R)
    local mr = S(8)
    Shapes.frame(bb, mx - mr, my - mr, 2 * mr, 2 * mr, S(3), Skin.show({ 0, 0, 0 }))
    Shapes.frame(bb, mx - mr + S(3), my - mr + S(3), 2 * mr - 2 * S(3), 2 * mr - 2 * S(3), max(1, S(1)), Skin.show({ 255, 255, 255 }))
end

------------------------------------------------------------------------------
-- The brush maker
------------------------------------------------------------------------------

function Windows.BrushMaker.paintTo(self, bb, x, y)
    local bx, by, bw, bh = self.box_x + x, self.box_y + y, self.box_w, self.box_h
    Draw.panel(bb, bx, by, bw, bh, "tb", Skin.size("cut"))
    Draw.title(bb, _("Create brush"), bx + self.pad, by, bw - 2 * self.pad, self.title_h, 21)
    -- the sample stroke, on paper
    local px, py, pw, ph = bx + self.pad, by + self.title_h, self.preview_bb:getWidth(), self.preview_bb:getHeight()
    bb:blitFrom(self.preview_bb, px, py, 0, 0, pw, ph)
    if Theme.nightMode() then bb:invertRect(px, py, pw, ph) end
    Shapes.cutCorners(bb, px, py, pw, ph, Skin.size("cut_small"), "r", Skin.c("bg"))
    Shapes.chamferFrame(bb, px, py, pw, ph, Skin.size("cut_small"), "r", Skin.size("stroke"), Skin.c("ink"))
    local body, mono = Text.spec("body", 16), Text.spec("mono", 15)
    for i, f in ipairs(self.fields) do
        local tx, cy, tw, _ry, _w, rx = self:trackRect(i)
        tx, cy, rx = tx + x, cy + y, rx + x
        local val, th = self.params[f.id] or f.min, S(18)
        local frac = max(0, min(1, (val - f.min) / (f.max - f.min)))
        Draw.left(bb, body, _(f.label), rx, cy - floor(self.row_h / 2), tx - rx - S(6), self.row_h, "ink")
        Controls.cells(bb, tx, cy - floor(th / 2), tw, th, frac)
        fill(bb, tx + floor(frac * (tw - S(5))), cy - floor(th / 2) - S(4), S(5), th + S(8), Skin.c("ink"))
        Draw.centred(bb, mono, tostring(floor((f.step and val or frac * 100) + 0.5)), tx + tw + S(4), cy - floor(self.row_h / 2),
            S(40), self.row_h, "ink")
    end
    local save, cancel = self:buttonRects()
    Draw.button(bb, save.x + x, save.y + y, save.w, save.h, _("Save brush"), nil, "primary")
    Draw.button(bb, cancel.x + x, cancel.y + y, cancel.w, cancel.h, _("Cancel"), nil, "secondary")
end

------------------------------------------------------------------------------
-- The pen test
------------------------------------------------------------------------------

function Windows.PenTest.paintTo(self, bb, x, y)
    fill(bb, x, y, self.sw, self.sh, Skin.c("bg"))
    local t, ph = Skin.size("stroke"), S(36)
    local close = _("Close")
    local pw = max(S(84), Draw.buttonWidth(close))
    local px, py = x + self.sw - self.pad - pw, y + floor((self.top_h - t - ph) / 2)
    Draw.title(bb, _("Test pen and touch"), x + self.pad, y, px - x - 2 * self.pad, self.top_h - t, 22)
    Draw.button(bb, px, py, pw, ph, close, nil, "primary")
    self._close = { x = px, y = py, w = pw, h = ph }
    fill(bb, x, y + self.top_h - t, self.sw, t, Skin.c("ink"))
    self.text:paintTo(bb, x + self.pad, y + self.top_h + self.pad)
    local hint = require("ink/ui/cyber/widgets").textBox{ text = self.HINT, kind = "small", color = "muted", width = self.sw - 2 * self.pad }
    hint:paintTo(bb, x + self.pad, y + self.sh - self.pad - hint:getSize().h)
    hint:free()
    for _i, d in ipairs(self.dots) do
        local role = d.kind == "pen" and "accent" or (d.kind == "eraser" or d.kind == "palm") and "line" or "ink"
        fill(bb, x + d.x - 3, y + d.y - 3, 7, 7, Skin.c(role))
    end
end

return Windows
