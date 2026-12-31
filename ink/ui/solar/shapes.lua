--[[
The shapes of the Solar theme, in place of the cut ones of ink/ui/cyber/shapes.lua
and with the same arguments: boxes with round corners (a leaf has two opposite
ones), round marks, seeds for stripes and a fine line for ruler ticks. Built only
from KOReader's C rectangle fills, so they stay fast in any rotation.
]]

local Shapes = require("ink/ui/cyber/shapes")

local Round = {}

local floor, max, min, sqrt = math.floor, math.max, math.min, math.sqrt
local fill = Shapes.fill

-- Cyber's boxes with one cut corner, or two opposite ones, are leaves here.
local LEAF = { r = "tb", rl = "tb" }

-- Which corners are round: t(op-left), r (top-right), b (bottom-right), l (bottom-left).
local function corners(spec)
    spec = LEAF[spec] or spec or "trbl"
    return spec:find("t", 1, true) ~= nil, spec:find("r", 1, true) ~= nil,
        spec:find("b", 1, true) ~= nil, spec:find("l", 1, true) ~= nil
end

-- How far a round corner of radius r cuts into each of its rows.
local insets = {}
local function cornerInsets(r)
    local t = insets[r]
    if not t then
        t = {}
        for i = 0, r - 1 do
            local dy = r - i - 0.5
            t[i] = r - floor(sqrt(r * r - dy * dy) + 0.5)
        end
        insets[r] = t
    end
    return t
end

-- How far row i of a box h tall is cut on the left and the right.
local function rowInsets(i, h, r, ins, tl, tr, br, bl)
    local l, rt = 0, 0
    if i < r then
        if tl then l = ins[i] end
        if tr then rt = ins[i] end
    end
    local j = h - 1 - i
    if j < r then
        if bl and ins[j] > l then l = ins[j] end
        if br and ins[j] > rt then rt = ins[j] end
    end
    return l, rt
end

-- The radius as whole pixels, no more than the box has room for.
local function radius(r, w, h) return min(floor(r), floor(w / 2), floor(h / 2)) end

-- Fill a box with round corners.
function Round.chamfer(bb, x, y, w, h, r, spec, c)
    r = radius(r, w, h)
    if r <= 0 then return fill(bb, x, y, w, h, c) end
    local tl, tr, br, bl = corners(spec)
    local ins = cornerInsets(r)
    fill(bb, x, y + r, w, h - 2 * r, c)
    for i = 0, r - 1 do
        local l, rt = rowInsets(i, h, r, ins, tl, tr, br, bl)
        fill(bb, x + l, y + i, w - l - rt, 1, c)
        local k = h - 1 - i
        l, rt = rowInsets(k, h, r, ins, tl, tr, br, bl)
        fill(bb, x + l, y + k, w - l - rt, 1, c)
    end
end

-- Outline one: on each row of a corner, what the outer shape covers and the
-- shape t further in does not.
function Round.chamferFrame(bb, x, y, w, h, r, spec, t, c)
    r = radius(r, w, h)
    if r <= t then return Shapes.frame(bb, x, y, w, h, t, c) end
    local tl, tr, br, bl = corners(spec)
    local ins, ins2 = cornerInsets(r), cornerInsets(r - t)
    local h2 = h - 2 * t
    local function row(i)
        local l, rt = rowInsets(i, h, r, ins, tl, tr, br, bl)
        if i < t or i >= h - t then return fill(bb, x + l, y + i, w - l - rt, 1, c) end
        local l2, rt2 = rowInsets(i - t, h2, r - t, ins2, tl, tr, br, bl)
        fill(bb, x + l, y + i, t + l2 - l, 1, c)
        fill(bb, x + w - t - rt2, y + i, t + rt2 - rt, 1, c)
    end
    for i = 0, r - 1 do
        row(i)
        row(h - 1 - i)
    end
    fill(bb, x, y + r, t, h - 2 * r, c)
    fill(bb, x + w - t, y + r, t, h - 2 * r, c)
end

-- Paint what the round corners leave out, over whatever is in the box.
function Round.cutCorners(bb, x, y, w, h, r, spec, c)
    r = radius(r, w, h)
    if r <= 0 then return end
    local tl, tr, br, bl = corners(spec)
    local ins = cornerInsets(r)
    for i = 0, r - 1 do
        local n = ins[i]
        if tl then fill(bb, x, y + i, n, 1, c) end
        if tr then fill(bb, x + w - n, y + i, n, 1, c) end
        if bl then fill(bb, x, y + h - 1 - i, n, 1, c) end
        if br then fill(bb, x + w - n, y + h - 1 - i, n, 1, c) end
    end
end

function Round.chamferBox(bb, x, y, w, h, r, spec, t, fill_c, line_c)
    if fill_c then Round.chamfer(bb, x, y, w, h, r, spec, fill_c) end
    if line_c then Round.chamferFrame(bb, x, y, w, h, r, spec, t, line_c) end
end

-- What Cyber marks with brackets has a fine round line.
function Round.brackets(bb, x, y, w, h, len, t, c)
    Round.chamferFrame(bb, x, y, w, h, len, "tb", t, c)
end

function Round.sideBrackets(bb, x, y, w, h, _arm, t, c)
    Round.chamferFrame(bb, x, y, w, h, floor(h / 2), "trbl", t, c)
end

-- Stripes are seeds: a dot `thick` across every `period` pixels, each row
-- between the last one's.
function Round.stripes(bb, x, y, w, h, _dir, period, thick, c)
    local r = max(1, floor(thick / 2))
    local row = 0
    for yy = floor(period / 2), h - r - 1, max(2, floor(period * 0.8)) do
        for xx = floor(period / 2) + (row % 2) * floor(period / 2), w - r - 1, period do
            Round.dot(bb, x + xx, y + yy, r, c)
        end
        row = row + 1
    end
end

-- Ruler ticks are one fine line with a bud at its end.
function Round.ticks(bb, x, y, w, h, _period, t, c)
    local r = max(1, floor(h / 4))
    if w <= 4 * r then return end
    fill(bb, x, y + floor((h - t) / 2), w - 2 * r, t, c)
    Round.dot(bb, x + w - r, y + floor(h / 2), r, c)
end

function Round.dot(bb, cx, cy, r, c)
    Round.chamfer(bb, floor(cx - r), floor(cy - r), 2 * r, 2 * r, r, "trbl", c)
end

function Round.ring(bb, cx, cy, r, t, c)
    Round.chamferFrame(bb, floor(cx - r), floor(cy - r), 2 * r, 2 * r, r, "trbl", t, c)
end

function Round.strip(bb, x, y, w, h, c) Round.chamfer(bb, x, y, w, h, floor(h / 2), "trbl", c) end

return Round
