--[[
The drawings the Solar theme dresses its screens with, SolarUI's: a plant for a
title, the vine under a page's header, the curl a title's line ends in, a curl
for a panel's corners and leaves for the edge of a toolbar. Each is a
function(c, vw, vh, param) returning SVG for a vw x vh canvas, in the colours `c`.
They are drawn bold, to read at the size of a button.
]]

local Flora = require("ink/ui/solar/flora")
local Heads = require("ink/ui/solar/heads")
local Svg = require("ink/ui/solar/svg")

local group = Svg.group

local Drawings = {}

-- A short stalk from the foot of the canvas up to `top` of its height, with a
-- leaf on each side.
local function stalk(c, vw, vh, top)
    local pts = Svg.spline({ { vw * .5, vh }, { vw * .46, vh * (top + 1) / 2 }, { vw * .5, vh * top } }, 8)
    local len = Svg.length(pts)
    local x1, y1 = Svg.along(pts, len * .1)
    local x2, y2 = Svg.along(pts, len * .2)
    return Svg.line(Svg.poly(pts), c.stem, vh * .06)
        .. Flora.leaf(c, x1, y1, -150, vh * .3, vh * .1, nil, true)
        .. Flora.leaf(c, x2, y2, -32, vh * .34, vh * .11, nil, true)
end

-- The plants, by name: how each stands on a canvas, and its flower alone round
-- (x, y), `s` the size it is given.
local PLANTS = {
    narcissus = { function(c, w, h) return stalk(c, w, h, .6) .. Flora.narcissus(c, w * .5, h * .38, h * .36) end,
        function(c, x, y, s) return Flora.narcissus(c, x, y, s * .34) end },
    rose = { function(c, w, h) return stalk(c, w, h, .6) .. Flora.rose(c, w * .5, h * .4, h * .34, 12) end,
        function(c, x, y, s) return Flora.rose(c, x, y, s * .36, 10) end },
    crocus = { function(c, w, h) return stalk(c, w, h, .66) .. Flora.crocus(c, w * .5, h * .66, 0, h * .56) end,
        function(c, x, y, s) return Flora.crocus(c, x, y + s * .2, 0, s * .55) end },
    pansy = { function(c, w, h) return stalk(c, w, h, .6) .. Flora.pansy(c, w * .5, h * .38, h * .34) end,
        function(c, x, y, s) return Flora.pansy(c, x, y, s * .34) end },
    daisy = { function(c, w, h) return stalk(c, w, h, .6) .. Flora.daisy(c, w * .5, h * .38, h * .36, 10) end,
        function(c, x, y, s) return Flora.daisy(c, x, y, s * .34, 10) end },
    dandelion = { function(c, w, h) return stalk(c, w, h, .6) .. Flora.karahindiba(c, w * .5, h * .38, h * .34) end,
        function(c, x, y, s) return Flora.karahindiba(c, x, y, s * .34) end },
    tulip = { function(c, w, h) return stalk(c, w, h, .56) .. Flora.tulip(c, w * .5, h * .58, 0, h * .34) end,
        function(c, x, y, s) return Flora.tulip(c, x, y + s * .2, 0, s * .36) end },
    blossom = { function(c, w, h) return stalk(c, w, h, .6) .. Flora.blossom(c, w * .5, h * .38, h * .34, c.bloom2, c.bloom) end,
        function(c, x, y, s) return Flora.blossom(c, x, y, s * .34, c.bloom2, c.bloom) end },
    bud = { function(c, w, h) return stalk(c, w, h, .56) .. Flora.rosebud(c, w * .5, h * .58, 0, h * .28) end,
        function(c, x, y, s) return Flora.rosebud(c, x, y, 50, s * .26) end },
}

-- A plant standing on the foot of its canvas (`name` one of the ones above).
function Drawings.plant(c, vw, vh, name) return (PLANTS[name] or PLANTS.bud)[1](c, vw, vh) end

-- The rule under a page's header: a whiplash line with leaves on it and, before
-- its curl, the page's flower.
function Drawings.rule(c, vw, vh, name)
    local line, pts = Flora.whiplash(c, vw, vh)
    local len = Svg.length(pts)
    local out = {}
    for i, f in ipairs({ .12, .34, .58 }) do
        local x, y, ang = Svg.along(pts, len * f)
        out[i] = Flora.leaf(c, x, y, ang + (i % 2 == 0 and 34 or -34), vh * .7, vh * .22, i == 2 and c.sage or c.leaf, true)
    end
    local x, y = Svg.along(pts, len * .86)
    return table.concat(out) .. line .. (PLANTS[name] or PLANTS.bud)[2](c, x, y - vh * .02, vh * 1.05)
end

-- The end of a title's line: it runs in from the left, bears a leaf and winds
-- into a curl.
function Drawings.curl(c, vw, vh)
    local r, y = vh * .3, vh * .5
    local pts = Svg.join({ { 0, y }, { vw - r * 2.4, y } }, Svg.spiral(vw - r * 2.4, y - r, r, 1.4, 180, true))
    return Flora.leaf(c, vw * .3, y, -38, vh * .62, vh * .2, nil, true) .. Svg.line(Svg.poly(pts), c.ink, 2.4)
end

-- A tendril and a leaf for a panel's corner, `turn` quarter turns round.
function Drawings.corner(c, vw, vh, turn)
    local m = vw / 2
    local body = Svg.line(Svg.poly(Svg.join({ { 2, vh * .8 }, { vw * .2, vh * .62 } }, Svg.spiral(vw * .42, vh * .46, vw * .26, 1.5, 200))), c.ink, 1.8)
        .. Flora.leaf(c, vw * .24, vh * .58, -60, vw * .5, vw * .15, c.leaf, true)
    return group(m, vh / 2, (turn or 0) * 90, group(-m, -vh / 2, 0, body))
end

-- Two leaves growing from the edge of a bar into it: from the canvas's "bottom",
-- "top", "left" or "right" side.
local TURN = { bottom = 0, left = 90, top = 180, right = 270 }
function Drawings.sprig(c, vw, vh, side)
    local deg = TURN[side] or 0
    local w, h = vw, vh
    if deg % 180 ~= 0 then w, h = vh, vw end
    local body = Flora.leaf(c, 0, h / 2, -148, w * .5, h * .3, c.leaf, true) .. Flora.leaf(c, 0, h / 2, -38, w * .56, h * .3, c.sage, true)
    return group(vw / 2, vh / 2, deg, body)
end

-- The runner the tabs hang from: a vine swaying from side to side, small leaves
-- under it.
function Drawings.runner(c, vw, vh)
    local way = {}
    for i = 0, 8 do way[#way + 1] = { 6 + (vw - 12) * i / 8, vh * (i % 2 == 0 and .62 or .36) } end
    local pts = Svg.spline(way, 8)
    local len = Svg.length(pts)
    local out = {}
    for i = 1, 7 do
        local x, y, ang = Svg.along(pts, len * (i - .45) / 7)
        out[i] = Flora.leaf(c, x, y, ang + (i % 2 == 0 and 140 or 38), vh * .7, vh * .22, i % 3 == 0 and c.sage or c.leaf, true)
    end
    return table.concat(out) .. Svg.path(Svg.ribbon(pts, vh * .3), c.stem, c.ink, 1.4)
end

-- A flower that holds an icon (see ink/ui/solar/heads.lua).
function Drawings.head(c, vw, vh, kind) return Heads.draw(c, vw, vh, kind) end

-- A flower by itself in the middle of its canvas.
function Drawings.flower(c, vw, vh, name)
    return (PLANTS[name] or PLANTS.bud)[2](c, vw / 2, vh / 2, math.min(vw, vh) * 1.3)
end

-- The crown of a cover's arch: a golden bead between two leaves.
function Drawings.crown(c, vw, vh)
    local m, y = vw / 2, vh * .6
    return Flora.leaf(c, m - vh * .2, y, 170, vw * .4, vw * .12, nil, true) .. Flora.leaf(c, m + vh * .2, y, 10, vw * .4, vw * .12, nil, true)
        .. Svg.circle(m, y, vh * .28, c.gold, c.ink, 1.5)
end

return Drawings
