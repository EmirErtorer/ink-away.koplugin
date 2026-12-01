--[[
A highlight carried over a page turn (#60), the part that is plain Lua: where
the corners that turn the page are, which line of text a highlighter stroke
runs along, and the stroke cut back to that line.

The smart highlighter snaps to every word its path crosses, and a highlight
over two pages takes all the text between its two ends, so a turn must never
make it take text that was not meant (see Book:carryAtCorner). Only a stroke
along the page's last line that then goes into the bottom right corner (back:
along its first line into the top left) carries on, and only from the words
of that line: the stretch of the path that left the line for the corner is cut
off first. The highlight then ends with the next highlighter stroke if that
starts on the new page's first line (back: its last); else the first page's
words are the highlight on their own, and the new stroke is a highlight of its
own.

Corners and lines are those of the part of the screen that can be written on
(see ReaderInkView:writableArea): a toolbar covers the page's edge and the
status bar its foot, and a line under either can't be reached. It is still
part of the text a highlight over two pages takes, as the text between.
]]

local Carry = {}

-- How long a highlight carried over waits for the stroke that ends it (a
-- turn of the page by hand, closing, or a stroke anywhere else ends it sooner).
Carry.WAIT_S = 20

-- The corner a point at (x, y) is in of a W x H area at (x0, y0) (the screen,
-- or the part of it a toolbar leaves): 1 (the bottom right, the next page), -1
-- (the top left, the page before) or nil.
function Carry.corner(x, y, W, H, x0, y0)
    x, y = x - (x0 or 0), y - (y0 or 0)
    if x > W * 7 / 8 and y > H * 7 / 8 then return 1 end
    if x < W / 8 and y < H / 8 and x >= 0 and y >= 0 then return -1 end
    return nil
end

-- Where a stroke turns the page (1: forward, -1: back, or nil), as forgiving as
-- the reader's own selection (which turns at the screen's corners): the corner
-- of the area that can be written on `a`, the screen's own corner (W x H), or,
-- forward, below the page's last line `last` ({ y0, y1 }, may be nil) on the
-- right half of the area, where a stroke going on past the page's end heads.
function Carry.zone(x, y, a, W, H, last)
    local d = Carry.corner(x, y, a.w, a.h, a.x, a.y) or Carry.corner(x, y, W, H)
    if d then return d end
    if last and x > a.x + a.w / 2 and y > last.y1 + (last.y1 - last.y0) * 0.5 then return 1 end
    return nil
end

-- The middle of a flat point list's heights {x1,y1,...} over points `i0`..`i1`
-- (all by default), or nil.
local function median(pts, i0, i1)
    local ys = {}
    i0, i1 = i0 or 1, i1 or math.floor(#pts / 2)
    for i = i0, i1 do ys[#ys + 1] = pts[2 * i] end
    if #ys == 0 then return nil end
    table.sort(ys)
    return ys[math.floor((#ys + 1) / 2)]
end

-- The height of the line a stroke runs along: the middle of its points'
-- heights outside the corners (where it went to turn the page).
function Carry.lineY(pts, W, H, x0, y0)
    local keep = {}
    for i = 1, #pts - 1, 2 do
        if not Carry.corner(pts[i], pts[i + 1], W, H, x0, y0) then
            keep[#keep + 1], keep[#keep + 2] = pts[i], pts[i + 1]
        end
    end
    return median(keep)
end

-- The height of the line a stroke ended along: the middle of its last half's
-- heights (a stroke may begin on an earlier line and come down to it).
function Carry.tailY(pts)
    local n = math.floor(#pts / 2)
    if n == 0 then return nil end
    return median(pts, math.max(1, math.floor(n / 2) + 1), n)
end

-- The stroke without its end that left height `y` by more than `band` (the
-- way into the corner), so that end snaps to nothing. A new flat list.
function Carry.trimEnd(pts, y, band)
    local n = #pts
    while n >= 2 and math.abs(pts[n] - y) > band do n = n - 2 end
    local out = {}
    for i = 1, n do out[i] = pts[i] end
    return out
end

-- The height of where a stroke starts (its first third), to tell which line it
-- begins on.
function Carry.startY(pts)
    local n = math.floor(#pts / 2)
    return median(pts, 1, math.max(1, math.ceil(n / 3)))
end

-- The height of where a stroke ends (its last third).
function Carry.endY(pts)
    local n = math.floor(#pts / 2)
    return median(pts, math.max(1, n - math.ceil(n / 3) + 1), n)
end

-- The stroke cut back to its line: its points up to the first that strays
-- further than `band` from height `y` (and every one after it), so the way
-- into the corner snaps to nothing. A new flat list.
function Carry.trim(pts, y, band)
    local out = {}
    for i = 1, #pts - 1, 2 do
        if math.abs(pts[i + 1] - y) > band then break end
        out[#out + 1], out[#out + 2] = pts[i], pts[i + 1]
    end
    return out
end

-- Is height `y` on the line from y0 to y1, give or take `slack`?
function Carry.onLine(y, line, slack)
    return y ~= nil and line ~= nil and y >= line.y0 - slack and y <= line.y1 + slack
end

return Carry
