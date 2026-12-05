-- The reader drawn to the right of its notes (ink/reader/shift.lua): its window
-- moved, the refresh regions it asks for and the footer it repaints itself
-- moved with it, touches moved back, and everything put back after.
--   luajit tests/shift.lua
package.path = "./?.lua;./tests/mock/?.lua;" .. package.path
local UIManager = require("ui/uimanager")
local Shift = require("ink/reader/shift")

local checks, fails = 0, 0
local function ok(cond, name)
    checks = checks + 1
    if not cond then fails = fails + 1; print("FAIL: " .. name) end
end
local function same(r, x, y, w, h)
    return r and r.x == x and r.y == y and r.w == w and r.h == h
end

-- regions: where given and moved, each cut to the book's part
local area = { x = 600, y = 0, w = 500, h = 1000 }
ok(same(Shift.region({ x = 100, y = 50, w = 40, h = 20 }, 600, area), 700, 50, 40, 20),
    "a region in the reader's own place is moved onto the book")
ok(same(Shift.region({ x = 700, y = 50, w = 40, h = 20 }, 600, area), 700, 50, 40, 20),
    "a region already where the book is drawn stays (its move is off the screen)")
ok(same(Shift.region({ x = 0, y = 0, w = 1100, h = 30 }, 600, area), 600, 0, 500, 30),
    "a region across the whole screen is cut to the book")
ok(same(Shift.region({ x = 450, y = 10, w = 300, h = 10 }, 600, area), 600, 10, 500, 10),
    "a region both ways is their union on the book")
ok(Shift.region(nil, 600, area) == nil, "no region stays none (the whole screen)")
local far = Shift.region({ x = 1200, y = 0, w = 10, h = 10 }, 600, area)
ok(far ~= nil and far.x == 1800, "a region nowhere on the book is never nil")

-- touches: their positions moved back, the distance kept, the original untouched
local ev = { ges = "pan", pos = { x = 900, y = 40, w = 0, h = 0 }, start_pos = { x = 880, y = 30 },
    relative = { x = 20, y = 10 } }
local g = Shift.gesture(ev, 600)
ok(g.pos.x == 300 and g.pos.y == 40 and g.start_pos.x == 280 and g.relative.x == 20 and g.ges == "pan",
    "a touch on the book reaches the reader where it is on its page")
ok(ev.pos.x == 900 and ev.start_pos.x == 880, "the touch itself is left as it was")
ok(Shift.gesture(ev, 0) == ev, "with nothing moved the touch goes as it is")

-- the hooks: the reader's window moved, its regions and footer with it
local plain_dirty, plain_repaint = UIManager.setDirty, UIManager.widgetRepaint
local footer = {}
local ui = { view = { footer = footer } }
local other = {}
UIManager._window_stack = { { widget = ui, x = 0, y = 0 }, { widget = other, x = 0, y = 0 } }
UIManager.refreshes = {}
local painted
UIManager.widgetRepaint = function(_um, w, x, y) painted = { w = w, x = x, y = y } end
plain_repaint = UIManager.widgetRepaint
ok(Shift.set(ui, 600, area), "the reader's window is found")
ok(UIManager._window_stack[1].x == 600 and UIManager._window_stack[2].x == 0, "only the reader's window is moved")
UIManager:setDirty(ui, "ui", { x = 100, y = 50, w = 40, h = 20 })
ok(same(UIManager.last().region, 700, 50, 40, 20), "a refresh the reader asks for is where it is drawn")
UIManager:setDirty(other, "ui", { x = 100, y = 50, w = 40, h = 20 })
ok(same(UIManager.last().region, 100, 50, 40, 20), "another widget's refresh is left alone")
UIManager:setDirty(ui, function() return "ui", { x = 0, y = 0, w = 50, h = 50 } end)
local f = UIManager.last().mode
local t, r = f()
ok(t == "ui" and same(r, 600, 0, 50, 50), "a refresh worked out later is moved too")
UIManager:setDirty(ui, "full")
ok(UIManager.last().region == nil, "a refresh of the whole reader stays whole")
UIManager:widgetRepaint(footer, 0, 0)
ok(painted.w == footer and painted.x == 600, "the footer it repaints itself is drawn on the book")
UIManager:widgetRepaint(other, 0, 0)
ok(painted.x == 0, "another widget repaints where it asks")

-- put back
Shift.set(ui, 0)
ok(UIManager._window_stack[1].x == 0 and Shift.active() == nil, "the reader drawn at the left again")
ok(UIManager.setDirty == plain_dirty and UIManager.widgetRepaint == plain_repaint, "the hooks are off again")
UIManager:setDirty(ui, "ui", { x = 100, y = 50, w = 40, h = 20 })
ok(same(UIManager.last().region, 100, 50, 40, 20), "its refreshes are its own again")

-- wrapped by someone else meanwhile: ours stays in their chain, doing nothing
Shift.set(ui, 600, area)
local ours = UIManager.setDirty
UIManager.setDirty = function(um, ...) return ours(um, ...) end
Shift.set(ui, 0)
ok(UIManager.setDirty ~= plain_dirty, "a later wrapper is never taken off")
UIManager:setDirty(ui, "ui", { x = 100, y = 50, w = 40, h = 20 })
ok(same(UIManager.last().region, 100, 50, 40, 20), "and ours inside it does nothing once put back")
Shift.set(ui, 300, area)
UIManager:setDirty(ui, "ui", { x = 400, y = 0, w = 10, h = 10 })
ok(same(UIManager.last().region, 700, 0, 10, 10), "moved again, it works through the same hooks, once")
Shift.set(ui, 0)

print(string.format("shift: %d checks, %d failures", checks, fails))
os.exit(fails == 0 and 0 or 1)
