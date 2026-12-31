--[[
The shapes of the themes, built only from KOReader's C rectangle fills so
they stay fast in any rotation: plain and cut corner boxes, outlines, corner
brackets, stripes, barcodes, ruler ticks and small marks. These are Cyber's;
Solar's rounded ones and Comic's leaning ones stand in for them
(ink/ui/solar/shapes.lua, ink/ui/comic/shapes.lua). Colours come
from ink/ui/skin.lua.
]]

local Color = require("ink/ui/cyber/color")
local Skin = require("ink/ui/skin")

local Shapes = {}

local floor = math.floor

-- Fill a rectangle with a theme colour (grey or RGB).
local function fill(bb, x, y, w, h, c)
    if w <= 0 or h <= 0 then return end
    if Color.isRGB(c) then bb:paintRectRGB32(x, y, w, h, c) else bb:paintRect(x, y, w, h, c) end
end
Shapes.fill = fill

-- Outline a rectangle with lines `t` pixels thick.
function Shapes.frame(bb, x, y, w, h, t, c)
    fill(bb, x, y, w, t, c)
    fill(bb, x, y + h - t, w, t, c)
    fill(bb, x, y + t, t, h - 2 * t, c)
    fill(bb, x + w - t, y + t, t, h - 2 * t, c)
end

-- Which corners are cut: a string of t(op-left), r (top-right), b (bottom-right)
-- and l (bottom-left), e.g. "tb" for two opposite corners.
local function corners(spec)
    spec = spec or "trbl"
    return spec:find("t", 1, true) ~= nil, spec:find("r", 1, true) ~= nil,
        spec:find("b", 1, true) ~= nil, spec:find("l", 1, true) ~= nil
end

-- Fill a box with chamfered corners `cut` pixels deep.
function Shapes.chamfer(bb, x, y, w, h, cut, spec, c)
    cut = math.min(cut, floor(w / 2), floor(h / 2))
    if cut <= 0 then return fill(bb, x, y, w, h, c) end
    local tl, tr, br, bl = corners(spec)
    fill(bb, x, y + cut, w, h - 2 * cut, c)
    for i = 0, cut - 1 do
        local inset = cut - i   -- distance in from the edge on this row
        local lt = tl and inset or 0
        local rt = tr and inset or 0
        fill(bb, x + lt, y + i, w - lt - rt, 1, c)
        local lb = bl and inset or 0
        local rb = br and inset or 0
        fill(bb, x + lb, y + h - 1 - i, w - lb - rb, 1, c)
    end
end

-- Outline a box with chamfered corners, lines `t` pixels thick.
function Shapes.chamferFrame(bb, x, y, w, h, cut, spec, t, c)
    cut = math.min(cut, floor(w / 2), floor(h / 2))
    if cut <= 0 then return Shapes.frame(bb, x, y, w, h, t, c) end
    local tl, tr, br, bl = corners(spec)
    local diag = floor(t * 1.42 + 0.5)   -- a diagonal stroke looks as thick as a straight one
    -- straight edges, shortened where a corner is cut
    fill(bb, x + (tl and cut or 0), y, w - (tl and cut or 0) - (tr and cut or 0), t, c)
    fill(bb, x + (bl and cut or 0), y + h - t, w - (bl and cut or 0) - (br and cut or 0), t, c)
    fill(bb, x, y + (tl and cut or 0), t, h - (tl and cut or 0) - (bl and cut or 0), c)
    fill(bb, x + w - t, y + (tr and cut or 0), t, h - (tr and cut or 0) - (br and cut or 0), c)
    -- the diagonals, one short run per row
    for i = 0, cut - 1 do
        local inset = cut - i
        if tl then fill(bb, x + inset - 1, y + i, diag, 1, c) end
        if tr then fill(bb, x + w - inset + 1 - diag, y + i, diag, 1, c) end
        if bl then fill(bb, x + inset - 1, y + h - 1 - i, diag, 1, c) end
        if br then fill(bb, x + w - inset + 1 - diag, y + h - 1 - i, diag, 1, c) end
    end
end

-- Paint the corners a chamfer cuts away with `c`, trimming whatever is
-- already drawn in the box (an image) to the chamfered shape.
function Shapes.cutCorners(bb, x, y, w, h, cut, spec, c)
    cut = math.min(cut, floor(w / 2), floor(h / 2))
    local tl, tr, br, bl = corners(spec)
    for i = 0, cut - 1 do
        local inset = cut - i
        if tl then fill(bb, x, y + i, inset, 1, c) end
        if tr then fill(bb, x + w - inset, y + i, inset, 1, c) end
        if bl then fill(bb, x, y + h - 1 - i, inset, 1, c) end
        if br then fill(bb, x + w - inset, y + h - 1 - i, inset, 1, c) end
    end
end

-- A chamfered box filled with `fill_c` and outlined with `line_c`.
function Shapes.chamferBox(bb, x, y, w, h, cut, spec, t, fill_c, line_c)
    if fill_c then Shapes.chamfer(bb, x, y, w, h, cut, spec, fill_c) end
    if line_c then Shapes.chamferFrame(bb, x, y, w, h, cut, spec, t, line_c) end
end

-- Corner brackets at the four corners of a box, arms `len` long.
function Shapes.brackets(bb, x, y, w, h, len, t, c)
    len = math.min(len, floor(w / 2), floor(h / 2))
    fill(bb, x, y, len, t, c); fill(bb, x, y, t, len, c)
    fill(bb, x + w - len, y, len, t, c); fill(bb, x + w - t, y, t, len, c)
    fill(bb, x, y + h - t, len, t, c); fill(bb, x, y + h - len, t, len, c)
    fill(bb, x + w - len, y + h - t, len, t, c); fill(bb, x + w - t, y + h - len, t, len, c)
end

-- Square brackets on the left and right sides of a box, arms `arm` long.
function Shapes.sideBrackets(bb, x, y, w, h, arm, t, c)
    fill(bb, x, y, t, h, c); fill(bb, x + w - t, y, t, h, c)
    fill(bb, x, y, arm, t, c); fill(bb, x, y + h - t, arm, t, c)
    fill(bb, x + w - arm, y, arm, t, c); fill(bb, x + w - arm, y + h - t, arm, t, c)
end

-- Stripes across a box: "h" horizontal, "v" vertical, "d" rising diagonal,
-- "b" falling diagonal; a `thick` line every `period` pixels.
function Shapes.stripes(bb, x, y, w, h, dir, period, thick, c)
    if w <= 0 or h <= 0 then return end
    if dir == "h" then
        for yy = 0, h - 1, period do fill(bb, x, y + yy, w, math.min(thick, h - yy), c) end
    elseif dir == "v" then
        for xx = 0, w - 1, period do fill(bb, x + xx, y, math.min(thick, w - xx), h, c) end
    else
        -- diagonals: on each row the stripes shift one pixel
        local run = math.max(1, floor(thick * 1.42 + 0.5))
        for row = 0, h - 1 do
            local shift = (dir == "d" and (h - row) or row) % period
            for xx = shift - period, w - 1, period do
                local x0 = math.max(xx, 0)
                local x1 = math.min(xx + run, w)
                if x1 > x0 then fill(bb, x + x0, y + row, x1 - x0, 1, c) end
            end
        end
    end
end

-- Bar widths of the decorative barcode, repeated across its width.
local BARS = { 3, 2, 1, 3, 4, 1, 1, 3, 2, 2, 1, 4, 3, 1 }

-- A decorative barcode filling the box.
function Shapes.barcode(bb, x, y, w, h, unit, c)
    local bars = BARS
    local pos, i = 0, 1
    while pos < w do
        local bar = bars[i] * unit
        local gap = bars[(i % #bars) + 1] * unit
        fill(bb, x + pos, y, math.min(bar, w - pos), h, c)
        pos = pos + bar + gap
        i = (i + 1) % #bars + 1
    end
end

-- Ruler ticks along a line: a tick `t` wide every `period` pixels.
function Shapes.ticks(bb, x, y, w, h, period, t, c)
    for xx = 0, w - 1, period do fill(bb, x + xx, y, t, h, c) end
end

-- A small mark of radius r round (cx, cy): a dot, a handle, a light. Square here.
function Shapes.dot(bb, cx, cy, r, c)
    fill(bb, floor(cx - r), floor(cy - r), 2 * r, 2 * r, c)
end

-- Its edge, `t` thick.
function Shapes.ring(bb, cx, cy, r, t, c)
    Shapes.frame(bb, floor(cx - r), floor(cy - r), 2 * r, 2 * r, t, c)
end

-- A small strip of colour (a pen's colour, a band).
function Shapes.strip(bb, x, y, w, h, c) fill(bb, x, y, w, h, c) end

-- A straight line `t` pixels thick between two points, drawn as runs of the
-- C rectangle fill (one per row for a shallow line, one per column for a steep one).
function Shapes.line(bb, x0, y0, x1, y1, t, c)
    x0, y0, x1, y1 = floor(x0 + 0.5), floor(y0 + 0.5), floor(x1 + 0.5), floor(y1 + 0.5)
    local half = floor(t / 2)
    local dx, dy = x1 - x0, y1 - y0
    local shallow = math.abs(dx) >= math.abs(dy)
    if not shallow then x0, y0, dx, dy = y0, x0, dy, dx end   -- work along x, swap back when drawing
    if dx < 0 then x0, y0, dx, dy = x0 + dx, y0 + dy, -dx, -dy end
    local sy = dy >= 0 and 1 or -1
    local steps = math.abs(dy)
    local function from(k) return k == 0 and x0 or x0 + floor(dx * (k - 0.5) / steps + 0.5) end
    for k = 0, steps do
        local xa = from(k)
        local xb = k == steps and x0 + dx or from(k + 1)
        local ya = y0 + k * sy - half
        if shallow then fill(bb, xa, ya, xb - xa + 1, t, c) else fill(bb, ya, xa, t, xb - xa + 1, c) end
    end
end

-- Fill the polygon through the points { {x, y}, ... } (any simple shape), a row
-- at a time.
function Shapes.polygon(bb, pts, c)
    local top, bottom = math.huge, -math.huge
    for _i, p in ipairs(pts) do
        top, bottom = math.min(top, p[2]), math.max(bottom, p[2])
    end
    local n = #pts
    for y = floor(top), math.ceil(bottom) - 1 do
        local yc, xs = y + 0.5, {}
        for i = 1, n do
            local a, b = pts[i], pts[i % n + 1]
            if (a[2] <= yc and b[2] > yc) or (b[2] <= yc and a[2] > yc) then
                xs[#xs + 1] = a[1] + (yc - a[2]) / (b[2] - a[2]) * (b[1] - a[1])
            end
        end
        table.sort(xs)
        for j = 1, #xs - 1, 2 do
            local xa, xb = floor(xs[j] + 0.5), floor(xs[j + 1] + 0.5)
            if xb > xa then fill(bb, xa, y, xb - xa, 1, c) end
        end
    end
end

-- Cyber's own whichever theme is on, for a picture of it.
Shapes.sharp = { chamfer = Shapes.chamfer, chamferFrame = Shapes.chamferFrame, cutCorners = Shapes.cutCorners, ticks = Shapes.ticks }

local SHAPES = { "chamfer", "chamferFrame", "cutCorners", "chamferBox", "brackets", "sideBrackets", "stripes", "ticks", "dot", "ring" }
Skin.restyle(Shapes, "ink/ui/comic/shapes", SHAPES)
SHAPES[#SHAPES + 1] = "strip"
Skin.restyle(Shapes, "ink/ui/solar/shapes", SHAPES)

return Shapes
