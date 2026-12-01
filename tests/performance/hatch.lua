-- #97: drawing slows down as hatching fills a drawing. On KOReader's real
-- blitter (headless), a drawing of four layers like the reporter's (outlines on
-- layers 1, 3 and 4, hatching on layer 2) with 0 to 4000 short hatch strokes:
-- a pen stroke's start, each live sample (the handler and the paint after it),
-- its commit, what runs once the pen rests, and a save. The same page with the
-- active layer on top, without layers, and as a notebook page, for comparison.
-- One screen config per process; prints median and 90th percentile in us.
--   cd <emulator>/koreader && ./luajit hatch.lua <plugin_dir> <mock_dir> <cfg> <out> <WxH>
--   cfg: grey:<rot> | colour:<rot>; HATCH_MODES, HATCH_COUNTS, HATCH_PENS, HATCH_STROKES to narrow it
local REPO, MOCK, CFG, OUT, SIZE = arg[1], arg[2], arg[3], arg[4], arg[5] or "1404x1872"
local HERE = debug.getinfo(1, "S").source:sub(2):match("^(.*)/") or "."
local H = dofile(HERE .. "/harness.lua")(REPO, MOCK, CFG, SIZE)
local BB, now_us = H.BB, H.now_us
local Screen, UIManager = H.Screen, H.UIManager
local colour, rot, SW, SH = H.colour, H.rot, H.SW, H.SH

local function list(env, default)
    local out = {}
    for w in (os.getenv(env) or default):gmatch("[^,]+") do out[#out + 1] = tonumber(w) or w end
    return out
end
local MODES = list("HATCH_MODES", "below,top,flat,notebook")
local COUNTS = list("HATCH_COUNTS", "0,300,1000,2000,4000")
local PENS = list("HATCH_PENS", "solid,pencil")
local STROKES = tonumber(os.getenv("HATCH_STROKES") or "8")

local samples, order = {}, {}
local function rec(metric, v)
    local t = samples[metric]
    if not t then t = {}; samples[metric] = t; order[#order + 1] = metric end
    t[#t + 1] = v
end
local function timeit(metric, fn)
    local t = now_us(); local r = fn(); rec(metric, now_us() - t); return r
end

Screen.bb = BB.new(SW, SH, colour and BB.TYPE_BBRGB32 or BB.TYPE_BB8)
Screen.bb:setRotation(rot)
UIManager.reset()

local View = dofile(REPO .. "/ink/view.lua")
local Project = require("ink/project")
local view = View:new{}
UIManager:show(view)
local clock = 0
view.nowMs = function() return clock end
local function paint() view:paintTo(Screen.bb, 0, 0) end
paint()
UIManager.fireScheduled()
local Geom = require("ink/geom")
local function P(x, y) return { pos = { x = math.floor(x), y = math.floor(y) } } end

-- a short hatch line: 6 points, about 26 px, pressured for the pencil
local function hatchOp(x, y, style, k)
    local pts, pr = {}, {}
    for i = 0, 5 do
        pts[#pts + 1] = x + i * 4 + (k % 3)
        pts[#pts + 1] = y - i * 3.5
        pr[#pr + 1] = 90 + (i * 31 + k) % 140
    end
    return { kind = "ink", style = style, width = (style == "pencil") and 6 or 3, alpha = 255,
        color = { 0, 0, 0 }, seed = k, pts = pts, pr = (style == "pencil") and pr or nil }
end
-- a long outline stroke, as the figure's lines
local function outlineOp(W, Hh, k, layer)
    local pts = {}
    local x0, y0 = 40 + (k * 97) % (W - 200), 40 + (k * 61) % (Hh - 200)
    for i = 0, 40 do
        pts[#pts + 1] = x0 + i * 4
        pts[#pts + 1] = y0 + math.sin(i / 5 + k) * 30
    end
    return { kind = "ink", style = "solid", width = 4, alpha = 255, color = { 0, 0, 0 }, pts = pts, layer = layer }
end

-- the page: outlines on 1, 3, 4 and n hatch strokes on `hl` (the active layer),
-- in layer order; `layers` false for a plain op list
local function page(W, Hh, n, style, mode)
    local ops = {}
    local layered = mode == "below" or mode == "top"
    local hl = (mode == "top") and 4 or 2
    local function outlines(layer, count)
        for k = 1, count do ops[#ops + 1] = outlineOp(W, Hh, k + (layer or 1) * 100, layered and layer ~= 1 and layer or nil) end
    end
    local function hatches()
        for k = 1, n do
            -- hatching packed into the left part of the page, as in the video
            local col, row = k % 60, math.floor(k / 60)
            local x = W * 0.08 + (col * 9 + row * 3) % (W * 0.35)
            local y = Hh * 0.3 + (row * 7 + col * 2) % (Hh * 0.5)
            local op = hatchOp(x, y, style, k)
            if layered and hl ~= 1 then op.layer = hl end
            ops[#ops + 1] = op
        end
    end
    if layered then
        outlines(1, 80)
        if hl == 2 then hatches(); outlines(3, 40); outlines(4, 40)
        else outlines(2, 40); outlines(3, 40); hatches() end
    else
        outlines(nil, 160); hatches()
    end
    return ops, layered, hl
end

local function setPage(mode, n, style)
    if mode == "notebook" then
        if not view.notebook then view:startNotebook("blank") end
    elseif view.notebook then
        view:newDrawing()
    end
    local v = view.view
    local W, Hh = v.canvas_w, v.canvas_h
    local ops, layered, hl = page(W, Hh, n, style, mode)
    local c = view.canvas
    c:setOps(ops)
    if layered then
        c.layers = { { id = 1 }, { id = 2 }, { id = 3 }, { id = 4 } }
        c.active_layer = hl
        c.hidden_layers = {}
        c.lrev = (c.lrev or 0) + 1
    end
    view:layerCachesDrop()
    view:composeCanvas(); view:renderView()
    view._paint_all = true
    paint()
    UIManager.fireScheduled()
    return W, Hh
end

for _m, mode in ipairs(MODES) do
    for _p, style in ipairs(PENS) do
        for _n, n in ipairs(COUNTS) do
            local W, Hh = setPage(mode, n, style)
            local v = view.view
            view:setTool("pen")
            view.pen_style, view.pen_width, view.pen_alpha, view.pen_color = style, (style == "pencil") and 6 or 3, 255, { 0, 0, 0 }
            local tag = string.format("%s.%s.%d", mode, style, n)
            for s = 1, STROKES do
                -- a short hatch stroke drawn in the hatched part
                local cx, cy = W * 0.12 + (s * 37) % (W * 0.3), Hh * 0.35 + (s * 53) % (Hh * 0.4)
                local sx, sy = Geom.toScreen(v, cx, cy)
                clock = clock + 400
                timeit(tag .. ".start", function() view:onIaTouch(nil, P(sx, sy)); paint() end)
                for i = 1, 12 do
                    clock = clock + 8
                    local px, py = Geom.toScreen(v, cx + i * 3, cy - i * 2.5)
                    timeit(tag .. ".sample", function() view:onIaPan(nil, P(px, py)); paint() end)
                end
                local ex, ey = Geom.toScreen(v, cx + 39, cy - 32)
                timeit(tag .. ".commit", function()
                    view:onIaPanRelease(nil, P(ex, ey)); view:flushPending(); paint()
                end)
                clock = clock + 2000
                timeit(tag .. ".settle", function() UIManager.fireScheduled(); paint() end)
            end
            if mode ~= "notebook" then
                local path = H.TMP .. "/hatch.inkd"
                for _r = 1, 3 do
                    timeit(tag .. ".save", function()
                        return Project.save(view.canvas, path, { layers = view:layersForFile() })
                    end)
                end
            end
            collectgarbage()
        end
    end
end

local f = io.open(OUT, "w")
local fl, tr = H.jit()
for _, m in ipairs(order) do
    local t = samples[m]
    table.sort(t)
    local med = t[math.ceil(#t / 2)]
    local p90 = t[math.max(1, math.ceil(#t * 0.9))]
    f:write(string.format("%-30s n=%-5d median %10.1f  p90 %10.1f\n", m, #t, med, p90))
end
f:write(string.format("jit flushes %d traces %d\n", fl, tr))
f:close()
