--[[
The parts of the Cards screens the Solar theme has its own of (see
ink/ui/cyber/cards.lua): round boxes and marks, a locked side sown with sprigs
under a flower, and a fold with a bud's bite out of each edge.
]]

local Art = require("ink/ui/solar/art")
local Shapes = require("ink/ui/cyber/shapes")
local Skin = require("ink/ui/skin")

local floor, max, min = math.floor, math.max, math.min
local S = Skin.px

local Cards = {}

local function base() return require("ink/ui/cyber/cards") end

-- The radius and round corners of a box this tall.
function Cards.cutFor(w, h)
    if min(w, h) < S(8) then return 0 end
    if h >= S(56) then return min(Skin.size("cut"), floor(min(w, h) / 3)), "tb" end
    return floor(min(w, h) / 2), "trbl"
end

function Cards.disc(bb, cx, cy, r, color) Shapes.dot(bb, floor(cx), floor(cy), r, base().colourOf(color)) end

function Cards.ring(bb, cx, cy, r, t, color) Shapes.ring(bb, floor(cx), floor(cy), r, t, base().colourOf(color)) end

-- Rows of small sprigs, every second row moved along by half.
function Cards.pattern(bb, x, y, w, h)
    x, y, w, h = floor(x), floor(y), floor(w), floor(h)
    local sw, sh, gap = S(18), S(9), S(30)
    local row = 0
    for yy = y + S(12), y + h - sh - S(6), S(24) do
        for xx = x + S(12) + (row % 2) * floor(gap / 2), x + w - sw - S(6), gap do
            Art.draw(bb, "sprig", xx, yy, sw, sh, "bottom")
        end
        row = row + 1
    end
end

function Cards.badgeShape(bb, x, y, w, h, color)
    local rim = S(2)
    Shapes.chamfer(bb, x - rim, y - rim, w + 2 * rim, h + 2 * rim, floor(h / 2) + rim, "trbl", Skin.c("bg"))
    Shapes.chamfer(bb, x, y, w, h, floor(h / 2), "trbl", color)
end

-- The seal is the heart of a flower.
function Cards.seal(bb, cx, cy, r)
    local d = floor(r * 2.9)
    Shapes.dot(bb, cx, cy, floor(d / 2) + S(6), Skin.c("bg"))
    Art.draw(bb, "head", cx - floor(d / 2), cy - floor(d / 2), d, d, 9)
end

function Cards.fold(bb, x, y, w, n, t)
    local grey, hair = Skin.show({ 150, 150, 150 }), max(1, S(1))
    for dx = n + S(12), w - n - S(14), S(12) do Shapes.dot(bb, x + dx, y, hair, grey) end
    for i = -n, n do
        local d = floor(math.sqrt(n * n - i * i) + 0.5)
        Shapes.fill(bb, x - 1, y + i, d + 1, 1, Skin.c("bg"))
        Shapes.fill(bb, x + w - d, y + i, d + 1, 1, Skin.c("bg"))
    end
    -- (the bite's edge, only the half that lies on the card)
    for i = -n, n do
        local d = floor(math.sqrt(n * n - i * i) + 0.5)
        local inner = floor(math.sqrt(max(0, (n - t) * (n - t) - i * i)) + 0.5)
        if math.abs(i) > n - t then inner = 0 end
        Shapes.fill(bb, x + inner, y + i, max(1, d - inner), 1, Skin.c("ink"))
        Shapes.fill(bb, x + w - d, y + i, max(1, d - inner), 1, Skin.c("ink"))
    end
end

function Cards.maskFrame(bb, x, y, w, h, c)
    local t = max(2, S(3))
    Shapes.chamferFrame(bb, floor(x - t), floor(y - t), floor(w + 2 * t), floor(h + 2 * t), S(8), "trbl", t, c.fill)
end

local Screens = {}
Cards.Screens = Screens

-- As over the library: a plant, then the name.
function Screens.paintTitle(bb, title, x, y, room, h) require("ink/ui/solar/thumbgrid").paintTitle(bb, title, x, y, room, h) end

function Screens.pageMark(bb, x, y, w, h, page, pages)
    local Sheets = require("ink/ui/solar/sheets")
    Sheets.paintPages(bb, x, y + floor((h - Sheets.pageHeight()) / 2), w, page, pages)
end

local Browser = {}
Cards.Browser = Browser

function Browser.colourMark(_self, bb, mx, my, rr, on, col)
    Shapes.dot(bb, mx, my, rr - S(3), col.fill)
    Shapes.ring(bb, mx, my, rr, on and S(3) or max(1, S(1)), Skin.c(on and "ink" or "line"))
end

return Cards
