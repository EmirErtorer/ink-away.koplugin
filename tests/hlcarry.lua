-- A highlight carried over a page turn (#60), the plain part
-- (ink/reader/hlcarry.lua): the corners that turn the page, where a stroke
-- that ends a carried highlight may start, and a stroke's start and end.
--   luajit tests/hlcarry.lua
package.path = "./?.lua;" .. package.path
local Carry = require("ink/reader/hlcarry")
local checks, failures = 0, 0
local function ok(c, what) checks = checks + 1; if not c then failures = failures + 1; print("FAIL: " .. what) end end

local W, H = 1072, 1448
ok(Carry.corner(1000, 1400, W, H) == 1, "the bottom right corner turns forward")
ok(Carry.corner(50, 60, W, H) == -1, "the top left corner turns back")
ok(Carry.corner(500, 1400, W, H) == nil and Carry.corner(1000, 700, W, H) == nil, "elsewhere turns nothing")

-- the writable area's corner or the screen's, as the reader's own selection
local area = { x = 0, y = 80, w = W, h = H - 80 - 40 }   -- a toolbar on top, a status bar below
ok(Carry.zone(1000, 1360, area, W, H) == 1, "the writable area's corner turns forward")
ok(Carry.zone(1010, 1420, area, W, H) == 1, "the screen's own corner turns forward too")
ok(Carry.zone(700, 1400, area, W, H) == nil, "the bottom edge away from the corner does not")
ok(Carry.zone(30, 100, area, W, H) == -1, "the top left turns back")
ok(Carry.zone(600, 700, area, W, H) == nil, "the middle of the page does not")

-- the stroke that ends a carried highlight: begun in the new page's top part
ok(Carry.nearEdge(300, 1, area) and Carry.nearEdge(600, 1, area), "a stroke begun in the top 40% goes on")
ok(not Carry.nearEdge(900, 1, area), "one begun lower is a highlight of its own")
ok(Carry.nearEdge(1200, -1, area) and not Carry.nearEdge(500, -1, area), "back: one ended in the bottom part")
ok(not Carry.nearEdge(nil, 1, area), "no stroke, no")

-- where a stroke starts and ends
local s = { 100, 120, 200, 121, 300, 122, 400, 500, 500, 900, 600, 1200 }
ok(math.abs(Carry.startY(s) - 120) <= 1, "its start's height")
ok(Carry.endY(s) >= 900, "its end's height")
print(("hlcarry: %d checks, %d failures"):format(checks, failures))
os.exit(failures == 0 and 0 or 1)
