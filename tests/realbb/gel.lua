-- The Gel pen on KOReader's REAL blitter: anti-aliased edges for fine writing
-- (ink/wash.lua, tip "smooth"), drawn live as a solid pen.
-- Run (the test runner does this):  cd <emulator>/koreader && ./luajit <repo>/tests/realbb/gel.lua <repo>
local REPO = arg[1] or "."
require("ffi/loadlib")
local BB = require("ffi/blitbuffer")
package.path = REPO .. "/?.lua;" .. REPO .. "/tests/mock/?.lua;" .. package.path
_G.G_reader_settings = { data = require("testenv").settings(),
    readSetting = function(self, k) return self.data[k] end,
    saveSetting = function(self, k, v) self.data[k] = v end,
    isTrue = function(self, k) return self.data[k] == true end, nilOrTrue = function() return true end }
-- (the page is scaled when it is shown whole, #64: mupdf's own scaler, as
-- KOReader's RenderImage uses, not the mock's blank buffer)
do
    local Mupdf = require("ffi/mupdf")
    package.loaded["ui/renderimage"] = setmetatable({
        scaleBlitBuffer = function(_, bb, w, h)
            if not w or not h or (bb:getWidth() == w and bb:getHeight() == h) then return bb end
            return Mupdf.scaleBlitBuffer(bb, w, h)
        end,
    }, { __index = require("ui/renderimage") })
end
local Device = require("device")
local UIManager = require("ui/uimanager")

local checks, failures = 0, 0
local function ok(c, what) checks = checks + 1; if not c then failures = failures + 1; print("FAIL: " .. what) end end

local function world(colour)
    local W, H = 1072, 1448
    Device.screen.bb = BB.new(W, H, colour and BB.TYPE_BBRGB32 or BB.TYPE_BB8)
    Device.screen:setSize(W, H)
    Device.hasColorScreen = function() return colour end
    Device.input.wacom_protocol = false
    UIManager.reset()
    local view = dofile(REPO .. "/ink/view.lua"):new{}
    UIManager:show(view)
    view._instant_colour = false          -- an e-ink panel (the tests run off one)
    local clock = 0
    view.nowMs = function() return clock end
    local rs = {}
    local orig = UIManager.setDirty
    UIManager.setDirty = function(self, w, mode, region)
        rs[#rs + 1] = { mode = tostring(mode), region = region, t = clock }
        return orig(self, w, mode, region)
    end
    return view, rs, function(ms) clock = clock + ms end, function() view:onCloseWidget(); UIManager.setDirty = orig end
end

-- the greys (neither black nor white) in a rect of a buffer
local function greys(bb, x0, y0, x1, y1)
    local n = 0
    for y = y0, y1, 2 do
        for x = x0, x1, 2 do
            local r = bb:getPixel(x, y):getColorRGB32().r
            if r > 8 and r < 247 then n = n + 1 end
        end
    end
    return n
end
local function blacks(bb, x0, y0, x1, y1)
    local n = 0
    for y = y0, y1 do
        for x = x0, x1 do if bb:getPixel(x, y):getColorRGB32().r <= 8 then n = n + 1 end end
    end
    return n
end

-- drag along a slanted line, 5 px a sample, 8 ms apart; returns the samples
local function drag(view, tick, x0, y0, x1, y1)
    view:onIaTouch(nil, { pos = { x = x0, y = y0 } })
    local n, steps = 1, math.floor((x1 - x0) / 5)
    for i = 1, steps do
        tick(8)
        view:onIaPan(nil, { pos = { x = x0 + (x1 - x0) * i / steps, y = y0 + (y1 - y0) * i / steps } })
        n = n + 1
    end
    return n
end
local function count(rs, mode)
    local n = 0
    for _k, r in ipairs(rs) do if r.mode == mode then n = n + 1 end end
    return n
end

-- Reddit (Ramo_Rami): fine writing (0.1 mm pens on scanned PDFs) shows a
-- staircase. The Gel pen has anti-aliased edges: drawn live as a solid pen (black
-- and white pixels, the fast waveform on e-ink), drawn again at the lift with
-- partial pixels along its edges, as its saved stroke draws everywhere else.
for _i, colour in ipairs({ false, true }) do
    local tag = colour and "colour" or "grey"
    local view, rs, tick, done = world(colour)
    local v = view.view
    view:choosePenType("gel"); view:setTool("pen")
    view.pen_width, view.pen_alpha, view.pen_color = 3, 255, { 0, 0, 0 }
    -- (a slanted line: a level one has no staircase to smooth)
    local x0, y0, x1, y1 = 300, v.area_y + 400, 700, v.area_y + 520
    local ax0, ay0, ax1, ay1 = x0 - v.area_x, y0 - v.area_y - 6, x1 - v.area_x, y1 - v.area_y + 6
    for k = #rs, 1, -1 do rs[k] = nil end
    drag(view, tick, x0, y0, x1, y1)
    ok(view._live_mode == "fast", tag .. ": a black Gel pen draws live with the fast waveform")
    local live_g = greys(view.area_bb, ax0, ay0, ax1, ay1)
    local live_b = blacks(view.area_bb, ax0, ay0, ax1, ay1)
    ok(live_g == 0 and live_b > 300, ("%s: while drawing, only black and white (%d greys, %d black)"):format(tag, live_g, live_b))
    view:onIaPanRelease(nil, { pos = { x = x1, y = y1 } }); view:flushPending()
    tick(1000); UIManager.fireScheduled()
    local g = greys(view.area_bb, ax0, ay0, ax1, ay1)
    local b = blacks(view.area_bb, ax0, ay0, ax1, ay1)
    ok(g > 60, ("%s: after the lift the edges are smooth, partial pixels along them (%d)"):format(tag, g))
    ok(b > live_b * 0.4, ("%s: and its middle stays black (%d)"):format(tag, b))
    local op = view.canvas.ops[#view.canvas.ops]
    ok(op and op.kind == "ink" and op.style == "gel", tag .. ": saved as a Gel pen stroke")
    -- the page drawn again from what is saved is the same (undo and redo)
    local before = greys(view.area_bb, ax0, ay0, ax1, ay1)
    view:undo(); view:redo()
    local again = greys(view.area_bb, ax0, ay0, ax1, ay1)
    ok(math.abs(again - before) <= 2, ("%s: drawn again from the saved stroke, the same (%d / %d)"):format(tag, again, before))
    -- the lift showed the smoothed stroke with a grey-capable refresh (or the
    -- settle that follows on a colour panel)
    local shown = count(rs, "ui") + count(rs, "partial")
    ok(shown >= 1, ("%s: the smoothed stroke is shown (%d)"):format(tag, shown))
    done()
end

-- the mask: full inside, a share at the edge, nothing past it; a hairline still
-- has a full middle
do
    local Wash = require("ink/wash")
    local st = Wash.STYLES.gel
    local m = Wash.newMask(40, 20, 0, 0)
    Wash.stamp(m, st, { 5, 10, 35, 10 }, nil, 3, 255)
    local function at(x, y) return m.buf[y * m.w + x] end
    ok(at(20, 10) == 255 and at(20, 12) == 255, "mask: full inside the line")
    ok(at(20, 13) > 0 and at(20, 13) < 255, "mask: a share at its edge (" .. at(20, 13) .. ")")
    ok(at(20, 14) == 0, "mask: nothing past it")
    local h = Wash.newMask(40, 20, 0, 0)
    Wash.stamp(h, st, { 5, 10.3, 35, 10.3 }, nil, 0.5, 255)
    -- (a one pixel line off the pixel grid is shared between two rows, as much
    -- ink in all as a line on it)
    local col = 0
    for y = 0, 19 do col = col + h.buf[y * h.w + 20] end
    ok(math.abs(col - 255) <= 20 and h.buf[10 * h.w + 20] >= 128,
        "mask: a hairline off the grid is shared between two rows (" .. col .. " in all)")
end

print(string.format("realbb gel: %d checks, %d failures", checks, failures))
os.exit(failures == 0 and 0 or 1)
