--[[
The parts of the drawing screen the Comic theme has its own of (see
ink/ui/cyber/chrome.lua): the tool in hand on a caption box that throws a shadow,
the page turns in boxes, and a burst for the light of Live.
]]

local Shapes = require("ink/ui/comic/shapes")
local Skin = require("ink/ui/skin")
local Tone = require("ink/ui/comic/tone")

local floor, min = math.floor, math.min
local S = Skin.px

local Chrome = {}

function Chrome.toolTile(bb, x, y, w, h)
    Shapes.box(bb, x, y, w, h, min(S(6), floor(h * 0.16)), Skin.size("stroke"), Skin.c("accent"), Skin.c("ink"), S(3))
end

function Chrome.light(bb, x, y, d)
    local s = d + S(6)
    Tone.burst(bb, x - S(3), y - S(3), s, s, "accent2", "ink", 8, S(1))
end

function Chrome.turnTile(bb, x, y, w, h)
    Shapes.box(bb, x, y, w, h, min(S(6), floor(h * 0.16)), Skin.size("stroke"), Skin.c("soft"), Skin.c("ink"))
end

function Chrome.countText(index, count) return string.format("%d / %d", index, count) end

function Chrome.countFrame(bb, x, y, w, h)
    Shapes.box(bb, x, y, w, h, 0, Skin.size("stroke"), Skin.c("bg"), Skin.c("ink"))
end

return Chrome
