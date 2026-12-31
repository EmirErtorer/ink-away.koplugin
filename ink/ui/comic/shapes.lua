--[[
The shapes of the Comic theme, in place of the cut ones of ink/ui/cyber/shapes.lua
and with the same arguments: caption boxes whose sides lean, straight panels,
round marks, and screentone for stripes and ruler ticks. A leaning side is a few
steps, so a box costs about ten of KOReader's C rectangle fills in any rotation.
]]

local Round = require("ink/ui/solar/shapes")
local Shapes = require("ink/ui/cyber/shapes")
local Skin = require("ink/ui/skin")
local Tone = require("ink/ui/comic/tone")

local Comic = {}

local floor, max, min = math.floor, math.max, math.min
local fill = Shapes.fill

-- How far the sides of a box lean, for the corners and the cut it was asked with:
-- not at all for a panel or anything tall, nil for one with round corners.
local function leanOf(cut, spec, h)
    if spec == "trbl" then return nil end
    if spec == "tb" or spec == "t" or cut <= 0 or h > Skin.px(64) then return 0 end
    return min(floor(cut * 0.7), floor(h * 0.22))
end

-- Call each(y, rows, shift) for the bands of a box h tall whose sides lean k px:
-- the top is k further right than the bottom.
local function bands(h, k, each)
    local from = 0
    for i = 0, k do
        local to = floor((i + 1) * h / (k + 1))
        if to > from then each(from, to - from, k - i) end
        from = to
    end
end

-- Fill a leaning box, and outline one.
function Comic.lean(bb, x, y, w, h, k, c)
    if k <= 0 then return fill(bb, x, y, w, h, c) end
    bands(h, k, function(at, n, shift) fill(bb, x + shift, y + at, w - k, n, c) end)
end

function Comic.leanFrame(bb, x, y, w, h, k, t, c)
    if k <= 0 then return Shapes.frame(bb, x, y, w, h, t, c) end
    bands(h, k, function(at, n, shift)
        fill(bb, x + shift, y + at, t, n, c)
        fill(bb, x + shift + w - k - t, y + at, t, n, c)
    end)
    fill(bb, x + k, y, w - k, t, c)
    fill(bb, x, y + h - t, w - k, t, c)
end

-- A box with its line and its hard shadow, all inside (x, y, w, h): leaning by k,
-- the shadow d px to the right and below.
function Comic.box(bb, x, y, w, h, k, t, fill_c, line_c, d, shade)
    if d and d > 0 then
        Comic.lean(bb, x + d, y + d, w - d, h - d, k, shade or Skin.c("shade"))
        w, h = w - d, h - d
    end
    if fill_c then Comic.lean(bb, x, y, w, h, k, fill_c) end
    if line_c then Comic.leanFrame(bb, x, y, w, h, k, t, line_c) end
end

function Comic.chamfer(bb, x, y, w, h, cut, spec, c)
    local k = leanOf(cut, spec, h)
    if not k then return Round.chamfer(bb, x, y, w, h, cut, spec, c) end
    if w > 0 and h > 0 then Comic.lean(bb, x, y, w, h, min(k, floor(w / 3)), c) end
end

function Comic.chamferFrame(bb, x, y, w, h, cut, spec, t, c)
    local k = leanOf(cut, spec, h)
    if not k then return Round.chamferFrame(bb, x, y, w, h, cut, spec, t, c) end
    Comic.leanFrame(bb, x, y, w, h, min(k, floor(w / 3)), t, c)
end

function Comic.cutCorners(bb, x, y, w, h, cut, spec, c)
    local k = leanOf(cut, spec, h)
    if not k then return Round.cutCorners(bb, x, y, w, h, cut, spec, c) end
    k = min(k, floor(w / 3))
    if k <= 0 then return end
    bands(h, k, function(at, n, shift)
        fill(bb, x, y + at, shift, n, c)
        fill(bb, x + w - k + shift, y + at, k - shift, n, c)
    end)
end

function Comic.chamferBox(bb, x, y, w, h, cut, spec, t, fill_c, line_c)
    if fill_c then Comic.chamfer(bb, x, y, w, h, cut, spec, fill_c) end
    if line_c then Comic.chamferFrame(bb, x, y, w, h, cut, spec, t, line_c) end
end

-- What Cyber marks with brackets is a panel here.
function Comic.brackets(bb, x, y, w, h, _len, t, c) Shapes.frame(bb, x, y, w, h, t, c) end
function Comic.sideBrackets(bb, x, y, w, h, _arm, t, c) Shapes.frame(bb, x, y, w, h, t, c) end

-- Stripes are screentone, ruler ticks tone that fades out.
function Comic.stripes(bb, x, y, w, h, _dir, period, thick, c)
    Tone.dots(bb, x, y, w, h, c, max(4, floor(period * 0.8)), min(0.8, max(0.3, thick / period * 1.4)))
end

function Comic.ticks(bb, x, y, w, h, _period, _t, c) Tone.fade(bb, x, y, w, h, c, "right", max(4, floor(h / 2))) end

Comic.dot, Comic.ring = Round.dot, Round.ring

return Comic
