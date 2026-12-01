-- A highlight carried over a page turn (#60), the plain part
-- (ink/reader/hlcarry.lua): the corners, the line a stroke runs along, and the
-- stroke cut back to its line so the way into the corner takes no words.
--   luajit tests/hlcarry.lua
package.path = "./?.lua;" .. package.path
local Carry = require("ink/reader/hlcarry")
local checks, failures = 0, 0
local function ok(c, what) checks = checks + 1; if not c then failures = failures + 1; print("FAIL: " .. what) end end

local W, H = 1072, 1448
ok(Carry.corner(1000, 1400, W, H) == 1, "the bottom right corner turns forward")
ok(Carry.corner(50, 60, W, H) == -1, "the top left corner turns back")
ok(Carry.corner(500, 1400, W, H) == nil and Carry.corner(1000, 700, W, H) == nil, "elsewhere turns nothing")

-- along the last line (y 1300), then down into the corner
local pts = {}
for x = 300, 940, 40 do pts[#pts + 1] = x; pts[#pts + 1] = 1300 + (x % 3) end
for k = 1, 5 do pts[#pts + 1] = 940 + k * 20; pts[#pts + 1] = 1300 + k * 25 end
local y = Carry.lineY(pts, W, H)
ok(y and math.abs(y - 1301) <= 2, "the line is where most of the stroke runs (" .. tostring(y) .. ")")
local cut = Carry.trim(pts, 1300, 18)
local lowest = 0
for i = 2, #cut, 2 do lowest = math.max(lowest, cut[i]) end
ok(#cut >= 30 and lowest <= 1318, "cut back to the line: the way into the corner is gone")
ok(#Carry.trim({ 10, 900, 20, 1300 }, 1300, 18) == 0, "a stroke that starts off the line keeps nothing")

-- where a stroke starts and ends
local s = { 100, 120, 200, 121, 300, 122, 400, 500, 500, 900, 600, 1200 }
ok(math.abs(Carry.startY(s) - 120) <= 1, "its start's height")
ok(Carry.endY(s) >= 900, "its end's height")
ok(Carry.onLine(120, { y0 = 105, y1 = 135 }, 6) and not Carry.onLine(160, { y0 = 105, y1 = 135 }, 6),
    "on a line, give or take a little")

-- where the page turns, as forgiving as the reader's own selection
local area = { x = 0, y = 80, w = W, h = H - 80 - 40 }   -- a toolbar on top, a status bar below
local last = { y0 = 1330, y1 = 1370 }
ok(Carry.zone(1000, 1360, area, W, H, last) == 1, "the writable area's corner turns forward")
ok(Carry.zone(1010, 1420, area, W, H, nil) == 1, "the screen's own corner turns forward too")
ok(Carry.zone(700, 1400, area, W, H, last) == 1, "below the last line on the right turns forward")
ok(Carry.zone(300, 1400, area, W, H, last) == nil, "below it on the left does not")
ok(Carry.zone(700, 1350, area, W, H, last) == nil, "on the last line itself does not")
ok(Carry.zone(30, 100, area, W, H, last) == -1, "the top left turns back")
-- the line a stroke ended along, a stroke begun a line higher
local d = { 100, 1300, 200, 1300, 300, 1350, 400, 1350, 500, 1350, 600, 1351 }
ok(math.abs(Carry.tailY(d) - 1350) <= 1, "it ended along the lower line")
-- the end that left the line goes, the rest stays (an earlier line too)
local t = Carry.trimEnd({ 100, 1300, 200, 1350, 300, 1352, 400, 1420, 500, 1440 }, 1350, 30)
ok(#t == 6 and t[6] == 1352, "the way into the corner is cut, the stroke before it kept")
ok(#Carry.trimEnd({ 10, 900, 20, 950 }, 1350, 30) == 0, "a stroke nowhere near the line keeps nothing")
print(("hlcarry: %d checks, %d failures"):format(checks, failures))
os.exit(failures == 0 and 0 or 1)
