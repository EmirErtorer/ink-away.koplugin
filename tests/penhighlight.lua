-- Highlighting while reading with the pen's button (ink/reader/penhighlight.lua),
-- through KOReader's REAL Input and GestureDetector (tests/scribe/harness.lua):
-- on a Kobo pen (side button BTN_STYLUS2, eraser end BTN_STYLUS) and a Kindle
-- Scribe pen (side buttons BTN_STYLUS and BTN_STYLUS2, rear eraser a tool of its
-- own), a stroke with the Highlighter's button held is taken and made a
-- highlight; every other frame goes on (to the callback that had the pen
-- before, and to KOReader as a touch); and the pen goes back as it detaches.
--   luajit tests/penhighlight.lua      (KO_SRC: a KOReader checkout, see tests/README.md)
local H = dofile("tests/scribe/harness.lua")
local panel, pen, C = H.panel, H.pen, H.C
local K = C.EV_KEY
local UIManager = H.UIManager
local Actions = require("ink/actions")
local PenHighlight = require("ink/reader/penhighlight")

local checks, failures = 0, 0
local function ok(cond, what)
    checks = checks + 1
    if not cond then failures = failures + 1; print("FAIL: " .. what) end
end

-- A world with the book open and nothing of Ink Away over it: the reader on
-- top, another plugin's callback holding the pen before ours.
local function world(kobo)
    local w = H.newWorld({ kobo = kobo })
    w.view:onCloseWidget()
    w.input.stylus_callback = nil
    UIManager._window_stack = {}
    local ui = { name = "ReaderUI" }
    UIManager:show(ui)
    local book = { ui = ui, made = {} }
    function book:highlight(op) self.made[#self.made + 1] = op; return { text = "words" } end
    book.erased = {}
    function book:eraseAlong(pts, r) self.erased[#self.erased + 1] = { pts = pts, r = r }; return 1 end
    local other = { frames = 0 }
    w.input:registerStylusCallback(function() other.frames = other.frames + 1; return false end)
    other.cb = w.input.stylus_callback
    local ph = PenHighlight.new(book, w.input)
    ok(ph:attach(), (kobo and "kobo" or "scribe") .. ": it watches the pen while reading")
    return w, ph, book, other, ui
end

local tid = 300
local function button(w, fd, code, on) w.frame(fd, { { K, code, on and 1 or 0 } }, 5, "button", w.phys) end
local function kStroke(w, y, code)
    if code then button(w, H.PANEL_FD, code, true) end
    tid = tid + 1
    panel.down(w, 0, tid, 150, y, 1, 300)
    for i = 1, 10 do panel.move(w, { { 0, 150 + i * 30, y + (i % 2) } }, 10) end
    panel.up(w, 0, 10)
    if code then button(w, H.PANEL_FD, code, false) end
    H.tick(w, 400)
end
local function sStroke(w, y, code, rubber)
    if code then button(w, H.PEN_FD, code, true) end
    if rubber then
        w.frame(H.PEN_FD, { { K, C.BTN_TOOL_RUBBER, 1 }, { C.EV_ABS, C.ABS_X, 150 }, { C.EV_ABS, C.ABS_Y, y } }, 300, "rubber-enter", "hover")
        w.frame(H.PEN_FD, { { K, C.BTN_TOUCH, 1 }, { C.EV_ABS, C.ABS_X, 150 }, { C.EV_ABS, C.ABS_Y, y }, { C.EV_ABS, C.ABS_PRESSURE, 900 } }, 10, "rubber-touch", "touch")
    else
        pen.enterTouch(w, 150, y, 300)
    end
    for i = 1, 10 do pen.move(w, 150 + i * 30, y, 10) end
    if rubber then
        w.frame(H.PEN_FD, { { K, C.BTN_TOUCH, 0 }, { K, C.BTN_TOOL_RUBBER, 0 }, { C.EV_ABS, C.ABS_PRESSURE, 0 } }, 10, "rubber-out", "idle")
    else
        pen.liftLeave(w, 10)
    end
    if code then button(w, H.PEN_FD, code, false) end
    H.tick(w, 400)
end

-- A stroke with the side button held from (x0, y0) to (x1, y1), in `n` steps.
local function pathStroke(w, kobo, code, x0, y0, x1, y1, n)
    n = n or 12
    if kobo then
        button(w, H.PANEL_FD, code, true)
        tid = tid + 1
        panel.down(w, 0, tid, x0, y0, 1, 300)
        for i = 1, n do panel.move(w, { { 0, x0 + (x1 - x0) * i / n, y0 + (y1 - y0) * i / n } }, 10) end
        panel.up(w, 0, 10)
        button(w, H.PANEL_FD, code, false)
    else
        button(w, H.PEN_FD, code, true)
        pen.enterTouch(w, x0, y0, 300)
        for i = 1, n do pen.move(w, x0 + (x1 - x0) * i / n, y0 + (y1 - y0) * i / n, 10) end
        pen.liftLeave(w, 10)
        button(w, H.PEN_FD, code, false)
    end
    H.tick(w, 400)
end

-- One touch with the side button held through the points {x, y, ...}; `drops`:
-- step numbers where the contact leaves the glass for one frame (10 ms) and
-- comes back where it was, as a pen moved slowly and lightly can.
local function touchPath(w, kobo, code, pts, drops)
    local dropAt = {}
    for _i, d in ipairs(drops or {}) do dropAt[d] = true end
    button(w, kobo and H.PANEL_FD or H.PEN_FD, code, true)
    if kobo then tid = tid + 1; panel.down(w, 0, tid, pts[1], pts[2], 1, 300)
    else pen.enterTouch(w, pts[1], pts[2], 300) end
    for i = 3, #pts - 1, 2 do
        local step = (i - 1) / 2
        if dropAt[step] then
            if kobo then
                panel.up(w, 0, 10)
                tid = tid + 1
                panel.down(w, 0, tid, pts[i], pts[i + 1], 1, 10)
            else
                pen.lift(w, 10)
                pen.touch(w, pts[i], pts[i + 1], 10)
            end
        elseif kobo then panel.move(w, { { 0, pts[i], pts[i + 1] } }, 10)
        else pen.move(w, pts[i], pts[i + 1], 10) end
    end
    if kobo then panel.up(w, 0, 10) else pen.liftLeave(w, 10) end
    button(w, kobo and H.PANEL_FD or H.PEN_FD, code, false)
    H.tick(w, 400)
end
local function line(x0, y0, x1, y1, n, out)
    out = out or {}
    for i = (#out > 0 and 1 or 0), n do
        out[#out + 1] = math.floor(x0 + (x1 - x0) * i / n)
        out[#out + 1] = math.floor(y0 + (y1 - y0) * i / n)
    end
    return out
end

for _, kobo in ipairs({ true, false }) do
    local tag = kobo and "kobo" or "scribe"
    local w, ph, book, other, ui = world(kobo)
    local stroke = kobo and kStroke or sStroke
    local SIDE = kobo and C.BTN_STYLUS2 or C.BTN_STYLUS
    -- the pen alone: nothing taken, it goes on to the other plugin and KOReader
    local g0, f0 = #w.gestures, other.frames
    stroke(w, 400)
    ok(#book.made == 0, tag .. ": the pen alone makes no highlight")
    ok(other.frames > f0, tag .. ": its frames go on to what had the pen before")
    ok(#w.gestures > g0, tag .. ": and on to KOReader as a touch (page turns, selection)")
    -- the side button held: one highlight, and nothing reaches KOReader
    g0, f0 = #w.gestures, other.frames
    stroke(w, 600, SIDE)
    ok(#book.made == 1, tag .. ": with the side button held the stroke becomes a highlight (" .. #book.made .. ")")
    local op = book.made[1]
    ok(op and op.style == "highlighter" and #op.pts >= 8 and (op.width or 0) > 0,
        tag .. ": from the stroke's points, with the highlighter's width")
    local ys = true
    for i = 2, #(op and op.pts or {}), 2 do if math.abs(op.pts[i] - 600) > 4 then ys = false end end
    ok(ys, tag .. ": where the pen went on the screen")
    ok(#w.gestures == g0, tag .. ": KOReader saw none of it (no page turn, no selection)")
    ok(other.frames == f0, tag .. ": nor did the other plugin")
    ok(ph.stroke == nil, tag .. ": the stroke ended at the lift")
    -- the eraser end, set to erase: it erases along its path (#59), and
    -- nothing reaches KOReader
    g0 = #w.gestures
    if kobo then stroke(w, 800, C.BTN_STYLUS) else stroke(w, 800, nil, true) end
    local e = book.erased[1]
    ok(#book.made == 1 and #book.erased == 1 and #w.gestures == g0,
        tag .. ": the eraser end erases while reading, and is no highlight or touch")
    ys = e and #e.pts >= 8 and e.r > 0
    for i = 2, #(e and e.pts or {}), 2 do if math.abs(e.pts[i] - 800) > 4 then ys = false end end
    ok(ys, tag .. ": along where the eraser end went")
    -- with erasing switched off it is left alone, as before
    PenHighlight.setEraseEnabled(false)
    g0 = #w.gestures
    if kobo then stroke(w, 820, C.BTN_STYLUS) else stroke(w, 820, nil, true) end
    ok(#book.erased == 1 and #w.gestures > g0, tag .. ": switched off, the eraser end is left alone while reading")
    PenHighlight.setEraseEnabled(true)
    -- set to the Highlighter, the eraser end highlights too
    local b = Actions.load(function(k) return G_reader_settings:readSetting(k) end)
    Actions.set(b, "pen_eraser", "highlighter")
    Actions.save(b, function(k, v) G_reader_settings:saveSetting(k, v) end)
    if kobo then stroke(w, 800, C.BTN_STYLUS) else stroke(w, 800, nil, true) end
    ok(#book.made == 2, tag .. ": set to the Highlighter, the eraser end highlights")
    Actions.reset(b); Actions.save(b, function(k, v) G_reader_settings:saveSetting(k, v) end)
    -- (Kobo) a palm the panel numbers as the eraser, on another slot while the
    -- eraser end is held, starts nothing once the pen's slot is known
    if kobo then
        local n0 = #book.made
        Actions.set(b, "pen_eraser", "highlighter")
        Actions.save(b, function(k, v) G_reader_settings:saveSetting(k, v) end)
        button(w, H.PANEL_FD, C.BTN_STYLUS, true)
        tid = tid + 1
        panel.down(w, 3, tid, 500, 900, 2, 300)
        for i = 1, 6 do panel.move(w, { { 3, 500 + i * 10, 900 } }, 10) end
        panel.up(w, 3, 10)
        button(w, H.PANEL_FD, C.BTN_STYLUS, false)
        H.tick(w, 400)
        ok(#book.made == n0 and ph.stroke == nil, tag .. ": a palm numbered as the eraser starts no highlight")
        Actions.reset(b); Actions.save(b, function(k, v) G_reader_settings:saveSetting(k, v) end)
    end
    -- #60: a highlight along the last line into the bottom right corner turns
    -- the page; the next stroke, starting on the new page's first line, ends it
    do
        local n0 = #book.made
        book.page, book.turns = 1, {}
        local LAST_Y, FIRST_Y = 1340, 120
        function book:canCarryHighlight() return true end
        function book:carryAtCorner(op, dir, earlier)
            -- (the real one: only from along the last line, see tests/hlcarry.lua)
            local ys = 0
            for i = 2, #op.pts, 2 do if math.abs(op.pts[i] - LAST_Y) < 20 then ys = ys + 1 end end
            if ys < 3 then return nil end
            local sels = {}
            for i, e in ipairs(earlier or {}) do sels[i] = e end
            sels[#sels + 1] = { pos0 = "a" .. self.page, pos1 = "b" .. self.page }
            self.turns[#self.turns + 1] = dir
            self.page = self.page + dir
            return { dir = dir, page = self.page, sels = sels }
        end
        function book:continuesCarry(c, op) return c.page == self.page and math.abs(op.pts[2] - FIRST_Y) < 20 end
        function book:finishCarry(c) return self:highlight({ pts = {} }, c.sels) end
        function book:highlight(op, earlier)
            self.made[#self.made + 1] = op
            op.earlier = earlier
            return { text = "words" }
        end
        g0 = #w.gestures
        pathStroke(w, kobo, SIDE, 500, LAST_Y, 1040, LAST_Y + 5)
        ok(book.turns[1] == 1 and book.page == 2, tag .. ": along the last line into the corner turns the page")
        ok(#book.made == n0 and ph.carry ~= nil, tag .. ": the highlight waits for its end on the next page")
        ok(#w.gestures == g0, tag .. ": and KOReader saw none of it")
        pathStroke(w, kobo, SIDE, 150, FIRST_Y, 600, FIRST_Y + 2)
        local op = book.made[n0 + 1]
        ok(#book.made == n0 + 1 and op and op.earlier and op.earlier[1].pos0 == "a1" and #op.pts >= 8,
            tag .. ": the next stroke, on the first line, ends the same highlight")
        ok(ph.carry == nil and #book.turns == 1, tag .. ": once")
        -- with no next stroke, the first page's words are the highlight
        pathStroke(w, kobo, SIDE, 500, LAST_Y, 1040, LAST_Y + 5)
        ok(#book.turns == 2 and ph.carry ~= nil, tag .. ": a second carry")
        H.tick(w, 21000)
        op = book.made[n0 + 2]
        ok(op and op.earlier and op.earlier[1].pos0 == "a2" and #op.pts == 0 and ph.carry == nil,
            tag .. ": without an end it highlights what the first page had")
        -- a next stroke elsewhere on the page: the carried words alone, then a highlight of its own
        pathStroke(w, kobo, SIDE, 500, LAST_Y, 1040, LAST_Y + 5)
        local n1 = #book.made
        pathStroke(w, kobo, SIDE, 150, 700, 600, 702)
        ok(#book.made == n1 + 2 and book.made[n1 + 1].earlier and book.made[n1 + 2].earlier == nil,
            tag .. ": a stroke not on the first line takes nothing of the page between")
        -- a stroke down the page into the corner (not along the last line) turns nothing
        local t0 = #book.turns
        pathStroke(w, kobo, SIDE, 500, 900, 1040, 1345)
        ok(#book.turns == t0, tag .. ": a stroke down the page into the corner turns nothing")
        -- a stroke started in the corner highlights there, no turn
        pathStroke(w, kobo, SIDE, 960, 1300, 1050, 1305, 6)
        ok(#book.turns == t0, tag .. ": a stroke started in the corner turns nothing")
        -- the eraser after a carry leaves it as it was
        pathStroke(w, kobo, SIDE, 500, LAST_Y, 1040, LAST_Y + 5)
        ok(ph.carry ~= nil, tag .. ": carried again")
        if kobo then stroke(w, 800, C.BTN_STYLUS) else stroke(w, 800, nil, true) end
        ok(ph.carry == nil and book.made[#book.made].earlier ~= nil, tag .. ": the eraser ends it with the first page's words")
        -- #109: the touch that turned the page goes on over the new page, and
        -- the highlight ends at the word where it lifts (no second stroke)
        function book:carryRunTo(c, _x, y)
            if c.page ~= self.page then return nil end
            return { pos0 = "top" .. self.page, pos1 = "y" .. math.floor(y / 100) }
        end
        function book:finishCarryWith(c, run)
            local sels = {}
            for i, e in ipairs(c.sels) do sels[i] = e end
            sels[#sels + 1] = run
            return self:highlight({ pts = {} }, sels)
        end
        local n3, t3 = #book.made, #book.turns
        local pts = line(500, LAST_Y, 1040, LAST_Y + 5, 12)
        line(1040, LAST_Y + 5, 400, 320, 14, pts)
        touchPath(w, kobo, SIDE, pts)
        op = book.made[n3 + 1]
        ok(#book.turns == t3 + 1 and #book.made == n3 + 1, tag .. ": #109 one touch over the turn makes one highlight")
        ok(op and op.earlier and op.earlier[1].pos0 ~= nil and op.earlier[#op.earlier].pos1 == "y3",
            tag .. ": #109 from the first page to where the pen lifted on the new one")
        ok(ph.carry == nil, tag .. ": #109 nothing is left waiting for a next stroke")
        -- lifted in the corner: it still waits for the next stroke, as before
        pts = line(500, LAST_Y, 1040, LAST_Y + 5, 12)
        touchPath(w, kobo, SIDE, pts)
        ok(ph.carry ~= nil, tag .. ": #109 a touch lifted in the corner leaves it for the next stroke")
        H.tick(w, 21000)
        book.carryRunTo, book.finishCarryWith = nil, nil
        book.canCarryHighlight, book.carryAtCorner, book.continuesCarry, book.finishCarry = nil, nil, nil, nil
    end
    -- a slow stroke whose contact drops for a frame twice is still one highlight,
    -- not three pieces a word apart (Reddit, Kindle Scribe)
    do
        local n0 = #book.made
        touchPath(w, kobo, SIDE, line(150, 800, 900, 802, 30), { 10, 20 })
        ok(#book.made == n0 + 1 and #book.made[n0 + 1].pts >= 40,
            tag .. ": contact drops mid-stroke make one highlight (" .. (#book.made - n0) .. ")")
        -- a real lift and a stroke elsewhere are two highlights
        touchPath(w, kobo, SIDE, line(150, 900, 600, 902, 10))
        touchPath(w, kobo, SIDE, line(150, 1100, 600, 1102, 10))
        ok(#book.made == n0 + 3, tag .. ": two strokes apart are two highlights")
    end
    -- with a menu over the page the button does nothing of ours
    local menu = { name = "menu" }
    UIManager:show(menu)
    local made_menu = #book.made
    stroke(w, 600, SIDE)
    ok(#book.made == made_menu, tag .. ": with a menu over the page nothing is highlighted")
    UIManager:close(menu)
    -- turned off: detached, the pen back with the other plugin
    ph:detach()
    ok(w.input.stylus_callback == other.cb, tag .. ": detached, the pen is back with what had it")
    stroke(w, 600, SIDE)
    ok(#book.made == made_menu, tag .. ": and the button highlights nothing")
    -- attached again; a plugin that takes the pen since keeps it at the detach
    ok(ph:attach() and w.input.stylus_callback == ph.cb, tag .. ": attached again")
    local later = function() return false end
    w.input:registerStylusCallback(later)
    ph:detach()
    ok(w.input.stylus_callback == later, tag .. ": a callback registered since is left in place")
    -- off in the settings: it does not attach at all, unless erasing is still on
    PenHighlight.setEnabled(false)
    ok(PenHighlight.new(book, w.input):attach(), tag .. ": highlighting off, it still watches the pen to erase")
    w.input:unregisterStylusCallback()
    PenHighlight.setEraseEnabled(false)
    ok(not PenHighlight.new(book, w.input):attach(), tag .. ": both turned off, it does not watch the pen")
    PenHighlight.setEraseEnabled(true)
    PenHighlight.setEnabled(true)
end

-- #109: with the underline off, nothing but the lift draws the page again, and
-- it must cover the whole highlight, not only where the line went (it left the
-- rest of a three-line highlight undrawn until the page was turned)
for _, kobo in ipairs({ true, false }) do
    local tag = kobo and "kobo" or "scribe"
    for _i, under in ipairs({ false, true }) do
        local w, ph, book, _other, ui = world(kobo)
        G_reader_settings:saveSetting("inkaway_hl_preview", under)
        local stroke = kobo and kStroke or sStroke
        local SIDE = kobo and C.BTN_STYLUS2 or C.BTN_STYLUS
        -- the reader's boxes for it: the end of the line above the stroke, the
        -- stroke's whole line, the start of the line below
        local lines = { { x = 520, y = 560, w = 480, h = 30 }, { x = 20, y = 595, w = 980, h = 30 },
            { x = 20, y = 630, w = 260, h = 30 } }
        ui.document = { getScreenBoxesFromPositions = function(_d, p0, p1)
            return (p0 == "a" and p1 == "b") and lines or {} end }
        function book:highlight(op) self.made[#self.made + 1] = op; return { text = "words", pos0 = "a", pos1 = "b" } end
        local dirty = {}
        local setDirty = UIManager.setDirty
        UIManager.setDirty = function(um, wdg, mode, r)
            if wdg == ui and r then dirty[#dirty + 1] = { x0 = r.x, y0 = r.y, x1 = r.x + r.w, y1 = r.y + r.h } end
            return setDirty(um, wdg, mode, r)
        end
        stroke(w, 610, SIDE)
        UIManager.setDirty = setDirty
        local covered = #book.made == 1
        for _j, l in ipairs(lines) do
            for _k, pt in ipairs({ { l.x + 2, l.y + 2 }, { l.x + l.w - 2, l.y + l.h - 2 } }) do
                local hit = false
                for _m, d in ipairs(dirty) do
                    if pt[1] >= d.x0 and pt[1] <= d.x1 and pt[2] >= d.y0 and pt[2] <= d.y1 then hit = true end
                end
                covered = covered and hit
            end
        end
        ok(covered, ("%s, underline %s: the whole new highlight is drawn again at the lift"):format(tag, under and "on" or "off"))
        ph:detach()
    end
end
G_reader_settings:saveSetting("inkaway_hl_preview", nil)

print(("penhighlight: %d checks, %d failures"):format(checks, failures))
os.exit(failures == 0 and 0 or 1)
