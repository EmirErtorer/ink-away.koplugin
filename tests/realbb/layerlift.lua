-- #97: a stroke lifted on a layer under others, on KOReader's REAL blitter, grey
-- (BB8) and colour (RGB32). The page used to be drawn again from its ops over
-- the stroke's whole box at every lift, replaying all the hatching under it.
-- Now it is drawn again only where ink of the layers above that blends with
-- what is under it (a see-through pen, a picture's soft edge) meets the stroke;
-- elsewhere the opaque pixels laid back while it was drawn already put the
-- layers above on top (a faded layer and see-through solid ink are drawn as
-- colours blended over white, so they are opaque there too).
-- Checked byte for byte, for each pen, over dense hatching:
--   * away from the layers above, a stroke on a lower layer ends exactly as the
--     same stroke ends in a drawing without layers (live ink is kept at the lift
--     there too: a few edge pixels of it differ from the saved stroke until the
--     page is next drawn again, as they always have);
--   * across ink above, wherever the page is drawn again it equals a fresh
--     compose, and anything else that differs from one is the stroke's own
--     edge pixels, within its box;
--   * a layer above with see-through ink only, which the old cover left out
--     altogether, shows over the stroke after it.
-- Run (the test runner does this):  cd <emulator>/koreader && ./luajit <repo>/tests/realbb/layerlift.lua <repo>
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
local Canvas = require("ink/canvas")
local Layers = require("ink/layers")
pcall(ffi.cdef, "int memcmp(const void *a, const void *b, size_t n);")

local checks, failures = 0, 0
local function ok(c, what) checks = checks + 1; if not c then failures = failures + 1; print("FAIL: " .. what) end end
local VERBOSE = os.getenv("LAYERLIFT_VERBOSE")

-- the pixels of `a` that differ from `b` (both canvas-sized), as a list of
-- {x, y}; whole rows compared first, so equal pages cost little
local function diffPixels(a, b, W, H)
    local bpp = (a:getType() == BB.TYPE_BB8) and 1 or 4
    local pa, pb = ffi.cast("uint8_t*", a.data), ffi.cast("uint8_t*", b.data)
    local sa, sb = tonumber(a.stride), tonumber(b.stride)
    local out = {}
    for y = 0, H - 1 do
        local ra, rb = pa + y * sa, pb + y * sb
        if ffi.C.memcmp(ra, rb, W * bpp) ~= 0 then
            for x = 0, W - 1 do
                if ffi.C.memcmp(ra + x * bpp, rb + x * bpp, bpp) ~= 0 then out[#out + 1] = { x, y } end
            end
        end
    end
    return out
end
-- ... the master against a fresh compose of the drawn ops
local function vsCompose(view)
    local W, H = view.view.canvas_w, view.view.canvas_h
    local a = view.canvas_bb
    local fresh = BB.new(W, H, a:getType())
    view.canvas_bb = fresh
    view:composeCanvas()
    view.canvas_bb = a
    local d = diffPixels(a, fresh, W, H)
    fresh:free()
    return d
end
local function inBox(p, b) return p[1] >= b[1] and p[1] < b[3] and p[2] >= b[2] and p[2] < b[4] end

local function outline(pts, style, width, color, layer, alpha)
    return { kind = "ink", style = style, width = width, alpha = alpha or 255, color = color, pts = pts, layer = layer,
        pr = (style == "pencil") and (function() local p = {}; for i = 1, #pts / 2 do p[i] = 120 + (i * 37) % 120 end; return p end)() or nil }
end
local function hline(x0, x1, y, n)
    local p = {}
    for k = 0, n do p[#p + 1] = x0 + (x1 - x0) * k / n; p[#p + 1] = y + math.sin(k) * 2 end
    return p
end
local function vline(x, y0, y1, n)
    local p = {}
    for k = 0, n do p[#p + 1] = x + math.sin(k) * 2; p[#p + 1] = y0 + (y1 - y0) * k / n end
    return p
end
-- dense hatching on layer 1 over the left of the page
local function hatching(n)
    local ops = {}
    for k = 1, n do
        local x, y = 80 + (k * 13) % 520, 200 + (k * 29) % 1000
        local pts, pr = {}, {}
        for i = 0, 5 do pts[#pts + 1] = x + i * 4; pts[#pts + 1] = y - i * 3.5; pr[#pr + 1] = 90 + (i * 31 + k) % 140 end
        ops[#ops + 1] = { kind = "ink", style = (k % 2 == 0) and "pencil" or "solid", width = (k % 2 == 0) and 6 or 3,
            alpha = 255, color = { 0, 0, 0 }, seed = k, pts = pts, pr = (k % 2 == 0) and pr or nil }
    end
    return ops
end

local PENS = { { "solid", 4, { 0, 0, 0 } }, { "pencil", 6, { 0, 0, 0 } }, { "fountain", 10, { 0, 0, 160 } },
    { "highlighter", 30, { 0, 200, 255 } }, { "solid", 20, { 0, 150, 0 }, 120 } }

for _i, typ in ipairs({ BB.TYPE_BBRGB32, BB.TYPE_BB8 }) do
    local name = typ == BB.TYPE_BB8 and "grey" or "colour"
    local W, H = 1072, 1448
    local function world()
        Device.screen.bb = BB.new(W, H, typ)
        Device.screen:setSize(W, H)
        Device.hasColorScreen = function() return typ == BB.TYPE_BBRGB32 end
        Device.input.wacom_protocol = false
        UIManager.reset()
        local view = dofile(REPO .. "/ink/view.lua"):new{}
        UIManager:show(view)
        local clock = 0
        view.nowMs = function() return clock end
        view.hold_straighten = false
        view.palm_reject = false
        local v = view.view
        local function scr(cx, cy) return v.area_x + (cx - v.pan_x) * v.zoom, v.area_y + (cy - v.pan_y) * v.zoom end
        local function draw(pen, x0, y0, x1, y1)
            view:setTool("pen")
            view.pen_style, view.pen_width, view.pen_color, view.pen_alpha = pen[1], pen[2], pen[3], pen[4] or 255
            math.randomseed(97)
            local x, y = scr(x0, y0)
            view:onIaTouch(nil, { pos = { x = x, y = y } })
            for k = 1, 14 do
                clock = clock + 10
                x, y = scr(x0 + (x1 - x0) * k / 14, y0 + (y1 - y0) * k / 14)
                view:onIaPan(nil, { pos = { x = x, y = y } })
            end
            view:onIaPanRelease(nil, { pos = { x = x, y = y } })
            view:flushPending()
            UIManager.fireScheduled()
        end
        return view, draw
    end
    -- the page: hatching, then `above` on layers 2.. (or all in one list)
    local function setUp(view, above, layered, fade)
        local c = view.canvas
        local ops = hatching(1200)
        for _j, op in ipairs(above) do
            local o = Canvas.cloneOp(nil, op)
            if not layered then o.layer = nil end
            ops[#ops + 1] = o
        end
        c:setOps(ops)
        if layered then
            c.layers = { { id = 1 }, { id = 2 }, { id = 3 }, { id = 4 }, { id = 5 } }
            c.active_layer, c.hidden_layers = 1, {}
            c.lrev = (c.lrev or 0) + 1
            if fade then Layers.setOpacity(c, fade[1], fade[2]) end
        end
        view:layerCachesDrop()
        view:composeCanvas(); view:renderView()
    end
    -- the redraws the lift makes for the layers above (inside layerStrokeEnd),
    -- and the stroke's box
    local function watch(view)
        local w = { boxes = {} }
        local lse, cr = view.layerStrokeEnd, view.composeRegion
        view.layerStrokeEnd = function(self, op)
            w.inside, w.boxes = true, {}
            local x0, y0, x1, y1 = Canvas.opBox(op)
            local pad = (op.width or 1) + 6
            w.stroke = x0 and { x0 - pad, y0 - pad, x1 + pad, y1 + pad }
            lse(self, op)
            w.inside = false
        end
        view.composeRegion = function(self, x0, y0, x1, y1)
            if w.inside then w.boxes[#w.boxes + 1] = { x0, y0, x1, y1 } end
            return cr(self, x0, y0, x1, y1)
        end
        return w
    end

    -- ---- away from the layers above: as in a drawing without layers ------------
    local FAR = { outline(hline(60, 1000, 1380, 40), "highlighter", 40, { 255, 220, 0 }, 2),
                  outline(hline(700, 1000, 300, 20), "solid", 8, { 0, 0, 0 }, 3) }
    local flat, drawFlat = world()
    local lay, drawLay = world()
    local w = watch(lay)
    for _j, pen in ipairs(PENS) do
        local tag = name .. " / " .. pen[1] .. (pen[4] and " see-through" or "")
        setUp(flat, FAR, false); setUp(lay, FAR, true)
        drawFlat(pen, 150, 300, 200, 260)
        drawLay(pen, 150, 300, 200, 260)
        ok(#w.boxes == 0, tag .. ": away from the layers above, nothing is drawn again at the lift (" .. #w.boxes .. ")")
        local d = diffPixels(lay.canvas_bb, flat.canvas_bb, W, H)
        ok(#d == 0, tag .. ": ... and the page is byte for byte what a drawing without layers shows (" .. #d .. " px)")
        if VERBOSE then print(tag, "vs a fresh compose:", #vsCompose(lay), "px") end
    end
    UIManager:close(flat)

    -- ---- across ink above ----------------------------------------------------
    local ACROSS = {
        outline(hline(60, 1000, 600, 40), "solid", 8, { 0, 0, 0 }, 2),
        outline(vline(450, 150, 1300, 40), "pencil", 10, { 30, 30, 30 }, 3),
        outline(hline(60, 1000, 900, 40), "solid", 12, { 200, 0, 0 }, 4),
        outline(hline(60, 1000, 1100, 40), "highlighter", 40, { 255, 220, 0 }, 5),
    }
    local function across(tag, pen, x0, y0, x1, y1, want_redraw)
        drawLay(pen, x0, y0, x1, y1)
        local d = vsCompose(lay)
        local in_redraw, outside = 0, 0
        for _k, p in ipairs(d) do
            for _b, b in ipairs(w.boxes) do if inBox(p, b) then in_redraw = in_redraw + 1; break end end
            if not (w.stroke and inBox(p, w.stroke)) then outside = outside + 1 end
        end
        if VERBOSE then print(tag, "redraws", #w.boxes, "differ", #d) end
        if want_redraw ~= nil then
            ok((#w.boxes >= 1) == want_redraw, tag .. (want_redraw and ": the page is drawn again where see-through ink above meets it"
                or ": opaque ink above needs nothing drawn again") .. " (" .. #w.boxes .. ")")
        end
        ok(in_redraw == 0, tag .. ": where it is drawn again, it equals a fresh compose (" .. in_redraw .. " px)")
        ok(outside == 0, tag .. ": anything else that differs is the stroke's own, within its box (" .. outside .. " px)")
        -- (the next stroke starts from the page as its ops draw it)
        lay:composeCanvas(); lay:renderView()
        return d
    end
    for _j, pen in ipairs(PENS) do
        local tag = name .. " / " .. pen[1] .. (pen[4] and " see-through" or "")
        setUp(lay, ACROSS, true, { 4, 40 })
        -- (a faded layer and see-through solid ink are drawn as opaque colours,
        -- blended over white, so the cover holds them as they are)
        across(tag .. " across a solid line", pen, 250, 570, 300, 640, false)
        across(tag .. " across pencil", pen, 400, 700, 500, 760)
        across(tag .. " across a faded layer", pen, 560, 860, 620, 940, false)
        -- (the stroke runs from well above the see-through band to well below it)
        across(tag .. " across a see-through pen", pen, 660, 1000, 720, 1200, true)
        local b, sb = w.boxes[1], w.stroke
        ok(b and sb and b[1] >= sb[1] - 16 and b[3] <= sb[3] + 16 and b[2] >= 1100 - 20 - 32 and b[4] <= 1100 + 20 + 32,
            tag .. ": ... drawn again only where the two meet, not over the stroke's whole box")
    end

    -- ---- a layer above with nothing but see-through ink -----------------------
    setUp(lay, { outline(hline(60, 1000, 600, 40), "highlighter", 40, { 255, 120, 0 }, 2) }, true)
    across(name .. " / under see-through ink only", PENS[1], 300, 560, 340, 650, true)
    ok(lay._lay_above == false or (lay._lay_above and not lay._lay_above.opaque) or lay._lay_above == nil,
        name .. ": only see-through ink above: nothing opaque to lay back")
    UIManager:close(lay)
end

print(("realbb layerlift: %d checks, %d failures"):format(checks, failures))
os.exit(failures == 0 and 0 or 1)
