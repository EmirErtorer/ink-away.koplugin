--[[
The parts of the grid of cards the Solar theme has its own of (see
ink/ui/cyber/thumbgrid.lua): covers standing in a soft shadow as on SolarUI's
Notebooks page, folders as arched windows with a golden line, a plant by the
title, round marks and a dot for each page.
]]

local _ = require("ink/l10n")
local Art = require("ink/ui/solar/art")
local Draw = require("ink/ui/cyber/draw")
local Flowers = require("ink/ui/solar/flowers")
local Shapes = require("ink/ui/cyber/shapes")
local Sheets = require("ink/ui/solar/sheets")
local Skin = require("ink/ui/skin")
local Text = require("ink/ui/cyber/text")

local floor, max, min = math.floor, math.max, math.min
local S = Skin.px
local fill = Shapes.fill

local Grid = {}

------------------------------------------------------------------------------
-- The bar at the top
------------------------------------------------------------------------------

function Grid.backButton(bb, x, y, h) Draw.button(bb, x, y, h, h, nil, "back", "icon") end

-- The plant, where there is room for it, then the name.
function Grid.paintTitle(bb, title, x, y, room, h)
    local function widthAt(size) local spec = Text.spec("display", size); return Text.width(spec, title) end
    local s = min(h, S(40))
    if widthAt(20) + s + S(8) <= room then
        Art.draw(bb, "plant", x, y + floor((h - s) / 2) + S(2), s, s, Flowers.forTitle(title))
        x, room = x + s + S(8), room - s - S(8)
    end
    local size = 27
    while size > 15 and widthAt(size) > room do size = size - 1 end
    Draw.left(bb, Text.spec("display", size), title, x, y, room, h, "ink")
end

function Grid.tabShape(bb, x, y, w, h, selected)
    local r = min(Skin.size("cut_small"), floor(h / 3))
    Shapes.chamfer(bb, x, y, w, h, r, "tb", Skin.c(selected and "accent" or "soft"))
    if Skin.mono() and not selected then Shapes.chamferFrame(bb, x, y, w, h, r, "tb", Skin.size("hair"), Skin.c("ink")) end
end

------------------------------------------------------------------------------
-- Cards
------------------------------------------------------------------------------

function Grid.cardFrame(bb, x, y, w, h, soft)
    if soft then
        Shapes.chamferBox(bb, x, y, w, h, Skin.size("cut"), "tb", Skin.size("stroke"), Skin.c("soft"), Skin.c("line"))
        return
    end
    -- (in black and white a shadow would be a black bar)
    if not Skin.mono() then
        local d, c = S(4), Skin.c("line")
        fill(bb, x + w, y + d, d, h, c)
        fill(bb, x + d, y + h, w - d, d, c)
    end
    Shapes.frame(bb, x, y, w, h, Skin.size("hair"), Skin.c("ink"))
end

function Grid.selectedFrame(bb, x, y, w, h)
    local m, t = S(5), S(3)
    Shapes.chamferFrame(bb, x - m, y - m, w + 2 * m, h + 2 * m, S(8), "trbl", t, Skin.c("accent"))
end

function Grid.tick(bb, x, y, d, on)
    local r = floor(d / 2)
    Shapes.dot(bb, x + r, y + r, r, Skin.c(on and "accent" or "bg"))
    Shapes.ring(bb, x + r, y + r, r, Skin.size("stroke"), Skin.c("ink"))
    if on then Draw.icon(bb, "check", x, y, d, d, S(17), "on_accent") end
end

-- A folder: an arched window over another, its icon behind the glass and, on the
-- sill, how many things are in it.
function Grid.folder(bb, it, x, y, w, h)
    local G = require("ink/ui/cyber/thumbgrid")
    local rgb, icon = G.lookOf(it)
    local t, off = Skin.size("stroke"), S(6)
    local ink = Skin.c("ink")
    y, h = y + S(6), h - S(6)   -- (room for the crown)
    local fw, fh = w - off, h - off
    local r = floor(fw * 0.4)
    Shapes.chamferBox(bb, x + off, y, fw, fh, r, "tr", t, Skin.c("bg"), Skin.c(Skin.mono() and "ink" or "line"))
    local fx, fy = x, y + off
    Shapes.chamferBox(bb, fx, fy, fw, fh, r, "tr", t, rgb and Skin.show(rgb) or Skin.c("soft"), ink)
    local g, sill = S(5), S(21)
    if not Skin.mono() then
        Shapes.chamferFrame(bb, fx + g, fy + g, fw - 2 * g, fh - sill - g, r - g, "tr", Skin.size("hair"), Skin.c("gold"))
    end
    fill(bb, fx + t, fy + fh - sill, fw - 2 * t, sill - t, Skin.c("bg"))
    fill(bb, fx, fy + fh - sill, fw, Skin.size("hair"), ink)
    local spec, n = Text.spec("body", 12), G.countOf(it)
    Draw.centred(bb, spec, n and string.format("%s \u{00B7} %d", _("Folder"), n) or _("Folder"), fx + S(4), fy + fh - sill, fw - S(8), sill, "ink")
    Draw.icon(bb, icon, fx, fy + floor(r * 0.12), fw, fh - sill, floor(min(fw, fh - sill) * 0.46), G.inkOn(rgb))
    local cw, ch = S(36), S(14)
    Art.draw(bb, "crown", fx + floor((fw - cw) / 2), fy - floor(ch * 0.5), cw, ch)
end

------------------------------------------------------------------------------
-- Pages, and nothing to show
------------------------------------------------------------------------------

function Grid.footer(self, bb, x, y)
    local pages, page = self:gridCount(), self.gpage
    self._prev, self._next = nil, nil
    if pages < 2 then return end
    local side, w = S(44), S(46)
    local by = y + self.sh - self.bot_h + floor((self.bot_h - side) / 2)
    -- (a tap beside a round button turns the page too)
    local reach = w + S(26)
    if page > 0 then
        Draw.button(bb, x + self.pad, by, w, side, nil, "back", "icon")
        self._prev = { x = x + self.pad, y = by, w = reach, h = side }
    end
    if page < pages - 1 then
        Draw.button(bb, x + self.sw - self.pad - w, by, w, side, nil, "forward", "icon_on")
        self._next = { x = x + self.sw - self.pad - reach, y = by, w = reach, h = side }
    end
    local mx = x + reach + 2 * self.pad
    Sheets.paintPages(bb, mx, by + floor((side - Sheets.pageHeight()) / 2), max(1, self.sw - 2 * (reach + 2 * self.pad)), page + 1, pages)
end

-- A plant over the words.
function Grid.emptyHead() return S(118) end
function Grid.emptyBox(bb, x, y, w)
    local s = S(104)
    Art.draw(bb, "plant", x + floor((w - s) / 2), y, s, s, "tulip")
end

return Grid
