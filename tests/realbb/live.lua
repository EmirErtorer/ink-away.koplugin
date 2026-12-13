-- Live on a computer (#123) on KOReader's REAL blitter: which squares of the
-- page changed, the blocks they go out in (unpacked again here as the
-- computer's page does), and the reader side: what a computer gets first, after
-- a stroke, after a page made larger (#124) and after the screen turns
-- (landscape and back), in grey and in colour. Prints how long each takes.
-- Run (the test runner does this):  cd <emulator>/koreader && ./luajit <repo>/tests/realbb/live.lua <repo>
local REPO = arg[1] or "."
require("ffi/loadlib")
local ffi = require("ffi")
local BB = require("ffi/blitbuffer")
package.path = REPO .. "/?.lua;" .. REPO .. "/tests/mock/?.lua;" .. package.path
_G.G_reader_settings = { data = require("testenv").settings(),
    readSetting = function(self, k) return self.data[k] end,
    saveSetting = function(self, k, v) self.data[k] = v end,
    isTrue = function(self, k) return self.data[k] == true end, nilOrTrue = function() return true end }
local Device = require("device")
local UIManager = require("ui/uimanager")
local Tiles = require("ink/live/tiles")
local zlib = require("ffi/zlib")

local checks, failures = 0, 0
local function ok(c, what) checks = checks + 1; if not c then failures = failures + 1; print("FAIL: " .. what) end end
local function ms(t) return string.format("%.1f ms", t * 1000) end

local function u32(s, at) local a, b, c, d = s:byte(at, at + 3); return a + b * 256 + c * 65536 + d * 16777216 end

-- The blocks of a message, as the computer's page reads them.
local function parse(msg)
    local out, o = {}, 1
    while o + 8 <= #msg + 1 do
        local tag = msg:sub(o, o + 3)
        if tag == "IALI" then
            local n = u32(msg, o + 8)
            out[#out + 1] = { kind = "I", seq = u32(msg, o + 4), json = msg:sub(o + 12, o + 11 + n) }
            o = o + 12 + n
        elseif tag == "IALB" then
            local b = { kind = "B", fid = u32(msg, o + 4), seq = u32(msg, o + 8), w = u32(msg, o + 12), h = u32(msg, o + 16),
                bpp = msg:byte(o + 20), full = msg:byte(o + 21) == 1, rects = {} }
            local nt, zl, rl = u32(msg, o + 28), u32(msg, o + 32), u32(msg, o + 36)
            o = o + 40
            for _i = 1, nt do
                b.rects[#b.rects + 1] = { u32(msg, o), u32(msg, o + 4), u32(msg, o + 8), u32(msg, o + 12) }
                o = o + 16
            end
            b.raw = zlib.zlib_uncompress(msg:sub(o, o + zl - 1), rl)
            o = o + zl
            out[#out + 1] = b
        else
            break
        end
    end
    return out
end

-- Paint the blocks onto `page` (a table of rows of bytes, as the computer's
-- canvas): returns the page.
local function apply(page, blocks)
    for _i, b in ipairs(blocks) do
        if b.kind == "B" then
            if b.full or not page.w or page.w ~= b.w or page.h ~= b.h then
                page.w, page.h, page.bpp, page.px = b.w, b.h, b.bpp, {}
            end
            local at = 1
            for _j, r in ipairs(b.rects) do
                local x, y, w, h = r[1], r[2], r[3], r[4]
                for yy = 0, h - 1 do
                    for xx = 0, w - 1 do
                        page.px[(y + yy) * b.w + x + xx] = b.raw:sub(at, at + b.bpp - 1)
                        at = at + b.bpp
                    end
                end
            end
        end
    end
    return page
end

-- The same pixel of `bb` as the computer would have it.
local function want(bb, x, y, bpp)
    local c = bb:getPixel(x, y):getColorRGB32()
    if bpp == 1 then return string.char(c.r) end
    return string.char(c.r, c.g, c.b, 255)
end

-- ---- the squares ---------------------------------------------------------------
for _i, typ in ipairs({ BB.TYPE_BB8, BB.TYPE_BBRGB32 }) do
    local tag = typ == BB.TYPE_BB8 and "grey" or "colour"
    local W, H = 1236, 1648
    local bb = BB.new(W, H, typ)
    bb:fill(BB.COLOR_WHITE)
    local t = Tiles.new(bb)
    local bpp = Tiles.format(bb)
    ok(bpp == (typ == BB.TYPE_BB8 and 1 or 4), tag .. ": its pixels go out " .. bpp .. " bytes each")
    local t0 = os.clock()
    local first = t:scan(bb)
    local t_scan = os.clock() - t0
    ok(#first == t.cols * t.rows, tag .. ": the first look finds every square (" .. #first .. ")")
    ok(#t:scan(bb) == 0, tag .. ": nothing changed, nothing found")
    -- a stroke: a line across a few squares
    bb:paintRect(300, 500, 200, 6, BB.COLOR_BLACK)
    t0 = os.clock()
    local list = t:scan(bb)
    local t_diff = os.clock() - t0
    ok(#list >= 4 and #list <= 6, tag .. ": a stroke changes only the squares under it (" .. #list .. ")")
    t0 = os.clock()
    local msg = t:encode(bb, list, { fid = 1, seq = 2, t_ms = 0 })
    local t_enc = os.clock() - t0
    local blocks = parse(msg)
    ok(#blocks == 1 and blocks[1].fid == 1 and blocks[1].seq == 2 and blocks[1].w == W and blocks[1].h == H,
        tag .. ": one block, with its page and size")
    local page = apply({}, blocks)
    local same = true
    for _j, r in ipairs(blocks[1].rects) do
        for y = r[2], r[2] + r[4] - 1, 7 do
            for x = r[1], r[1] + r[3] - 1, 7 do
                if page.px[y * W + x] ~= want(bb, x, y, bpp) then same = false end
            end
        end
    end
    ok(same, tag .. ": the computer gets the same pixels")
    print(("  %s %dx%d: first look %s, after a stroke %s (%d squares), packed in %s to %d bytes"):format(
        tag, W, H, ms(t_scan), ms(t_diff), #list, ms(t_enc), #msg))
    -- the whole page, as a computer arriving gets it
    t0 = os.clock()
    local full = t:encode(bb, t:all(bb), { fid = 1, seq = 3, full = true })
    local t_full = os.clock() - t0
    local fb = parse(full)
    ok(fb[1].full and #fb >= 1, tag .. ": the whole page, its first block marked so")
    local fp = apply({}, fb)
    local fsame = true
    for y = 0, H - 1, 37 do
        for x = 0, W - 1, 41 do
            if fp.px[y * W + x] ~= want(bb, x, y, bpp) then fsame = false end
        end
    end
    ok(fsame and fp.px[503 * W + 400] == want(bb, 400, 503, bpp), tag .. ": the whole page arrives as it is")
    print(("  %s whole page: %s, %d bytes in %d blocks"):format(tag, ms(t_full), #full, #fb))
    -- six screens' worth (#124): no copy of the page is kept
    local big = BB.new(W * 2, H * 3, typ)
    big:fill(BB.COLOR_WHITE)
    ok(not t:fits(big), tag .. ": a larger page is another size")
    local tb = Tiles.new(big)
    t0 = os.clock()
    tb:scan(big)
    local t_big = os.clock() - t0
    local n = 0
    for _k in pairs(tb.crc) do n = n + 1 end
    ok(n == tb.cols * tb.rows, tag .. ": a page six screens big is followed square by square")
    print(("  %s %dx%d: first look %s, %d squares kept as numbers"):format(tag, W * 2, H * 3, ms(t_big), n))
    -- a part of the page only (a stroke being drawn)
    big:paintRect(2000, 4000, 50, 50, BB.COLOR_BLACK)
    t0 = os.clock()
    local part = tb:scan(big, 1950, 3950, 2100, 4100)
    print(("  %s: around the pen only, %s"):format(tag, ms(os.clock() - t0)))
    ok(#part >= 1 and #part <= 4, tag .. ": around the pen, the squares changed there (" .. #part .. ")")
    big:free()
    bb:free()
end

-- ---- the reader side ----------------------------------------------------------
-- A view without a server: what liveRoute would answer.
for _i, colour in ipairs({ false, true }) do
    local tag = colour and "colour" or "grey"
    local W, H = 1264, 1680
    Device.screen.bb = BB.new(W, H, colour and BB.TYPE_BBRGB32 or BB.TYPE_BB8)
    Device.screen:setSize(W, H)
    Device.hasColorScreen = function() return colour end
    UIManager.reset()
    local view = dofile(REPO .. "/ink/view.lua"):new{}
    UIManager:show(view)
    view:startNotebook({ style = "lines", size = 40 })
    local clock = 0
    view._live = { fid = 0, seq = 0, log = {}, log_bytes = 0, waiters = {}, viewers = {}, t0 = 0, scanned_at = 0,
        socket = { gettime = function() return clock end } }
    local function page0()
        local p = apply({}, parse(view:liveSince(0, 0)))
        return p
    end
    ok(view:liveScan() == true and view._live.fid == 1, tag .. ": the first look starts page 1")
    local live = view._live
    local p = page0()
    ok(p.w == view.canvas_bb:getWidth() and p.h == view.canvas_bb:getHeight(),
        tag .. ": a computer arriving gets the whole page at its size (" .. tostring(p.w) .. "x" .. tostring(p.h) .. ")")
    local blocks = parse(view:liveSince(0, 0))
    ok(blocks[1].kind == "I" and blocks[1].json:find('"pages":1', 1, true), tag .. ": with the document's name and page")
    -- a stroke: only it goes out
    local seq0 = live.seq
    view.canvas:startStroke("ink", 8, 255, { 0, 0, 0 })
    for x = 200, 700, 20 do view.canvas:addPoint(x, 410) end
    view.canvas:finishStroke()
    view:composeCanvas()
    clock = clock + 1
    ok(view:liveScan() == true, tag .. ": a stroke is found")
    local diff = view:liveSince(live.fid, seq0)
    local full = view:liveSince(0, 0)
    ok(#diff > 0 and #diff * 5 < #full, ("%s: after a stroke only it goes (%d bytes, the whole page %d)"):format(tag, #diff, #full))
    local q = apply(p, parse(diff))
    ok(q.px[410 * q.w + 450] == want(view.canvas_bb, 450, 410, q.bpp), tag .. ": and the computer's page has it")
    ok(view:liveSince(live.fid, live.seq) == nil, tag .. ": a computer that has it all waits")
    -- a page made larger (#124): another size, the computer starts again from it
    local fid = live.fid
    view:nbSetPageTimes(2, 1.5)
    view:liveScan()
    local cw, ch = view.canvas_bb:getWidth(), view.canvas_bb:getHeight()
    ok(live.fid == fid + 1, tag .. ": a page made larger starts the computer's page again")
    local r = parse(view:liveSince(fid, live.seq - 1))
    local rb
    for _j, b in ipairs(r) do if b.kind == "B" then rb = rb or b end end
    ok(rb and rb.full and rb.w == cw and rb.h == ch and cw > W,
        ("%s: the whole larger page, at its size (%dx%d)"):format(tag, rb and rb.w or 0, rb and rb.h or 0))
    -- back to the screen's size
    view:nbSetPageTimes(1, 1)
    view:liveScan()
    ok(live.fid == fid + 2 and view.canvas_bb:getWidth() == W, tag .. ": and back to its own size")
    -- the screen turned: landscape, then portrait again
    if view:orientationSupported() then
        view:setOrientation("landscape")
        view:liveScan()
        local lb
        for _j, b in ipairs(parse(view:liveSince(0, 0))) do if b.kind == "B" then lb = lb or b end end
        ok(lb and lb.w > lb.h, ("%s: landscape goes out landscape (%dx%d)"):format(tag, lb and lb.w or 0, lb and lb.h or 0))
        local _bpp, plain = Tiles.format(view.canvas_bb)
        ok(plain, tag .. ": landscape is read as it is, no pixel turned one at a time")
        view:setOrientation("portrait")
        view:liveScan()
        local pb
        for _j, b in ipairs(parse(view:liveSince(0, 0))) do if b.kind == "B" then pb = pb or b end end
        ok(pb and pb.h > pb.w, ("%s: portrait again (%dx%d)"):format(tag, pb and pb.w or 0, pb and pb.h or 0))
    end
    -- a stroke being drawn, with "Show strokes as you draw": only around the pen
    view:setTool("pen")
    view.pen_width = 6
    view.canvas:startStroke("ink", 6, 255, { 0, 0, 0 })
    for x = 300, 600, 30 do view.canvas:addPoint(x, 900) end
    local x0, y0, x1, y1 = view:liveStrokeRect()
    ok(x0 and x0 <= 300 and x1 >= 600 and y0 <= 900 and y1 >= 900 and (x1 - x0) < 450,
        tag .. ": while drawing, only around the pen is looked at")
    ok(view:liveStrokeRect() == false, tag .. ": and nothing more until the pen moves")
    view.canvas:addPoint(640, 920)
    local a = view:liveStrokeRect()
    ok(a and a >= 560, tag .. ": then only its new part")
    view.canvas:cancelStroke()
    view._live = nil
    view:onCloseWidget()
end

print(("realbb live: %d checks, %d failures"):format(checks, failures))
os.exit(failures == 0 and 0 or 1)
