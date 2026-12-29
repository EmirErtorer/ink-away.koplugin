-- The annotation mode (ink/reader/inkview.lua) headless, against a stand-in
-- book: its layout beside the book toolbar, loading and saving a page's ink
-- (unchanged ink keeps its anchor), hiding the toolbar, the smart highlighter
-- and its undo, both erasers, its sheets, and nothing painted out of bounds.
--   luajit tests/readerview.lua
package.path = "./?.lua;./tests/mock/?.lua;" .. package.path

local BB = require("ffi/blitbuffer")
local Device = require("device")
local UIManager = require("ui/uimanager")
local Screen = Device.screen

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

-- Is `text` anywhere in a widget tree?
local function hasText(w, text)
    local seen = {}
    local function walk(t)
        if type(t) ~= "table" or seen[t] then return false end
        seen[t] = true
        if t.text == text or t.label == text then return true end
        for k, v in pairs(t) do
            if k ~= "show_parent" and k ~= "parent" and walk(v) then return true end
        end
        return false
    end
    return walk(w)
end

-- The button in a widget tree labelled `text`.
local function findButton(w, text)
    local seen = {}
    local function walk(t)
        if type(t) ~= "table" or seen[t] then return nil end
        seen[t] = true
        if type(t.callback) == "function" and hasText(t, text) then
            for k, v in pairs(t) do
                if k ~= "show_parent" and k ~= "parent" and k ~= "callback" then
                    local inner = walk(v)
                    if inner then return inner end
                end
            end
            return t
        end
        for k, v in pairs(t) do
            if k ~= "show_parent" and k ~= "parent" then
                local f = walk(v)
                if f then return f end
            end
        end
    end
    return walk(w)
end

local function findIn(w, text) return w and findButton(w, text) ~= nil end
local function pressIn(w, text)
    local b = w and findButton(w, text)
    if b then b.callback() end
    return b ~= nil
end

-- A stand-in book: one page with two strokes, recording what it is asked.
local function standInBook()
    local s1 = { kind = "ink", style = "solid", width = 4, alpha = 255, color = { 0, 0, 0 }, pts = { 200, 200, 400, 200 } }
    local s2 = { kind = "ink", style = "solid", width = 4, alpha = 255, color = { 0, 0, 0 }, pts = { 200, 300, 400, 300 } }
    local items = { { id = "i1" }, { id = "i2" } }
    local book = { saved = 0, highlights = {}, removed = 0, restored = 0, last = nil }
    function book:snapshot(bb) bb:fill(BB.COLOR_WHITE) end
    function book:pageOps() return { ops = { s1, s2 }, items = items } end
    function book:setPageOps(ops, came_from, shown)
        self.last = { ops = ops, came_from = came_from, shown = shown }
        local map, keep = {}, {}
        for _, op in ipairs(ops) do
            local it = came_from and came_from[op] or { id = "new" }
            map[op] = it; keep[#keep + 1] = it
        end
        return map, keep
    end
    function book:save() self.saved = self.saved + 1 end
    function book:turn() end
    function book:repaint() self.repainted = true end
    function book:hasInk() return not self.trashed end
    function book:trashInk(root)
        self.trashed, self.trash_root = true, root
        self.pageOps = function() return { ops = {}, items = {} } end
        return { id = "t1", kind = "bookink" }
    end
    function book:highlight(op) local it = { hl = #self.highlights + 1 }; self.highlights[#self.highlights + 1] = it; return it end
    function book:removeHighlight() self.removed = self.removed + 1; return true end
    function book:restoreHighlight(it) self.restored = self.restored + 1; return it end
    return book, s1, s2, items
end

for _, wh in ipairs({ { 1072, 1448 }, { 600, 800 }, { 800, 600 } }) do
    local W, H = wh[1], wh[2]
    Screen:setSize(W, H)
    BB.out_of_bounds = 0
    UIManager.reset()
    package.loaded["ink/view"] = nil
    package.loaded["ink/reader/inkview"] = nil
    local ReaderInkView = require("ink/reader/inkview")
    local book, s1, s2, items = standInBook()
    local view = ReaderInkView:new{ book = book }
    local v = view.view
    local tag = ("%dx%d"):format(W, H)
    local tw = view.toolbar:getSize().w

    -- layout: the toolbar down the left, the page at 1:1 under it
    ok(v.area_x == tw and v.area_w == W - tw and v.area_y == 0 and v.area_h == H, tag .. ": area beside the book toolbar")
    ok(v.canvas_w == W and v.canvas_h == H and v.zoom == 1 and v.pan_x == tw, tag .. ": a canvas point is the screen point")
    ok(#view.canvas.ops == 2, tag .. ": the page's ink is loaded")

    -- a new stroke; saving keeps the two old strokes' anchors
    local y = 500
    view:onIaTouch(nil, pos(tw + 50, y))
    for i = 1, 6 do view:onIaPan(nil, pos(tw + 50 + i * 20, y + i)) end
    view:onIaPanRelease(nil, pos(tw + 170, y + 6))
    view:flushPending()
    ok(#view.canvas.ops == 3 and view.canvas.ops[3].pts[1] == tw + 50, tag .. ": a stroke lands where it is drawn")
    view:saveDocument()
    local last = book.last
    ok(last and #last.ops == 3 and book.saved == 1, tag .. ": saved into the book")
    ok(last.came_from[view.canvas.ops[1]] == items[1] and last.shown[2] == items[2],
        tag .. ": unchanged ink keeps its item, only shown ink is replaced")

    -- hiding the toolbar: the page fills the width, points stay where they are
    view:setToolbarHidden(true)
    ok(v.area_x == 0 and v.area_w == W and v.pan_x == 0, tag .. ": hidden, the page fills the width")
    view:setToolbarHidden(false)
    ok(v.area_x == tw, tag .. ": and the toolbar comes back")

    -- the smart highlighter: the stroke becomes the book's highlight; undo, redo
    view:choosePenType("highlighter"); view:setTool("pen")
    local n = #view.canvas.ops
    view:onIaTouch(nil, pos(tw + 40, 250))
    for i = 1, 5 do view:onIaPan(nil, pos(tw + 40 + i * 30, 251)) end
    view:onIaPanRelease(nil, pos(tw + 190, 251))
    view:flushPending()
    ok(#book.highlights == 1 and #view.canvas.ops == n, tag .. ": highlighter along a line is a highlight, not ink")
    view:undo()
    ok(book.removed == 1, tag .. ": undo takes the highlight away")
    view:redo()
    ok(book.restored == 1, tag .. ": redo puts it back")

    -- #95: while the highlighter is drawn, the text it would take is underlined
    local asked, clock = 0, 0
    function book:highlightPreview(op, memo)
        asked = asked + 1
        ok(type(memo) == "table", tag .. ": the preview remembers the words for the stroke")
        return { { x = op.pts[1], y = 240, w = op.pts[#op.pts - 1] - op.pts[1], h = 20 } }
    end
    view.nowMs = function() return clock end
    local seen
    view:onIaTouch(nil, pos(tw + 40, 250))
    for i = 1, 5 do
        clock = clock + 400
        view:onIaPan(nil, pos(tw + 40 + i * 30, 251))
        if view._hl_preview then seen = view._hl_preview[1].w end
    end
    ok(asked >= 4 and seen and seen > 100, tag .. ": the preview follows the stroke (" .. asked .. " asks)")
    -- what it sends to the panel: thin strips of what changed, never a box over lines
    do
        local function fastAsks(from)
            local out = {}
            for i = from + 1, #UIManager.refreshes do
                local r = UIManager.refreshes[i]
                if r.mode == "fast" and r.region then out[#out + 1] = r.region end
            end
            return out
        end
        local n0 = #UIManager.refreshes
        local same = view._hl_preview
        view:showHighlightPreview(same)
        ok(#fastAsks(n0) == 0, tag .. ": the same preview again sends nothing")
        local b = same[1]
        n0 = #UIManager.refreshes
        view:showHighlightPreview({ { x = b.x, y = b.y, w = b.w + 60, h = b.h } })
        local f = fastAsks(n0)
        ok(#f == 1 and f[1].h <= 10 and f[1].w <= 60 + 4, tag .. ": a line that grew sends just its new end, thin ("
            .. (f[1] and (f[1].w .. "x" .. f[1].h) or "none") .. ")")
        n0 = #UIManager.refreshes
        view:showHighlightPreview({ { x = b.x, y = b.y, w = b.w + 60, h = b.h }, { x = v.area_x + 10, y = b.y + 60, w = 200, h = b.h } })
        f = fastAsks(n0)
        ok(#f == 1 and f[1].h <= 10 and f[1].y > b.y + 60, tag .. ": a new line sends its own strip, not a box over both lines")
        view:showHighlightPreview({ { x = b.x, y = b.y, w = b.w, h = b.h } })
    end
    local b0 = view._hl_preview[1]
    local painted = 0
    local real = Screen.bb.paintRect
    Screen.bb.paintRect = function(bb2, x, y2, w2, h2, c)
        if c == BB.COLOR_BLACK and y2 > b0.y + b0.h / 2 and y2 <= b0.y + b0.h then painted = painted + 1 end
        return real(bb2, x, y2, w2, h2, c)
    end
    view:paintTo(Screen.bb, 0, 0)
    Screen.bb.paintRect = real
    ok(painted >= 1, tag .. ": drawn as a line under the words")
    -- a line of text that runs under the toolbar: underlined only beside it
    view._hl_preview = { { x = 0, y = 240, w = tw + 100, h = 20 } }
    local lefts = {}
    Screen.bb.paintRect = function(bb2, x, y2, w2, h2, c)
        if c == BB.COLOR_BLACK and y2 > 250 and y2 <= 260 then lefts[#lefts + 1] = x end
        return real(bb2, x, y2, w2, h2, c)
    end
    view:paintTo(Screen.bb, 0, 0)
    Screen.bb.paintRect = real
    local under = false
    for _, x in ipairs(lefts) do if x < v.area_x then under = true end end
    ok(#lefts >= 1 and not under, tag .. ": the underline never goes over the toolbar")
    view._hl_preview = { b0 }
    clock = clock + 100
    view:onIaPan(nil, pos(tw + 200, 251))
    ok(asked >= 4, tag .. ": not asked again sooner than every 300 ms")
    view:onIaPanRelease(nil, pos(tw + 200, 251))
    view:flushPending()
    ok(view._hl_preview == nil and view._hlp == nil, tag .. ": gone at the lift, where the highlight shows")
    -- the lift: no refresh of the preview's own, the page drawn again takes it away (#60 follow-up)
    do
        clock = clock + 400
        view:onIaTouch(nil, pos(tw + 40, 250))
        for i = 1, 5 do clock = clock + 400; view:onIaPan(nil, pos(tw + 40 + i * 30, 251)) end
        ok(view._hl_preview ~= nil, tag .. ": a preview before the lift")
        local n0 = #UIManager.refreshes
        local made = #book.highlights
        view:onIaPanRelease(nil, pos(tw + 190, 251))
        view:flushPending()
        local fast, whole = 0, false
        for i = n0 + 1, #UIManager.refreshes do
            local r = UIManager.refreshes[i]
            if r.mode == "fast" then fast = fast + 1 end
            if r.mode == "ui" and not r.region then whole = true end
        end
        ok(#book.highlights == made + 1, tag .. ": the stroke became a highlight")
        ok(fast == 0 and whole, tag .. ": at the lift only the whole page is sent, no box of the preview's (" .. fast .. " fast)")
        view:undo()
    end
    -- the lift when no highlight is made: the strips are sent, so no underline is left behind
    do
        local real = book.highlight
        book.highlight = function() return nil end
        view:onIaTouch(nil, pos(tw + 40, 250))
        for i = 1, 5 do clock = clock + 400; view:onIaPan(nil, pos(tw + 40 + i * 30, 251)) end
        local strips = view._hl_strips
        local n0 = #UIManager.refreshes
        view:onIaPanRelease(nil, pos(tw + 190, 251))
        view:flushPending()
        local covered = false
        for i = n0 + 1, #UIManager.refreshes do
            local r = UIManager.refreshes[i]
            if r.region and strips and strips[1] and r.region.y <= strips[1].y0 and r.region.y + r.region.h >= strips[1].y1 then covered = true end
        end
        ok(view._hl_preview == nil and covered, tag .. ": no highlight made: the underline's strips are sent")
        book.highlight = real
        view:undo()
    end
    view:setTool("erase")
    asked = 0
    view:onIaTouch(nil, pos(tw + 40, 600))
    for i = 1, 3 do clock = clock + 400; view:onIaPan(nil, pos(tw + 40 + i * 30, 600)) end
    view:onIaPanRelease(nil, pos(tw + 130, 600))
    view:flushPending()
    ok(asked == 0, tag .. ": no preview for any other tool")
    view:setTool("pen")
    book.highlightPreview = nil
    view.nowMs = nil

    -- #60: the highlighter carries its highlight over a page turn
    do
        local LAST_Y, FIRST_Y = H - 40, 30
        local page, made = 1, {}
        function book:canCarryHighlight() return true end
        function book:carryAtCorner(op, dir, earlier, before, area, turn)
            local on = 0
            for i = 2, #op.pts, 2 do if math.abs(op.pts[i] - LAST_Y) < 12 then on = on + 1 end end
            if on < 3 then return nil end   -- (the real one: only along the last line)
            local sels = {}
            for i, e in ipairs(earlier or {}) do sels[i] = e end
            sels[#sels + 1] = { pos0 = "p" .. page }
            local c = { dir = dir, sels = sels }
            if before then before(c) end
            page = page + dir
            if turn then turn(dir) end
            c.page = page
            return c
        end
        function book:continuesCarry(c, op) return c.page == page and math.abs(op.pts[2] - FIRST_Y) < 12 end
        function book:finishCarry(c) return self:highlight({ pts = {} }, c.sels) end
        local real = book.highlight
        function book:highlight(op, earlier)
            made[#made + 1] = { op = op, earlier = earlier }
            return real(self, op)
        end
        local function hlStroke(x0, y0, x1, y1, n)
            n = n or 10
            view:onIaTouch(nil, pos(x0, y0))
            for i = 1, n do view:onIaPan(nil, pos(math.floor(x0 + (x1 - x0) * i / n), math.floor(y0 + (y1 - y0) * i / n))) end
            view:onIaPanRelease(nil, pos(x1, y1))
            view:flushPending()
        end
        view:choosePenType("highlighter"); view:setTool("pen")
        local ops0 = #view.canvas.ops
        -- along the last line, then into the bottom right corner
        local saved0, loads0 = book.saved, book.loads or 0
        local realOps = book.pageOps
        function book:pageOps() self.loads = (self.loads or 0) + 1; return realOps(self) end
        view:onIaTouch(nil, pos(tw + 40, LAST_Y))
        for i = 1, 12 do view:onIaPan(nil, pos(tw + 40 + math.floor((W - tw - 45) * i / 12), LAST_Y)) end
        ok(page == 2 and view._hl_carry ~= nil and not view.capturing,
            tag .. ": the highlighter along the last line into the corner turns the page")
        ok(book.saved > saved0 and (book.loads or 0) > loads0,
            tag .. ": it turns as the toolbar's arrows do: this page's ink kept, the next page's loaded")
        book.pageOps = realOps
        ops0 = #view.canvas.ops   -- (the new page's own ink)
        view:onIaPan(nil, pos(W / 2, H / 2))
        view:onIaPanRelease(nil, pos(100, 40))
        view:flushPending()
        ok(#made == 0 and #view.canvas.ops == ops0, tag .. ": the rest of that touch draws and highlights nothing")
        -- the next stroke on the first line ends it
        hlStroke(tw + 40, FIRST_Y, tw + 260, FIRST_Y)
        ok(#made == 1 and made[1].earlier and made[1].earlier[1].pos0 == "p1" and view._hl_carry == nil,
            tag .. ": the next highlighter stroke on the first line ends the same highlight")
        ok(#view.canvas.ops == ops0, tag .. ": a highlight, not ink")
        -- picked as a pen: the same
        view.pen_style = "highlighter"
        -- a next stroke elsewhere: the carried words on their own, then its own highlight
        view:onIaTouch(nil, pos(tw + 40, LAST_Y))
        for i = 1, 12 do view:onIaPan(nil, pos(tw + 40 + math.floor((W - tw - 45) * i / 12), LAST_Y)) end
        view:onIaPanRelease(nil, pos(W - 5, LAST_Y)); view:flushPending()
        local m0 = #made
        hlStroke(tw + 40, math.floor(H / 2), tw + 260, math.floor(H / 2))
        ok(#made == m0 + 2 and made[m0 + 1].earlier and made[m0 + 2].earlier == nil,
            tag .. ": a stroke not on the first line takes none of the page between")
        local u = view.canvas.undo_stack
        ok(u[#u] and u[#u].mark and u[#u - 1] and u[#u - 1].mark, tag .. ": both are undone, one at a time")
        -- a stroke down the page into the corner turns nothing
        local p0 = page
        hlStroke(tw + 40, math.floor(H / 2), W - 5, H - 5)
        ok(page == p0, tag .. ": a stroke down the page into the corner turns nothing")
        book.canCarryHighlight, book.carryAtCorner, book.continuesCarry, book.finishCarry = nil, nil, nil, nil
        book.highlight = real
        view:setTool("pen"); view:choosePenType("solid")
    end

    -- #95: a highlight's start and end move a word at a time, one undo step each
    local item = { pos0 = "a", pos1 = "b", text = "ab" }
    book.ui = book.ui or {}
    book.ui.highlight = { updateHighlight = function() end }
    function book:hasHighlight() return true end
    function book:customColours() return nil end
    function book:highlightEnds(it) return { pos0 = it.pos0, pos1 = it.pos1, text = it.text } end
    function book:adjustHighlight(it, side, dir)
        local before = self:highlightEnds(it)
        if side == 0 and dir == -1 and it.pos0 == "a" then return nil end   -- (the start of the book)
        if side == 1 then it.pos1 = it.pos1 .. (dir > 0 and "+" or "-") else it.pos0 = it.pos0 .. (dir > 0 and "+" or "-") end
        return before
    end
    function book:setHighlightEnds(it, ends) it.pos0, it.pos1, it.text = ends.pos0, ends.pos1, ends.text; return true end
    view:openHighlightColours({ item })
    local sheet = view._hl_colours
    ok(sheet and findIn(sheet, "End \u{203A}") and findIn(sheet, "\u{2039} Start")
        and findIn(sheet, "Remove highlight") and not findIn(sheet, "Labels"),
        tag .. ": a tapped highlight gets the small bar: Colour, Remove, its ends")
    pressIn(sheet, "End \u{203A}")
    pressIn(view._hl_colours, "End \u{203A}")
    ok(item.pos1 == "b++" and view._hl_colours ~= nil, tag .. ": a tap moves the end a word, the bar stays open")
    local notices = {}
    view.showNotice = function(_s, t2) notices[#notices + 1] = t2 end
    pressIn(view._hl_colours, "\u{2039} Start")
    ok(item.pos0 == "a" and notices[1] == "It can't go further that way.", tag .. ": past the start it says so")
    view.showNotice = nil
    pressIn(view._hl_colours, "Colour")
    ok(view._hl_colours ~= nil and findIn(view._hl_colours, "Labels") and not findIn(view._hl_colours, "End \u{203A}"),
        tag .. ": Colour opens the colours, with Labels")
    view:closeSheet("_hl_colours")
    view:undo()
    ok(item.pos1 == "b+", tag .. ": undo takes one word back")
    view:redo()
    ok(item.pos1 == "b++", tag .. ": redo moves it again")
    view:openHighlightColours({ item, { pos0 = "c", pos1 = "d" } })
    ok(not findIn(view._hl_colours, "End \u{203A}"), tag .. ": two highlights: no ends to move")
    view:closeSheet("_hl_colours")
    book.ui.highlight = nil

    -- the eraser that cuts: across the first stroke's middle
    view:choosePenType("solid")
    view:setTool("erase"); view.erase_whole = false
    view:onIaTouch(nil, pos(300, 180))
    for i = 1, 4 do view:onIaPan(nil, pos(300, 180 + i * 10)) end
    view:onIaPanRelease(nil, pos(300, 220))
    view:flushPending()
    local pieces, erase = 0, false
    for _, op in ipairs(view.canvas.ops) do
        if op.kind == "erase" then erase = true end
        if op.kind == "ink" and op.pts[2] == 200 then pieces = pieces + 1 end
    end
    ok(pieces == 2 and not erase, tag .. ": the eraser cuts the stroke in two, and leaves no eraser stroke")
    -- the whole-stroke eraser takes the second stroke away
    view.erase_whole = true
    local before = #view.canvas.ops
    view:onIaTouch(nil, pos(300, 290))
    for i = 1, 4 do view:onIaPan(nil, pos(300, 290 + i * 5)) end
    view:onIaPanRelease(nil, pos(300, 310))
    view:flushPending()
    ok(#view.canvas.ops == before - 1, tag .. ": the whole-stroke eraser takes a stroke away")

    -- sheets made for a book
    view:openPenInput()
    ok(view._peninput_dialog and not hasText(view._peninput_dialog, "Test pen and touch"), tag .. ": no pen test over a book")
    view:closeSheet("_peninput_dialog")
    view:openEraserSettings()
    ok(view._eraser_dialog and hasText(view._eraser_dialog, "Erase whole strokes"), tag .. ": the eraser's whole-stroke switch is there")
    view:closeSheet("_eraser_dialog")
    view:openShapePicker()
    ok(view._shape_dialog and not hasText(view._shape_dialog, "Paint bucket"), tag .. ": no paint bucket over a book")
    view:closeSheet("_shape_dialog")

    -- the toolbar on each side: the area makes room for it, the tab sits at its
    -- inner edge (or at the screen's edge once hidden), and all of it on screen
    local function inside(r) return r.x >= 0 and r.y >= 0 and r.x + r.w <= W and r.y + r.h <= H end
    for _, side in ipairs({ "right", "top", "bottom", "left" }) do
        view:setToolbarSide(side)
        local t = view._vb_thick
        local want = {
            left = { t, 0, W - t, H }, right = { 0, 0, W - t, H },
            top = { 0, t, W, H - t }, bottom = { 0, 0, W, H - t },
        }
        local e = want[side]
        ok(v.area_x == e[1] and v.area_y == e[2] and v.area_w == e[3] and v.area_h == e[4]
            and v.pan_x == v.area_x and v.pan_y == v.area_y, tag .. " " .. side .. ": the area beside the toolbar, 1:1")
        local r = view:fabRect("bar")
        local touching = (side == "left" and r.x >= t and r.x < t + 8) or (side == "right" and r.x + r.w <= W - t and r.x + r.w > W - t - 8)
            or (side == "top" and r.y >= t and r.y < t + 8) or (side == "bottom" and r.y + r.h <= H - t and r.y + r.h > H - t - 8)
        ok(inside(r) and touching, tag .. " " .. side .. ": the tab sits at the toolbar's inner edge")
        -- sheets open beside the toolbar: above it when it runs along the bottom
        view:openEraserSettings()
        local sh = view._eraser_dialog
        ok(sh and (side == "bottom") == (sh.bottom_y ~= nil) and (sh.bottom_y == nil or sh.bottom_y <= H - t),
            tag .. " " .. side .. ": a tool's sheet opens on the toolbar's side")
        view:closeSheet("_eraser_dialog")
        view:setToolbarHidden(true)
        local h = view:fabRect("bar")
        ok(v.area_w == W and v.area_h == H and inside(h), tag .. " " .. side .. ": hidden, the page fills the screen, the tab at its edge")
        view:setToolbarHidden(false)
        BB.out_of_bounds = 0
        view._paint_all = true
        view:paintTo(Screen.bb, 0, 0)
        ok(BB.out_of_bounds == 0, tag .. " " .. side .. ": painted within the screen")
    end
    ok(view:sheetLeftX() == view._vb_thick, tag .. ": sheets open right of a left toolbar")

    -- with the stabilizer on, a stroke still ends where the pen lifted
    view:choosePenType("solid"); view:setTool("pen")
    view.stabilizer = 60
    local n0 = #view.canvas.ops
    view:onIaTouch(nil, pos(tw + 40, H / 2))
    view:onIaPan(nil, pos(tw + 200, H / 2))
    view:onIaPanRelease(nil, pos(tw + 200, H / 2))
    view:flushPending()
    local made = view.canvas.ops[#view.canvas.ops]
    local lx = require("ink/geom").toCanvas(view.view, tw + 200, H / 2)
    ok(#view.canvas.ops == n0 + 1 and math.abs(made.pts[#made.pts - 1] - lx) < 0.01,
        tag .. ": the stroke ends where the pen lifted (" .. tostring(made and made.pts[#made.pts - 1]) .. " of " .. lx .. ")")
    view:undo()
    view.stabilizer = 40

    -- with the lasso, a tap on a picture or a shape's line picks it out (over a
    -- book there is no Pan to do it), and a hold does too
    view:dropSelection()
    local pic = { kind = "image", path = "x.png", x = tw + 300, y = 380, w = 120, h = 90 }
    local rect = { kind = "shape", shape = "rect", width = 4, alpha = 255, color = { 0, 0, 0 },
        pts = { tw + 60, 420, tw + 200, 520 } }
    view.canvas.ops[#view.canvas.ops + 1] = pic
    view.canvas.ops[#view.canvas.ops + 1] = rect
    view:setTool("lasso")
    view:onIaTouch(nil, pos(tw + 360, 420))
    view:onIaTap(nil, pos(tw + 360, 420))
    ok(view.selection and view.canvas.ops[view.selection.idxs[1]] == pic, tag .. ": a lasso tap picks the picture")
    view:dropSelection(); view:closeSheet("_sel_dialog")
    view:onIaTouch(nil, pos(tw + 130, 423))
    view:onIaTap(nil, pos(tw + 130, 423))
    ok(view.selection and view.canvas.ops[view.selection.idxs[1]] == rect, tag .. ": a tap near the rectangle's line picks it")
    view:dropSelection(); view:closeSheet("_sel_dialog")
    view:onIaTouch(nil, pos(tw + 330, 440))
    view:onIaHold(nil, pos(tw + 330, 440))
    view:onIaHoldRel(nil, pos(tw + 330, 440))
    ok(view.selection and view.canvas.ops[view.selection.idxs[1]] == pic, tag .. ": a lasso hold picks it too")
    view:dropSelection(); view:closeSheet("_sel_dialog")
    view:onIaTouch(nil, pos(tw + 40, 650))
    view:onIaTap(nil, pos(tw + 40, 650))
    ok(view.selection == nil, tag .. ": a tap on nothing picks nothing")
    table.remove(view.canvas.ops); table.remove(view.canvas.ops)
    view:setTool("pen")

    -- with palm rejection on (a pen reader's default) an open text box still takes
    -- the pen and a finger: Format and Done answer both, and a finger tapping away
    -- closes the box without starting another
    do
        local Text = require("ink/text")
        local formats = 0
        local openFormat = view.openTextFormatMenu
        view.openTextFormatMenu = function() formats = formats + 1 end
        view.palm_reject = true
        view:setTool("text")
        local kb = { dimen = { x = 0, y = H - 300, w = W, h = 300 } }
        local function open()
            view.editing_text = Text.new{ x = tw + 40, y = 60, w = 400, size = 20 }
            view.editing_text.h = 40
            view.editing_is_new, view.text_cur = true, { p = 1, o = 0 }
            view._text_kb = kb
            UIManager:show(kb)
        end
        local function tap(x, y) view:onIaTouch(nil, pos(x, y)); view:onIaTap(nil, pos(x, y)) end
        local function mid(r) return r.x + r.w / 2, r.y + r.h / 2 end
        open()
        local b = view:textEditButtons()
        ok(view:penOnUI(mid(b.done)), tag .. ": with the keyboard up, the pen on the box is a UI contact")
        tap(mid(b.format))
        ok(formats == 1 and view.editing_text ~= nil, tag .. ": a finger opens Format")
        tap(mid(b.done))
        ok(view.editing_text == nil and view._text_kb == nil, tag .. ": a finger taps Done")
        open()
        local dx, dy = mid(b.done)
        view._pen_ui = { x = dx, y = dy, x0 = dx, y0 = dy }
        tap(dx, dy)
        ok(view.editing_text == nil and view._text_kb == nil, tag .. ": so does the pen")
        view._pen_ui = nil
        open()
        tap(tw + 300, H / 2 - 40)
        ok(view.editing_text == nil and view._text_kb == nil and view._finger_nav == nil,
            tag .. ": a finger tapping away closes the box, and opens no other")
        view.openTextFormatMenu = openFormat
        view.palm_reject = false
        view:setTool("pen")
    end

    -- Book ink can refresh the screen (#12): the sheet closes, then one full refresh
    do
        view:openReaderSettings()
        local rb = findButton(view._settings_dialog, "Refresh the screen")
        ok(rb ~= nil, tag .. ": Book ink has a Refresh the screen button")
        local full = 0
        local sd = UIManager.setDirty
        UIManager.setDirty = function(self, w, mode, region)
            if w == view and mode == "full" and region == nil then full = full + 1 end
            return sd(self, w, mode, region)
        end
        if rb then rb.callback() end
        UIManager.setDirty = sd
        ok(view._settings_dialog == nil and full == 1,
            (tag .. ": it closes the sheet and refreshes the screen in full (%d)"):format(full))
    end

    -- deleting every annotation on the book: two confirmations, then gone at
    -- once into the trash, with nothing left to undo
    view:openReaderSettings()
    local del = findButton(view._settings_dialog, "Delete all annotations on this book\u{2026}")
    ok(del ~= nil, tag .. ": Book ink offers to delete the book's annotations")
    del.callback()
    ok(view._delete_ink and hasText(view._delete_ink, "Delete all annotations?"), tag .. ": first it asks")
    findButton(view._delete_ink, "Continue").callback()
    ok(view._delete_ink and hasText(view._delete_ink, "Are you sure?") and not book.trashed, tag .. ": then asks again")
    findButton(view._delete_ink, "Delete").callback()
    ok(book.trashed and book.trash_root == view:libraryDir(), tag .. ": then the annotations go to the trash")
    ok(#view.canvas.ops == 0 and not view.canvas:canUndo(), tag .. ": gone from the page at once, nothing to undo")
    ok(view._delete_ink and hasText(view._delete_ink, "Moved to the trash"), tag .. ": and it says where they are")
    view:closeSheet("_delete_ink")
    view:openReaderSettings()
    ok(findButton(view._settings_dialog, "Delete all annotations on this book\u{2026}") == nil,
        tag .. ": with no annotations left, nothing to delete")
    view:closeSheet("_settings_dialog")
    -- and the page takes new ink after it
    view:setTool("pen")
    view:onIaTouch(nil, pos(tw + 60, H - 120))
    for i = 1, 4 do view:onIaPan(nil, pos(tw + 60 + i * 20, H - 120)) end
    view:onIaPanRelease(nil, pos(tw + 140, H - 120))
    view:flushPending()
    ok(#view.canvas.ops == 1, tag .. ": new ink after the delete")

    -- painting stays on the screen, and closing saves and repaints the book
    view:paintTo(Screen.bb, 0, 0)
    ok(BB.out_of_bounds == 0, tag .. ": nothing painted out of bounds")
    local saved = book.saved
    view:closeCanvas()
    ok(book.saved > saved and book.repainted, tag .. ": closing saves the page and repaints the book")
end

-- The toolbar fitted in the book's margin (Book ink settings, off by default):
-- as thick as the margin on its side (the header counts at the top, the status
-- bar at the bottom), within a tappable range; a PDF keeps the usual toolbar.
do
    local W, H = 1072, 1448
    Screen:setSize(W, H)
    UIManager.reset()
    package.loaded["ink/view"] = nil
    package.loaded["ink/reader/inkview"] = nil
    local ReaderInkView = require("ink/reader/inkview")
    local VBar = require("ink/reader/vbar")
    local book = standInBook()
    book.ui = { rolling = {}, document = {
        getPageMargins = function() return { left = 60, right = 10, top = 15, bottom = 200 } end,
        getHeaderHeight = function() return 30 end } }
    G_reader_settings.data.inkaway_book_toolbar_side = "left"
    local view = ReaderInkView:new{ book = book }
    local v = view.view
    local usual = view._vb_thick
    ok(not view:fitsMargin() and view:toolbarFit() == nil, "fit: off by default, the usual toolbar")
    view:openReaderSettings()
    local fit = findButton(view._settings_dialog, "Fit the toolbar in the margin")
    ok(fit ~= nil, "fit: Book ink offers it")
    view:closeSheet("_settings_dialog")
    view:setToolbarFit(true)
    local gap = VBar.fitGap()
    ok(gap > 0 and view:fitsMargin() and view._vb_thick == 60 - gap and v.area_x == 60 - gap,
        "fit: a 60 px left margin, less a little space before the text (#17), the page beside it")
    local lo, hi = VBar.fitRange()
    view:setToolbarSide("right")
    ok(view._vb_thick == lo and v.area_w == W - lo, "fit: a margin too thin for icons gets the thinnest tappable toolbar")
    view:setToolbarSide("top")
    ok(view._vb_thick == 45 - gap and v.area_y == 45 - gap, "fit: at the top the header counts too, less the space")
    view:setToolbarSide("bottom")
    ok(view._vb_thick == hi, "fit: a wide margin gets no more than the thickest")
    local isz = view._icon_sz
    ok(isz >= 14 and isz <= math.floor(hi * 0.62), "fit: its icons sized to it")
    view:paintTo(Screen.bb, 0, 0)
    -- a PDF has no margins of its own: the usual toolbar
    book.ui = { paging = {}, document = {} }
    view:setToolbarSide("left")
    ok(view._vb_thick == usual and view:toolbarFit() == nil, "fit: a PDF keeps the usual toolbar")
    view:setToolbarFit(false)
    G_reader_settings.data.inkaway_book_toolbar_side = nil
    view:closeCanvas()
end

-- The book toolbar's Pen after another tool: the pen in hand before the
-- highlighter, not the highlighter again, whichever tool came between.
do
    local W, H = 1072, 1448
    Screen:setSize(W, H)
    UIManager.reset()
    package.loaded["ink/view"] = nil
    package.loaded["ink/reader/inkview"] = nil
    local ReaderInkView = require("ink/reader/inkview")
    local view = ReaderInkView:new{ book = standInBook() }
    local function tap(id)
        for _i, e in ipairs(view._toolbar_icons) do
            if e.id == id then e.button.callback() end
        end
        for _i, f in ipairs({ "_pen_dialog", "_eraser_dialog", "_shape_dialog", "_text_settings" }) do
            view:closeSheet(f)
        end
    end
    tap("pen")
    ok(view.tool == "pen" and view.pen_style ~= "highlighter" and view:vbarActive() == "pen", "tools: the pen to start")
    local pen = view.pen_style
    for _i, other in ipairs({ "erase", "lasso", "shape", "text" }) do
        tap("highlight")
        ok(view:vbarActive() == "highlight", "tools: the highlighter (" .. other .. ")")
        tap(other)
        ok(view:vbarActive() == other, "tools: then " .. other)
        tap("pen")
        ok(view.tool == "pen" and view.pen_style == pen and view:vbarActive() == "pen",
            "tools: then Pen is the pen again, not the highlighter (after " .. other .. ")")
    end
    -- and the highlighter after another tool is the highlighter
    tap("highlight"); tap("erase"); tap("highlight")
    ok(view:vbarActive() == "highlight", "tools: Highlighter after the eraser is the highlighter")
    tap("pen")
    ok(view.pen_style == pen, "tools: and Pen still goes back to the pen")
    view:closeCanvas()
end

-- Book notes (ink/reader/notesview.lua): a page added by hand belongs to the
-- chapter before it, so its strip names that chapter and closing keeps it with
-- that chapter's page; a new chapter page left empty goes, with any empty pages
-- added after it.
do
    local W, H = 1072, 1448
    Screen:setSize(W, H)
    local Project = require("ink/project")
    local book = { info = { title = "Notes Test Book", md5 = "abc" } }
    function book:notesInfo() return self.info end
    function book:notesPath() return self.linked end
    function book:setNotesPath(path) self.linked = path end
    local function chapter(key, title) book.info.key, book.info.chapter = key, title end
    local function open()
        UIManager.reset()
        package.loaded["ink/view"] = nil
        package.loaded["ink/reader/notesview"] = nil
        local view = require("ink/reader/notesview"):new{ book = book }
        UIManager:show(view)
        return view
    end
    local function write(view)
        local v = view.view
        local x, y = v.area_x + 40, v.area_y + 60
        view:onIaTouch(nil, pos(x, y))
        for i = 1, 5 do view:onIaPan(nil, pos(x + i * 20, y + i)) end
        view:onIaPanRelease(nil, pos(x + 100, y + 5))
        view:flushPending()
    end
    -- what the saved notebook holds: each page's chapter and ink
    local function saved()
        local data = Project.load(book.linked)
        local out = {}
        for i, p in ipairs(data and data.pages or {}) do
            out[i] = (p.book and p.book.toc or "-") .. ":" .. #(p.ops or {})
        end
        return table.concat(out, " ")
    end

    chapter(3, "Chapter Three")
    local view = open()
    ok(view:stripText() and view._strip_text == "Chapter Three \u{00B7} 1/1", "notes: the strip names the chapter")
    write(view)
    view:nbAddPage()
    view:stripText()
    ok(view._strip_text == "Chapter Three \u{00B7} 2/2", "notes: a page added by hand names its chapter too")
    write(view)
    view:closeCanvas()
    ok(saved() == "3:1 -:1", "notes: one notebook, the added page after its chapter's (" .. saved() .. ")")

    -- a later chapter: its new page left empty, a page added after it written on
    chapter(7, "Chapter Seven")
    view = open()
    view:nbAddPage()
    write(view)
    view:closeCanvas()
    ok(saved() == "3:1 -:1 7:0 -:1", "notes: the written page stays with its chapter's page (" .. saved() .. ")")
    view = open()
    local nb = view.notebook
    ok(nb:count() == 4 and nb.index == 4 and #nb.pages[4].ops == 1, "notes: and opening in that chapter goes to its written page")
    view:closeCanvas()

    -- another chapter: its new page and a page added after it, both left empty, go
    chapter(9, "Chapter Nine")
    view = open()
    view:nbAddPage()
    view:closeCanvas()
    ok(saved() == "3:1 -:1 7:0 -:1", "notes: an empty chapter page goes with the empty page added after it (" .. saved() .. ")")

    -- notes written on a landscape tablet, opened in the window on this portrait
    -- reader: the page keeps its size and shows whole, nothing cut off and no
    -- band of nothing under it (Reddit: book notes from a tablet on a Scribe)
    local Notebook = require("ink/notebook")
    local data = Project.load(book.linked)
    local TW, TH = 2560, 1600
    data.w, data.h = TW, TH
    data.pages[1].ops = { { kind = "ink", width = 6, alpha = 255, pts = { TW - 60, TH - 60, TW - 20, TH - 20 } } }
    local tnb = Notebook.fromData(data)
    ok(Project.saveNotebook(tnb, book.linked), "notes: a notebook from a tablet written")
    chapter(3, "Chapter Three")
    view = open()
    local v = view.view
    ok(view.nb_fit and v.canvas_w == TW and v.canvas_h == TH and view.canvas_bb:getWidth() == TW
        and view.canvas_bb:getHeight() == TH,
        "notes: a tablet's page keeps its size in the window (" .. v.canvas_w .. "x" .. v.canvas_h .. ")")
    ok(math.abs(v.area_w / v.area_h - TW / TH) < 0.01 and v.area_x >= 0 and v.area_x + v.area_w <= W
        and v.area_y >= 0 and v.area_y + v.area_h <= H,
        "notes: the window has the page's shape, on the screen (" .. v.area_w .. "x" .. v.area_h .. ")")
    local InkGeom = require("ink/geom")
    local sx, sy = InkGeom.toScreen(v, TW - 20, TH - 20)
    ok(sx <= v.area_x + v.area_w + 1 and sy <= v.area_y + v.area_h + 1,
        "notes: its bottom right corner shows (" .. math.floor(sx) .. "," .. math.floor(sy) .. ")")
    view:closeCanvas()
end

-- Book notes beside the book (#98): the notes take one half, the book is laid
-- out in the other and gets the touches there; back in the window, full screen
-- and closing put the book over the whole screen again; the side is remembered.
do
    local W, H = 1072, 1448
    Screen:setSize(W, H)
    local book = { info = { title = "Split Notes Book", md5 = "split", key = 1, chapter = "One" }, areas = {}, turns = {} }
    function book:notesInfo() return self.info end
    function book:notesPath() return self.linked end
    function book:setNotesPath(path) self.linked = path end
    function book:snapshot(bb) bb:fill(BB.COLOR_WHITE) end
    function book:setReaderArea(w, h, x)
        self.areas[#self.areas + 1] = w and (w .. "x" .. h) or "full"
        self.x = w and x or 0
        return true
    end
    function book:readerX() return self.x or 0 end
    function book:turn(dir) self.turns[#self.turns + 1] = dir end
    function book:setSplitNotebook(path) self.split_nb = path end
    book.ui = { got = {} }
    function book.ui:handleEvent(ev)
        self.got[#self.got + 1] = ev.args and ev.args[1] and ev.args[1].ges or ev.handler
        self.last_pos = ev.args and ev.args[1] and ev.args[1].pos
    end
    G_reader_settings.data.inkaway_notes_split = nil
    UIManager.reset()
    package.loaded["ink/view"] = nil
    package.loaded["ink/reader/notesview"] = nil
    local view = require("ink/reader/notesview"):new{ book = book, behind_bb = BB.new(W, H, BB.TYPE_BB8) }
    UIManager:show(view)
    ok(view:splitSide() == "bottom", "split: on a portrait screen the notes go to the bottom")
    view:toggleSplit()
    ok(view.split == "bottom" and book.areas[1] == W .. "x" .. math.floor((H - view:dividerSize()) / 2),
        "split: the book is laid out in the top half")
    local v = view.view
    ok(v.area_y >= H / 2 and v.area_y + v.area_h <= H and v.area_x + v.area_w <= W and not view.covers_fullscreen,
        "split: the notes' page in the bottom half; the reader paints the book")
    ok(G_reader_settings.data.inkaway_notes_split == "bottom", "split: the side is remembered")
    -- a touch on the book goes to the reader, to its end; one on the notes draws
    view:onGesture({ ges = "touch", pos = { x = 300, y = 200 } })
    view:onGesture({ ges = "tap", pos = { x = 300, y = 200 } })
    ok(book.ui.got[1] == "touch" and book.ui.got[2] == "tap", "split: a tap on the book is the reader's")
    view:onGesture({ ges = "touch", pos = { x = 300, y = 200 } })
    view:onGesture({ ges = "pan", pos = { x = 300, y = H - 100 } })
    ok(book.ui.got[4] == "pan", "split: a drag that starts on the book stays the book's over the notes")
    local n = #view.canvas.ops
    local x, y = v.area_x + 40, v.area_y + 60
    view:onGesture({ ges = "touch", pos = { x = x, y = y } })
    view:onIaTouch(nil, pos(x, y))
    for i = 1, 5 do view:onIaPan(nil, pos(x + i * 20, y + i)) end
    view:onIaPanRelease(nil, pos(x + 100, y + 5))
    view:flushPending()
    ok(#view.canvas.ops == n + 1 and #book.ui.got == 4, "split: a stroke on the notes draws there, the reader sees nothing")
    -- a contact that starts on the notes is the notes', even when it brings no
    -- touch first and the one before was the book's
    local got0 = #book.ui.got
    view:onGesture({ ges = "touch", pos = { x = 300, y = 200 } })
    view:onGesture({ ges = "tap", pos = { x = 300, y = 200 } })
    view:onGesture({ ges = "tap", pos = { x = v.area_x + 50, y = v.area_y + 50 } })
    ok(#book.ui.got == got0 + 2, "split: a tap on the notes right after one on the book is the notes'")
    -- the writing hand resting on the book (Reddit: words looked up while
    -- writing on a Scribe): kept from the reader while the pen is near, for the
    -- whole contact, as on the notes; the pen itself still works the book
    local pr0, rf0 = view.palm_reject, view._reject_finger
    view.palm_reject, view._reject_finger = true, true
    got0 = #book.ui.got
    view:onGesture({ ges = "touch", pos = { x = 300, y = 200 } })
    view._reject_finger = false   -- the pen lifts before the hold comes
    view:onGesture({ ges = "hold", pos = { x = 300, y = 200 } })
    view:onGesture({ ges = "hold_release", pos = { x = 300, y = 200 } })
    ok(#book.ui.got == got0, "split: a palm on the book while writing never reaches the reader")
    view._reject_finger = true
    view._pen_ui = { x0 = 300, y0 = 200, x = 300, y = 200 }
    view:onGesture({ ges = "touch", pos = { x = 300, y = 200 } })
    view:onGesture({ ges = "tap", pos = { x = 300, y = 200 } })
    ok(#book.ui.got == got0 + 2, "split: the pen tapping the book is the reader's")
    view._pen_ui, view._reject_finger = nil, false
    view:onGesture({ ges = "touch", pos = { x = 300, y = 200 } })
    view:onGesture({ ges = "tap", pos = { x = 300, y = 200 } })
    ok(#book.ui.got == got0 + 4, "split: with the pen away a finger on the book is the reader's")
    view.palm_reject, view._reject_finger = pr0, rf0
    -- page buttons turn the book
    view:onIaKeyFwd(); view:onIaKeyBack()
    ok(book.turns[1] == 1 and book.turns[2] == -1, "split: the page turn buttons turn the book's pages")
    -- under the book: the toolbar across the top of the notes, a landscape page
    -- shown whole, zoom and pan buttons
    local _bk, panel = view:splitRects()
    ok(view._vb_side == "top" and view._bar_y == panel.y and view._bar_x == panel.x,
        "split: under the book the toolbar runs across the top of the notes")
    ok(v.canvas_w > v.canvas_h and view.notebook.w == H and view.notebook.h == W,
        "split: a wide strip of notes gets a landscape page")
    ok(math.abs(v.zoom - v.area_w / v.canvas_w) < 1e-6, "split: the page is as wide as the notes' room")
    ok(math.abs(view.zoom_min - math.min(v.area_w / v.canvas_w, v.area_h / v.canvas_h)) < 1e-6,
        "split: zoom out goes down to the whole page")
    ok(not view:vbarHas("zoomin") and view:fabRect("zoom") and view:fabRect("pan")
        and require("ink/geom").inRect(view:fabRect("zoom").x, view:fabRect("zoom").y, { x = v.area_x, y = v.area_y, w = v.area_w, h = v.area_h }),
        "split: zoom and Pan float on the notes, as in the app, not in the toolbar")
    ok(view:vbarHas("settings"), "split: the toolbar has a settings button")
    ok(view:fabHit(view:fabRect("pan").x + 4, view:fabRect("pan").y + 4) == "pan", "split: the Pan button is hit there")
    local z0 = v.zoom
    view:zoomStep(1)
    ok(view.view.zoom > z0, "split: zoom in zooms the notes page")
    view:zoomStep(-1); view:zoomStep(-1); view:zoomStep(-1)
    ok(math.abs(view.view.zoom - view.zoom_min) < 1e-6, "split: zoom out shows the page whole")
    view:togglePan()
    ok(view.tool == "pan", "split: the pan button moves round the page")
    view:togglePan()
    -- the line between them: a hold, a drag, the lift
    local _b0, _p0, band = view:splitRects()
    local areas = #book.areas
    local got_line = #book.ui.got
    view:onGesture({ ges = "touch", pos = { x = 500, y = band.y + 2 } })
    view:onGesture({ ges = "hold", pos = { x = 500, y = band.y + 2 } })
    view.nowMs = function() return 1e9 end
    view:onGesture({ ges = "hold_pan", pos = { x = 500, y = math.floor(H * 0.35) } })
    ok(view._divider_frac ~= nil and view._divider_frac < 0.5, "split: dragging the line shows where it goes")
    view:onGesture({ ges = "hold_release", pos = { x = 500, y = math.floor(H * 0.35) } })
    local f = G_reader_settings.data.inkaway_notes_split_frac_bottom
    ok(f and f > 0.3 and f < 0.4 and #book.areas == areas + 1, "split: the lift gives the book that share (" .. tostring(f) .. ")")
    ok(#book.ui.got == got_line, "split: the line's touches are not the reader's")
    _b0, _p0, band = view:splitRects()
    view:onGesture({ ges = "touch", pos = { x = 500, y = band.y + 2 } })
    view:onGesture({ ges = "hold", pos = { x = 500, y = 5 } })
    view:onGesture({ ges = "hold_release", pos = { x = 500, y = 5 } })
    ok(G_reader_settings.data.inkaway_notes_split_frac_bottom == 0.25, "split: the book keeps a quarter at least")
    -- its settings: the gear in its toolbar
    view:openSplitSheet()
    ok(view._split_sheet ~= nil and view.split == "bottom", "split: the settings button opens its choices")
    ok(findIn(view._split_sheet, "This book's notes") and findIn(view._split_sheet, "Another notebook\u{2026}")
        and findIn(view._split_sheet, "More settings\u{2026}") and findIn(view._split_sheet, "Hidden"),
        "split: the notebook, the zoom and Pan buttons and the app's settings are there too")
    ok(hasText(view._split_sheet, "Book position") and hasText(view._split_sheet, "Toolbar position")
        and findIn(view._split_sheet, "Show notes in a window") and findIn(view._split_sheet, "Landscape"),
        "split: layout, toolbar, page and the window are offered")
    ok(hasText(view._split_sheet, "Shown with the book") and findIn(view._split_sheet, "Both"),
        "split: what is shown with the book is offered first")
    pressIn(view._split_sheet, "Equal sizes")
    ok(G_reader_settings.data.inkaway_notes_split_frac_bottom == nil
        and book.areas[#book.areas] == W .. "x" .. math.floor((H - view:dividerSize()) / 2), "split: Equal sizes")
    view:openSplitSheet()
    pressIn(view._split_sheet, "Left")   -- (Book position, the first row with it)
    local D = view:dividerSize()
    ok(view.split == "right" and book.areas[#book.areas] == math.floor((W - D) / 2) .. "x" .. H,
        "split: Book on the left lays the book out in the left half")
    ok(view.view.area_x >= W / 2 and view._vb_side == "left", "split: the notes on the right, their toolbar down the left")
    ok(view.view.canvas_w < view.view.canvas_h, "split: a tall half of notes gets a portrait page")
    ok(view.view.canvas_w * view.view.zoom <= view.view.area_w + 1, "split: never wider than its room")
    ok(G_reader_settings.data.inkaway_notes_split_frac_right == nil, "split: each layout keeps its own share")
    -- (the sheet has a Right for the notes' side too: the toolbar's chosen here)
    G_reader_settings.data.inkaway_notes_split_bar = "right"
    view:setSplit(view.split, true)
    ok(view._vb_side == "right" and view._bar_x + view._vb_thick == W, "split: the toolbar can go down the right")
    G_reader_settings.data.inkaway_notes_split_bar = nil
    -- the notes on the left, for the left-handed (Reddit): the book laid out
    -- in the right part and drawn there, its touches moved back to it
    view:openSplitSheet()
    ok(hasText(view._split_sheet, "Book position") and hasText(view._split_sheet, "Right"),
        "split: side by side offers the book on either side")
    view:closeSheet("_split_sheet")
    G_reader_settings.data.inkaway_notes_split_lr = "left"
    view:setSplit("left")
    local nw = W - math.floor((W - D) / 2) - D
    ok(view.split == "left" and book.areas[#book.areas] == math.floor((W - D) / 2) .. "x" .. H and book.x == nw + D,
        "split: notes on the left lay the book out in the right half, drawn there")
    ok(view.view.area_x + view.view.area_w <= nw and view._vb_side == "right",
        "split: the notes on the left, their toolbar next to the book")
    local gl = #book.ui.got
    view:onGesture({ ges = "touch", pos = { x = W - 50, y = 300 } })
    view:onGesture({ ges = "tap", pos = { x = W - 50, y = 300 } })
    ok(#book.ui.got == gl + 2 and book.ui.last_pos and book.ui.last_pos.x == W - 50 - book.x
        and book.ui.last_pos.y == 300, "split: a tap on the book reaches the reader where it is on its page")
    view:onGesture({ ges = "tap", pos = { x = 60, y = 300 } })
    ok(#book.ui.got == gl + 2, "split: a tap on the notes on the left is the notes'")
    local _bl, _pl, band_l = view:splitRects()
    ok(view:dividerHit({ x = band_l.x + 2, y = 400 }) and not view:dividerHit({ x = W - 50, y = 400 }),
        "split: the line between them is where the notes end")
    local fl = view:fracAt({ x = math.floor(W * 0.3), y = 400 })
    ok(fl > 0.65 and fl < 0.75, "split: dragging the line left gives the book more (" .. fl .. ")")
    -- Stacked and back: side by side comes back with the notes on the left
    view:setSplit("bottom")
    ok(book.x == 0, "split: stacked, the book is drawn at the left again")
    view:openSplitSheet()
    pressIn(view._split_sheet, "Right")   -- (Book position)
    ok(view.split == "left", "split: the book on the right puts the notes on the left")
    G_reader_settings.data.inkaway_notes_split_lr = nil
    view:setSplit("right")
    view:openSplitSheet()
    pressIn(view._split_sheet, "Landscape")
    ok(view.view.canvas_w > view.view.canvas_h, "split: the page can be turned landscape")
    G_reader_settings.data.inkaway_notes_split_bar = nil
    G_reader_settings.data.inkaway_notes_split_page = nil
    -- back in the window: the page the size of the screen again
    view:openSplitSheet()
    pressIn(view._split_sheet, "Show notes in a window")
    ok(view.split == nil and book.areas[#book.areas] == "full" and view.covers_fullscreen, "split: back in the window over the book")
    ok(view.view.canvas_w == W and view.view.canvas_h == H and view.notebook.w == W,
        "split: the page is the size of the screen again")
    ok(G_reader_settings.data.inkaway_notes_split == "right", "split: the layout is remembered for next time")
    -- any notebook of the library beside the book, not only its notes
    view:setSplit("bottom")
    local notes_path = view.doc_path
    local Notebook = require("ink/notebook")
    local Project = require("ink/project")
    local other = require("testenv").libraryDir() .. "/Course notes.inkaway"
    local onb = Notebook.new(W, H, { style = "grid" })
    onb.pages[1].title = "Lecture 1"
    Project.saveNotebook(onb, other)
    view:chooseOtherNotebook()
    ok(view._split_pick and findIn(view._split_pick, "Course notes"), "split: another notebook can be chosen from the library")
    pressIn(view._split_pick, "Course notes")
    ok(view.doc_path == other and view.other_path == other and book.split_nb == other,
        "split: it shows beside the book, remembered for this book")
    ok(view.split == "bottom" and view.view.canvas_w > view.view.canvas_h, "split: still beside the book, its page landscape")
    ok(book.linked ~= other, "split: it is not taken for the book's notes")
    view:useNotebook(nil)
    ok(view.doc_path ~= other and view.other_path == nil and book.split_nb == nil, "split: and back to the book's notes")
    view:useNotebook(other)
    -- closing beside the book puts the book back, and the page is saved the screen's size
    ok(view.view.canvas_w > view.view.canvas_h, "split: landscape again under the book")
    view:closeCanvas()
    ok(book.areas[#book.areas] == "full", "split: closing lays the book out over the whole screen again")
    ok(view.notebook == nil or view.notebook.w == W, "split: and keeps the page the screen's size")
    ok(book.linked ~= other, "split: closing with another notebook leaves the book's notes link alone")
    G_reader_settings.data.inkaway_notes_split = nil
    G_reader_settings.data.inkaway_notes_split_frac_bottom = nil
    UIManager.reset()
end

-- Book notes after their folder or notebook was renamed or moved in the library
-- (#54): each book finds its own notes where they went, new books' notes go into
-- the renamed folder, and nothing about the notes already there changes.
do
    local W, H = 1072, 1448
    Screen:setSize(W, H)
    local Storage = require("ink/storage")
    local function readAll(path)
        local f = io.open(path, "rb")
        if not f then return nil end
        local s = f:read("*a"); f:close(); return s
    end
    local function newBook(title, md5)
        local book = { info = { title = title, md5 = md5, key = 2, chapter = "Chapter Two" } }
        function book:notesInfo() return self.info end
        function book:notesPath() return self.linked end
        function book:setNotesPath(path) self.linked = path end
        return book
    end
    local function open(book)
        UIManager.reset()
        package.loaded["ink/view"] = nil
        package.loaded["ink/reader/notesview"] = nil
        local view = require("ink/reader/notesview"):new{ book = book }
        UIManager:show(view)
        return view
    end
    local function write(view)
        local v = view.view
        local x, y = v.area_x + 40, v.area_y + 60
        view:onIaTouch(nil, pos(x, y))
        for i = 1, 5 do view:onIaPan(nil, pos(x + i * 20, y + i)) end
        view:onIaPanRelease(nil, pos(x + 100, y + 5))
        view:flushPending()
    end
    local root = require("testenv").libraryDir()
    G_reader_settings.data.inkaway_booknotes_folder = nil
    os.execute("rm -rf '" .. root .. "/Book notes' '" .. root .. "/Reading notes' '" .. root .. "/Archive'")

    -- a book's notes, written and saved in Book notes
    local one = newBook("Moved Notes Book", "md5-one")
    local view = open(one)
    write(view)
    view:closeCanvas()
    local first = one.linked
    ok(first == root .. "/Book notes/Moved Notes Book.inkaway", "moved notes: saved in Book notes (" .. tostring(first) .. ")")
    local bytes = readAll(first)

    -- the folder renamed in the library, as its Rename does
    UIManager.reset()
    package.loaded["ink/view"] = nil
    local lib = require("ink/view"):new{}
    lib:promptRenameItem({ path = root .. "/Book notes", label = "Book notes", folder = true })
    local field = require("ui/widget/inputtext").last
    field.text = "Reading notes"
    field.enter_callback()
    lib:closeCanvas()
    local renamed = root .. "/Reading notes/Moved Notes Book.inkaway"
    ok(readAll(renamed) == bytes, "moved notes: the rename moved the notebook as it was")
    ok(G_reader_settings.data.inkaway_booknotes_folder == "Reading notes", "moved notes: the renamed folder is remembered")

    -- the book's notes open from where they went, unchanged, and stay linked there
    view = open(one)
    ok(view.doc_path == renamed and view.notebook and #view.notebook.pages[1].ops == 1,
        "moved notes: the book opens its own notes in the renamed folder")
    view:closeCanvas()
    ok(one.linked == renamed, "moved notes: and remembers where they are now")
    ok(readAll(renamed) == bytes, "moved notes: opening and closing them changed nothing in them")
    ok(not Storage.exists(root .. "/Book notes"), "moved notes: no new Book notes folder")

    -- a new book's notes go into the renamed folder
    local two = newBook("Second Book", "md5-two")
    view = open(two)
    write(view)
    view:closeCanvas()
    ok(two.linked == root .. "/Reading notes/Second Book.inkaway", "moved notes: a new book's notes go in the renamed folder (" .. tostring(two.linked) .. ")")
    ok(not Storage.exists(root .. "/Book notes"), "moved notes: still no new Book notes folder")

    -- the notebook moved somewhere else, by any means: found by its book
    os.execute("mkdir -p '" .. root .. "/Archive/2026'")
    local archived = root .. "/Archive/2026/Old notes.inkaway"
    os.rename(renamed, archived)
    view = open(one)
    ok(view.doc_path == archived, "moved notes: a notebook moved and renamed elsewhere is found by its book")
    view:closeCanvas()
    ok(readAll(archived) == bytes, "moved notes: and left as it was")

    -- another book of the same title whose notes are gone: it is not given this book's
    local other = newBook("Moved Notes Book", "md5-other")
    other.linked = root .. "/Reading notes/Gone.inkaway"
    view = open(other)
    ok(view.doc_path ~= archived, "moved notes: another book never takes this book's notes (" .. tostring(view.doc_path) .. ")")
    view:closeCanvas()
    ok(readAll(archived) == bytes, "moved notes: which stay as they were")

    -- notes put in the trash are not brought back from it
    os.execute("mkdir -p '" .. root .. "/.trash'")
    local trashed = root .. "/.trash/Second Book.inkaway"
    local two_bytes = readAll(two.linked)
    os.rename(two.linked, trashed)
    view = open(two)
    ok(view.doc_path ~= trashed, "moved notes: notes in the trash stay there")
    view:closeCanvas()
    ok(readAll(trashed) == two_bytes, "moved notes: untouched")

    G_reader_settings.data.inkaway_booknotes_folder = nil
    os.execute("rm -rf '" .. root .. "/Book notes' '" .. root .. "/Reading notes' '" .. root .. "/Archive' '" .. root .. "/.trash'")
end

-- a long press on a word (ink/reader/lookup.lua): handed to the reader as it is,
-- by a finger that does not draw, and called off by the pen
do
    local W, H = 1072, 1448
    Screen:setSize(W, H)
    UIManager.reset()
    package.loaded["ink/view"] = nil
    package.loaded["ink/reader/inkview"] = nil
    package.loaded["ink/reader/lookup"] = nil
    local ReaderInkView = require("ink/reader/inkview")
    local book = standInBook()
    local sent, cleared, at = {}, 0, "p1"
    local h = {}
    function h.clear() if h.hold_pos then cleared = cleared + 1 end; h.hold_pos = nil end
    function h.onHighlightSearch() end
    local clear = h.clear
    book.ui = book.ui or {}
    book.ui.highlight = h
    book.ui.handleEvent = function(_ui, ev)
        local g = ev.args and ev.args[1] or ev[1]
        sent[#sent + 1] = g.ges
        if g.ges == "hold" then h.hold_pos = { page = 1 }; h.selected_text = { text = "word" } end
    end
    function book:wordUnder(x, y) return y > 300 and y < 320 and x > 200 and x < 400 end
    function book:selectionBoxes(sel) return sel and { { x = 210, y = 300, w = 80, h = 20 } } or nil end
    function book:position() return at end
    function book:highlightsAt() return {} end
    local list = {}
    function book:hasHighlight(item) return list[item] end
    local view = ReaderInkView:new{ book = book }
    view:setTool("pen")
    view.palm_reject, view.finger_mode = true, "navigate"
    local clock = 100000
    view.nowMs = function() return clock end
    local function ges(kind, x, y) return { ges = kind, pos = { x = x, y = y } } end
    local function hold(x, y) view:onIaTouch(nil, ges("touch", x, y)); view:onIaHold(nil, ges("hold", x, y)) end
    local function press(x, y) sent = {}; hold(x, y); view:onIaHoldRel(nil, ges("hold_release", x, y)); return table.concat(sent, " ") end
    local before = #view.canvas.ops
    sent = {}
    hold(250, 310)
    ok(sent[1] == "hold" and view._hl_preview ~= nil, "long press: the reader gets it, the word is underlined")
    h.allow_hold_pan_corner_scroll = true
    view:onIaHoldPan(nil, ges("hold_pan", 1060, 1440))
    ok(sent[2] == "hold_pan" and h.allow_hold_pan_corner_scroll == false, "long press: a drag goes on, and never turns the page in a corner")
    view:onIaHoldRel(nil, ges("hold_release", 1060, 1440))
    ok(sent[3] == "hold_release", "long press: and its lift")
    h.clear(h)
    ok(view._hl_preview == nil, "long press: the popup closed, the underline goes")
    view:onIaTouch(nil, ges("touch", 700, 700))
    ok(h.clear == clear and view._lookup == nil, "long press: the reader's module left as it was")
    ok(#view.canvas.ops == before, "long press: no ink")
    ok(press(700, 700) == "", "long press: nothing where there is no word")
    view.finger_mode = "nothing"
    ok(press(250, 310) == "", "long press: not when fingers do nothing")
    view.finger_mode = "navigate"
    view:setSetting("inkaway_book_lookup", false)
    ok(press(250, 310) == "", "long press: not when turned off")
    view:setSetting("inkaway_book_lookup", true)
    view._stroke_at = clock - 500
    ok(press(250, 310) == "", "long press: not a hand put down right after a stroke")
    clock = clock + 5000
    ok(press(250, 310) == "hold hold_release", "long press: a while later it is")
    -- the pen while the finger is held
    sent = {}
    hold(250, 310)
    local n = cleared
    view._pen_state.down = true
    view:onIaHoldRel(nil, ges("hold_release", 250, 310))
    view._pen_state.down = false; view._reject_finger = false
    ok(#sent == 1 and cleared == n + 1 and view._lookup == nil and view._hl_preview == nil, "long press: the pen calls it off")
    -- a finger that draws, and the lasso there
    view.palm_reject = false
    ok(press(250, 310) == "", "long press: a finger that draws draws")
    view:flushPending()
    view:setTool("lasso")
    ok(press(250, 310) == "hold hold_release", "long press: with the lasso where fingers draw")
    view:setTool("pen"); view.palm_reject = true
    clock = clock + 5000
    -- a highlight made from the popup is one undo step; one taken away again is none
    press(250, 310)
    local item, steps = {}, #view.canvas.undo_stack
    list[item] = true
    view:lookupAnnotated({ item, nb_highlights_added = 1, index_modified = 1 })
    UIManager.fireScheduled()
    ok(#view.canvas.undo_stack == steps + 1, "long press: a highlight made there can be undone")
    -- the reader leaves the page from the popup: annotation mode closes; not for its own turns
    press(250, 310)
    view:lookupMoved()
    ok(view._lookup ~= nil and not view.closing, "long press: the page as it was leaves it open")
    at = "p2"
    local shut = false
    view.closeCanvas = function() shut = true end
    view:lookupMoved()
    UIManager.fireScheduled()
    ok(shut, "long press: gone elsewhere, annotation mode closes")
    view.closeCanvas = nil
    hold(250, 310)
    view:closeCanvas()
    view:onCloseWidget()
    ok(h.clear == clear and h.hold_pos == nil, "long press: closing calls it off")
end

-- the small note window (#135): its grip, the size kept, and a full page back in it
do
    local W, H = 1072, 1448
    Screen:setSize(W, H)
    UIManager.reset()
    G_reader_settings.data.inkaway_shortnote_size = nil
    local ShortNote = require("ink/reader/shortnote")
    local book = standInBook()
    book.ui = book.ui or {}
    local notes = {}
    function book:shortNote(dt) return notes[dt] end
    function book:setShortNote(dt, n) notes[dt] = n; return true end
    function book:linkHighlightNote() end
    local span
    local function open()
        local v = ShortNote:new{ book = book, highlight = { dt = "d1" }, anno = {} }
        v.palm_reject = true
        return v
    end
    ShortNote.highlightSpan = function() return span and span[1], span and span[2] end
    local function ges(kind, x, y) return { ges = kind, pos = { x = x, y = y } } end
    local function drag(v, x0, y0, x1, y1)
        v:gripGesture(ges("touch", x0, y0))
        v:gripGesture(ges("hold", x0, y0))
        v:gripGesture(ges("hold_pan", x1, y1))
        v:gripGesture(ges("hold_release", x1, y1))
    end
    span = { 200, 240 }
    local v = open()
    ok(v._panel.y >= 240 and not v._grip_top, "note window: under the highlight, its grip below")
    v.canvas:setOps({ { kind = "ink", width = 5, alpha = 255, pts = { 20, 20, 600, 60 } } })
    local p, g = v._panel, v._grip
    drag(v, W / 2, g.y + 5, W / 2, g.y + 205)
    ok(v._panel.h == p.h + 200 and v._panel.w == p.w and v._panel.y == p.y, "note window: dragged taller")
    ok(#v.canvas.ops == 1 and v.view.zoom == 1 and v.canvas.h == v.view.area_h, "note window: its ink as it was, the page as tall as the window")
    local kept = G_reader_settings.data.inkaway_shortnote_size
    ok(kept and kept.h and not kept.w, "note window: the height kept, the width left alone")
    p, g = v._panel, v._grip
    drag(v, g.x + g.w - 5, g.y + 5, g.x + g.w - 105, g.y + 5)
    ok(v._panel.w == p.w - 200 and v._panel.h == p.h, "note window: a corner makes it narrower, both sides alike")
    local w, h = v._panel.w, v._panel.h
    v._reject_finger = true; g = v._grip
    drag(v, W / 2, g.y + 5, W / 2, g.y - 100)
    v._reject_finger = false
    ok(v._panel.h == h, "note window: a resting hand does not drag it")
    -- dragged, swiped or tapped without a hold: nothing; held and let go: nothing either
    for _i, how in ipairs({ { "pan", "pan_release" }, { "swipe" }, { "tap" }, { "hold", "hold_release", still = true },
            { "hold", "hold_pan", "pinch" } }) do
        g = v._grip
        v:gripGesture(ges("touch", W / 2, g.y + 5))
        for _j, k in ipairs(how) do v:gripGesture(ges(k, W / 2, g.y + 5 + (how.still and 1 or 120))) end
        ok(v._panel.h == h and v._panel.w == w and not v._outline and not v._resize,
            "note window: not resized by " .. table.concat(how, ", "))
    end
    ok(not v:gripGesture(ges("touch", W / 2, v.view.area_y + 10)), "note window: a touch on the page is the page's")
    drag(v, g.x + 5, g.y + 5, g.x + 900, g.y - 900)
    local mw, mh = v:sizeLimits()
    ok(v._panel.w == mw and v._panel.h == mh and v.view.zoom < 1, "note window: no smaller than its tools, the ink fitted")
    v:saveDocument()
    ok(notes.d1 and notes.d1.sw == W, "note window: the ink kept at its real size, not the fitted one")
    v:closeCanvas(); v:onCloseWidget()
    G_reader_settings.data.inkaway_shortnote_size = { w = w / W, h = h / H }
    v = open()
    ok(math.abs(v._panel.w - w) <= 1 and math.abs(v._panel.h - h) <= 1 and v.view.zoom == 1, "note window: opens in the size kept")
    v:onCloseWidget()
    span = { 1200, 1240 }
    v = open()
    ok(v._grip_top and v._panel.y + v._panel.h <= 1200, "note window: over a low highlight, its grip on top")
    v:onCloseWidget()
    span = { 700, 740 }
    G_reader_settings.data.inkaway_shortnote_size = { h = 0.9 }
    v = open()
    ok(v._panel.y >= 740 or v._panel.y + v._panel.h <= 700, "note window: a tall one leaves the highlight in sight")
    v:onCloseWidget()
    G_reader_settings.data.inkaway_shortnote_size = nil
    package.loaded["ink/reader/shortnote"] = nil
end

-- ink on a dark card: inverted with it, each colour shows as it is, or lighter when too dark
do
    local Paint = require("ink/paint")
    local function seen(c) local d = Paint.darkInk(c); return { 255 - d[1], 255 - d[2], 255 - d[3] } end
    local o = seen({ 240, 150, 0 })
    ok(o[1] == 240 and o[2] == 150 and o[3] == 0, "dark ink: an orange as it is")
    local b = seen({ 30, 60, 170 })
    ok(b[3] > b[2] and b[2] > b[1] and b[3] > 170 and b[3] < 215, "dark ink: a navy a lighter blue")
    local k = Paint.darkInk({ 0, 0, 0 })
    ok(k[1] == 0 and k[2] == 0 and k[3] == 0, "dark ink: black left to invert")
end

-- the reader's highlights: the eraser takes away those it crosses, in the same
-- undo step as the ink it cuts, and a hold on one offers to remove it (#21, #32)
do
    local W, H = 1072, 1448
    Screen:setSize(W, H)
    UIManager.reset()
    package.loaded["ink/view"] = nil
    package.loaded["ink/reader/inkview"] = nil
    local ReaderInkView = require("ink/reader/inkview")
    local book = standInBook()
    local hl = { text = "the cylinder was artificial", drawer = "lighten" }
    -- a highlight across the first stroke's line (the stand-in reports it under
    -- anything between y 190 and 210)
    function book:highlightsAt(pts)
        if #pts == 2 then return (pts[2] >= 190 and pts[2] <= 210) and { hl } or {} end
        for i = 3, #pts - 1, 2 do   -- (along each segment, as Book:highlightsAt walks it)
            local y0, y1 = pts[i - 1], pts[i + 1]
            if math.min(y0, y1) <= 210 and math.max(y0, y1) >= 190 then return { hl } end
        end
        return {}
    end
    local view = ReaderInkView:new{ book = book }
    local v = view.view
    local function at(x, y) return { pos = { x = x, y = y } } end   -- (a canvas point is the screen point)
    local function drag(x0, y0, x1, y1)
        view:onIaTouch(nil, at(x0, y0))
        for i = 1, 10 do view:onIaPan(nil, at(x0 + (x1 - x0) * i / 10, y0 + (y1 - y0) * i / 10)) end
        view:onIaPanRelease(nil, at(x1, y1))
        view:flushPending()
    end
    -- the cutting eraser across the highlighted line: the stroke is cut, the highlight goes
    view:setTool("erase"); view.erase_whole = false
    local before = #view.canvas.ops
    drag(300, 150, 300, 250)
    ok(book.removed == 1, "highlight: the eraser takes away the highlight it crosses")
    ok(#view.canvas.ops == before + 1, "highlight: and cuts the stroke there, as before")
    view:undo()
    ok(book.restored == 1 and #view.canvas.ops == before, "highlight: one undo brings back both the highlight and the stroke")
    view:redo()
    ok(book.removed == 2 and #view.canvas.ops == before + 1, "highlight: redo takes both away again")
    view:undo()
    -- the eraser away from it: nothing happens to the highlight
    local removed = book.removed
    drag(600, 600, 700, 700)
    ok(book.removed == removed, "highlight: an eraser elsewhere leaves it")
    -- the whole-stroke eraser across the highlighted line: the stroke and the highlight, one step
    view.erase_whole = true
    before = #view.canvas.ops
    drag(300, 150, 300, 250)
    ok(book.removed == removed + 1 and #view.canvas.ops == before - 1, "highlight: the whole-stroke eraser takes the stroke and the highlight")
    local restored = book.restored
    view:undo()
    ok(#view.canvas.ops == before and book.restored == restored + 1, "highlight: one undo brings both back")
    -- a hold on a highlight offers to remove it (a navigating finger)
    view:setTool("pen")
    UIManager.shown = nil
    view:holdMenuAt({ x = 250, y = 205 })
    local box = UIManager.shown
    ok(box and box.text and box.text:find("Remove this highlight?", 1, true) and box.text:find("cylinder", 1, true),
        "highlight: a hold on it asks whether to remove it, quoting it")
    removed = book.removed
    if box and box.ok_callback then box.ok_callback() end
    ok(book.removed == removed + 1, "highlight: Remove takes it away")
    restored = book.restored
    view:undo()
    ok(book.restored == restored + 1, "highlight: and undo puts it back")
    UIManager.shown = nil
    view:holdMenuAt({ x = 250, y = 700 })
    ok(UIManager.shown == nil, "highlight: a hold on plain text asks nothing")
    -- the lasso's hold too
    view:setTool("lasso")
    view:selectAt({ x = 250, y = 205 })
    ok(UIManager.shown and UIManager.shown.text and UIManager.shown.text:find("Remove this highlight?", 1, true),
        "highlight: the lasso's hold on it asks too")
    UIManager.shown = nil
    view:closeCanvas()
end

-- the reader's page turn buttons turn the book's pages in annotation mode (#14)
do
    Screen:setSize(1072, 1448)
    UIManager.reset()
    package.loaded["ink/view"] = nil
    package.loaded["ink/reader/inkview"] = nil
    local hasKeys, group = Device.hasKeys, Device.input.group
    Device.hasKeys = function() return true end
    Device.input.group = { Back = { "Back" }, PgFwd = { "RPgFwd" }, PgBack = { "RPgBack" } }
    G_reader_settings.data.inkaway_gestures = nil
    local ReaderInkView = require("ink/reader/inkview")
    local book = standInBook()
    local turns = {}
    function book:turn(dir) turns[#turns + 1] = dir end
    local view = ReaderInkView:new{ book = book }
    ok(view.key_events and view.key_events.IaKeyFwd and view.key_events.IaKeyBack, "keys: annotation mode listens for the page turn buttons")
    ok(view:onIaKeyFwd() and turns[1] == 1, "keys: forward turns the book's page")
    ok(view:onIaKeyBack() and turns[2] == -1, "keys: back turns it back")
    view:closeCanvas()
    Device.hasKeys, Device.input.group = hasKeys, group
end

-- Make room (ink/reader/roomsui.lua): a second tap on the Lasso opens its sheet
-- with the Make room tool, the selection's menu offers Make room, and a change to
-- the rooms keeps the page's ink first and shows the page again.
do
    local W, H = 1072, 1448
    Screen:setSize(W, H)
    UIManager.reset()
    package.loaded["ink/view"] = nil
    package.loaded["ink/reader/inkview"] = nil
    local ReaderInkView = require("ink/reader/inkview")
    local book = standInBook()
    local rooms, page, pinned = {}, 7, false
    function book:canRoom() return self.can ~= false end
    function book:rooms() return rooms end
    function book:roomsShown() return true end
    function book:roomItems() return {} end
    function book:roomPage() return page end
    function book:currentPage() return self.at or 7 end
    function book:gotoPage(p) self.at = p end
    function book:pinnedFrom() return pinned end
    local view = ReaderInkView:new{ book = book }
    local lasso
    for _i, e in ipairs(view._toolbar_icons or {}) do if e.id == "lasso" then lasso = e.button end end
    ok(lasso ~= nil, "room: the book toolbar has the Lasso")
    lasso.callback()
    ok(view.tool == "lasso" and view._lasso_dialog == nil, "room: a first tap takes the lasso")
    lasso.callback()
    ok(view._lasso_dialog ~= nil and findButton(view._lasso_dialog, "Make room") ~= nil,
        "room: a second tap opens the Lasso's sheet with Make room")
    ok(findButton(view._lasso_dialog, "Show the rooms") == nil, "room: no rooms, no switch for them")
    view:closeSheet("_lasso_dialog")
    rooms[1] = { id = "r1", kind = "band", xp = "/p", h = 100 }
    view:openLassoMenu()
    ok(findButton(view._lasso_dialog, "Rooms in this book (1)") ~= nil, "room: with rooms, their list")
    view:closeSheet("_lasso_dialog")
    book.can = false
    view:openLassoMenu()
    ok(findButton(view._lasso_dialog, "Make room") == nil, "room: not offered where it cannot work (a PDF)")
    view:closeSheet("_lasso_dialog")
    book.can = nil
    -- the selection's menu
    view:selectOps({ 1 }, "lasso")
    view:openSelectionMenu()
    ok(findButton(view._sel_dialog, "Make room") ~= nil, "room: the selection's menu offers Make room")
    view:closeSelectionMenu()
    view:dropSelection()
    -- a change: the page's ink kept first, the room's page shown after
    local saved = book.saved
    view.canvas:placeOp({ kind = "ink", style = "solid", width = 4, alpha = 255, color = { 0, 0, 0 }, pts = { 300, 900, 500, 900 } })
    view:markDirty()
    page = 9
    local got = view:changeRooms(function(b) ok(b == book, "room: the change is given the book"); return { id = "r2" } end)
    ok(got and got.id == "r2" and book.saved > saved, "room: the page's ink is kept before the layout changes")
    ok(book.at == 9, "room: the room's page is shown")
    pinned = true
    local notices = 0
    local orig = view.showNotice
    view.showNotice = function() notices = notices + 1 end
    view:changeRooms(function() return { id = "r3" } end)
    ok(notices == 1, "room: a note when pinned items come after it")
    view.showNotice = orig
    local told
    local tell = view.tell
    view.tell = function(_self, text) told = text end
    view:changeRooms(function() return nil, "failed" end)
    ok(told ~= nil, "room: said so when the book's layout could not take it")
    view.tell = tell
    view:onCloseWidget()
end

-- The Lasso button as a group (ink/reader/roomsui.lua): a badge in its corner, a
-- hold for the Lasso or Make room, and the button keeps the one picked.
do
    Screen:setSize(1072, 1448)
    UIManager.reset()
    package.loaded["ink/view"] = nil
    package.loaded["ink/reader/inkview"] = nil
    local ReaderInkView = require("ink/reader/inkview")
    G_reader_settings.data.inkaway_lasso_group = nil
    local book = standInBook()
    function book:canRoom() return self.can ~= false end
    function book:rooms() return {} end
    function book:roomsShown() return true end
    local view = ReaderInkView:new{ book = book }
    local started = 0
    view.startRoomTool = function() started = started + 1 end
    local function lassoEntry()
        for _i, e in ipairs(view._toolbar_icons or {}) do if e.id == "lasso" then return e end end
    end
    local e = lassoEntry()
    ok(e and e.badge and e.path:find("lasso%.svg$"), "group: the Lasso button shows the lasso, with a badge")
    ok(e.button.hold_callback ~= nil, "group: and answers a hold")
    e.button.hold_callback()
    local sheet = view._lasso_group
    ok(sheet and findButton(sheet, "Lasso") and findButton(sheet, "Make room"), "group: a hold offers the Lasso and Make room")
    findButton(sheet, "Make room").callback()
    e = lassoEntry()
    ok(view._lasso_group == nil and started == 1, "group: Make room picked starts the room tool")
    ok(G_reader_settings.data.inkaway_lasso_group == "room" and e.path:find("room%.svg$") and e.badge,
        "group: and the button shows Make room now, still with its badge")
    e.button.callback()
    ok(started == 2 and view.tool ~= "lasso", "group: a tap on it starts the room tool again")
    e.button.hold_callback()
    findButton(view._lasso_group, "Lasso").callback()
    e = lassoEntry()
    ok(view.tool == "lasso" and e.path:find("lasso%.svg$") and G_reader_settings.data.inkaway_lasso_group == "lasso",
        "group: the Lasso picked takes the lasso, and the button shows it again")
    e.button.callback()
    ok(view._lasso_dialog ~= nil, "group: tapped again, the Lasso's sheet as before")
    view:closeSheet("_lasso_dialog")
    view:onCloseWidget()
    -- where no room can be made (a PDF): no badge, the plain Lasso even after Make room was picked
    G_reader_settings.data.inkaway_lasso_group = "room"
    UIManager.reset()
    book = standInBook()
    function book:canRoom() return false end
    view = ReaderInkView:new{ book = book }
    e = lassoEntry()
    ok(e and not e.badge and e.path:find("lasso%.svg$"), "group: no badge and the plain Lasso where rooms cannot be made")
    e.button.hold_callback()
    ok(view._lasso_group == nil and view.tool == "lasso", "group: there a hold just takes the lasso")
    view:onCloseWidget()
    G_reader_settings.data.inkaway_lasso_group = nil
end

-- Writing on the book beside its notes (Reddit): annotation mode keeps to the
-- book's part, its toolbar down the side of a narrow part, its exit back to
-- the notes; the shared tinted icons outlive it while another view is open.
do
    local W, H = 1072, 1448
    Screen:setSize(W, H)
    UIManager.reset()
    package.loaded["ink/view"] = nil
    package.loaded["ink/reader/inkview"] = nil
    local ReaderInkView = require("ink/reader/inkview")
    local wide = ReaderInkView:new{ book = standInBook(), bounds = { x = 0, y = 0, w = W, h = 700 }, covers_fullscreen = false }
    ok(wide.screen_w == W and wide.screen_h == 700 and wide.dimen.h == 700 and wide.view.canvas_h == 700,
        "beside the notes: the view is the book's part")
    local v = wide.view
    ok(v.area_y + v.area_h <= 700 and v.pan_x == v.area_x and v.pan_y == v.area_y,
        "beside the notes: the drawing area is in it, 1:1 with the screen")
    local exit
    for _i, e in ipairs(wide._toolbar_icons) do if e.id == "exit" then exit = e end end
    ok(exit and exit.path and exit.path:find("pdfpen") and exit.on,
        "beside the notes: the way back is the notes' write-on-the-book button, shown on")
    G_reader_settings.data.inkaway_book_toolbar_side = "top"
    local narrow = ReaderInkView:new{ book = standInBook(), bounds = { x = 0, y = 0, w = 520, h = H }, covers_fullscreen = false }
    ok(narrow._bar_side == "left", "beside the notes, narrow: the toolbar down the side, not squeezed across")
    G_reader_settings.data.inkaway_book_toolbar_side = nil
    -- the notes' toolbar next to the book (under it, along their top): the book's
    -- takes its place, as thick, and the book's page keeps clear of it
    local lent = ReaderInkView:new{ book = standInBook(), bounds = { x = 0, y = 0, w = W, h = 700 + 14 + 60 },
        page_rect = { x = 0, y = 0, w = W, h = 700 }, bar_side = "bottom", bar_thick = 60, covers_fullscreen = false }
    local lv = lent.view
    ok(lent._bar_y == 714 and lent._vb_thick == 60 and lv.area_y + lv.area_h <= 700 and lent:fabRect("bar") == nil,
        "beside the notes: one toolbar, in the notes' toolbar's place")
    lent:closeCanvas()
    -- (one closing leaves the other's tinted icons alone)
    local Accent = require("ink/accent")
    local freed = 0
    local real = Accent.free
    Accent.free = function() freed = freed + 1 end
    narrow:closeCanvas()
    ok(freed == 0, "a view closing keeps the icons another view still shows")
    wide:closeCanvas()
    Accent.free = real
end

-- Two pages set aside beside something (ink/reader/spreadpause.lua): Ink Away's
-- and the MuPDF plugin's, back after; a choice made meanwhile stands.
do
    local SpreadPause = require("ink/reader/spreadpause")
    local applied = {}
    local function fakeTwo(mode)
        return { mode = mode, apply = function(t, redo) applied[#applied + 1] = t.mode .. (redo and "!" or "") end }
    end
    local saved = {}
    local relaid = 0
    -- (as an instance of the plugin: its methods come from its class)
    local plugin = setmetatable({}, { __index = { save = function(_p, k, v) saved[k] = v end,
        relayout = function() relaid = relaid + 1 end } })
    local ui = { document = { _mupdftwopage_installed = true, configurable = { twopage = "on" } },
        doc_settings = { saveSetting = function(_d, k, v) saved[k] = v end } }
    ui.mupdftwopage = plugin
    local two = fakeTwo("always")
    local st = SpreadPause.pause(ui, two)
    ok(st and two.mode == "off" and ui.document.configurable.twopage == "off" and relaid == 1,
        "two pages: both set aside beside something")
    SpreadPause.save(ui, st)
    ok(saved.kopt_twopage == "on", "two pages: the book's choice is saved meanwhile, not off")
    SpreadPause.resume(ui, two, st)
    ok(two.mode == "always" and ui.document.configurable.twopage == "on" and relaid == 2,
        "two pages: both back after")
    ok(rawget(plugin, "save") == nil, "two pages: the plugin's own save put back")
    -- chosen meanwhile: kept
    st = SpreadPause.pause(ui, two)
    two.mode = "off"; two._paused = nil              -- (as TwoPage:setMode does)
    plugin:save("kopt_twopage", "off")                -- (as the plugin does when the reader picks)
    SpreadPause.save(ui, st)
    ok(saved.kopt_twopage == "off", "two pages: a choice made meanwhile is what is saved")
    SpreadPause.resume(ui, two, st)
    ok(two.mode == "off" and ui.document.configurable.twopage == "off", "two pages: a choice made meanwhile stands")
    ok(SpreadPause.pause({ document = {} }, fakeTwo("off")) == nil, "two pages: nothing to set aside on one page")
end

-- A document beside the book (ink/reader/docpane.lua): its part and the notes'
-- never overlap, side by side in a wide part and one above the other in a tall one.
do
    local DocPane = require("ink/reader/docpane")
    local function apart(a, b)
        return a.x + a.w <= b.x or b.x + b.w <= a.x or a.y + a.h <= b.y or b.y + b.h <= a.y
    end
    for _i, other in ipairs({ { x = 0, y = 740, w = 1072, h = 708 }, { x = 549, y = 0, w = 523, h = 1448 },
            { x = 0, y = 0, w = 523, h = 1448 } }) do
        local self = setmetatable({ _side_mode = "both", _side_doc = {} }, { __index = DocPane })
        local d, n, g = DocPane.sideRects(self, other)
        local wide = other.w > other.h
        ok(d and n and g and apart(d, n), "document beside the book: its part and the notes' apart")
        ok(d.x >= other.x and n.x + n.w <= other.x + other.w and d.y >= other.y and n.y + n.h <= other.y + other.h,
            "document beside the book: both inside the part beside the book")
        ok(wide and (d.y == n.y and d.x < n.x) or (not wide and d.x == n.x and d.y < n.y),
            "document beside the book: side by side when wide, stacked when tall")
        self._side_mode = "doc"
        local d2, n2 = DocPane.sideRects(self, other)
        ok(d2 == other and n2 == nil, "a document alone takes the whole part")
        self._side_mode = "notes"
        local d3, n3 = DocPane.sideRects(self, other)
        ok(d3 == nil and n3 == other, "the notes alone take the whole part")
    end
end

-- The document's pages (ink/reader/sidedoc.lua), against a stand-in document: a
-- page fitted whole or by width, turned down a tall page first, kept in range.
do
    local SideDoc = require("ink/reader/sidedoc")
    local doc = { getPageCount = function() return 3 end,
        getNativePageDimensions = function() return { w = 600, h = 800 } end }
    local d = setmetatable({ doc = doc, w = 300, h = 300, page = 1, y = 0, fit = SideDoc.FIT_PAGE }, SideDoc)
    local v = d:pageView()
    ok(v.w <= 300 and v.h <= 300 and v.h == 300, "side document: a whole page fits its part")
    ok(d:turn(1) and d.page == 2 and d:turn(1) and d.page == 3 and not d:turn(1), "side document: turns, and stops at the end")
    d:setFit(SideDoc.FIT_WIDTH)
    v = d:pageView()
    ok(v.w == 300 and v.h == 400, "side document: as wide as its part")
    d.page = 1
    ok(d:turn(1) and d.page == 1 and d.y > 0, "side document: down a tall page before the next")
    ok(d:turn(1) and d.page == 2 and d.y == 0, "side document: then the next page, from its top")
    ok(d:turn(-1) and d.page == 1 and d.y > 0, "side document: back to the bottom of the page before")
    ok(not d:gotoPage(1) and d:gotoPage(99) and d.page == 3, "side document: a page out of range goes to the last")
    ok(not d:changeFont(2), "side document: no letter size on a fixed page")
end

print(("readerview: %d checks, %d failures"):format(checks, failures))
os.exit(failures == 0 and 0 or 1)
