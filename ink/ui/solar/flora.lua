--[[
The plants of the Solar theme's drawings, SolarUI's own: leaves, buds and
flowers. Each takes the colours `c` (ink, leaf, stem, gold, pale, bloom, bloom2,
sky, sage, glass, cream) and a place, and returns SVG text.
]]

local Svg = require("ink/ui/solar/svg")

local n, group = Svg.n, Svg.group

local Flora = {}

-- `body` (drawn pointing up from the origin) repeated `count` times around
-- (cx, cy), each `r0` out from the centre. `body` may be a function of the index.
local function around(cx, cy, r0, count, body, start)
    local out = {}
    for i = 0, count - 1 do
        local b = type(body) == "function" and body(i) or body
        out[#out + 1] = string.format('<g transform="translate(%s %s) rotate(%s) translate(0 %s)">%s</g>',
            n(cx), n(cy), n((start or 0) + i * 360 / count), n(-r0), b)
    end
    return table.concat(out)
end
Flora.around = around

-- A pointed petal growing up from the origin.
local function petal(c, L, W, fill, sw)
    return Svg.path(string.format("M0 0 C%s %s %s %s 0 %s C%s %s %s %s 0 0Z",
        n(-W), n(-L * .3), n(-W * .8), n(-L * .8), n(-L), n(W * .8), n(-L * .8), n(W), n(-L * .3)), fill, c.ink, sw or 1.6)
end
Flora.petal = petal

-- A smooth leaf pointing right from (x, y), with its midrib and, when it is
-- large, side veins.
function Flora.leaf(c, x, y, rot, L, W, fill, bare)
    local body = Svg.path(string.format("M0 0 C%s %s %s %s %s 0 C%s %s %s %s 0 0Z",
        n(L * .2), n(-W * 1.25), n(L * .7), n(-W * .95), n(L), n(L * .7), n(W * .55), n(L * .3), n(W * .85)), fill or c.leaf, c.ink, 1.8)
    if not bare then
        body = body .. Svg.line(string.format("M0 0 Q%s %s %s 0", n(L * .5), n(-W * .25), n(L * .9)), c.ink, 1.1)
        if L >= 36 then
            for _i, t in ipairs({ .28, .48, .66 }) do
                body = body .. Svg.line(string.format("M%s %s L%s %s M%s %s L%s %s", n(L * t), n(-W * .1), n(L * (t + .15)), n(-W * .62 * (1.1 - t)),
                    n(L * t), n(-W * .02), n(L * (t + .15)), n(W * .42 * (1.1 - t))), c.ink, .9)
            end
        end
    end
    return group(x, y, rot, body)
end

-- A full rose seen from above, `r` across its outer petals: rings of broad
-- petals that overlap, each ring shorter and turned against the last, round
-- a furled heart.
function Flora.rose(c, cx, cy, r, rot, fill, fill2)
    fill, fill2 = fill or c.bloom, fill2 or c.bloom2
    local function rosePetal(L, W, colour, fold)
        local body = Svg.path(string.format("M0 0 C%s %s %s %s %s %s Q0 %s %s %s C%s %s %s %s 0 0Z",
            n(-W * 1.05), n(-L * .2), n(-W * 1.3), n(-L * .92), n(-W * .28), n(-L * 1.03), n(-L * .9), n(W * .28), n(-L * 1.03),
            n(W * 1.3), n(-L * .92), n(W * 1.05), n(-L * .2)), colour, c.ink, 1.5)
        if not fold then return body end
        return body .. Svg.line(string.format("M%s %s Q0 %s %s %s", n(-W * .62), n(-L * .74), n(-L * .92), n(W * .62), n(-L * .74)), c.ink, .9)
    end
    -- one ring: `count` petals `len` long, no two quite the same length
    local function ring(count, len, wide, colour, start, fold)
        return around(0, 0, 0, count, function(i)
            local L = r * len * (.94 + .12 * Svg.vary(i, count))
            return rosePetal(L, L * wide, colour, fold)
        end, start)
    end
    local body = around(0, 0, r * .6, 5, petal(c, r * .56, r * .2, c.leaf, 1.3), 36)
        .. ring(6, 1, .56, fill, 0, r >= 30)
        .. ring(5, .8, .56, fill2, 30, r >= 30)
        .. ring(5, .6, .54, fill, 66)
        .. ring(3, .42, .56, fill2, 20)
        .. Svg.circle(0, 0, r * .2, fill, c.ink, 1.3)
        .. Svg.line(Svg.poly(Svg.spiral(0, 0, r * .15, 1.3, 40)), c.ink, 1)
    return group(cx, cy, rot or 0, body)
end

-- A rosebud growing up from its stalk at (x, y), `s` tall to the shoulder.
function Flora.rosebud(c, x, y, rot, s, fill)
    local body = Svg.path(string.format("M0 0 C%s %s %s %s 0 %s C%s %s %s %s 0 0Z",
        n(-s * .6), n(-s * .25), n(-s * .55), n(-s), n(-s * 1.45), n(s * .55), n(-s), n(s * .6), n(-s * .25)), fill or c.bloom, c.ink, 1.7)
        .. Svg.line(string.format("M%s %s C%s %s %s %s %s %s", n(-s * .26), n(-s * .25), n(-s * .1), n(-s * .7), n(s * .3), n(-s * .9), n(s * .05), n(-s * 1.38)), c.ink, 1)
        .. Svg.path(string.format("M0 0 C%s %s %s %s %s %s C%s %s %s %s 0 0Z",
            n(-s * .62), n(-s * .2), n(-s * .6), n(-s * .7), n(-s * .3), n(-s * .98), n(-s * .3), n(-s * .6), n(-s * .15), n(-s * .3)), c.leaf, c.ink, 1.3)
        .. Svg.path(string.format("M0 0 C%s %s %s %s %s %s C%s %s %s %s 0 0Z",
            n(s * .55), n(-s * .1), n(s * .85), n(-s * .4), n(s * .92), n(-s * .78), n(s * .6), n(-s * .5), n(s * .3), n(-s * .3)), c.leaf, c.ink, 1.3)
        .. Svg.ellipse(0, s * .08, s * .22, s * .2, 0, c.leaf, c.ink, 1.3)
    return group(x, y, rot, body)
end

-- A daisy whose blunt petals read as the teeth of a wheel.
function Flora.daisy(c, cx, cy, r, count, fill)
    local function blunt(L, W)
        return Svg.path(string.format("M%s 0 L%s %s Q0 %s %s %s L%s 0Z", n(-W * .7), n(-W), n(-L * .8), n(-L * 1.12), n(W), n(-L * .8), n(W * .7)), fill or c.cream, c.ink, 1.6)
    end
    local body = around(0, 0, r * .36, count, blunt(r * .64, r * .17))
        .. Svg.circle(0, 0, r * .42, c.gold, c.ink, 2)
        .. Svg.circle(0, 0, r * .16, c.bloom, c.ink, 1.4)
    return group(cx, cy, 0, body)
end

-- A tulip growing up from (x, y), `s` tall in the cup.
function Flora.tulip(c, x, y, rot, s, fill)
    local body = Svg.path(string.format("M0 0 C%s %s %s %s %s %s L%s %s L0 %s L%s %s L%s %s C%s %s %s %s 0 0Z",
        n(-s * .7), n(-s * .05), n(-s * .7), n(-s * .7), n(-s * .5), n(-s * 1.15), n(-s * .22), n(-s * .8), n(-s * 1.25), n(s * .22), n(-s * .8),
        n(s * .5), n(-s * 1.15), n(s * .7), n(-s * .7), n(s * .7), n(-s * .05)), fill or c.bloom, c.ink, 1.7)
        .. Svg.line(string.format("M%s %s Q%s %s 0 %s M%s %s Q%s %s 0 %s", n(-s * .22), n(-s * .8), n(-s * .3), n(-s * .3), n(-s * .02),
            n(s * .22), n(-s * .8), n(s * .3), n(-s * .3), n(-s * .02)), c.ink, 1)
    return group(x, y, rot, body)
end

-- A whiplash line across a vw x vh canvas: it swells, thins and ends in a
-- curl. Also returns its points, for what grows on it.
function Flora.whiplash(c, vw, vh)
    local r = vh * .3
    local pts = Svg.spline({ { 2, vh * .62 }, { vw * .25, vh * .3 }, { vw * .55, vh * .72 }, { vw * .8, vh * .4 }, { vw - r * 2.6, vh * .5 } }, 12)
    local last = pts[#pts]
    local curl = Svg.spiral(last[1], last[2] - r, r, 1.3, 180, true)
    return Svg.path(Svg.ribbon(pts, Svg.swell(vh * .22, 1)), c.ink) .. Svg.line(Svg.poly(curl), c.ink, 1.8), pts
end

-- A narcissus (nergis) of radius `R`: six cream petals round a ruffled
-- golden cup.
function Flora.narcissus(c, cx, cy, R)
    local body = around(0, 0, 0, 6, petal(c, R, R * .42, c.cream, 1.7), 0)
        .. Svg.circle(0, 0, R * .46, c.gold, c.ink, 1.9)
        .. Svg.dots(0, 0, R * .46, 10, R * .13, c.gold) .. Svg.circle(0, 0, R * .3, c.bloom2, c.ink, 1.3)
        .. Svg.circle(0, 0, R * .12, c.ink)
    return group(cx, cy, 0, body)
end

-- A crocus of height `s` at (x, y): three pointed petals forming a goblet
-- round a tuft of golden stamens.
function Flora.crocus(c, x, y, rot, s)
    local side = petal(c, s, s * .36, c.cream, 1.7)
    local body = group(0, 0, -26, side) .. group(0, 0, 26, side)
        .. Svg.line(string.format("M%s %s L%s %s M%s %s L%s %s M0 %s L0 %s", n(-s * .05), n(-s * .2), n(-s * .12), n(-s * .7),
            n(s * .05), n(-s * .2), n(s * .12), n(-s * .7), n(-s * .1), n(-s * .66)), c.gold, 3)
        .. group(0, 0, 0, petal(c, s * 1.1, s * .4, c.cream, 1.7))
        .. Svg.line(string.format("M0 %s L0 %s M%s %s L%s %s M%s %s L%s %s", n(-s * .15), n(-s * .85), n(-s * .1), n(-s * .15), n(-s * .26), n(-s * .6), n(s * .1), n(-s * .15), n(s * .26), n(-s * .6)), c.bloom2, 2.2)
    return group(x, y, rot, body)
end

-- A pansy (hercai menekşe) of radius `R`: two upper petals, two at the
-- sides and a broad golden one below, with whiskers to the dark eye.
function Flora.pansy(c, cx, cy, R)
    local whiskers = {}
    for _i, a in ipairs({ -50, 0, 50 }) do
        local x, y = Svg.pol(R * .5, a + 180)
        whiskers[#whiskers + 1] = string.format("M0 0 L%s %s", n(x), n(y))
    end
    local body = group(0, 0, -36, petal(c, R * 1.05, R * .55, c.sky, 1.7)) .. group(0, 0, 36, petal(c, R * 1.05, R * .55, c.sky, 1.7))
        .. group(0, 0, -96, petal(c, R * .95, R * .5, c.glass, 1.7)) .. group(0, 0, 96, petal(c, R * .95, R * .5, c.glass, 1.7))
        .. group(0, 0, 180, petal(c, R * 1.05, R * .7, c.gold, 1.7))
        .. Svg.line(table.concat(whiskers, " "), c.ink, 1.3) .. Svg.circle(0, 0, R * .2, c.gold, c.ink, 1.4) .. Svg.circle(0, 0, R * .09, c.ink)
    return group(cx, cy, 0, body)
end

-- A dandelion in bloom (karahindiba) of radius `R` seen from the front: a
-- ruff of green bracts under two rings of thin golden florets.
function Flora.karahindiba(c, cx, cy, R)
    local body = around(0, 0, R * .1, 12, petal(c, R * .98, R * .1, c.leaf, 1.2), 15)
        .. around(0, 0, R * .1, 24, petal(c, R * .9, R * .11, c.gold, 1.2), 7)
        .. around(0, 0, R * .08, 18, petal(c, R * .62, R * .1, c.pale, 1.1), 10)
        .. Svg.circle(0, 0, R * .2, c.gold, c.ink, 1.4) .. Svg.dots(0, 0, R * .08, 5, R * .06, c.ink)
    return group(cx, cy, 0, body)
end

-- A broad petal with a notch at its tip, growing up from the origin.
local function notched(c, L, W, fill, sw)
    return Svg.path(string.format("M0 0 C%s %s %s %s %s %s Q0 %s %s %s C%s %s %s %s 0 0Z",
        n(-W * .95), n(-L * .28), n(-W * 1.2), n(-L * .96), n(-W * .3), n(-L), n(-L * .84), n(W * .3), n(-L),
        n(W * 1.2), n(-L * .96), n(W * .95), n(-L * .28)), fill, c.ink, sw)
end

-- A five-petal blossom (apple, wild rose) of radius `R` in `fill`, with a
-- golden heart: `back`, when given, is the colour of five more petals that
-- show between the first; a large one gets a line down each petal and
-- stamens round its heart.
function Flora.blossom(c, cx, cy, R, fill, back, rot)
    local sw = math.max(.9, math.min(1.7, R * .07))
    local body = (back and around(0, 0, 0, 5, notched(c, R, R * .46, back, sw), 36) or "")
        .. around(0, 0, 0, 5, notched(c, back and R * .85 or R, R * .5, fill or c.cream, sw), 0)
    if R >= 18 then
        body = body .. around(0, 0, R * .34, 5, Svg.line(string.format("M0 0 L0 %s", n(-R * .34)), c.ink, sw * .6), 0)
            .. Svg.dots(0, 0, R * .38, 10, R * .09, c.ink)
    end
    body = body .. Svg.circle(0, 0, R * .26, c.gold, c.ink, sw)
    if R >= 18 then body = body .. Svg.dots(0, 0, R * .12, 5, R * .07, c.ink) end
    return group(cx, cy, rot or 0, body)
end

return Flora
