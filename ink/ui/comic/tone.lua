--[[
The Comic theme's printed parts, as masks: screentone (rows of dots that may fade
out), bursts and sun rays. A mask says how much ink falls on each pixel; it is
worked out once for its size, kept, and then stamped in any colour with one of
KOReader's C blits. A byte a pixel, so they take a quarter of a colour picture.
]]

local Blitbuffer = require("ffi/blitbuffer")
local ffi = require("ffi")
local Color = require("ink/ui/cyber/color")
local Skin = require("ink/ui/skin")

local Tone = {}

local floor, ceil, max, min, sqrt = math.floor, math.ceil, math.max, math.min, math.sqrt
local S = Skin.px

local MAX_BYTES = 1024 * 1024        -- what the kept masks may take together

local masks, order, bytes = {}, {}, 0   -- key -> mask; the keys, oldest first

-- Forget every mask (Ink Away closes).
function Tone.free()
    for _k, m in pairs(masks) do m:free() end
    masks, order, bytes = {}, {}, 0
end

-- How many bytes the kept masks take.
function Tone.held() return bytes end

-- The mask called `key`, w x h, made by make(p, stride, w, h) the first time.
local function keep(key, w, h, make)
    local m = masks[key]
    if m then return m end
    m = Blitbuffer.new(w, h, Blitbuffer.TYPE_BB8)
    m:fill(Blitbuffer.COLOR_BLACK)
    make(ffi.cast("uint8_t*", m.data), tonumber(m.stride), w, h)
    masks[key] = m
    order[#order + 1] = key
    bytes = bytes + w * h
    while bytes > MAX_BYTES and #order > 1 do
        local old = table.remove(order, 1)
        local o = masks[old]
        bytes = bytes - o:getWidth() * o:getHeight()
        o:free()
        masks[old] = nil
    end
    return m
end

-- Stamp a mask (its first w x h pixels) at (x, y) in the colour of a role.
local function stamp(bb, m, x, y, role, w, h)
    local c = Skin.c(role)
    w, h = w or m:getWidth(), h or m:getHeight()
    if w <= 0 or h <= 0 then return end
    if Color.isRGB(c) then bb:colorblitFromRGB32(m, x, y, 0, 0, w, h, c) else bb:colorblitFrom(m, x, y, 0, 0, w, h, c) end
end

------------------------------------------------------------------------------
-- Screentone
------------------------------------------------------------------------------

-- Put a soft edged dot of radius r at (cx, cy) in a mask.
local function dot(p, stride, w, h, cx, cy, r)
    for y = max(0, floor(cy - r)), min(h - 1, ceil(cy + r)) do
        for x = max(0, floor(cx - r)), min(w - 1, ceil(cx + r)) do
            local dx, dy = x + 0.5 - cx, y + 0.5 - cy
            local a = r + 0.5 - sqrt(dx * dx + dy * dy)
            if a > 0 then
                local v = floor(min(1, a) * 255)
                if v > p[y * stride + x] then p[y * stride + x] = v end
            end
        end
    end
end

-- Dots `pitch` apart, every second row moved by half, as large as size(fx, fy)
-- (0 to 1 of half the pitch) says for how far across and down they are.
local function screen(pitch, size)
    return function(p, stride, w, h)
        local row, half = 0, pitch / 2
        for y = half / 2, h + half, half do
            for x = (row % 2) * half, w + half, pitch do
                local r = size(min(1, max(0, x / w)), min(1, max(0, y / h))) * half
                if r > 0.4 then dot(p, stride, w, h, x, y, r) end
            end
            row = row + 1
        end
    end
end

-- How the dots of a fade shrink: to the right, to the left, downwards, upwards,
-- or away from the bottom right corner; `band` is a lighter one for a header.
local FADES = {
    right = function(fx) return 1.05 * (1 - fx) end,
    left = function(fx) return 1.05 * fx end,
    down = function(_fx, fy) return 1.05 * (1 - fy) end,
    up = function(_fx, fy) return 1.05 * fy end,
    corner = function(fx, fy) return 1.1 * (1 - ((1 - fx) + (1 - fy))) end,
    band = function(fx) return 0.72 * fx end,
}

-- Tone that fades out across a box.
function Tone.fade(bb, x, y, w, h, role, dir, pitch)
    x, y, w, h, pitch = floor(x), floor(y), floor(w), floor(h), pitch or S(6)
    if w < 4 or h < 2 then return end
    local m = keep(table.concat({ "fade", dir, w, h, pitch }, "|"), w, h, screen(pitch, FADES[dir]))
    stamp(bb, m, x, y, role)
end

-- Even tone over a box: one band of dots, stamped down it.
function Tone.dots(bb, x, y, w, h, role, pitch, size)
    x, y, w, h, pitch, size = floor(x), floor(y), floor(w), floor(h), pitch or S(8), size or 0.45
    if w < 2 or h < 2 then return end
    local step = pitch * max(1, floor(48 / pitch))
    local m = keep(table.concat({ "dots", w, pitch, size }, "|"), w, step, function(p, stride, mw, mh)
        -- (a row more at each end, for the halves of dots that reach over the edge)
        local half, row = pitch / 2, 1
        for yy = -half / 2, mh + half, half do
            for xx = (row % 2) * half + half / 2, mw + half, pitch do dot(p, stride, mw, mh, xx, yy, size * half) end
            row = row + 1
        end
    end)
    for yy = 0, h - 1, step do stamp(bb, m, x, y + yy, role, w, min(step, h - yy)) end
end

------------------------------------------------------------------------------
-- Bursts and rays
------------------------------------------------------------------------------

-- Fill the polygon { x1, y1, x2, y2, ... } into a mask, four lines to a pixel row
-- so its edges are smooth.
local function polygon(p, stride, w, h, pts)
    local n, LINES = #pts, 4
    local cover, xs = {}, {}
    for y = 0, h - 1 do
        for x = 0, w do cover[x] = 0 end
        for k = 0, LINES - 1 do
            local yc, m = y + (k + 0.5) / LINES, 0
            for i = 1, n, 2 do
                local ax, ay = pts[i], pts[i + 1]
                local bx, by = pts[(i + 1) % n + 1], pts[(i + 2) % n + 1]
                if (ay <= yc and by > yc) or (by <= yc and ay > yc) then
                    m = m + 1
                    xs[m] = ax + (yc - ay) / (by - ay) * (bx - ax)
                end
            end
            for i = m + 1, #xs do xs[i] = nil end
            table.sort(xs)
            for j = 1, m - 1, 2 do
                local a, b = max(0, xs[j]), min(w, xs[j + 1])
                for x = floor(a), min(w - 1, floor(b)) do
                    cover[x] = cover[x] + max(0, min(b, x + 1) - max(a, x))
                end
            end
        end
        local row = p + y * stride
        for x = 0, w - 1 do
            if cover[x] > 0 then row[x] = max(row[x], min(255, floor(cover[x] / LINES * 255 + 0.5))) end
        end
    end
end

-- The corners of a burst with n spikes in a w x h box, `inset` px inside its edge.
local function spikes(w, h, n, inset)
    local pts, cx, cy = {}, w / 2, h / 2
    for i = 0, 2 * n - 1 do
        local a = math.pi * i / n - math.pi / 2 + 0.12
        -- (the spikes are of three lengths, so it looks drawn by hand)
        local far = i % 2 == 0 and 1 - 0.07 * (i / 2 % 3) or 0.7
        local rx, ry = w / 2 * far - inset, h / 2 * far - inset
        pts[#pts + 1] = cx + math.cos(a) * max(1, rx)
        pts[#pts + 1] = cy + math.sin(a) * max(1, ry)
    end
    return pts
end

-- A burst in a box: filled with `fill` inside a `line` t px thick.
function Tone.burst(bb, x, y, w, h, fill, line, n, t)
    x, y, w, h, n, t = floor(x), floor(y), floor(w), floor(h), n or 12, t or S(2)
    if w < 6 or h < 6 then return end
    local function layer(inset)
        return keep(table.concat({ "burst", w, h, n, inset }, "|"), w, h, function(p, stride, mw, mh)
            polygon(p, stride, mw, mh, spikes(mw, mh, n, inset))
        end)
    end
    stamp(bb, layer(0), x, y, line)
    stamp(bb, layer(t * 1.4), x, y, fill)
end

-- Rays from the middle of a box to its edges.
function Tone.rays(bb, x, y, w, h, role, n)
    x, y, w, h, n = floor(x), floor(y), floor(w), floor(h), n or 12
    if w < 8 or h < 8 then return end
    stamp(bb, keep(table.concat({ "rays", w, h, n }, "|"), w, h, function(p, stride, mw, mh)
        local cx, cy, far = mw / 2, mh / 2, mw + mh
        for i = 0, n - 1 do
            local a, b = 2 * math.pi * i / n + 0.1, 2 * math.pi * (i + 0.5) / n + 0.1
            polygon(p, stride, mw, mh, { cx, cy, cx + math.cos(a) * far, cy + math.sin(a) * far,
                cx + math.cos(b) * far, cy + math.sin(b) * far })
        end
    end), x, y, role)
end

return Tone
