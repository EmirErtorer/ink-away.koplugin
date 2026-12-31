--[[
The flowers that hold an icon in the Solar theme (a main choice of a sheet), as
the tabs of SolarUI's menu do: nine heads in bloom round a pale heart, which the
icon is laid on. A head is drawn round (0, 0) with petals reaching R.
]]

local Flora = require("ink/ui/solar/flora")
local Svg = require("ink/ui/solar/svg")

local n, pol, group, around = Svg.n, Svg.pol, Svg.group, Flora.around
local abs, sin, cos, rad, pi = math.abs, math.sin, math.cos, math.rad, math.pi

local Heads = {}

-- The heart's radius as a share of the flower's.
Heads.HEART = 0.62

local WIDTH = 2   -- of the outlines

-- How far out a petal's edge is, from one side (-1) to the other (1): a round
-- one, a crinkled one (a poppy's) and a toothed one (a cosmos's).
local function round(u) return 1 - .1 * u * u - .12 * u ^ 6 end
local function crinkled(u) return round(u) * (1 + .04 * cos(5 * pi * u)) end
local function toothed(u) return round(u) - .07 * abs(sin(2.5 * pi * u)) end

-- A petal that fans out L long and `half` degrees to each side.
local function fan(c, L, half, tip, fill)
    local pts = { { 0, 0 } }
    for k = -10, 10 do pts[#pts + 1] = { pol(L * tip(k / 10), k / 10 * half) } end
    return Svg.path(Svg.poly(pts, true), fill, c.ink, WIDTH)
end

-- A pointed petal L long and W to each side.
local function spear(c, L, W, fill) return Flora.petal(c, L, W, fill, WIDTH) end

-- A ring of `count` petals, no two quite the same length: make(share of the length).
local function ring(count, start, salt, make)
    return around(0, 0, 0, count, function(i) return make(.93 + .07 * Svg.vary(i, salt)) end, start)
end

-- Short strokes on the petals at the given angles.
local function creases(c, R, angles, r0, r1)
    local d = {}
    for i, a in ipairs(angles) do
        local x0, y0 = pol(R * r0, a)
        local x1, y1 = pol(R * r1, a)
        d[i] = string.format("M%s %s L%s %s", n(x0), n(y0), n(x1), n(y1))
    end
    return Svg.line(table.concat(d, " "), c.ink, 1.1)
end

local KINDS = {
    -- sunflower: two rings of rays
    function(c, R)
        return ring(13, 14, 1, function(k) return spear(c, R * k, R * .2, c.bloom) end)
            .. ring(13, 0, 2, function(k) return spear(c, R * k, R * .23, c.gold) end)
    end,
    -- narcissus: six pointed petals behind a frilled cup
    function(c, R)
        local pts = {}
        for a = -180, 172, 8 do pts[#pts + 1] = { pol(R * (.77 + .03 * cos(rad(a * 10))), a) } end
        return ring(6, 30, 3, function(k) return spear(c, R * (.94 + k * .06), R * .5, c.pale) end)
            .. Svg.path(Svg.poly(pts, true), c.bloom, c.ink, WIDTH)
    end,
    -- daisy: slender blunt petals in two rings
    function(c, R)
        return ring(13, 21, 4, function(k) return fan(c, R * k * .97, 12, round, c.bloom) end)
            .. ring(13, 7, 5, function(k) return fan(c, R * k, 13, round, c.bloom2) end)
    end,
    -- pansy: two petals up, two at the sides, a broad one below
    function(c, R)
        return group(0, 0, -34, fan(c, R, 40, round, c.glass)) .. group(0, 0, 34, fan(c, R * .97, 40, round, c.glass))
            .. group(0, 0, -103, fan(c, R * .9, 36, round, c.sky)) .. group(0, 0, 103, fan(c, R * .92, 36, round, c.sky))
            .. group(0, 0, 180, fan(c, R * .96, 50, round, c.gold))
            .. creases(c, R, { 150, 165, 180, 195, 210, -103, 103 }, .72, .84)
    end,
    -- poppy: four wide crinkled petals
    function(c, R)
        return group(0, 0, 84, fan(c, R * .9, 44, crinkled, c.bloom)) .. group(0, 0, -94, fan(c, R * .92, 44, crinkled, c.bloom))
            .. group(0, 0, -6, fan(c, R, 54, crinkled, c.bloom)) .. group(0, 0, 176, fan(c, R * .98, 52, crinkled, c.bloom))
            .. creases(c, R, { -28, -6, 16, 62, 106, 154, 176, 198, -72, -116 }, .72, .85)
    end,
    -- lily: six long petals with a stamen in each gap
    function(c, R)
        return creases(c, R, { 30, 90, 150, 210, 270, 330 }, .6, .86)
            .. around(0, 0, R * .88, 6, Svg.ellipse(0, 0, R * .085, R * .05, 0, c.bloom, c.ink, 1), 30)
            .. ring(3, 60, 6, function(k) return spear(c, R * k, R * .3, c.gold) end)
            .. ring(3, 0, 7, function(k) return spear(c, R * k, R * .34, c.gold) end)
    end,
    -- rose: sepal tips, then two rings of overlapping petals
    function(c, R)
        return around(0, 0, 0, 5, spear(c, R, R * .16, c.leaf), 48)
            .. ring(5, 12, 8, function(k) return fan(c, R * k * .97, 46, round, c.bloom) end)
            .. ring(5, 48, 9, function(k) return fan(c, R * k * .84, 44, round, c.bloom2) end)
    end,
    -- anemone: two rings of round petals
    function(c, R)
        return ring(7, 35, 10, function(k) return fan(c, R * k, 27, round, c.glass) end)
            .. ring(7, 9, 11, function(k) return fan(c, R * k * .86, 25, round, c.sky) end)
    end,
    -- cosmos: eight toothed petals over eight more
    function(c, R)
        return ring(8, 33, 12, function(k) return fan(c, R * k * .96, 20, toothed, c.bloom2) end)
            .. ring(8, 11, 13, function(k) return fan(c, R * k, 23, toothed, c.bloom) end)
    end,
}
Heads.COUNT = #KINDS

-- Head number `kind` in the middle of a vw x vh canvas, its heart empty.
function Heads.draw(c, vw, vh, kind)
    local R = math.min(vw, vh) * .48
    local r = R * Heads.HEART
    return group(vw / 2, vh / 2, 0, KINDS[(kind - 1) % #KINDS + 1](c, R)
        .. Svg.circle(0, 0, r + R * .07, c.gold, c.ink, WIDTH) .. Svg.circle(0, 0, r, c.cream, c.ink, WIDTH))
end

return Heads
