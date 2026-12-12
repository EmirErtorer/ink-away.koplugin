-- The eraser that cuts strokes (ink/cut.lua), used over a book: the parts of a
-- stroke outside the eraser become strokes of their own; shapes are cut along
-- their outline; text and pictures go whole when asked.
--   luajit tests/cut.lua
package.path = "./?.lua;./tests/mock/?.lua;" .. package.path
local Cut = require("ink/cut")

local checks, failures = 0, 0
local function ok(cond, what)
    checks = checks + 1
    if not cond then failures = failures + 1; print("FAIL: " .. what) end
end
local function bounds(op)
    local x0, x1 = math.huge, -math.huge
    for i = 1, #op.pts, 2 do x0 = math.min(x0, op.pts[i]); x1 = math.max(x1, op.pts[i]) end
    return x0, x1
end

-- ---- a line crossed in the middle becomes two -----------------------------------
do
    local line = { kind = "ink", style = "ballpoint", width = 6, alpha = 255, color = { 0, 0, 0 },
                   pts = { 100, 100, 300, 100 }, pr = { 100, 200 } }
    local out, changed = Cut.ops({ line }, { 200, 60, 200, 140 }, 10)
    ok(changed and #out == 2, "line: cut in two (" .. #out .. ")")
    local _a, a1 = bounds(out[1])
    local b0 = bounds(out[2])
    ok(a1 <= 200 - 13 + 1 and b0 >= 200 + 13 - 1, ("line: nothing left under the eraser (%.1f .. %.1f)"):format(a1, b0))
    ok(out[1].style == "ballpoint" and out[1].pr and #out[1].pr * 2 == #out[1].pts, "line: each piece keeps its pen and pressures")
    ok(out[1].pr[1] == 100 and out[2].pr[#out[2].pr] == 200, "line: the ends keep their pressures")
    ok(out[1] ~= line and line.pts[3] == 300, "line: the original is left as it was")
end

-- ---- untouched and wholly erased --------------------------------------------------
do
    local line = { kind = "ink", width = 4, alpha = 255, pts = { 100, 100, 200, 100 } }
    local out, changed = Cut.ops({ line }, { 100, 300, 200, 300 }, 10)
    ok(not changed and out[1] == line, "far: an eraser elsewhere leaves the stroke itself")
    out = Cut.ops({ line }, { 90, 100, 210, 100 }, 10)
    ok(#out == 0, "over: an eraser along the whole stroke takes it away")
    local dot = { kind = "ink", width = 4, alpha = 255, pts = { 150, 150 } }
    ok(#Cut.ops({ dot }, { 150, 150 }, 5) == 0, "dot: rubbed out")
end

-- ---- shapes -------------------------------------------------------------------------
do
    local rect = { kind = "shape", shape = "rect", width = 4, alpha = 255, color = { 200, 0, 0 },
                   pts = { 100, 100, 300, 200 } }
    local out, changed = Cut.ops({ rect }, { 200, 80, 200, 120 }, 8)   -- across its top edge
    ok(changed and #out >= 1, "rect: cut")
    local all_ink = true
    for _, o in ipairs(out) do all_ink = all_ink and o.kind == "ink" and o.color[1] == 200 end
    ok(all_ink, "rect: its outline left as strokes of its colour")
    local filled = { kind = "shape", shape = "ellipse", width = 4, alpha = 255, fill = true, pts = { 100, 100, 200, 200 } }
    ok(#Cut.ops({ filled }, { 150, 150 }, 8) == 0, "filled: touched, it goes whole")
end

-- ---- text and pictures --------------------------------------------------------------
do
    local text = { kind = "text", x = 100, y = 100, w = 120, h = 40, text = "hello", size = 20 }
    local pic = { kind = "image", x = 300, y = 300, w = 80, h = 80, path = "/x.png" }
    local out = Cut.ops({ text, pic }, { 150, 120, 340, 340 }, 6, { text = false, pictures = false })
    ok(#out == 2, "kept: protected text and pictures stay")
    out = Cut.ops({ text, pic }, { 150, 120, 340, 340 }, 6, { text = true, pictures = true })
    ok(#out == 0, "gone: unprotected text and pictures go whole")
    -- a long straight eraser passing over a picture between its two points
    out = Cut.ops({ pic }, { 250, 340, 450, 340 }, 6, { pictures = true })
    ok(#out == 0, "gone: an eraser crossing a picture between its points reaches it")
    -- a turned text box goes only where it is drawn, not anywhere in its page box
    local turned = { kind = "text", x = 100, y = 100, w = 200, h = 20, angle = 45, size = 20 }
    out = Cut.ops({ turned }, { 230, 110 }, 6, { text = true })
    ok(#out == 1, "kept: an eraser in a turned box's page box but off its letters")
    out = Cut.ops({ turned }, { 163, 178 }, 6, { text = true })
    ok(#out == 0, "gone: an eraser on the turned box")
    out = Cut.ops({ turned }, { 140, 260, 240, 140 }, 6, { text = true })
    ok(#out == 0, "gone: a stroke across it between its points")
end

-- ---- a fill loses the pixels under the eraser, exactly ------------------------------
do
    -- a 40 x 20 block of fill, rows 0..19, columns 10..49
    local runs = {}
    for y = 0, 19 do runs[#runs + 1] = 10; runs[#runs + 1] = y; runs[#runs + 1] = 40 end
    local fill = { kind = "fill", runs = runs, color = { 200, 0, 0 }, alpha = 255, layer = 3 }
    local epts, er = { 30, -10, 30, 30 }, 5   -- a vertical eraser down the middle
    local out, changed = Cut.ops({ fill }, epts, er)
    ok(changed and #out == 1 and out[1].kind == "fill" and out[1].layer == 3, "fill: cut, one op, same layer")
    -- every pixel of the block: kept exactly when its centre is outside the eraser
    local kept = {}
    local r = out[1].runs
    for i = 1, #r - 2, 3 do
        for x = r[i], r[i] + r[i + 2] - 1 do kept[r[i + 1] * 1000 + x] = true end
    end
    local right = true
    for y = 0, 19 do
        for x = 10, 49 do
            local under = math.abs(x + 0.5 - 30) <= er   -- the path covers rows -10..30
            if (kept[y * 1000 + x] or false) == under then right = false end
        end
    end
    ok(right, "fill: exactly the pixels under the eraser go")
    ok(#fill.runs == 60, "fill: the original is left as it was")
    -- missed, and rubbed out whole
    ok(not select(2, Cut.ops({ fill }, { 200, 200, 210, 210 }, 5)), "fill: an eraser elsewhere changes nothing")
    local small = { kind = "fill", runs = { 30, 5, 4 }, color = { 0, 0, 0 } }
    local gone = Cut.ops({ small }, { 32, 0, 32, 10 }, 6)
    ok(#gone == 0, "fill: rubbed out whole, it goes")
end

-- ---- only some ops (a layered drawing's active layer) ---------------------------------
do
    local a = { kind = "ink", width = 4, alpha = 255, pts = { 0, 50, 100, 50 } }
    local b = { kind = "ink", width = 4, alpha = 255, pts = { 0, 50, 100, 50 }, layer = 2 }
    local out = Cut.ops({ a, b }, { 50, 0, 50, 100 }, 6, { only = function(op) return op.layer == 2 end })
    ok(#out == 3 and out[1] == a and out[2].layer == 2 and out[3].layer == 2, "only the active layer is cut")
    local box = { kind = "shape", shape = "rect", pts = { 0, 0, 100, 100 }, width = 4, alpha = 255, layer = 2 }
    local pieces = Cut.ops({ box }, { 50, -10, 50, 10 }, 6)
    local same = #pieces > 0
    for _, p in ipairs(pieces) do same = same and p.layer == 2 end
    ok(same, "a cut shape's pieces stay on its layer")
end

-- ---- a see-through stroke stays one stroke, lifted where it was cut -------------------
do
    local Geom = require("ink/geom")
    local Wipe = require("ink/wipe")
    local wash = { kind = "ink", style = "wash", width = 20, alpha = 160, color = { 40, 110, 230 },
                   pts = { 0, 0, 100, 0, 100, 20, 0, 20, 0, 40, 100, 40 }, pr = { 1, 2, 3, 4, 5, 6 } }
    local out = Cut.ops({ wash }, { 50, -30, 50, 70 }, 6)
    ok(#out == 1 and out[1].breaks and #out[1].breaks >= 2, "wash: one stroke with its lifts ("
        .. #out .. " ops, " .. (out[1].breaks and #out[1].breaks or 0) .. " lifts)")
    local runs = Geom.runs(out[1].pts, out[1].pr, out[1].breaks)
    ok(#runs == #out[1].breaks + 1, "wash: as many parts as lifts plus one")
    local clear = true
    for _, r in ipairs(runs) do
        for i = 1, #r.pts, 2 do
            if math.abs(r.pts[i] - 50) < 6 + 10 - 1 then clear = false end
        end
        ok(#r.pr * 2 == #r.pts, "wash: each part keeps its pressures")
    end
    ok(clear, "wash: nothing of it left under the eraser")
    -- cut again: the parts are cut on their own, the lifts kept
    local again = Cut.ops(out, { 90, -30, 90, 70 }, 4)
    ok(#again == 1 and #again[1].breaks > #out[1].breaks, "wash: cut again, more lifts")
    -- the whole-stroke eraser passes through the gaps without taking it
    local gap = { 50, -10, 50, 50 }
    ok(not Wipe.hits(out[1], gap, 2, 200, 200, {}), "wash: the whole-stroke eraser along a gap leaves it")
    ok(Wipe.hits(out[1], { 20, -10, 20, 50 }, 2, 200, 200, {}), "wash: across a part it takes it")
    -- a plain pen's pieces are strokes of their own, as before
    local ink = { kind = "ink", style = "solid", width = 6, alpha = 255, pts = { 0, 0, 100, 0 } }
    local pieces = Cut.ops({ ink }, { 50, -30, 50, 30 }, 6)
    ok(#pieces == 2 and not pieces[1].breaks, "ink: two strokes of its own")
    -- one part left: no lifts
    local one = Cut.ops({ wash }, { 100, 40, 100, 40 }, 4)
    ok(#one == 1 and not one[1].breaks, "wash: one part left, no lifts")
end


-- ---- what shows under the eraser strokes after an op (the lasso, #102) ----------
do
    local function ink(y, extra)
        local op = { kind = "ink", width = 6, alpha = 255, pts = { 100, y, 500, y } }
        for k, v in pairs(extra or {}) do op[k] = v end
        return op
    end
    local function rub(x, y, extra)
        local op = { kind = "erase", width = 40, pts = { x, y - 50, x, y + 50 } }
        for k, v in pairs(extra or {}) do op[k] = v end
        return op
    end
    local function seenOf(list, i, W, H) return Cut.asSeen(list, i, Cut.erasers(list, W, H)) end
    local ops = { ink(200), rub(300, 200) }
    local er = Cut.erasers(ops, 1000, 1000)
    ok(#er == 1 and er[1].i == 2, "seen: the eraser strokes found")
    local seen = Cut.asSeen(ops, 1, er)
    ok(seen and #seen == 2, "seen: an eraser after the line leaves two pieces")
    ok(ops[1].pts[3] == 500 and #ops == 2, "seen: the page itself is left as it was")
    ok(seenOf({ rub(300, 200), ink(200) }, 2, 1000, 1000) == nil,
        "seen: an eraser drawn before the line does not touch it")
    ok(seenOf({ ink(600), rub(300, 200) }, 1, 1000, 1000) == nil, "seen: an eraser elsewhere: nil")
    local whole = seenOf({ { kind = "ink", width = 6, pts = { 290, 200, 310, 200 } }, rub(300, 200) }, 1, 1000, 1000)
    ok(whole and #whole == 0, "seen: ink rubbed out whole leaves nothing")
    -- a mirrored eraser rubs out its mirror copy too
    seen = seenOf({ ink(200), rub(400, 200, { sym = "vert" }) }, 1, 600, 1000)   -- (and at 199)
    ok(seen and #seen == 3, "seen: a mirrored eraser cuts at both of its places (" .. (seen and #seen or 0) .. ")")
    -- another layer's eraser does not reach it
    ok(seenOf({ ink(200), rub(300, 200, { layer = 2 }) }, 1, 1000, 1000) == nil,
        "seen: an eraser on another layer leaves it")
    -- hidden eraser strokes are skipped
    er = Cut.erasers({ ink(200), rub(300, 200, { hidden = true }) }, 1000, 1000, function(op) return op.hidden end)
    ok(#er == 0, "seen: a hidden eraser stroke is left out")
    -- a filled shape, a text box, a picture: left whole under the eraser
    local box = { kind = "shape", shape = "rect", fill = true, width = 4, pts = { 250, 150, 350, 250 } }
    ok(seenOf({ box, rub(300, 200) }, 1, 1000, 1000) == nil, "seen: a filled shape is left whole")
    local pic = { kind = "image", x = 250, y = 150, w = 100, h = 100 }
    ok(seenOf({ pic, rub(300, 200) }, 1, 1000, 1000) == nil, "seen: a picture is left whole")
    -- an outline shape becomes strokes, with no note of the shape left on them
    local rect = { kind = "shape", shape = "rect", width = 4, pts = { 200, 150, 400, 250 } }
    seen = seenOf({ rect, rub(300, 150) }, 1, 1000, 1000)
    local noted = false
    for _, p in ipairs(seen or {}) do if p.cut_of then noted = true end end
    ok(seen and #seen >= 1 and seen[1].kind == "ink" and not noted, "seen: an outline shape is cut into strokes, unmarked")
end

-- a dashed outline cut in two stays dashed: open paths with its dashes
do
    local op = { kind = "shape", shape = "rect", pts = { 100, 100, 500, 400 }, width = 6, color = { 0, 0, 0 }, dash = "dot" }
    local out = Cut.ops({ op }, { 300, 50, 300, 150 }, 10, {}) or {}
    local dashed = #out > 0
    for _i, o in ipairs(out) do
        if not (o.kind == "shape" and o.shape == "poly" and not o.closed and o.dash == "dot") then dashed = false end
    end
    ok(dashed, "a dashed outline's pieces stay dashed")
end
print(("cut: %d checks, %d failures"):format(checks, failures))
os.exit(failures == 0 and 0 or 1)
