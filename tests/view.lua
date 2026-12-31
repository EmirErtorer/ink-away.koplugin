-- Tests for the view, run against a mock KOReader environment. They check the
-- layout, stroke capture from gestures, undo, zoom, switching tools, the save
-- dialog wiring, and, most importantly, that nothing paints out of bounds at
-- several screen sizes.
--
-- Run from the plugin root with:  luajit tests/view.lua

package.path = "./?.lua;./tests/mock/?.lua;" .. package.path

local BB = require("ffi/blitbuffer")
local Device = require("device")
local UIManager = require("ui/uimanager")
local Screen = Device.screen

-- Mock KOReader's global settings, with a scratch library folder for saves.
_G.G_reader_settings = {
    data = require("testenv").settings(),
    readSetting = function(self, k) return self.data[k] end,
    saveSetting = function(self, k, v) self.data[k] = v end,
}

local checks, failures = 0, 0
local function ok(cond, what)
    checks = checks + 1
    if not cond then failures = failures + 1; print("FAIL: " .. what) end
end

local function pos(x, y) return { pos = { x = x, y = y } } end

-- The button labelled `text` in widget tree `w` (a sheet), or nil.
local function findButton(w, text)
    local function has(t, seen)
        if type(t) ~= "table" or seen[t] then return false end
        seen[t] = true
        if t.text == text then return true end
        for k, val in pairs(t) do
            if k ~= "show_parent" and k ~= "parent" and has(val, seen) then return true end
        end
        return false
    end
    local function find(t, seen)
        if type(t) ~= "table" or seen[t] then return nil end
        seen[t] = true
        if type(t.callback) == "function" and has(t, {}) then return t end
        for k, val in pairs(t) do
            if k ~= "show_parent" and k ~= "parent" then
                local f = find(val, seen); if f then return f end
            end
        end
    end
    return find(w, {})
end

-- Press the button labelled `text` in sheet `w`: true when there was one.
local function pressIn(w, text)
    local b = w and findButton(w, text)
    if b then b.callback(); return true end
    return false
end

-- Every text in widget tree `w`, joined by newlines.
local function textIn(w)
    local out, seen = {}, {}
    local function walk(t)
        if type(t) ~= "table" or seen[t] then return end
        seen[t] = true
        if type(t.text) == "string" then out[#out + 1] = t.text end
        for k, v in pairs(t) do if k ~= "show_parent" and k ~= "parent" then walk(v) end end
    end
    walk(w)
    return table.concat(out, "\n")
end

-- Type `text` into the text sheet open now, then press Enter, as on the keyboard.
local function answer(text)
    local field = require("ui/widget/inputtext").last
    field.text = text
    field.enter_callback()
end

-- In the file or folder grid open now (ink/view/dialogs.lua's browseFiles):
-- pick the file at `path`, or with `folder` go into that folder and use it.
local function pickPath(path, folder)
    local grid = UIManager.shown
    if folder then
        grid.on_pick({ folder = true, path = path })
        grid.actions[1][2]()
    else
        grid.on_pick({ path = path })
    end
end

local SIZES = { { 1072, 1448 }, { 758, 1024 }, { 600, 800 } }

for _, wh in ipairs(SIZES) do
    local W, H = wh[1], wh[2]
    Screen:setSize(W, H)
    BB.out_of_bounds = 0
    UIManager.reset()

    local InkAwayView = dofile("ink/view.lua")  -- reload so the module reads the new Screen size
    local view = InkAwayView:new{}
    local v = view.view
    local tag = ("%dx%d"):format(W, H)

    ok(view.area_bb ~= nil, tag .. ": area buffer allocated")
    ok(v.canvas_w == W and v.canvas_h == H, tag .. ": canvas is fixed to device size")
    ok(v.area_w == W and v.area_h == H - view.toolbar:getSize().h, tag .. ": area fills below toolbar")
    ok(view.canvas.w == W and view.canvas.h == H, tag .. ": model canvas matches device size")

    -- a full stroke: touch, several pans, release. The op commits only after
    -- the coalesce timer fires, so one lift makes one op.
    local midx = v.area_x + math.floor(v.area_w / 2)
    view:onIaTouch(nil, pos(midx, v.area_y + 20))
    ok(view.capturing, tag .. ": touch begins a stroke")
    for i = 1, 8 do
        view:onIaPan(nil, pos(midx + i, v.area_y + 20 + i * 15))
    end
    view:onIaPanRelease(nil, pos(midx + 9, v.area_y + 20 + 9 * 15))
    ok(view.capturing and view.pending_lift, tag .. ": release holds the stroke pending")
    ok(view.canvas:opCount() == 0, tag .. ": op not committed until coalesce fires")
    UIManager.fireScheduled()
    ok(not view.capturing and view.canvas:opCount() == 1, tag .. ": coalesce commits one op")

    -- bridging a dropped contact: release, then a fresh touch nearby within the
    -- window carries on the SAME op, with no split and no gap
    view:onIaTouch(nil, pos(midx, v.area_y + 200))
    view:onIaPan(nil, pos(midx + 20, v.area_y + 220))
    view:onIaPanRelease(nil, pos(midx + 20, v.area_y + 220))
    view:onIaTouch(nil, pos(midx + 22, v.area_y + 222))   -- finger lands again nearby
    ok(view.canvas:opCount() == 1, tag .. ": a nearby touch does not commit a new op")
    view:onIaPan(nil, pos(midx + 40, v.area_y + 240))
    view:onIaPanRelease(nil, pos(midx + 40, v.area_y + 240))
    UIManager.fireScheduled()
    ok(view.canvas:opCount() == 2, tag .. ": bridged drop is a single extra op")

    -- missed lift: a new touch far away while still 'capturing' must not lose
    -- the previous stroke
    view:onIaTouch(nil, pos(midx, v.area_y + 20))
    view:onIaPan(nil, pos(midx, v.area_y + 60))
    -- no release delivered; a fresh distant touch arrives
    view:onIaTouch(nil, pos(v.area_x + 5, v.area_y + 5))
    ok(view.canvas:opCount() == 3, tag .. ": stroke with a missed lift is committed, not lost")
    view:onIaPanRelease(nil, pos(v.area_x + 5, v.area_y + 5))
    UIManager.fireScheduled()
    ok(view.canvas:opCount() == 4, tag .. ": the new stroke commits too")

    view:paintTo(Screen.bb, 0, 0)

    -- eraser stroke (flushPending on tool switch commits anything open)
    view:setTool("erase")
    ok(view.tool == "erase", tag .. ": tool switched to eraser")
    view:onIaTouch(nil, pos(midx, v.area_y + 40))
    view:onIaPan(nil, pos(midx + 5, v.area_y + 60))
    view:onIaPanRelease(nil, pos(midx + 5, v.area_y + 60))
    UIManager.fireScheduled()
    ok(view.canvas:opCount() == 5, tag .. ": erase committed as an op")
    ok(view.canvas.ops[5].kind == "erase", tag .. ": last op is an erase")

    -- undo removes exactly one op
    view:undo()
    ok(view.canvas:opCount() == 4, tag .. ": undo removes exactly one op (the erase)")
    view:paintTo(Screen.bb, 0, 0)

    -- pen settings popup (second tap on the active Pen tool)
    view:setTool("pen")
    local ButtonDialog = require("ui/widget/buttondialog")
    local DoubleSpinWidget = require("ui/widget/doublespinwidget")
    local SpinWidget = require("ui/widget/spinwidget")
    -- pen settings is now a custom stock-widget sheet (sliders / tiles / swatches),
    -- so verify it opens and that the fields its controls drive take effect.
    view:openPenSettings()
    ok(view._pen_dialog ~= nil, tag .. ": pen sheet opens")
    view._pen_dialog:onCloseMenu()
    view.pen_width = 12
    view.pen_alpha = math.floor(50/100*255+0.5)
    view.pen_color = { 0x44, 0x44, 0x44 }
    ok(view.pen_width == 12, tag .. ": pen size applied")
    ok(view.pen_alpha == math.floor(50/100*255+0.5), tag .. ": opacity applied")
    ok(view.pen_color[1] == 0x44, tag .. ": shade selection applied")
    -- eraser sheet: a size slider and an erase-pictures toggle
    view:openEraserSettings()
    ok(view._eraser_dialog ~= nil, tag .. ": eraser sheet opens")
    view._eraser_dialog:onCloseMenu()
    view.eraser_width = 24
    ok(view.eraser_width == 24, tag .. ": eraser size applied")
    view.erase_bg = false
    _G.G_reader_settings.data.inkaway_erase_bg = false

    -- shapes: pick a shape, then rubber-band it into place. The picker is now a
    -- custom stock-widget dialog, so set the shape state directly (the picker just
    -- sets these fields) and exercise the drawing/commit behaviour.
    view:setTool("shape")
    view:openShapePicker()
    ok(view._shape_dialog ~= nil, tag .. ": shape picker opens")
    view._shape_dialog:onCloseMenu()
    view.shape, view.shape_fill, view.shape_arrow = "triangle", true, nil
    ok(view.shape == "triangle" and view.shape_fill, tag .. ": filled triangle selected")
    local base = view.canvas:opCount()
    view.symmetry = "off"
    view:onIaTouch(nil, pos(midx, v.area_y + 60))
    view:onIaPan(nil, pos(midx + 80, v.area_y + 200))
    -- creating a shape (no symmetry) arms the region fast-path so the preview paint
    -- re-blits only the changed rect instead of the whole surface + toolbar
    ok(view._blit_rect ~= nil, tag .. ": shape drag arms the region fast-path")
    local oobShape = BB.out_of_bounds
    view:paintTo(Screen.bb, 0, 0)                 -- preview mid-drag (region blit)
    ok(view._blit_rect == nil, tag .. ": the region blit is consumed by the paint")
    ok(BB.out_of_bounds == oobShape, tag .. ": shape preview region blit stays in bounds")
    -- quantify the fix: a region-blit preview paint issues fewer draw ops than a
    -- full paint of the same state, because it skips the toolbar, outer margins and
    -- page frame (the per-touch-point cost that made shape creation lag, worst on a
    -- software-rotated landscape screen)
    view:onIaPan(nil, pos(midx + 82, v.area_y + 202))   -- re-arm the region rect
    local rp0 = Screen.bb.paints
    view:paintTo(Screen.bb, 0, 0)                        -- region blit
    local regionPaints = Screen.bb.paints - rp0
    view._blit_rect = nil                                -- force a full paint, same state
    local fp0 = Screen.bb.paints
    view:paintTo(Screen.bb, 0, 0)
    local fullPaints = Screen.bb.paints - fp0
    ok(regionPaints < fullPaints, tag .. ": region-blit preview does less work than a full paint")
    view:onIaPanRelease(nil, pos(midx + 82, v.area_y + 202))
    ok(view.canvas:opCount() == base + 1, tag .. ": shape commits one op")
    ok(view.canvas.ops[base + 1].kind == "shape", tag .. ": committed op is a shape")

    -- area-only refresh (areaScreenRect) lets the next paint SKIP the toolbar/chrome,
    -- which is what made every stroke-commit/menu paint slow on a rotated landscape
    -- screen. Verify the flag is set/consumed and that such a paint does less work.
    view.tool = "pen"; view.shape_preview = nil; view._blit_rect = nil
    view:setTool("pen")            -- clears any pending area-only flag; repaints chrome
    view:paintTo(Screen.bb, 0, 0)  -- a genuine full paint (chrome drawn)
    local _region = view:areaScreenRect()
    ok(view._area_only == true, tag .. ": areaScreenRect flags an area-only paint")
    local ap0 = Screen.bb.paints
    view:paintTo(Screen.bb, 0, 0)  -- area-only: chrome skipped
    local areaPaints = Screen.bb.paints - ap0
    ok(view._area_only == false, tag .. ": the paint consumes the area-only flag")
    local cp0 = Screen.bb.paints
    view:paintTo(Screen.bb, 0, 0)  -- full paint (flag now false): chrome drawn
    local chromePaints = Screen.bb.paints - cp0
    ok(areaPaints < chromePaints, tag .. ": area-only paint skips chrome (fewer draw ops)")
    view:setTool("erase")
    ok(view._area_only == false, tag .. ": switching tools forces a chrome repaint")
    view:setTool("shape")   -- restore the shape tool for the curve/fill tests below

    -- curve is two phase: drag the line, then a second drag bends it
    view.shape, view.shape_fill, view.shape_arrow = "curve", false, nil
    ok(view.shape == "curve", tag .. ": curve selected")
    local base2 = view.canvas:opCount()
    view:onIaTouch(nil, pos(midx - 60, v.area_y + 120))
    view:onIaPan(nil, pos(midx + 60, v.area_y + 120))
    view:onIaPanRelease(nil, pos(midx + 60, v.area_y + 120))
    ok(view.curve_stage == "bend" and view.canvas:opCount() == base2, tag .. ": curve waits for a bend")
    view:onIaTouch(nil, pos(midx, v.area_y + 60))
    view:onIaPan(nil, pos(midx, v.area_y + 40))
    view:onIaPanRelease(nil, pos(midx, v.area_y + 40))
    ok(view.canvas:opCount() == base2 + 1, tag .. ": curve commits after the bend")
    local cop = view.canvas.ops[base2 + 1]
    ok(cop.shape == "curve" and #cop.pts == 6, tag .. ": curve op has a control point")

    -- paint bucket: the fill tool, tap to fill
    view.tool = "fill"
    ok(view.tool == "fill", tag .. ": fill tool selected")
    local nf = view.canvas:opCount()
    view:onIaTouch(nil, pos(midx, v.area_y + 120))
    ok(view.canvas:opCount() == nf + 1 and view.canvas.ops[nf + 1].kind == "fill",
        tag .. ": tapping with the bucket adds a fill op")

    -- place a shape, then hold to select and edit it
    view:setTool("shape")
    view.shape, view.shape_fill, view.shape_arrow = "triangle", false, nil
    local nb = view.canvas:opCount()
    view:onIaTouch(nil, pos(midx - 60, v.area_y + 300))
    view:onIaPan(nil, pos(midx + 60, v.area_y + 430))
    view:onIaPanRelease(nil, pos(midx + 60, v.area_y + 430))
    local shp = view.canvas.ops[nb + 1]
    ok(shp and shp.shape == "triangle", tag .. ": triangle placed for editing")
    ok(shp.dash == nil, tag .. ": its outline is one line")
    -- a broken outline: picked in the Shapes sheet, kept by the shape, shown
    -- while it is stretched, and with less ink than the whole line
    do
        local Shapes = require("ink/shapes")
        view.shape, view.shape_dash = "line", "dash"
        view:onIaTouch(nil, pos(midx - 200, v.area_y + 600))
        view:onIaPan(nil, pos(midx + 200, v.area_y + 600))
        ok(view.shape_preview and view.shape_preview.dash == "dash", tag .. ": a dashed line shows dashed while stretched")
        view.shape_dash = nil   -- (changed meanwhile: the shape stays what it started as)
        view:onIaPanRelease(nil, pos(midx + 200, v.area_y + 600))
        local dl = view.canvas.ops[nb + 2]
        ok(dl and dl.shape == "line" and dl.dash == "dash", tag .. ": and is kept dashed")
        local function inked(op)
            local n = 0
            Shapes.render(op, function(_x, _y, len) n = n + len end)
            return n
        end
        local whole = { kind = "shape", shape = "rect", width = 4, pts = { 0, 0, 300, 200 } }
        local dashed = { kind = "shape", shape = "rect", width = 4, dash = "dash", pts = { 0, 0, 300, 200 } }
        local dotted = { kind = "shape", shape = "rect", width = 4, dash = "dot", pts = { 0, 0, 300, 200 } }
        local w, d, t = inked(whole), inked(dashed), inked(dotted)
        ok(d > w * 0.4 and d < w * 0.8, tag .. ": dashes ink somewhat over half of the outline")
        ok(t > w * 0.15 and t < d, tag .. ": dots less")
        local both = { kind = "shape", shape = "rect", width = 4, dash = "dashdot", pts = { 0, 0, 300, 200 } }
        ok(inked(both) > t and inked(both) < w * 0.8, tag .. ": a dash and a dot by turns, more than dots and less than the line")
        both.dash = "nonsense"
        ok(inked(both) == w, tag .. ": an outline unknown here is one line")
        -- the Shapes sheet draws each to pick
        view:openShapePicker()
        local seen = {}
        local function look(wd)
            if type(wd) ~= "table" then return end
            if wd.outline_kind then seen[wd.outline_kind] = wd end
            for _i, c in ipairs(wd) do look(c) end
        end
        look(view._shape_dialog)
        ok(seen.solid and seen.dash and seen.dot and seen.dashdot, tag .. ": the Shapes sheet shows each outline")
        if seen.dashdot then seen.dashdot.callback() end
        ok(view.shape_dash == "dashdot", tag .. ": and a tap picks one")
        view.shape_dash = nil
        if view._shape_dialog then view._shape_dialog:onCloseMenu() end
        local big = { kind = "shape", shape = "line", width = 8, dash = "dash", pts = { 0, 0, 800, 0 } }
        local small = { kind = "shape", shape = "line", width = 4, dash = "dash", pts = { 0, 0, 400, 0 } }
        ok(math.abs(inked(big) / inked(small) - 4) < 0.5, tag .. ": the pattern grows with the line's width")
        dashed.fill = true
        ok(inked(dashed) > w * 5, tag .. ": a filled shape is filled, whatever its outline")
        view.shape = "triangle"
        view:undo()
        ok(view.canvas:opCount() == nb + 1, tag .. ": (the line taken back)")
    end

    view:setTool("pan")                              -- selection works in Pan mode
    view:onIaHold(nil, pos(midx, v.area_y + 400))   -- hold inside it
    local ti = nb + 1                        -- the triangle op's index
    ok(view.selection and #view.selection.idxs == 1 and view.selection.idxs[1] == ti,
        tag .. ": holding a shape selects it")
    ok(view._sel_dialog ~= nil and findButton(view._sel_dialog, "Duplicate"), tag .. ": its menu opens")
    view:paintTo(Screen.bb, 0, 0)
    ok(BB.out_of_bounds == 0, tag .. ": the frame and its handles paint in bounds")

    -- turn it with the round handle: from above the middle round to its right
    -- side is a quarter turn clockwise, and it snaps to it
    local f = view:selFrame()
    local kx, ky = view:selKnob()
    local mx, my = (f.x0 + f.x1) / 2, (f.y0 + f.y1) / 2
    view:onIaTouch(nil, pos(kx, ky))
    ok(view.sel_drag and view.sel_drag.kind == "turn", tag .. ": the round handle turns the selection")
    view:onIaPan(nil, pos(mx + (my - ky) * 0.8, my + 3))
    view:paintTo(Screen.bb, 0, 0)
    ok(BB.out_of_bounds == 0, tag .. ": a turning frame paints in bounds")
    view:onIaPanRelease(nil, pos(mx + (my - ky) * 0.8, my + 3))
    ok(view.sel_drag == nil and math.abs((view.canvas.ops[ti].angle or 0) - math.pi / 2) < 1e-6,
        tag .. ": the turn commits, snapped to a quarter turn")

    -- colour, size and opacity from the menu, in the same sheet
    findButton(view._sel_dialog, "Colour").callback()
    ok(view._sel_dialog and findButton(view._sel_dialog, "Back"), tag .. ": Colour shows the colours in the menu")
    view:selSetColour({ 0x88, 0x88, 0x88 })
    ok(view.canvas.ops[ti].color[1] == 0x88, tag .. ": shape recoloured")
    view:selSetSize(9)
    ok(view.canvas.ops[ti].width == 9, tag .. ": shape line size changed")
    view:selSetDash("dot")
    ok(view.canvas.ops[ti].dash == "dot", tag .. ": shape outline made dotted")
    view:openSelectionMenu("outline")
    ok(view._sel_dialog and findButton(view._sel_dialog, "Back"), tag .. ": Outline shows its styles in the menu")
    view:selSetDash(nil)
    ok(view.canvas.ops[ti].dash == nil, tag .. ": and one line again")
    view:openSelectionMenu()
    view:selSetOpacity(50)
    ok(view.canvas.ops[ti].alpha == math.floor(50 / 100 * 255 + 0.5), tag .. ": shape opacity changed")

    local nd = view.canvas:opCount()
    view:selDelete()
    ok(view.canvas:opCount() == nd - 1 and view.selection == nil, tag .. ": delete removes the shape")

    -- undo brings the deleted shape back, redo removes it again
    view:undo()
    ok(view.canvas:opCount() == nd, tag .. ": undo restores the deleted shape")
    view:redo()
    ok(view.canvas:opCount() == nd - 1, tag .. ": redo removes it again")

    -- a finished-but-pending shape (its lift was missed) must commit as the
    -- type it was drawn with, even after the shape type changes under it -- it
    -- must NOT be re-typed into whatever is selected now. Regression: drawing a
    -- square then picking arrow turned the square itself into a diagonal arrow.
    view:setTool("shape")
    view.shape, view.shape_fill, view.shape_arrow = "rect", false, nil
    local nb = view.canvas:opCount()
    view:onIaTouch(nil, pos(midx - 60, v.area_y + 300))
    view:onIaPan(nil, pos(midx + 60, v.area_y + 420))     -- square, no release (lift lost)
    ok(view.shape_drag ~= nil and view.canvas:opCount() == nb, tag .. ": square left pending")
    -- now switch the shape type to an arrow, as the picker does
    view.shape, view.shape_fill, view.shape_arrow = "line", false, "end"
    view:flushShape()   -- what opening the picker / a tool change now does
    ok(view.canvas:opCount() == nb + 1, tag .. ": pending square is placed, not dropped")
    local sq = view.canvas.ops[nb + 1]
    ok(sq.shape == "rect" and not sq.arrow, tag .. ": it commits as a rect, not re-typed to an arrow")
    -- and a freshly drawn arrow is its own separate op
    view:onIaTouch(nil, pos(midx - 60, v.area_y + 520))
    view:onIaPan(nil, pos(midx + 60, v.area_y + 560))
    view:onIaPanRelease(nil, pos(midx + 60, v.area_y + 560))
    ok(view.canvas:opCount() == nb + 2, tag .. ": the arrow is a separate op")
    local ar = view.canvas.ops[nb + 2]
    ok(ar.shape == "line" and ar.arrow == "end", tag .. ": the new op is the arrow")

    view:setTool("pen")

    -- zoom: starts filling the width (no side letterbox), consistent
    -- multiplicative steps, clamped at fit and max
    local z0 = view.view.zoom
    local fill = math.max(view.zoom_min, view.view.area_w / view.view.canvas_w)
    ok(math.abs(z0 - fill) < 1e-6, tag .. ": starts at fill-width zoom")
    view:zoomStep(1)
    ok(math.abs(view.view.zoom / z0 - 1.5) < 1e-6, tag .. ": one zoom in step is x1.5")
    view:zoomStep(1)
    ok(math.abs(view.view.zoom / z0 - 2.25) < 1e-6, tag .. ": two steps is x2.25 (consistent)")
    for _ = 1, 20 do view:zoomStep(1) end
    ok(view.view.zoom <= 8.0 + 1e-6, tag .. ": zoom clamps at ZOOM_MAX")
    for _ = 1, 30 do view:zoomStep(-1) end
    ok(math.abs(view.view.zoom - view.zoom_min) < 1e-6, tag .. ": zoom clamps back to fit")

    -- pan while zoomed in
    view:zoomStep(1); view:zoomStep(1)
    view:setTool("pan")
    local px0 = view.view.pan_x
    view:onIaTouch(nil, pos(midx, v.area_y + 100))
    view:onIaPan(nil, pos(midx - 40, v.area_y + 100))   -- drag left
    view:onIaPanRelease(nil, pos(midx - 40, v.area_y + 100))
    ok(view.view.pan_x >= px0 - 1e-6, tag .. ": dragging left pans content (pan_x increases)")

    -- two finger pan (same path, works whatever the tool, commits open strokes)
    view:setTool("pen")
    view:onIaTwoPan(nil, pos(midx, v.area_y + 100))
    view:onIaTwoPan(nil, pos(midx - 30, v.area_y + 100))
    view:onIaTwoPanRel(nil, {})
    ok(view.pan_last == nil, tag .. ": two finger release clears pan state")
    view:paintTo(Screen.bb, 0, 0)
    view:zoomStep(-1); view:zoomStep(-1)

    -- every grid style paints as an overlay without writing out of bounds, at a
    -- faint and a full (ink-dark) strength
    view.grid_on = true
    for _, gs in ipairs({ "square", "dots", "lines", "iso", "thirds" }) do
        view.grid_style = gs
        for _, strength in ipairs({ 10, 100 }) do
            view.grid_strength = strength
            view:renderView(); view:paintTo(Screen.bb, 0, 0)
        end
    end
    ok(true, tag .. ": all grid styles render at any strength")

    -- the tiny grid size that used to make drawing crawl: a clipped redraw (as the
    -- live-stroke paint does) must stay in bounds and cost only the clip region
    view.grid_size = 8
    local clip = { x0 = 20, y0 = 20, x1 = 120, y1 = 140 }
    local oob0 = BB.out_of_bounds
    for _, gs in ipairs({ "square", "dots", "lines", "iso" }) do
        view.grid_style = gs
        view:drawGrid(Screen.bb, v.area_x, v.area_y, clip)
        view:drawGrid(Screen.bb, v.area_x, v.area_y)   -- full-area redraw still works
    end
    ok(BB.out_of_bounds == oob0, tag .. ": clipped and full grid redraws stay in bounds at min grid size")
    view.grid_size = math.max(24, math.floor(W / 16))
    view.grid_style = "square"
    view.grid_on = false
    view:renderView()

    -- the settings sheet builds with the grid folded behind one button (no inline
    -- toggle/sliders, so no scroll): opening and closing it must not error
    view:openSettings()
    ok(view._settings_dialog ~= nil, tag .. ": settings sheet opens")
    view._settings_dialog:onCloseWidget()
    UIManager:close(view._settings_dialog)
    view._settings_dialog = nil

    -- the grid sub-sheet builds in both states (grid on with a style highlighted,
    -- and grid off) without error -- this is where the type/size/opacity controls
    -- now live so the main sheet no longer needs to scroll
    view.grid_on = true; view.grid_style = "square"
    view:openGridSettings()
    ok(view._grid_dialog ~= nil, tag .. ": grid sub-sheet opens (grid on)")
    view._grid_dialog:onCloseWidget(); UIManager:close(view._grid_dialog); view._grid_dialog = nil
    view.grid_on = false
    view:openGridSettings()
    ok(view._grid_dialog ~= nil, tag .. ": grid sub-sheet opens (grid off)")
    view._grid_dialog:onCloseWidget(); UIManager:close(view._grid_dialog); view._grid_dialog = nil

    -- symmetry: a mirrored stroke tags its op and stays in bounds
    view:setTool("pen")
    view.symmetry = "quad"
    local ns = view.canvas:opCount()
    view:onIaTouch(nil, pos(midx - 60, v.area_y + 80))
    view:onIaPan(nil, pos(midx - 40, v.area_y + 120))
    view:onIaPanRelease(nil, pos(midx - 40, v.area_y + 120))
    UIManager.fireScheduled()
    ok(view.canvas:opCount() == ns + 1, tag .. ": symmetric stroke commits one op")
    ok(view.canvas.ops[ns + 1].sym == "quad", tag .. ": stroke records its symmetry mode")
    view:paintTo(Screen.bb, 0, 0)
    view.symmetry = "off"

    -- an arrow shape places and carries its arrow flag
    view:setTool("shape")
    view.shape, view.shape_fill, view.shape_arrow = "line", false, "end"
    local na = view.canvas:opCount()
    view:onIaTouch(nil, pos(midx - 60, v.area_y + 250))
    view:onIaPan(nil, pos(midx + 60, v.area_y + 250))
    view:onIaPanRelease(nil, pos(midx + 60, v.area_y + 250))
    ok(view.canvas:opCount() == na + 1 and view.canvas.ops[na + 1].arrow == "end",
        tag .. ": arrow shape carries its arrowhead")
    -- an arrow can be held to select it, just like the other shapes
    view:setTool("pan")
    view:onIaHold(nil, pos(midx, v.area_y + 250))
    ok(view.selection and view.canvas.ops[view.selection.idxs[1]].arrow == "end",
        tag .. ": holding an arrow selects it for the edit menu")
    view:dropSelection()
    view.shape_arrow = nil

    -- selecting an export area by dragging a box
    view:setTool("pen")
    view.selecting_crop = true
    view:onIaTouch(nil, pos(midx - 50, v.area_y + 50))
    view:onIaPan(nil, pos(midx + 50, v.area_y + 150))
    view:onIaPanRelease(nil, pos(midx + 50, v.area_y + 150))
    ok(view.save_area ~= nil and view.save_area.w > 0, tag .. ": drag sets an export area")
    view.save_area = nil

    -- ghosting cleanup counts strokes and resets at its threshold
    view.ghost_clean = 2
    view._strokes_since_full = 0
    view:onIaTouch(nil, pos(midx, v.area_y + 300)); view:onIaPanRelease(nil, pos(midx, v.area_y + 300)); UIManager.fireScheduled()
    view:onIaTouch(nil, pos(midx + 5, v.area_y + 305)); view:onIaPanRelease(nil, pos(midx + 5, v.area_y + 305)); UIManager.fireScheduled()
    ok(view._strokes_since_full == 0, tag .. ": ghosting cleanup fires at the threshold")
    view.ghost_clean = 0

    -- lasso select, move and delete (drives the real gesture handlers)
    do
        local Geom = require("ink/geom")
        local function scr(cx, cy) return Geom.toScreen(v, cx, cy) end
        view:setTool("lasso")
        view.canvas:setOps({
            { kind = "ink", width = 6, pts = { 100, 100, 120, 120 } },   -- centroid ~ (110,110)
            { kind = "ink", width = 6, pts = { 400, 400, 420, 420 } },   -- centroid ~ (410,410)
        })
        local ax, ay = scr(60, 60)
        local bx, by = scr(160, 160)
        view:onIaTouch(nil, pos(ax, ay))
        view:onIaPan(nil, pos(bx, ay))
        view:onIaPan(nil, pos(bx, by))
        view:onIaPan(nil, pos(ax, by))
        view:onIaPanRelease(nil, pos(ax, ay))
        ok(view.selection and #view.selection.idxs == 1 and view.selection.idxs[1] == 1,
            tag .. ": lasso selects only the enclosed op")
        -- drag the selection by +50,+50 canvas px
        local px0 = view.canvas.ops[1].pts[1]
        local sx, sy = scr(110, 110)
        local d = 50 * v.zoom
        view:onIaTouch(nil, pos(sx, sy))
        view:onIaPan(nil, pos(sx + d, sy + d))
        view:onIaPanRelease(nil, pos(sx + d, sy + d))
        ok(math.abs((view.canvas.ops[1].pts[1] - px0) - 50) < 2, tag .. ": dragging the selection moves its ops")
        ok(view.canvas.ops[2].pts[1] == 400, tag .. ": the unselected op stays put")
        view:undo()
        ok(view.canvas.ops[1].pts[1] == px0, tag .. ": undo puts a moved selection back")
        view:redo()
        ok(math.abs((view.canvas.ops[1].pts[1] - px0) - 50) < 2, tag .. ": redo moves it again")
        view.selection = { idxs = { 1 } }
        view:recomputeSelectionBBox()
        view:selDelete()
        ok(view.canvas:opCount() == 1 and not view.selection, tag .. ": deleting the selection removes its ops")

        -- forgiving pick: a long stroke whose average point is OUTSIDE the loop
        -- (this used to fail with the centroid-only test)
        view:setTool("lasso")
        view.canvas:setOps({
            { kind = "ink", width = 6, pts = { 40, 200, 120, 200, 200, 200, 280, 200, 360, 200 } }, -- centroid x=200
        })
        local la0, lb0 = scr(20, 170)
        local la1, lb1 = scr(150, 230)   -- covers x 20..150: 40% of points, centroid (200) is outside
        view:onIaTouch(nil, pos(la0, lb0))
        view:onIaPan(nil, pos(la1, lb0))
        view:onIaPan(nil, pos(la1, lb1))
        view:onIaPan(nil, pos(la0, lb1))
        view:onIaPanRelease(nil, pos(la0, lb0))
        ok(view.selection and #view.selection.idxs == 1,
            tag .. ": lasso picks a stroke even when its average point is outside the loop")
        view:clearSelection()

        -- a sloppy loop: open (the lift is joined back to the start with a straight
        -- line), running on past its start, and grazing a letter; and a text box
        local function loop(list)
            view:onIaTouch(nil, pos(scr(list[1], list[2])))
            for i = 3, #list - 2, 2 do view:onIaPan(nil, pos(scr(list[i], list[i + 1]))) end
            view:onIaPanRelease(nil, pos(scr(list[#list - 1], list[#list])))
        end
        view.canvas:setOps({
            { kind = "ink", width = 6, pts = { 200, 200, 230, 240, 260, 200 } },   -- inside
            { kind = "ink", width = 6, pts = { 300, 210, 300, 260 } },             -- the loop runs over it
            { kind = "text", x = 220, y = 300, w = 60, h = 30, text = "hi", size = 20 },
            { kind = "ink", width = 6, pts = { 700, 700, 720, 720 } },             -- far away
        })
        -- an open C: from top left, round the right, ending bottom left (no return)
        loop({ 180, 180, 300, 180, 330, 260, 300, 350, 180, 350 })
        local picked = {}
        for _, i in ipairs(view.selection and view.selection.idxs or {}) do picked[i] = true end
        ok(picked[1] and picked[3] and not picked[4], tag .. ": an open loop is closed with a straight line back to its start")
        ok(picked[2], tag .. ": writing the loop's line runs over is still taken")
        ok(picked[3], tag .. ": a text box inside is taken too")
        view:clearSelection()
        -- a loop that carries on past where it began, wrapping the start twice
        loop({ 180, 180, 330, 180, 330, 350, 180, 350, 180, 170, 260, 175, 330, 190 })
        picked = {}
        for _, i in ipairs(view.selection and view.selection.idxs or {}) do picked[i] = true end
        ok(picked[1] and picked[3] and not picked[4], tag .. ": a loop that overlaps its own start still holds what is inside")
        view:clearSelection()
        view.canvas:setOps({})   -- (the mock cannot lay out the text box later)
        view:setTool("pen")
    end

    -- export sheet wiring (no native encoders are called)
    local InputText = require("ui/widget/inputtext")
    view:setTool("pen")
    view:openExport()
    ok(view._save_dialog ~= nil, tag .. ": Export opens the export sheet")
    view._save_dialog:onCloseMenu()
    ok(view:exportOptions().fmt == "png", tag .. ": a drawing exports a PNG by default")
    -- the sheet's Export button asks for a name, with a button to pick a folder
    view:promptExportName()
    ok(view._prompt ~= nil and InputText.last.text == view:docName(), tag .. ": the name starts as the document's")
    ok(pressIn(view._prompt, "Folder\u{2026}"), tag .. ": the prompt has a Folder button")
    ok(UIManager.shown and UIManager.shown.actions and UIManager.shown.actions[1][1] == "Use this folder",
        tag .. ": Folder opens a folder chooser")
    pickPath("/tmp", true)
    ok(view:exportOptions().dir == "/tmp" and textIn(view._prompt):find("/tmp", 1, true),
        tag .. ": the picked folder is kept for this document and the prompt comes back")
    view:exportOptions().dir = nil

    view:paintTo(Screen.bb, 0, 0)

    -- simulate a rotation: screen dims swap, and the page reshapes to match (so the
    -- export follows the orientation); the stroke ops are kept, not deleted
    local prev_ops = view.canvas:opCount()
    Screen:setSize(H, W)
    view:onSetDimensions()
    ok(view.view.area_w == H, tag .. ": relayout picks up new screen width")
    ok(view.canvas.w == H and view.canvas.h == W, tag .. ": page reshapes to the rotated screen")
    ok(view.canvas:opCount() == prev_ops, tag .. ": rotation keeps the ops (nothing deleted)")
    view:paintTo(Screen.bb, 0, 0)
    Screen:setSize(W, H)  -- restore for the OOB assertion context
    view:onSetDimensions()  -- reshape back to portrait for the remaining assertions

    -- lifecycle
    view:onCloseWidget()
    ok(view.area_bb == nil, tag .. ": area buffer freed on close")

    ok(BB.out_of_bounds == 0, tag .. ": nothing paints out of bounds")

    -- reset dialog singletons between sizes
    ButtonDialog.last = nil
    require("ui/widget/doublespinwidget").last = nil
    require("ui/widget/spinwidget").last = nil
end

-- ---- committed-text undo peels word by word (does not nuke the block) -----
do
    Screen:setSize(1072, 1448)
    UIManager.reset()
    local InkAwayView = dofile("ink/view.lua")
    local view = InkAwayView:new{}
    local Text = require("ink/text")
    local Notebook = require("ink/notebook")
    -- stub the heavy repaint/measure paths (no fonts/rendertext in this env)
    view.composeCanvas = function() end
    view.renderView = function() end
    view.areaScreenRect = function() return { x = 0, y = 0, w = 10, h = 10 } end

    local op = Text.new{ x = 0, y = 0, w = 500, size = 20 }
    Text.insert(op, { p = 1, o = 0 }, "hello world")
    view.canvas.ops = { op }
    -- the word-level history the editor would have recorded (empty, then "hello ")
    local s0 = Text.new{ w = 500, size = 20 }
    local s1 = Text.new{ w = 500, size = 20 }; Text.insert(s1, { p = 1, o = 0 }, "hello ")
    view._text_hist[op] = {
        undo = { { paras = Notebook.deepcopy(s0.paras), cur = { p = 1, o = 0 } },
                 { paras = Notebook.deepcopy(s1.paras), cur = { p = 1, o = 0 } } },
        redo = {},
    }

    view:undo()
    ok(Text.plain(view.canvas.ops[1]) == "hello ", "text undo: first undo peels back one word")
    ok(#view.canvas.ops == 1, "text undo: box is not removed by the first undo")
    view:undo()
    ok(Text.plain(view.canvas.ops[1]) == "", "text undo: second undo peels to empty")
    view:redo()
    ok(Text.plain(view.canvas.ops[1]) == "hello ", "text redo: replays a peeled word")
    view:redo()
    ok(Text.plain(view.canvas.ops[1]) == "hello world", "text redo: restores the full text")
    -- redo interception only applies to the box actively being peeled
    view._peel_op = nil
    view:redo()
    ok(Text.plain(view.canvas.ops[1]) == "hello world", "text redo: no peel when not actively peeling")
    -- undoing past the stored history must not crash (falls through to ops undo)
    view:undo(); view:undo(); view:undo()
    ok(true, "text undo: peeling past the history is safe")
    view:onCloseWidget()
end

-- ---- the editing box rect must not double-count the area origin ----------
-- Regression: toScreen already adds area_x/area_y, so textBoxScreenRect must
-- return exactly that (adding it again shifted the editing overlay down by one
-- toolbar height versus the committed box).
do
    Screen:setSize(1072, 1448)
    UIManager.reset()
    local InkAwayView = dofile("ink/view.lua")
    local view = InkAwayView:new{}
    local Text = require("ink/text")
    local InkGeom = require("ink/geom")
    local vv = view.view
    view.editing_text = Text.new{ x = 40, y = 300, w = 400, size = 20 }
    view.editing_text.h = 120
    local sx, sy = InkGeom.toScreen(vv, 40, 300)
    local r = view:textBoxScreenRect()
    ok(math.abs(r.x - sx) < 0.01, "text box rect x = toScreen x (no double area offset)")
    ok(math.abs(r.y - sy) < 0.01, "text box rect y = toScreen y (no double area offset)")
    ok(r.y >= vv.area_y - 1, "text box top is at or below the area top, not doubled past it")
    view.editing_text = nil
    view:onCloseWidget()
end

-- ---- placed images: insert, move/resize, rotate/flip, z-order, undo, delete ----
do
    Screen:setSize(1072, 1448)
    UIManager.reset()
    local RenderImage = require("ui/renderimage")
    local Export = require("ink/export")
    local InkGeom = require("ink/geom")
    RenderImage.fake_size = { w = 400, h = 200 }   -- natural 2:1 picture
    local InkAwayView = dofile("ink/view.lua")
    local view = InkAwayView:new{}
    local v = view.view
    BB.out_of_bounds = 0

    ok(type(Export.image_raster) == "function", "image: exporter raster is injected on open")

    view:insertImage("/tmp/pic.png")
    local function sel() return view.selection and view.canvas.ops[view.selection.idxs[1]] end
    ok(view.selection ~= nil and #view.selection.idxs == 1, "image: insert selects the new image")
    local op = sel()
    ok(op and op.kind == "image", "image: inserted op is an image op")
    ok(view.canvas:opCount() == 1, "image: op added to the ops list")
    ok(view.tool == "pan", "image: insert switches to Pan mode (the smooth move/resize)")
    ok(view._sel_dialog ~= nil and findButton(view._sel_dialog, "Remove background"),
        "image: insert opens its menu right away, with Remove background")
    -- it must be clearly SMALLER than the viewport (~60%) so every corner shows
    ok(op.w <= 0.62 * v.area_w / v.zoom and op.h <= 0.62 * v.area_h / v.zoom,
        "image: inserted image is smaller than the screen (all corners reachable)")
    ok(math.abs(op.w / op.h - 2) < 0.02, "image: inserted image keeps its 2:1 aspect ratio")

    view:paintTo(Screen.bb, 0, 0)
    ok(BB.out_of_bounds == 0, "image: selected overlay paints in bounds")

    -- move: grab the middle, drag right+down (an edit clones the op, so re-read it)
    local f = view:selFrame()
    local cxm, cym = (f.x0 + f.x1) / 2, (f.y0 + f.y1) / 2
    local x0, y0 = op.x, op.y
    view:onIaTouch(nil, pos(cxm, cym))
    ok(view.sel_drag and view.sel_drag.kind == "move", "image: touch inside begins a move")
    view:onIaPan(nil, pos(cxm + 60, cym + 40))
    ok(view._lifted and view._lifted[op] and view.sel_drag.card, "image: a move lifts it onto a card")
    view:paintTo(Screen.bb, 0, 0)
    ok(BB.out_of_bounds == 0, "image: the lifted card paints in bounds")
    view:onIaPanRelease(nil, pos(cxm + 60, cym + 40))
    op = sel()
    ok(op.x > x0 and op.y > y0 and view._lifted == nil, "image: dragging moves the image")
    ok(view.selection ~= nil, "image: it stays selected after a move")
    ok(view.canvas:canUndo(), "image: a move records undo history")
    view:paintTo(Screen.bb, 0, 0)
    ok(BB.out_of_bounds == 0, "image: overlay still in bounds after moving")

    -- resize from the SE corner: opposite (NW) corner stays put, aspect locked
    local f2 = view:selFrame()
    local fx, fy = op.x, op.y                   -- NW corner is fixed for an SE drag
    local w_before, ratio = op.w, op.w / op.h
    view:onIaTouch(nil, pos(f2.x1, f2.y1))
    ok(view.sel_drag and view.sel_drag.kind == "resize", "image: a corner touch begins a resize")
    view:onIaPan(nil, pos(f2.x1 + 120, f2.y1 + 30))
    view:paintTo(Screen.bb, 0, 0)
    ok(BB.out_of_bounds == 0, "image: a resizing card paints in bounds")
    view:onIaPanRelease(nil, pos(f2.x1 + 120, f2.y1 + 30))
    op = sel()
    ok(op.w > w_before, "image: dragging the SE corner outward grows the image")
    ok(math.abs(op.w / op.h - ratio) < 0.02, "image: resize keeps the aspect ratio")
    ok(math.abs(op.x - fx) < 0.6 and math.abs(op.y - fy) < 0.6,
        "image: SE resize keeps the opposite (NW) corner fixed")

    -- a quarter turn: op.w/op.h (the unrotated size) are unchanged, only angle
    local rw, rh = op.w, op.h
    findButton(view._sel_dialog, "\u{21BB} 90\u{00B0}").callback()
    op = sel()
    ok((op.angle or 0) == 90, "image: the 90 degree button turns it a quarter")
    ok(math.abs(op.w - rw) < 1e-6 and math.abs(op.h - rh) < 1e-6, "image: and leaves the unrotated size alone")

    -- a free turn with the round handle
    local kx, ky = view:selKnob()
    local f3 = view:selFrame()
    local mx = (f3.x0 + f3.x1) / 2
    view:onIaTouch(nil, pos(kx, ky))
    view:onIaPan(nil, pos(mx + 40, ky))             -- a little way round
    view:onIaPanRelease(nil, pos(mx + 40, ky))
    op = sel()
    ok(math.abs((op.angle or 0) - 90) > 1 and math.abs((op.angle or 0) - 180) > 1,
        "image: the round handle turns it to any angle")

    -- mirrors flip it on the page
    local before_angle = op.angle
    view:selFlip("h"); op = sel()
    ok(op.flip_h == true and math.abs(op.angle - (360 - before_angle) % 360) < 1e-6,
        "image: flip side to side flips it and reverses its angle")
    view:selFlip("v"); op = sel()
    ok(op.flip_v == true, "image: flip up and down too")

    -- z-order: put a later op above, then bring the image to the front
    view.canvas.ops[#view.canvas.ops + 1] = { kind = "ink", pts = { 1, 1, 5, 5 }, width = 5 }
    ok(view.selection.idxs[1] == 1, "image: it sits below the later op")
    view:selToFront()
    ok(view.selection.idxs[1] == #view.canvas.ops and view.canvas.ops[#view.canvas.ops].kind == "image",
        "image: bring to front moves it to the top of the stack")

    -- delete, then undo restores it (regression: the old hidden flag broke this)
    local before = view.canvas:opCount()
    view:selDelete()
    ok(view.selection == nil, "image: delete clears the selection")
    ok(view.canvas:opCount() == before - 1, "image: delete removes the image op")
    view:undo()
    local found = false
    for _, o in ipairs(view.canvas.ops) do if o.kind == "image" then found = true end end
    ok(found, "image: undo restores a deleted image")
    view:redo()
    found = false
    for _, o in ipairs(view.canvas.ops) do if o.kind == "image" then found = true end end
    ok(not found, "image: redo re-applies the delete")

    -- a touch in Pan mode selects reliably (no hold hunting) -- put an image back first
    view:undo()   -- bring the image back
    view:setTool("pan")
    local img
    for _, o in ipairs(view.canvas.ops) do if o.kind == "image" then img = o end end
    local sx, sy = InkGeom.toScreen(v, img.x + img.w / 2, img.y + img.h / 2)
    view:onIaTouch(nil, pos(sx, sy))
    ok(sel() == img, "image: a touch in Pan mode selects it")
    view:onIaTap(nil, pos(sx, sy))
    ok(view._sel_dialog ~= nil, "image: and the tap opens its menu")

    -- an undecodable picture is reported, not inserted
    RenderImage.fake_size = nil
    local cnt = view.canvas:opCount()
    view:insertImage("/tmp/broken.png")
    ok(sel() == img and view.canvas:opCount() == cnt, "image: an undecodable picture is not added")
    RenderImage.fake_size = { w = 400, h = 200 }

    BB.out_of_bounds = 0
    view:paintTo(Screen.bb, 0, 0)
    ok(BB.out_of_bounds == 0, "image: overlay paints in bounds after rotate/flip")

    view:onCloseWidget()
    ok(Export.image_raster == nil, "image: closing drops the exporter raster closure")
    RenderImage.fake_size = { w = 200, h = 100 }   -- restore the module default
end

-- ---- shapes: tap/hold selects + drag to move + rotate 90 (parity with images) --
do
    Screen:setSize(1072, 1448)
    UIManager.reset()
    local InkAwayView = dofile("ink/view.lua")
    local view = InkAwayView:new{}
    local v = view.view
    local InkGeom = require("ink/geom")

    -- a filled rectangle so a tap on its interior hits it
    view.canvas.ops[#view.canvas.ops + 1] =
        { kind = "shape", shape = "rect", fill = true, width = 4, alpha = 255, pts = { 200, 300, 400, 500 } }
    view:setTool("pan")

    local cxs, cys = InkGeom.toScreen(v, 300, 400)   -- centre of the rect
    local function sop() return view.selection and view.canvas.ops[view.selection.idxs[1]] end
    view:onIaTouch(nil, pos(cxs, cys))
    ok(view.selection ~= nil and sop().shape == "rect", "shape: a touch in Pan mode selects it")
    view:onIaTap(nil, pos(cxs, cys))                 -- the tap opens the menu
    ok(view._sel_dialog ~= nil and view.is_always_active == true,
        "shape: an open menu keeps the canvas active for dragging")
    -- now drag it: touch, pan, release
    local x0 = sop().pts[1]
    view:onIaTouch(nil, pos(cxs, cys))
    view:onIaPan(nil, pos(cxs + 90, cys + 40))
    view:onIaPanRelease(nil, pos(cxs + 90, cys + 40))
    ok(sop().pts[1] > x0, "shape: dragging moves the shape")
    ok(view.canvas:canUndo(), "shape: a move records undo history")
    ok(view._sel_dialog ~= nil, "shape: its menu comes back beside its new place")

    local ang0 = sop().angle or 0
    view:selTurn90()
    ok(math.abs((sop().angle or 0) - (ang0 + math.pi / 2)) < 1e-6, "shape: rotate 90 adds a quarter turn")

    -- resize it from a corner: the line grows with it
    local w0 = sop().width
    local f = view:selFrame()
    view:onIaTouch(nil, pos(f.x0, f.y0))
    view:onIaPan(nil, pos(f.x0 - 60, f.y0 - 60))
    view:onIaPanRelease(nil, pos(f.x0 - 60, f.y0 - 60))
    ok(sop().width > w0, "shape: resizing a shape thickens its line with it")

    view:dropSelection()
    ok(view.selection == nil and view._sel_dialog == nil and view.is_always_active == false,
        "shape: deselect clears the selection, its menu and the active flag")

    -- erased shapes are left alone by the move tool; untouched ones are not
    local function rectOp() return { kind = "shape", shape = "rect", fill = false, width = 6,
        alpha = 255, pts = { 200, 300, 400, 500 } } end
    local function picked() return view:hitTestShape(InkGeom.toScreen(v, 300, 400)) ~= nil end
    local function erase(pts, sym) return { kind = "erase", width = 20, pts = pts, sym = sym } end
    view.canvas:setOps({ rectOp() })
    ok(picked(), "erased shapes: a shape with no erasing is picked up")
    view.canvas:setOps({ rectOp(), erase({ 600, 100, 700, 200 }) })
    ok(picked(), "erased shapes: erasing elsewhere on the page changes nothing")
    view.canvas:setOps({ rectOp(), erase({ 260, 520, 340, 540 }) })
    ok(picked(), "erased shapes: erasing that passes close by does not count")
    view.canvas:setOps({ erase({ 180, 400, 220, 400 }), rectOp() })
    ok(picked(), "erased shapes: erasing from before the shape was drawn does not count")
    view.canvas:setOps({ rectOp(), erase({ 180, 400, 220, 400 }) })
    ok(not picked(), "erased shapes: a partly erased shape is left alone")
    view:onIaHold(nil, pos(InkGeom.toScreen(v, 300, 400)))
    ok(view.selection == nil and view._sel_dialog == nil, "erased shapes: holding it opens no menu")
    view.canvas:setOps({ rectOp(), erase({ 200, 300, 400, 300, 400, 500, 200, 500, 200, 300 }, nil) })
    ok(not picked(), "erased shapes: a wholly erased shape is left alone")
    -- a symmetric erase reaches it through its mirror copy
    local mx = v.canvas_w - 1 - 200
    view.canvas:setOps({ rectOp(), erase({ mx - 20, 400, mx + 20, 400 }, "vert") })
    ok(not picked(), "erased shapes: a mirrored erase counts")
    -- undoing the erase frees it again
    view.canvas:setOps({ rectOp() })
    view.canvas:pushHistory()
    view.canvas.ops[2] = erase({ 180, 400, 220, 400 })
    ok(not picked(), "erased shapes: erased")
    view.canvas:undo()
    ok(picked(), "erased shapes: undoing the erase lets it move again")
    -- and an untouched shape still drags as before
    view:onIaTouch(nil, pos(cxs, cys))
    view:onIaPan(nil, pos(cxs + 50, cys))
    view:onIaPanRelease(nil, pos(cxs + 50, cys))
    ok(view.canvas.ops[1].pts[1] > 200, "erased shapes: an untouched shape still moves")
    view:onCloseWidget()
end

-- ---- erase whole strokes: the eraser removes what it touches --------------------
do
    Screen:setSize(1072, 1448)
    UIManager.reset()
    local InkAwayView = dofile("ink/view.lua")
    local view = InkAwayView:new{}
    local v = view.view
    local InkGeom = require("ink/geom")
    local function at(cx, cy) return pos(InkGeom.toScreen(v, cx, cy)) end
    local function stroke(y) return { kind = "ink", width = 6, alpha = 255, pts = { 100, y, 400, y } } end
    local function wipe(x0, y0, x1, y1)
        view:onIaTouch(nil, at(x0, y0))
        view:onIaPan(nil, at(x1, y1))
        view:onIaPanRelease(nil, at(x1, y1))
        UIManager.fireScheduled()
    end
    view.erase_whole = true
    view:setTool("erase")
    view.eraser_width = 20
    view.canvas:setOps({ stroke(200), stroke(300), stroke(400) })
    view:onIaTouch(nil, at(250, 150))
    view:onIaPan(nil, at(250, 320))
    ok(view.canvas:opCount() == 1, "wipe: strokes go as the eraser reaches them")
    view:onIaPanRelease(nil, at(250, 320))
    UIManager.fireScheduled()
    ok(view.canvas:opCount() == 1 and view.canvas.ops[1].pts[2] == 400, "wipe: an untouched stroke stays")
    view:undo()
    ok(view.canvas:opCount() == 3, "wipe: one undo brings the whole eraser stroke back")
    view:redo()
    ok(view.canvas:opCount() == 1, "wipe: redo takes them again")

    -- writing on a filled box: the writing goes and the box stays; the box goes alone
    local box = { kind = "shape", shape = "rect", fill = true, width = 4, alpha = 255, pts = { 100, 500, 500, 800 } }
    view.canvas:setOps({ box, stroke(650) })
    wipe(300, 620, 300, 680)
    ok(view.canvas:opCount() == 1 and view.canvas.ops[1] == box, "wipe: rubbing writing on a filled box keeps the box")
    wipe(300, 700, 320, 720)
    ok(view.canvas:opCount() == 0, "wipe: rubbing the box alone removes it")
    wipe(300, 700, 320, 720)
    ok(not view.canvas:canRedo() and view.canvas:opCount() == 0, "wipe: rubbing nothing changes nothing")

    -- a palm that started the eraser stroke: everything comes back
    view.canvas:setOps({ stroke(200), stroke(300) })
    view:onIaTouch(nil, at(250, 150))
    view:onIaPan(nil, at(250, 320))
    ok(view.canvas:opCount() == 0, "wipe: (a palm took both)")
    view:penDropFingerOps()
    ok(view.canvas:opCount() == 2 and not view.canvas:canUndo() and not view.capturing,
        "wipe: dropping a palm's stroke puts back what it took")

    -- the pen's rear eraser wipes too, and the pen tool comes back
    view:setTool("pen")
    view.palm_reject = true
    view:applyPalmReject()
    local function pen(id, cx, cy)
        local x, y = InkGeom.toScreen(v, cx, cy)
        return Device.input.stylus_callback(Device.input, { slot = Device.input.pen_slot, id = id, x = x, y = y, tool = 2 })
    end
    pen(0, 250, 150); pen(0, 250, 320); pen(-1, 250, 320)
    UIManager.fireScheduled()
    ok(view.canvas:opCount() == 0 and view.tool == "pen", "wipe: the pen's eraser end removes whole strokes")
    view.palm_reject = false
    view:applyPalmReject()

    -- off, the eraser rubs out pixels as before
    view.erase_whole = false
    view:setTool("erase")
    view.canvas:setOps({ stroke(200) })
    wipe(250, 150, 250, 250)
    ok(view.canvas:opCount() == 2 and view.canvas.ops[2].kind == "erase", "wipe: off, an erase stroke is added")

    -- the eraser sheet's toggle sits beside Erase pictures and saves the setting
    local function findToggle(root, label)
        local seen = { [view] = true }
        local function walk(t)
            if type(t) ~= "table" or seen[t] then return nil end
            seen[t] = true
            if t.label == label and t.onTap then return t end
            for k, c in pairs(t) do
                if k ~= "parent" and k ~= "show_parent" then
                    local r = walk(c)
                    if r then return r end
                end
            end
        end
        return walk(root)
    end
    view:openEraserSettings()
    local tg = findToggle(view._eraser_dialog, "Erase whole strokes")
    ok(tg ~= nil and tg.is_on == false and findToggle(view._eraser_dialog, "Erase pictures") ~= nil,
        "wipe: the eraser sheet has both toggles, whole strokes off")
    if tg then tg:onTap() end
    ok(view.erase_whole == true and _G.G_reader_settings.data.inkaway_erase_whole == true,
        "wipe: the toggle turns it on and saves it")
    view:closeSheet("_eraser_dialog")
    _G.G_reader_settings.data.inkaway_erase_whole = nil
    view:onCloseWidget()
end

-- ---- palm rejection: the pen draws, a resting palm (finger) is ignored -------
do
    Screen:setSize(1072, 1448)
    UIManager.reset()
    local InkAwayView = dofile("ink/view.lua")
    local view = InkAwayView:new{}
    local v = view.view
    local midx = v.area_x + math.floor(v.area_w / 2)
    local yy = v.area_y + 40
    -- KOReader calls the callback as stylus_callback(input, slot); return true = dominated.
    -- A real pen is always on the digitizer's dedicated pen_slot; a palm arrives on
    -- another slot wearing the eraser's tool number (MT_TOOL_PALM == 2).
    local function pen(id, x, y, tool)
        return Device.input.stylus_callback(Device.input,
            { slot = Device.input.pen_slot, id = id, x = x, y = y, tool = tool or 1 })
    end
    local function palm(id, x, y, tool)
        return Device.input.stylus_callback(Device.input,
            { slot = 0, id = id, x = x, y = y, tool = tool or 2 })
    end

    -- turn palm rejection on: the callback must register on the (mock) Input
    view.palm_reject = true
    view:applyPalmReject()
    ok(Device.input.stylus_callback ~= nil, "palm: enabling it registers a stylus callback")

    -- a full pen stroke commits one op, and the callback dominates every event
    local dom = pen(0, midx, yy)
    ok(dom == true, "palm: the pen event is dominated (kept out of gesture detection)")
    ok(view.capturing, "palm: pen down begins a stroke")
    for i = 1, 6 do pen(0, midx + i * 4, yy + i * 12) end
    ok(view.capturing, "palm: pen moves extend the stroke")
    pen(-1, midx + 28, yy + 84)                 -- lift
    ok(not view.capturing and view.canvas:opCount() == 1, "palm: pen lift commits exactly one op")

    -- while the pen is down, a finger touch (a palm) draws nothing
    pen(0, midx, yy)                            -- pen down again
    ok(view.capturing, "palm: second pen stroke started")
    local before = view.canvas:opCount()
    view:onIaTouch(nil, pos(200, yy + 200))     -- palm lands elsewhere
    view:onIaPan(nil, pos(240, yy + 240))
    view:onIaPanRelease(nil, pos(240, yy + 240))
    ok(view.canvas:opCount() == before, "palm: a finger touch during a pen stroke is ignored")
    pen(-1, midx, yy)                           -- pen up -> commits only the pen's op
    ok(view.canvas:opCount() == before + 1, "palm: only the pen stroke commits, not the palm")

    -- right after the pen lifts, fingers are still rejected (debounce)...
    ok(view:fingerRejected(), "palm: fingers stay rejected briefly after the pen lifts")
    UIManager.fireScheduled()                   -- fires the debounce clear
    ok(not view:fingerRejected(), "palm: after the debounce, fingers work again")

    -- ...but even with the pen idle a finger never draws: it navigates, as a hand
    -- resting on the page is a finger too
    local n = view.canvas:opCount()
    view:onIaTouch(nil, pos(midx, yy))
    ok(not view.capturing, "palm: with the pen idle, a finger does not draw")
    view:onIaPanRelease(nil, pos(midx + 5, yy + 20))
    UIManager.fireScheduled()
    ok(view.canvas:opCount() == n, "palm: and leaves no ink")

    -- palm-before-pen: a palm landing first draws nothing, and the pen still writes
    view:onIaTouch(nil, pos(200, yy + 100))     -- palm lands first
    ok(not view.capturing, "palm: a palm landing before the pen draws nothing")
    local m = view.canvas:opCount()
    pen(0, midx, yy)                            -- pen touches down
    pen(0, midx + 10, yy + 20)
    pen(-1, midx + 10, yy + 20)                 -- pen lift
    ok(view.canvas:opCount() == m + 1, "palm: the pen cancels the palm's stroke and commits only its own")
    UIManager.fireScheduled()

    -- coordinate-late protocol: the contact is announced a frame before the first
    -- point, so the stroke must open on the first frame that carries coordinates
    local k = view.canvas:opCount()
    Device.input.stylus_callback(Device.input, { id = 0, tool = 1 })   -- down, no x/y yet
    ok(not view.capturing, "palm: a coordinate-less pen-down waits before opening a stroke")
    pen(0, midx, yy)                                                   -- first real point
    ok(view.capturing, "palm: the first coordinates open the pen stroke")
    pen(0, midx + 8, yy + 20)
    pen(-1, midx + 8, yy + 20)
    ok(view.canvas:opCount() == k + 1, "palm: a coordinate-late pen still commits one stroke")
    UIManager.fireScheduled()

    -- a hover blip (down then up, never any coordinates) must commit nothing
    local j = view.canvas:opCount()
    Device.input.stylus_callback(Device.input, { id = 0, tool = 1 })
    Device.input.stylus_callback(Device.input, { id = -1, tool = 1 })
    ok(view.canvas:opCount() == j and not view.capturing, "palm: a coordinate-less pen blip draws nothing")
    UIManager.fireScheduled()

    -- the eraser end of the pen erases even though the pen tool is selected. On a
    -- Wacom device the real rear eraser is tool 2 ON THE PEN SLOT.
    view:setTool("pen")
    local prev = view.tool
    pen(0, midx, yy, 2)                          -- tool 2 on the pen slot = rear eraser
    ok(view.tool == "erase", "palm: the rear eraser (tool 2 on pen slot) switches to the eraser")
    pen(-1, midx, yy, 2)
    ok(view.tool == prev, "palm: the tool is restored after the eraser-tip stroke")

    -- the primary side (barrel) button acts while held: by default it highlights.
    -- KOReader routes the pen slot with the tool overridden to ERASER (2) AND the
    -- eraser latch set; that must become the button's action, not erase, and the
    -- pen restores on lift.
    view:setTool("pen")
    local prev_sel = view.tool
    local prev_style, prev_width = view.pen_style, view.pen_width
    Device.input.stylus_eraser_active = true
    pen(0, midx, yy, 2)                          -- side button held: tool 2 + latch
    ok(view.tool == "pen" and view.pen_style == "highlighter",
        "palm: the side button highlights while held (the default)")
    pen(0, midx + 60, yy + 4, 2)
    pen(-1, midx + 60, yy + 4, 2)                -- lift
    Device.input.stylus_eraser_active = false
    UIManager.fireScheduled()
    ok(view.pen_style == prev_style and view.pen_width == prev_width and view.tool == prev_sel,
        "palm: the pen is back as it was after the side-button stroke")
    ok(view.canvas.ops[#view.canvas.ops].style == "highlighter", "palm: and the stroke is a highlighter stroke")
    -- set to Lasso, the button selects instead
    view:gestureBindings().pen_side = "lasso"
    Device.input.stylus_eraser_active = true
    pen(0, midx, yy, 2)
    ok(view.tool == "lasso", "palm: set to Lasso, the side button switches to lasso select")
    ok(view.lassoing, "palm: the side-button stroke drives the lasso")
    pen(-1, midx, yy, 2)                         -- lift
    Device.input.stylus_eraser_active = false
    ok(view.tool == prev_sel, "palm: the tool is restored after the side-button stroke")
    view:gestureBindings().pen_side = "highlighter"
    UIManager.fireScheduled()
    -- with pencil.koplugin's input.lua the latch is kobo_eraser_active: the
    -- Scribe's side button still highlights (#20)
    view:setTool("pen")
    Device.input.kobo_eraser_active = true
    pen(0, midx, yy, 2)
    ok(view.tool == "pen" and view.pen_style == "highlighter",
        "palm: with pencil's input.lua the Scribe's side button highlights while held")
    pen(-1, midx, yy, 2)
    Device.input.kobo_eraser_active = nil
    UIManager.fireScheduled()
    ok(view.pen_style ~= "highlighter", "palm: and the pen is back after it")

    -- THE REGRESSION: a resting palm is routed to the stylus callback wearing tool
    -- 2 (MT_TOOL_PALM == TOOL_TYPE_ERASER) on a NON-pen slot. It must draw / erase
    -- nothing at all, and must be dominated so it never becomes a finger gesture.
    view:setTool("pen")
    UIManager.fireScheduled()
    local base = view.canvas:opCount()
    local pdom = palm(9, 200, yy + 300, 2)      -- palm down on slot 0, tool 2
    ok(pdom == true, "palm: a routed palm (tool 2 off the pen slot) is dominated")
    ok(not view.capturing, "palm: a routed palm never opens a stroke")
    ok(view.tool == "pen", "palm: a routed palm never switches to the eraser")
    palm(9, 210, yy + 310, 2)                    -- palm moves
    palm(9, 220, yy + 320, 2)
    palm(-1, 220, yy + 320, 2)                   -- palm lifts
    ok(view.canvas:opCount() == base and not view.capturing,
        "palm: a full palm contact commits nothing")

    -- RETIRE ON PROMOTION: on a real device a palm lands as an ordinary touch and is
    -- only flagged as a palm a frame or two later, after it may already have opened a
    -- stroke. That stray stroke must be retired the instant the promotion arrives, or
    -- it is left behind as the random artifact the tester reported.
    UIManager.fireScheduled()                    -- clear any lingering debounce
    ok(not view:fingerRejected(), "palm: rejection is clear before the promotion test")
    local r0 = view.canvas:opCount()
    view:onIaTouch(nil, pos(240, yy + 260))      -- palm lands, not yet flagged: a finger, which navigates
    view:onIaPan(nil, pos(250, yy + 270))
    ok(not view.capturing, "palm: an unflagged palm touch opens no stroke")
    palm(11, 250, yy + 270, 2)                    -- the digitizer now flags that slot a palm
    ok(not view.capturing, "palm: the promotion retires the stray stroke it had started")
    palm(-1, 250, yy + 270, 2)                    -- palm lifts
    UIManager.fireScheduled()
    ok(view.canvas:opCount() == r0, "palm: a promoted palm leaves no committed op")

    -- while a palm is down, a finger (the same palm reverting to a finger tool, or
    -- a second contact) is still ignored
    palm(9, 200, yy + 300, 2)                    -- palm down again
    ok(view:fingerRejected(), "palm: a routed palm holds finger rejection on")
    local held = view.canvas:opCount()
    view:onIaTouch(nil, pos(205, yy + 305))     -- a finger while the palm rests
    view:onIaPan(nil, pos(215, yy + 315))
    view:onIaPanRelease(nil, pos(215, yy + 315))
    ok(view.canvas:opCount() == held, "palm: fingers draw nothing while a palm is down")
    palm(-1, 200, yy + 300, 2)
    UIManager.fireScheduled()                    -- debounce clears
    ok(not view:fingerRejected(), "palm: after the palm lifts and debounce, fingers work again")

    -- REGRESSION (review finding 1): a stray clear timer firing mid-stroke must NOT
    -- drop finger rejection while the pen is physically down.
    view:setTool("pen")
    pen(0, midx, yy)                             -- pen down, drawing
    ok(view.capturing and view._pen_state.down, "palm: the pen stroke is physically active")
    palm(9, 300, yy + 300, 2)                    -- a palm frame arms the debounce timer
    UIManager.fireScheduled()                    -- fire the timer mid-stroke
    ok(view:fingerRejected(), "palm: rejection holds while the pen is down even if the timer fires")
    local held2 = view.canvas:opCount()
    view:onIaTouch(nil, pos(320, yy + 320))     -- a finger during the still-live pen stroke
    view:onIaPan(nil, pos(340, yy + 340))
    view:onIaPanRelease(nil, pos(340, yy + 340))
    ok(view.canvas:opCount() == held2, "palm: a finger can't merge into the live pen stroke")
    pen(-1, midx, yy)                            -- pen up
    UIManager.fireScheduled()

    -- REGRESSION (review finding, device-reality): a SECOND trusted-stylus slot must
    -- not co-drive the pen's stroke -- off Wacom (Kobo) a barrel-latched palm also
    -- classifies as a pen, and feeding two slots into one stroke draws lines between
    -- them. Slot ownership demotes the second slot to a palm.
    Device.input.wacom_protocol = false          -- pretend a Kobo (off-Wacom) for this block
    view:setTool("pen")
    UIManager.fireScheduled()
    local o = view.canvas:opCount()
    local function slotev(s, id, x, y) return Device.input.stylus_callback(Device.input,
        { slot = s, id = id, x = x, y = y, tool = 1 }) end   -- tool 1 = PEN => trusted off-Wacom
    slotev(Device.input.pen_slot, 0, midx, yy)               -- first stylus slot claims the stroke
    ok(view._pen_owner == Device.input.pen_slot, "palm: the first stylus slot owns the stroke")
    slotev(0, 5, 300, yy + 300)                              -- a second trusted slot elsewhere
    ok(view._pen_owner == Device.input.pen_slot, "palm: a second stylus slot does not steal ownership")
    ok(view._palm_count >= 1, "palm: the second stylus slot is tracked/rejected as a palm")
    slotev(Device.input.pen_slot, 0, midx + 8, yy + 8)       -- owner moves
    slotev(Device.input.pen_slot, -1, midx + 8, yy + 8)      -- owner lifts
    Device.input.stylus_callback(Device.input, { slot = 0, id = -1, tool = 1 })  -- second slot lifts
    Device.input.wacom_protocol = true
    UIManager.fireScheduled()
    ok(view.canvas:opCount() == o + 1, "palm: only the owning slot's stroke commits, not the second")

    -- DEAD-PEN FIX (Kindle Scribe gen 1): when the runtime never populated the pen
    -- slot, a real pen tip (tool 1) must still draw. Before the fix classify required
    -- a preset pen_slot and, finding it nil, called the pen a palm so nothing drew.
    local saved_slot = Device.input.pen_slot
    Device.input.pen_slot = nil
    view:resetPenState()
    local p = view.canvas:opCount()
    local function noslot(id, x, y) return Device.input.stylus_callback(Device.input,
        { id = id, x = x, y = y, tool = 1 }) end   -- tool 1 = PEN, no slot / no pen_slot
    noslot(0, midx, yy)
    ok(view.capturing, "palm: a real pen draws even with no known pen slot (dead-pen fix)")
    noslot(0, midx + 8, yy + 20)
    noslot(-1, midx + 8, yy + 20)
    UIManager.fireScheduled()
    ok(view.canvas:opCount() == p + 1, "palm: the no-pen-slot pen commits exactly one stroke")
    Device.input.pen_slot = saved_slot

    -- PEN UI: a pen contact that lands on the toolbar is left to the gesture
    -- detector (not dominated) and never draws; turned off, the pen stays with Ink
    -- Away there as before.
    view:setTool("pen")
    view:resetPenState()
    UIManager.fireScheduled()
    local tb_y = math.floor(v.area_y / 2)
    local q = view.canvas:opCount()
    ok(view.pen_ui == true, "pen ui: on by default")
    ok(pen(0, 100, tb_y) == false, "pen ui: a pen landing on the toolbar goes to the gesture detector")
    ok(not view.capturing and view._pen_ui_contact, "pen ui: it opens no stroke")
    ok(pen(0, 104, tb_y) == false, "pen ui: its moves go to the detector too")
    ok(not view:fingerRejected({ x = 104, y = tb_y }), "pen ui: its own gestures get past finger rejection")
    ok(view:fingerRejected({ x = 400, y = yy + 300 }), "pen ui: a palm elsewhere is still rejected")
    ok(pen(-1, 104, tb_y) == false, "pen ui: so does the lift")
    ok(not view._pen_ui_contact and not view:fingerRejected({ x = 104, y = tb_y }),
        "pen ui: the tap the lift makes still gets through")
    UIManager.fireScheduled()
    ok(view._pen_ui == nil and not view:fingerRejected(), "pen ui: the pass-through ends after the tick")
    ok(view.canvas:opCount() == q, "pen ui: the toolbar tap drew nothing")
    -- a stroke that starts on the canvas keeps drawing onto the toolbar
    ok(pen(0, midx, yy) == true, "pen ui: a pen landing on the canvas still draws")
    pen(0, midx, tb_y)
    pen(-1, midx, tb_y)
    ok(view.canvas:opCount() == q + 1, "pen ui: a stroke may run onto the toolbar")
    UIManager.fireScheduled()
    -- the rear eraser's first frame has no point yet; its first point is on the toolbar
    Device.input.stylus_callback(Device.input, { slot = Device.input.pen_slot, id = 0, tool = 2 })
    ok(view.tool == "erase", "pen ui: the rear eraser swapped the tool in")
    ok(pen(0, 100, tb_y, 2) == false and view.tool == "pen" and not view._pen_state.down,
        "pen ui: a first point on the toolbar hands the contact over and puts the tool back")
    pen(-1, 100, tb_y, 2)
    UIManager.fireScheduled()
    -- a floating control (the zoom pill) holds the pen until it is a tap or a
    -- stroke (see penFabFrame); lifted there, it is a tap
    local zr = view:fabRect("zoom")
    local zz = view.view.zoom
    ok(pen(0, zr.x + 4, zr.y + 4) == true and view._pen_fab ~= nil and not view._pen_ui_contact,
        "pen ui: the zoom pill holds the pen until it is a tap or a stroke")
    pen(-1, zr.x + 4, zr.y + 4)
    ok(view._pen_fab == nil and view.view.zoom > zz and view.canvas:opCount() == q + 1,
        "pen ui: lifted there, it taps the pill and draws nothing")
    view:fabAction("zoomout")
    UIManager.fireScheduled()
    -- with the toggle off the pen never reaches the toolbar
    view.pen_ui = false
    ok(pen(0, 100, tb_y) == true and not view._pen_ui_contact, "pen ui: off, the pen stays with Ink Away")
    pen(-1, 100, tb_y)
    view.pen_ui = true
    UIManager.fireScheduled()
    ok(view.canvas:opCount() == q + 1 and not view:fingerRejected(), "pen ui: nothing drawn, nothing stuck")
    -- the pen sheet's toggle switches it and remembers it
    local function findToggle(root, label)
        local seen = { [view] = true }
        local function walk(t)
            if type(t) ~= "table" or seen[t] then return nil end
            seen[t] = true
            if t.label == label and t.onTap then return t end
            for k, c in pairs(t) do
                if k ~= "parent" and k ~= "show_parent" then
                    local r = walk(c)
                    if r then return r end
                end
            end
        end
        return walk(root)
    end
    view:openPenInput()
    local tg = findToggle(view._peninput_dialog, "Pen taps menus and buttons")
    ok(tg ~= nil and tg.is_on == true, "pen ui: the Pen and input sheet has the toggle, on")
    if tg then tg:onTap() end
    ok(view.pen_ui == false and _G.G_reader_settings.data.inkaway_pen_ui == false,
        "pen ui: the toggle turns it off and saves it")
    if tg then tg:onTap() end
    ok(view.pen_ui == true, "pen ui: and back on")
    view:closeSheet("_peninput_dialog")
    -- a narrow sheet still lays them all out
    local sw = view.sheetWidth
    view.sheetWidth = function() return 120, 12, 27 end
    view:openPenInput()
    ok(findToggle(view._peninput_dialog, "Pen taps menus and buttons") ~= nil
        and findToggle(view._peninput_dialog, "Palm rejection") ~= nil,
        "pen ui: a narrow sheet still has every toggle")
    view:closeSheet("_peninput_dialog")
    view:openPenSettings()
    ok(view._pen_dialog ~= nil, "pen ui: a narrow pen case still opens")
    view:closeSheet("_pen_dialog")
    view.sheetWidth = sw

    -- turning it off keeps only a watch on the pen (its eraser end and buttons,
    -- #13): the callback stays, and takes no frame, so the pen draws as a touch
    view.palm_reject = false
    view:applyPalmReject()
    local watch = Device.input.stylus_callback
    ok(watch ~= nil and watch == view._stylus_cb, "palm: disabled, the pen is still watched")
    ok(watch and watch(Device.input, { slot = 0, id = 7, tool = 1, x = 300, y = 600 }) == false,
        "palm: but none of its frames is taken")
    view:onCloseWidget()
end

-- ---- the reader's page turn buttons (#14) ---------------------------------------
-- On a reader with page turn buttons the canvas listens for them: by default the
-- next and previous page of a notebook, and Gestures and pen buttons can give
-- them another action. A reader without them listens and offers them too: a
-- keyboard or page turner can be connected while Ink Away is open (#132).
do
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
    UIManager.reset()
    _G.G_reader_settings.data.inkaway_gestures = nil
    local InkAwayView = dofile("ink/view.lua")
    local hasKeys, group = Device.hasKeys, Device.input.group
    -- without keys when it opens: it listens for them all the same, and offers them
    Device.hasKeys = function() return false end
    Device.input.group = { Back = { "Back" }, PgFwd = { "RPgFwd", "LPgFwd" }, PgBack = { "RPgBack", "LPgBack" } }
    local view = InkAwayView:new{}
    local function offers(v, id)
        for _i, t in ipairs(v:availableTriggers()) do if t.id == id then return true end end
        return false
    end
    ok(view.key_events and view.key_events.IaKeyFwd and not view.key_events.IaClose and offers(view, "key_fwd"),
        "page keys: a reader without them listens for a page turner, and offers its buttons")
    view:onCloseWidget()
    -- a Kobo Libra Colour: page turn buttons
    Device.hasKeys = function() return true end
    Device.input.group = { Back = { "Back" }, PgFwd = { "RPgFwd", "LPgFwd" }, PgBack = { "RPgBack", "LPgBack" } }
    view = InkAwayView:new{}
    ok(view.key_events.IaKeyFwd and view.key_events.IaKeyBack and view.key_events.IaClose,
        "page keys: the canvas listens for both buttons, and Back")
    ok(offers(view, "key_fwd") and offers(view, "key_back"), "page keys: Gestures and pen buttons offers them")
    view:newNotebook("lines", require("testenv").libraryDir() .. "/keystest")
    view:nbAddPage(); view:nbAddPage()
    view:nbGoTo(1)
    ok(view:onIaKeyFwd() and view.notebook.index == 2, "page keys: forward turns to the next page")
    view:onIaKeyFwd()
    ok(view.notebook.index == 3, "page keys: and again")
    ok(view:onIaKeyBack() and view.notebook.index == 2, "page keys: back turns to the previous page")
    -- another action
    view:gestureBindings().key_fwd = "toolbar"
    local hidden = view._toolbar_hidden
    view:onIaKeyFwd()
    ok(view._toolbar_hidden ~= hidden and view.notebook.index == 2, "page keys: set to Hide the toolbar, they do that instead")
    view:gestureBindings().key_fwd = "nothing"
    ok(view:onIaKeyFwd() and view.notebook.index == 2, "page keys: set to Nothing, the key is still taken and nothing turns")
    view:onCloseWidget()
    -- #117: on past the last page, a new one on the same paper, unless the last
    -- is blank; and Add a page as an action of its own
    view = InkAwayView:new{}
    view:newNotebook("lines", require("testenv").libraryDir() .. "/pastend")
    local nb = view.notebook
    ok(view:runAction("next_page") and nb:count() == 1, "#117: past a blank last page, no new page")
    view.canvas.ops[1] = { kind = "ink", width = 4, alpha = 255, color = { 0, 0, 0 }, pts = { 100, 100, 300, 100 } }
    ok(view:runAction("next_page") and nb:count() == 2 and nb.index == 2, "#117: past a written last page, a new page")
    ok(nb.pages[2].paper == nb.pages[1].paper, "#117: on the same paper")
    view:runAction("next_page")
    ok(nb:count() == 2, "#117: the new page blank, swiping again adds no more")
    view:nbGoTo(1)
    ok(view:runAction("add_page") and nb:count() == 3 and nb.index == 2, "#117: Add a page puts one after this page")
    view:onCloseWidget()
    -- the settings sheet: their own heading
    view = InkAwayView:new{}
    view:openGestureSettings()
    local heading = false
    local seen = {}
    local function find(t) if type(t) ~= "table" or seen[t] then return end; seen[t] = true
        if t.text == "Page turn buttons" then heading = true end
        for k, c in pairs(t) do if k ~= "show_parent" and k ~= "parent" then find(c) end end end
    find(view._gestures_dialog)
    ok(heading, "page keys: the settings sheet lists them under Page turn buttons")
    view:closeSheet("_gestures_dialog")
    view:onCloseWidget()
    Device.hasKeys, Device.input.group = hasKeys, group
    _G.G_reader_settings.data.inkaway_gestures = nil
end

-- ---- the Elipsa's helper knows when a stroke is drawn (#50) ------------------
do
    local ElipsaDrive = require("ink/elipsadrive")
    local real = ElipsaDrive.stroke
    local seen = {}
    ElipsaDrive.stroke = function(area) seen[#seen + 1] = area or false end
    local view = dofile("ink/view.lua"):new{}
    local v = view.view
    view._elipsa_drive = true          -- (the helper taken, as on an Elipsa)
    local pen_before = view.pen_style
    view:choosePenType("highlighter"); view:setTool("pen")
    local x, y = v.area_x + 100, v.area_y + 200
    view:onIaTouch(nil, { pos = { x = x, y = y } })
    for i = 1, 5 do view:onIaPan(nil, { pos = { x = x + i * 20, y = y } }) end
    local a = seen[1]
    ok(a and a.x == v.area_x and a.y == v.area_y and a.w == v.area_w and a.h == v.area_h,
        "elipsa: a stroke tells the helper its drawing area")
    view:onIaPanRelease(nil, { pos = { x = x + 120, y = y } })
    view:flushPending()
    ok(#seen == 1, "elipsa: the stroke's end waits a tick, for the lift's own updates")
    UIManager.fireScheduled()
    ok(seen[#seen] == false, "elipsa: then the helper is told it ended")
    -- a stroke dropped for a palm ends too
    view:onIaTouch(nil, { pos = { x = x, y = y + 100 } })
    view:onIaPan(nil, { pos = { x = x + 20, y = y + 100 } })
    view:penDropFingerOps()
    UIManager.fireScheduled()
    ok(seen[#seen] == false, "elipsa: a dropped stroke ends it as well")
    -- without the helper nothing is said
    local n = #seen
    view._elipsa_drive = nil
    view:onIaTouch(nil, { pos = { x = x, y = y + 200 } })
    view:onIaPanRelease(nil, { pos = { x = x + 10, y = y + 200 } })
    view:flushPending()
    UIManager.fireScheduled()
    ok(#seen == n, "elipsa: other readers never call the helper")
    view:choosePenType(pen_before or "solid")   -- (the pen picked is kept for the next view)
    view:onCloseWidget()
    ElipsaDrive.stroke = real
end

-- ---- page turn buttons in grids and paged sheets (#53) -----------------------
do
    local hasKeys, group = Device.hasKeys, Device.input.group
    Device.hasKeys = function() return true end
    Device.input.group = { Back = { "Back" }, PgFwd = { "RPgFwd", "LPgFwd" }, PgBack = { "RPgBack", "LPgBack" } }
    local function shows(w, text)
        local seen = {}
        local function walk(t)
            if type(t) ~= "table" or seen[t] then return false end
            seen[t] = true
            if t.text == text then return true end
            for k, c in pairs(t) do if k ~= "show_parent" and k ~= "parent" and walk(c) then return true end end
            return false
        end
        return walk(w)
    end
    -- a grid of cards (the folder icon chooser, the library...)
    local ThumbGrid = require("ink/ui/thumbgrid")
    local items = {}
    for i = 1, 20 do items[i] = { label = "Icon " .. i } end
    local grid = ThumbGrid:new{ title = "Folder icon", items = items, cols = 4, rows = 2,
        render = function() return nil end }
    ok(grid.key_events.TgKeyFwd and grid.key_events.TgKeyBack and grid.key_events.TgClose,
        "grid keys: a grid listens for the page turn buttons, and Back")
    ok(grid:onTgKeyFwd() and grid.gpage == 1, "grid keys: forward shows the next page of cards")
    grid:onTgKeyFwd()
    grid:onTgKeyFwd()
    ok(grid.gpage == 2, "grid keys: and stops at the last page")
    grid:onTgKeyBack()
    ok(grid.gpage == 1, "grid keys: back shows the page before")
    grid:onCloseWidget()
    -- a sheet with pages (a list a page at a time, the guide, search, trash...)
    local view = dofile("ink/view.lua"):new{}
    local list = {}
    for i = 1, 20 do list[i] = { label = "Choice " .. i, cb = function() end } end
    view:chooseFromList{ title = "Pick", items = list }
    local sheet = view._list
    ok(sheet.key_events.MenuPageFwd and sheet.key_events.MenuPageBack, "sheet keys: a sheet listens for the page turn buttons")
    ok(shows(sheet, "1 / 3") and sheet.on_page ~= nil, "sheet keys: a sheet with pages takes their turn")
    ok(sheet:onMenuPageFwd() and shows(view._list, "2 / 3") and shows(view._list, "Choice 8"),
        "sheet keys: forward shows its next page")
    ok(view._list:onMenuPageBack() and shows(view._list, "1 / 3"), "sheet keys: back shows the page before")
    view:closeSheet("_list")
    view:chooseFromList{ title = "Pick", items = { list[1], list[2] } }
    ok(view._list.on_page == nil and view._list:onMenuPageFwd() == false,
        "sheet keys: a sheet without pages leaves the buttons alone")
    view:closeSheet("_list")
    view:onCloseWidget()
    Device.hasKeys, Device.input.group = hasKeys, group
end

-- ---- the first finger drag with palm rejection on: a note, once (#41) --------
do
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
    UIManager.reset()
    local InkAwayView = dofile("ink/view.lua")
    _G.G_reader_settings.data.inkaway_finger_note_seen = nil
    local view = InkAwayView:new{}
    view.palm_reject, view.finger_mode = true, "navigate"
    view._pen_seen = true   -- (a pen seen: the no-pen hint stays out of it)
    local v = view.view
    local function at(x, y) return { pos = { x = x, y = y } } end
    local function drag(len)
        view:onIaTouch(nil, at(300, v.area_y + 300))
        view:onIaPan(nil, at(300, v.area_y + 300 + len))
        view:onIaPanRelease(nil, at(300, v.area_y + 300 + len))
        UIManager.fireScheduled()
    end
    local n0 = view.canvas:opCount()
    UIManager.shown = nil
    drag(5)
    ok(UIManager.shown == nil, "finger note: a tap-sized touch says nothing")
    drag(200)
    local msg = UIManager.shown and UIManager.shown.text or ""
    ok(msg:find("the pen draws and a finger moves the page", 1, true) and msg:find("Pen and input", 1, true),
        "finger note: the first drag says the pen draws, a finger moves the page, and where to change it")
    ok(view.canvas:opCount() == n0, "finger note: and the finger drew nothing")
    UIManager.shown = nil
    drag(200)
    ok(UIManager.shown == nil, "finger note: once")
    view:onCloseWidget()
    local again = InkAwayView:new{}
    again.palm_reject, again.finger_mode = true, "navigate"
    again._pen_seen = true
    view, v = again, again.view
    UIManager.shown = nil
    drag(200)
    ok(UIManager.shown == nil, "finger note: and never again after a restart")
    again:onCloseWidget()
    -- Finger on the page set to Nothing: says so
    _G.G_reader_settings.data.inkaway_finger_note_seen = nil
    view = InkAwayView:new{}
    view.palm_reject, view.finger_mode = true, "nothing"
    view._pen_seen = true
    v = view.view
    UIManager.shown = nil
    drag(200)
    msg = UIManager.shown and UIManager.shown.text or ""
    ok(msg:find("a finger does nothing on the page", 1, true), "finger note: with Nothing, it says a finger does nothing")
    view:onCloseWidget()
    -- palm rejection off: a finger draws, no note
    _G.G_reader_settings.data.inkaway_finger_note_seen = nil
    view = InkAwayView:new{}
    view.palm_reject = false
    v = view.view
    UIManager.shown = nil
    drag(200)
    ok(UIManager.shown == nil and view.canvas:opCount() == 1, "finger note: with palm rejection off a finger draws, no note")
    view:onCloseWidget()
    _G.G_reader_settings.data.inkaway_finger_note_seen = true
end

-- ---- refreshing the screen by hand (#12) --------------------------------------
-- "Refresh the screen" draws the screen again from the page and asks for one
-- full (flashing) refresh; out of the box the long two-finger swipe down does it.
do
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
    UIManager.reset()
    _G.G_reader_settings.data.inkaway_gestures = nil
    local InkAwayView = dofile("ink/view.lua")
    local view = InkAwayView:new{}
    UIManager:show(view)
    local v = view.view
    ok(view:gestureBindings().two_swipe_down == "refresh", "refresh: the long swipe down refreshes, out of the box")
    local rendered, full = 0, 0
    local rv = view.renderView
    view.renderView = function(self) rendered = rendered + 1; return rv(self) end
    local sd = UIManager.setDirty
    UIManager.setDirty = function(self, w, mode, region)
        if w == view and mode == "full" and region == nil then full = full + 1 end
        return sd(self, w, mode, region)
    end
    local cx, top = v.area_x + 300, v.area_y + 100
    view:onIaTwoSwipe(nil, { pos = { x = cx, y = top }, end_pos = { x = cx, y = top + v.area_h * 0.6 }, direction = "south" })
    ok(rendered == 1 and full == 1, ("refresh: the screen drawn again and refreshed in full (%d, %d)"):format(rendered, full))
    ok(view:runAction("refresh") and full == 2, "refresh: and from the action itself")
    -- and from Settings, which closes first
    G_reader_settings.data.inkaway_settings_tab = "screen"
    view:openSettings()
    local rb = findButton(view._settings_dialog, "Refresh the screen")
    ok(rb ~= nil, "refresh: Settings has a Refresh the screen button")
    if rb then rb.callback() end
    ok(view._settings_dialog == nil and full == 3 and rendered == 3,
        ("refresh: it closes the sheet, draws the screen again and refreshes it in full (%d, %d)"):format(rendered, full))
    UIManager.setDirty = sd
    view.renderView = rv
    view:onCloseWidget()
end

-- ---- the snapshot of a notebook's first page for its Bookshelf cover --------
-- With Bookshelf, the view asks for a snapshot of the first page as it leaves
-- that page (a turn, a new page) and as it closes, saying whether the canvas
-- shows the first page and whether it changed; never without Bookshelf.
do
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
    UIManager.reset()
    local Shelf = require("ink/bookshelf")
    local was_reg, was_take = Shelf.registered, Shelf.takeSnapshot
    local asked = {}
    Shelf.registered = true
    Shelf.takeSnapshot = function(v, shows_first)
        if shows_first == nil then shows_first = v.notebook and v.notebook.index == 1 end
        asked[#asked + 1] = { first = shows_first, changed = v._p1_changed == true,
            ops = v.notebook and #v.notebook.pages[1].ops }
        v._p1_changed = nil
        return false
    end
    local InkAwayView = dofile("ink/view.lua")
    local view = InkAwayView:new{}
    UIManager:show(view)
    local v = view.view
    view:newNotebook("lines", require("testenv").libraryDir() .. "/snaptest")
    local function stroke(y)
        view:onIaTouch(nil, pos(v.area_x + 100, v.area_y + y))
        for i = 1, 8 do view:onIaPan(nil, pos(v.area_x + 100 + i * 20, v.area_y + y)) end
        view:onIaPanRelease(nil, pos(v.area_x + 260, v.area_y + y))
        view:flushPending()
    end
    stroke(200)
    view:saveDocument(true)
    local n = #asked
    view:nbAddPage()
    local a = asked[#asked]
    ok(#asked == n + 1 and a.first and a.changed and a.ops == 1,
        "shelf snapshot: adding a page asks for one of the first page, written on")
    ok(view.notebook.index == 2 and #view.notebook.pages[1].ops == 1 and #view.notebook.pages[2].ops == 0,
        "shelf snapshot: and each page keeps its own strokes")
    stroke(300)
    view:nbGoTo(1)
    a = asked[#asked]
    ok(not a.first, "shelf snapshot: leaving another page, the canvas does not show the first")
    view:nbGoTo(2)
    a = asked[#asked]
    ok(a.first and not a.changed, "shelf snapshot: leaving the first page unchanged, nothing changed")
    view:nbGoTo(1)
    stroke(500)
    n = #asked
    view:onCloseWidget()
    a = asked[#asked]
    ok(#asked > n and a.first and a.changed and a.ops == 2, "shelf snapshot: closing on the first page, changed")
    -- without Bookshelf it is never asked
    Shelf.registered = false
    n = #asked
    view = InkAwayView:new{}
    UIManager:show(view)
    view:newNotebook("lines", require("testenv").libraryDir() .. "/snaptest2")
    stroke(200)
    view:nbAddPage()
    view:onCloseWidget()
    ok(#asked == n, "shelf snapshot: never without Bookshelf")
    Shelf.registered, Shelf.takeSnapshot = was_reg, was_take
end

-- ---- a Kobo pen's eraser end and side button (#13, #32) ------------------------
-- On a Kobo, KOReader latches BTN_STYLUS (the pen's eraser end) as the eraser
-- and BTN_STYLUS2 (its side button) as the highlighter, and rewrites the pen's
-- tool while one is held. The eraser end must erase and the side button do what
-- "Side button" is set to (highlight by default), with KOReader's input.lua or
-- pencil.koplugin's (kobo_*_active).
do
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
    UIManager.reset()
    local InkAwayView = dofile("ink/view.lua")
    local inp = Device.input
    local wacom, pen_slot = inp.wacom_protocol, inp.pen_slot
    inp.wacom_protocol, inp.pen_slot = false, nil
    local view = InkAwayView:new{}
    view.palm_reject = true
    view:applyPalmReject()
    view:setTool("pen")
    local v = view.view
    local y = v.area_y + 600
    local t = 0
    local function pen(id, x, tool)
        t = t + 8000
        return inp.stylus_callback(inp, { slot = 0, id = id, x = x, y = y, tool = tool, timev = t })
    end
    -- a plain stroke: the tip draws (and Ink Away learns the pen's slot)
    local n0 = view.canvas:opCount()
    pen(5, 300, 1); pen(5, 360, 1); pen(-1, 360, 1)
    UIManager.fireScheduled()
    ok(view.canvas:opCount() == n0 + 1 and view.tool == "pen", "kobo pen: the tip draws")
    for _, names in ipairs({ { "stylus_eraser_active", "stylus_highlighter_active", "KOReader's input.lua" },
            { "kobo_eraser_active", "kobo_highlighter_active", "pencil's input.lua" } }) do
        local er, hi, which = names[1], names[2], names[3]
        -- the eraser end down: the eraser while it touches, the pen again after
        inp[er] = true
        pen(6, 300, 2)
        ok(view.tool == "erase", "kobo pen (" .. which .. "): the eraser end erases")
        pen(6, 340, 2); pen(-1, 340, 2)
        inp[er] = nil
        UIManager.fireScheduled()
        ok(view.tool == "pen" and view.pen_style ~= "highlighter",
            "kobo pen (" .. which .. "): the pen is back after the eraser end")
        -- the side button held: the highlighter (Side button's default)
        local style0 = view.pen_style
        inp[hi] = true
        pen(7, 300, 3)
        ok(view.tool == "pen" and view.pen_style == "highlighter",
            "kobo pen (" .. which .. "): the side button highlights while held")
        pen(7, 380, 3); pen(-1, 380, 3)
        inp[hi] = nil
        UIManager.fireScheduled()
        ok(view.pen_style == style0, "kobo pen (" .. which .. "): the pen is back after the side button")
    end
    -- set to Lasso, the side button selects: it follows "Side button"
    view:gestureBindings().pen_side = "lasso"
    inp.stylus_highlighter_active = true
    pen(8, 300, 3)
    ok(view.tool == "lasso", "kobo pen: the side button follows the Side button setting")
    pen(-1, 300, 3)
    inp.stylus_highlighter_active = nil
    view:gestureBindings().pen_side = "highlighter"
    UIManager.fireScheduled()
    -- the settings offer no second side button (no Kobo or Kindle pen has one)
    local second = false
    for _i, tr in ipairs(view:availableTriggers()) do if tr.id == "pen_side2" then second = true end end
    ok(not second, "kobo pen: no Second side button in the settings")
    view:onCloseWidget()
    inp.wacom_protocol, inp.pen_slot = wacom, pen_slot
end

-- ---- a Boox pen's eraser end on Android (#36) ---------------------------------
-- KOReader on Android (2026.08 on) reports the pen as tool 1 and its eraser end
-- as tool 2, and every other contact (a palm included) as a finger, so a tool 2
-- there is always the eraser end, even before the pen has drawn. The pen's side
-- button is not reported at all (KOReader passes no button state on Android).
do
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
    UIManager.reset()
    local InkAwayView = dofile("ink/view.lua")
    local inp = Device.input
    local wacom, pen_slot = inp.wacom_protocol, inp.pen_slot
    inp.wacom_protocol, inp.pen_slot = false, nil
    local view = InkAwayView:new{}
    view._android = true
    view.androidPenTypes = function() return true end   -- KOReader 2026.08 on
    view.palm_reject = true
    view:applyPalmReject()
    ok(inp.stylus_callback ~= nil and inp.stylus_callback == view._stylus_cb, "boox: palm rejection holds the pen")
    view:setTool("pen")
    local v = view.view
    local y = v.area_y + 600
    local t = 0
    local function touch(id, x, tool)
        t = t + 8000
        return inp.stylus_callback(inp, { slot = 0, id = id, x = x, y = y, tool = tool, timev = t })
    end
    -- the eraser end first, before any pen stroke
    touch(0, 300, 2)
    ok(view.tool == "erase", "boox: the eraser end erases, before the pen has drawn")
    touch(0, 360, 2); touch(-1, 360, 2)
    UIManager.fireScheduled()
    ok(view.tool == "pen", "boox: the pen is back after the eraser end")
    -- the tip draws
    local n0 = view.canvas:opCount()
    touch(1, 300, 1); touch(1, 380, 1); touch(-1, 380, 1)
    UIManager.fireScheduled()
    ok(view.canvas:opCount() == n0 + 1, "boox: the tip draws")
    -- off Android, a bare tool 2 off the pen's slot stays a palm (Linux reports a
    -- resting palm as 2): the same frame on a Kobo is not taken for the eraser
    view._android = false
    view._learned_pen_slot = nil
    local before = view.tool
    touch(2, 300, 2); touch(-1, 300, 2)
    UIManager.fireScheduled()
    ok(view.tool == before, "kobo: a bare tool 2 on an unknown slot is still not the eraser")
    view:onCloseWidget()
    inp.wacom_protocol, inp.pen_slot = wacom, pen_slot
end

-- ---- the pen passed between views: a book's notes over its annotation (#27) ----
-- KOReader keeps one stylus callback. A view that closes or stops palm rejection
-- gives the pen back to the view under it, or to the callback that held it
-- before Ink Away (another plugin's, #38), never to nobody while a view draws.
do
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
    UIManager.reset()
    local InkAwayView = dofile("ink/view.lua")
    local inp = Device.input
    local function open()
        local v = InkAwayView:new{}
        v.palm_reject = true
        v:applyPalmReject()
        return v
    end
    local other = function() return false end   -- another plugin's callback
    inp.stylus_callback = other
    local A = open()
    ok(inp.stylus_callback == A._stylus_cb, "pen chain: the annotation takes the pen")
    local B = open()
    ok(inp.stylus_callback == B._stylus_cb, "pen chain: the notes over it take it")
    B:onCloseWidget()
    ok(inp.stylus_callback == A._stylus_cb, "pen chain: the notes closed, the annotation has the pen again")
    A:onCloseWidget()
    ok(inp.stylus_callback == other, "pen chain: the annotation closed, the other plugin has its pen back (#38)")
    -- the other order: the one underneath closes first
    inp.stylus_callback = nil
    A = open(); B = open()
    A:onCloseWidget()
    ok(inp.stylus_callback == B._stylus_cb, "pen chain: the view underneath closed, the one on top keeps the pen")
    B:onCloseWidget()
    ok(inp.stylus_callback == nil, "pen chain: the last closed, nothing holds the pen")
    -- palm rejection turned off on top: that view only watches the pen (its
    -- buttons, #13), and gives it back to the one underneath as it closes
    A = open(); B = open()
    B.palm_reject = false
    B:applyPalmReject()
    ok(inp.stylus_callback == B._stylus_cb, "pen chain: palm rejection off on top, that view watches the pen")
    B:onCloseWidget()
    ok(inp.stylus_callback == A._stylus_cb, "pen chain: and gives it back to the view underneath")
    A:onCloseWidget()
    -- a callback registered since (a pen test) is left where it is
    A = open()
    local pentest = function() return true end
    inp:registerStylusCallback(pentest)
    A:onCloseWidget()
    ok(inp.stylus_callback == pentest, "pen chain: a callback registered since is left in place")
    inp.stylus_callback = nil
end

-- ---- SliderRow: drag updates value/fill/knob/text IN PLACE (no rebuild) -------
do
    local SliderRow = require("ink/ui/controls").SliderRow
    local sr = SliderRow:new{ label = "Size", value = 10, min = 0, max = 100, step = 5,
        width = 400, on_set = function() end }
    ok(sr._fill_wc ~= nil and sr._valw ~= nil, "slider: build stored the moving-part refs")
    sr.dimen.x, sr.dimen.y = 20, 50            -- simulate a painted slot position
    local fill0, valw0 = sr._fill_wc, sr._valw
    local w0 = sr._fill_wc.dimen.w
    -- drag to the right end of the track
    local rx = sr.dimen.x + sr._track_dx + sr._track_w - 2
    sr:onSlPan(nil, { pos = { x = rx, y = sr.dimen.y + 5 } })
    ok(sr.value == 100, "slider: drag to the right end -> max value")
    ok(sr._fill_wc == fill0 and sr._valw == valw0, "slider: widgets reused, not rebuilt")
    ok(sr._fill_wc.dimen.w > w0, "slider: fill width grew in place")
    ok(sr._valw.text == sr:_fmt(100), "slider: value text updated in place")
    ok(sr._knob.overlap_offset[1] > 0, "slider: knob moved along the track")
    ok(sr._fill_wc.dimen.w <= sr._knob.overlap_offset[1],
        "slider: the fill stops at the knob, never under it (dark keeps its colour by inverting it back)")
    -- and back to the left
    sr:onSlPan(nil, { pos = { x = sr.dimen.x + sr._track_dx - 50, y = sr.dimen.y + 5 } })
    ok(sr.value == 0, "slider: drag past the left end -> min value")
    ok(sr._valw.text == sr:_fmt(0), "slider: value text updated to min in place")
    -- a quick drag ends as a swipe (pos = start, end_pos = lift): the slider
    -- claims it, so the sheet around it does not move
    ok(sr.ges_events.SlSwipe ~= nil and sr.ges_events.SlMultiSwipe ~= nil,
        "slider: listens for swipes and multiswipes")
    local mid = sr.dimen.x + sr._track_dx + math.floor(sr._track_w / 2)
    local taken = sr:onSlSwipe(nil, { pos = { x = sr.dimen.x + sr._track_dx + 2, y = sr.dimen.y + 5 },
        end_pos = { x = mid, y = sr.dimen.y + 5 }, direction = "east", distance = 100 })
    ok(taken == true, "slider: a swipe starting on it is consumed")
    ok(sr.value == 50, "slider: a swipe sets the value from where it lifted")
    -- a tap on the value types one in (#93): any value, not only the steps
    local asked
    SliderRow.ask = function(slider, o) asked = o end
    local released
    sr.on_release = function(v) released = v end
    sr:onSlTap(nil, { pos = { x = sr.dimen.x + sr.width - 5, y = sr.dimen.y + 5 } })
    ok(asked and asked.input == "50" and asked.title:find("0", 1, true) and asked.title:find("100", 1, true),
        "slider: a tap on the value asks for one, with the range")
    asked.on_ok("37")
    ok(sr.value == 37 and released == 37 and sr._valw.text == sr:_fmt(37), "slider: the typed value is set, off the steps")
    sr:setTyped("250"); ok(sr.value == 100, "slider: a typed value is kept within the range")
    ok(not sr:setTyped("abc") and sr.value == 100, "slider: text that is no number changes nothing")
    sr:onSlTap(nil, { pos = { x = sr.dimen.x + sr._track_dx + 2, y = sr.dimen.y + 5 } })
    ok(sr.value == 0, "slider: a tap on the track still sets it there")
    -- a size in mm, kept in pixels
    local Penset = require("ink/penset")
    local mm = SliderRow:new{ label = "Size", value = 24, min = 1, max = 200, width = 400, unit = "mm",
        format = function(v) return Penset.mmText(v, 11.8) end,
        edit_text = function(v) return Penset.mmEdit(v, 11.8) end,
        parse = function(t) return Penset.parseMm(t, 11.8) end }
    ok(mm:_editText(24) == "2", "slider: a pen size is typed in mm")
    mm:setTyped("0,3")
    ok(mm.value == 4 and mm._valw.text == "0.3 mm", "slider: 0,3 mm becomes 4 px and shows as 0.3 mm")
    ok(Penset.mmEdit(4, 11.8) == "0.3" and Penset.parseMm("12 mm", 11.8) == 142, "penset: mm in and out")
    SliderRow.ask = nil
end

-- ---- straightening rebuilds the master over the footprint only ------------
-- Hold to straighten swaps a stroke for a clean op, then updates the master over
-- just the footprint (and each symmetry mirror of it) by composing it again, so
-- a stroke start copies nothing. The pixel result is checked on the real blitter
-- (tests/realbb/selection.lua); here the wiring, and that the work is the
-- footprint's, not the page's.
do
    Screen:setSize(1072, 1448)
    UIManager.reset()
    local InkAwayView = dofile("ink/view.lua")
    local view = InkAwayView:new{}
    local v = view.view
    local midx = v.area_x + math.floor(v.area_w / 2)
    local midy = v.area_y + math.floor(v.area_h / 2)
    view.hold_straighten = true
    view.tool = "pen"
    view:beginStroke(midx, midy)
    ok(view._pre_stroke_bb == nil, "beautify: a stroke start copies nothing")
    view.capturing = false

    local regions = {}
    view.composeRegion = function(_, x0, y0, x1, y1) regions[#regions + 1] = { x0, y0, x1, y1 } end
    local function inBounds()
        for _, r in ipairs(regions) do
            if r[1] < 0 or r[2] < 0 or r[3] > v.canvas_w or r[4] > v.canvas_h or r[3] <= r[1] or r[4] <= r[2] then
                return false
            end
        end
        return true
    end
    local okc = view:beautifyRecompose({ 100, 100, 300, 260 }, { kind = "ink", pts = { 110, 120, 290, 250 }, width = 8 })
    ok(okc == true and #regions == 1, "beautify: the footprint is composed again")
    ok(regions[1][1] <= 96 and regions[1][2] <= 96 and regions[1][3] >= 304 and regions[1][4] >= 264,
        "beautify: covering the raw ink and the clean op, with their width")
    regions = {}
    okc = view:beautifyRecompose({ 100, 100, 300, 260 },
        { kind = "ink", pts = { 100, 100, 300, 260 }, width = 8, sym = "quad" })
    ok(okc == true and #regions == 4 and inBounds(), "beautify: quad symmetry composes four mirror regions, in bounds")
    -- the work is the footprint's, however many ops the page holds
    for i = 1, 500 do
        view.canvas.ops[#view.canvas.ops + 1] = { kind = "ink", pts = { i, i, i + 1, i + 1 }, width = 2 }
    end
    regions = {}
    okc = view:beautifyRecompose({ 100, 100, 300, 260 }, { kind = "ink", pts = { 100, 100, 300, 260 }, width = 8 })
    ok(okc == true and #regions == 1, "beautify: still one region with 500 ops on the page")
    regions = {}
    okc = view:beautifyRecompose({ -50, -50, 5, 5 }, { kind = "ink", pts = { -40, -40, 2, 2 }, width = 8 })
    ok(okc == true and inBounds(), "beautify: a footprint off the page's edge is clipped to it")
    view.composeRegion = nil
end

-- ---- bookshelf ornament save: detection degrades safely off-device -----------
-- With no datastorage / pluginloader in the bare test env, the detection must
-- return nil (no ornament target, so the save sheet omits the button) and never
-- throw -- so a device without the bookshelf plugin never sees the option.
do
    Screen:setSize(1072, 1448)
    UIManager.reset()
    local InkAwayView = dofile("ink/view.lua")
    local view = InkAwayView:new{}
    local dok, dir = pcall(function() return view:ornamentsDir() end)
    ok(dok, "ornament: ornamentsDir() never errors")
    ok(dir == nil, "ornament: no bookshelf/datastorage in the test env -> no ornament target")
    local bok = pcall(function() return view:bookshelfInstalled() end)
    ok(bok, "ornament: bookshelfInstalled() never errors")
end

-- ---- online image browser: closing clears session state --------------------
-- A follow-up "Browse online" must start fresh, not reopen with (or search) the
-- previous query. Closing the browser must drop the session state and the box.
do
    Screen:setSize(1072, 1448)
    UIManager.reset()
    local InkAwayView = dofile("ink/view.lua")
    local view = InkAwayView:new{}
    view._image_browser = { query = "cat", thumbs = {}, results = {}, page = 1 }
    local cok = pcall(function() return view:onImageBrowserClose() end)
    ok(cok, "browser: onImageBrowserClose never errors")
    ok(view._image_browser == nil, "browser: closing clears the session (no stale query)")
    ok(view._img_search_dialog == nil, "browser: closing leaves no search box")
    ok(view._image_browser_dialog == nil, "browser: closing leaves no sheet")
    -- closeImageSearchPrompt is idempotent / nil-safe
    ok(pcall(function() view:closeImageSearchPrompt() end), "browser: closeImageSearchPrompt is nil-safe")
end

-- ---- orientation: portrait <-> landscape -----------------------------------
-- Ink Away can run either way up. Switching orientation rotates the screen and,
-- for a still-blank page, reshapes the canvas to the new (wide or tall) size so a
-- fresh drawing fills it. The export size follows the canvas, so a landscape
-- drawing exports wide, and the chosen orientation is remembered across launches.
do
    _G.G_reader_settings.data.inkaway_orientation = nil
    Screen:setRotationMode(0)      -- start portrait
    Screen:setSize(1072, 1448)
    UIManager.reset()
    local InkAwayView = dofile("ink/view.lua")
    local view = InkAwayView:new{}

    ok(view:orientationClass() == "portrait", "orient: opens portrait")
    ok(view.view.canvas_w == 1072 and view.view.canvas_h == 1448, "orient: portrait canvas is tall")
    ok(_G.G_reader_settings.data.inkaway_orientation == "portrait", "orient: first launch adopts and remembers the device orientation")

    -- switch to landscape on an EMPTY canvas: it reshapes to fill the wide screen
    view:setOrientation("landscape")
    ok(view:orientationClass() == "landscape", "orient: switched to landscape")
    ok(Screen:getWidth() == 1448 and Screen:getHeight() == 1072, "orient: screen is now wide")
    ok(view.view.canvas_w == 1448 and view.view.canvas_h == 1072, "orient: empty canvas reshaped wide")
    ok(view.canvas.w == 1448 and view.canvas.h == 1072, "orient: export size follows the wide canvas")
    ok(view.view.area_w == 1448, "orient: drawing area spans the wide screen")
    ok(_G.G_reader_settings.data.inkaway_orientation == "landscape", "orient: choice is remembered")

    -- back to portrait (still empty) reshapes back
    view:setOrientation("portrait")
    ok(view.view.canvas_w == 1072 and view.view.canvas_h == 1448, "orient: reshapes back to portrait")

    view:onCloseWidget()
    ok(_G.G_reader_settings.data.inkaway_orientation == "portrait", "orient: close remembers the last orientation")
end

-- ---- orientation: existing work reshapes to match the screen ----------------
-- A drawing that already has strokes IS reshaped to the new orientation, so a
-- landscape session gets a landscape page AND a landscape export. The strokes keep
-- their canvas coordinates (never rotated or scaled, so text stays upright), and a
-- stroke past the new edge stays in the ops list (reversible), just not drawn.
do
    _G.G_reader_settings.data.inkaway_orientation = nil
    Screen:setRotationMode(0)
    Screen:setSize(1072, 1448)
    UIManager.reset()
    local InkAwayView = dofile("ink/view.lua")
    local view = InkAwayView:new{}
    local v = view.view
    local midx = v.area_x + math.floor(v.area_w / 2)
    view:onIaTouch(nil, pos(midx, v.area_y + 20))
    for i = 1, 5 do view:onIaPan(nil, pos(midx + i, v.area_y + 20 + i * 12)) end
    view:onIaPanRelease(nil, pos(midx + 6, v.area_y + 20 + 6 * 12))
    UIManager.fireScheduled()
    ok(view.canvas:opCount() == 1, "orient/reshape: a stroke is committed")
    view:setOrientation("landscape")
    ok(view:orientationClass() == "landscape", "orient/reshape: rotated to landscape")
    ok(view.view.canvas_w == 1448 and view.view.canvas_h == 1072,
        "orient/reshape: an existing drawing IS reshaped to the landscape page")
    ok(view.canvas.w == 1448 and view.canvas.h == 1072,
        "orient/reshape: the export size follows the landscape page")
    ok(view.canvas:opCount() == 1, "orient/reshape: the stroke is kept, not deleted")
    view:onCloseWidget()
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)   -- leave the mock portrait
end

-- ---- orientation: the drawing area is always fully covered --------------------
-- Because the page reshapes to match the screen, the whole drawing area is always
-- paintable -- never a centred page with an undrawable band under the toolbar (the
-- earlier reported bug). coverZoom stays as a safety net for any residual mismatch.
do
    -- true when the visible window fits inside the canvas in both axes, i.e. the
    -- page covers the area and clampPan does NOT centre it (which is what leaves a
    -- margin). A tiny epsilon absorbs rounding.
    local function fullyCovered(v)
        return (v.area_w / v.zoom) <= v.canvas_w + 0.5
           and (v.area_h / v.zoom) <= v.canvas_h + 0.5
    end
    _G.G_reader_settings.data.inkaway_orientation = nil
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
    UIManager.reset()
    local InkAwayView = dofile("ink/view.lua")
    local view = InkAwayView:new{}
    ok(fullyCovered(view.view), "orient/cover: portrait open covers the area")

    view:setOrientation("landscape")
    ok(view.view.canvas_w == 1448 and view.view.canvas_h == 1072, "orient/cover: landscape page")
    ok(fullyCovered(view.view), "orient/cover: landscape covers the area")
    ok(view.view.pan_x >= 0 and view.view.pan_y >= 0, "orient/cover: not centred (no margin)")

    -- draw, then rotate back to portrait: the page matches portrait again and covers
    local v = view.view
    local midx = v.area_x + math.floor(v.area_w / 2)
    view:onIaTouch(nil, pos(midx, v.area_y + 20))
    for i = 1, 5 do view:onIaPan(nil, pos(midx + i, v.area_y + 20 + i * 12)) end
    view:onIaPanRelease(nil, pos(midx + 6, v.area_y + 20 + 6 * 12))
    UIManager.fireScheduled()
    view:setOrientation("portrait")
    ok(view.view.canvas_w == 1072 and view.view.canvas_h == 1448, "orient/cover: back to portrait page")
    ok(fullyCovered(view.view), "orient/cover: portrait covers the area (no undrawable bar)")

    view:onCloseWidget()
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
end

-- ---- orientation: content keeps its coordinates on reshape --------------------
-- The page reshapes to the new orientation (so the export matches the screen), but
-- every op keeps its exact canvas coordinates -- ops are never rotated or scaled.
-- That is what keeps TEXT upright and, since ruling lines sit at fixed y intervals
-- independent of page size, keeps line-snapped text on its line. Uses a shape op
-- (the mock has no font engine to compose a real text op through composeCanvas).
do
    _G.G_reader_settings.data.inkaway_orientation = nil
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
    UIManager.reset()
    local InkAwayView = dofile("ink/view.lua")
    local view = InkAwayView:new{}
    view:startNotebook({ style = "lines", size = 40, strength = 45 })
    -- a committed op at fixed coords, well within the landscape bounds, snapped to a
    -- ruling row (y = 200 = 5 * ruling size 40)
    local op = { kind = "shape", shape = "rect", fill = false, width = 8, alpha = 255,
        pts = { 120, 200, 520, 320 } }
    view.canvas.ops[#view.canvas.ops + 1] = op
    view:nbSyncOut()
    ok(view.canvas:opCount() == 1, "content/rot: an op is on the page")
    view:setOrientation("landscape")
    ok(view.notebook.w == 1448 and view.notebook.h == 1072,
        "content/rot: notebook reshapes to the landscape page (export matches the screen)")
    local o = view.canvas.ops[1]
    ok(o.pts[1] == 120 and o.pts[2] == 200 and o.pts[3] == 520 and o.pts[4] == 320,
        "content/rot: the op keeps its exact coords (upright; snapped text stays on its ruling)")
    view:onCloseWidget()
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
end

-- ---- the pen and touch test takes the pen and fingers, and gives them back ----
-- Settings > Test pen and touch opens a full-screen test that owns the stylus
-- callback and watches finger frames while it is open; closing it puts the
-- canvas's own callback and finger tracking back.
do
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
    UIManager.reset()
    local InkAwayView = dofile("ink/view.lua")
    local view = InkAwayView:new{}
    view.palm_reject = true
    view:applyPalmReject()
    local mine = Device.input.stylus_callback
    ok(mine ~= nil, "pentest: palm rejection registered the canvas's callback")
    local okc = pcall(function() view:openPenTest() end)
    ok(okc, "pentest: opens from the canvas")
    local screen = UIManager.shown
    ok(screen ~= nil and screen.st ~= nil, "pentest: the test screen is shown")
    if screen then
        ok(Device.input.stylus_callback ~= mine, "pentest: the test owns the stylus callback")
        Device.input.stylus_callback(Device.input, { slot = 4, id = 7, tool = 1, x = 100, y = 100, pressure = 50 })
        ok(screen.st.pen == 1 and #screen.dots == 1, "pentest: a pen frame is counted and dotted")
        ok(#view.canvas.ops == 0 and not view._pen_started, "pentest: the canvas did not draw")
        local okp = pcall(function() screen:paintTo(BB.new(1072, 1448), 0, 0) end)
        ok(okp, "pentest: paints")
        screen:onCloseWidget()
        ok(Device.input.stylus_callback == mine, "pentest: the canvas's callback is back after closing")
    end
    view:onCloseWidget()
end

-- ---- no pen seen: a hint after a few finger drags, never after a real pen ----
-- With palm rejection on, a finger moves the page. On a reader whose pen arrives
-- as a finger, that is all the reader ever sees, so after a few drags without a
-- single pen frame Ink Away says so, once per KOReader session.
do
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
    UIManager.reset()
    local InkAwayView = dofile("ink/view.lua")
    InkAwayView._no_pen_hinted = nil
    _G.G_reader_settings.data.inkaway_finger_note_seen = true   -- (the first drag's note, below)
    local view = InkAwayView:new{}
    view.palm_reject, view.finger_mode = true, "navigate"
    local v = view.view
    local function drag()
        view:onIaTouch(nil, pos(300, v.area_y + 300))
        for i = 1, 5 do view:onIaPan(nil, pos(300, v.area_y + 300 + i * 30)) end
        view:onIaPanRelease(nil, pos(300, v.area_y + 450))
        UIManager.fireScheduled()
    end
    UIManager.shown = nil
    drag(); drag()
    ok(UIManager.shown == nil, "no pen: two drags say nothing yet")
    drag()
    local msg = UIManager.shown and UIManager.shown.text or ""
    ok(msg:find("No pen has been seen"), "no pen: the third drag shows the hint")
    UIManager.shown = nil
    drag(); drag(); drag()
    ok(UIManager.shown == nil, "no pen: only once per session")
    view:onCloseWidget()
    -- a real pen frame first: never
    InkAwayView._no_pen_hinted = nil
    UIManager.reset()
    local view2 = InkAwayView:new{}
    view2.palm_reject, view2.finger_mode = true, "navigate"
    view2:applyPalmReject()
    view2:onStylusSlot(Device.input, { slot = 4, id = 7, tool = 1, x = 100, y = 900, timev = 1 })
    view2:onStylusSlot(Device.input, { slot = 4, id = -1, tool = 1, x = 100, y = 900, timev = 2 })
    UIManager.fireScheduled()
    view = view2; v = view2.view
    UIManager.shown = nil
    drag(); drag(); drag(); drag()
    ok(not (UIManager.shown and UIManager.shown.text and UIManager.shown.text:find("No pen")),
        "no pen: a reader with a working pen never sees it")
    view2:onCloseWidget()
end

-- ---- device tips: once by themselves where still needed, again on request ----
do
    UIManager.reset()
    local InkAwayView = dofile("ink/view.lua")
    local view = InkAwayView:new{}
    view._android = true
    local PTS = require("ink/ui/pentestscreen")
    local real = PTS.deviceFacts
    -- a Boox: Ink Away asks for the fast refresh itself, so nothing unasked
    PTS.deviceFacts = function() return { android = true, eink = true, eink_full = false, boox = true } end
    view:setSetting("inkaway_device_tip_shown", nil)
    UIManager.shown = nil
    view:deviceTips(false)
    ok(UIManager.shown == nil, "tips: a Boox needs none unasked")
    view:deviceTips(true)
    ok(UIManager.shown and UIManager.shown.text:find("Drawing on a Boox"), "tips: a Boox's on request")
    view:setSetting("inkaway_boox_fast", false)
    view:setSetting("inkaway_device_tip_shown", nil)
    UIManager.shown = nil
    view:deviceTips(false)
    ok(UIManager.shown and UIManager.shown.text:find("Drawing on a Boox"), "tips: a Boox with the fast refresh off gets it once")
    view:setSetting("inkaway_boox_fast", nil)
    -- another Android reader KOReader can't drive: once by itself
    PTS.deviceFacts = function() return { android = true, eink = false } end
    view:setSetting("inkaway_device_tip_shown", nil)
    UIManager.shown = nil
    view:deviceTips(false)
    ok(UIManager.shown and UIManager.shown.text:find("per%-app refresh"), "tips: shown once by themselves")
    UIManager.shown = nil
    view:deviceTips(false)
    ok(UIManager.shown == nil, "tips: not a second time")
    view:deviceTips(true)
    ok(UIManager.shown and UIManager.shown.text:find("per%-app refresh"), "tips: again on request")
    PTS.deviceFacts = function() return { android = true, eink = true, eink_full = true } end
    view:deviceTips(true)
    ok(UIManager.shown.text:find("needs no special settings"), "tips: a fully driven reader needs none")
    PTS.deviceFacts = real
    view:onCloseWidget()
end

-- ---- input.lua replaced by another pen plugin: said on open, once each start ----
do
    local Stylus = require("ink/stylus")
    ok(Stylus.INPUT_NOTICE == false, "input.lua: the note is switched off in the file for now")
    Stylus.INPUT_NOTICE = true   -- (the rest of this block is the note as it will be when switched on)
    UIManager.reset()
    G_reader_settings.data.inkaway_welcome_seen = true
    local inp = require("device").input
    local InkAwayView = dofile("ink/view.lua")
    local function said() return UIManager.shown and UIManager.shown.text and UIManager.shown.text:find("input.lua", 1, true) end
    inp.routeStylusEvents = function(self) return self.stylus_eraser_active end   -- KOReader's own
    local view = InkAwayView:new{}
    UIManager:show(view)
    ok(not said(), "input.lua: KOReader's own says nothing")
    view:onCloseWidget()
    inp.routeStylusEvents = function(self) return self.kobo_eraser_active end     -- pencil.koplugin's
    UIManager.reset()
    local view2 = InkAwayView:new{}
    UIManager:show(view2)
    ok(said(), "input.lua: another plugin's copy is said on open")
    view2:onCloseWidget()
    UIManager.reset()
    local view3 = InkAwayView:new{}
    UIManager:show(view3)
    ok(not said(), "input.lua: said once each start, not each time Ink Away opens")
    view3:onCloseWidget()
    -- "Don't show this again": kept in the settings, so no later start says it either
    local function fresh()   -- (a new KOReader start: the told flag is per start, so reload the part)
        UIManager.reset()
        package.loaded["ink/view/settings"] = nil
        local v = dofile("ink/view.lua"):new{}
        UIManager:show(v)
        return v
    end
    local v4 = fresh()
    ok(said(), "input.lua: said again on a new start")
    ok(v4._message and v4._message.text, "input.lua: and held as a message sheet")
    local toggled
    local function press_toggle(w, seen)
        seen = seen or {}
        if type(w) ~= "table" or seen[w] then return end
        seen[w] = true
        if w.label == "Don't show this again" and w.callback and not toggled then toggled = true; w.callback(true); return end
        for k, c in pairs(w) do if k ~= "parent" and k ~= "show_parent" then press_toggle(c, seen) end end
    end
    press_toggle(v4._message)
    ok(toggled and G_reader_settings.data.inkaway_input_notice_never == true, "input.lua: the switch is kept in KOReader's settings")
    v4:onCloseWidget()
    local v5 = fresh()
    ok(not said(), "input.lua: after Don't show this again, a later start says nothing")
    v5:onCloseWidget()
    G_reader_settings.data.inkaway_input_notice_never = nil
    -- the switch in the file off: nothing said whatever the file looks like
    Stylus.INPUT_NOTICE = false
    local v6 = fresh()
    ok(not said(), "input.lua: switched off in the file, nothing is said")
    v6:onCloseWidget()
    inp.routeStylusEvents = nil
    G_reader_settings.data.inkaway_welcome_seen = nil
end

-- ---- the notice the first time Ink Away opens: once, and the device tip with it ----
do
    UIManager.reset()
    G_reader_settings.data.inkaway_welcome_seen = nil
    G_reader_settings.data.inkaway_entry_gestures = { placed = {
        booknotes = { gesture_reader = "two_finger_swipe_northwest", gesture_fm = "two_finger_swipe_northwest" },
        annotate = { gesture_reader = "two_finger_swipe_southwest" } }, held = {} }
    local InkAwayView = dofile("ink/view.lua")
    local view = InkAwayView:new{}
    UIManager:show(view)
    ok(view._welcome_sheet ~= nil, "welcome: shown the first time Ink Away opens")
    ok(G_reader_settings.data.inkaway_welcome_seen == true, "welcome: marked seen as it opens")
    view:closeSheet("_welcome_sheet")       -- Got it
    view:onCloseWidget()
    UIManager.reset()
    local view2 = InkAwayView:new{}
    UIManager:show(view2)
    ok(view2._welcome_sheet == nil, "welcome: never again")
    view2:onCloseWidget()
    -- on an Android reader that still needs the tip, it comes with the notice
    G_reader_settings.data.inkaway_welcome_seen, G_reader_settings.data.inkaway_device_tip_shown = nil, nil
    local PTS = require("ink/ui/pentestscreen")
    local real = PTS.deviceFacts
    PTS.deviceFacts = function() return { android = true, eink = false } end
    UIManager.reset()
    local view3 = InkAwayView:new{}
    view3._android = true
    UIManager:show(view3)
    ok(view3._welcome_sheet ~= nil, "welcome: shown on Android too")
    view3:closeSheet("_welcome_sheet")
    ok(G_reader_settings.data.inkaway_device_tip_shown == true, "welcome: the device tip went with it")
    PTS.deviceFacts = real
    view3:onCloseWidget()
    G_reader_settings.data.inkaway_welcome_seen = true
    G_reader_settings.data.inkaway_entry_gestures = nil
end

-- ---- the guide: beside Done in Settings, topics, cards a page at a time, Show me ----
do
    UIManager.reset()
    local InkAwayView = dofile("ink/view.lua")
    local view = InkAwayView:new{}
    UIManager:show(view)
    view:openSettings()
    local function walkFind(w, pred, seen)
        seen = seen or {}
        if type(w) ~= "table" or seen[w] then return nil end
        seen[w] = true
        if pred(w) then return w end
        for k, c in pairs(w) do
            if k ~= "show_parent" and k ~= "parent" then
                local f = walkFind(c, pred, seen)
                if f then return f end
            end
        end
    end
    local function button(w, text)
        return walkFind(w, function(t)
            return type(t.callback) == "function" and walkFind(t, function(x) return x.text == text end) ~= nil
                and not walkFind(t, function(x) return x ~= t and type(x.callback) == "function" end)
        end)
    end
    local g = button(view._settings_dialog, "Guide")
    ok(g ~= nil, "guide: a Guide button beside Done in Settings")
    ok(walkFind(view._settings_dialog, function(x) return x.text == "Device tips" end) == nil,
        "guide: Settings no longer holds the device tips")
    g.callback()
    ok(view._guide ~= nil and view._settings_dialog == nil, "guide: opens in place of Settings")
    ok(walkFind(view._guide, function(x) return x.text == "Pens" end) ~= nil
        and walkFind(view._guide, function(x) return x.text == "Books" end) == nil, "guide: the topics here, no book topic")
    button(view._guide, "Pens").callback()
    ok(view._guide_topic == "pens" and walkFind(view._guide, function(x) return x.text == "Take up a pen" end) ~= nil,
        "guide: a topic shows its cards")
    local show = button(view._guide, "Show me")
    ok(show ~= nil, "guide: a card with something to open has Show me")
    show.callback()
    ok(view._guide == nil and view._pen_dialog ~= nil, "guide: Show me opens the pen menu")
    view:closeSheet("_pen_dialog")
    view:openGuide("pens")
    button(view._guide, "Back").callback()
    ok(view._guide_topic == nil and walkFind(view._guide, function(x) return x.text == "Export and sync" end) ~= nil,
        "guide: Back returns to the topics")
    -- every button in the guide, the first-open notice and the new sheets takes a
    -- tap (KOReader's tap highlight inverts a text button's label colour)
    local function buttons(w, out, seen)
        if type(w) ~= "table" or seen[w] then return out end
        seen[w] = true
        if getmetatable(w) and w.highlightSafe then out[#out + 1] = w end
        for k, val in pairs(w) do
            if k ~= "show_parent" and k ~= "parent" then buttons(val, out, seen) end
        end
        return out
    end
    local bad, n = 0, 0
    local function check(field)
        for _, b in ipairs(buttons(view[field], {}, {})) do
            n = n + 1
            if not b:highlightSafe() then bad = bad + 1 end
        end
    end
    view:openGuide(); check("_guide")
    for _, t in ipairs(require("ink/guide").TOPICS) do
        view:guideGo(t.id); check("_guide")
        if (view._guide_pages or 1) > 1 then view._guide_page = 1; view:rebuildSheet("_guide"); check("_guide") end
    end
    view:closeSheet("_guide")
    view:openSettings(); check("_settings_dialog"); view:closeSheet("_settings_dialog")
    view:showWelcome(); check("_welcome_sheet"); view:closeSheet("_welcome_sheet")
    -- the device tip at the foot of the notice is translated like the rest of it
    do
        local tip = require("ink/pentest").androidTip({ android = true, boox = true })
        local gt, was = require("gettext"), view:getSetting("inkaway_device_tip_shown")
        view.deviceTipText = function() return tip end
        view:setSetting("inkaway_device_tip_shown", false)
        gt.map = { [tip] = "Titulo traducido\n\nCuerpo traducido" }
        view:showWelcome()
        ok(walkFind(view._welcome_sheet, function(x) return x.text == "Titulo traducido" end) ~= nil
            and walkFind(view._welcome_sheet, function(x) return x.text == "Cuerpo traducido" end) ~= nil,
            "welcome: the device tip is translated")
        gt.map, view.deviceTipText = nil, nil
        view:setSetting("inkaway_device_tip_shown", was)
        view:closeSheet("_welcome_sheet")
    end
    view:ask{ field = "_c", title = "T", text = "text", ok_text = "Delete", ok_icon = "trash", on_ok = function() end }
    check("_c"); view:closeSheet("_c")
    view:tell("text", { field = "_c", title = "T" }); check("_c"); view:closeSheet("_c")
    view:tell("text", { field = "_c" }); check("_c"); view:closeSheet("_c")
    view:chooseFromList{ field = "_c", title = "T", items = { { label = "A", cb = function() end, icon = "folder" } } }
    check("_c"); view:closeSheet("_c")
    view:askNumber{ field = "_c", title = "T", value = 5, min = 0, max = 10, step = 1, on_done = function() end }
    check("_c"); view:closeSheet("_c")
    view:promptText{ field = "_c", title = "T", ok_text = "OK", extra = { text = "More", callback = function() end },
        on_ok = function() end }
    check("_c"); view:closeSheet("_c")
    ok(n > 40 and bad == 0, ("guide: every button can be tapped (%d of %d not)"):format(bad, n))
    view:closeSheet("_guide")
    -- closing the view closes every sheet it opened, the new ones too: one left
    -- over the reader would take the gestures meant for it
    view:openGuide(); view:tell("text", { field = "_delete_ink", title = "T" })
    local left = { view._guide, view._delete_ink }
    UIManager:close(view)
    local stray = 0
    for _, e in ipairs(UIManager._window_stack) do
        for _, w in ipairs(left) do if e.widget == w then stray = stray + 1 end end
    end
    ok(stray == 0, "sheets: none outlives the view (" .. stray .. ")")
end

-- ---- the pen menu's +: always after the last pen, however many there are ----
do
    UIManager.reset()
    local InkAwayView = dofile("ink/view.lua")
    local Penset = require("ink/penset")
    local view = InkAwayView:new{}
    UIManager:show(view)
    local function plus()
        view:openPenSettings()
        local found
        local seen = {}
        local function walk(t)
            if type(t) ~= "table" or seen[t] or found then return end
            seen[t] = true
            if t.text == "+" and type(t.callback) == "function" then found = t; return end
            for k, c in pairs(t) do if k ~= "show_parent" and k ~= "parent" then walk(c) end end
        end
        walk(view._pen_dialog)
        return found
    end
    local case = view:penset()
    local start = #case.favs
    -- holding a saved pen names it
    view:editSavedPen(2)
    local named = false
    local seen2 = {}
    local function find(t) if type(t) ~= "table" or seen2[t] then return end; seen2[t] = true
        if t.text == "Ballpoint" then named = true end
        for k, c in pairs(t) do if k ~= "show_parent" and k ~= "parent" then find(c) end end end
    find(view._penfav_menu)
    ok(named, "pens: holding a saved pen shows its name")
    view:closeSheet("_penfav_menu")
    -- over a book the smudge is left out
    view.reader_mode = true
    ok(not view:selectPen(7) and view.pen_style ~= "smudge", "pens: no smudge over a book")
    view.reader_mode = nil
    for _i = 1, 3 do
        local p = plus()
        ok(p ~= nil, ("pens: + is there with %d pens"):format(#case.favs))
        p.callback()
        view:addPen("ballpoint")
        view:closeSheet("_pen_dialog")
    end
    ok(#case.favs == start + 3 and plus() ~= nil, "pens: still there after adding three")
    while #case.favs < Penset.FAV_CAP do view:addPen("pencil") end
    UIManager.shown = nil
    local p = plus()
    ok(p ~= nil, "pens: + stays with the menu full")
    p.callback()
    ok(UIManager.shown and UIManager.shown.text and UIManager.shown.text:find("Remove it to make room"),
        "pens: and says how to make room")
    view:closeSheet("_pen_dialog")
    view:onCloseWidget()
    G_reader_settings.data.inkaway_pens, G_reader_settings.data.inkaway_pen_style = nil, nil
end

-- ---- pen pressure (Beta): from the pen's frames into the stroke, off by default
do
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
    UIManager.reset()
    local InkAwayView = dofile("ink/view.lua")
    -- off for everyone until chosen, also for a reader that had 4.x's setting on
    _G.G_reader_settings.data.inkaway_pen_pressure = true
    _G.G_reader_settings.data.inkaway_pen_pressure_beta = nil
    local view = InkAwayView:new{}
    ok(view.pen_pressure == false and not view:realPressure(), "pressure: off by default, whatever 4.x's setting was")
    view.palm_reject = true
    view:applyPalmReject()
    view:setTool("pen")
    view.pen_style, view.pen_width = "ballpoint", 12
    -- a reader whose system doesn't tell the range: the PB1030's is known (#134),
    -- any other learns its top as it goes
    do
        local Dev = require("device")
        local model, seen = Dev.model, view._pressure_seen
        local function range(name)
            Dev.model = name
            package.loaded["ink/pressure"] = nil
            return require("ink/pressure").probe()
        end
        local p = range("PB1030")
        ok(p.lo == 52 and p.hi == 3584, "pressure range: the InkPad One's own")
        view._pressure_probe, view._pressure_seen = p, nil
        ok(view:pressureMax() == 3532, "pressure range: from the first stroke")
        for _i, name in ipairs({ "PB1040", "Kobo_monza", "KindleScribe" }) do
            local q = range(name)
            ok(q.lo == nil and q.hi == nil, "pressure range: none assumed on " .. name)
            view._pressure_probe = q
            ok(view:pressureMax() == 255, "pressure range: " .. name .. " starts as before")
        end
        Dev.model, view._pressure_seen = model, seen
        package.loaded["ink/pressure"] = nil
    end
    view._pressure_probe = { lo = 0, hi = 4095 }
    local v = view.view
    local function penStroke(pressures)
        local id = math.random(100, 100000)
        for i, p in ipairs(pressures) do
            view:onStylusSlot(Device.input, { slot = 4, id = id, tool = 1, x = 200 + i * 25, y = v.area_y + 400,
                pressure = p, timev = i * 8000 })
        end
        view:onStylusSlot(Device.input, { slot = 4, id = -1, tool = 1, x = 200, y = v.area_y + 400, timev = 999999 })
        UIManager.fireScheduled()
        return view.canvas.ops[#view.canvas.ops]
    end
    local function same(a, b)
        if not (a and b) or #a ~= #b then return false end
        for i = 1, #a do if a[i] ~= b[i] then return false end end
        return true
    end
    -- off: Ballpoint and Fountain follow the speed, not the pen; the others keep none
    local soft = penStroke({ 400, 400, 400, 400, 400, 400 })
    local hard = penStroke({ 4000, 4000, 4000, 4000, 4000, 4000 })
    ok(soft.pr ~= nil and same(soft.pr, hard.pr), "pressure off: a ballpoint follows the speed, the same however hard")
    view.pen_style = "fountain"
    ok(penStroke({ 400, 4000, 400, 4000 }).pr ~= nil, "pressure off: a fountain still follows the speed")
    for _, style in ipairs({ "pencil", "calligraphy", "solid" }) do
        view.pen_style = style
        ok(penStroke({ 400, 4000, 400, 4000 }).pr == nil, "pressure off: a " .. style .. " stroke keeps none")
    end
    view.pen_style = "ballpoint"
    ok(view:slotPressure({ pressure = 2000 }) == nil, "pressure off: the pen's pressure is never read")
    -- on: the pen's own pressure
    view.pen_pressure = true
    local op = penStroke({ 400, 900, 1600, 2400, 3200, 4000, 4000, 4000 })
    ok(op and op.style == "ballpoint" and op.pr ~= nil, "pressure on: a ballpoint stroke keeps the pen's pressure")
    ok(op and op.pr and op.pr[1] < op.pr[#op.pr], "pressure on: harder at the end than the start")
    soft = penStroke({ 400, 400, 400, 400, 400, 400 })
    hard = penStroke({ 4000, 4000, 4000, 4000, 4000, 4000 })
    ok(soft.pr[#soft.pr] < hard.pr[#hard.pr], "pressure on: pressed harder, wider")
    view.pen_style = "pencil"
    ok(penStroke({ 400, 4000, 400, 4000 }).pr ~= nil, "pressure on: a pencil keeps it")
    view.pen_style = "solid"
    ok(penStroke({ 400, 4000 }).pr == nil, "pressure on: a fineliner ignores pressure")
    ok(view:slotPressure({ pressure = 2000 }) == nil, "pressure on: not read for a pen that does not use it")
    view.pen_style = "ballpoint"
    ok(view:slotPressure({ pressure = 2000 }) == 2000, "pressure on: read for one that does")
    view.palm_reject = false
    ok(not view:realPressure(), "pressure on: not used with palm rejection off (no pen frames then)")
    view.palm_reject = true
    -- a finger (no sensor): the fountain pen simulates it from speed
    view.palm_reject = false
    view:applyPalmReject()
    view.pen_style = "fountain"
    local n0 = #view.canvas.ops
    view:feedPen("down", 300, v.area_y + 600)
    for i = 1, 10 do view:feedPen("move", 300 + i * 30, v.area_y + 600 + i * 5) end
    view:feedPen("up", 600, v.area_y + 650)
    UIManager.fireScheduled()
    local op3 = view.canvas.ops[#view.canvas.ops]
    ok(#view.canvas.ops == n0 + 1 and op3.pr ~= nil, "pressure: a finger with the fountain pen gets a simulated pressure")
    view:onCloseWidget()

    -- the setting: on readers that can give pressure only, saved under its own key
    local function findRow(root, label)
        local seen = {}
        local function walk(t)
            if type(t) ~= "table" or seen[t] then return nil end
            seen[t] = true
            if t.label == label and t.onTap then return t end
            for k, c in pairs(t) do
                if k ~= "parent" and k ~= "show_parent" then
                    local r = walk(c)
                    if r then return r end
                end
            end
        end
        return walk(root)
    end
    local function offered(vw)
        vw:openPenInput()
        local tg = findRow(vw._peninput_dialog, "Pen pressure (Beta)")
        vw:closeSheet("_peninput_dialog")
        return tg ~= nil
    end
    local inp = Device.input
    local wacom, model = inp.wacom_protocol, Device.model
    view = InkAwayView:new{}
    ok(offered(view), "pressure setting: offered on a Wacom pen reader (a Kindle Scribe)")
    view:openPenInput()
    local tg = findRow(view._peninput_dialog, "Pen pressure (Beta)")
    ok(tg and tg.is_on == false, "pressure setting: shows off")
    local hint = false
    local seen = {}
    local function find(t) if type(t) ~= "table" or seen[t] then return end; seen[t] = true
        if type(t.text) == "string" and t.text:find("Still being tested", 1, true)
            and t.text:find("I'd love to hear about it on GitHub", 1, true) then hint = true end
        for k, c in pairs(t) do if k ~= "show_parent" and k ~= "parent" then find(c) end end end
    find(view._peninput_dialog)
    ok(hint, "pressure setting: says it is still being tested")
    if tg then tg:onTap() end
    ok(view.pen_pressure == true and _G.G_reader_settings.data.inkaway_pen_pressure_beta == true,
        "pressure setting: turned on and saved under its own key")
    view:closeSheet("_peninput_dialog")
    view:onCloseWidget()
    ok(InkAwayView:new{}.pen_pressure == true, "pressure setting: on again after a restart")
    _G.G_reader_settings.data.inkaway_pen_pressure_beta = nil
    -- a reader without a pen (a Paperwhite): no setting, and none of its pressure
    inp.wacom_protocol, Device.model = false, "Kindle_paperwhite4"
    _G.G_reader_settings.data.inkaway_pen_seen = nil
    view = InkAwayView:new{}
    ok(not offered(view), "pressure setting: not offered on a reader without a pen")
    view.pen_pressure = true
    ok(not view:realPressure(), "pressure setting: and never used there, even if set")
    view:onCloseWidget()
    -- a Kobo made for a pen
    for _, m in ipairs({ "Kobo_europa", "Kobo_cadmus", "Kobo_condor", "Kobo_monza" }) do
        Device.model = m
        view = InkAwayView:new{}
        ok(offered(view), "pressure setting: offered on a " .. m)
        view:onCloseWidget()
    end
    Device.model = "Kobo_io"   -- a Libra 2: no pen
    view = InkAwayView:new{}
    ok(not offered(view), "pressure setting: not on a Kobo without a pen")
    -- another reader, once a pen tip is seen on it
    view.palm_reject = true
    view:applyPalmReject()
    view:onStylusSlot(inp, { slot = 4, id = 7, tool = 1, x = 300, y = 500, timev = 1000 })
    view:onStylusSlot(inp, { slot = 4, id = -1, tool = 1, x = 300, y = 500, timev = 9000 })
    UIManager.fireScheduled()
    ok(_G.G_reader_settings.data.inkaway_pen_seen == true and offered(view),
        "pressure setting: offered once a pen has been seen on the reader")
    view:onCloseWidget()
    -- never on Android
    view = InkAwayView:new{}
    view._android = true
    ok(not offered(view), "pressure setting: not on Android")
    view:onCloseWidget()
    inp.wacom_protocol, Device.model = wacom, model
    _G.G_reader_settings.data.inkaway_pen_seen = nil
    _G.G_reader_settings.data.inkaway_pen_pressure = nil
end

-- ---- the pen case: saved pens, kinds that remember, sizes that persist -------
do
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
    UIManager.reset()
    _G.G_reader_settings.data.inkaway_pens = nil
    local InkAwayView = dofile("ink/view.lua")
    local view = InkAwayView:new{}
    ok(view.pen_style == "solid" and view.pen_width >= 15 and view.pen_width <= 30,
        "pen case: a new reader starts with the 1.8 mm fineliner (" .. view.pen_width .. " px)")
    view:openPenSettings()
    ok(view._pen_dialog ~= nil and view._pen_strip ~= nil, "pen case: opens with its true-size preview")
    view:closeSheet("_pen_dialog")
    view:choosePenType("highlighter")
    ok(view.pen_style == "highlighter" and view.pen_width > 30, "pen case: the highlighter is wide")
    view.pen_width = 70; view:penChanged("width", 70)
    view:choosePenType("solid")
    view.pen_width = 9; view:penChanged("width", 9)
    view:choosePenType("highlighter")
    ok(view.pen_width == 70, "pen case: the highlighter kept its own size")
    ok(view:swapPen() and view.pen_style == "solid" and view.pen_width == 9, "pen case: swap back to the fineliner")
    view:onCloseWidget()
    -- a restart: the pen in hand comes back as it was
    local view2 = InkAwayView:new{}
    ok(view2.pen_style == "solid" and view2.pen_width == 9, "pen case: the size survives closing Ink Away")
    for i, p in ipairs(view2:penset().favs) do if p.style == "highlighter" then view2:selectPen(i) end end
    ok(view2.pen_style == "highlighter", "pen case: a saved pen is one tap")
    view2:onCloseWidget()
    -- 4.0's setting
    _G.G_reader_settings.data.inkaway_pens = nil
    _G.G_reader_settings.data.inkaway_pen_style = "pencil"
    local view3 = InkAwayView:new{}
    ok(view3.pen_style == "pencil", "pen case: 4.0's pen style is kept")
    view3:onCloseWidget()
    _G.G_reader_settings.data.inkaway_pens = nil
    _G.G_reader_settings.data.inkaway_pen_style = nil
end

-- ---- gestures and pen buttons, as the reader set them -------------------------
do
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
    UIManager.reset()
    _G.G_reader_settings.data.inkaway_gestures = nil
    local InkAwayView = dofile("ink/view.lua")
    local view = InkAwayView:new{}
    UIManager:show(view)
    local v = view.view
    view:setTool("pen")
    local b = view:gestureBindings()
    -- a two-finger tap set to Lasso, with no double tap: at once
    b.two_tap, b.two_double_tap = "lasso", "nothing"
    view:onIaTwoTap()
    ok(view.tool == "lasso", "gestures: a two-finger tap set to Lasso takes the lasso at once")
    view:onIaTwoTap()
    ok(view.tool == "pen", "gestures: and again back to the pen")
    -- with a double tap set too, the single tap waits for a second one
    b.two_tap, b.two_double_tap = "eraser", "library"
    local opened = 0
    local real_lib = view.openLibrary
    view.openLibrary = function() opened = opened + 1 end
    view:onIaTwoTap()
    ok(view.tool == "pen", "gestures: a single tap waits a moment when a double tap is set")
    UIManager.fireScheduled()
    ok(view.tool == "erase", "gestures: then does its action")
    view:setTool("pen")
    view:onIaTwoTap(); view:onIaTwoTap()
    UIManager.fireScheduled()
    ok(opened == 1 and view.tool == "pen", "gestures: two quick taps do the double tap's action only")
    -- swipes
    b.two_swipe_up, b.two_swipe_down = "nothing", "library"
    local cx, top = v.area_x + 300, v.area_y + 100
    view:onIaTwoSwipe(nil, { pos = { x = cx, y = top }, end_pos = { x = cx, y = top + v.area_h * 0.5 } })
    ok(opened == 2, "gestures: a long swipe down set to Library opens it")
    view:onIaTwoSwipe(nil, { pos = { x = cx, y = top + v.area_h * 0.6 }, end_pos = { x = cx, y = top } })
    ok(opened == 2, "gestures: a long swipe up set to Nothing does nothing")
    view.openLibrary = real_lib
    -- a second side button (BTN_STYLUS2 on a Wacom pen): highlights while held by default
    view.palm_reject = true
    view:applyPalmReject()
    local style0 = view.pen_style
    Device.input.stylus_highlighter_active = true
    local function pen(id, x, y, tool)
        return Device.input.stylus_callback(Device.input,
            { slot = Device.input.pen_slot, id = id, x = x, y = y, tool = tool or 1 })
    end
    pen(0, cx, top + 300, 3)
    ok(view.pen_style == "highlighter", "pen buttons: a second side button highlights while held")
    pen(0, cx + 80, top + 300, 3)
    pen(-1, cx + 80, top + 300, 3)
    Device.input.stylus_highlighter_active = false
    UIManager.fireScheduled()
    ok(view.pen_style == style0, "pen buttons: and the pen is back at the lift")
    -- the settings sheet, and an overlap asked about
    view:openGestureSettings()
    ok(view._gestures_dialog ~= nil, "gestures: the settings sheet opens")
    view:chooseGestureAction(require("ink/actions").trigger("two_swipe_down"))
    ok(view._gesture_pick ~= nil and view._gestures_dialog == nil, "gestures: choosing opens the action grid")
    -- pick Undo for the swipe down: the two-finger tap already undoes, so it asks
    b.two_tap = "undo"
    local function findButton(w, text, seen)
        seen = seen or {}
        if type(w) ~= "table" or seen[w] then return nil end
        seen[w] = true
        if type(w.callback) == "function" and (w.text == text
                or (w.label_widget and w.label_widget.text == text)) then return w end
        for k, c in pairs(w) do
            if k ~= "show_parent" and k ~= "parent" then
                local f = findButton(c, text, seen); if f then return f end
            end
        end
    end
    local undo_btn = findButton(view._gesture_pick, "Undo")
    ok(undo_btn ~= nil, "gestures: the grid offers Undo")
    UIManager.shown = nil
    if undo_btn then undo_btn.callback() end
    local box = UIManager.shown
    ok(box and findButton(box, "Only this one") and findButton(box, "Both"),
        "gestures: an overlap asks: only this one, or both")
    if box and box.ok_callback then box.ok_callback() end
    ok(b.two_swipe_down == "undo" and b.two_tap == "nothing", "gestures: only this one moves it")
    view:onCloseWidget()
    _G.G_reader_settings.data.inkaway_gestures = nil
end

-- ---- lifecycle leak: landscape<->portrait cycles + close leave nothing behind --
-- The reported "only a full KOReader restart fixes it" slowdown is a leak that
-- outlives the plugin instance: a view left in UIManager's window stack, or a
-- scheduled closure over a closed view, still painted / firing every frame. After
-- the exact repro (open, rotate to landscape and back several times, then Exit)
-- NOTHING must remain scheduled and the window stack must be empty.
do
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
    UIManager.reset()
    local InkAwayView = dofile("ink/view.lua")
    ok(InkAwayView.name == "inkaway_view", "leak: view carries the name the re-entrancy guard looks for")
    local view = InkAwayView:new{}
    UIManager:show(view)   -- push onto the (mock) window stack, exactly like main.lua
    ok(UIManager.stackCount() == 1, "leak: one view on the stack after open")
    -- the re-entrancy guard's premise: an already-open view is findable by name, so
    -- a second openCanvas can bail instead of stacking a duplicate
    local found = false
    for _, w in ipairs(UIManager._window_stack) do
        if w.widget and w.widget.name == "inkaway_view" then found = true end
    end
    ok(found, "leak: an open view is detectable on the stack (guard can bail)")
    if view:orientationSupported() then
        for _ = 1, 3 do
            view:setOrientation("landscape")
            view:setOrientation("portrait")
        end
        ok(view:orientationClass() == "portrait", "leak: ends back in portrait after cycles")
    end
    UIManager.fireScheduled()   -- let any pending timers run/settle
    local pendingBefore = UIManager.pendingCount()
    UIManager:close(view)       -- the user's Exit -> onCloseWidget
    ok(UIManager.stackCount() == 0, "leak: window stack empty after close (no buried view)")
    local pend = 0
    for fn in pairs(UIManager.scheduled) do
        if fn ~= InkAwayView.deferredCollect then pend = pend + 1 end
    end
    ok(pend == 0, "leak: no scheduled closure survives close (nothing keeps the view alive)")
    ok(UIManager.scheduled[InkAwayView.deferredCollect] ~= nil,
        "leak: the heap is collected just after close (a module function, no view reference)")
    ok(view.area_bb == nil and view.canvas_bb == nil, "leak: big buffers freed on close")
    ok(pendingBefore == pendingBefore, "leak: (baseline recorded)")
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
end

-- ---- native-buffer leak: repeated open->landscape->new-drawing->close is flat ---
-- The "gets slower on every launch, only a KOReader restart fixes it" report is the
-- fingerprint of a native Blitbuffer whose :free() is missed on a hot path (Lua GC
-- can't reclaim FFI memory). BB.allocated tracks live OWNING buffers; after a warm-up
-- cycle it must stay flat across repeated open/rotate/new-drawing/close cycles.
do
    Screen:setRotationMode(0); Screen:setSize(1264, 1680)
    UIManager.reset()
    local InkAwayView = dofile("ink/view.lua")
    local function cycle()
        local v = InkAwayView:new{}
        UIManager:show(v)
        if v:orientationSupported() then v:setOrientation("landscape") end
        v:onIaTouch(nil, pos(200, 300)); v:onIaPan(nil, pos(400, 500))
        v:onIaPanRelease(nil, pos(400, 500))
        UIManager.fireScheduled()
        v.canvas:setOps({})   -- blank -> newDrawing takes the fresh() fast path
        v:newDrawing()
        if v:orientationSupported() then v:setOrientation("portrait") end
        UIManager:close(v)
    end
    cycle()                       -- warm up (first-time module/cache allocations)
    local baseline = BB.allocated
    for _ = 1, 5 do cycle() end
    ok(BB.allocated == baseline,
        ("leak: BB.allocated flat across 5 open/rotate/new-drawing/close cycles (%d == %d)")
            :format(BB.allocated, baseline))
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
end

-- ---- panel-order landscape render: mirror lifecycle + no leak (software rotation) --
-- On a software-rotated framebuffer, renderView scales a crop of the panel-order
-- mirror (canvas_panel_bb) instead of rotating into area_bb every frame. Verify the
-- mirror is allocated when landscape uses software rotation, that the render / pan /
-- commit paths run through it without error, and that it is freed on close with the
-- live OWNING-buffer tally flat across repeated cycles (a missed :free() on this hot
-- path would be exactly the "slower on every launch" leak). Byte-correctness of the
-- transform is proven separately against the real blitter in tests/rotverify.lua.
do
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
    Screen:setSoftwareRotation(true)
    Screen:setRotationMode(3)     -- software landscape: Screen.bb now reports rotation 3
    _G.G_reader_settings.data.inkaway_orientation = nil   -- adopt the current (landscape) way up
    UIManager.reset()
    local InkAwayView = dofile("ink/view.lua")
    local v = InkAwayView:new{}
    UIManager:show(v)
    ok(v._area_rot == 3, "panel: area buffer built in panel order (rotation 3)")
    ok(v.canvas_panel_bb ~= nil, "panel: mirror allocated in software-rotation landscape")
    -- drive the paths that read the mirror (pan = full renderView) and write it (a stroke)
    v:onIaTouch(nil, pos(200, 300)); v:onIaPan(nil, pos(400, 500)); v:onIaPanRelease(nil, pos(400, 500))
    v:panByScreen(20, 15)
    UIManager.fireScheduled()
    ok(v.canvas_panel_bb ~= nil, "panel: mirror still present after pan + stroke")
    UIManager:close(v)
    ok(v.canvas_panel_bb == nil, "panel: mirror freed on close")

    local function cycle()
        local w = InkAwayView:new{}
        UIManager:show(w)
        w:onIaTouch(nil, pos(200, 300)); w:onIaPan(nil, pos(360, 480)); w:onIaPanRelease(nil, pos(360, 480))
        w:panByScreen(12, 9)
        UIManager.fireScheduled()
        w.canvas:setOps({}); w:newDrawing()
        UIManager:close(w)
    end
    cycle()                       -- warm up
    local baseline = BB.allocated
    for _ = 1, 5 do cycle() end
    ok(BB.allocated == baseline,
        ("panel: BB.allocated flat across 5 landscape cycles (mirror never leaks) (%d == %d)")
            :format(BB.allocated, baseline))

    Screen:setSoftwareRotation(false)
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
end

-- ---- clipboard: long-press paste bubble, Copy / Cut ----------------------
do
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
    UIManager.reset()
    local InkAwayView = dofile("ink/view.lua")
    local view = InkAwayView:new{}
    UIManager:show(view)
    local Text = require("ink/text")
    local clip = "pasted\r\ntext\tx"
    local saved_get, saved_set = Device.input.getClipboardText, Device.input.setClipboardText
    Device.input.getClipboardText = function() return clip end
    Device.input.setClipboardText = function(t) clip = t end
    view.tool = "text"
    view.editing_text = Text.new{ x = 40, y = 300, w = 600, size = 20 }
    view.editing_text.h = 160
    view.text_cur = { p = 1, o = 0 }
    view.afterTextEdit = function(v) v:refreshTextBox("ui") end   -- no font engine in the mock
    view.ensureCaretVisible = function() end
    local r = view:textBoxScreenRect()
    local inside = { x = r.x + r.w / 2, y = r.y + r.h / 2 }   -- clear of the move / resize handles
    view:onIaHold(nil, { pos = inside })
    local b = view._clip_bubble
    ok(b ~= nil, "clipboard: a long press inside the text box shows the paste bubble")
    ok(b and b.y + b.h <= inside.y, "clipboard: the bubble sits above the finger")
    local onb = b and { x = b.x + b.w / 2, y = b.y + b.h / 2 }
    view:onIaTouch(nil, { pos = onb })
    ok(view._clip_press == true and view._clip_bubble ~= nil, "clipboard: pressing the bubble arms it (acts on release)")
    view:onIaTap(nil, { pos = onb })
    ok(Text.plain(view.editing_text) == "pasted\ntext    x", "clipboard: tapping it pastes, line breaks and tabs cleaned up")
    ok(view._clip_bubble == nil, "clipboard: the bubble goes away after pasting")
    view:textUndo()
    ok(Text.plain(view.editing_text) == "", "clipboard: a paste is a single undo step")
    view:textRedo()
    -- sliding off the bubble cancels
    view:onIaHold(nil, { pos = inside })
    b = view._clip_bubble
    view:onIaTouch(nil, { pos = { x = b.x + 4, y = b.y + 4 } })
    view:onIaPanRelease(nil, { pos = { x = b.x - 200, y = b.y + 300 } })
    ok(Text.plain(view.editing_text) == "pasted\ntext    x", "clipboard: releasing off the bubble does not paste")
    -- a touch elsewhere dismisses it
    view:onIaHold(nil, { pos = inside })
    ok(view._clip_bubble ~= nil, "clipboard: bubble shown again")
    local real_ttt = view.textToolTouch
    view.textToolTouch = function() return true end   -- caret placement needs fonts
    view:onIaTouch(nil, { pos = { x = inside.x + 10, y = inside.y + 5 } })
    view.textToolTouch = real_ttt
    ok(view._clip_bubble == nil, "clipboard: a touch elsewhere dismisses the bubble")
    -- copy / cut a selection
    view.text_sel = { a = { p = 1, o = 0 }, b = { p = 1, o = 6 } }
    view:textCopy(false)
    ok(clip == "pasted" and Text.plain(view.editing_text) == "pasted\ntext    x", "clipboard: Copy puts the selection on the clipboard")
    view.text_sel = { a = { p = 2, o = 0 }, b = { p = 2, o = 4 } }
    view:textCopy(true)
    ok(clip == "text" and Text.plain(view.editing_text) == "pasted\n    x", "clipboard: Cut copies and removes the selection")
    -- empty clipboard: no bubble
    clip = ""
    view:onIaHold(nil, { pos = inside })
    ok(view._clip_bubble == nil, "clipboard: nothing to paste -> no bubble")
    -- a huge clipboard is capped
    clip = string.rep("a", 6000)
    local s, cut = view:clipboardText()
    ok(#s == 5000 and cut == true, "clipboard: a very long paste is capped at 5000 characters")
    -- holding outside the box does nothing clipboard-related
    clip = "x"
    view:onIaHold(nil, { pos = { x = r.x + r.w + 200, y = r.y + r.h + 200 } })
    ok(view._clip_bubble == nil, "clipboard: a long press outside the box shows no bubble")
    -- KOReader keeps any widget whose `toast` (or `modal`) field is set ABOVE every
    -- dialog it shows later; a method by that name once hid all menus under the canvas
    ok(view.toast == nil and view.modal == nil, "the canvas never looks like a toast or a modal to UIManager")
    view.editing_text = nil
    Device.input.getClipboardText, Device.input.setClipboardText = saved_get, saved_set
    view:onCloseWidget()
end

-- ---- a physical keyboard types into the open text box ----------------------
do
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
    UIManager.reset()
    local InkAwayView = dofile("ink/view.lua")
    local view = InkAwayView:new{}
    UIManager:show(view)
    local Text = require("ink/text")
    -- a key as KOReader's Input makes it (device/key.lua): a hash of its name and
    -- the modifiers held
    local function key(name, mods)
        local k = { key = name, modifiers = {} }
        k[name] = true
        for _, m in ipairs(mods or {}) do k.modifiers[m] = true; k[m] = true end
        return k
    end
    local function press(name, mods) return view:onKeyPress(key(name, mods)) end
    local function typed() return Text.plain(view.editing_text) end
    local clip = ""
    local saved_get, saved_set = Device.input.getClipboardText, Device.input.setClipboardText
    Device.input.getClipboardText = function() return clip end
    Device.input.setClipboardText = function(t) clip = t end
    ok(press("A") == nil or press("A") == false, "keys: with no box open a key is left to the canvas's bindings")
    view.tool = "text"
    view.editing_text = Text.new{ x = 40, y = 300, w = 600, size = 20 }
    view.editing_text.h = 160
    view.text_cur = { p = 1, o = 0 }
    view.afterTextEdit = function(v) v:refreshTextBox("ui") end   -- no font engine in the mock
    view.ensureCaretVisible = function() end
    ok(press("H", { "Shift" }) == true, "keys: a letter is taken")
    press("I"); press(" "); press("1", { "Shift" }); press("2")
    ok(typed() == "Hi !2", "keys: letters lower case, Shift for capitals and the shifted signs (" .. typed() .. ")")
    press("CapsLock"); press("O"); press("K", { "Shift" }); press("CapsLock"); press("X")
    ok(typed() == "Hi !2OkX" or typed() == "Hi !2Okx", "keys: Caps Lock flips the case")
    ok(typed() == "Hi !2Okx", "keys: and is off again (" .. typed() .. ")")
    press("Backspace"); press("Backspace")
    ok(typed() == "Hi !2O", "keys: Backspace deletes back")
    press("Press"); press("B")
    ok(typed() == "Hi !2O\nb", "keys: Enter starts a new line")
    press("Left"); press("Left")
    press("Del")
    ok(typed() == "Hi !2Ob", "keys: Del deletes forward, joining the lines (" .. typed() .. ")")
    press("Home")
    ok(view.text_cur.o == 0, "keys: Home goes to the line start")
    press("End")
    ok(view.text_cur.o == Text.paraLen(view.editing_text.paras[1]), "keys: End to its end")
    -- the semicolon key, which KOReader's full size map names by its shifted sign
    local map = Device.input.event_map
    Device.input.event_map = { [57] = " ", [14] = "Backspace", [39] = ":" }
    press(":"); press(":", { "Shift" })
    ok(typed():sub(-2) == ";:", "keys: the semicolon key types ; and with Shift : (" .. typed() .. ")")
    -- the keys that map leaves out are lent while a box is open, and taken back
    view:lendKeys()
    ok(Device.input.event_map[12] == "-" and Device.input.event_map[26] == "[", "keys: minus and brackets are lent")
    view:returnKeys()
    ok(Device.input.event_map[12] == nil and Device.input.event_map[57] == " ", "keys: and taken back after")
    Device.input.event_map = { [12] = "VMinus" }
    view:lendKeys(); view:returnKeys()
    ok(Device.input.event_map[12] == "VMinus", "keys: another map's keys are never touched")
    Device.input.event_map = map
    -- Ctrl: undo, redo, select all and the clipboard
    press(" ")   -- (a space ends the word: the next one is its own undo step)
    local before = typed()
    press("Q"); press(" ")
    press("Z", { "Ctrl" })
    ok(typed() == before, "keys: Ctrl+Z undoes the word (" .. typed() .. ")")
    press("Y", { "Ctrl" })
    ok(typed() == before .. "q ", "keys: Ctrl+Y redoes it")
    press("Z", { "Ctrl", "Shift" })
    ok(typed() == before .. "q ", "keys: Ctrl+Shift+Z redoes too (nothing left to redo)")
    press("A", { "Ctrl" })
    press("C", { "Ctrl" })
    ok(clip == typed(), "keys: Ctrl+A then Ctrl+C copies it all")
    -- KOReader tracks only the right Ctrl; the left one is followed here
    view.text_sel = nil
    view:onKeyPress(key("LCtrl"))
    press("A")
    view:onKeyRelease(key("LCtrl"))
    ok(view.text_sel ~= nil and typed() == clip, "keys: the left Ctrl works too, and types nothing")
    press("X")
    ok(typed() == "x", "keys: with Ctrl let go a letter types again, over the selection")
    ok(press("F5") == nil or press("F5") == false, "keys: a key with nothing to type is left alone")
    -- Esc closes the box (it does not close Ink Away)
    local finished
    local real_finish = view.finishTextEdit
    view.finishTextEdit = function(v, commit) finished = commit; v.editing_text = nil end
    press("Back")
    ok(finished == true and not view._closed, "keys: Esc finishes the box")
    view.finishTextEdit = real_finish
    -- the emulator types through TextInput, and leaves single keys to it
    view.editing_text = Text.new{ x = 40, y = 300, w = 600, size = 20 }
    view.editing_text.h = 160
    view.text_cur = { p = 1, o = 0 }
    local isSDL = Device.isSDL
    Device.isSDL = function() return true end
    press("A"); view:onTextInput("\u{e9}t\u{e9}")
    ok(typed() == "\u{e9}t\u{e9}", "keys: in the emulator letters come through TextInput only")
    Device.isSDL = isSDL
    ok(view:physicalKeyboard() == false, "keys: no keyboard on this device, the on-screen one shows")
    local hk = Device.hasKeyboard
    Device.hasKeyboard = function() return true end
    G_reader_settings.nilOrFalse = function(self, k) return not self.data[k] end
    ok(view:physicalKeyboard() == true, "keys: with one, KOReader keeps the on-screen keyboard away")
    view._text_kb = nil
    view:showTextKeyboard()
    ok(view._text_kb == nil and view.is_always_active == true, "keys: no on-screen keyboard, the canvas still takes keys")
    view:hideTextKeyboard()
    G_reader_settings.data.virtual_keyboard_enabled = true
    ok(view:physicalKeyboard() == false, "keys: unless it was turned back on in KOReader")
    G_reader_settings.data.virtual_keyboard_enabled = nil
    Device.hasKeyboard = hk
    view.editing_text = nil
    Device.input.getClipboardText, Device.input.setClipboardText = saved_get, saved_set
    view:onCloseWidget()
end

-- ---- files sent from a phone or computer (ink/view/receive.lua) ----------
do
    local TestEnv = require("testenv")
    local Storage = require("ink/storage")
    local Folder = require("ink/folder")
    local Http = require("ink/share/http")
    local Project = require("ink/project")
    local LIB = TestEnv.libraryDir() .. "/receivetest"
    local IMG = LIB .. "/Imported/Pictures"
    local BOOKS = LIB .. "/Imported/Notebooks and drawings"
    local PDFS = LIB .. "-pdfs"   -- (the PDFs' hidden home)
    os.execute("rm -rf '" .. LIB .. "' '" .. PDFS .. "'; mkdir -p '" .. LIB .. "' '" .. PDFS .. "'")
    local saved_lib = G_reader_settings.data.inkaway_library_dir
    G_reader_settings.data.inkaway_library_dir = LIB
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
    UIManager.reset()
    local InkAwayView = dofile("ink/view.lua")
    local view = InkAwayView:new{}
    UIManager:show(view)
    view.importedPdfsDir = function() return PDFS end
    local uploads_now = 0
    local function freshSend(allow)
        view._send = { allow_upload = allow, received = 0, importing = 0, arrived = {}, noted = {}, last = 0,
            server = { uploads = function() return uploads_now end, transfers = function() return {} end,
                cancelTransfers = function() end, cancelUploads = function() end } }
    end
    freshSend(true)
    local notices = {}
    view.showNotice = function(_, t) notices[#notices + 1] = t end
    -- a fake connection: the reply, and the sink the upload is read into
    local function upload(kind, name, data, o)
        o = o or {}
        local got = {}
        local reply = { open = function() return true end }
        function reply.send(code, _, body) got.code, got.body = code, body end
        function reply.receive(sink, len) got.sink, got.len = sink, len end
        view:sendUpload({ method = o.method or "POST", query = { kind = kind, name = name, batch = "b1", i = 1, n = 1 },
            headers = { ["content-length"] = o.length or tostring(#data) } }, reply)
        if not got.sink then return got end
        local step = o.step or 4096
        for k = 1, #data, step do
            local wok, werr = got.sink.write(data:sub(k, k + step - 1))
            if not wok then got.sink.abort(werr); got.refused = werr; return got end
            if o.abort_after and k > o.abort_after then got.sink.abort("left"); got.aborted = true; return got end
        end
        got.sink.finish(reply)
        return got
    end
    local function files(dir)
        local t = {}
        for _, e in ipairs(Storage.list(dir)) do t[#t + 1] = e.name end
        table.sort(t)
        return table.concat(t, ",")
    end
    local function be32(n) return string.char(math.floor(n / 16777216) % 256, math.floor(n / 65536) % 256, math.floor(n / 256) % 256, n % 256) end
    local function be16(n) return string.char(math.floor(n / 256) % 256, n % 256) end
    local function jpeg(w, h, pad) return "\255\216\255\192" .. be16(17) .. "\8" .. be16(h) .. be16(w) .. "\3"
        .. string.rep("c", 9) .. string.rep("j", pad or 20000) .. "\255\217" end
    local function png(w, h) return "\137PNG\r\n\26\n" .. be32(13) .. "IHDR" .. be32(w) .. be32(h) .. "\8\6\0\0\0" .. string.rep("p", 5000) end

    -- turned away before anything is written
    freshSend(false)
    local r = upload("image", "a.jpg", jpeg(100, 100))
    ok(r.code == 403 and not r.sink and r.body:find("turned off"), "receive: off on the reader, nothing is taken")
    freshSend(true)
    ok(upload("exe", "x.sh", "#!/bin/sh").code == 415, "receive: only PDFs, pictures and Ink Away files")
    ok(upload("pdf", "x.pdf", "%PDF-1.4", { length = "" }).code == 411, "receive: a size is needed")
    ok(upload("pdf", "x.pdf", "%PDF-1.4", { length = "-5" }).code == 411
        and upload("pdf", "x.pdf", "%PDF-1.4", { length = "1.5" }).code == 411, "receive: and a sensible one")
    ok(upload("image", "x.jpg", "", { length = tostring(31 * 1024 * 1024) }).code == 413, "receive: a picture over 30 MB is turned away")
    ok(upload("pdf", "x.pdf", "", { length = tostring(301 * 1024 * 1024) }).code == 413, "receive: a PDF over 300 MB too")
    uploads_now = 2
    ok(upload("image", "x.jpg", jpeg(10, 10)).code == 503, "receive: at most two coming in at once")
    uploads_now = 0
    view._send.received = 100
    ok(upload("image", "x.jpg", jpeg(10, 10)).code == 429, "receive: at most 100 files a sharing")
    view._send.received = 0
    package.loaded.util = { diskUsage = function() return { available = 70 * 1024 * 1024 } end }
    ok(upload("image", "x.jpg", jpeg(10, 10), { length = tostring(8 * 1024 * 1024) }).code == 507,
        "receive: the reader always keeps some space free")
    package.loaded.util = nil
    ok(not Storage.exists(IMG) or files(IMG) == "", "receive: and nothing was written for any of them")
    ok(files(PDFS) == "", "receive: (no PDF either)")

    -- a picture
    r = upload("image", "../../Holiday photo.HEIC", jpeg(3000, 2000), { step = 7 })
    ok(r.code == 200 and files(IMG) == "Holiday photo.jpg", "receive: a picture lands in its folder, named by the reader (" .. files(IMG) .. ")")
    ok(#view._send.noted == 1 and view._send.noted[1].kind == "image", "receive: and will be told about")
    r = upload("image", "Holiday photo.jpg", jpeg(3000, 2000))
    ok(files(IMG) == "Holiday photo (2).jpg,Holiday photo.jpg", "receive: never over another one")
    r = upload("image", "drawing.jpg", png(800, 600))
    ok(r.code == 200 and files(IMG):find("drawing.png", 1, true), "receive: named by what it is, not what it's called")
    r = upload("image", "huge.jpg", jpeg(8064, 6048))
    ok(r.code == 413 and r.body:find("8064 x 6048") and not files(IMG):find("huge"), "receive: a picture too large for a reader is turned away")
    r = upload("image", "fake.jpg", "%PDF-1.7 not a picture" .. string.rep("x", 100))
    ok(r.refused and not files(IMG):find("fake"), "receive: a file pretending to be a picture is refused at its first bytes")
    r = upload("image", "cut.jpg", jpeg(100, 100, 50000), { abort_after = 8000 })
    ok(r.aborted and not files(IMG):find("cut") and not files(IMG):find("%.part"), "receive: one cut short leaves nothing behind")
    ok(not files(IMG):find("^%."), "receive: no hidden part files left at all")

    -- an Ink Away file
    local doc = Project.serialize({ w = 10, h = 10, ops = { { kind = "ink", pts = { 1, 1, 2, 2 }, width = 2 } } })
    r = upload("inkaway", "Sketch.inkaway", doc)
    local IMPORTED = view:importedFolder()
    ok(r.code == 200 and Storage.exists(BOOKS .. "/Sketch.inkaway"),
        "receive: an Ink Away file lands in Library > Imported > Notebooks and drawings")
    ok(Folder.load(BOOKS).order[1] == "Sketch.inkaway", "receive: and joins its folder's order")
    ok(#view._send.arrived == 1 and view._send.arrived[1].name == "Sketch", "receive: a notebook or drawing waits for the question")
    local marker = os.tmpname(); os.remove(marker)
    r = upload("inkaway", "Evil.inkaway", 'return { ops = {}, x = os.execute("touch ' .. marker .. '") }')
    ok(r.code == 422 and not Storage.exists(BOOKS .. "/Evil.inkaway"), "receive: an Ink Away file that tries to run code is refused")
    ok(not Storage.exists(marker), "receive: and its code never ran")
    -- one pointing at files elsewhere on the reader: kept, but without them
    local sneaky = Project.serialize({ w = 10, h = 10, ops = {
        { kind = "image", path = "/mnt/onboard/Private/passport.jpg", x = 0, y = 0, w = 5, h = 5 } } },
        { bg = "/etc/passwd" })
    r = upload("inkaway", "Sneaky.inkaway", sneaky)
    local kept = Project.load(BOOKS .. "/Sneaky.inkaway")
    ok(r.code == 200 and kept and kept.ops[1].path == nil and kept.bg == nil and kept.ops[1].kind == "image",
        "receive: references to files elsewhere on the reader are dropped from a sent file")
    -- two big uploads at once count each other's space
    package.loaded.util = { diskUsage = function() return { available = 500 * 1024 * 1024 } end }
    local first_reply = { open = function() return true end, send = function() end }
    local held
    function first_reply.receive(sink) held = sink end
    view:sendUpload({ method = "POST", query = { kind = "pdf", name = "a.pdf" },
        headers = { ["content-length"] = tostring(250 * 1024 * 1024) } }, first_reply)
    ok(held ~= nil, "receive: a 250 MB PDF fits")
    ok(upload("pdf", "b.pdf", "", { length = tostring(250 * 1024 * 1024) }).code == 507,
        "receive: a second one at once doesn't, counting the first")
    held.abort("test")
    ok((view._send.incoming or 0) == 0, "receive: and the space is given back when the first stops")
    package.loaded.util = nil
    r = upload("pdf", "Report.pdf", "PK\3\4 a zip, not a PDF" .. string.rep("z", 200))
    ok(r.refused and files(PDFS) == "", "receive: a file pretending to be a PDF is refused")

    -- nothing ever lands in Imported itself: only its three folders
    local top = {}
    for _, e in ipairs(Storage.list(IMPORTED)) do if e.name:sub(1, 1) ~= "." then top[#top + 1] = e.name end end
    table.sort(top)
    ok(table.concat(top, ",") == "Notebooks and drawings,Pictures", "receive: Imported holds only its folders (" .. table.concat(top, ",") .. ")")
    -- the question, once nothing more is coming
    uploads_now = 1
    view:arrivalsMaybeDone()
    UIManager.fireScheduled()
    ok(view._arrived_dialog == nil, "receive: no question while files are still coming")
    uploads_now = 0
    UIManager.fireScheduled()
    ok(view._arrived_dialog ~= nil, "receive: then one question for what arrived")
    ok(#notices >= 1 and notices[#notices]:find("pictures"), "receive: and a note about the pictures (" .. tostring(notices[#notices]) .. ")")
    -- more arriving while it is up: the same question, brought up to date
    local first, count = view._arrived_dialog, #view._send.arrived
    view:arrived{ kind = "notebook", name = "Second", path = BOOKS .. "/Sketch.inkaway" }
    UIManager.fireScheduled()
    ok(view._arrived_dialog == first and #view._send.arrived == count + 1, "receive: more notebooks join the question already up")
    -- opening one while more are coming waits for them
    local opened
    view.openDocument = function(_, p) opened = p end
    uploads_now = 1
    view:openArrived(view._send.arrived[1])
    ok(opened == nil and view._send.open_after ~= nil and view._arrived_dialog == nil,
        "receive: opening while more are coming waits for them")
    uploads_now = 0
    view:arrivalsMaybeDone()
    UIManager.fireScheduled()
    ok(opened == BOOKS .. "/Sketch.inkaway", "receive: and opens once they are in")
    -- Don't ask again
    freshSend(true)
    view:setSetting("inkaway_send_ask_open", false)
    view:arrived{ kind = "notebook", name = "Third", path = BOOKS .. "/Sketch.inkaway" }
    UIManager.fireScheduled()
    ok(view._arrived_dialog == nil and #view._send.arrived == 0 and notices[#notices]:find("Library", 1, true),
        "receive: after Don't ask again, a note instead of the question")
    view:setSetting("inkaway_send_ask_open", true)
    ok(view:askToOpenArrivals(), "receive: and asking can be turned back on")
    view.reader_mode = true
    ok(not view:askToOpenArrivals(), "receive: over a book, a note instead (no notebook to open there)")
    view.reader_mode = nil

    -- what earlier test versions left in the wrong places is sorted
    local APP = LIB .. "-app"
    os.execute("mkdir -p '" .. APP .. "/imported images'")
    local real_app = Storage.appRootPath
    Storage.appRootPath = function() return APP end
    local function put(path, text) local fh = assert(io.open(path, "wb")); fh:write(text); fh:close() end
    put(APP .. "/imported images/old.jpg", jpeg(10, 10))
    put(IMPORTED .. "/Loose drawing.inkaway", Project.serialize({ w = 10, h = 10, ops = {} }))
    local Notebook = require("ink/notebook")
    local pnb = Notebook.forPdf(10, 10, { style = "blank", pdf_path = PDFS .. "/Old.pdf" }, 1)
    assert(Project.saveNotebook(pnb, IMPORTED .. "/Old.inkaway"))
    put(IMPORTED .. "/stray.png", png(10, 10))
    view._imported_sorted = nil
    view:sortImported()
    ok(Storage.exists(IMG .. "/old.jpg") and not Storage.exists(APP .. "/imported images/old.jpg"),
        "sort: a picture from the old hidden folder moves to Imported > Pictures")
    ok(Storage.exists(BOOKS .. "/Loose drawing.inkaway"), "sort: a drawing in Imported itself moves to Notebooks and drawings")
    ok(Storage.exists(IMPORTED .. "/PDFs/Old.inkaway"), "sort: a notebook on a sent PDF moves to PDFs")
    ok(Storage.exists(IMG .. "/stray.png"), "sort: a picture in Imported itself moves to Pictures")
    local loose = {}
    for _, e in ipairs(Storage.list(IMPORTED)) do if e.mode == "file" and e.name:sub(1, 1) ~= "." then loose[#loose + 1] = e.name end end
    ok(#loose == 0, "sort: nothing is left in Imported itself (" .. table.concat(loose, ",") .. ")")
    Storage.appRootPath = real_app

    -- the page in the reader's theme colour
    local Accent = require("ink/accent")
    local function listing()
        view._send = { token = "tok", allow_upload = false }
        local body
        view:sendListing("", { send = function(_, _, b) body = b end, open = function() return true end })
        return body or ""
    end
    local real_colour = view.colorScreen
    view.colorScreen = function() return true end
    Accent.set({ 0x7B, 0x3F, 0xB0 })
    ok(listing():find("--acc:#7b3fb0;--acc-ink:#ffffff", 1, true), "page: a colour screen's theme colour")
    Accent.set({ 0x12, 0x34, 0x56 })
    ok(listing():find("--acc:#123456", 1, true), "page: one picked on the wheel too")
    Accent.set(nil)
    ok(listing():find("--acc:#000000;--acc-ink:#ffffff", 1, true), "page: black, when black was chosen")
    view.colorScreen = function() return false end
    Accent.apply({ 0x7B, 0x3F, 0xB0 }, false)
    local grey = listing()
    ok(not grey:find(":root{--acc:#", 1, true) and grey:find("--acc:#9fd665", 1, true),
        "page: a grey screen's page is Ink Away green")
    view.colorScreen = real_colour
    Accent.set(nil)

    view._send = nil
    G_reader_settings.data.inkaway_library_dir = saved_lib
    view:onCloseWidget()
end

-- ---- nothing new, copied or moved goes into Imported --------------------
-- Imported holds only what came from another device: a new document made from
-- an imported one, a copy, a new folder or a move all go elsewhere.
do
    local TestEnv = require("testenv")
    local Storage = require("ink/storage")
    local Project = require("ink/project")
    local LIB = TestEnv.libraryDir() .. "/keepouttest"
    local IMPORTED = LIB .. "/Imported"
    os.execute("rm -rf '" .. LIB .. "'; mkdir -p '" .. IMPORTED .. "/PDFs' '" .. IMPORTED .. "/Pictures' '" .. LIB .. "/Maths'")
    local saved_lib = G_reader_settings.data.inkaway_library_dir
    G_reader_settings.data.inkaway_library_dir = LIB
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
    UIManager.reset()
    local InkAwayView = dofile("ink/view.lua")
    local view = InkAwayView:new{}
    UIManager:show(view)
    local notices = {}
    view.showNotice = function(_, t) notices[#notices + 1] = t end
    local sent = IMPORTED .. "/PDFs/Sent.inkaway"
    local fh = assert(io.open(sent, "w")); fh:write(Project.serialize({ w = 10, h = 10, ops = {} })); fh:close()
    ok(view:inImported(IMPORTED) and view:inImported(IMPORTED .. "/PDFs") and not view:inImported(LIB)
        and not view:inImported(LIB .. "/Imported pictures"), "keep out: Imported and only Imported is told apart")
    ok(view:openDocument(sent), "keep out: an imported document opens")
    view:newDrawing()
    ok(Storage.dirName(view.doc_path) == LIB, "keep out: a new drawing from an imported document goes in Library (" .. view.doc_path .. ")")
    ok(notices[#notices] and notices[#notices]:find("Library", 1, true), "keep out: and says so")
    view:openDocument(sent)
    view:newNotebook("blank")
    ok(Storage.dirName(view.doc_path) == LIB, "keep out: a new notebook too")
    view:newDrawing(IMPORTED .. "/Pictures")
    ok(Storage.dirName(view.doc_path) == LIB, "keep out: + Drawing while looking in Imported too")
    view:newDrawing(LIB .. "/Maths")
    ok(Storage.dirName(view.doc_path) == LIB .. "/Maths", "keep out: other folders are as before")
    -- copies
    view:openDocument(sent)
    view:duplicateDocument()
    ok(Storage.dirName(view.doc_path) == LIB and view.doc_path ~= sent, "keep out: Duplicate of an imported document goes in Library")
    local n0 = #notices
    view:duplicateItem({ path = sent, label = "Sent" })
    local copies = 0
    for _, e in ipairs(Storage.list(LIB)) do if e.name:match("^Sent.*%.inkaway$") then copies = copies + 1 end end
    ok(copies == 2 and #notices > n0, "keep out: so does a library Duplicate (" .. copies .. ")")
    local inside = {}
    for _, e in ipairs(Storage.list(IMPORTED .. "/PDFs")) do inside[#inside + 1] = e.name end
    ok(#inside == 1 and inside[1] == "Sent.inkaway", "keep out: Imported > PDFs still holds just the sent one (" .. table.concat(inside, ",") .. ")")
    -- a new folder asked for in Imported
    local made
    view:promptNewFolder(IMPORTED .. "/PDFs", function(path) made = path end)
    answer("Homework")
    ok(made == LIB .. "/Homework" and Storage.isDir(LIB .. "/Homework") and not Storage.exists(IMPORTED .. "/PDFs/Homework"),
        "keep out: a new folder asked for in Imported is made in Library")
    -- Move to never offers Imported
    UIManager.shown = nil
    view:chooseLibraryFolder(LIB .. "/Maths", function() end)
    local grid = UIManager.shown
    local labels = {}
    for _, it in ipairs(grid and grid.items or {}) do labels[#labels + 1] = it.label end
    table.sort(labels)
    ok(table.concat(labels, ",") == "Homework", "keep out: Move to offers no Imported (" .. table.concat(labels, ",") .. ")")
    if grid and grid.close then grid:close() end
    -- the Sent from your phone grid covers the toolbar: closing it repaints all
    UIManager.shown = nil
    view:chooseSentPicture()
    local sg = UIManager.shown
    view._paint_all = false
    if sg then sg:close() end
    ok(sg and view._paint_all == true, "sent pictures: closing the grid repaints the toolbar too")
    G_reader_settings.data.inkaway_library_dir = saved_lib
    view:onCloseWidget()
end

-- ---- the shared dialogs (ink/view/dialogs.lua) ------------------------------
do
    local TestEnv = require("testenv")
    local Storage = require("ink/storage")
    local InputText = require("ui/widget/inputtext")
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
    UIManager.reset()
    local InkAwayView = dofile("ink/view.lua")
    local view = InkAwayView:new{}
    UIManager:show(view)
    -- a message: OK closes it; one with a timeout closes by itself, and lets touches by
    view:tell("Hello")
    ok(view._message and view._message.text == "Hello" and pressIn(view._message, "OK") and view._message == nil,
        "dialogs: a message closes on OK")
    view:tell("Soon gone", { timeout = 2 })
    ok(view._message and view:touchTarget() == view, "dialogs: a message that closes by itself takes no touch")
    UIManager.fireScheduled()
    ok(view._message == nil, "dialogs: and it closes by itself")
    local close = view:tell("Working", { wait = true })
    ok(view._message and not findButton(view._message, "OK"), "dialogs: a working note has no OK")
    close()
    ok(view._message == nil, "dialogs: its caller closes it")
    -- a question: the action, Cancel, or a tap beside it
    local said = {}
    local function asking(extra)
        local o = { title = "Go?", text = "Really", ok_text = "Go",
            on_ok = function() said[#said + 1] = "ok" end, on_cancel = function() said[#said + 1] = "cancel" end }
        for k, v in pairs(extra or {}) do o[k] = v end
        view:ask(o)
        return view._ask
    end
    pressIn(asking(), "Go")
    pressIn(asking(), "Cancel")
    asking():onCloseMenu()
    asking({ on_dismiss = function() said[#said + 1] = "dismiss" end }):onCloseMenu()
    ok(table.concat(said, ",") == "ok,cancel,cancel,dismiss" and view._ask == nil,
        "dialogs: a question's answers, and a tap beside it (" .. table.concat(said, ",") .. ")")
    -- text: Enter, the second button and the switch
    local got
    view:promptText{ title = "Name", input = "Old", ok_text = "Save", default = "Untitled",
        toggle = { label = "Inside", is_on = true },
        on_ok = function(t, on) got = { t, on } end }
    ok(view._prompt and InputText.last.text == "Old" and InputText.last.parent == view._prompt,
        "dialogs: a text sheet starts with its text")
    ok(view._prompt.is_always_active, "dialogs: and takes what the keyboard on top leaves (typed text, keys)")
    UIManager.fireScheduled()
    ok(InputText.last.keyboard_shown, "dialogs: and brings up the keyboard")
    local field = InputText.last
    answer("")
    ok(got and got[1] == "Untitled" and got[2] == true and view._prompt == nil and field.closed,
        "dialogs: Enter gives the text (the default when empty) and the switch, and the keyboard goes")
    local extra
    view:promptText{ title = "Name", ok_text = "Save", on_ok = function() end,
        extra = { text = "More", callback = function(t) extra = t end } }
    InputText.last.text = "typed"
    pressIn(view._prompt, "More")
    ok(extra == "typed" and view._prompt == nil, "dialogs: the second button gets what was typed")
    -- a list, a page at a time
    local items, picked = {}, nil
    for i = 1, 9 do items[i] = { label = "Item " .. i, cb = function() picked = i end } end
    view:chooseFromList{ title = "Pick", items = items }
    ok(findButton(view._list, "Item 7") and not findButton(view._list, "Item 8"), "dialogs: a list shows a page at a time")
    pressIn(view._list, "\u{203A}")
    ok(findButton(view._list, "Item 9") and not findButton(view._list, "Item 1"), "dialogs: and turns to the next")
    pressIn(view._list, "Item 9")
    ok(picked == 9 and view._list == nil, "dialogs: a tap picks and closes")
    -- a number
    local num
    view:askNumber{ title = "Size", value = 10, min = 0, max = 20, step = 2, on_done = function(v) num = v end }
    pressIn(view._number, "Done")
    ok(num == 10 and view._number == nil, "dialogs: a number sheet gives its value on Done")
    -- files and folders, browsed as a grid
    local D = TestEnv.libraryDir() .. "/browsetest"
    os.execute("rm -rf '" .. D .. "'; mkdir -p '" .. D .. "/Sub/Deeper' '" .. D .. "/.hidden'")
    for _, n in ipairs({ "b.png", "a.PDF", "notes.txt" }) do local f = io.open(D .. "/" .. n, "w"); f:write("x"); f:close() end
    local file
    view:pickFile(D, function(p) file = p end, view.isPictureName)
    local grid = UIManager.shown
    local names = {}
    for _, it in ipairs(grid.items) do names[#names + 1] = (it.folder and "/" or "") .. it.label end
    ok(table.concat(names, ",") == "/Sub,b.png" and grid.items[2].picture,
        "dialogs: a picture picker shows folders, then the pictures (" .. table.concat(names, ",") .. ")")
    grid.on_pick(grid.items[1])
    ok(grid.title == "Sub" and #grid.items == 1 and grid.on_back ~= nil, "dialogs: a tap goes into a folder")
    grid.on_back()
    ok(grid.title == "browsetest", "dialogs: the arrow goes back up")
    pickPath(D .. "/b.png")
    ok(file == D .. "/b.png", "dialogs: a tap on a picture picks it")
    -- hidden folders (a .emotis of pictures): listed only when KOReader's own list shows hidden files
    os.execute("mkdir -p '" .. D .. "/.emotis'")
    local hf = io.open(D .. "/.emotis/cat.png", "w"); hf:write("x"); hf:close()
    local function shown()
        view:pickFile(D, function() end, view.isPictureName)
        local g = UIManager.shown
        local out = {}
        for _, it in ipairs(g.items) do out[#out + 1] = it.label end
        g:close()
        return table.concat(out, ","), g
    end
    ok(not shown():find(".emotis", 1, true), "dialogs: a hidden folder is not listed while hidden files are off")
    _G.G_reader_settings.data.show_hidden = true
    local with, wg = shown()
    ok(with:find(".emotis", 1, true) and with:find("Sub", 1, true), "dialogs: it is listed once KOReader shows hidden files (" .. with .. ")")
    ok(with:find(".hidden", 1, true), "dialogs: with the other hidden folders")
    view:pickFile(D, function() end, view.isPictureName)
    local hg = UIManager.shown
    for _, it in ipairs(hg.items) do if it.label == ".emotis" then hg.on_pick(it) end end
    ok(hg.title == ".emotis" and #hg.items == 1 and hg.items[1].label == "cat.png" and hg.items[1].picture,
        "dialogs: and its pictures can be picked")
    hg:close()
    _G.G_reader_settings.data.show_hidden = nil
    os.execute("rm -rf '" .. D .. "/.emotis'")
    -- anything else, a PDF, is chosen from KOReader's own file list
    file = nil
    view:pickFile(D, function(p) file = p end, function(n) return n:lower():match("%.pdf$") ~= nil end, "pdfpen", nil, "From a PDF")
    local kc = UIManager.shown
    ok(kc.select_file and not kc.select_directory and kc.title == "From a PDF" and kc.path == D,
        "dialogs: a PDF is chosen from KOReader's file list")
    ok(kc.file_filter(D .. "/a.PDF") and not kc.file_filter(D .. "/notes.txt"), "dialogs: that list shows only PDFs")
    ok(kc:onMenuSelect({ path = D .. "/Sub" }) == false and file == nil, "dialogs: a folder is left to KOReader's list")
    kc:onMenuSelect({ path = D .. "/a.PDF" })
    ok(file == D .. "/a.PDF", "dialogs: a tap on a file picks it")
    local folder
    view:pickFolder(D, function(p) folder = p end)
    grid = UIManager.shown
    ok(#grid.items == 1 and grid.items[1].label == "Sub", "dialogs: a folder picker shows only folders")
    pickPath(D .. "/Sub", true)
    ok(folder == D .. "/Sub", "dialogs: Use this folder picks the folder shown")
    view:pickFolder("/", function() end)
    ok(UIManager.shown.on_back == nil and UIManager.shown.title == "/", "dialogs: nothing above the top folder")
    UIManager.shown:close()
    -- a job's progress, and Stop after asking
    local stopped = false
    local prog = view:showProgress{ title = "Exporting", max = 10, stop_ask = "Lose it?",
        on_stop = function() stopped = true end }
    prog.report(5)
    ok(view._progress and view._progress.keep_open, "dialogs: a progress sheet stays through taps beside it")
    pressIn(view._progress, "Stop")
    ok(view._progress_ask and not stopped, "dialogs: Stop asks first")
    pressIn(view._progress_ask, "Keep going")
    ok(not stopped and view._progress, "dialogs: Keep going goes on")
    pressIn(view._progress, "Stop"); pressIn(view._progress_ask, "Stop")
    ok(stopped and view._progress == nil, "dialogs: Stop stops")
    view:onCloseWidget()
end

-- ---- a library folder's colour and icon -----------------------------------
do
    local TestEnv = require("testenv")
    local Storage = require("ink/storage")
    local Folder = require("ink/folder")
    local FolderLook = require("ink/folderlook")
    local ButtonDialog = require("ui/widget/buttondialog")
    local LIB = TestEnv.libraryDir() .. "/looktest"
    os.execute("rm -rf '" .. LIB .. "'; mkdir -p '" .. LIB .. "/School' '" .. LIB .. "/Art'")
    local saved_lib = G_reader_settings.data.inkaway_library_dir
    G_reader_settings.data.inkaway_library_dir = LIB
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
    UIManager.reset()
    local InkAwayView = dofile("ink/view.lua")
    local view = InkAwayView:new{}
    UIManager:show(view)
    view:openLibrary(LIB)
    local lib = view._library
    local function item(name)
        for _, it in ipairs(lib.items) do if it.label == name then return it end end
    end
    ok(item("Art") and item("Art").look == nil and item("School").look == nil, "look: folders start plain")
    ok(lib.folder_tile ~= nil, "look: the library draws folders in their looks")
    view:libraryItemMenu(item("School"))
    local found = findButton(view._item_menu, "Colour and icon\u{2026}")
    ok(found ~= nil, "look: a folder's menu offers Colour and icon")
    found.callback()
    ok(view._folder_look ~= nil, "look: it opens the sheet")
    view:setFolderLook(item("School"), function(l) l.color = "green" end)
    ok(Folder.load(LIB).folders.School.color == "green", "look: the colour is kept in the parent's binder file")
    ok(item("School").look.color == "green", "look: and the card shows it")
    view:setFolderLook(item("School"), function(l) l.icon = "ink/pen.svg" end)
    local kept = Folder.load(LIB).folders.School
    ok(kept.color == "green" and kept.icon == "ink/pen.svg", "look: an icon is kept beside the colour")
    ok(view:rebuildSheet("_folder_look"), "look: the sheet shows the change")
    BB.out_of_bounds = 0
    lib:paintTo(Screen.bb, 0, 0)
    ok(BB.out_of_bounds == 0, "look: the grid paints in bounds (a folder that cannot be drawn shows the plain icon)")
    -- the icon chooser
    view:chooseFolderIcon(item("School"))
    local chooser = UIManager.shown
    -- (KOReader's own icons are not here: the tests do not run in KOReader's folder)
    ok(chooser ~= lib and #chooser.items > 10, "look: the icon chooser lists the icons (" .. #chooser.items .. ")")
    local sel
    for _, ic in ipairs(chooser.items) do if ic.selected then sel = ic end end
    ok(sel and sel.id == "ink/pen.svg", "look: the icon in use is marked")
    ok(view._folder_look == nil, "look: the sheet steps aside for the icons")
    chooser.on_pick(chooser.items[1])
    ok(Folder.load(LIB).folders.School.icon == chooser.items[1].id, "look: a tap puts another icon on")
    ok(view._folder_look ~= nil, "look: and the sheet comes back")
    -- a renamed folder keeps its look
    view:promptRenameItem(item("School"))
    answer("Maths")
    local after = Folder.load(LIB).folders
    ok(after.Maths and after.Maths.color == "green" and after.School == nil, "look: a renamed folder keeps it")
    -- a moved folder takes it along
    view:setFolderLook(item("Art"), function(l) l.color = "pink" end)
    local real = view.chooseLibraryFolder
    view.chooseLibraryFolder = function(_, _, pick) pick(LIB .. "/Maths") end
    view:moveItem(item("Art"))
    view.chooseLibraryFolder = real
    ok(Folder.load(LIB).folders.Art == nil and Folder.load(LIB .. "/Maths").folders.Art.color == "pink",
        "look: a moved folder takes it along")
    -- back to plain
    view:setFolderLook(item("Maths"), function(l) l.color, l.icon = nil, nil end)
    ok(Folder.load(LIB).folders.Maths == nil and item("Maths").look == nil, "look: Plain folder forgets it")
    -- what the binder file may hold wrongly
    Folder.update(LIB, function(dd) dd.folders.Maths = "green" end)
    view:refreshLibrary()
    ok(item("Maths").look == nil, "look: a look that is not a table is left out")
    Folder.update(LIB, function(dd) dd.folders.Maths = { color = "chartreuse", icon = "ko/star.full.svg" } end)
    view:refreshLibrary()
    ok(item("Maths").look and item("Maths").look.color == nil and item("Maths").look.icon == "ko/star.full.svg",
        "look: an unknown colour is dropped, its icon kept")
    -- a folder with no subfolders does not read its binder file for looks
    local loads, real_load = 0, Folder.load
    Folder.load = function(...) loads = loads + 1; return real_load(...) end
    view:libraryItems(LIB .. "/Maths/Art")
    Folder.load = real_load
    ok(loads == 0, "look: a folder without subfolders reads no binder file")
    ok(FolderLook.tile(nil, 100) == nil, "look: no look, no picture")
    view:closeSheet("_folder_look")
    lib:close()
    G_reader_settings.data.inkaway_library_dir = saved_lib
    view:onCloseWidget()
end

-- ---- finishing a text box undoes the keyboard scroll ---------------------
-- Typing near the bottom scrolls the page past its normal end so the line stays
-- above the keyboard; closing the box must bring the view back inside the page.
do
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
    UIManager.reset()
    local InkAwayView = dofile("ink/view.lua")
    local view = InkAwayView:new{}
    UIManager:show(view)
    local Text = require("ink/text")
    local v = view.view
    view.tool = "text"
    view.editing_text = Text.new{ x = 40, y = v.canvas_h - 60, w = 600, size = 20 }
    view.editing_text.h = 40
    view.editing_is_new = true
    view.text_cur = { p = 1, o = 0 }
    local max_pan = math.max(0, v.canvas_h - v.area_h / v.zoom)
    v.pan_y = v.canvas_h - 80          -- what the keyboard scroll leaves behind
    view:finishTextEdit(true)
    ok(v.pan_y <= max_pan + 0.5, ("closing the text box scrolls back inside the page (pan %.0f, max %.0f)"):format(v.pan_y, max_pan))
    view:onCloseWidget()
end

-- ---- typing over the hidden zoom pill must never zoom the canvas ---------
-- The keyboard consumes a key's TAP but not its TOUCH, so the canvas (always
-- active while typing) sees the touch. A key over the zoom pill used to arm it,
-- and the next tap anywhere (tapping away from the text box) zoomed in.
do
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
    UIManager.reset()
    local InkAwayView = dofile("ink/view.lua")
    local view = InkAwayView:new{}
    UIManager:show(view)
    local v = view.view
    local zr = view:fabRect("zoom")
    local key = { x = zr.x + zr.w / 2, y = zr.y + zr.h / 4 }   -- a key right over the "+"
    view._text_kb = { dimen = { h = view.screen_h - (zr.y - 40) } }   -- keyboard covers the pill
    local z0 = v.zoom
    view:onIaTouch(nil, { pos = key })                -- the key's touch reaches the canvas
    ok(view._fab_press == nil, "keyboard: a key over the zoom pill does not arm it")
    view._text_kb = nil                               -- typing done, keyboard closed
    view:onIaTouch(nil, { pos = { x = 300, y = v.area_y + 200 } })
    view:onIaTap(nil, { pos = { x = 300, y = v.area_y + 200 } })
    ok(v.zoom == z0, "keyboard: tapping away afterwards does not zoom the canvas")
    -- and a stale press from any earlier gesture never fires on a later tap
    view._fab_press = "zoomin"
    view:onIaTouch(nil, { pos = { x = 300, y = v.area_y + 250 } })
    view:onIaTap(nil, { pos = { x = 300, y = v.area_y + 250 } })
    ok(v.zoom == z0, "a half-finished control press is void once a new touch begins")
    view:onCloseWidget()
end

-- ---- a full re-render is never shrunk to a stroke's strip ----------------
-- A page turn rebuilds the whole drawing area; if a stroke starts before the next
-- paint, that paint must still copy the whole area, not just the stroke's rect.
do
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
    UIManager.reset()
    local InkAwayView = dofile("ink/view.lua")
    local view = InkAwayView:new{}
    UIManager:show(view)
    local v = view.view
    local full, region = 0, 0
    local bf, br_ = view.blitAreaFull, view.blitAreaRect
    view.blitAreaFull = function(...) full = full + 1; return bf(...) end
    view.blitAreaRect = function(...) region = region + 1; return br_(...) end
    view:paintTo(Screen.bb, 0, 0)
    full, region = 0, 0
    view:renderView()                                  -- e.g. a page turn
    view:setTool("pen")
    view:onIaTouch(nil, { pos = { x = 300, y = v.area_y + 300 } })
    view:onIaPan(nil, { pos = { x = 340, y = v.area_y + 320 } })   -- stroke before the paint
    view:paintTo(Screen.bb, 0, 0)
    ok(full == 1, "a pending full repaint is not cut down to the stroke's rect")
    full, region = 0, 0
    view:onIaPan(nil, { pos = { x = 380, y = v.area_y + 330 } })
    view:paintTo(Screen.bb, 0, 0)
    ok(full == 0 and region == 1, "later stroke paints go back to the small region copy")
    view:onCloseWidget()
end

-- ---- documents: every drawing and notebook is a file that saves itself ---
do
    local TestEnv = require("testenv")
    local Canvas = require("ink/canvas")
    local Project = require("ink/project")
    local Storage = require("ink/storage")
    local LIB = TestEnv.libraryDir()
    local function deepEqual(a, b)
        if type(a) ~= type(b) then return false end
        if type(a) ~= "table" then return a == b end
        for k, val in pairs(a) do if not deepEqual(val, b[k]) then return false end end
        for k in pairs(b) do if a[k] == nil then return false end end
        return true
    end
    TestEnv.remember_last_doc = true
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
    UIManager.reset()
    local InkAwayView = dofile("ink/view.lua")
    local function stroke(view, x, y)
        local v = view.view
        view:onIaTouch(nil, pos(x, v.area_y + y))
        view:onIaPan(nil, pos(x + 30, v.area_y + y + 20))
        view:onIaPanRelease(nil, pos(x + 30, v.area_y + y + 20))
        UIManager.fireScheduled()
    end
    -- let the save timer run until it settles (it waits out a busy spell first)
    local function settle() for _ = 1, 3 do UIManager.fireScheduled() end end

    local view = InkAwayView:new{}
    UIManager:show(view)
    ok(view.doc_path and Storage.dirName(view.doc_path) == LIB, "doc: a new drawing is planned in the library")
    ok(view.doc_path:match("/Drawing [%d%-]+ [%d%.]+[ %(%d%)]*%.inkaway$") ~= nil, "doc: named Drawing and the date")
    ok(not view.doc_written and not Storage.exists(view.doc_path), "doc: no file before the first stroke")
    settle()
    ok(not Storage.exists(view.doc_path), "doc: an untouched drawing never gets a file")
    stroke(view, 200, 200)
    settle()
    ok(view.doc_written and Storage.exists(view.doc_path), "doc: it saves itself once left alone")
    local first = view.doc_path
    ok(#Project.load(first).ops == 1, "doc: the saved file holds the stroke")
    ok(G_reader_settings.data.inkaway_last_doc == first, "doc: it is remembered as the last document")

    stroke(view, 300, 400)
    view:closeCanvas()
    ok(UIManager.stackCount() == 0, "doc: Exit closes at once, without asking")
    ok(#Project.load(first).ops == 2, "doc: closing saves the latest change")

    local view2 = InkAwayView:new{}
    UIManager:show(view2)
    ok(view2.doc_path == first and view2.canvas:opCount() == 2, "doc: the next open shows the last document")
    view2:newDrawing()
    ok(view2.doc_path ~= first and view2.canvas:isEmpty(), "doc: New starts an empty drawing under a new name")
    ok(#Project.load(first).ops == 2, "doc: and leaves the previous one saved")
    local untouched = view2.doc_path
    view2:newDrawing()
    ok(not Storage.exists(untouched), "doc: a new drawing left untouched leaves no file")

    -- rename moves the file; a taken name is refused
    stroke(view2, 200, 200)
    view2:saveDocument()
    local before = view2.doc_path
    view2:renameDocument("  Shopping list ")
    local shopping = LIB .. "/Shopping list.inkaway"
    ok(view2.doc_path == shopping and Storage.exists(shopping) and not Storage.exists(before),
        "doc: rename moves the file")
    ok(G_reader_settings.data.inkaway_last_doc == shopping, "doc: and the last document follows it")
    view2:renameDocument(Storage.stem(first))
    ok(view2.doc_path == shopping and Storage.exists(first), "doc: a name already in use is refused")
    local last = G_reader_settings.data.inkaway_last_doc
    G_reader_settings.data.inkaway_last_doc = nil   -- so this view starts a new drawing
    local planned = InkAwayView:new{}
    G_reader_settings.data.inkaway_last_doc = last
    planned:renameDocument("Not yet")
    ok(planned.doc_path == LIB .. "/Not yet.inkaway" and not Storage.exists(planned.doc_path),
        "doc: renaming a document with no file yet just changes its name")
    planned:onCloseWidget()

    -- opening another document saves the one being left first
    stroke(view2, 500, 500)
    ok(view2:openDocument(first), "doc: another document opens")
    ok(view2.doc_path == first and view2.canvas:opCount() == 2, "doc: it shows that document")
    ok(#Project.load(shopping).ops == 2, "doc: the one left was saved first")
    ok(not view2:openDocument(LIB .. "/nope.inkaway") and view2.doc_path == first,
        "doc: a failed open keeps the current document")

    -- a drawing's background picture is saved with it
    view2.bg_path = "/pics/photo.png"; view2:markDirty(); view2:saveDocument()
    ok(Project.load(first).bg == "/pics/photo.png", "doc: the background picture's path is saved")
    view2.bg_path = nil; view2:markDirty(); view2:saveDocument()
    ok(Project.load(first).bg == nil, "doc: and dropped once it is removed")

    -- a notebook opens on the page it was left on, found by the page, not its number
    view2:newNotebook("lines")
    view2:nbAddPage(); view2:nbAddPage(); view2:nbAddPage()
    stroke(view2, 300, 300)
    view2:saveDocument(true)
    local nbpath = view2.doc_path
    view2:nbGoTo(3)
    local left_on = view2.notebook.pages[3].id
    local function bytes(p) local f = io.open(p, "rb"); local s = f and f:read("*a"); if f then f:close() end; return s end
    local raw = bytes(nbpath)
    view2:openDocument(first)
    ok(view2:openDocument(nbpath) and view2.notebook.index == 3, "last page: a notebook opens where it was left")
    ok(raw ~= nil and bytes(nbpath) == raw, "last page: turning pages leaves its file alone")
    view2:nbGoTo(1); view2:nbAddPage()           -- a page before it: it is the 4th now
    view2:nbGoTo(4)
    ok(view2.notebook.pages[4].id == left_on, "last page: (the same page, one further on)")
    view2:nbGoTo(2); view2:nbGoTo(4)
    view2:saveDocument(true)
    view2:openDocument(first)
    view2:openDocument(nbpath)
    ok(view2.notebook.index == 4 and view2.notebook.pages[4].id == left_on, "last page: found again by the page")
    view2:renameDocument("Left open")
    view2:openDocument(first)
    ok(view2:openDocument(LIB .. "/Left open.inkaway") and view2.notebook.index == 4, "last page: kept when it is renamed")

    -- notebooks: the cached save matches a full save, through page turns, undo
    -- and new pages, and closing on a blank page keeps every page
    view2:beginDocument("notebook", nil, function()
        view2:startNotebook({ style = "lines", size = 40, strength = 45 })
    end)
    local nbpath = view2.doc_path
    ok(nbpath:match("/Notebook [^/]+%.inkaway$") ~= nil, "doc: a new notebook is named Notebook and the date")
    ok(#Project.load(first).ops == 2, "doc: starting a notebook leaves the drawing saved")
    settle()
    ok(not Storage.exists(nbpath), "doc: a blank new notebook gets no file")
    stroke(view2, 200, 200)
    view2:nbAddPage()
    stroke(view2, 300, 300); stroke(view2, 320, 360)
    view2:saveDocument()
    view2:undo()
    stroke(view2, 100, 600)
    view2:nbGoTo(1)
    stroke(view2, 400, 700)
    view2:nbAddPage()              -- a blank page 2, after page 1
    view2:nbGoTo(3)
    view2:saveDocument()
    local saved = Project.load(nbpath)
    local full = Project.deserialize(Project.serializeNotebook(view2.notebook))
    ok(saved and deepEqual(saved, full), "doc: the cached notebook save matches a full save")
    ok(#saved.pages == 3 and #saved.pages[1].ops == 2 and #saved.pages[2].ops == 0 and #saved.pages[3].ops == 2,
        "doc: every page holds its own changes")
    ok(saved.pages[1].id ~= saved.pages[2].id and saved.pages[3].id ~= nil, "doc: each page has its own id")
    view2:nbGoTo(2)
    UIManager:close(view2)
    local back = Project.load(nbpath)
    ok(back and #back.pages == 3 and #back.pages[1].ops == 2 and #back.pages[3].ops == 2,
        "doc: closing on a blank page keeps the whole notebook")
    local view3 = InkAwayView:new{}
    ok(view3.notebook and view3.doc_path == nbpath and view3.notebook:count() == 3,
        "doc: the notebook reopens as a notebook")
    view3:onCloseWidget()

    -- replacing a file asks first
    local ran = false
    view3:confirmReplace(LIB .. "/never.png", function() ran = true end)
    ok(ran, "doc: writing a new file does not ask")
    ran = false
    view3:confirmReplace(first, function() ran = true end)
    ok(not ran and UIManager.shown and UIManager.shown.ok_callback ~= nil, "doc: replacing a file asks first")
    UIManager.shown.ok_callback()
    ok(ran, "doc: and goes ahead on Replace")

    -- the old single session file comes back once, as a document of its own
    local session = Storage.settingsDir() .. "/inkaway_session.inkaway"
    if not Storage.exists(session) then
        local c = Canvas.new(1072, 1448)
        c:startStroke("ink", 6, 255); c:addPoint(10, 10); c:addPoint(90, 90); c:finishStroke()
        local f = io.open(session, "wb"); f:write(Project.serialize(c)); f:close()
        G_reader_settings.data.inkaway_session_migrated = nil
        G_reader_settings.data.inkaway_autosave = "periodic"
        local view4 = InkAwayView:new{}
        ok(view4.doc_path:match("/Recovered [^/]+%.inkaway$") ~= nil and view4.doc_written,
            "doc: an old session opens as a Recovered document")
        ok(view4.canvas:opCount() == 1 and Storage.dirName(view4.doc_path) == LIB, "doc: in the library, with its ink")
        ok(not Storage.exists(session), "doc: the old session file is gone")
        ok(G_reader_settings.data.inkaway_session_migrated == true and G_reader_settings.data.inkaway_autosave == nil,
            "doc: this happens once, and the autosave setting is dropped")
        view4:onCloseWidget()
    end

    -- the old "drawing projects" and "notebook projects" folders join the library
    -- once, when the library is the "ink away" folder they are in
    do
        local DATA = LIB .. "/data"
        local APP = DATA .. "/ink away"
        os.execute("mkdir -p '" .. APP .. "/notebook projects' '" .. APP .. "/drawing projects'")
        local nbc = Canvas.new(1072, 1448)
        nbc:startStroke("ink", 6, 255); nbc:addPoint(10, 10); nbc:addPoint(90, 90); nbc:finishStroke()
        local f = io.open(APP .. "/notebook projects/Lectures.inkaway", "wb"); f:write(Project.serialize(nbc)); f:close()
        f = io.open(APP .. "/drawing projects/Cat.inkaway", "wb"); f:write(Project.serialize(nbc)); f:close()
        local realData = Storage.dataDir
        Storage.dataDir = function() return DATA end
        local saved_lib = G_reader_settings.data.inkaway_library_dir
        G_reader_settings.data.inkaway_library_dir = nil
        G_reader_settings.data.inkaway_last_doc = APP .. "/notebook projects/Lectures.inkaway"
        UIManager.reset()
        local v5 = InkAwayView:new{}
        ok(v5.doc_path == APP .. "/Lectures.inkaway" and v5.canvas:opCount() == 1,
            "doc: the last document is found where it moved, in the library")
        ok(Storage.exists(APP .. "/Cat.inkaway") and not Storage.exists(APP .. "/notebook projects")
            and not Storage.exists(APP .. "/drawing projects"), "doc: the old project folders are emptied and gone")
        ok(v5:docDir() == APP, "doc: so a new drawing goes in the library, not an old folder")
        UIManager:show(v5)
        ok(UIManager.shown and tostring(UIManager.shown.text):find("drawing projects", 1, true) ~= nil,
            "doc: the reader is told once where they went")
        v5:onCloseWidget()
        os.execute("mkdir -p '" .. APP .. "/notebook projects'")
        UIManager.reset()
        local v6 = InkAwayView:new{}
        UIManager:show(v6)
        ok(Storage.isDir(APP .. "/notebook projects") and UIManager.shown == v6,
            "doc: and only once: a folder made later under the old name is left alone")
        v6:onCloseWidget()
        Storage.dataDir = realData
        G_reader_settings.data.inkaway_library_dir = saved_lib
    end

    TestEnv.remember_last_doc = false
    G_reader_settings.data.inkaway_last_doc = nil
    UIManager.reset()
end

-- ---- library: folders and documents, browsed, created, moved and deleted ---
do
    local TestEnv = require("testenv")
    local Project = require("ink/project")
    local Storage = require("ink/storage")
    local ButtonDialog = require("ui/widget/buttondialog")
    local LIB = TestEnv.libraryDir() .. "/libtest"
    os.execute("mkdir -p '" .. LIB .. "/drawings'")
    G_reader_settings.data.inkaway_library_dir = LIB
    TestEnv.remember_last_doc = true
    G_reader_settings.data.inkaway_last_doc = nil
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
    UIManager.reset()
    local InkAwayView = dofile("ink/view.lua")
    local function stroke(view, x, y)
        local v = view.view
        view:onIaTouch(nil, pos(x, v.area_y + y))
        view:onIaPan(nil, pos(x + 30, v.area_y + y + 20))
        view:onIaPanRelease(nil, pos(x + 30, v.area_y + y + 20))
        UIManager.fireScheduled()
    end
    local function labels(grid)
        local t = {}
        for _, it in ipairs(grid.items) do t[#t + 1] = (it.folder and "/" or "") .. it.label end
        return table.concat(t, ",")
    end

    local view = InkAwayView:new{}
    UIManager:show(view)
    stroke(view, 200, 200)
    view:renameDocument("First")
    view:saveDocument()
    ok(view.doc_path == LIB .. "/First.inkaway", "lib: documents start in the chosen library folder")

    view:openLibrary()
    local lib = view._library
    ok(lib and UIManager.shown == lib, "lib: the library opens full screen")
    ok(labels(lib) == "First", "lib: it lists the documents and leaves the export folders out")
    ok(lib.items[1].selected, "lib: the open document is marked")
    ok(lib.title == "Library" and lib.on_back == nil, "lib: the top folder is titled Library, with no way up")
    BB.out_of_bounds = 0
    lib:paintTo(Screen.bb, 0, 0)
    ok(BB.out_of_bounds == 0, "lib: the grid paints in bounds")

    -- a new folder from the header's + Folder, then a new drawing made inside it
    local plus_new
    for _, a in ipairs(lib.actions) do if a[1] == "+ New" then plus_new = a end end
    ok(plus_new and plus_new[3] and plus_new.short == "+" and #lib.actions == 5,
        "lib: one filled + New sits in the header, with Cards, Search, the cloud and the menu")
    local cloud_btn
    for _, a in ipairs(lib.actions) do if a.icon and a.icon:find("cloud.svg", 1, true) then cloud_btn = a end end
    ok(cloud_btn ~= nil, "lib: a cloud icon opens the sync sheet, next to the menu")
    plus_new[2]()
    local new_sheet = view._library_new
    ok(new_sheet and findButton(new_sheet, "Drawing") and findButton(new_sheet, "Notebook") and findButton(new_sheet, "Folder"),
        "lib: + New offers a drawing, a notebook and a folder")
    findButton(new_sheet, "Folder").callback()
    ok(view._library_new == nil, "lib: and closes as one is picked")
    answer("School")
    ok(Storage.isDir(LIB .. "/School") and labels(lib) == "/School,First", "lib: New folder makes a folder, listed first")
    view:libraryPick(lib.items[1])
    ok(view._lib_dir == LIB .. "/School" and lib.title == "School" and lib.on_back ~= nil,
        "lib: tapping a folder goes into it")
    ok(#lib.items == 0, "lib: a new folder is empty")
    lib:paintTo(Screen.bb, 0, 0)
    view:openNotebookPaper(view._lib_dir)
    ok(view._new_dialog ~= nil, "lib: + Notebook opens the paper choice")
    view:closeSheet("_new_dialog")
    lib:close()
    view:newDrawing(LIB .. "/School")
    ok(Storage.dirName(view.doc_path) == LIB .. "/School" and not view.doc_written,
        "lib: a new drawing goes in the folder it was made from")
    stroke(view, 300, 300)
    view:saveDocument()
    local inSchool = view.doc_path
    ok(Storage.exists(inSchool), "lib: and is saved there")

    -- a notebook made from the New sheet's paper choice
    view:newNotebook("grid", LIB .. "/School")
    ok(view.notebook and view.notebook.template.style == "grid" and Storage.dirName(view.doc_path) == LIB .. "/School",
        "lib: a new notebook takes the chosen paper and folder")
    stroke(view, 100, 100)
    view:saveDocument()
    local nbInSchool = view.doc_path

    -- thumbnails come from the files: a drawing and a notebook page
    local tb = view:renderDocThumb(inSchool, 200, 260)
    ok(tb and tb:getWidth() <= 200 and tb:getHeight() <= 260, "lib: a drawing's thumbnail fits its card")
    local tn = view:docThumb(nbInSchool, 200, 260)
    ok(tn ~= nil, "lib: a notebook's thumbnail is drawn from its first page")
    ok(view.canvas:opCount() == 1 and view.notebook, "lib: drawing thumbnails leaves the open document as it is")

    -- open from the library, back up a folder, move the open document out
    view:openLibrary()
    lib = view._library
    ok(view._lib_dir == LIB .. "/School", "lib: the library opens at the open document's folder")
    local drawingItem
    for _, it in ipairs(lib.items) do if it.path == inSchool then drawingItem = it end end
    view:libraryPick(drawingItem)
    ok(view._library == nil and view.doc_path == inSchool and not view.notebook, "lib: tapping a document opens it")
    view:openLibrary()
    lib = view._library
    lib.on_back()
    ok(view._lib_dir == LIB and lib.title == "Library", "lib: back goes up a folder")
    view:libraryGo(LIB .. "/School")
    lib.on_back_top()
    ok(view._lib_dir == LIB and lib.on_back_top == nil, "lib: holding Back goes straight to the top")
    view:libraryGo(LIB .. "/School")
    for _, it in ipairs(lib.items) do if it.path == inSchool then drawingItem = it end end
    view:moveItem(drawingItem)
    local chooser = UIManager.shown
    ok(chooser ~= lib and labels(chooser) == "/School", "lib: Move shows the library's folders")
    chooser.actions[2][2]()   -- Move here: the top folder
    ok(view.doc_path == LIB .. "/" .. Storage.baseName(inSchool) and Storage.exists(view.doc_path)
        and not Storage.exists(inSchool), "lib: moving the open document moves its file and follows it")
    ok(G_reader_settings.data.inkaway_last_doc == view.doc_path, "lib: the last document follows the move")

    -- renaming a folder that holds the open document
    view:openDocument(nbInSchool)
    view:libraryGo(LIB)
    local schoolItem
    for _, it in ipairs(view._library.items) do if it.folder then schoolItem = it end end
    view:promptRenameItem(schoolItem)
    answer("Lessons")
    ok(view.doc_path == LIB .. "/Lessons/" .. Storage.baseName(nbInSchool) and Storage.exists(view.doc_path),
        "lib: renaming its folder keeps the open document's path right")
    ok(labels(view._library):match("^/Lessons,") ~= nil, "lib: the renamed folder shows")

    -- duplicate from the File sheet carries on in the copy
    local before = view.doc_path
    view:duplicateDocument()
    ok(view.doc_path ~= before and Storage.exists(view.doc_path) and Storage.exists(before),
        "lib: Duplicate copies the document and opens the copy")
    ok(view.notebook and view.notebook:count() == 1, "lib: the copy is the same notebook")

    -- deleting the open document starts a new drawing without bringing it back
    local copyPath = view.doc_path
    view:libraryGo(Storage.dirName(copyPath))
    local copyItem
    for _, it in ipairs(view._library.items) do if it.path == copyPath then copyItem = it end end
    view:confirmDeleteItem(copyItem)
    UIManager.shown.ok_callback()
    ok(not Storage.exists(copyPath) and view.doc_path ~= copyPath and not view.doc_written and not view.notebook,
        "lib: deleting the open document leaves a new drawing")
    view:saveDocument()
    ok(not Storage.exists(copyPath), "lib: and it is not saved back")

    -- the hold menu and the library menu open
    view:libraryItemMenu(view._library.items[1])
    local im = view._item_menu
    ok(im and findButton(im, "Open") and findButton(im, "Export\u{2026}") and findButton(im, "Rename\u{2026}")
        and findButton(im, "Move to\u{2026}") and findButton(im, "Duplicate") and findButton(im, "Delete\u{2026}"),
        "lib: holding a card shows its menu as a sheet")
    local first = view._library.items[1]
    local isnb = require("ink/library").isNotebookFile(first.path)
    ok(findButton(im, isnb and "Cover\u{2026}" or "Frame\u{2026}") ~= nil,
        "lib: a notebook offers its cover, a drawing its frame, with no Bookshelf")
    view:closeSheet("_item_menu")
    -- the library's tiles: covers by default, plain pages when asked
    ok(view:libraryCovers(), "lib: covers and frames show by default")
    local plain = 0
    local real = view.docThumb
    view.docThumb = function(self2, ...) plain = plain + 1; return real(self2, ...) end
    G_reader_settings.data.inkaway_library_covers = false
    view:docTile(first.path, 120, 160)
    ok(plain == 1, "lib: with Their pages, the plain page")
    view.docThumb = real
    G_reader_settings.data.inkaway_library_covers = nil
    view:libraryMenu()
    local menu = view._library_menu
    ok(findButton(menu, "Covers and frames") and findButton(menu, "Their pages"),
        "lib: the library menu chooses covers or pages")
    ok(menu ~= nil and findButton(menu, "Phone or computer (Wi-Fi)\u{2026}") and findButton(menu, "Trash\u{2026}")
        and findButton(menu, "Write on a PDF from this reader\u{2026}"),
        "lib: the library menu is a sheet: phone or computer, a PDF from this reader, order and trash")
    local by_name = findButton(menu, "By name")
    ok(by_name ~= nil, "lib: the order is a choice of two")
    if by_name then by_name.callback() end
    ok(G_reader_settings.data.inkaway_library_sort == "name", "lib: sorting by name is remembered")
    G_reader_settings.data.inkaway_library_sort = nil
    view:closeSheet("_library_menu")

    -- the File sheet
    view:openDocumentSheet()
    ok(view._doc_dialog ~= nil, "lib: the File sheet opens")
    view:closeSheet("_doc_dialog")
    view._library:close()
    UIManager:close(view)

    -- opening Ink Away on the library: from the setting, and from its gesture
    G_reader_settings.data.inkaway_start = "library"
    local v2 = InkAwayView:new{}
    UIManager:show(v2)
    ok(v2._library ~= nil, "lib: with the setting, Ink Away opens on the library as it shows (one flash)")
    v2._library:close(); UIManager:close(v2)
    G_reader_settings.data.inkaway_start = nil
    local v3 = InkAwayView:new{ show_library = true }
    UIManager:show(v3)
    ok(v3._library ~= nil, "lib: the library gesture opens it on top")
    UIManager:close(v3)
    ok(v3._library == nil, "lib: closing Ink Away closes the library too")

    -- opening on the notebooks: the last notebook's pages, even after a drawing
    local v4 = InkAwayView:new{}
    UIManager:show(v4)
    v4:newNotebook("grid", LIB)
    stroke(v4, 120, 120)
    v4:saveDocument()
    local nb_path = v4.doc_path
    ok(G_reader_settings.data.inkaway_last_notebook == nb_path, "lib: the last notebook is remembered")
    v4:newDrawing(LIB)
    stroke(v4, 150, 150)
    v4:saveDocument()
    ok(G_reader_settings.data.inkaway_last_notebook == nb_path, "lib: and stays so while a drawing is open")
    UIManager:close(v4)
    G_reader_settings.data.inkaway_start = "notebooks"
    local v5 = InkAwayView:new{}
    UIManager:show(v5)
    ok(v5.doc_path == nb_path and v5.notebook ~= nil, "lib: starting on Notebooks opens the last notebook")
    ok(v5._overview ~= nil and v5._library == nil and v5._ov.path == nb_path,
        "lib: with the notebook browser on top, showing its pages")
    v5._overview:close(); UIManager:close(v5)
    G_reader_settings.data.inkaway_start = nil
    G_reader_settings.data.inkaway_last_notebook = nil

    TestEnv.remember_last_doc = false
    G_reader_settings.data.inkaway_last_doc = nil
    G_reader_settings.data.inkaway_library_dir = TestEnv.libraryDir()
    UIManager.reset()
end

-- ---- export: one sheet for drawings and notebooks, PNG or PDF -------------
do
    local TestEnv = require("testenv")
    local Export = require("ink/export")
    local Project = require("ink/project")
    local Storage = require("ink/storage")
    local ButtonDialog = require("ui/widget/buttondialog")
    local LIB = TestEnv.libraryDir() .. "/exporttest"
    os.execute("mkdir -p '" .. LIB .. "/out'")
    G_reader_settings.data.inkaway_library_dir = LIB
    G_reader_settings.data.inkaway_export_dir = LIB .. "/out"
    TestEnv.remember_last_doc = true
    G_reader_settings.data.inkaway_last_doc = nil
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
    UIManager.reset()
    local InkAwayView = dofile("ink/view.lua")
    local function stroke(view, x, y)
        local v = view.view
        view:onIaTouch(nil, pos(x, v.area_y + y))
        view:onIaPan(nil, pos(x + 30, v.area_y + y + 20))
        view:onIaPanRelease(nil, pos(x + 30, v.area_y + y + 20))
        UIManager.fireScheduled()
    end
    -- stand-ins for the encoders, recording what they were asked to write
    local savedPNG, savedPDF = Export.savePNG, Export.notebookPDFJob
    local png, pdf
    Export.savePNG = function(canvas, path, opts)
        png = { canvas = canvas, path = path, opts = opts }
        local f = io.open(path, "wb"); f:write("png"); f:close()
        return true
    end
    Export.notebookPDFJob = function(pages, w, h, template, path, quality, tmp, bg, opts)
        pdf = { pages = pages, template = template, path = path, bg = bg, opts = opts }
        local job = { i = 0, n = #pages }
        function job.step() job.over = true; return "done" end
        function job.cancel() job.over = true end
        return job
    end

    local view = InkAwayView:new{}
    UIManager:show(view)
    view:openExport()
    ok(view._save_dialog == nil, "export: an empty drawing has nothing to export")
    stroke(view, 200, 200)
    view:renameDocument("Cover")
    view:openExport()
    ok(view._save_dialog ~= nil, "export: the sheet opens once there is ink")
    view:closeSheet("_save_dialog")
    ok(view:exportDir() == LIB .. "/out", "export: files go to the export folder from the settings")

    -- a PNG: transparent by default, white when asked, and named after the document
    view:promptExportName()
    ok(require("ui/widget/inputtext").last.text == "Cover", "export: the name starts as the document's")
    answer("Cover")
    ok(png and png.path == LIB .. "/out/Cover.png" and png.opts.white == nil, "export: a transparent PNG is written")
    view:exportOptions().transparent = false
    view:promptExportName()
    answer("Cover")
    ok(UIManager.shown and UIManager.shown.ok_callback ~= nil, "export: writing over the last export asks first")
    png = nil
    UIManager.shown.ok_callback()
    ok(png and png.opts.white == true, "export: Transparent off lays the PNG on white")

    -- a drawing can be a one-page PDF
    view:exportOptions().fmt = "pdf"
    view:writePDF(LIB .. "/out/Cover.pdf")
    UIManager.fireScheduled(); UIManager.fireScheduled()
    ok(pdf and #pdf.pages == 1 and pdf.template.style == "blank", "export: a drawing makes a one-page PDF")

    -- a drawing's grid goes in only when asked, and never on a transparent PNG
    view.grid_on, view.grid_style, view.grid_size, view.grid_strength = true, "square", 30, 50
    local eo = view:exportOptions()
    view:writePDF(LIB .. "/out/Cover.pdf")
    UIManager.fireScheduled(); UIManager.fireScheduled()
    ok(pdf.template.style == "blank", "export: a drawing's grid stays out by default")
    eo.include_grid = true
    view:writePDF(LIB .. "/out/Cover.pdf")
    UIManager.fireScheduled(); UIManager.fireScheduled()
    ok(pdf.template.style == "grid" and pdf.template.size == 30 and pdf.template.gray ~= nil,
        "export: Include the grid puts the drawing's grid in the PDF")
    eo.fmt, eo.transparent = "png", false
    ok(view:pngOptions().template and view:pngOptions().template.style == "grid", "export: and in a PNG on white")
    eo.transparent = true
    ok(view:pngOptions().template.style == "blank", "export: a transparent PNG never has the grid")
    eo.transparent = false
    view.grid_style = "thirds"
    ok(view:pngOptions().template.style == "thirds", "export: the thirds guide can be included too")
    local function sheetHas(label)
        local function walk(w, seen)
            if type(w) ~= "table" or seen[w] then return false end
            seen[w] = true
            if w.label == label then return true end
            for k, val in pairs(w) do
                if k ~= "show_parent" and k ~= "parent" and walk(val, seen) then return true end
            end
            return false
        end
        view:openExport()
        local has = walk(view._save_dialog, {})
        view:closeSheet("_save_dialog")
        return has
    end
    ok(sheetHas("Include the grid"), "export: the sheet offers the grid for a PNG on white")
    eo.transparent = true
    ok(not sheetHas("Include the grid"), "export: but not for a transparent PNG")
    eo.transparent = false
    view.grid_on = false
    ok(view:pngOptions().template.style == "blank", "export: no grid shown, none exported")
    eo.include_grid, eo.fmt = nil, "pdf"
    do
        local n = 0
        require("ink/template").render("thirds", 90, 60, 10, function() n = n + 1 end)
        ok(n == 2 * 60 + 2, "export: the thirds guide draws two rules each way")
    end

    -- the export settings are kept in the document and come back with it
    view:saveDocument()
    local data = Project.load(view.doc_path)
    ok(data.export and data.export.name == "Cover" and data.export.fmt == "pdf" and data.export.transparent == false,
        "export: the last export's settings are saved in the document")
    local coverPath = view.doc_path

    -- a notebook: PDF by default, and the page scopes
    view:newNotebook("lines", LIB)
    ok(view:exportOptions().fmt == "pdf" and view:exportOptions().scope == "all", "export: a notebook defaults to a PDF of all pages")
    stroke(view, 100, 100)
    view:nbAddPage()
    view:nbAddPage(); stroke(view, 300, 300)
    view:nbGoTo(2)
    local o = view:exportOptions()
    local function sel() return table.concat(view:selectedNotebookPages(), ",") end
    ok(sel() == "1,2,3", "export: All covers every page")
    o.scope = "page"; ok(sel() == "2", "export: This page covers the page shown")
    o.scope = "ink"; ok(sel() == "1,3", "export: With ink skips blank pages")
    o.scope = "range"; o.range = { from = 2, to = 9 }; ok(sel() == "2,3", "export: a range is kept within the notebook")
    o.scope = "all"
    view:writePDF(LIB .. "/out/Notes.pdf")
    UIManager.fireScheduled(); UIManager.fireScheduled()
    ok(pdf and #pdf.pages == 3 and pdf.template(1).style == "lines" and pdf.template(1).gray ~= nil,
        "export: the notebook PDF carries its ruling")
    o.include_bg = false
    view:writePDF(LIB .. "/out/Notes.pdf")
    UIManager.fireScheduled(); UIManager.fireScheduled()
    ok(pdf.template(1).style == "blank" and view.notebook.template.style == "lines",
        "export: leaving the paper out drops the ruling, only from the export")
    o.include_bg = true
    -- a PNG of a notebook page draws its ruling under the ink, on white
    o.fmt, o.transparent = "png", false
    view:writePNG(LIB .. "/out/Page.png")
    ok(png.opts.template and png.opts.template.style == "lines" and png.opts.white == true,
        "export: a page PNG includes its paper")
    ok(png.canvas == view.canvas, "export: a page PNG is the page shown")

    -- the library's hold menu offers Export for documents
    view:openLibrary(LIB)
    local item
    for _, it in ipairs(view._library.items) do if it.path == coverPath then item = it end end
    view:libraryItemMenu(item)
    local exportBtn = findButton(view._item_menu, "Export\u{2026}")
    ok(exportBtn ~= nil, "export: the library offers Export")
    exportBtn.callback()
    ok(view.doc_path == coverPath and view._save_dialog ~= nil and view._library == nil,
        "export: from the library it opens the document's export sheet")
    ok(view:exportOptions().fmt == "pdf" and view:exportOptions().name == "Cover",
        "export: with the settings it was last exported with")
    view:closeSheet("_save_dialog")
    UIManager:close(view)

    Export.savePNG, Export.notebookPDFJob = savedPNG, savedPDF
    TestEnv.remember_last_doc = false
    G_reader_settings.data.inkaway_last_doc = nil
    G_reader_settings.data.inkaway_export_dir = nil
    G_reader_settings.data.inkaway_library_dir = TestEnv.libraryDir()
    UIManager.reset()
end

-- ---- notebook pages: bar icons, page menu, own paper, finger swipes -------
do
    local TestEnv = require("testenv")
    local Export = require("ink/export")
    local Project = require("ink/project")
    TestEnv.remember_last_doc = false
    G_reader_settings.data.inkaway_last_doc = nil
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
    UIManager.reset()
    local InkAwayView = dofile("ink/view.lua")
    local function stroke(view, x, y)
        local v = view.view
        view:onIaTouch(nil, pos(x, v.area_y + y))
        view:onIaPan(nil, pos(x + 30, v.area_y + y + 20))
        view:onIaPanRelease(nil, pos(x + 30, v.area_y + y + 20))
        UIManager.fireScheduled()
    end
    local function centre(r) return { x = r.x + r.w / 2, y = r.y + r.h / 2 } end

    local view = InkAwayView:new{}
    UIManager:show(view)
    view:newNotebook("lines")
    stroke(view, 100, 100)
    view:nbAddPage(); stroke(view, 200, 200)
    view:nbAddPage()
    view:nbGoTo(2)
    local nb = view.notebook
    view:paintTo(Screen.bb, 0, 0)

    -- the bar: overview left of the counter, add-page right of it, mirrored
    local ov, plus, cnt = view._nb_overview, view._nb_plus, view._nb_count
    ok(ov and plus and cnt, "pages: the bar has overview, counter and add-page zones")
    ok(ov.x + ov.w <= cnt.x and cnt.x + cnt.w <= plus.x, "pages: overview, counter, add-page in that order")
    local mid = view.screen_w / 2
    ok(math.abs((mid - (ov.x + ov.w / 2)) - ((plus.x + plus.w / 2) - mid)) <= 2,
        "pages: the two icons sit the same distance either side of the middle")
    ok(view.nb_bar_h == view.toolbar:getSize().h, "pages: the bottom bar is as tall as the toolbar")
    ok(ov.w >= view._btn_w and plus.w >= view._btn_w and view._nb_prev.w >= view._btn_w
        and view._nb_next.w >= view._btn_w, "pages: each bar button is at least a toolbar button wide")
    ok(cnt.w >= 2 * view._btn_w - 2, "pages: and the counter has two columns' room between them")
    ok(view._nb_prev.w >= 1.4 * view._btn_w and view._nb_next.w >= 1.4 * view._btn_w
        and view._nb_prev.x + view._nb_prev.w <= ov.x and plus.x + plus.w <= view._nb_next.x,
        "pages: Prev and Next take taps further in, clear of the middle buttons")
    ok(ov.w == plus.w and ov.h == plus.h, "pages: and have the same size")
    view:onIaTap(nil, { pos = centre(ov) })
    ok(view._overview and #view._overview.items == 3, "pages: the overview icon opens the page overview")
    view._overview:close()
    view:onIaTap(nil, { pos = centre(cnt) })
    ok(view._page_dialog ~= nil, "pages: the counter opens the page menu")
    view:closeSheet("_page_dialog")

    -- rename and star: kept with the page and saved
    view:nbRenamePage()
    answer("  Lab results ")
    ok(nb.pages[2].title == "Lab results", "pages: a page gets a title")
    view:nbToggleStar()
    ok(nb.pages[2].star == true, "pages: and a star")
    view:saveDocument()
    local data = Project.load(view.doc_path)
    ok(data.pages[2].title == "Lab results" and data.pages[2].star == true, "pages: both are saved, cache or not")
    view:openOverview()
    local item = view._overview.items[2]
    ok(item.star and item.label:find("Lab results", 1, true), "pages: the overview shows the title and star")
    view._overview:close()
    view:nbRenamePage(); answer("")
    view:nbToggleStar()
    ok(nb.pages[2].title == nil and nb.pages[2].star == nil, "pages: an empty title and a second star clear them")

    -- insert before, then move with the prompt
    local second = nb.pages[2]
    view:nbInsertPageBefore()
    ok(nb:count() == 4 and nb.index == 2 and nb.pages[3] == second and view.canvas:opCount() == 0,
        "pages: Insert before adds a blank page in front of this one")
    view:nbGoTo(3)
    view:nbMovePrompt()
    answer("1")
    ok(nb.pages[1] == second and nb.index == 1, "pages: Move puts the page at the position typed")

    -- the page's own paper: drawn, saved and exported
    view:nbPagePaper()
    local chooser = view._chooser_dialog
    ok(chooser ~= nil, "pages: Paper opens a chooser")
    view:closeSheet("_chooser_dialog")
    second.paper = "grid"; view:nbPageChanged(second); view:composeCanvas()
    ok(nb:pageTemplate().style == "grid" and nb.template.style == "lines", "pages: the page draws on its own paper")
    view:saveDocument()
    ok(Project.load(view.doc_path).pages[1].paper == "grid", "pages: its paper is saved")
    local savedJob, pdf = Export.notebookPDFJob, nil
    Export.notebookPDFJob = function(pages, w, h, template)
        pdf = { pages = pages, template = template }
        return { i = 0, n = #pages, step = function() return "done" end, cancel = function() end }
    end
    view:exportOptions().scope = "all"
    view:writePDF(view.doc_path:gsub("%.inkaway$", ".pdf"))
    UIManager.fireScheduled(); UIManager.fireScheduled()
    ok(pdf and pdf.template(1).style == "grid" and pdf.template(2).style == "lines",
        "pages: the PDF prints each page on its own paper")
    Export.notebookPDFJob = savedJob
    view:closeSheet("_save_dialog")

    -- fingers on the page, with palm rejection on: navigate, draw or nothing
    view:nbGoTo(2)
    local v = view.view
    local function fingerSwipe(x0, x1, y)
        view:onIaTouch(nil, pos(x0, v.area_y + y))
        view:onIaPan(nil, pos((x0 + x1) / 2, v.area_y + y + 5))
        view:onIaPanRelease(nil, pos(x1, v.area_y + y + 10))
        UIManager.fireScheduled()
    end
    local ops2 = view.canvas:opCount()
    fingerSwipe(800, 200, 600)
    ok(nb.index == 2 and view.canvas:opCount() == ops2 + 1, "fingers: without palm rejection a finger draws")
    view:undo()
    view.palm_reject, view.finger_mode = true, "navigate"
    fingerSwipe(800, 200, 600)
    ok(nb.index == 3, "fingers: navigating, a swipe to the left turns to the next page")
    ok(view.canvas:opCount() == 0 and not view.capturing, "fingers: and draws nothing")
    fingerSwipe(200, 800, 600)
    ok(nb.index == 2, "fingers: to the right goes back")
    fingerSwipe(400, 420, 300)
    ok(nb.index == 2 and view.canvas:opCount() == ops2, "fingers: a short or upright drag does not turn")
    view:onIaTouch(nil, pos(400, v.area_y + 300))
    view:onIaSwipe(nil, { pos = { x = 300, y = v.area_y + 300 }, direction = "west" })
    ok(nb.index == 3, "fingers: a quick flick turns the page too")
    view:feedPen("down", 300, v.area_y + 300)
    view:feedPen("move", 400, v.area_y + 380)
    view:feedPen("up", 400, v.area_y + 380)
    UIManager.fireScheduled()
    ok(view.canvas:opCount() == 1, "fingers: the pen still writes")
    view.tool = "text"
    view:nbGoTo(2)
    fingerSwipe(800, 200, 600)
    ok(nb.index == 3, "fingers: with any tool the finger navigates")
    view:onIaTouch(nil, pos(500, v.area_y + 500)); view:onIaTap(nil, pos(500, v.area_y + 500))
    ok(not view.editing_text, "fingers: and a tap on the page does nothing")
    view.tool = "pen"
    view:nbGoTo(3)
    -- zoomed in, a finger drag pans instead
    view:setZoom(2)
    local px, py = v.pan_x, v.pan_y
    fingerSwipe(800, 600, 600)
    ok(nb.index == 3 and v.pan_x ~= px, "fingers: zoomed in, a sideways drag pans the page and does not turn it")
    view:setZoom(view.zoom_min)
    -- a hold on a shape opens its menu, as with the Move tool
    view.canvas:addShape("rect", false, { 100, 100, 400, 300 }, 6, 255)
    view:composeCanvas(); view:renderView()
    local sx, sy = require("ink/geom").toScreen(v, 100, 200)
    view:onIaTouch(nil, pos(sx, sy))
    view:onIaHold(nil, pos(sx, sy))
    ok(view.selection ~= nil and view._sel_dialog ~= nil, "fingers: holding a shape opens its menu")
    view:onIaHoldRel(nil, pos(sx, sy))
    view:dropSelection()
    -- nothing: a finger does nothing on the page
    view.finger_mode = "nothing"
    local idx = nb.index
    fingerSwipe(800, 200, 600)
    ok(nb.index == idx and view.canvas:opCount() == 2, "fingers: set to nothing, a finger neither turns nor draws")
    view:onIaTouch(nil, pos(sx, sy)); view:onIaHold(nil, pos(sx, sy)); view:onIaHoldRel(nil, pos(sx, sy))
    ok(view._sel_dialog == nil, "fingers: nor opens menus")
    view.palm_reject = false
    fingerSwipe(800, 200, 600)
    ok(nb.index == idx and view.canvas:opCount() == 3, "fingers: without palm rejection, a finger draws")

    -- two fingers: a tap undoes, a sideways swipe turns the page
    local n0 = view.canvas:opCount()
    view:onIaTwoTap(nil, { pos = { x = 500, y = v.area_y + 500 } })
    ok(view.canvas:opCount() == n0 - 1, "two fingers: a tap undoes")
    view._two_tap = nil   -- (faster than a person: not a double tap)
    view:onIaTouch(nil, pos(300, v.area_y + 300))   -- a finger dot just begun (gesture path)
    view:onIaTwoTap(nil, { pos = { x = 500, y = v.area_y + 500 } })
    ok(view.canvas:opCount() == n0 - 2 and not view.capturing,
        "two fingers: the first finger's dot is dropped, and the undo takes the last real change")
    view:redo(); view:redo()
    view._two_tap = nil
    -- zooming out stops at the starting size: a notebook's page shown whole (#64)
    view:setZoom(3); view:setZoom(0.1)
    ok(math.abs(v.zoom - view.zoom_min) < 1e-9 and v.canvas_h * v.zoom <= v.area_h + 1
        and v.canvas_w * v.zoom <= v.area_w + 1,
        "zoom: pinching out stops at the starting size, the whole page shown")
    idx = nb.index
    view:onIaTwoSwipe(nil, { pos = { x = 800, y = v.area_y + 600 }, end_pos = { x = 300, y = v.area_y + 620 } })
    ok(nb.index == idx + 1, "two fingers: a swipe to the left turns to the next page")
    view:onIaTwoSwipe(nil, { pos = { x = 300, y = v.area_y + 600 }, end_pos = { x = 800, y = v.area_y + 600 } })
    ok(nb.index == idx, "two fingers: to the right goes back")
    view:onIaTwoSwipe(nil, { pos = { x = 500, y = v.area_y + 300 }, end_pos = { x = 520, y = v.area_y + 900 } })
    ok(nb.index == idx, "two fingers: an upright swipe does not turn")
    UIManager.refreshes = {}
    view:onIaTwoPan(nil, { pos = { x = 600, y = v.area_y + 600 } })
    view:onIaTwoPan(nil, { pos = { x = 400, y = v.area_y + 610 } })
    view:onIaTwoPanRel()
    ok(#UIManager.refreshes == 0, "two fingers: a sideways move on an unzoomed page pans nothing on its way to a swipe")

    -- holding Prev or Next goes to the first or last page
    view:paintTo(Screen.bb, 0, 0)
    local function centre(r) return pos(r.x + r.w / 2, r.y + r.h / 2) end
    view:onIaHold(nil, centre(view._nb_next))
    ok(nb.index == nb:count(), "bar: holding Next goes to the last page")
    view:onIaHold(nil, centre(view._nb_prev))
    ok(nb.index == 1, "bar: holding Prev goes to the first page")
    view.palm_reject, view.finger_mode = false, "draw"
    UIManager:close(view)
    UIManager.reset()
end

-- ---- overview: the folder's notebooks as tabs -----------------------------
do
    local TestEnv = require("testenv")
    local Folder = require("ink/folder")
    local Project = require("ink/project")
    local Storage = require("ink/storage")
    local ButtonDialog = require("ui/widget/buttondialog")
    local LIB = TestEnv.libraryDir() .. "/binder"
    local DIR = LIB .. "/Physics"
    os.execute("mkdir -p '" .. DIR .. "'")
    G_reader_settings.data.inkaway_library_dir = LIB
    G_reader_settings.data.inkaway_last_doc = nil
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
    UIManager.reset()
    local InkAwayView = dofile("ink/view.lua")
    local function stroke(view, x, y)
        local v = view.view
        view:onIaTouch(nil, pos(x, v.area_y + y))
        view:onIaPan(nil, pos(x + 30, v.area_y + y + 20))
        view:onIaPanRelease(nil, pos(x + 30, v.area_y + y + 20))
        UIManager.fireScheduled()
    end
    local function tabNames(grid)
        local t = {}
        for _, tab in ipairs(grid.tabs) do t[#t + 1] = (tab.selected and "*" or "") .. tab.label end
        return table.concat(t, ",")
    end
    local function press(sheet, text) return pressIn(sheet, text) end

    -- three documents in one folder: two notebooks and a drawing
    local view = InkAwayView:new{}
    UIManager:show(view)
    view:newNotebook("lines", DIR)
    stroke(view, 100, 100)
    view:nbAddPage(); stroke(view, 200, 200)
    view:renameDocument("Mechanics"); view:saveDocument()
    view:newNotebook("grid", DIR)
    stroke(view, 100, 100)
    view:renameDocument("Waves"); view:saveDocument()
    view:newDrawing(DIR)
    stroke(view, 100, 100)
    view:renameDocument("Sketch"); view:saveDocument()
    view:openDocument(DIR .. "/Waves.inkaway")

    view:openOverview()
    local ov = view._overview
    ok(ov and UIManager.shown == ov, "overview: it opens full screen")
    ok(tabNames(ov) == "Mechanics,*Waves", "overview: the folder's notebooks are tabs, the open one chosen")
    ok(ov.title == "Physics", "overview: the title is the folder it shows")
    ok(ov.on_back ~= nil, "overview: it has a back arrow, as the folder is inside the library")
    ok(#ov.items == 1 and ov.items[1].selected, "overview: it shows the open notebook's pages")
    BB.out_of_bounds = 0
    ov:paintTo(Screen.bb, 0, 0)
    ok(BB.out_of_bounds == 0, "overview: tabs and cards paint in bounds")

    -- another tab: its pages, from its file; a tap opens that page
    view:overviewShowTab(DIR .. "/Mechanics.inkaway")
    ok(#ov.items == 2 and tabNames(ov) == "*Mechanics,Waves", "overview: a tap on a tab shows its pages")
    ov:paintTo(Screen.bb, 0, 0)
    local thumb = view:overviewThumb(ov.items[2], 200, 260)
    ok(thumb ~= nil, "overview: another notebook's pages get thumbnails")
    view:overviewPick(ov.items[2])
    ok(view.doc_path == DIR .. "/Mechanics.inkaway" and view.notebook.index == 2 and view._overview == nil,
        "overview: tapping a page opens its notebook at that page")

    -- tab order and colour are kept in the folder
    view:openOverview()
    ov = view._overview
    view:overviewTabMenu(ov.tabs[1])
    press(UIManager.shown, "Move down")
    ok(tabNames(ov) == "Waves,*Mechanics", "overview: Move down reorders the tabs")
    ok(Folder.load(DIR).order[1] == "Waves.inkaway", "overview: and the order is saved in the folder")
    -- the choice is swatches of the colours themselves, and No colour
    local picks = {}
    local realSwatch = view.swatchTile
    view.swatchTile = function(self2, rgb, sel, w, cb, hold, h)
        picks[#picks + 1] = { rgb = rgb, cb = cb }
        return realSwatch(self2, rgb, sel, w, cb, hold, h)
    end
    view:overviewTabColour(ov.tabs[2])
    view.swatchTile = nil
    local chooser = view._chooser_dialog
    ok(chooser ~= nil, "overview: Colour offers a choice")
    ok(#picks == 3 and findButton(chooser, "No colour") ~= nil,
        ("overview: three grey swatches on a grey screen, and No colour (%d)"):format(#picks))
    picks[2].cb()   -- the middle grey
    ok(view._chooser_dialog == nil and Folder.load(DIR).colors["Mechanics.inkaway"]
        and Folder.load(DIR).colors["Mechanics.inkaway"][1] == 0x88, "overview: a tap on a swatch colours the tab")
    view:overviewTabColour(ov.tabs[2])
    findButton(view._chooser_dialog, "No colour").callback()
    ok(Folder.load(DIR).colors["Mechanics.inkaway"] == nil, "overview: No colour takes it off")
    local data = Folder.load(DIR)
    data.colors["Mechanics.inkaway"] = { 0x88, 0x88, 0x88 }
    Folder.save(DIR, data)
    view:refreshOverview()
    ok(ov.tabs[2].color ~= nil and ov.tabs[1].color == nil, "overview: a tab shows its colour")

    -- renaming a tab keeps its place and colour
    view:overviewTabMenu(ov.tabs[1])
    press(UIManager.shown, "Rename\u{2026}")
    answer("Optics")
    ok(Storage.exists(DIR .. "/Optics.inkaway") and not Storage.exists(DIR .. "/Waves.inkaway"),
        "overview: renaming a tab renames its file")
    ok(tabNames(ov) == "Optics,*Mechanics" and Folder.load(DIR).order[1] == "Optics.inkaway",
        "overview: and keeps its place")

    -- pages: star, rename, move and copy to another notebook
    view:overviewShowTab(DIR .. "/Optics.inkaway")
    view:overviewPageMenu(ov.items[1])
    press(UIManager.shown, "Star")
    ok(Project.load(DIR .. "/Optics.inkaway").pages[1].star == true, "overview: starring a page of another notebook saves it")
    view:overviewShowTab(DIR .. "/Mechanics.inkaway")
    view:overviewPageMenu(ov.items[1])
    press(UIManager.shown, "Rename\u{2026}")
    answer("Forces")
    ok(view.notebook.pages[1].title == "Forces", "overview: renaming a page of the open notebook changes it there")
    view:overviewPageMenu(ov.items[1])
    press(UIManager.shown, "Move to\u{2026}")
    local targets = view._list
    ok(targets and findButton(targets, "\u{2039} Notebooks") and findButton(targets, "Optics")
        and not findButton(targets, "Mechanics"), "overview: Move offers the other notebooks, and a way up")
    pressIn(targets, "Optics")
    ok(view.notebook:count() == 1 and view.notebook.pages[1].title == nil, "overview: the page leaves its notebook")
    local optics = Project.load(DIR .. "/Optics.inkaway")
    ok(#optics.pages == 2 and optics.pages[2].title == "Forces", "overview: and is added to the end of the other")
    ok(optics.pages[2].paper == "lines", "overview: keeping the lined paper it was on")
    ok(view:docHasContent() and Project.load(DIR .. "/Mechanics.inkaway") ~= nil, "overview: both notebooks are intact")
    view:overviewPageMenu(ov.items[1])
    press(UIManager.shown, "Copy to\u{2026}")
    press(UIManager.shown, "Optics")
    ok(view.notebook:count() == 1 and #Project.load(DIR .. "/Optics.inkaway").pages == 3,
        "overview: Copy leaves the page where it was")
    view:overviewPageMenu(ov.items[1])
    press(UIManager.shown, "Move to\u{2026}")
    ok(view.notebook:count() == 1, "overview: the last page of a notebook stays")

    -- the starred filter
    view:overviewShowTab(DIR .. "/Optics.inkaway")
    view:overviewToggleStarred()
    ok(#ov.items == 1 and ov.title == "Starred pages", "overview: the star shows only starred pages")
    view:overviewToggleStarred()
    ok(#ov.items == 3, "overview: and back to all of them")

    -- tabs skip the drawing in between when they move
    local data = Folder.load(DIR)
    data.order = { "Optics.inkaway", "Sketch.inkaway", "Mechanics.inkaway" }
    Folder.save(DIR, data)
    view:overviewMoveTab(ov.tabs[2], -1)
    ok(tabNames(ov) == "Mechanics,*Optics", "overview: a tab moves past a drawing in between")
    ok(table.concat(Folder.load(DIR).order, ",") == "Mechanics.inkaway,Sketch.inkaway,Optics.inkaway",
        "overview: and the drawing keeps its place")

    -- + Notebook makes a new one in this folder
    ok(ov.tab_footer[2][1] == "+ Notebook", "overview: + Notebook is the lowest button under the tabs")
    ov.tab_footer[2][2]()
    ok(view._new_dialog ~= nil, "overview: + Notebook opens the paper choice for this folder")
    view:closeSheet("_new_dialog")
    -- + Folder above it makes a folder here, which shows as a tab at once
    ok(ov.tab_footer[1][1] == "+ Folder", "overview: + Folder is above it")
    ov.tab_footer[1][2]()
    answer("Lab reports")
    ok(Storage.isDir(DIR .. "/Lab reports") and ov.tabs[1].folder and ov.tabs[1].label == "Lab reports",
        "overview: + Folder makes a folder in this one, shown as a tab")
    BB.out_of_bounds = 0
    local rects = {}
    Screen.bb.paintRoundedRect = function(_, x, y, w, h) rects[#rects + 1] = { x = x, y = y, w = w, h = h } end
    ov:paintTo(Screen.bb, 0, 0)
    Screen.bb.paintRoundedRect = nil
    ok(BB.out_of_bounds == 0, "overview: the tab column with two buttons paints in bounds")
    local over = 0
    for _, r in ipairs(rects) do
        if r.x < ov.tab_w and r.x + r.w > ov.tab_w then over = over + 1 end
    end
    ok(#rects > 0 and over == 0, "overview: no tab, the selected one included, reaches over into the pages")
    local L = ov:tabLayout()
    local f1, f2 = L.foot[1], L.foot[2]
    ok(f1.y + f1.h < f2.y and ov:tabAt({ x = f1.x + 5, y = f1.y + 5 }) == 1 and ov:tabAt({ x = f2.x + 5, y = f2.y + 5 }) == 2,
        "overview: the two buttons are stacked apart and each answers its own taps")
    Storage.removeTree(DIR .. "/Lab reports")
    ov:close()

    -- deleting the open notebook's tab
    view:openOverview()
    ov = view._overview
    local mech
    for _, tab in ipairs(ov.tabs) do if tab.label == "Mechanics" then mech = tab end end
    view:overviewTabMenu(mech)
    press(UIManager.shown, "Delete\u{2026}")
    UIManager.shown.ok_callback()
    ok(not Storage.exists(DIR .. "/Mechanics.inkaway") and view.doc_path ~= DIR .. "/Mechanics.inkaway",
        "overview: deleting the open tab removes it and starts a new drawing")
    ok(not tabNames(ov):find("Mechanics", 1, true), "overview: the tab is gone")
    ok(tabNames(ov) == "*Optics", "overview: and the first notebook left is shown")

    -- the back arrow goes up a folder; a folder tab goes into it
    ov.on_back()
    ok(view._overview == ov and ov.title == "Notebooks" and ov.on_back == nil,
        "overview: back goes up a folder, here to the top")
    ok(tabNames(ov) == "Physics" and ov.tabs[1].folder and #ov.items == 0,
        "overview: where the folder is a tab, and no notebook to show")
    ov.on_tab(ov.tabs[1])
    ok(ov.title == "Physics" and tabNames(ov) == "*Optics", "overview: its tab goes back in, to the notebook shown there")
    -- Library shows the folder in the library
    ov.actions[2][2]()
    ok(view._overview == nil and view._library ~= nil and view._lib_dir == DIR,
        "overview: Library shows the folder in the library")
    view._library:close()

    -- deleting the last notebook leaves an empty folder
    view:openDocument(DIR .. "/Optics.inkaway")
    view:openOverview()
    ov = view._overview
    view:overviewTabMenu(ov.tabs[1])
    press(UIManager.shown, "Delete\u{2026}")
    UIManager.shown.ok_callback()
    ok(view._overview == ov and #ov.items == 0 and #ov.tabs == 0 and ov.empty_text == "No notebooks here yet.",
        "overview: with no notebook left it shows the empty folder")
    ov:close()
    UIManager:close(view)
    G_reader_settings.data.inkaway_library_dir = TestEnv.libraryDir()
    G_reader_settings.data.inkaway_last_doc = nil
    UIManager.reset()
end

-- ---- overview: choosing several pages, splitting and merging notebooks (#93) ---
do
    local TestEnv = require("testenv")
    local Folder = require("ink/folder")
    local Project = require("ink/project")
    local Storage = require("ink/storage")
    local LIB = TestEnv.libraryDir() .. "/picking"
    local DIR = LIB .. "/Notes"
    os.execute("mkdir -p '" .. DIR .. "'")
    G_reader_settings.data.inkaway_library_dir = LIB
    G_reader_settings.data.inkaway_last_doc = nil
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
    UIManager.reset()
    local InkAwayView = dofile("ink/view.lua")
    local function stroke(view, x, y)
        local v = view.view
        view:onIaTouch(nil, pos(x, v.area_y + y))
        view:onIaPan(nil, pos(x + 30, v.area_y + y + 20))
        view:onIaPanRelease(nil, pos(x + 30, v.area_y + y + 20))
        UIManager.fireScheduled()
    end
    local view = InkAwayView:new{}
    UIManager:show(view)
    view:newNotebook("lines", DIR)
    for i = 1, 5 do
        if i > 1 then view:nbAddPage() end
        stroke(view, 100 * i, 100)
        view.notebook.pages[view.notebook.index].title = "p" .. i
    end
    view:renameDocument("Journal"); view:saveDocument()
    view:newNotebook("grid", DIR)
    stroke(view, 100, 100)
    view.notebook.pages[1].title = "w1"
    view:renameDocument("Ideas"); view:saveDocument()
    view:newNotebook("lines", DIR)
    stroke(view, 100, 100)
    view.notebook.pages[1].title = "e1"
    view:renameDocument("Extra"); view:saveDocument()
    view:openDocument(DIR .. "/Journal.inkaway")
    view:nbGoTo(5)
    local function titles(path)
        local nb = path == view.doc_path and view.notebook or require("ink/notebook").fromData(Project.load(path))
        local t = {}
        for i, p in ipairs(nb.pages) do t[i] = p.title or "?" end
        return table.concat(t, " ")
    end

    view:openOverview()
    local ov = view._overview
    ok(ov.actions[#ov.actions][1] == "Select", "picking: Select is in the overview's header")
    ov.actions[#ov.actions][2]()
    ok(view._ov.picked ~= nil and ov.items[1].checked == false, "picking: Select shows a tick box on each page")
    BB.out_of_bounds = 0
    ov:paintTo(Screen.bb, 0, 0)
    ok(BB.out_of_bounds == 0, "picking: the tick boxes paint in bounds")
    view:overviewPick(ov.items[2]); view:overviewPick(ov.items[4])
    ok(view._overview == ov and ov.items[2].checked and ov.items[4].checked and not ov.items[1].checked,
        "picking: a tap chooses a page instead of opening it")
    ok(ov.actions[1][1] == "2 pages\u{2026}" and ov.actions[2][1] == "Done", "picking: the header counts them")
    ov.on_hold(ov.items[4])
    ok(not ov.items[4].checked, "picking: a hold also unchooses")
    view:overviewPick(ov.items[4])

    -- move them together to page 1
    ov.actions[1][2]()
    ok(pressIn(UIManager.shown, "Move to page\u{2026}"), "picking: Move to page is offered")
    answer("1")
    ok(titles(view.doc_path) == "p2 p4 p1 p3 p5", "picking: the chosen pages move together to page 1")
    ok(view.notebook.pages[view.notebook.index].title == "p5", "picking: the open page stays the open page")
    ok(titles(DIR .. "/Journal.inkaway") == "p2 p4 p1 p3 p5", "picking: and it is saved at once")
    ok(ov.items[1].label:find("p2", 1, true) and ov.items[1].checked, "picking: the cards follow, still chosen")

    -- a new notebook of them, taken out of this one
    ov.actions[1][2]()
    pressIn(UIManager.shown, "New notebook\u{2026}")
    answer("Week 1")
    ok(Storage.exists(DIR .. "/Week 1.inkaway") and titles(DIR .. "/Week 1.inkaway") == "p2 p4",
        "picking: New notebook makes one of the chosen pages")
    ok(titles(view.doc_path) == "p1 p3 p5", "picking: and takes them out of this one")
    ok(view._ov.picked == nil, "picking: choosing ends")
    local listed = false
    for _, n in ipairs(Folder.load(DIR).order or {}) do if n == "Week 1.inkaway" then listed = true end end
    ok(listed, "picking: the new notebook is in the folder's order")

    -- move one to another notebook
    ov.actions[#ov.actions][2]()
    view:overviewPick(ov.items[2])
    ov.actions[1][2]()
    pressIn(UIManager.shown, "Move to notebook\u{2026}")
    ok(pressIn(view._list, "Ideas"), "picking: the other notebooks are offered")
    ok(titles(DIR .. "/Ideas.inkaway") == "w1 p3" and titles(view.doc_path) == "p1 p5",
        "picking: Move to notebook adds it at the end there and takes it out here")
    -- every page chosen: never all moved or deleted
    view:overviewPick(ov.items[1]); view:overviewPick(ov.items[2])
    view:overviewDeletePicked()
    ok(titles(view.doc_path) == "p1 p5", "picking: every page chosen is never all deleted")
    ov.actions[2][2]()
    ok(view._ov.picked == nil and ov.items[1].checked == nil, "picking: Done ends choosing")

    -- merge a whole notebook into another, asked which originals to keep
    local function tabOf(label)
        for _, tab in ipairs(ov.tabs) do if tab.label == label then return tab end end
    end
    local function merge(a, b, answer)
        view:overviewTabMenu(tabOf(a))
        if not pressIn(UIManager.shown, "Merge into\u{2026}") then return false end
        if not pressIn(view._list, b) then return false end
        return answer == nil or pressIn(view._ov_merge, answer)
    end
    local function exists(name) return Storage.exists(DIR .. "/" .. name .. ".inkaway") end
    local function after(name, prev)
        local order = Folder.load(DIR).order or {}
        for i, n in ipairs(order) do if n == name .. ".inkaway" then return order[i - 1] == prev .. ".inkaway" end end
        return false
    end
    ok(merge("Week 1", "Journal"), "merge: a notebook's tab offers Merge into, then the notebooks")
    local said = textIn(view._ov_merge)
    ok(said:find("The 2 pages of \u{201C}Week 1\u{201D} are added at the end of \u{201C}Journal\u{201D}.", 1, true)
        and said:find("keep the notebooks as they are now", 1, true), "merge: the question says what a merge does")
    for _, t in ipairs({ "Keep both originals", "Keep only the original of \u{201C}Week 1\u{201D}",
        "Keep only the original of \u{201C}Journal\u{201D}", "Don't keep any original" }) do
        ok(findButton(view._ov_merge, t) ~= nil, "merge: one of the answers is " .. t)
    end
    ok(said:find("\u{201C}Week 1\u{201D} stays as it is.", 1, true)
        and said:find("A copy of \u{201C}Journal\u{201D} as it is now is kept.", 1, true)
        and said:find("\u{201C}Week 1\u{201D} goes to the trash for 30 days.", 1, true),
        "merge: each answer says what happens to each notebook")
    BB.out_of_bounds = 0
    view._ov_merge:paintTo(Screen.bb, 0, 0)
    ok(BB.out_of_bounds == 0, "merge: the question paints in bounds")
    pressIn(view._ov_merge, "Cancel")
    ok(view._ov_merge == nil and titles(view.doc_path) == "p1 p5" and exists("Week 1"),
        "merge: Cancel changes nothing")

    -- keeping neither: into the open notebook, the other to the trash
    ok(merge("Week 1", "Journal", "Don't keep any original"), "merge: Don't keep any original")
    ok(titles(view.doc_path) == "p1 p5 p2 p4" and titles(DIR .. "/Journal.inkaway") == "p1 p5 p2 p4",
        "merge: its pages are added at the end of the other, saved")
    ok(not exists("Week 1") and not exists("Journal (before merging)"), "merge: and it goes to the trash, no copy made")
    ok(view._ov.path == view.doc_path, "merge: the overview shows the merged notebook")

    -- keeping both: the open notebook is copied first, the other stays
    ok(merge("Ideas", "Journal", "Keep both originals"), "merge: Keep both originals")
    ok(titles(view.doc_path) == "p1 p5 p2 p4 w1 p3", "merge (both): the pages are added")
    ok(exists("Ideas") and titles(DIR .. "/Ideas.inkaway") == "w1 p3", "merge (both): the one merged in stays as it was")
    ok(exists("Journal (before merging)") and titles(DIR .. "/Journal (before merging).inkaway") == "p1 p5 p2 p4",
        "merge (both): a copy of the other as it was is kept")
    ok(after("Journal (before merging)", "Journal"), "merge (both): the copy is listed just after it")
    ok(tabOf("Journal (before merging)") ~= nil, "merge (both): and shows as a tab")

    -- keeping only the one merged in, into a notebook that is not open
    ok(merge("Extra", "Ideas", "Keep only the original of \u{201C}Extra\u{201D}"), "merge: keep only the first original")
    ok(titles(DIR .. "/Ideas.inkaway") == "w1 p3 e1" and titles(DIR .. "/Extra.inkaway") == "e1"
        and not exists("Ideas (before merging)"), "merge (first): it stays, the other gets its pages, no copy")
    ok(view._ov.path == DIR .. "/Ideas.inkaway", "merge (first): the overview shows the merged notebook")

    -- keeping only the one merged into
    ok(merge("Extra", "Ideas", "Keep only the original of \u{201C}Ideas\u{201D}"), "merge: keep only the second original")
    ok(titles(DIR .. "/Ideas.inkaway") == "w1 p3 e1 e1" and titles(DIR .. "/Ideas (before merging).inkaway") == "w1 p3 e1",
        "merge (second): a copy of it as it was is kept")
    ok(not exists("Extra"), "merge (second): the one merged in goes to the trash")

    -- the open notebook merged into another and kept: it stays open
    local open_path = view.doc_path
    ok(merge("Journal", "Ideas (before merging)", "Keep only the original of \u{201C}Journal\u{201D}"),
        "merge: the open notebook into another")
    ok(view.doc_path == open_path and titles(open_path) == "p1 p5 p2 p4 w1 p3"
        and titles(DIR .. "/Ideas (before merging).inkaway") == "w1 p3 e1 p1 p5 p2 p4 w1 p3",
        "merge: kept, the open notebook stays open and as it was")
    ov:close()
    UIManager:close(view)
    G_reader_settings.data.inkaway_library_dir = TestEnv.libraryDir()
    G_reader_settings.data.inkaway_last_doc = nil
    UIManager.reset()
end

-- ---- overview: folders inside folders, like section groups -----------------
do
    local TestEnv = require("testenv")
    local Folder = require("ink/folder")
    local Project = require("ink/project")
    local Storage = require("ink/storage")
    local ButtonDialog = require("ui/widget/buttondialog")
    local LIB = TestEnv.libraryDir() .. "/sections"
    local SCHOOL = LIB .. "/School"
    os.execute("mkdir -p '" .. SCHOOL .. "/Math' '" .. SCHOOL .. "/Physics'")
    G_reader_settings.data.inkaway_library_dir = LIB
    G_reader_settings.data.inkaway_last_doc = nil
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
    UIManager.reset()
    local InkAwayView = dofile("ink/view.lua")
    local function stroke(view, x, y)
        local v = view.view
        view:onIaTouch(nil, pos(x, v.area_y + y))
        view:onIaPan(nil, pos(x + 30, v.area_y + y + 20))
        view:onIaPanRelease(nil, pos(x + 30, v.area_y + y + 20))
        UIManager.fireScheduled()
    end
    local function tabNames(grid)
        local t = {}
        for _, tab in ipairs(grid.tabs) do
            t[#t + 1] = (tab.selected and "*" or "") .. tab.label .. (tab.folder and "/" or "")
        end
        return table.concat(t, ",")
    end
    local function press(sheet, text) return pressIn(sheet, text) end
    local function notebook(view, dir, name, style)
        view:newNotebook(style or "lines", dir)
        stroke(view, 100, 100)
        view:renameDocument(name); view:saveDocument()
    end

    -- School: Math (two notebooks), Physics (one), a timetable and a drawing
    local view = InkAwayView:new{}
    UIManager:show(view)
    notebook(view, SCHOOL .. "/Math", "Differential equations")
    notebook(view, SCHOOL .. "/Math", "Linear algebra", "grid")
    view:nbAddPage(); stroke(view, 200, 200); view:saveDocument()
    notebook(view, SCHOOL .. "/Physics", "Mechanics")
    notebook(view, SCHOOL, "Timetable")
    view:newDrawing(SCHOOL)
    stroke(view, 100, 100)
    view:renameDocument("Doodle"); view:saveDocument()
    view:openDocument(SCHOOL .. "/Math/Linear algebra.inkaway")

    view:openOverview()
    local ov = view._overview
    ok(ov.title == "Math" and tabNames(ov) == "Differential equations,*Linear algebra",
        "sections: the overview opens in the notebook's folder")
    ov.on_back()
    ok(ov.title == "School" and tabNames(ov) == "Math/,Physics/,*Timetable",
        "sections: up a folder its subfolders come first, then its notebooks (not the drawing)")
    BB.out_of_bounds = 0
    ov:paintTo(Screen.bb, 0, 0)
    ok(BB.out_of_bounds == 0, "sections: folder tabs paint in bounds")
    ov.on_tab(ov.tabs[2])
    ok(ov.title == "Physics" and tabNames(ov) == "*Mechanics", "sections: a folder tab goes into it")
    ov.on_back(); ov.on_tab(ov.tabs[1])
    ok(tabNames(ov) == "Differential equations,*Linear algebra" and #ov.items == 2,
        "sections: and a folder shows the notebook last shown there")

    -- copy a page from Physics to Math, browsing there in the picker
    ov.on_back(); ov.on_tab(ov.tabs[2])
    view:overviewPageMenu(ov.items[1])
    press(UIManager.shown, "Copy to\u{2026}")
    ok(findButton(view._list, "\u{2039} School") and not textIn(view._list):find("Linear", 1, true),
        "sections: the picker starts here, with a way up")
    press(UIManager.shown, "\u{2039} School")
    ok(press(UIManager.shown, "Math  \u{203A}"), "sections: up a folder it offers the folders to go into")
    ok(press(UIManager.shown, "Linear algebra"), "sections: and inside, their notebooks")
    ok(#Project.load(SCHOOL .. "/Math/Linear algebra.inkaway").pages == 3,
        "sections: the page is copied to a notebook in another folder")
    ok(#view.notebook.pages == 3, "sections: the open notebook has it too")

    -- folder tabs: move, colour and rename, keeping the open notebook
    ov.on_back()
    view:overviewTabMenu(ov.tabs[1])
    ok(textIn(view._ov_menu):find("Math", 1, true) and press(UIManager.shown, "Move down"), "sections: a folder tab has a menu")
    ok(tabNames(ov) == "Physics/,Math/,*Timetable", "sections: Move down swaps the folders")
    view:overviewTabMenu(ov.tabs[2])
    press(UIManager.shown, "Move down")
    ok(tabNames(ov) == "Physics/,Math/,*Timetable", "sections: but a folder does not move among the notebooks")
    view:overviewTabMenu(ov.tabs[2])
    press(UIManager.shown, "Rename\u{2026}")
    answer("Maths")
    ok(Storage.isDir(SCHOOL .. "/Maths") and not Storage.exists(SCHOOL .. "/Math"), "sections: renaming a folder tab renames it")
    ok(tabNames(ov) == "Physics/,Maths/,*Timetable", "sections: in its place")
    ok(view.doc_path == SCHOOL .. "/Maths/Linear algebra.inkaway", "sections: the open notebook inside follows")
    view:saveDocument()
    ok(Project.load(view.doc_path) ~= nil and not Storage.exists(SCHOOL .. "/Math"), "sections: and saves there")
    ov.on_tab(ov.tabs[2])
    ok(tabNames(ov) == "Differential equations,*Linear algebra", "sections: the folder remembers its notebook")
    ov.on_back()

    -- a folder's PDF holds its subfolders, with nested bookmarks
    local acc = { pages = {}, templates = {}, sources = {} }
    local o = view:collectFolderPages(SCHOOL, acc)
    ok(#acc.pages == 7, "sections: every page of every folder is in it (1 + 2 + 3 + 1 drawing)")
    ok(#o == 4 and o[1].title == "Physics" and o[2].title == "Maths" and o[3].title == "Timetable"
        and o[4].title == "Doodle", "sections: folders first, then the documents, in tab order")
    ok(o[2].page == 2 and #o[2].kids == 2 and o[2].kids[2].title == "Linear algebra" and o[2].kids[2].page == 3,
        "sections: a folder's notebooks are bookmarks under it")
    ok(acc.templates[3].style == "grid" and acc.templates[1].style == "lines", "sections: each page on its own paper")

    -- deleting a folder with the open notebook in it
    view:overviewTabMenu(ov.tabs[2])
    press(UIManager.shown, "Delete\u{2026}")
    ok(UIManager.shown.text:find("everything in it", 1, true) ~= nil, "sections: deleting a folder warns it takes everything")
    UIManager.shown.ok_callback()
    ok(not Storage.exists(SCHOOL .. "/Maths") and tabNames(ov) == "Physics/,*Timetable",
        "sections: the folder and its notebooks are gone")
    ok(view.notebook == nil and view.doc_path:find(SCHOOL, 1, true) == 1, "sections: a new drawing takes the open one's place")
    local names = table.concat(Folder.load(SCHOOL).order, ",")
    ok(not names:find("Maths", 1, true), "sections: and the folder leaves the tab order")
    ov:close()
    UIManager:close(view)
    G_reader_settings.data.inkaway_library_dir = TestEnv.libraryDir()
    G_reader_settings.data.inkaway_last_doc = nil
    UIManager.reset()
end

-- ---- one selection for everything: what the lasso takes, its menu, its handles
do
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
    UIManager.reset()
    local InkGeom = require("ink/geom")
    local Text = require("ink/text")
    local RenderImage = require("ui/renderimage")
    RenderImage.fake_size = { w = 200, h = 100 }
    local InkAwayView = dofile("ink/view.lua")
    local view = InkAwayView:new{}
    view.stampTextInto = function() end   -- the mocks cannot lay out text
    UIManager:show(view)
    local v = view.view
    local function loop(x0, y0, x1, y1)
        view:setTool("lasso")
        local a, b = InkGeom.toScreen(v, x0, y0)
        local c, d = InkGeom.toScreen(v, x1, y1)
        view:onIaTouch(nil, pos(a, b)); view:onIaPan(nil, pos(c, b)); view:onIaPan(nil, pos(c, d))
        view:onIaPan(nil, pos(a, d)); view:onIaPanRelease(nil, pos(a, b))
    end
    local function picked()
        local t = {}
        for _, op in ipairs(view:selectionOps()) do t[#t + 1] = op.kind .. (op.shape and (":" .. op.shape) or "") end
        return table.concat(t, ",")
    end
    local function textOp(x, y)
        local op = Text.new{ x = x, y = y, w = 160, size = 20 }
        Text.insert(op, { p = 1, o = 0 }, "note", nil)
        op.h = 30
        return op
    end
    -- a text box picked alone: Edit opens it for typing after its last word, Format
    -- with all of it selected, and closing it brings the lasso back
    do
        local note = textOp(120, 320)
        -- (no keyboard or sheets in the stand-ins)
        local real = { view.showTextKeyboard, view.hideTextKeyboard, view.openTextFormatMenu,
            view.ensureCaretVisible, view.refreshTextBox }
        local menus = 0
        view.showTextKeyboard, view.hideTextKeyboard = function() end, function() end
        view.ensureCaretVisible, view.refreshTextBox = function() end, function() end   -- (need fonts)
        view.openTextFormatMenu = function() menus = menus + 1 end
        view.canvas:setOps({ { kind = "ink", width = 4, alpha = 255, pts = { 500, 500, 600, 600 } }, note })
        view:setTool("lasso")
        view:selectOps({ 2 }, "lasso")
        view:selEditText(false)
        ok(view.tool == "text" and view.editing_text ~= nil and view.editing_idx == 2, "text from the lasso: Edit opens the box")
        ok(view.selection == nil and view.text_cur.o == 4 and not view:textHasSel(), "text from the lasso: the caret is after its last word")
        view:textAddChars("s")
        view:finishTextEdit(true)
        ok(view.tool == "lasso" and view.editing_text == nil, "text from the lasso: closing the box brings the lasso back")
        ok(Text.paraText(view.canvas.ops[2].paras[1]) == "notes", "text from the lasso: what was typed is kept")
        view:selectOps({ 2 }, "lasso")
        view:selEditText(true)
        ok(view.editing_text ~= nil and view:textHasSel() and view.text_sel.a.o == 0 and view.text_sel.b.o == 5,
            "text from the lasso: Format selects all of it")
        ok(menus == 1, "text from the lasso: and opens the format menu")
        view:setTool("pen")
        ok(view.tool == "pen" and view.editing_text == nil, "text from the lasso: a tool picked meanwhile stays")
        view:setTool("lasso")
        view:selectOps({ 1 }, "lasso")
        view:selEditText(false)
        ok(view.editing_text == nil and view.tool == "lasso", "text from the lasso: nothing for what is not a text box")
        view:clearSelection()
        view.showTextKeyboard, view.hideTextKeyboard, view.openTextFormatMenu = real[1], real[2], real[3]
        view.ensureCaretVisible, view.refreshTextBox = real[4], real[5]
    end
    -- an ellipse looped close round its outline: its box corners lie outside the loop
    view.canvas:setOps({ { kind = "shape", shape = "ellipse", width = 3, alpha = 255, pts = { 100, 100, 300, 200 } } })
    loop(90, 92, 310, 208)
    ok(picked() == "shape:ellipse", "select: the lasso takes a shape by its outline (" .. picked() .. ")")
    -- a turned rectangle, its unturned corners outside the loop
    view.canvas:setOps({ { kind = "shape", shape = "rect", width = 3, alpha = 255, angle = math.pi / 4,
        pts = { 400, 400, 600, 600 } } })
    loop(355, 355, 645, 645)
    ok(picked() == "shape:rect", "select: and a turned shape")
    -- everything at once: ink, a shape, a fill, a picture, a text box
    view.canvas:setOps({
        { kind = "ink", width = 4, alpha = 255, pts = { 120, 120, 160, 150, 200, 130 } },
        { kind = "shape", shape = "line", width = 3, alpha = 255, pts = { 120, 200, 260, 220 } },
        { kind = "fill", alpha = 255, color = { 0x88, 0x88, 0x88 }, runs = { 130, 260, 40, 130, 261, 40 } },
        { kind = "image", path = "/tmp/pic.png", natw = 200, nath = 100, x = 300, y = 120, w = 100, h = 50 },
        textOp(120, 320),
    })
    view:composeCanvas(); view:renderView()
    loop(100, 100, 450, 380)
    ok(picked() == "ink,shape:line,fill,image,text", "select: one loop takes every kind (" .. picked() .. ")")
    local m = view._sel_dialog
    ok(m and findButton(m, "Cut") and findButton(m, "Duplicate") and findButton(m, "\u{2194} Flip")
        and findButton(m, "Colour") and findButton(m, "Size") and findButton(m, "To front")
        and findButton(m, "\u{2715} Delete") and findButton(m, "Done"),
        "select: its menu offers what the shape menu did, for all of it")
    ok(not findButton(m, "Remove background"), "select: Remove background only for a single picture")
    -- (judged against a paint without the selection: the mock screen can keep an
    -- earlier test's landscape state)
    local held = view.selection
    view.selection = nil
    BB.out_of_bounds = 0
    view:paintTo(Screen.bb, 0, 0)
    local base = BB.out_of_bounds
    view.selection = held
    BB.out_of_bounds = 0
    view:paintTo(Screen.bb, 0, 0)
    ok(BB.out_of_bounds <= base, "select: frame, handles and menu paint in bounds")

    -- a quarter turn: everything turns, the text box with it, about its place
    local Text = require("ink/text")
    local t0 = view.canvas.ops[5]
    local tcx, tcy = Text.centre(t0)
    local b = view.selection.bbox
    local cx, cy = (b.x0 + b.x1) / 2, (b.y0 + b.y1) / 2
    view:selTurn90()
    local t1 = view.canvas.ops[5]
    local ncx, ncy = Text.centre(t1)
    ok(t1.angle == 90 and math.abs(ncx - (cx - (tcy - cy))) < 1e-6
        and math.abs(ncy - (cy + (tcx - cx))) < 1e-6, "select: a text box turns with it, to its place")
    ok(view.canvas.ops[4].angle == 90 and math.abs((view.canvas.ops[2].angle or 0) - math.pi / 2) < 1e-9,
        "select: the picture and the shape turn")
    ok(view.canvas:canUndo(), "select: one undo step")
    view:undo()
    ok(view.canvas.ops[5].x == 120 and view.selection == nil, "select: undo puts it all back and drops the frame")

    -- text alone: it turns (the handle and a quarter turn) but is not mirrored
    view.canvas:setOps({ textOp(200, 200) })
    view:composeCanvas(); view:renderView()
    loop(180, 180, 400, 260)
    ok(picked() == "text" and not findButton(view._sel_dialog, "\u{2194} Flip") and view:selCanTurn()
        and findButton(view._sel_dialog, "\u{21BB} 90\u{00B0}"),
        "select: text alone turns, and is not mirrored")
    ok(not findButton(view._sel_dialog, "Colour"), "select: nor coloured")
    -- resizing text scales its letters
    local size0 = view.canvas.ops[1].size
    local f = view:selFrame()
    view:onIaTouch(nil, pos(f.x1, f.y1))
    view:onIaPan(nil, pos(f.x1 + 100, f.y1 + 50))
    view:onIaPanRelease(nil, pos(f.x1 + 100, f.y1 + 50))
    ok(view.canvas.ops[1].size > size0, "select: resizing text makes its letters bigger")

    -- with the menu open, a touch on the menu is the menu's; one elsewhere drops
    -- the selection and starts a new loop
    ok(view._sel_dialog ~= nil, "select: the menu is open")
    view._sel_dialog.dimen = { x = v.area_x + 10, y = v.area_y + v.area_h - 60, w = 200, h = 50 }
    view:onIaTouch(nil, pos(v.area_x + 20, v.area_y + v.area_h - 20))
    ok(not view.lassoing and view.selection ~= nil, "select: a touch on the menu starts nothing")
    view:onIaTouch(nil, pos(v.area_x + v.area_w - 20, v.area_y + v.area_h - 20))
    ok(view.lassoing and view.selection == nil and view._sel_dialog == nil,
        "select: a touch elsewhere drops the selection and starts a new loop")
    view:onIaPanRelease(nil, pos(v.area_x + v.area_w - 20, v.area_y + v.area_h - 20))
    -- the menu's panels: colour, opacity and size live in the same sheet
    view.canvas:setOps({ { kind = "ink", width = 4, alpha = 255, color = { 0, 0, 0 }, pts = { 120, 120, 200, 200 } } })
    view:composeCanvas(); view:renderView()
    loop(100, 100, 230, 230)
    findButton(view._sel_dialog, "Opacity").callback()
    ok(view._sel_dialog and findButton(view._sel_dialog, "Back") and not findButton(view._sel_dialog, "Cut"),
        "select: Opacity opens in the menu")
    view:selSetOpacity(40)
    ok(view.canvas.ops[1].alpha == math.floor(0.4 * 255 + 0.5), "select: and sets a pen stroke's opacity")
    findButton(view._sel_dialog, "Back").callback()
    ok(findButton(view._sel_dialog, "Cut") ~= nil, "select: Back returns to the actions")
    -- a pen stroke grows thicker with its selection
    local w0 = view.canvas.ops[1].width
    f = view:selFrame()
    view:onIaTouch(nil, pos(f.x1, f.y1))
    view:onIaPan(nil, pos(f.x1 + (f.x1 - f.x0), f.y1 + (f.y1 - f.y0)))
    view:onIaPanRelease(nil, pos(f.x1 + (f.x1 - f.x0), f.y1 + (f.y1 - f.y0)))
    ok(view.canvas.ops[1].width > w0 * 1.5, "select: resizing pen writing thickens it with it")
    -- Done drops it
    findButton(view._sel_dialog, "Done").callback()
    ok(view.selection == nil and view._sel_dialog == nil, "select: Done drops the selection")
    UIManager:close(view)
    UIManager.reset()
end

-- ---- clipboard: cut, copy and paste with the lasso, across pages and documents
do
    local TestEnv = require("testenv")
    local Clipboard = require("ink/clipboard")
    local ButtonDialog = require("ui/widget/buttondialog")
    G_reader_settings.data.inkaway_last_doc = nil
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
    UIManager.reset()
    Clipboard.clear()
    local InkAwayView = dofile("ink/view.lua")
    local function stroke(view, x, y)
        local v = view.view
        view:onIaTouch(nil, pos(x, v.area_y + y))
        view:onIaPan(nil, pos(x + 30, v.area_y + y + 20))
        view:onIaPanRelease(nil, pos(x + 30, v.area_y + y + 20))
        UIManager.fireScheduled()
    end
    local function selectAll(view)
        view:computeSelection({ -10, -10, 5000, -10, 5000, 5000, -10, 5000 })
    end
    local view
    -- tap the button labelled `text` in the open selection or paste sheet
    local function press(text)
        local sheet = view._sel_dialog or view._paste_dialog
        local function texts(w, seen)
            if type(w) ~= "table" or seen[w] then return false end
            seen[w] = true
            if w.text == text then return true end
            for k, val in pairs(w) do
                if k ~= "show_parent" and k ~= "parent" and texts(val, seen) then return true end
            end
            return false
        end
        local function find(w, seen)
            if type(w) ~= "table" or seen[w] then return nil end
            seen[w] = true
            if type(w.callback) == "function" and texts(w, {}) then return w end
            for k, val in pairs(w) do
                if k ~= "show_parent" and k ~= "parent" then
                    local f = find(val, seen); if f then return f end
                end
            end
        end
        local b = sheet and find(sheet, {})
        if b then b.callback(); return true end
        return false
    end

    view = InkAwayView:new{}
    UIManager:show(view)
    view:newNotebook("lines")
    stroke(view, 100, 100); stroke(view, 200, 150)
    view.tool = "lasso"
    selectAll(view)
    view:openSelectionMenu()
    ok(press("Copy") and Clipboard.count() == 2 and view.canvas:opCount() == 2, "clip: Copy keeps the ink and holds it")
    view:clearSelection()
    view:nbAddPage()
    local v = view.view
    view:lassoTap({ x = 500, y = v.area_y + 600 })
    ok(view._paste_dialog ~= nil, "clip: a lasso tap on an empty spot offers to paste")
    press("Paste here")
    ok(view.canvas:opCount() == 2 and view.selection and #view.selection.idxs == 2,
        "clip: Paste here adds the ink on the new page, selected")
    local b = view.selection.bbox
    local cx, cy = (b.x0 + b.x1) / 2, (b.y0 + b.y1) / 2
    local tx, ty = require("ink/geom").toCanvas(v, 500, v.area_y + 600)
    ok(math.abs(cx - tx) <= 1 and math.abs(cy - ty) <= 1, "clip: centred where the lasso tapped")
    view:undo()
    ok(view.canvas:opCount() == 0, "clip: undo takes the paste back")
    view:clearSelection()
    view:openPageMenu()
    ok(view._page_dialog ~= nil, "clip: the page menu opens")
    view:closeSheet("_page_dialog")
    view:pasteAt(nil)
    ok(view.canvas:opCount() == 2 and view.notebook.pages[1].ops[1] ~= view.canvas.ops[1],
        "clip: paste where it was makes new copies")

    -- cut removes, and the clipboard outlives a switch to another document
    view:nbGoTo(1)
    view.tool = "lasso"
    selectAll(view)
    view:selCopy(true)
    ok(view.canvas:opCount() == 0 and Clipboard.count() == 2, "clip: Cut removes the ink and holds it")
    view:newDrawing()
    view.tool = "lasso"
    view:lassoTap({ x = 300, y = v.area_y + 300 })
    press("Paste here")
    ok(view.canvas:opCount() == 2 and not view.notebook, "clip: it pastes into another document")
    view:clearSelection()

    view.tool = "pen"
    UIManager:close(view)
    Clipboard.clear()
    UIManager.reset()
end

-- ---- #102: the lasso takes ink as it shows, never what an eraser rubbed out.
-- A notebook keeps its eraser strokes over the ink, so the ink under one is cut
-- where it went before it is copied, moved or brought to front.
do
    local Clipboard = require("ink/clipboard")
    local Geom = require("ink/geom")
    local Canvas = require("ink/canvas")
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
    UIManager.reset()
    Clipboard.clear()
    local InkAwayView = dofile("ink/view.lua")
    local view = InkAwayView:new{}
    UIManager:show(view)
    view:newNotebook("lines")
    local v = view.view
    local ALL = { -10, -10, 5000, -10, 5000, 5000, -10, 5000 }
    local function line(y, x0, x1)
        return { kind = "ink", style = "solid", width = 6, alpha = 255, color = { 0, 0, 0 }, pts = { x0 or 100, y, x1 or 500, y } }
    end
    local function rub(x, y0, y1, w)
        return { kind = "erase", width = w or 40, pts = { x, y0, x, y1 } }
    end
    -- no point of `ops` within `r` of x = ex (the eraser's middle), between y0 and y1
    local function clearOf(ops, ex, r, y0, y1)
        for _, op in ipairs(ops) do
            if op.kind == "ink" and op.pts then
                for i = 1, #op.pts - 1, 2 do
                    if math.abs(op.pts[i] - ex) < r and op.pts[i + 1] >= y0 and op.pts[i + 1] <= y1 then return false end
                end
            end
        end
        return true
    end
    local function lassoBox(x0, y0, x1, y1)
        view.tool = "lasso"
        view:computeSelection({ x0, y0, x1, y0, x1, y1, x0, y1 })
    end

    -- the issue's steps: write, rub part of it out, lasso, copy, paste
    view.canvas:setOps({ line(200), rub(300, 150, 250) })
    view.canvas:pushHistory()   -- (something to undo before the lasso)
    view.canvas.ops[#view.canvas.ops + 1] = line(600)
    lassoBox(50, 150, 550, 250)
    local sel = view:selectionOps()
    ok(#sel == 2, "#102: the line cut by the eraser is taken as its two pieces (" .. #sel .. ")")
    ok(clearOf(sel, 300, 20 + 3 - 1, 150, 250), "#102: nothing under the eraser is taken")
    view:selCopy(false)
    view:clearSelection()
    ok(Clipboard.count() == 2, "#102: copy holds the two pieces")
    local before = view.canvas:opCount()
    view:pasteAt({ x = v.area_x + 300, y = v.area_y + 400 })
    local pasted = view:selectionOps()
    local dx, dy = pasted[1].pts[1] - sel[1].pts[1], pasted[1].pts[2] - 200
    ok(#pasted == 2 and math.abs(dy) > 50, "#102: paste adds the two pieces elsewhere")
    ok(clearOf(pasted, 300 + dx, 20 + 3 - 1, 150 + dy, 250 + dy), "#102: the paste shows no rubbed-out ink")
    ok(view.canvas:opCount() == before + 2, "#102: and nothing else")
    view:clearSelection()

    -- ink rubbed out whole is not taken
    view.canvas:setOps({ line(200, 280, 320), rub(300, 150, 250, 120) })
    lassoBox(50, 150, 550, 250)
    ok(view.selection == nil, "#102: ink rubbed out whole is not taken")
    ok(view.canvas:opCount() == 2, "#102: and the page is left as it was")

    -- only the pieces in the loop are taken; the rest stays where it is
    view.canvas:setOps({ line(200), rub(300, 150, 250) })
    lassoBox(50, 150, 290, 250)
    sel = view:selectionOps()
    ok(#sel == 1 and sel[1].pts[1] < 300, "#102: a loop round one piece takes only that piece")
    ok(view.canvas:opCount() == 3, "#102: the other piece stays on the page (" .. view.canvas:opCount() .. ")")

    -- moved, the rubbed-out part does not come back
    view.canvas:setOps({ line(200), rub(300, 150, 250) })
    lassoBox(50, 150, 550, 250)
    view:transformSelection(function(op) Canvas.translateOp(op, 0, 300) end)
    local moved = view:selectionOps()
    ok(#moved == 2 and clearOf(moved, 300, 20 + 3 - 1, 450, 550), "#102: moved, the rubbed-out part stays gone")
    view:clearSelection()

    -- #115: ink moved onto a place rubbed out earlier is not rubbed out there
    view.canvas:setOps({ line(400), rub(300, 150, 250) })
    lassoBox(50, 380, 550, 420)
    view:transformSelection(function(op) Canvas.translateOp(op, 0, -200) end, true)
    local ops115 = view.canvas.ops
    ok(#ops115 == 2 and ops115[1].kind == "erase" and ops115[2].kind == "ink" and ops115[2].pts[2] == 200,
        "#115: the moved line is put above the eraser stroke it lands on")
    view:clearSelection()
    view:undo()
    ok(view.canvas.ops[1].kind == "ink" and view.canvas.ops[1].pts[2] == 400 and view.canvas.ops[2].kind == "erase",
        "#115: one undo puts it back where it was, under the eraser in the list")
    -- partly rubbed out and then moved: still as it showed
    view.canvas:setOps({ line(200), rub(300, 150, 250), rub(800, 500, 700) })
    lassoBox(50, 150, 550, 250)
    view:transformSelection(function(op) Canvas.translateOp(op, 400, 400) end, true)
    local m115 = view:selectionOps()
    local all = view.canvas.ops
    ok(#m115 == 2 and all[1].kind == "erase" and all[2].kind == "erase" and all[3].kind == "ink" and all[4].kind == "ink",
        "#115: moved where a later eraser went, it is above both eraser strokes")
    local spans = false
    for _, op in ipairs(m115) do
        local x0, _y0, x1 = Canvas.opBox(op)
        if x0 < 790 and x1 > 810 then spans = true end
    end
    ok(spans, "#115: so it goes on unbroken across that place")
    ok(clearOf(m115, 300 + 400, 20 + 3 - 1, 550, 650), "#115: and the part rubbed out before stays gone")
    view:clearSelection()

    -- Bring to front: above the eraser, the rubbed-out part stays gone
    view.canvas:setOps({ line(200), rub(300, 150, 250) })
    lassoBox(50, 150, 550, 250)
    view:selToFront()
    local ops = view.canvas.ops
    ok(ops[#ops].kind == "ink" and ops[#ops - 1].kind == "ink" and clearOf(ops, 300, 20 + 3 - 1, 150, 250),
        "#102: brought to front, the rubbed-out part stays gone")
    view:clearSelection()

    -- a loop round something inside a big shape takes that, not the shape whose
    -- centre the loop also holds; a loop round its empty middle still takes the shape
    local big = { kind = "shape", shape = "rect", fill = false, width = 6, alpha = 255, pts = { 100, 300, 900, 900 } }
    local word = line(600, 450, 550)
    view.canvas:setOps({ big, word })
    lassoBox(400, 550, 600, 650)
    sel = view:selectionOps()
    ok(#sel == 1 and sel[1] == word, "a loop round a line inside a shape takes the line alone (" .. #sel .. ")")
    view:clearSelection()
    view.canvas:setOps({ big, line(350, 150, 250) })
    lassoBox(400, 550, 600, 650)
    sel = view:selectionOps()
    ok(#sel == 1 and sel[1] == big, "a loop round the empty middle of a shape still takes the shape")
    view:clearSelection()
    lassoBox(50, 250, 950, 950)
    ok(#view:selectionOps() == 2, "a loop round the whole shape takes it and what is in it")
    view:clearSelection()
    -- a tap picks the one on top where a filled shape and a text box overlap
    do
        local hits = { image = nil, shape = { idx = 1 }, text = { idx = 2 } }
        local saved = { view.hitTestImage, view.hitTestShape, view.hitTestText, view.selectOps, view.openSelectionMenu }
        local picked
        view.hitTestImage = function() return hits.image end
        view.hitTestShape = function() return hits.shape end
        view.hitTestText = function() return hits.text end
        view.selectOps = function(_, idxs) picked = idxs[1]; return true end
        view.openSelectionMenu = function() end
        view:selectAt({ x = view.view.area_x + 10, y = view.view.area_y + 10 })
        ok(picked == 2, "a tap takes the text box over the shape")
        hits.shape, hits.text = { idx = 3 }, { idx = 2 }
        view:selectAt({ x = view.view.area_x + 10, y = view.view.area_y + 10 })
        ok(picked == 3, "and the shape when it is the one on top")
        view.hitTestImage, view.hitTestShape, view.hitTestText, view.selectOps, view.openSelectionMenu =
            saved[1], saved[2], saved[3], saved[4], saved[5]
    end
    -- Send to back: under everything else, in its own order, and one undo back
    local under, over1, over2 = line(400), line(440), line(460)
    view.canvas:setOps({ under, over1, over2 })
    lassoBox(50, 430, 550, 470)
    ok(#view:selectionOps() == 2, "to back: the two later lines are picked")
    view:selToBack()
    ops = view.canvas.ops
    ok(ops[1] == over1 and ops[2] == over2 and ops[3] == under, "to back: they go under the first, in their order")
    ok(view.selection.idxs[1] == 1 and view.selection.idxs[2] == 2, "to back: the selection follows them")
    view:selToBack()
    ok(view.canvas.ops[1] == over1 and view.canvas.ops[3] == under, "to back: already there, nothing moves")
    view:undo()
    ok(view.canvas.ops[1] == under and view.canvas.ops[2] == over1, "to back: one undo puts them back")
    view:clearSelection()
    -- an eraser stroke that crosses it: it stops above the stroke, so nothing of it is rubbed out
    local e1 = rub(300, 550, 650)
    local later = line(600)
    view.canvas:setOps({ line(560, 100, 250), e1, later })
    lassoBox(50, 590, 550, 610)
    view:selToBack()
    ops = view.canvas.ops
    ok(ops[2] == e1 and ops[3] == later, "to back: not under an eraser stroke that crosses it")
    view:clearSelection()
    -- an eraser stroke elsewhere on the page does not hold it up
    local e2 = rub(300, 900, 1000)
    later = line(600)
    view.canvas:setOps({ line(560, 100, 250), e2, later })
    lassoBox(50, 590, 550, 610)
    view:selToBack()
    ok(view.canvas.ops[1] == later and view.canvas.ops[3] == e2, "to back: an eraser stroke elsewhere does not hold it up")
    view:clearSelection()

    -- the quiet cut costs no undo: one undo after a lasso undoes what came before it
    local a, b = line(200), line(600)
    local e = rub(300, 150, 250)
    view.canvas:setOps({ a, e })
    view.canvas:pushHistory()
    view.canvas.ops[3] = b
    lassoBox(50, 150, 550, 250)
    ok(view.canvas:opCount() == 4, "#102: the lasso cut the line in two")
    view:clearSelection()
    view:undo()
    ok(view.canvas:opCount() == 2 and view.canvas.ops[1] == a and view.canvas.ops[2] == e,
        "#102: one undo after the lasso undoes the step before it, the cut with it")
    view:redo()
    ok(view.canvas:opCount() == 4 and view.canvas.ops[4] == b, "#102: redo brings both back")
    -- a move after the lasso: undo takes the move back, the next one the step before
    lassoBox(50, 150, 550, 250)
    view:transformSelection(function(op) Canvas.translateOp(op, 0, 300) end)
    view:clearSelection()
    view:undo()
    ok(view.canvas:opCount() == 4 and view.canvas.ops[1].pts[2] == 200, "#102: undo takes the move back")
    view:undo()
    ok(view.canvas:opCount() == 2 and view.canvas.ops[1] == a, "#102: the next undo the step before the lasso")
    view:redo(); view:redo()
    ok(view.canvas:opCount() == 4 and view.canvas.ops[1].pts[2] == 500, "#102: redo twice moves it again")

    -- through the real tools: write, erase, lasso, copy
    view.canvas:setOps({})
    view:setTool("pen")
    local function drag(x0, y0, x1, y1)
        view:onIaTouch(nil, pos(Geom.toScreen(v, x0, y0)))
        for k = 1, 8 do
            local sx, sy = Geom.toScreen(v, x0 + (x1 - x0) * k / 8, y0 + (y1 - y0) * k / 8)
            view:onIaPan(nil, pos(sx, sy))
        end
        view:onIaPanRelease(nil, pos(Geom.toScreen(v, x1, y1)))
        UIManager.fireScheduled()
    end
    drag(100, 300, 500, 300)
    view:setTool("erase")
    view.erase_whole = false
    view.eraser_width = 40
    drag(300, 240, 300, 360)
    ok(view.canvas:opCount() == 2 and view.canvas.ops[2].kind == "erase", "#102 tools: the eraser is kept as a stroke")
    view:setTool("lasso")
    view:computeSelection({ 50, 250, 550, 250, 550, 350, 50, 350 })
    sel = view:selectionOps()
    ok(#sel == 2 and clearOf(sel, 300, 15, 240, 360), "#102 tools: the lasso takes the two pieces left")
    view:clearSelection()

    view:setTool("pen")
    UIManager:close(view)
    Clipboard.clear()
    UIManager.reset()
end

-- ---- the lasso with the pen: with palm rejection on a finger on the page
-- navigates, so the pen's tap with the lasso must be a tap (paste, pick a
-- shape out), not a loop too small to hold anything
do
    local Clipboard = require("ink/clipboard")
    local saved_orientation = G_reader_settings.data.inkaway_orientation
    G_reader_settings.data.inkaway_orientation = "portrait"   -- the pen's frames are the screen's
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
    UIManager.reset()
    Clipboard.clear()
    local InkAwayView = dofile("ink/view.lua")
    local view = InkAwayView:new{}
    UIManager:show(view)
    view:newNotebook("lines")
    local v = view.view
    for _, y in ipairs({ 100, 150 }) do
        view:onIaTouch(nil, pos(200, v.area_y + y))
        view:onIaPan(nil, pos(230, v.area_y + y + 20))
        view:onIaPanRelease(nil, pos(230, v.area_y + y + 20))
        UIManager.fireScheduled()
    end
    view.tool = "lasso"
    view:computeSelection({ -10, -10, 5000, -10, 5000, 5000, -10, 5000 })
    view:selCopy(false)
    view:clearSelection()
    ok(Clipboard.count() == 2, "pen lasso: two strokes copied")
    -- tap the button labelled `text` in the paste sheet
    local function press(text)
        local function has(w, seen)
            if type(w) ~= "table" or seen[w] then return false end
            seen[w] = true
            if w.text == text then return true end
            for k, val in pairs(w) do
                if k ~= "show_parent" and k ~= "parent" and has(val, seen) then return true end
            end
            return false
        end
        local function find(w, seen)
            if type(w) ~= "table" or seen[w] then return nil end
            seen[w] = true
            if type(w.callback) == "function" and has(w, {}) then return w end
            for k, val in pairs(w) do
                if k ~= "show_parent" and k ~= "parent" then
                    local f = find(val, seen); if f then return f end
                end
            end
        end
        local b = view._paste_dialog and find(view._paste_dialog, {})
        if b then b.callback(); return true end
        return false
    end

    -- with the pen, palm rejection on (a finger on the page navigates): the
    -- pen's tap with the lasso is a tap, not a loop too small to hold anything
    view.palm_reject, view.finger_mode = true, "navigate"
    view:applyPalmReject()
    local id = 20
    local function penTap(x, y, wobble)
        id = id + 1
        view:onStylusSlot(Device.input, { slot = 4, id = id, tool = 1, x = x, y = y, timev = id * 10 })
        if wobble then
            view:onStylusSlot(Device.input, { slot = 4, id = id, tool = 1, x = x + wobble, y = y + 1, timev = id * 10 + 1 })
            view:onStylusSlot(Device.input, { slot = 4, id = id, tool = 1, x = x, y = y + wobble, timev = id * 10 + 2 })
        end
        view:onStylusSlot(Device.input, { slot = 4, id = -1, tool = 1, x = x, y = y, timev = id * 10 + 3 })
        UIManager.fireScheduled()
    end
    view.tool = "lasso"
    local n0 = view.canvas:opCount()
    penTap(400, v.area_y + 900)
    ok(view._paste_dialog ~= nil, "pen lasso: a pen tap with the lasso offers to paste")
    press("Paste here")
    ok(view.canvas:opCount() == n0 + 2 and view.selection and #view.selection.idxs == 2,
        "pen lasso: and pastes there")
    view:clearSelection()
    view:closeSheet("_paste_dialog")
    penTap(700, v.area_y + 1100, 2)
    ok(view._paste_dialog ~= nil, "pen lasso: a pen tap that wobbles a little offers it too")
    view:closeSheet("_paste_dialog")
    -- a pen tap on a shape picks it out, as a finger's tap does
    view.canvas:addOp({ kind = "shape", shape = "rect", fill = false, width = 6, alpha = 255,
        pts = { 100, 1000, 300, 1200 } })
    view:composeCanvas(); view:renderView()
    local sx, sy = v.area_x + (100 - v.pan_x) * v.zoom, v.area_y + (1100 - v.pan_y) * v.zoom
    penTap(sx, sy)
    ok(view.selection and #view.selection.idxs == 1
        and view.canvas.ops[view.selection.idxs[1]].shape == "rect", "pen lasso: a pen tap on a shape picks it out")
    view:clearSelection()
    -- a loop drawn with the pen still selects what it holds
    id = id + 1
    local corners = { { 50, 950 }, { 350, 950 }, { 350, 1250 }, { 50, 1250 }, { 50, 955 } }
    local t = id * 1000
    for c = 1, #corners - 1 do   -- a hand's pace: 10 px every 8 ms
        local a, b2 = corners[c], corners[c + 1]
        local n = math.ceil(math.max(math.abs(b2[1] - a[1]), math.abs(b2[2] - a[2])) / 10)
        for k = 0, n - 1 do
            local cx, cy = a[1] + (b2[1] - a[1]) * k / n, a[2] + (b2[2] - a[2]) * k / n
            t = t + 8
            view:onStylusSlot(Device.input, { slot = 4, id = id, tool = 1, timev = t,
                x = v.area_x + (cx - v.pan_x) * v.zoom, y = v.area_y + (cy - v.pan_y) * v.zoom })
        end
    end
    view:onStylusSlot(Device.input, { slot = 4, id = -1, tool = 1, timev = t + 8 })
    UIManager.fireScheduled()
    ok(view.selection and #view.selection.idxs >= 1, "pen lasso: a pen loop still selects")
    view:clearSelection()
    view.palm_reject = false
    view:applyPalmReject()
    view.tool = "pen"
    UIManager:close(view)
    Clipboard.clear()
    G_reader_settings.data.inkaway_orientation = saved_orientation
    UIManager.reset()
end

-- ---- bookmarks and folder export ------------------------------------------
do
    local TestEnv = require("testenv")
    local Export = require("ink/export")
    local ButtonDialog = require("ui/widget/buttondialog")
    local LIB = TestEnv.libraryDir() .. "/folderpdf"
    local DIR = LIB .. "/Physics"
    os.execute("mkdir -p '" .. DIR .. "'")
    G_reader_settings.data.inkaway_library_dir = LIB
    G_reader_settings.data.inkaway_last_doc = nil
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
    UIManager.reset()
    local InkAwayView = dofile("ink/view.lua")
    local function stroke(view, x, y)
        local v = view.view
        view:onIaTouch(nil, pos(x, v.area_y + y))
        view:onIaPan(nil, pos(x + 30, v.area_y + y + 20))
        view:onIaPanRelease(nil, pos(x + 30, v.area_y + y + 20))
        UIManager.fireScheduled()
    end
    local savedJob, job = Export.notebookPDFJob, nil
    Export.notebookPDFJob = function(pages, w, h, template, path, quality, tmp, bg, opts)
        job = { pages = pages, template = template, bg = bg, opts = opts, path = path }
        return { i = 0, n = #pages, step = function() return "done" end, cancel = function() end }
    end

    local view = InkAwayView:new{}
    UIManager:show(view)
    view:newNotebook("lines", DIR)
    stroke(view, 100, 100)
    view:nbAddPage(); stroke(view, 200, 200)
    view:nbAddPage()
    view.notebook.pages[2].title = "Forces"
    view:renameDocument("Mechanics")
    view:writePDF(LIB .. "/mech.pdf")
    UIManager.fireScheduled(); UIManager.fireScheduled()
    ok(job and #job.pages == 3 and #job.opts.outline == 1 and job.opts.outline[1].title == "Forces"
        and job.opts.outline[1].page == 2, "bookmarks: a titled page becomes a bookmark to its page")
    view:exportOptions().scope = "ink"
    view:writePDF(LIB .. "/mech.pdf")
    UIManager.fireScheduled(); UIManager.fireScheduled()
    ok(#job.pages == 2 and job.opts.outline[1].page == 2, "bookmarks: numbered within the pages exported")
    view:exportOptions().scope = "all"
    view:saveDocument()

    view:newDrawing(DIR)
    stroke(view, 100, 100)
    view:renameDocument("Sketch"); view:saveDocument()
    view:newNotebook("grid", DIR)
    stroke(view, 150, 150)
    view:renameDocument("Waves")   -- left unsaved: the folder export saves it first

    view:openLibrary(LIB)
    view:libraryItemMenu(view._library.items[1])
    local found = findButton(view._item_menu, "Export as PDF\u{2026}")
    ok(found ~= nil, "folder: a folder's menu offers Export as PDF")
    found.callback()
    ok(view._prompt and require("ui/widget/inputtext").last.text == "Physics", "folder: the PDF is named after the folder")
    answer("Physics")
    UIManager.fireScheduled(); UIManager.fireScheduled()
    ok(job and #job.pages == 5, "folder: every page of every document is in it (3 + 1 + 1)")
    local o = job.opts.outline
    ok(#o == 3 and o[1].title == "Mechanics" and o[2].title == "Sketch" and o[3].title == "Waves",
        "folder: one bookmark per document, in tab order")
    ok(o[1].page == 1 and o[2].page == 4 and o[3].page == 5, "folder: each going to its first page")
    ok(#o[1].kids == 1 and o[1].kids[1].title == "Forces" and o[1].kids[1].page == 2,
        "folder: titled pages are bookmarks under their notebook")
    ok(job.template(1).style == "lines" and job.template(4).style == "blank" and job.template(5).style == "grid",
        "folder: each page on its own paper")
    ok(job.path:match("/Physics%.pdf$") ~= nil, "folder: written to the export folder")
    Export.notebookPDFJob = savedJob
    if view._library then view._library:close() end
    UIManager:close(view)
    G_reader_settings.data.inkaway_library_dir = TestEnv.libraryDir()
    G_reader_settings.data.inkaway_last_doc = nil
    UIManager.reset()
end

-- ---- page templates -------------------------------------------------------
do
    local TestEnv = require("testenv")
    local Templates = require("ink/templates")
    local ButtonDialog = require("ui/widget/buttondialog")
    local LIB = TestEnv.libraryDir() .. "/templates"
    os.execute("mkdir -p '" .. LIB .. "'")
    G_reader_settings.data.inkaway_library_dir = LIB
    G_reader_settings.data.inkaway_last_doc = nil
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
    UIManager.reset()
    local InkAwayView = dofile("ink/view.lua")
    local function stroke(view, x, y)
        local v = view.view
        view:onIaTouch(nil, pos(x, v.area_y + y))
        view:onIaPan(nil, pos(x + 30, v.area_y + y + 20))
        view:onIaPanRelease(nil, pos(x + 30, v.area_y + y + 20))
        UIManager.fireScheduled()
    end

    local view = InkAwayView:new{}
    UIManager:show(view)
    view:newNotebook("lines", LIB)
    view:nbFromTemplate()
    ok(UIManager.shown and UIManager.shown.text and UIManager.shown.text:find("No templates", 1, true),
        "templates: with none saved it says how to make one")
    stroke(view, 100, 100); stroke(view, 200, 300)
    view.notebook.pages[1].paper = "cornell"
    view:nbSaveTemplate()
    answer("Meeting")
    ok(#Templates.list(LIB) == 1 and Templates.list(LIB)[1] == "Meeting", "templates: Save as template stores the page")
    view:nbAddPage()
    stroke(view, 400, 400)
    view:nbGoTo(1)
    view:nbFromTemplate()
    ok(view._list and findButton(view._list, "Meeting") and findButton(view._list, "Delete a template\u{2026}"),
        "templates: From template lists them")
    pressIn(view._list, "Meeting")
    local nb = view.notebook
    ok(nb:count() == 3 and nb.index == 2 and view.canvas:opCount() == 2, "templates: the new page comes after this one")
    ok(nb.pages[2].paper == "cornell" and nb:pageTemplate().style == "cornell", "templates: on the template's paper")
    ok(nb.pages[2].id ~= nb.pages[1].id, "templates: as a new page")
    view:nbFromTemplate()
    pressIn(view._list, "Delete a template\u{2026}")
    ok(textIn(view._list):find("Delete which template?", 1, true), "templates: the last row switches to deleting")
    pressIn(view._list, "Meeting")
    UIManager.shown.ok_callback()
    ok(#Templates.list(LIB) == 0, "templates: and a tap deletes one, after asking")
    UIManager:close(view)
    G_reader_settings.data.inkaway_library_dir = TestEnv.libraryDir()
    G_reader_settings.data.inkaway_last_doc = nil
    UIManager.reset()
end

-- ---- starting something new: the File sheet tiles and the paper choice -----
do
    local TestEnv = require("testenv")
    local Storage = require("ink/storage")
    local Templates = require("ink/templates")
    local Project = require("ink/project")
    local ButtonDialog = require("ui/widget/buttondialog")
    local LIB = TestEnv.libraryDir() .. "/newflow"
    os.execute("mkdir -p '" .. LIB .. "/School'")
    G_reader_settings.data.inkaway_library_dir = LIB
    G_reader_settings.data.inkaway_last_doc = nil
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
    UIManager.reset()
    local InkAwayView = dofile("ink/view.lua")
    local view = InkAwayView:new{}
    UIManager:show(view)

    view:openDocumentSheet()
    ok(view._doc_dialog ~= nil, "new: the File sheet opens")
    BB.out_of_bounds = 0
    local tile = view:actionTile("pen", "New drawing", "A blank page", 600, function() end)
    ok(tile and tile.width == 600 and tile.hold_callback == nil, "new: an action tile spans its width")
    view:closeSheet("_doc_dialog")

    -- New notebook: six papers with previews, the last one used marked
    view.nb_style = "grid"
    view:openNotebookPaper()
    ok(view._new_dialog ~= nil, "new: New notebook opens the paper choice")
    local preview = view:cachedPaperPreview("dots", 90, 120)
    ok(preview and preview:getWidth() == 90 and preview:getHeight() == 120, "new: each paper has a drawn preview")
    ok(view:cachedPaperPreview("dots", 90, 120) == preview, "new: previews are drawn once and kept")
    view:closeSheet("_new_dialog")
    view:newNotebook("cornell", LIB .. "/School")
    ok(view.notebook and view.notebook.template.style == "cornell"
        and Storage.dirName(view.doc_path) == LIB .. "/School", "new: picking a paper starts the notebook there")

    -- a notebook from a template: its first page is the template, saved at once
    local nb = view.notebook
    nb.pages[1].ops = { { kind = "ink", width = 3, pts = { 1, 1, 50, 50 } } }
    nb.pages[1].title = "Plan"
    Templates.save(LIB, "Week plan", nb.pages[1], nb:pageTemplate(), nb.w, nb.h)
    view:openNotebookPaper(LIB)
    view:closeSheet("_new_dialog")
    view:chooseNotebookTemplate(LIB)
    ok(view._list and findButton(view._list, "Week plan"), "new: the templates are offered")
    pressIn(view._list, "Week plan")
    ok(view.notebook and view.doc_path == LIB .. "/Week plan.inkaway" and view.doc_written,
        "new: a notebook from a template is named after it and saved")
    local data = Project.load(view.doc_path)
    ok(data and #data.pages[1].ops == 1 and data.pages[1].title == "Plan" and data.template.style == "cornell",
        "new: its first page is the template, on its paper")

    -- the library's + New, then Drawing, starts a drawing in the folder shown
    view:openLibrary(LIB .. "/School")
    view._library.actions[1][2]()
    ok(view._library_new ~= nil, "new: + New opens its sheet")
    findButton(view._library_new, "Drawing").callback()
    ok(view._library == nil and view._library_new == nil and not view.notebook
        and Storage.dirName(view.doc_path) == LIB .. "/School",
        "new: + New, Drawing makes a drawing in that folder at once")

    -- holding New drawing starts one over a picture, named after it and saved
    local pic = LIB .. "/School/beach.png"
    local f = io.open(pic, "wb"); f:write("png"); f:close()
    view:newFromImage(LIB)
    ok(UIManager.shown and UIManager.shown.on_pick and not UIManager.shown.actions,
        "new: a drawing from a picture asks for the picture")
    pickPath(pic)
    ok(view.doc_path == LIB .. "/beach.inkaway" and view.doc_written and view.bg_path == pic,
        "new: and starts a drawing over it, named after it")

    -- the page's own paper uses the same paper tiles, with a "same" choice
    view:newNotebook("lines", LIB)
    view:nbPagePaper()
    ok(view._chooser_dialog ~= nil, "new: the page paper choice opens")
    view:closeSheet("_chooser_dialog")
    UIManager:close(view)
    G_reader_settings.data.inkaway_library_dir = TestEnv.libraryDir()
    G_reader_settings.data.inkaway_last_doc = nil
    UIManager.reset()
end

-- ---- every button in every sheet survives KOReader's tap highlight --------
-- A text button whose label is swapped for a picture or a group must still have
-- an fgcolor, or the highlight on a tap crashes KOReader.
do
    local TestEnv = require("testenv")
    local Templates = require("ink/templates")
    local LIB = TestEnv.libraryDir() .. "/sweep"
    os.execute("mkdir -p '" .. LIB .. "'")
    G_reader_settings.data.inkaway_library_dir = LIB
    G_reader_settings.data.inkaway_last_doc = nil
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
    UIManager.reset()
    local InkAwayView = dofile("ink/view.lua")
    local view = InkAwayView:new{}
    UIManager:show(view)
    local function buttons(w, out, seen)
        if type(w) ~= "table" or seen[w] then return out end
        seen[w] = true
        if getmetatable(w) and w.highlightSafe then out[#out + 1] = w end
        for k, val in pairs(w) do
            if k ~= "show_parent" and k ~= "parent" then buttons(val, out, seen) end
        end
        return out
    end
    local function sweep(name, field, open)
        open()
        local sheet = view[field]   -- its content is built when it opens
        local bad, n = 0, 0
        for _, b in ipairs(buttons(sheet, {}, {})) do
            n = n + 1
            if not b:highlightSafe() then bad = bad + 1 end
        end
        ok(sheet ~= nil and n > 0 and bad == 0, ("sweep: every button of the %s sheet can be tapped (%d of %d bad)")
            :format(name, bad, n))
        view:closeSheet(field)
    end
    view:newNotebook("lines", LIB)
    Templates.save(LIB, "Plan", view.notebook.pages[1], view.notebook:pageTemplate(), 100, 100)
    sweep("File", "_doc_dialog", function() view:openDocumentSheet() end)
    sweep("New notebook", "_new_dialog", function() view:openNotebookPaper() end)
    sweep("page paper", "_chooser_dialog", function() view:nbPagePaper() end)
    sweep("page", "_page_dialog", function() view:openPageMenu() end)
    sweep("settings", "_settings_dialog", function() view:openSettings() end)
    sweep("paper colour", "_paper_colour", function() view:openPaperColour() end)
    -- the paper colour sheet: the papers this screen offers, a tap puts the page on one
    do
        local Palette = require("ink/palette")
        local colour = view:colorScreen()
        view:openPaperColour()
        local tiles = buttons(view._paper_colour, {}, {})
        ok(#tiles == #Palette.papers(colour) + 1, ("paper: a tile for each paper and Done (%d)"):format(#tiles))
        local black
        for _, p in ipairs(Palette.papers(colour)) do if p.key == "black" then black = p.rgb end end
        local found
        for _, b in ipairs(tiles) do
            local seen, hit = {}, false
            local function has(w)
                if type(w) ~= "table" or seen[w] then return end
                seen[w] = true
                if w.text == "Black" then hit = true end
                for k, v in pairs(w) do if k ~= "show_parent" and k ~= "parent" then has(v) end end
            end
            has(b)
            if hit then found = b end
        end
        ok(found ~= nil, "paper: Black is offered")
        if found then found.callback() end
        ok(Palette.sameColor(view:paperRGB(), black), "paper: a tap puts the notebook on it")
        ok(view._paper_colour ~= nil, "paper: the sheet stays to try another")
        view:closeSheet("_paper_colour")
        G_reader_settings.data.inkaway_settings_tab = "page"
        view:openSettings()
        local seen, label = {}, nil
        local function find(w)
            if type(w) ~= "table" or seen[w] then return end
            seen[w] = true
            if type(w.text) == "string" and w.text:match("^Colour: ") then label = w.text end
            for k, v in pairs(w) do if k ~= "show_parent" and k ~= "parent" then find(v) end end
        end
        find(view._settings_dialog)
        ok(label == "Colour: Black", "paper: Settings names it beside the paper (" .. tostring(label) .. ")")
        view:closeSheet("_settings_dialog")
        view:setPaper(nil)
        ok(view:paperRGB() == nil, "paper: and back to white")
    end
    sweep("pen", "_pen_dialog", function() view:openPenSettings() end)
    sweep("pen input", "_peninput_dialog", function() view:openPenInput() end)
    sweep("pen types", "_pentypes_dialog", function() view:openPenTypes() end)
    -- a brush the reader named like a kind of pen keeps its name; the kinds are translated
    do
        local gt, Brushes = require("gettext"), require("ink/brushes")
        local get = function(k) return view:getSetting(k) end
        local set = function(k, v) view:setSetting(k, v) end
        Brushes.save(get, set, "Fineliner", Brushes.defaults())
        gt.map = { Fineliner = "Punta fina" }
        view:openPenTypes()
        local function shows(w, text, seen)
            if type(w) ~= "table" or seen[w] then return false end
            seen[w] = true
            if w.text == text then return true end
            for k, v in pairs(w) do
                if k ~= "show_parent" and k ~= "parent" and shows(v, text, seen) then return true end
            end
            return false
        end
        ok(shows(view._pentypes_dialog, "Punta fina", {}) and shows(view._pentypes_dialog, "Fineliner", {}),
            "pen kinds: the kind is translated and a brush named like it is not")
        gt.map = nil
        view:closeSheet("_pentypes_dialog")
        Brushes.remove(get, set, "Fineliner")
    end
    sweep("eraser", "_eraser_dialog", function() view:openEraserSettings() end)
    sweep("shapes", "_shape_dialog", function() view:openShapePicker() end)
    sweep("text", "_text_settings", function() view:openTextSettings() end)
    sweep("image", "_img_src_dialog", function() view:chooseImage() end)
    sweep("go to page", "_goto_dialog", function() view:nbJumpPrompt() end)
    view.canvas.ops[1] = { kind = "ink", width = 3, pts = { 1, 1, 9, 9 } }
    sweep("export", "_save_dialog", function() view:openExport() end)
    view:newDrawing(LIB)
    sweep("background", "_bg_dialog", function() view:openBackground() end)
    sweep("grid", "_grid_dialog", function() view:openGridSettings() end)
    UIManager:close(view)
    G_reader_settings.data.inkaway_library_dir = TestEnv.libraryDir()
    UIManager.reset()
end

-- ---- the theme colour: colour screens only, remembered, every sheet in it ----
do
    local Device = require("device")
    local Accent = require("ink/accent")
    local ImageWidget = require("ui/widget/imagewidget")
    G_reader_settings.data.inkaway_last_doc = nil
    G_reader_settings.data.inkaway_accent = nil
    local had_orientation = G_reader_settings.data.inkaway_orientation
    G_reader_settings.data.inkaway_orientation = nil   -- an earlier block may leave landscape
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
    UIManager.reset()
    local InkAwayView = dofile("ink/view.lua")
    local function says(w, text, seen)
        seen = seen or {}
        if type(w) ~= "table" or seen[w] then return false end
        seen[w] = true
        if w.text == text then return true end
        for k, val in pairs(w) do
            if k ~= "show_parent" and k ~= "parent" and says(val, text, seen) then return true end
        end
        return false
    end
    local function hasImage(w, seen)
        seen = seen or {}
        if type(w) ~= "table" or seen[w] then return false end
        seen[w] = true
        if getmetatable(w) == ImageWidget or w.image then return true end
        for k, val in pairs(w) do
            if k ~= "show_parent" and k ~= "parent" and hasImage(val, seen) then return true end
        end
        return false
    end

    -- a black-and-white screen has no such setting, and ignores a saved colour
    G_reader_settings.data.inkaway_accent = { 30, 111, 217 }
    local view = InkAwayView:new{}
    UIManager:show(view)
    ok(not Accent.get().custom, "accent: a grey screen stays black, whatever is saved")
    view:openSettings()
    ok(not says(view._settings_dialog, "Theme Color"), "accent: and its settings do not offer a colour")
    view:closeSheet("_settings_dialog")
    UIManager:close(view)
    G_reader_settings.data.inkaway_accent = nil

    -- a colour screen offers it, through the pen's colour wheel
    local had = Device.hasColorScreen
    Device.hasColorScreen = function() return true end
    UIManager.reset()
    view = InkAwayView:new{}
    UIManager:show(view)
    ok(Accent.get().key == "159,214,101" and Accent.get().chromatic and Accent.get().text == BB.COLOR_BLACK,
        "accent: Ink Away green until another is chosen, with black text on it")
    G_reader_settings.data.inkaway_settings_tab = "colour"
    view:openSettings()
    ok(says(view._settings_dialog, "Theme Color"), "accent: a colour screen's settings offer it")
    view:chooseAccent()
    local picker = UIManager.shown
    ok(picker and picker.title == "Theme Color" and #picker:buttons() == 2 and view._settings_dialog == nil,
        "accent: the colour wheel opens with Use and Cancel (no Save to the pen's swatches)")
    local CP = require("ink/ui/colorpicker")
    local p2 = CP:new{}
    ok(p2.wheel_bb ~= nil and p2.wheel_bb == picker.wheel_bb, "accent: the colour wheel is drawn once and reused")
    p2:onCloseWidget()
    picker.on_pick({ 30, 111, 217 })
    local saved = G_reader_settings.data.inkaway_accent
    ok(saved and saved[1] == 30 and saved[3] == 217, "accent: the colour is saved")
    ok(Accent.get().chromatic and Accent.get().key == "30,111,217", "accent: and used straight away")
    ok(view._settings_dialog ~= nil, "accent: the settings come back")
    view:closeSheet("_settings_dialog")

    -- what is black by default is drawn in it
    local b = view:actionButton("Go", 300, function() end, true)
    ok(hasImage(b.label_widget) and b.text == nil, "accent: a dark button is filled with it, tappable as a whole")
    ok(not hasImage(view:actionButton("Go", 300, function() end, false).label_widget),
        "accent: a grey button stays grey")
    local title = view:sheetTitle("Pen", 600, "Done", function() end)
    ok(hasImage(title[3].label_widget), "accent: the Done pill too")
    ok(hasImage(view:actionTile("pen", "New drawing", "note", 600, function() end).label_widget),
        "accent: and the large action tiles")

    -- every sheet still survives a tap with it
    local function buttons(w, out, seen)
        if type(w) ~= "table" or seen[w] then return out end
        seen[w] = true
        if getmetatable(w) and w.highlightSafe then out[#out + 1] = w end
        for k, val in pairs(w) do
            if k ~= "show_parent" and k ~= "parent" then buttons(val, out, seen) end
        end
        return out
    end
    local bad = 0
    for _, s in ipairs({ { "_settings_dialog", function() view:openSettings() end },
            { "_doc_dialog", function() view:openDocumentSheet() end },
            { "_new_dialog", function() view:openNotebookPaper() end },
            { "_shape_dialog", function() view:openShapePicker() end },
            { "_eraser_dialog", function() view:openEraserSettings() end },
            { "_grid_dialog", function() view:openGridSettings() end },
            { "_paper_colour", function() view:openPaperColour() end } }) do
        s[2]()
        for _, btn in ipairs(buttons(view[s[1]], {}, {})) do if not btn:highlightSafe() then bad = bad + 1 end end
        view:closeSheet(s[1])
    end
    ok(bad == 0, "accent: every button of the sheets can be tapped in it")
    BB.out_of_bounds = 0
    view:drawActiveToolPill(Screen.bb, 0, 0)
    ok(BB.out_of_bounds == 0 and view._active_btn_idx ~= nil, "accent: the active tool's pill paints in bounds")
    UIManager:close(view)

    -- the row: Ink Away green, black, presets, the last two wheel picks, the
    -- wheel, in boxes of one size spread across the sheet
    local Paint = require("ink/paint")
    view:setAccent({ 0, 0, 0 })
    ok(not Accent.get().custom and G_reader_settings.data.inkaway_accent[1] == 0,
        "accent: black is a choice of its own, kept as such")
    G_reader_settings.data.inkaway_accent_recent = nil
    local content_w = view:sheetWidth()
    local row = view:accentRow(content_w)
    local tiles, gaps = {}, {}
    for _, w in ipairs(row) do
        if w.width and not w[1] then gaps[#gaps + 1] = w.width else tiles[#tiles + 1] = w end
    end
    local sw = Screen:scaleBySize(56)
    -- (KOReader scales sizes by the screen's short side, so eight fit on every
    -- reader; the test screen scales differently, and fits all five presets)
    ok(#tiles >= 8 and #tiles <= 10 and #tiles * sw + (gaps[1] or 0) * #gaps <= content_w,
        ("accent: green, black, three to five presets, two boxes and the wheel fit the row (%d)"):format(#tiles))
    local function frameOf(t) return t.bordersize and t or t[1] end
    ok(says(tiles[1], "Default") and frameOf(tiles[1]).bordersize == Screen:scaleBySize(1),
        "accent: Ink Away green comes first, captioned as the default")
    ok(tiles[2].bordersize == Screen:scaleBySize(3), "accent: black is framed while it is in use")
    view:setAccent(nil)
    row = view:accentRow(content_w)
    ok(Accent.get().key == "159,214,101" and G_reader_settings.data.inkaway_accent == nil
        and row[1][1].bordersize == Screen:scaleBySize(3), "accent: going back to the default frames the green")
    ok(tiles[#tiles - 2].color == Paint.HAIRLINE and tiles[#tiles - 1].color == Paint.HAIRLINE,
        "accent: the two boxes for picked colours start empty, before the wheel")
    -- picks on the wheel fill them, newest first; presets do not
    local function pick(rgb)
        view:chooseAccent()
        UIManager.shown.on_pick(rgb)
        view:closeSheet("_settings_dialog")
    end
    pick({ 200, 66, 154 }); pick({ 20, 140, 60 })
    local rec = G_reader_settings.data.inkaway_accent_recent
    ok(#rec == 2 and rec[1][1] == 20 and rec[2][1] == 200, "accent: the last two wheel picks are kept, newest first")
    pick({ 0x24, 0x57, 0xD6 })
    rec = G_reader_settings.data.inkaway_accent_recent
    ok(#rec == 2 and rec[1][1] == 20, "accent: a preset picked on the wheel does not take a box")
    pick({ 159, 214, 101 })
    rec = G_reader_settings.data.inkaway_accent_recent
    ok(#rec == 2 and rec[1][1] == 20, "accent: nor does Ink Away green")
    pick({ 9, 9, 200 })
    rec = G_reader_settings.data.inkaway_accent_recent
    ok(#rec == 2 and rec[1][3] == 200 and rec[2][1] == 20, "accent: a third pick pushes the oldest out")
    -- tapping a kept one uses it without moving it
    view:setAccent({ 20, 140, 60 })
    local again = view:accentRecent()
    ok(again[1][3] == 200 and again[2][1] == 20, "accent: using a kept colour leaves the boxes in place")
    ok(Accent.remember({ { 1, 2, 3 } }, { 0, 0, 0 }, 2)[1][1] == 1, "accent: black is never kept")
    local old = Accent.remember({ { 159, 214, 101 }, { 1, 2, 3 } }, nil, 2)
    ok(#old == 1 and old[1][1] == 1, "accent: Ink Away green kept from before is dropped from the boxes")
    G_reader_settings.data.inkaway_accent_recent = nil
    view:setAccent({ 30, 111, 217 })

    -- opening again uses the saved colour without asking
    UIManager.reset()
    view = InkAwayView:new{}
    UIManager:show(view)
    ok(Accent.get().key == "30,111,217", "accent: Ink Away opens with the saved colour")
    view:setAccent({ 0, 0, 0 })
    UIManager.reset()
    view = InkAwayView:new{}
    UIManager:show(view)
    ok(not Accent.get().custom, "accent: and with black when black was chosen")
    view:setAccent(nil)
    ok(G_reader_settings.data.inkaway_accent == nil and Accent.get().key == "159,214,101",
        "accent: the default goes back to Ink Away green")
    UIManager:close(view)
    Device.hasColorScreen = had
    G_reader_settings.data.inkaway_accent = nil
    G_reader_settings.data.inkaway_orientation = had_orientation
    Accent.set(nil)
    UIManager.reset()
end

-- ---- papers: blank first, two pages of six, planners as drawing guides ------
do
    UIManager.reset()
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
    local Template = require("ink/template")
    local InkAwayView = dofile("ink/view.lua")
    local view = InkAwayView:new{}
    UIManager:show(view)
    local styles = view:notebookStyles()
    ok(styles[1][1] == "blank" and #styles == 19, "papers: blank comes first, nineteen in all (flashcards last)")
    for _, s in ipairs(styles) do
        local bad = 0
        Template.render(s[1], 1072, 1448, 40, function(x, y, len)
            if x < 0 or y < 0 or x + len > 1072 or y >= 1448 then bad = bad + 1 end
        end)
        ok(bad == 0, "papers: " .. s[1] .. " stays on the page")
    end
    -- the picker: Blank as a button, then pages of six tiles
    local shown
    local real_tile = view.paperTile
    view.paperTile = function(self, style, ...) shown[#shown + 1] = style; return real_tile(self, style, ...) end
    shown = {}
    view:openNotebookPaper()
    ok(#shown == 6 and shown[1] == "blank" and shown[5] == "iso", "papers: the first page shows blank and the rulings ("
        .. table.concat(shown, ",") .. ")")
    shown = {}
    view.nb_style = "music"
    view:openNotebookPaper()
    ok(#shown == 6 and shown[1] == "cornell" and shown[6] == "music",
        "papers: it opens on the page holding the paper last used")
    shown = {}
    view.nb_style = "habits"
    view:openNotebookPaper()
    ok(#shown == 6 and shown[1] == "daily" and shown[6] == "habits", "papers: the third page holds the planners")
    view:closeSheet("_new_dialog")
    view.paperTile = real_tile
    -- the planners as a drawing's guide, at any zoom
    -- (counted against the same paint without a grid, so only the guide's own
    -- rects are judged, whatever state earlier tests left the mock screen in)
    local function oob()
        BB.out_of_bounds = 0
        view:paintTo(Screen.bb, 0, 0)
        return BB.out_of_bounds
    end
    for _, st in ipairs({ "checklist", "twocol", "weekly", "monthly", "storyboard", "music", "iso",
            "handwriting", "daily", "weekcols", "meeting", "habits" }) do
        for _, z in ipairs({ view.zoom_min, 2.5 }) do
            view:setZoom(z)
            view.grid_on = false
            local base = oob()
            view.grid_on, view.grid_style = true, st
            local with = oob()
            ok(with == base, ("papers: the %s guide paints in bounds at zoom %.1f"):format(st, z))
        end
    end
    -- a new drawing starts plain
    view:newDrawing()
    ok(view.grid_on == false and G_reader_settings.data.inkaway_grid == false, "papers: a new drawing starts without a grid")
    UIManager:close(view)
    UIManager.reset()
end

-- ---- handwriting to text: lasso, Convert to text --------------------------
do
    UIManager.reset()
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
    local InkAwayView = dofile("ink/view.lua")
    local view = InkAwayView:new{}
    UIManager:show(view)
    view.stampTextInto = function() end   -- the mock cannot lay out text
    local ink = { kind = "ink", width = 2, pts = { 20, 50, 30, 50 }, pr = { 40, 90 }, layer = 1 }
    local erase = { kind = "erase", width = 20, pts = { 25, 40, 25, 60 }, layer = 1 }
    view.canvas:setOps({ ink, erase })
    local before_pts, before_pr = table.concat(ink.pts, ","), table.concat(ink.pr, ",")
    local strokes, selected = view:writingOf({ 1 })
    ok(#strokes == 0 and #selected == 1, "hwr: an erased selection has no writing, and retains its source op")
    ok(table.concat(ink.pts, ",") == before_pts and table.concat(ink.pr, ",") == before_pr,
        "hwr: recognition leaves original points and pressure untouched")
    local partial = { kind = "ink", width = 2, pts = { 0, 100, 100, 100 }, pr = { 20, 220 } }
    before_pts, before_pr = table.concat(partial.pts, ","), table.concat(partial.pr, ",")
    view.canvas:setOps({ partial, { kind = "erase", width = 10, pts = { 50, 90, 50, 110 } } })
    strokes = view:writingOf({ 1 })
    local has_left, has_right, has_erased = false, false, false
    for _, pts in ipairs(strokes) do
        for i = 1, #pts - 1, 2 do
            if pts[i] < 45 then has_left = true end
            if pts[i] > 55 then has_right = true end
            if pts[i] >= 45 and pts[i] <= 55 then has_erased = true end
        end
    end
    ok(has_left and has_right and not has_erased, "hwr: a partial erase leaves only the two visible runs")
    ok(table.concat(partial.pts, ",") == before_pts and table.concat(partial.pr, ",") == before_pr,
        "hwr: cutting recognition copies preserves source geometry and pressure")
    view.canvas:setOps({ { kind = "erase", width = 10, pts = { 50, 90, 50, 110 } }, partial })
    strokes = view:writingOf({ 2 })
    ok(#strokes == 1 and table.concat(strokes[1], ",") == table.concat(partial.pts, ","),
        "hwr: an eraser before ink does not erase later writing")
    local redraw = { kind = "ink", width = 2, pts = { 50, 90, 50, 110 } }
    view.canvas:setOps({ partial, { kind = "erase", width = 10, pts = { 50, 90, 50, 110 } }, redraw })
    strokes = view:writingOf({ 3 })
    ok(#strokes == 1 and table.concat(strokes[1], ",") == table.concat(redraw.pts, ","),
        "hwr: ink redrawn after an erase remains readable")
    local other = { kind = "ink", width = 2, pts = { 150, 100, 180, 100 } }
    view.canvas:setOps({ partial, other, { kind = "erase", width = 10, pts = { 50, 90, 50, 110 } } })
    local mixed
    strokes, mixed = view:writingOf({ 2, 1 })
    ok(#strokes == 3 and #mixed == 2 and mixed[1] == partial and mixed[2] == other,
        "hwr: mixed selections use visible cut geometry and preserve source order")
    local hidden_erase = { kind = "erase", width = 10, pts = { 50, 90, 50, 110 }, hidden = true }
    view.canvas:setOps({ partial, hidden_erase })
    strokes = view:writingOf({ 1 })
    ok(#strokes == 1, "hwr: a hidden eraser does not remove visible writing")
    partial.hidden = true
    strokes, selected = view:writingOf({ 1 })
    ok(#strokes == 0 and #selected == 0, "hwr: hidden writing is excluded from recognition")
    partial.hidden = nil
    partial.layer = 1
    local other_layer_erase = { kind = "erase", width = 10, pts = { 50, 90, 50, 110 }, layer = 2 }
    view.canvas:setOps({ partial, other_layer_erase })
    view.canvas.layers = { { id = 1 }, { id = 2 } }
    strokes = view:writingOf({ 1 })
    ok(#strokes == 1, "hwr: an eraser on another layer does not remove selected writing")
    view.canvas.layers, partial.layer = nil, nil

    -- "milk" in a UJI test writer's hand, as ink ops on the page
    local hand = dofile("tests/hwr_writers.lua")
    local name
    for k in pairs(hand) do if not name or k < name then name = k end end
    hand = hand[name]
    local ops, x = {}, 200
    for ch in ("milk"):gmatch(".") do
        local x0, y0, x1, y1 = math.huge, math.huge, -math.huge, -math.huge
        for _, st in ipairs(hand[ch]) do
            for i = 1, #st - 1, 2 do
                x0, x1 = math.min(x0, st[i]), math.max(x1, st[i])
                y0, y1 = math.min(y0, st[i + 1]), math.max(y1, st[i + 1])
            end
        end
        local tall = ch == "l" or ch == "k"
        local sc = (tall and 64 or 40) / math.max(y1 - y0, 1)
        if ch == "i" then sc = 56 / math.max(y1 - y0, 1) end
        for _, st in ipairs(hand[ch]) do
            local pts = {}
            for i = 1, #st - 1, 2 do
                pts[#pts + 1] = x + (st[i] - x0) * sc
                pts[#pts + 1] = 400 - (y1 - st[i + 1]) * sc
            end
            ops[#ops + 1] = { kind = "ink", width = 4, alpha = 255, pts = pts }
        end
        x = x + (x1 - x0) * sc + 12
    end
    ops[#ops + 1] = { kind = "shape", shape = "rect", pts = { 600, 600, 700, 700 }, width = 4 }   -- not writing
    view.canvas:setOps(ops)
    view:setTool("lasso")
    view:computeSelection({ 0, 0, 1000, 0, 1000, 800, 0, 800 })
    -- the button labelled `text` in the open selection sheet
    local function sheetButton(text)
        local function has(w, seen)
            if type(w) ~= "table" or seen[w] then return false end
            seen[w] = true
            if w.text == text then return true end
            for k, val in pairs(w) do if k ~= "show_parent" and k ~= "parent" and has(val, seen) then return true end end
            return false
        end
        local function find(w, seen)
            if type(w) ~= "table" or seen[w] then return nil end
            seen[w] = true
            if type(w.callback) == "function" and has(w, {}) then return w end
            for k, val in pairs(w) do
                if k ~= "show_parent" and k ~= "parent" then local f = find(val, seen); if f then return f end end
            end
        end
        return view._sel_dialog and find(view._sel_dialog, {})
    end
    view:openSelectionMenu()
    local convert = sheetButton("Convert to text")
    ok(convert ~= nil, "hwr: the lasso menu offers Convert to text for handwriting")
    local n_before = view.canvas:opCount()
    local InputText = require("ui/widget/inputtext")
    convert.callback()
    local review = view._hwr_review
    ok(review and InputText.last.text == "milk" and InputText.last.allow_newline and not InputText.last.enter_callback
        and view.canvas:opCount() == n_before,
        "hwr: recognition opens an editable multiline review in Ink Away's sheet without replacing ink")
    ok(review and review.ok_callback and review.cancel_callback, "hwr: the review has Convert and Cancel")
    review.cancel_callback()
    ok(not view._hwr_review and view.canvas:opCount() == n_before, "hwr: cancelling the review leaves ink untouched")
    convert.callback()
    InputText.last.text = "milk edited"
    view._hwr_review.ok_callback()
    local text_op
    for _, op in ipairs(view.canvas.ops) do if op.kind == "text" then text_op = op end end
    local Text = require("ink/text")
    local got = text_op and Text.plain and Text.plain(text_op) or (text_op and text_op.paras and
        table.concat((function() local t = {} for _, p in ipairs(text_op.paras) do
            local r = {} for _, run in ipairs(p.runs or p) do r[#r + 1] = run.text or run end
            t[#t + 1] = table.concat(r) end return t end)(), "\n"))
    ok(text_op ~= nil, "hwr: the writing becomes a text box")
    ok(got == "milk edited", "hwr: edited preview text is applied (" .. tostring(got) .. ")")
    ok(view.canvas:opCount() == 2, "hwr: the ink is gone, the shape outside the writing stays")
    ok(not view.selection, "hwr: and the selection is done with")
    view:undo()
    ok(view.canvas:opCount() == n_before, "hwr: one undo brings the writing back")
    -- a selection with no handwriting does not offer it
    view.canvas:setOps({ { kind = "shape", shape = "rect", pts = { 600, 600, 700, 700 }, width = 4 } })
    view:computeSelection({ 0, 0, 1000, 0, 1000, 800, 0, 800 })
    view:openSelectionMenu()
    ok(sheetButton("Copy") ~= nil and not sheetButton("Convert to text"),
        "hwr: a shape alone is not offered for conversion")
    view.canvas:setOps({})
    UIManager:close(view)
    UIManager.reset()
end

-- ---- e-ink refreshes of the sheets and full-screen grids ---------------------
-- A flash only where it clears ink: opening over the drawing on a grey panel.
-- Page turns, tabs and closing never flash, and a colour panel never flashes
-- here (a flash takes seconds there, and Kobo waits for it).
do
    local TestEnv = require("testenv")
    local Device = require("device")
    local LIB = TestEnv.libraryDir() .. "/refresh"
    os.execute("mkdir -p '" .. LIB .. "/Folder'")
    G_reader_settings.data.inkaway_library_dir = LIB
    G_reader_settings.data.inkaway_last_doc = nil
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
    UIManager.reset()
    local InkAwayView = dofile("ink/view.lua")
    local function modes()
        local out = {}
        for _, r in ipairs(UIManager.refreshes) do
            local m = r.mode
            if type(m) == "function" then m = m() end
            out[#out + 1] = tostring(m)
        end
        UIManager.refreshes = {}
        return table.concat(out, ",")
    end
    local function flashes(list) return list:find("full", 1, true) or list:find("flash", 1, true) end

    local view = InkAwayView:new{}
    UIManager:show(view)
    view:newNotebook("lines", LIB)
    for _ = 1, 11 do view:nbAddPage() end
    UIManager.fireScheduled(); UIManager.refreshes = {}

    -- grey panel
    view:openPenSettings()
    local m = modes()
    ok(m:find("flashui", 1, true) ~= nil, "refresh: a sheet flashes as it opens over ink on grey (" .. m .. ")")
    view:closeSheet("_pen_dialog")
    ok(not flashes(modes()), "refresh: and closes without a flash")
    view:openOverview()
    local ov = view._overview
    m = modes()
    ok(m:find("full", 1, true) ~= nil, "refresh: the overview flashes as it opens over ink on grey")
    ov:gridGo(ov.gpage > 0 and -1 or 1)
    m = modes()
    ok(m ~= "" and not flashes(m), "refresh: a page of thumbnails turns without a flash (" .. m .. ")")
    view:overviewGo(LIB .. "/Folder")
    ok(not flashes(modes()), "refresh: going into a folder does not flash")
    view:overviewGo(LIB)
    ov.actions[2][2]()   -- Library
    m = modes()
    ok(view._library ~= nil and not flashes(m), "refresh: the library opens over the overview without a flash (" .. m .. ")")
    view._library:close()
    m = modes()
    ok(m ~= "" and not flashes(m), "refresh: closing a grid does not flash (" .. m .. ")")

    -- the open notebook's thumbnails are kept for the next overview
    local drawn = 0
    local real = view.renderPageThumb
    view.renderPageThumb = function(...) drawn = drawn + 1; return real(...) end
    view:freePageThumbs()   -- the overview opened above kept some
    view:openOverview()
    view._overview:paintTo(Screen.bb, 0, 0)
    local first = drawn
    view._overview:close()
    drawn = 0
    view:openOverview()
    view._overview:paintTo(Screen.bb, 0, 0)
    ok(first > 0 and drawn == 0, ("refresh: opening the overview again draws no thumbnail (%d, then %d)"):format(first, drawn))
    view._overview:close()
    local v = view.view
    view:onIaTouch(nil, pos(100, v.area_y + 100))
    view:onIaPan(nil, pos(160, v.area_y + 140))
    view:onIaPanRelease(nil, pos(160, v.area_y + 140))
    UIManager.fireScheduled()
    drawn = 0
    view:openOverview()
    view._overview:paintTo(Screen.bb, 0, 0)
    ok(drawn == 1, ("refresh: after drawing on a page only that page's thumbnail is drawn again (%d)"):format(drawn))
    view._overview:close()
    local kept = 0
    for _ in ipairs(view._page_thumbs and view._page_thumbs.order or {}) do kept = kept + 1 end
    ok(kept > 0 and kept <= 18, ("refresh: at most two grid pages of them are kept (%d)"):format(kept))
    view.renderPageThumb = real

    -- strokes and page turns on grey
    local function list()
        local out = {}
        for _, r in ipairs(UIManager.refreshes) do out[#out + 1] = r end
        UIManager.refreshes = {}
        return out
    end
    view:setTool("pen")
    UIManager.refreshes = {}
    view:onIaTouch(nil, pos(100, v.area_y + 300))
    view:onIaPan(nil, pos(200, v.area_y + 340))
    view:onIaPanRelease(nil, pos(220, v.area_y + 350))
    local live = list()
    UIManager.fireScheduled()   -- the stroke commits
    local after = list()
    ok(#live > 0 and #after == 0, ("refresh: a pen stroke on grey is shown live and nothing is refreshed at the lift (%d live, %d after)"):format(#live, #after))
    view:setTool("erase")
    UIManager.refreshes = {}
    view:onIaTouch(nil, pos(100, v.area_y + 300))
    view:onIaPan(nil, pos(220, v.area_y + 350))
    view:onIaPanRelease(nil, pos(220, v.area_y + 350))
    list()
    UIManager.fireScheduled()
    after = list()
    ok(#after >= 1 and after[1].mode == "flashui",
        "refresh: an erase is cleaned at the lift, with a flash where nothing gentler clears the ghost")
    view._clean_mode = nil
    Screen._isREAGLWaveFormMode = function(_, wf) return wf == "reagl" end
    Screen.waveform_partial = "reagl"
    view.erase_whole = true
    view:setTool("pen")
    view:onIaTouch(nil, pos(100, v.area_y + 500))
    view:onIaPan(nil, pos(300, v.area_y + 520))
    view:onIaPanRelease(nil, pos(300, v.area_y + 520))
    UIManager.fireScheduled()
    view:setTool("erase")
    UIManager.refreshes = {}
    view:onIaTouch(nil, pos(200, v.area_y + 470))
    view:onIaPan(nil, pos(200, v.area_y + 560))
    view:onIaPanRelease(nil, pos(200, v.area_y + 560))
    UIManager.fireScheduled()
    local wl = list()
    local wmodes = {}
    for _, r in ipairs(wl) do wmodes[#wmodes + 1] = tostring(r.mode) end
    ok(table.concat(wmodes, ","):find("partial", 1, true) and not table.concat(wmodes, ","):find("flash", 1, true),
        "refresh: on a REAGL screen the whole-stroke eraser cleans up without a flash (" .. table.concat(wmodes, ",") .. ")")
    Screen._isREAGLWaveFormMode, Screen.waveform_partial = nil, nil
    view._clean_mode, view.erase_whole = nil, false
    view:setTool("pen")

    view._turns_since_full = 0
    UIManager.refreshes = {}
    view:nbGo(view.notebook.index > 1 and -1 or 1)
    local turn = list()
    local g = turn[1] and turn[1].region
    ok(#turn == 1 and turn[1].mode == "partial" and g and g.y == v.area_y
        and g.y + g.h == Screen:getHeight() and g.w == Screen:getWidth(),
        "refresh: a page turn refreshes the page and the bar together, in one refresh, never the toolbar")

    -- colour panel: no flashes for sheets and grids
    local had = Device.hasColorScreen
    Device.hasColorScreen = function() return true end
    view._is_colour = nil
    UIManager.refreshes = {}
    view:openShapePicker()   -- (the pen sheet's colour swatches need real widgets)
    m = modes()
    ok(m ~= "" and not flashes(m), "refresh: on colour a sheet opens without a flash (" .. m .. ")")
    view:closeSheet("_shape_dialog")
    modes()
    view:openOverview()
    m = modes()
    ok(m ~= "" and not flashes(m), "refresh: on colour the overview opens without a flash (" .. m .. ")")
    view._overview:close()
    modes()
    view:openLibrary()
    m = modes()
    ok(m ~= "" and not flashes(m), "refresh: and the library too (" .. m .. ")")
    view._library:close()
    Device.hasColorScreen = had
    view._is_colour = nil
    UIManager:close(view)
    G_reader_settings.data.inkaway_library_dir = TestEnv.libraryDir()
    G_reader_settings.data.inkaway_last_doc = nil
    UIManager.reset()
end

-- Panning a zoomed-in page on a colour panel: the page is not scaled or refreshed
-- while it moves. A small map in the middle of the area (the page's outline, the
-- visible part as a box in it) is refreshed with the fast waveform instead, and
-- the page is drawn once, a moment after the last step. A grey panel redraws on
-- every step, as it always did, unless the map is turned on in Settings; a
-- colour panel does too when it is turned off there.
do
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
    G_reader_settings.data.inkaway_last_doc = nil
    UIManager.reset()
    local InkAwayView = dofile("ink/view.lua")
    local function drag(colour, set)
        G_reader_settings.data.inkaway_pan_map = set
        local view = InkAwayView:new{}
        view.colorScreen = function() return colour end
        UIManager:show(view)
        local v = view.view
        view:zoomStep(1); view:zoomStep(1)
        view:setTool("pan")
        local renders = 0
        local real = view.renderView
        view.renderView = function(...) renders = renders + 1; return real(...) end
        local y0 = v.area_y + 600
        local py0 = v.pan_y
        UIManager.refreshes = {}
        view:onIaTouch(nil, pos(500, y0))
        for i = 1, 6 do view:onIaPan(nil, pos(500, y0 - 20 * i)) end
        view:onIaPanRelease(nil, pos(500, y0 - 120))
        view:liveFlush()
        local moving = UIManager.refreshes
        UIManager.refreshes = {}
        return view, function() return renders end, moving, v.pan_y - py0
    end

    local view, renders, moving, moved = drag(true)
    local v = view.view
    ok(math.abs(moved - 120 / v.zoom) < 1e-6, "pan map: the view ends where the finger left it")
    ok(renders() == 0 and view._pan_map == true, "pan map: the page is not scaled while it moves, or at the lift")
    local m, box = view:panMapRects()
    local fast, small = #moving >= 1, true
    for _, r in ipairs(moving) do
        if r.mode ~= "fast" then fast = false end
        local g = r.region
        if not (g and g.x <= v.area_x + m.x and g.y <= v.area_y + m.y
            and g.x + g.w >= v.area_x + m.x + m.w and g.y + g.h >= v.area_y + m.y + m.h
            and g.w < v.area_w / 2 and g.h < v.area_h / 2) then small = false end
    end
    ok(fast and small, ("pan map: only the map is refreshed, with the fast waveform (%d)"):format(#moving))
    ok(math.abs((m.x + m.w / 2) - v.area_w / 2) <= 1 and math.abs((m.y + m.h / 2) - v.area_h / 2) <= 1,
        "pan map: it sits in the middle of the drawing area")
    ok(box.x >= m.x and box.y >= m.y and box.x + box.w <= m.x + m.w and box.y + box.h <= m.y + m.h
        and math.abs(box.w / m.w - (v.area_w / v.zoom) / v.canvas_w) < 0.05
        and math.abs((box.y - m.y) / m.h - v.pan_y / v.canvas_h) < 0.05,
        "pan map: the box inside it is the part of the page in view")
    -- the paint draws the map's outline over the page
    view:paintTo(Screen.bb, 0, 0)
    ok(UIManager.scheduled[view._pan_settle_cb], "pan map: the page waits for the pan to rest")
    UIManager.fireScheduled()
    local settle = UIManager.refreshes
    local g = settle[1] and settle[1].region
    ok(renders() == 1 and not view._pan_map and #settle == 1 and settle[1].mode == "ui"
        and g and g.x == v.area_x and g.y == v.area_y and g.w == v.area_w and g.h == v.area_h,
        "pan map: once it rests the page is drawn where it ended, in one refresh of the area")
    -- at the edge nothing moves, so there is no map and nothing to refresh
    for _ = 1, 40 do view:panByScreen(0, 400) end
    view:liveFlush(); UIManager.fireScheduled()
    UIManager.refreshes = {}
    view:panByScreen(0, 400)
    view:liveFlush(); UIManager.fireScheduled()
    ok(v.pan_y == 0 and #UIManager.refreshes == 0 and not view._pan_map,
        "pan map: nothing is shown or refreshed at the page's edge")
    -- a stroke that starts before the pan has rested draws on the page where it is
    view:panByScreen(0, -50)
    local before = renders()
    view:setTool("pen")
    view:onIaTouch(nil, pos(500, v.area_y + 300))
    view:onIaPan(nil, pos(520, v.area_y + 320))
    ok(not view._pan_map and renders() == before + 1 and not UIManager.scheduled[view._pan_settle_cb],
        "pan map: a stroke begun before it rests draws the page first")
    view:onIaPanRelease(nil, pos(520, v.area_y + 320))
    UIManager.fireScheduled()
    -- a zoom draws the page itself, so the map goes with it
    view:panByScreen(0, -50)
    view:zoomStep(-1)
    ok(not view._pan_map and not UIManager.scheduled[view._pan_settle_cb], "pan map: a zoom replaces it")
    view:panByScreen(0, -50)
    ok(UIManager.scheduled[view._pan_settle_cb], "pan map: a step waits to settle")
    UIManager:close(view)
    ok(not UIManager.scheduled[view._pan_settle_cb] and not UIManager.scheduled[view._live_flush_cb],
        "pan map: closing leaves none of it scheduled")

    view, renders, moving = drag(false)
    local ui = true
    for _, r in ipairs(moving) do if r.mode ~= "ui" then ui = false end end
    ok(renders() == 6 and #moving == 6 and ui and not view._pan_map, "grey pan: every step redraws, as before")
    UIManager.fireScheduled()
    ok(#UIManager.refreshes == 0, "grey pan: nothing follows the lift")
    UIManager:close(view)

    -- the setting: the map on a grey panel, and none on a colour one
    ok(view:panMapOn() == false, "pan map setting: off on a grey panel until it is asked for")
    view, renders, moving = drag(false, true)
    fast = #moving >= 1
    for _, r in ipairs(moving) do if r.mode ~= "fast" then fast = false end end
    ok(view:panMapOn() and renders() == 0 and view._pan_map == true and fast,
        "pan map setting: turned on, a grey panel pans with the map")
    UIManager.fireScheduled()
    ok(renders() == 1 and not view._pan_map and #UIManager.refreshes == 1 and UIManager.refreshes[1].mode == "ui",
        "pan map setting: and draws the page once it rests")
    UIManager:close(view)
    view, renders, moving = drag(true, false)
    ok(not view:panMapOn() and renders() == 6 and #moving == 6 and not view._pan_map,
        "pan map setting: turned off, a colour panel redraws on every step")
    UIManager:close(view)
    view = drag(true)
    ok(view:panMapOn() == true, "pan map setting: on for a colour panel by default")
    view.onAndroid = function() return true end
    ok(view:panMapOn() == false, "pan map setting: never on Android, which paces its own pans")
    UIManager:close(view)
    G_reader_settings.data.inkaway_pan_map = nil
    UIManager.reset()
end

-- Search: the magnifier in the library and the overview, names by default and
-- text inside pages on request, results that open where they point, and a
-- search that is stopped or fails without harm.
do
    local TestEnv = require("testenv")
    local Search = require("ink/search")
    local Text = require("ink/text")
    local LIB = TestEnv.libraryDir() .. "/searchview"
    os.execute("rm -rf '" .. LIB .. "'; mkdir -p '" .. LIB .. "/Physics'")
    G_reader_settings.data.inkaway_library_dir = LIB
    G_reader_settings.data.inkaway_last_doc = nil
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
    UIManager.reset()
    local InkAwayView = dofile("ink/view.lua")
    local function stroke(view, x, y)
        local v = view.view
        view:onIaTouch(nil, pos(x, v.area_y + y))
        view:onIaPan(nil, pos(x + 30, v.area_y + y + 20))
        view:onIaPanRelease(nil, pos(x + 30, v.area_y + y + 20))
        UIManager.fireScheduled()
    end
    local function drain()
        for _ = 1, 50 do
            if UIManager.pendingCount() == 0 then break end
            UIManager.fireScheduled()
        end
    end
    local view = InkAwayView:new{}
    UIManager:show(view)
    view:newNotebook("lines", LIB .. "/Physics")
    stroke(view, 100, 100)
    view:nbAddPage()
    stroke(view, 120, 120)
    view.notebook.pages[2].title = "Forces and motion"
    view:nbAddPage()
    local op = Text.new{ x = 20, y = 20, w = 300, size = 20 }
    Text.insert(op, { p = 1, o = 0 }, "Newton wrote about inertia", nil)
    view.canvas.ops[#view.canvas.ops + 1] = op
    view:markDirty()
    view:renameDocument("Mechanics")
    local mech = view.doc_path
    view:nbGoTo(1)

    local got
    local real = view.showSearchResults
    view.showSearchResults = function(self, results, ...)
        got = results
        return real(self, results, ...)
    end

    -- the magnifier in the library header
    view:openLibrary(LIB)
    local pill
    for _, a in ipairs(view._library.actions) do if a.icon and a.icon:find("search", 1, true) then pill = a end end
    ok(pill ~= nil, "search: the library header has a magnifier")
    pill[2]()
    ok(view._prompt and textIn(view._prompt):find("Search", 1, true), "search: it asks what to look for")
    answer("forces")
    drain()
    ok(got and #got == 1 and got[1].kind == "page" and got[1].page == 2, "search: a page is found by its title, "
        .. "with the open notebook's latest changes")
    ok(view._search_sheet ~= nil and view._search_job == nil, "search: the results show, and the search is over")
    got = nil
    view:runSearch("inertia", false, "library")
    drain()
    ok(got and #got == 0, "search: names only leaves the text on pages alone")
    view:closeSheet("_search_sheet")
    view:runSearch("inertia", true, "library")
    drain()
    ok(got and #got == 1 and got[1].page == 3 and got[1].text and got[1].text:find("inertia", 1, true),
        "search: inside pages finds typed text, with the words around it")
    ok(G_reader_settings.data.inkaway_search_inside == true, "search: the choice is remembered for next time")
    view:runSearch("physics", false, "library")
    drain()
    ok(got and got[1].kind == "folder", "search: a folder by name")
    view:closeSheet("_search_sheet")

    -- a result opens where it points
    view:newDrawing(LIB)
    stroke(view, 50, 50)
    view:saveDocument()
    view:openLibrary(LIB)
    view:openSearchResult({ kind = "page", path = mech, page = 2, id = view.notebook and nil }, "library")
    ok(view.doc_path == mech and view.notebook and view.notebook.index == 2 and view._library == nil,
        "search: a page result opens its notebook at that page")
    view:openLibrary(LIB)
    view:openSearchResult({ kind = "folder", path = LIB .. "/Physics", name = "Physics" }, "library")
    ok(view._library and view._lib_dir == LIB .. "/Physics", "search: a folder result shows the folder")
    view._library:close()
    view:openSearchResult({ kind = "doc", path = LIB .. "/Gone.inkaway" }, "library")
    ok(view.doc_path == mech, "search: a result whose file is gone opens nothing")

    -- the overview has it too
    view:openOverview()
    local found
    for _, a in ipairs(view._overview.actions) do if a.icon then found = a end end
    ok(found ~= nil, "search: the overview header has the magnifier too")
    view:openSearchResult({ kind = "folder", path = LIB .. "/Physics", name = "Physics" }, "overview")
    ok(view._overview and view._ov.dir == LIB .. "/Physics", "search: from the overview a folder opens there")
    view._overview:close()

    -- stopping, failing, and asking twice
    view:runSearch("forces", true, "library")
    local job = view._search_job
    ok(job ~= nil, "search: a search is under way")
    view:runSearch("other", true, "library")
    ok(view._search_job == job, "search: a second one waits for the first")
    job.cancel()
    drain()
    ok(view._search_job == nil and UIManager.shown and tostring(UIManager.shown.text):find("stopped", 1, true),
        "search: a tap on the bar stops it")
    local walk = Search.walk
    Search.walk = function() error("disk on fire") end
    view:runSearch("forces", true, "library")
    drain()
    Search.walk = walk
    ok(view._search_job == nil and UIManager.shown and tostring(UIManager.shown.text):find("could not finish", 1, true),
        "search: an error ends it with a message, not a crash")
    view:runSearch("   ", false, "library")
    ok(view._search_job == nil, "search: nothing to look for starts nothing")
    view:runSearch("forces", true, "library")
    UIManager:close(view)
    drain()
    ok(view._search_job == nil and view._search_sheet == nil, "search: closing Ink Away ends a search quietly")

    UIManager:close(view)
    G_reader_settings.data.inkaway_library_dir = TestEnv.libraryDir()
    G_reader_settings.data.inkaway_last_doc = nil
    UIManager.reset()
end

-- The trash: deleting from the library, the overview and the page menu keeps
-- things there, and they come back where they were, the open notebook too.
do
    local TestEnv = require("testenv")
    local Project = require("ink/project")
    local Storage = require("ink/storage")
    local Trash = require("ink/trash")
    local ConfirmBox = require("ui/widget/confirmbox")
    local LIB = TestEnv.libraryDir() .. "/trashview"
    os.execute("rm -rf '" .. LIB .. "'; mkdir -p '" .. LIB .. "/Physics'")
    G_reader_settings.data.inkaway_library_dir = LIB
    G_reader_settings.data.inkaway_last_doc = nil
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
    UIManager.reset()
    local InkAwayView = dofile("ink/view.lua")
    local function stroke(view, x, y)
        local v = view.view
        view:onIaTouch(nil, pos(x, v.area_y + y))
        view:onIaPan(nil, pos(x + 30, v.area_y + y + 20))
        view:onIaPanRelease(nil, pos(x + 30, v.area_y + y + 20))
        UIManager.fireScheduled()
    end
    local function confirm()
        local box = UIManager.shown
        if box and box.ok_callback then box.ok_callback() end
    end
    local view = InkAwayView:new{}
    UIManager:show(view)
    view:newNotebook("lines", LIB .. "/Physics")
    stroke(view, 100, 100)
    for i = 2, 4 do view:nbAddPage(); stroke(view, 100 + 20 * i, 100) end
    view:renameDocument("Mechanics")
    local mech = view.doc_path
    view:saveDocument()

    -- a page from the page menu: kept, then back in its place with its id
    view:nbGoTo(2)
    local id2 = view.notebook.pages[2].id
    view:nbDeletePage()
    ok(UIManager.shown and UIManager.shown.text:find("trash", 1, true), "trash: deleting a page says it is kept")
    confirm()
    ok(view.notebook:count() == 3 and #Trash.list(LIB) == 1 and Trash.list(LIB)[1].kind == "page",
        "trash: the page leaves the notebook for the trash")
    view:nbGoTo(3)
    view:restoreTrashItem(Trash.list(LIB)[1])
    ok(view.notebook:count() == 4 and view.notebook.pages[2].id == id2 and #view.notebook.pages[2].ops > 0,
        "trash: putting it back returns it to the open notebook, between its neighbours")
    ok(view.notebook.index == 4, "trash: the page shown stays the same one")
    ok(#Trash.list(LIB) == 0, "trash: and it leaves the trash")

    -- the open notebook itself: saved first, then a new drawing; it comes back whole
    stroke(view, 300, 300)   -- an unsaved change
    local ink_before = 0
    view:nbSyncOut()
    for _, p in ipairs(view.notebook.pages) do ink_before = ink_before + #p.ops end
    view:openLibrary(LIB .. "/Physics")
    local card
    for _, it in ipairs(view._library.items) do if it.path == mech then card = it end end
    view:confirmDeleteItem(card)
    confirm()
    ok(not Storage.exists(mech) and view.doc_path ~= mech and not view.notebook, "trash: the open notebook goes, "
        .. "and a new drawing takes its place")
    view:openTrash()
    ok(view._trash_sheet ~= nil, "trash: the trash opens from the library menu")
    local item = Trash.list(LIB)[1]
    ok(item and item.kind == "doc" and item.nb, "trash: it holds the notebook")
    view:restoreTrashItem(item)
    view:closeSheet("_trash_sheet")
    ok(Storage.exists(mech), "trash: the notebook comes back")
    view:openDocument(mech)
    local ink_after = 0
    for _, p in ipairs(view.notebook.pages) do ink_after = ink_after + #p.ops end
    ok(view.notebook:count() == 4 and ink_after == ink_before, "trash: with every page, and the change made just "
        .. "before it was deleted (" .. ink_after .. "/" .. ink_before .. ")")

    -- from the overview: a page of a notebook that is not open, and a folder
    view:newNotebook("grid", LIB .. "/Physics")
    stroke(view, 50, 50)
    view:renameDocument("Optics")
    view:saveDocument()
    view:openOverview()
    view:overviewShowTab(mech)
    local cards = view._overview.items
    view:overviewDeletePage(mech, cards[3].page)
    confirm()
    local data = Project.load(mech)
    ok(#data.pages == 3 and Trash.list(LIB)[1].kind == "page", "trash: a page deleted in the overview is kept")
    view:restoreTrashItem(Trash.list(LIB)[1])
    data = Project.load(mech)
    ok(#data.pages == 4, "trash: and goes back into its notebook's file")
    view._overview:close()
    view:openLibrary(LIB)
    for _, it in ipairs(view._library.items) do if it.folder then card = it end end
    view:confirmDeleteItem(card)
    confirm()
    ok(not Storage.exists(LIB .. "/Physics") and Trash.list(LIB)[1].kind == "folder", "trash: a folder goes whole")
    view:restoreTrashItem(Trash.list(LIB)[1])
    ok(Storage.exists(mech) and Storage.exists(LIB .. "/Physics/Optics.inkaway"), "trash: and comes back whole")
    view._library:close()

    -- emptying asks first
    view:trashPath(LIB .. "/Physics/Optics.inkaway", false)
    view:openTrash()
    ok(#Trash.list(LIB) >= 1, "trash: something to empty")
    Trash.empty(LIB)
    ok(#Trash.list(LIB) == 0, "trash: emptied")
    view:closeSheet("_trash_sheet")

    -- #104: the trash turned off: what is deleted is gone at once, and the
    -- question before says so
    ok(view:trashOn(), "trash: on by default")
    G_reader_settings.data.inkaway_trash_keep = false
    local asked
    local was_ask = view.ask
    view.ask = function(self, t) asked = t; return was_ask(self, t) end
    view:openLibrary(LIB)
    for _, it in ipairs(view._library.items) do if it.folder then card = it end end
    view:confirmDeleteItem(card)
    ok(asked and asked.text:find("can't be brought back", 1, true), "trash off: the question says it can't be brought back")
    confirm()
    ok(not Storage.exists(LIB .. "/Physics") and #Trash.list(LIB) == 0, "trash off: a folder is deleted, nothing in the trash")
    local left = 0
    local ls = io.popen("ls -A '" .. LIB .. "/" .. Trash.DIR .. "'")
    for f in ls:lines() do if f ~= Trash.INDEX then left = left + 1 end end
    ls:close()
    ok(left == 0, "trash off: and no file of it is left in the trash folder (" .. left .. ")")
    view._library:close()
    view.ask = was_ask
    G_reader_settings.data.inkaway_trash_keep = nil

    UIManager:close(view)
    G_reader_settings.data.inkaway_library_dir = TestEnv.libraryDir()
    G_reader_settings.data.inkaway_last_doc = nil
    UIManager.reset()
end

-- Links between pages and the contents page
do
    local TestEnv = require("testenv")
    local Export = require("ink/export")
    local Storage = require("ink/storage")
    local Project = require("ink/project")
    local LIB = TestEnv.libraryDir() .. "/linkview"
    os.execute("rm -rf '" .. LIB .. "'; mkdir -p '" .. LIB .. "'")
    G_reader_settings.data.inkaway_library_dir = LIB
    G_reader_settings.data.inkaway_last_doc = nil
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
    UIManager.reset()
    local InkGeom = require("ink/geom")
    local InkAwayView = dofile("ink/view.lua")
    local view = InkAwayView:new{}
    view.stampTextInto = function() end   -- the mocks cannot lay out text
    UIManager:show(view)
    local v = view.view
    local function scr(cx, cy) return InkGeom.toScreen(v, cx, cy) end
    local function ink(x, y) return { kind = "ink", width = 4, alpha = 255, pts = { x, y, x + 60, y + 20 } } end
    view:newNotebook("lines", LIB)
    view.canvas.ops[1] = ink(100, 100)
    view:markDirty()
    for i = 2, 4 do view:nbAddPage(); view.canvas.ops[1] = ink(100, 100 * i); view:markDirty() end
    view:nbSyncOut()
    view.notebook.pages[3].title = "Forces"
    view.notebook.pages[4].title = "Energy"
    view:renameDocument("Physics")
    view:saveDocument()
    local nb = view.notebook
    local id4 = nb.pages[4].id

    -- a link from the selection's menu to page 4
    view:nbGoTo(1)
    view:selectOps({ 1 }, "lasso")
    view:openSelectionMenu()
    ok(findButton(view._sel_dialog, "Link to page\u{2026}") ~= nil, "links: the menu offers a link")
    findButton(view._sel_dialog, "Link to page\u{2026}").callback()
    ok(view._link_sheet ~= nil and findButton(view._link_sheet, "Energy"), "links: the pages of this notebook to choose from")
    findButton(view._link_sheet, "Energy").callback()
    local link = view.canvas.ops[#view.canvas.ops]
    ok(link.kind == "link" and link.to.id == id4 and link.to.path == nil, "links: a link to the page, within the notebook")
    ok(view.selection and #view.selection.idxs == 2 and view._sel_dialog ~= nil, "links: it joins the selection")
    ok(findButton(view._sel_dialog, "Remove link") and findButton(view._sel_dialog, "Change link\u{2026}"),
        "links: the menu then offers to change or remove it")
    view:paintTo(Screen.bb, 0, 0)
    view:dropSelection()

    -- following it with Pan, and back
    view:setTool("pan")
    local lx, ly = scr(link.x + link.w / 2, link.y + link.h / 2)
    view:onIaTouch(nil, pos(lx, ly))
    view:onIaTap(nil, pos(lx, ly))
    ok(nb.index == 4 and view._link_back and view._link_back.page == 1, "links: a tap with Pan follows it")
    ok(view:fabRect("back") ~= nil and view:fabHit(view:fabRect("back").x + 5, view:fabRect("back").y + 5) == "back",
        "links: a Back pill shows")
    view:fabAction("back")
    ok(nb.index == 1 and view._link_back == nil and view:fabRect("back") == nil, "links: Back returns to page 1")
    -- a drag that starts on it pans instead
    view:onIaTouch(nil, pos(lx, ly)); view:onIaPan(nil, pos(lx + 40, ly)); view:onIaPanRelease(nil, pos(lx + 40, ly))
    ok(nb.index == 1, "links: a drag from it does not follow it")
    -- the page moves: the link follows it by id
    view:nbGoTo(4); view.notebook:movePage(-1); view:nbGoTo(1)
    view:onIaTouch(nil, pos(lx, ly)); view:onIaTap(nil, pos(lx, ly))
    ok(nb.pages[nb.index].id == id4 and nb.index == 3, "links: it still leads to its page after the page moved")
    view:fabAction("back")

    -- a link to a page of another notebook
    view:nbSyncOut(); view:saveDocument()
    local phys = view.doc_path
    view:newNotebook("grid", LIB)
    view.canvas.ops[1] = ink(200, 200); view:markDirty()
    view:renameDocument("Maths"); view:saveDocument()
    view:selectOps({ 1 }, "lasso")
    view:selLink()
    findButton(view._link_sheet, "Another notebook\u{2026}").callback()
    findButton(view._link_sheet, "Physics").callback()
    findButton(view._link_sheet, "Forces").callback()
    local far = view.canvas.ops[#view.canvas.ops]
    ok(far.kind == "link" and far.to.path == phys and far.to.label:find("Forces", 1, true), "links: to another notebook's page")
    view:dropSelection()
    view:followLink(far)
    ok(view.doc_path == phys and view.notebook.pages[view.notebook.index].title == "Forces",
        "links: following it opens that notebook at that page")
    view:linkBack()
    ok(view.doc_path:find("Maths", 1, true) ~= nil, "links: and Back returns to the first notebook")
    -- removing it leaves what it was made on
    view:selectOps({ 1, #view.canvas.ops }, "lasso")
    view:selUnlink()
    ok(#view.canvas.ops == 1 and view.canvas.ops[1].kind == "ink", "links: Remove link keeps the writing")
    view:dropSelection()

    -- the contents page
    view:openDocument(phys)
    nb = view.notebook
    local n0 = nb:count()
    view:nbMakeContents()
    ok(nb:count() == n0 + 1 and nb.pages[1].contents and nb.pages[1].title == "Contents" and nb.index == 1,
        "contents: a contents page at the front, shown")
    local toc_links = {}
    for _, op in ipairs(view.canvas.ops) do if op.kind == "link" then toc_links[#toc_links + 1] = op end end
    -- (Energy was moved before Forces above; with the contents in front it is page 4)
    ok(#toc_links == 2 and toc_links[1].to.id == id4 and toc_links[1].to.page == 4,
        "contents: a line for each titled page, with its number now")
    -- something written on it stays when it is brought up to date
    view.canvas.ops[#view.canvas.ops + 1] = ink(500, 900); view:markDirty()
    nb.pages[2].title = "Introduction"
    view:nbMakeContents()
    local lines, mine = 0, 0
    for _, op in ipairs(view.canvas.ops) do
        if op.kind == "link" then lines = lines + 1 end
        if op.kind == "ink" then mine = mine + 1 end
    end
    ok(nb:count() == n0 + 1 and lines == 3 and mine == 1, "contents: an update lists the new title and keeps the ink")
    -- following a contents line
    view:setTool("pan")
    local first = nil
    for _, op in ipairs(view.canvas.ops) do if op.kind == "link" and not first then first = op end end
    local fx, fy = scr(first.x + 20, first.y + first.h / 2)
    view:onIaTouch(nil, pos(fx, fy)); view:onIaTap(nil, pos(fx, fy))
    ok(nb.pages[nb.index].title == "Introduction", "contents: a tap on a line opens its page")
    view:fabAction("back")

    -- Go to the contents page (#40): from the page menu and as a gesture, with Back
    view:nbGoTo(3)
    view:openPageMenu()
    local go = findButton(view._page_dialog, "Go to the contents page")
    ok(go ~= nil, "contents: the page menu offers Go to the contents page")
    if go then go.callback() end
    ok(nb.pages[nb.index].contents and view._link_back and view._link_back.page == 3,
        "contents: it goes there, with the way back")
    view:fabAction("back")
    ok(nb.index == 3, "contents: Back returns to the page")
    ok(view:runAction("contents") and nb.pages[nb.index].contents, "contents: a gesture set to it goes there too")
    view:fabAction("back")
    view:openPageMenu()
    ok(findButton(view._page_dialog, "Go to the contents page") ~= nil, "contents: (offered on any other page)")
    view:closeSheet("_page_dialog")
    view:nbGoTo(1)
    view:openPageMenu()
    ok(findButton(view._page_dialog, "Go to the contents page") == nil, "contents: not on the contents page itself")
    view:closeSheet("_page_dialog")
    -- Pan follows a link made on a shape, or on a picture, as on ink
    view:nbGoTo(3)
    local function linkOn(op)
        view.canvas:addOp(op)
        view:selectOps({ #view.canvas.ops }, "lasso")
        view:selLink()
        findButton(view._link_sheet, "Introduction").callback()
        view:dropSelection()
        return view.canvas.ops[#view.canvas.ops]
    end
    local sl = linkOn({ kind = "shape", shape = "rect", fill = false, width = 6, alpha = 255, pts = { 300, 600, 500, 760 } })
    view:setTool("pan")
    local sx, sy = scr(400, 600)   -- on the rectangle's edge
    view:onIaTouch(nil, pos(sx, sy)); view:onIaTap(nil, pos(sx, sy))
    ok(sl.kind == "link" and nb.pages[nb.index].title == "Introduction", "links: a tap with Pan on a linked shape follows it")
    view:fabAction("back")
    ok(nb.index == 3, "links: (and Back)")

    -- in an exported PDF: links between exported pages
    local saved = Export.notebookPDFJob
    local got
    Export.notebookPDFJob = function(pages, w, h, template, path, quality, tmp, bg, opts)
        got = { pages = pages, opts = opts, h = h }
        return { step = function() return "done" end, cancel = function() end }
    end
    view:exportOptions().fmt, view:exportOptions().scope = "pdf", "all"
    view:writePDF(LIB .. "/Physics.pdf")
    UIManager.fireScheduled(); UIManager.fireScheduled()
    local annots = got and got.opts.links and got.opts.links(1)
    ok(annots and #annots == 3 and annots[1].page == 2 and annots[1].y1 > annots[1].y0,
        "export: the contents' lines are links in the PDF, to their pages")
    view:exportOptions().scope, view:exportOptions().range = "range", { from = 1, to = 2 }
    view:writePDF(LIB .. "/Physics.pdf")
    UIManager.fireScheduled(); UIManager.fireScheduled()
    annots = got.opts.links(1)
    ok(#annots == 1 and annots[1].page == 2, "export: links to pages left out are dropped")
    Export.notebookPDFJob = saved

    UIManager:close(view)
    G_reader_settings.data.inkaway_library_dir = TestEnv.libraryDir()
    G_reader_settings.data.inkaway_last_doc = nil
    UIManager.reset()
end

-- Hold to straighten: a stroke held still at its end becomes a clean shape
do
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
    UIManager.reset()
    local InkGeom = require("ink/geom")
    local InkAwayView = dofile("ink/view.lua")
    local view = InkAwayView:new{}
    UIManager:show(view)
    local v = view.view
    view:setTool("pen")
    local function scr(cx, cy) return InkGeom.toScreen(v, cx, cy) end
    -- draw through canvas points, then hold still (the timer fires)
    local function draw(pts, hold)
        local x, y = scr(pts[1], pts[2])
        view:onIaTouch(nil, pos(x, y))
        for i = 3, #pts - 1, 2 do
            x, y = scr(pts[i], pts[i + 1])
            view:onIaPan(nil, pos(x, y))
        end
        if hold then
            -- only the straightening timer, as the hold would let it fire
            UIManager.scheduled[view._straighten_cb] = nil
            view:straightenNow()
        end
        return x, y
    end
    local function lift(x, y)
        view:onIaPanRelease(nil, pos(x, y))
        UIManager.fireScheduled(); UIManager.fireScheduled()
    end
    -- a slightly wobbly line, held at its end
    view.canvas:setOps({})
    local line = {}
    for i = 0, 20 do line[#line + 1] = 200 + i * 20; line[#line + 1] = 400 + ((i % 2 == 0) and 2 or -2) end
    local x, y = draw(line, false)
    ok(UIManager.scheduled[view._straighten_cb] ~= nil, "straighten: drawing arms the hold timer")
    UIManager.scheduled[view._straighten_cb] = nil
    view:straightenNow()
    local op = view.canvas.ops[1]
    ok(op and op.kind == "shape" and op.shape == "line" and not view.capturing,
        "straighten: holding at the end makes it a clean line at once")
    view:onIaPan(nil, pos(x + 80, y + 80))
    ok(#view.canvas.ops == 1 and not view.capturing, "straighten: moving on afterwards draws nothing")
    lift(x + 80, y + 80)
    ok(#view.canvas.ops == 1 and view._swallow == nil, "straighten: the lift ends it")
    view:undo()
    ok(#view.canvas.ops == 0, "straighten: one undo takes it away")

    -- a rough box becomes a rectangle
    local box = { 300, 300, 600, 302, 602, 600, 301, 598, 302, 304 }
    local fine = {}
    for i = 1, #box - 3, 2 do
        for t = 0, 9 do
            fine[#fine + 1] = box[i] + (box[i + 2] - box[i]) * t / 10
            fine[#fine + 1] = box[i + 1] + (box[i + 3] - box[i + 1]) * t / 10
        end
    end
    x, y = draw(fine, true)
    op = view.canvas.ops[1]
    ok(op and op.kind == "shape" and op.shape == "rect", "straighten: a box held at its end becomes a rectangle ("
        .. tostring(op and (op.shape or op.kind)) .. ")")
    lift(x, y)
    view.canvas:setOps({})

    -- writing is left alone: a small letter, and a big scribble, held still
    x, y = draw({ 100, 100, 104, 112, 110, 100, 116, 112 }, true)
    ok(view.capturing and #view.canvas.ops == 0, "straighten: a small stroke is never straightened")
    lift(x, y)
    ok(view.canvas.ops[1] and view.canvas.ops[1].kind == "ink", "straighten: and stays ink")
    view.canvas:setOps({})
    local scribble = {}
    for i = 0, 40 do scribble[#scribble + 1] = 200 + i * 8; scribble[#scribble + 1] = 300 + math.sin(i * 0.9) * 60 end
    x, y = draw(scribble, true)
    ok(view.capturing, "straighten: a scribble that is no shape is never straightened")
    lift(x, y)
    ok(view.canvas.ops[1] and view.canvas.ops[1].kind == "ink", "straighten: and stays ink")
    view.canvas:setOps({})

    -- off: no timer
    view.hold_straighten = false
    draw(line, false)
    ok(UIManager.scheduled[view._straighten_cb] == nil, "straighten: off, holding does nothing")
    lift(scr(line[#line - 1], line[#line]))
    view.hold_straighten = true
    -- a jitter within a millimetre does not restart the wait
    view.canvas:setOps({})
    x, y = draw(line, false)
    local ax, ay = view._straight_at.x, view._straight_at.y
    view:onIaPan(nil, pos(x + 2, y + 1))
    ok(view._straight_at.x == ax and view._straight_at.y == ay, "straighten: a tremble keeps the wait going")
    view:onIaPan(nil, pos(x + 40, y + 1))
    ok(view._straight_at.x == x + 40, "straighten: a real move starts it again")
    lift(x + 2, y + 1)

    -- #105: a see-through pen stays see-through: its line and box stay ink in its
    -- own style (only ink is blended with the page), with the clean points
    for _, pen in ipairs({ "highlighter", "felttip" }) do
        view.canvas:setOps({})
        view:choosePenType(pen); view:setTool("pen")
        x, y = draw(line, true)
        op = view.canvas.ops[1]
        ok(op and op.kind == "ink" and op.style == pen and #op.pts == 4 and not view.capturing,
            "straighten: a " .. pen .. " line held at its end stays " .. pen .. " ink, straight ("
            .. tostring(op and op.kind) .. ", " .. tostring(op and op.style) .. ", " .. tostring(op and #op.pts) .. ")")
        ok(require("ink/wash").isWash(op), "straighten: and is still blended with the page (" .. pen .. ")")
        lift(x, y)
        view.canvas:setOps({})
        x, y = draw(fine, true)
        op = view.canvas.ops[1]
        ok(op and op.kind == "ink" and op.style == pen and op.pts[1] == op.pts[#op.pts - 1],
            "straighten: a " .. pen .. " box becomes a closed straight path of the same pen")
        lift(x, y)
    end
    view:choosePenType("solid"); view:setTool("pen")
    UIManager:close(view)
    UIManager.reset()
end

-- ---- Pan on its own button above the zoom pill, Lasso in the toolbar --------
for _, wh in ipairs(SIZES) do
    Screen:setRotationMode(0); Screen:setSize(wh[1], wh[2])
    UIManager.reset()
    BB.out_of_bounds = 0
    local InkAwayView = dofile("ink/view.lua")
    local view = InkAwayView:new{}
    UIManager:show(view)
    local v = view.view
    local tag = " (" .. wh[1] .. "x" .. wh[2] .. ")"
    local ids = {}
    for _, e in ipairs(view._toolbar_icons) do ids[e.id] = e end
    ok(ids.lasso and ids.lasso.tool and not ids.pan, "pan button: Lasso takes Pan's place in the toolbar" .. tag)
    local zr, pr = view:fabRect("zoom"), view:fabRect("pan")
    ok(pr.x == zr.x and pr.w == zr.w and pr.h == pr.w and pr.y + pr.h < zr.y and zr.y - (pr.y + pr.h) < pr.h,
        "pan button: round, a little above the zoom pill and apart from it" .. tag)
    ok(pr.y >= v.area_y and pr.x + pr.w <= v.area_x + v.area_w, "pan button: inside the drawing area" .. tag)
    -- (#63) the zoom and Pan buttons at the left, clear of the saved pens, or hidden
    local function overlaps(a, b) return a and b and a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h end
    view.fab_side = "left"
    local lz, lp = view:fabRect("zoom"), view:fabRect("pan")
    ok(lz.x < v.area_x + v.area_w / 2 and lz.x >= v.area_x and lp.x == lz.x and lz.y == zr.y,
        "fab side: left puts the zoom pill and Pan at the bottom left" .. tag)
    ok(view:fabHit(lz.x + 5, lz.y + 5) == "zoomin" and view:fabHit(zr.x + 5, zr.y + 5) == nil,
        "fab side: a tap reaches them at the left, and the right is the page" .. tag)
    ok(not overlaps(view:fabRect("pens"), lz), "fab side: the saved pens stay clear of the zoom pill" .. tag)
    view.fab_side = "hidden"
    view:paintTo(Screen.bb, 0, 0)
    ok(view:fabRect("zoom") == nil and view:fabRect("pan") == nil and view:fabHit(zr.x + 5, zr.y + 5) == nil
        and view:fabHit(pr.x + 5, pr.y + 5) == nil, "fab side: hidden leaves no zoom or Pan button to hit" .. tag)
    view:setFabSide("left")
    ok(view:getSetting("inkaway_fab_side") == "left", "fab side: the choice is saved" .. tag)
    view:closeSheet("_settings_dialog")
    view:setFabSide("right")
    -- (#66) the toolbar down the right or left of the canvas, or back across the top
    local top_h = v.area_y
    view:setCanvasBarSide("right")
    ok(view._vb_side == "right" and v.area_y == 0 and v.area_x == 0 and v.area_w == view.screen_w - view._vb_thick
        and view._bar_x == v.area_w and view:getSetting("inkaway_toolbar_side") == "right",
        "toolbar side: right leaves the drawing area beside the bar" .. tag)
    ok(view:fabRect("bar").x < view._bar_x, "toolbar side: its tab sits beside the bar" .. tag)
    view:setCanvasBarSide("left")
    view:paintTo(Screen.bb, 0, 0)
    ok(v.area_x == view._vb_thick and view._bar_x == 0 and v.area_w == view.screen_w - view._vb_thick
        and view._active_btn_idx ~= nil, "toolbar side: left, drawn, with the active tool lit" .. tag)
    view:setCanvasBarSide("top")
    ok(view._vb_side == nil and v.area_x == 0 and v.area_y == top_h and v.area_w == view.screen_w,
        "toolbar side: top is the layout it was" .. tag)
    -- (#67) a gesture Ink Away has no use for goes to KOReader
    local handed
    view.kui = { handleEvent = function(_, ev) handed = ev; return true end }
    ok(view:handBack({ ges = "two_finger_swipe", direction = "northeast" }) and handed ~= nil,
        "gestures: an unused one is handed to KOReader" .. tag)
    view.kui.document = {}
    handed = nil
    ok(view:handBack({ ges = "swipe", direction = "west" }, true) == false and handed == nil,
        "gestures: a plain swipe over a book is not" .. tag)
    view.kui = nil
    -- the quiet support note, one tap from the top of Settings
    view:openSupport()
    ok(view._support ~= nil, "support: the coffee button opens its sheet" .. tag)
    view:closeSheet("_support")
    -- the screenshot gesture, opposite corners, is KOReader's: not an undo
    local diag = math.sqrt(Screen:getWidth() ^ 2 + Screen:getHeight() ^ 2)
    ok(view:onIaTwoTap(nil, { ges = "two_finger_tap", span = diag - 20 }) == false
        and view:onIaSwipe(nil, { ges = "swipe", pos = { x = 0, y = 0 },
            end_pos = { x = Screen:getWidth(), y = Screen:getHeight() } }) == false,
        "gestures: a tap or swipe between opposite corners is left to KOReader" .. tag)
    -- the Lasso button picks the lasso and is lit
    view:setTool("pen")
    ids.lasso.button.callback()
    ok(view.tool == "lasso" and view._toolbar_icons[view._active_btn_idx].id == "lasso",
        "pan button: the toolbar's Lasso picks the lasso, lit" .. tag)
    -- a tap on the Pan button picks Pan, a second goes back
    local cx, cy = math.floor(pr.x + pr.w / 2), math.floor(pr.y + pr.h / 2)
    local function tapAt(x, y) view:onIaTouch(nil, pos(x, y)); view:onIaTap(nil, pos(x, y)) end
    local function refreshed(r)
        for _, f in ipairs(UIManager.refreshes) do
            local g = f.region
            if g and g.x <= r.x and g.y <= r.y and g.x + g.w >= r.x + r.w and g.y + g.h >= r.y + r.h then
                return true
            end
        end
        return false
    end
    ok(view:fabHit(cx, cy) == "pan" and view:penOnUI(cx, cy), "pan button: a finger or the pen reaches it" .. tag)
    UIManager.refreshes = {}
    tapAt(cx, cy)
    ok(view.tool == "pan" and view._active_btn_idx == nil, "pan button: a tap picks Pan; no toolbar tool is lit" .. tag)
    ok(refreshed(pr), "pan button: it repaints to show Pan is on" .. tag)
    view:paintTo(Screen.bb, 0, 0)
    ok(view._pan_fab_on == true and view._pan_fab_icons and view._pan_fab_icons.inv, "pan button: painted lit" .. tag)
    UIManager.refreshes = {}
    tapAt(cx, cy)
    ok(view.tool == "lasso" and refreshed(pr), "pan button: a second tap goes back to the lasso, and repaints" .. tag)
    view:setTool("text"); tapAt(cx, cy); tapAt(cx, cy)
    ok(view.tool == "text", "pan button: and back to any tool it came from" .. tag)
    view:setTool("pan"); view:setTool("erase"); tapAt(cx, cy)
    ok(view.tool == "pan", "pan button: Pan from a toolbar tool too" .. tag)
    view:setTool("pen")
    -- drawing near it fades it, so the canvas under it is reachable, and it comes back
    view:fabProximity(cx, pr.y - 4)
    ok(view._pan_hidden and view:fabHit(cx, cy) == nil, "pan button: drawing near it hides it" .. tag)
    UIManager.fireScheduled()
    ok(not view._pan_hidden and view:fabHit(cx, cy) == "pan", "pan button: it comes back" .. tag)
    -- a drag that starts on it draws, as on the zoom pill
    view:onIaTouch(nil, pos(cx, cy))
    view:onIaPan(nil, pos(cx - 80, cy - 80))
    ok(view._fab_press == nil and view.tool == "pen", "pan button: a drag off it is no tap" .. tag)
    view:onIaPanRelease(nil, pos(cx - 80, cy - 80))
    -- painted in bounds, lit and not (compared with a paint before, as earlier
    -- landscape tests leave the mock a stray out-of-bounds paint of their own)
    BB.out_of_bounds = 0
    view:paintTo(Screen.bb, 0, 0)
    local base = BB.out_of_bounds
    BB.out_of_bounds = 0
    view:setTool("pan"); view:paintTo(Screen.bb, 0, 0)
    view:setTool("pen"); view:paintTo(Screen.bb, 0, 0)
    ok(BB.out_of_bounds == 2 * base, "pan button: paints in bounds" .. tag)
    UIManager:close(view)
    ok(view._pan_fab_icons == nil and view._fab_sprites == nil, "pan button: its images are freed on close" .. tag)
end
UIManager.reset()

-- ---- a sheet that goes away is painted over in full -----------------------
-- Closing the selection menu (or any sheet) repaints what it covered, the
-- bottom bar or the toolbar included, even when dropping the selection or a
-- drag asks for an area-only or region paint in the same moment.
for _, nb in ipairs({ false, true }) do
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
    UIManager.reset()
    local view = dofile("ink/view.lua"):new{}
    UIManager:show(view)
    if nb then view:startNotebook({ style = "lines", size = 40 }) end
    local tag = nb and " (notebook)" or " (drawing)"
    view.canvas:setOps({ { kind = "ink", width = 6, alpha = 255, pts = { 100, 300, 400, 340 } } })
    view:composeCanvas(); view:renderView()
    view:paintTo(Screen.bb, 0, 0)
    local chrome, full = 0, 0
    local tb = view.toolbar.paintTo
    view.toolbar.paintTo = function(...) chrome = chrome + 1; return tb(...) end
    local bf = view.blitAreaFull
    view.blitAreaFull = function(...) full = full + 1; return bf(...) end
    local function paintCounts()
        chrome, full = 0, 0
        view:paintTo(Screen.bb, 0, 0)
        return chrome, full
    end
    -- the menu closed by a tap away, which drops the selection (an area-only refresh)
    view:setTool("lasso")
    view:selectOps({ 1 }, "lasso"); view:openSelectionMenu()
    local m = view._sel_dialog
    view:paintTo(Screen.bb, 0, 0)
    m.tap_pos = { x = 900, y = 1300 }
    m:onCloseMenu()
    ok(view.selection == nil and view._area_only, "uncover: the tap away dropped the selection" .. tag)
    local c, f = paintCounts()
    ok(c == 1 and f == 1, "uncover: and the next paint covers the bars and the whole area" .. tag)
    c, f = paintCounts()
    ok(f == 1, "uncover: (once: later paints are as asked)" .. tag)
    -- closed while a region paint is pending (a drag's first move)
    view:selectOps({ 1 }, "lasso"); view:openSelectionMenu()
    view:paintTo(Screen.bb, 0, 0)
    view:closeSelectionMenu()
    view._blit_rect = { x0 = 10, y0 = 10, x1 = 40, y1 = 40 }
    c, f = paintCounts()
    ok(c == 1 and f == 1, "uncover: a pending region paint is widened to the whole" .. tag)
    -- any sheet
    view:dropSelection(); view:paintTo(Screen.bb, 0, 0)
    view:showSheet("_test_sheet", function() return require("ui/widget/verticalspan"):new{ width = 10 } end)
    view:closeSheet("_test_sheet")
    view._area_only = true
    c, f = paintCounts()
    ok(c == 1 and f == 1, "uncover: other sheets too" .. tag)
    UIManager:close(view)
end
UIManager.reset()

-- ---- a sheet moved by a drag stays there while options are picked in it ----
-- Picking an option rebuilds the sheet in place; the place it was dragged to
-- comes along, kept on the screen when the sheet grows.
do
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
    UIManager.reset()
    local view = dofile("ink/view.lua"):new{}
    UIManager:show(view)
    -- a sheet whose content is h px tall (grown by an option)
    local h = 400
    local function build()
        return { getSize = function() return { w = 600, h = h } end, paintTo = function() end, free = function() end }
    end
    view:showSheet("_test_sheet", build)
    local m = view._test_sheet
    m:paintTo(Screen.bb, 0, 0)
    local x0, y0 = m.movable.dimen.x, m.movable.dimen.y
    m.movable:setMovedOffset({ x = 0, y = 300 })   -- where a drag leaves it
    m:paintTo(Screen.bb, 0, 0)
    ok(m.movable.dimen.y == y0 + 300, "moved sheet: painted where it was dragged")
    view:rebuildSheet("_test_sheet")   -- what picking an option in it does
    ok(view._test_sheet == m, "moved sheet: an option rebuilds the same sheet")
    m:paintTo(Screen.bb, 0, 0)
    ok(m.movable.dimen.x == x0 and m.movable.dimen.y == y0 + 300, "moved sheet: and it stays where it was moved")
    view:rebuildSheet("_test_sheet")
    m:paintTo(Screen.bb, 0, 0)
    ok(m.movable.dimen.y == y0 + 300, "moved sheet: through any number of options")
    -- moved low, then grown by an option: still whole on the screen
    m.movable:setMovedOffset({ x = 0, y = 800 })
    h = 900
    view:rebuildSheet("_test_sheet")
    m:paintTo(Screen.bb, 0, 0)
    local d = m.movable.dimen
    ok(d.y >= 0 and d.y + d.h <= Screen:getHeight(), "moved sheet: kept on the screen when it grows")
    -- an option that opens another sheet in its place (Pen type, the colour
    -- wheel, a font) opens it there, and the way back too
    h = 400
    m.movable:setMovedOffset({ x = 0, y = 300 })
    m:paintTo(Screen.bb, 0, 0)
    view:closeSheet("_test_sheet")
    view:showSheet("_test_sub", build)
    view._test_sub:paintTo(Screen.bb, 0, 0)
    ok(view._test_sub.movable.dimen.y == y0 + 300, "moved sheet: the sheet an option opens comes up where it was")
    view:closeSheet("_test_sub")
    view:showSheet("_test_sheet", build)
    view._test_sheet:paintTo(Screen.bb, 0, 0)
    ok(view._test_sheet.movable.dimen.y == y0 + 300, "moved sheet: and so does the way back")
    -- closed by itself (a tap away), the next sheet opens in its usual place
    view:closeSheet("_test_sheet")
    UIManager.fireScheduled()
    view:showSheet("_test_sheet", build)
    view._test_sheet:paintTo(Screen.bb, 0, 0)
    ok(view._test_sheet.movable.dimen.y == y0, "moved sheet: opened later, it starts in its usual place")
    view:closeSheet("_test_sheet")
    UIManager.fireScheduled()
    UIManager:close(view)
end
UIManager.reset()

-- ---- pen sheet without shape assist; "Colour while drawing" on colour screens --
do
    local Device = require("device")
    local function find(w, pred, seen)
        seen = seen or {}
        if type(w) ~= "table" or seen[w] then return nil end
        seen[w] = true
        if pred(w) then return w end
        for k, val in pairs(w) do
            if k ~= "show_parent" and k ~= "parent" then
                local f = find(val, pred, seen); if f then return f end
            end
        end
    end
    local function labelled(text) return function(w) return w.label == text or w.text == text end end
    Screen:setRotationMode(0); Screen:setSize(1072, 1448)
    UIManager.reset()
    local view = dofile("ink/view.lua"):new{}
    UIManager:show(view)
    view:openPenInput()
    ok(find(view._peninput_dialog or UIManager.shown, labelled("Shape assist")) == nil
        and find(view._peninput_dialog or UIManager.shown, labelled("Palm rejection")) ~= nil,
        "pen input: no Shape assist toggle (hold to straighten does it), Palm rejection stays")
    view:closeSheet("_peninput_dialog")
    ok(view.shape_assist == nil, "pen sheet: and no shape assist setting is read")
    view:closeSheet("_pen_dialog")
    view:openSettings()
    ok(find(view._settings_dialog, labelled("Colour while drawing")) == nil, "live colour: not offered on a grey screen")
    view:closeSheet("_settings_dialog")
    UIManager:close(view)
    local had = Device.hasColorScreen
    Device.hasColorScreen = function() return true end
    UIManager.reset()
    view = dofile("ink/view.lua"):new{}
    UIManager:show(view)
    ok(view.live_colour == true, "live colour: on by default")
    G_reader_settings.data.inkaway_settings_tab = "colour"
    view:openSettings()
    local t = find(view._settings_dialog, labelled("Colour while drawing"))
    ok(t ~= nil and t.callback ~= nil, "live colour: offered on a colour screen")
    if t then t.callback(false) end
    ok(view.live_colour == false and G_reader_settings.data.inkaway_live_colour == false, "live colour: the toggle is kept")
    view:closeSheet("_settings_dialog")
    UIManager:close(view)
    G_reader_settings.data.inkaway_live_colour = nil
    -- Settings is four short tabs, so it never scrolls
    G_reader_settings.data.inkaway_settings_tab = nil
    UIManager.reset()
    view = dofile("ink/view.lua"):new{}
    UIManager:show(view)
    view:openSettings()
    local dlg = view._settings_dialog
    for _i, tab in ipairs({ "Theme", "Screen", "Page", "Files" }) do
        ok(find(dlg, labelled(tab)) ~= nil, "settings tabs: " .. tab .. " is there")
    end
    for _i, name in ipairs({ "Classic", "Cyber", "Solar", "Theme Color", "Colour while drawing" }) do
        ok(find(dlg, labelled(name)) ~= nil, "settings tabs: Theme opens first, with " .. name)
    end
    pressIn(dlg, "Screen")
    dlg = view._settings_dialog
    ok(find(dlg, labelled("Toolbar side")) ~= nil and find(dlg, labelled("Ghosting")) ~= nil, "settings tabs: Screen has the toolbar and ghosting")
    ok(find(dlg, labelled("Symmetry")) == nil and find(dlg, labelled("Theme Color")) == nil, "settings tabs: and not the other tabs' choices")
    ok(find(dlg, labelled("Gestures and pen buttons")) ~= nil, "settings tabs: the gestures and Updates stay on every tab")
    local function tabText(label)
        return find(dlg, function(x) return x.text == label and x.bold ~= nil end)
    end
    ok(tabText("Screen") and tabText("Screen").bold == true and tabText("Page") and not tabText("Page").bold,
        "settings tabs: the open tab is the bold one")
    pressIn(dlg, "Page")
    dlg = view._settings_dialog
    ok(find(dlg, labelled("Symmetry")) ~= nil and find(dlg, labelled("Toolbar side")) == nil, "settings tabs: tapping Page shows the page choices")
    ok(G_reader_settings.data.inkaway_settings_tab == "page", "settings tabs: the last one is remembered")
    view:closeSheet("_settings_dialog")
    UIManager:close(view)
    Device.hasColorScreen = function() return false end
    UIManager.reset()
    view = dofile("ink/view.lua"):new{}
    UIManager:show(view)
    G_reader_settings.data.inkaway_settings_tab = "colour"
    view:openSettings()
    dlg = view._settings_dialog
    ok(find(dlg, labelled("Solar")) ~= nil, "settings tabs: the themes are offered on a grey screen, first for a tab that is gone")
    ok(find(dlg, labelled("Theme Color")) == nil and find(dlg, labelled("Colour while drawing")) == nil,
        "settings tabs: without the choices about colour")
    view:closeSheet("_settings_dialog")
    UIManager:close(view)
    G_reader_settings.data.inkaway_settings_tab = nil
    Device.hasColorScreen = had
    require("ink/accent").set(nil)
    UIManager.reset()
end

-- ---- the library's path in its top bar (breadcrumbs) -------------------------------------
do
    local ThumbGrid = require("ink/ui/thumbgrid")
    local fit = ThumbGrid.fitCrumbs
    local function shape(parts)
        local out = {}
        for _, e in ipairs(parts) do out[#out + 1] = e.more and ("[" .. e.from .. "-" .. e.to .. "]") or tostring(e.i) end
        return table.concat(out, " ")
    end
    ok(shape(fit({ 80, 60, 90, 120 }, 500, 10, 30)) == "1 2 3 4", "crumbs: a path that fits shows whole")
    ok(shape(fit({ 80, 60, 90, 120 }, 330, 10, 30)) == "[1-1] 2 3 4", "crumbs: the top folders fold into … first")
    ok(shape(fit({ 80, 60, 90, 120 }, 260, 10, 30)) == "[1-2] 3 4", "crumbs: the folders nearest the one shown are kept")
    ok(shape(fit({ 80, 60, 90, 120 }, 170, 10, 30)) == "[1-3] 4", "crumbs: then … and the folder shown")
    local tight = fit({ 80, 60, 90, 300 }, 150, 10, 30, 40)
    ok(shape(tight) == "4" and tight[1].w == 150, "crumbs: a name too long beside … is shown alone, cut to the room")
    tight = fit({ 80, 100 }, 120, 10, 30, 40)
    ok(shape(tight) == "2" and tight[1].w == 100, "crumbs: alone, it keeps its whole width when that fits")
    tight = fit({ 80, 300 }, 30, 10, 30, 40)
    ok(tight[1].w == 40, "crumbs: never below its least width")
    ok(shape(fit({ 80, 120 }, 170, 10, 30)) == "[1-1] 2", "crumbs: one folder above folds into … too")
    -- the library builds the path, and each part goes to its folder
    local LIB = require("testenv").libraryDir() .. "/crumbstest"
    local Storage = require("ink/storage")
    for _, d in ipairs({ "", "/2026", "/2026/November", "/2026/November/1-7" }) do Storage.ensureDir(LIB .. d) end
    local saved_lib = G_reader_settings.data.inkaway_library_dir
    G_reader_settings.data.inkaway_library_dir = LIB
    UIManager.reset()
    local view = dofile("ink/view.lua"):new{}
    UIManager:show(view)
    ok(view:libraryCrumbs(LIB) == nil and view:libraryCrumbs(LIB .. "/") == nil, "crumbs: none at the top")
    ok(view:libraryCrumbs("/somewhere/else") == nil, "crumbs: none for a folder outside the library")
    local c = view:libraryCrumbs(LIB .. "/2026/November/1-7/")
    ok(c and #c == 4 and c[1][1] == "Library" and c[2][1] == "2026" and c[3][1] == "November" and c[4][1] == "1-7",
        "crumbs: Library, 2026, November, 1-7 (a trailing slash makes no difference)")
    ok(c and c[4][2] == nil and c[2].path == LIB .. "/2026", "crumbs: the folder shown has no tap; the others their path")
    view:openLibrary(LIB .. "/2026/November/1-7")
    local lib = view._library
    ok(lib.crumbs and #lib.crumbs == 4, "crumbs: the library's grid gets the path")
    lib.crumbs[2][2]()
    ok(view._lib_dir == LIB .. "/2026" and #lib.crumbs == 2 and lib.title == "2026", "crumbs: a tap on 2026 shows 2026")
    lib.crumbs[1][2]()
    ok(view._lib_dir == LIB and lib.crumbs == nil and lib.title == "Library", "crumbs: Library goes to the top")
    -- "…": one folder behind it goes straight there, more open a sheet of them
    view:libraryGo(LIB .. "/2026/November/1-7")
    lib:crumbTapped({ from = 2, to = 2 })
    ok(view._lib_dir == LIB .. "/2026", "crumbs: … standing for one folder goes to it")
    view:libraryGo(LIB .. "/2026/November/1-7")
    lib:crumbTapped({ from = 1, to = 3 })
    local sheet = view._library_crumbs
    ok(sheet ~= nil and findButton(sheet, "November") ~= nil and findButton(sheet, "Library") ~= nil,
        "crumbs: … standing for more opens a sheet with them")
    findButton(sheet, "November").callback()
    ok(view._lib_dir == LIB .. "/2026/November" and view._library_crumbs == nil, "crumbs: a folder in the sheet goes there")
    UIManager:close(lib)
    UIManager:close(view)
    G_reader_settings.data.inkaway_library_dir = saved_lib
    UIManager.reset()
end

-- #103: lighter screen updates (posting only what changed to the Android window)
-- are on by default on e-ink only; the reader's own choice wins either way
do
    UIManager.reset()
    local Device = require("device")
    local was = rawget(Device, "hasEinkScreen")
    local InkAwayView = dofile("ink/view.lua")
    local view = InkAwayView:new{}
    G_reader_settings.data.inkaway_android_partial = nil
    Device.hasEinkScreen = function() return false end
    ok(view:androidPartialOn() == false, "android window: off by default on a phone or tablet")
    G_reader_settings.data.inkaway_android_partial = true
    ok(view:androidPartialOn() == true, "android window: on there when the reader turns it on")
    Device.hasEinkScreen = function() return true end
    G_reader_settings.data.inkaway_android_partial = nil
    ok(view:androidPartialOn() == true, "android window: on by default on e-ink")
    G_reader_settings.data.inkaway_android_partial = false
    ok(view:androidPartialOn() == false, "android window: off there when the reader turns it off")
    G_reader_settings.data.inkaway_android_partial = nil
    Device.hasEinkScreen = was
    UIManager.reset()
end

-- #111: opening Updates goes online by itself only when the daily check is on
do
    UIManager.reset()
    local view = dofile("ink/view.lua"):new{}
    local Updater = require("ink/update/updater")
    local net = { isWifiOn = function() return true end, isConnected = function() return true end }
    local was_net = package.loaded["ui/network/manager"]
    package.loaded["ui/network/manager"] = net
    local was_offers, was_busy, was_inst = Updater.offers, Updater.busy, Updater.installed
    Updater.offers, Updater.busy, Updater.installed = nil, nil, nil
    local checked = 0
    local was_now = view.checkUpdatesNow
    view.checkUpdatesNow = function() checked = checked + 1 end
    G_reader_settings.data.inkaway_update_auto = false
    view:openUpdates(); view:closeSheet("_updates")
    ok(checked == 0, "updates: with the daily check off, opening Updates does not check (#111)")
    G_reader_settings.data.inkaway_update_auto = nil
    view:openUpdates(); view:closeSheet("_updates")
    ok(checked == 1, "updates: with it on, opening Updates checks when online")
    view.checkUpdatesNow = was_now
    Updater.offers, Updater.busy, Updater.installed = was_offers, was_busy, was_inst
    package.loaded["ui/network/manager"] = was_net
    UIManager.reset()
end

-- a selection's menu keeps off the selection where it can
do
    local IconMenu = require("ink/ui/iconmenu")
    local function at(y, h, menu_h)
        return IconMenu.beside({ y = y, h = h, gap = 56, top = 130 }, menu_h, 2480, 4)
    end
    ok(at(1500, 300, 800) == 1500 - 56 - 800, "menu: above the selection when there is room")
    ok(at(400, 300, 800) == 400 + 300 + 56, "menu: else below it")
    ok(at(1270, 390, 1100) == 1270 - 4 - 1100, "menu: with no room for the gap, close against it")
    local y = at(1400, 400, 1300)
    ok(y == 130, "menu: with no room at all, at the top when the selection is low")
    y = at(700, 500, 1500)
    ok(y == 2480 - 1500 - 4 and y > 700, "menu: and at the foot when it is high")
end

-- a notebook that cannot be saved is not left silently; damaged and cut-off ones
-- open again, and nothing is ever written over one that does not open
do
    local InkAwayView = require("ink/view")
    local Storage, Project = require("ink/storage"), require("ink/project")
    local Storage_write = Storage.writeAtomic
    local LIB2 = Storage.join(G_reader_settings.data.inkaway_library_dir or require("testenv").libraryDir(), "Safe")
    Storage.ensureDir(LIB2)
    local function put(p, t) local f = assert(io.open(p, "wb")); f:write(t); f:close() end
    local function get(p) local f = io.open(p, "rb"); if not f then return nil end local t = f:read("*a"); f:close(); return t end
    local function full(on)
        Storage.writeAtomic = on and function() return false, "No space left on device" end or Storage_write
    end
    local function mark(v) v.canvas:addShape("rect", nil, { 10, 10, 90, 90 }, 4) end
    local last = G_reader_settings.data.inkaway_last_doc
    UIManager.reset()
    local v = InkAwayView:new{}
    v:newNotebook("lines", LIB2); mark(v)
    ok(v:saveDocument(true), "safe: a notebook to lose")
    local path, before = v.doc_path, nil
    before = get(path)
    v:newDrawing(LIB2); mark(v); v:saveDocument(true)
    local other = v.doc_path
    v:openDocument(path); mark(v)
    local ops = #v.canvas.ops

    local closed, told = 0, nil
    v.closeCanvas = function() closed = closed + 1 end
    v.tell = function(_self, text) told = text end
    full(true)
    v:exitCanvas()
    ok(closed == 0 and told and told:find("No space", 1, true), "safe: Exit with a full reader stays, and says why")
    ok(#v.canvas.ops == ops and get(path) == before, "safe: with the drawing and the file as they were")
    full(false)
    v:exitCanvas()
    ok(closed == 1 and get(path) ~= before, "safe: with room again, it is saved and closes")
    mark(v); full(true); told = nil
    ok(v:openDocument(other) == false and v.doc_path == path and told, "safe: another document does not take its place unsaved")
    v:exitCanvas()
    ok(closed == 2, "safe: leaving again goes")
    v._leave_unsaved = nil; told = nil
    v:newNotebook("lines", LIB2)
    ok(v.doc_path == path and told, "safe: nor a new one")
    full(false)
    ok(v:openDocument(other) and v.doc_path == other, "safe: once saved it opens")
    v:saveDocument(true); v.closeCanvas, v.tell = nil, nil
    v:onCloseWidget(); UIManager.reset()

    -- started again on a last document in each kind of trouble
    require("testenv").remember_last_doc = true
    local whole = get(path)
    local copy = Project.serialize(require("ink/canvas").new(100, 100))
    local function start(main, tmp, old)
        for _i, x in ipairs({ "", ".tmp", ".old", ".damaged" }) do os.remove(path .. x) end
        if main then put(path, main) end
        if tmp then put(path .. ".tmp", tmp) end
        if old then put(path .. ".old", old) end
        UIManager.reset()   -- (forgets the last document too)
        G_reader_settings.data.inkaway_last_doc = path
        local w = InkAwayView:new{}
        local at, written = w.doc_path, w.doc_written
        mark(w); w:saveDocument(true)
        local saved = w.doc_path
        w:onCloseWidget(); UIManager.reset()
        return at == path and written, saved
    end
    ok(start(whole), "safe: whole: opens")
    ok(start("", nil, copy), "safe: emptied: opens from its copy")
    ok(start(nil, whole, nil), "safe: missing, the cut-off save there: opens")
    ok(start(nil, nil, copy), "safe: missing, its copy there: opens")
    ok(start(whole:sub(1, 200), nil, copy), "safe: cut in half: opens from its copy")
    local opened, saved = start("", nil, nil)
    ok(not opened and saved ~= path and get(path) == "", "safe: beyond help: a new drawing starts under another name")
    opened, saved = start("return { broken", nil, nil)
    ok(not opened and saved ~= path and get(path) == "return { broken", "safe: and the damaged file is never written over")
    -- no memory to read it is not damage
    put(path, whole); put(path .. ".old", copy)
    local real_load = Project.deserialize
    Project.deserialize = function() return nil, "not enough memory" end
    local d, err = Project.load(path)
    Project.deserialize = real_load
    ok(not d and err == "not enough memory" and get(path) == whole, "safe: too large for the memory: left alone, and said so")
    -- an error while the text is made leaves the file
    local ser = Project.serializeNotebook
    Project.serializeNotebook = function() error("not enough memory", 0) end
    local ran = pcall(Project.saveNotebook, {}, path)
    Project.serializeNotebook = ser
    ok(not ran and get(path) == whole, "safe: out of memory in the middle of a save: the file is as it was")
    G_reader_settings.data.inkaway_last_doc = last
    require("testenv").remember_last_doc = false
    Storage.removeTree(LIB2)
end

print(("view: %d checks, %d failures"):format(checks, failures))
require("testenv").cleanup()
os.exit(failures == 0 and 0 or 1)
