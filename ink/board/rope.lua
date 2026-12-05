--[[
The strings of a board: their curve from pin to pin, worked out from where the
two cards are each time it is needed. Nothing about the curve is stored, so a
string can never be left behind by a card that moved.
Plain Lua, in board units.
]]

local Rope = {}

local abs, floor, max, min, sqrt = math.abs, math.floor, math.max, math.min, math.sqrt

Rope.WIDTH = 4        -- a string's thickness, in card units (see Model.u)
Rope.PIN = 15         -- a pin's width
Rope.PIN_Y = 13       -- a pin's centre under its card's top edge

-- Where the string is held on a card: the middle of its top, under the edge.
function Rope.pin(item, u)
    return item.x + item.w / 2, item.y + min(Rope.PIN_Y * (u or 1), item.h / 2)
end

-- The bend of the curve from (ax, ay) to (bx, by): the third point of a quadratic
-- curve. A string hangs: the longer the lower, up to a limit. Between two pins
-- above each other there is nothing to hang, so the bend goes as the pins line up.
function Rope.bend(ax, ay, bx, by, u)
    u = u or 1
    local dx, dy = bx - ax, by - ay
    local dist = sqrt(dx * dx + dy * dy)
    if dist < 1 then return ax, ay end
    local sag = min(90 * u, 16 * u + dist * 0.2)
    sag = min(sag, dist * 0.45)
    local level = min(1, abs(dx) / (dist * 0.6))
    -- (twice the sag: a quadratic curve goes half way to its third point)
    return (ax + bx) / 2, (ay + by) / 2 + 2 * sag * level
end

-- The curve as a flat list of points, close enough together to look smooth at
-- `zoom` (1 when left out).
function Rope.points(ax, ay, bx, by, u, zoom)
    local cx, cy = Rope.bend(ax, ay, bx, by, u)
    local dx, dy = bx - ax, by - ay
    local len = (sqrt(dx * dx + dy * dy) + abs(cy - (ay + by) / 2)) * (zoom or 1)
    local n = max(6, min(48, floor(len / 14)))
    local pts = {}
    for i = 0, n do
        local t = i / n
        local s = 1 - t
        pts[#pts + 1] = s * s * ax + 2 * s * t * cx + t * t * bx
        pts[#pts + 1] = s * s * ay + 2 * s * t * cy + t * t * by
    end
    return pts
end

-- The middle of the curve, where its word goes.
function Rope.middle(ax, ay, bx, by, u)
    local cx, cy = Rope.bend(ax, ay, bx, by, u)
    return (ax + 2 * cx + bx) / 4, (ay + 2 * cy + by) / 4
end

-- The box of the curve, with room for its thickness.
function Rope.box(ax, ay, bx, by, u)
    local cx, cy = Rope.bend(ax, ay, bx, by, u)
    local pad = Rope.WIDTH * (u or 1) + 2
    local y1 = max(ay, by)
    -- (the lowest point of the curve, when it hangs below both pins)
    local d = ay - 2 * cy + by
    if d ~= 0 then
        local t = (ay - cy) / d
        if t > 0 and t < 1 then
            local s = 1 - t
            y1 = max(y1, s * s * ay + 2 * s * t * cy + t * t * by)
        end
    end
    return min(ax, bx, cx) - pad, min(ay, by) - pad, max(ax, bx, cx) + pad, y1 + pad
end

-- The short pieces of the twine's turns along a curve (flat points): pairs of
-- points, each a slanted tick across it. `step` is how far apart they are.
function Rope.turns(pts, width, step)
    local out = {}
    local next_at, run = step / 2, 0
    local h = width * 0.5
    for i = 1, #pts - 3, 2 do
        local x0, y0, x1, y1 = pts[i], pts[i + 1], pts[i + 2], pts[i + 3]
        local dx, dy = x1 - x0, y1 - y0
        local len = sqrt(dx * dx + dy * dy)
        while len > 0 and next_at <= run + len do
            local f = (next_at - run) / len
            local x, y = x0 + dx * f, y0 + dy * f
            local tx, ty = dx / len, dy / len
            -- across the string and a little along it
            local ex, ey = tx * h * 0.9 - ty * h, ty * h * 0.9 + tx * h
            out[#out + 1] = { x - ex, y - ey, x + ex, y + ey }
            next_at = next_at + step
        end
        run = run + len
    end
    return out
end

-- How far (squared) a point is from a curve given as flat points.
function Rope.dist2(pts, px, py)
    local best = math.huge
    for i = 1, #pts - 3, 2 do
        local x0, y0, x1, y1 = pts[i], pts[i + 1], pts[i + 2], pts[i + 3]
        local dx, dy = x1 - x0, y1 - y0
        local l2 = dx * dx + dy * dy
        local t = l2 > 0 and max(0, min(1, ((px - x0) * dx + (py - y0) * dy) / l2)) or 0
        local ex, ey = x0 + dx * t - px, y0 + dy * t - py
        local d = ex * ex + ey * ey
        if d < best then best = d end
    end
    return best
end

return Rope
