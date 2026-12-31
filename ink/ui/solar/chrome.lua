--[[
The parts of the drawing screen the Solar theme has its own of (see
ink/ui/cyber/chrome.lua): leaves growing along the edge of a bar, a bud for the
light of Live, and round tiles for the notebook's bar.
]]

local Art = require("ink/ui/solar/art")
local Shapes = require("ink/ui/cyber/shapes")
local Skin = require("ink/ui/skin")

local floor, max = math.floor, math.max
local S = Skin.px

local Chrome = {}

-- The edge of a bar: a stem, with a pair of leaves at the end of every second
-- button. They are one small picture, so a long bar costs a few tiny blits.
function Chrome.edge(bb, x, y, w, h, side, step)
    Shapes.fill(bb, x, y, w, h, Skin.c("ink"))
    if not step or step < S(24) then return end
    local across = side == "bottom" or side == "top"
    local lw, lh = S(18), S(7)
    if not across then lw, lh = lh, lw end
    local at = step * 2
    while at < (across and w or h) - S(10) do
        local lx, ly
        if across then lx, ly = x + at - floor(lw / 2), side == "bottom" and y - lh or y + h
        else lx, ly = side == "right" and x - lw or x + w, y + at - floor(lh / 2) end
        Art.draw(bb, "sprig", lx, ly, lw, lh, side)
        at = at + step * 2
    end
end

function Chrome.light(bb, x, y, d)
    local r = floor(d / 2)
    Shapes.dot(bb, x + r, y + r, r, Skin.c("bg"))
    Shapes.ring(bb, x + r, y + r, r, max(1, S(1)), Skin.c("ink"))
    Shapes.dot(bb, x + r, y + r, max(2, r - S(3)), Skin.c("accent2"))
end

function Chrome.turnTile(bb, x, y, w, h)
    local r = floor(h / 2)
    Shapes.chamfer(bb, x, y, w, h, r, "trbl", Skin.c("soft"))
    if Skin.mono() then Shapes.chamferFrame(bb, x, y, w, h, r, "trbl", Skin.size("hair"), Skin.c("ink")) end
end

function Chrome.countText(index, count) return string.format("%d / %d", index, count) end

function Chrome.countFrame(bb, x, y, w, h)
    Shapes.chamferFrame(bb, x, y, w, h, floor(h / 2), "trbl", Skin.size("hair"), Skin.c("ink"))
end

return Chrome
