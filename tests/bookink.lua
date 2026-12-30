-- Ink on books (ink/reader/place.lua, ink/reader/bookink.lua): anchored to a
-- word in a reflowing book it follows the word to a new layout; anchored to a
-- page in a fixed-page book it follows the zoom; and it is kept in the book's
-- own folder.
--   luajit tests/bookink.lua
package.path = "./?.lua;./tests/mock/?.lua;" .. package.path
local Place = require("ink/reader/place")
local BookInk = require("ink/reader/bookink")

local checks, failures = 0, 0
local function ok(cond, what)
    checks = checks + 1
    if not cond then failures = failures + 1; print("FAIL: " .. what) end
end
local function bbox(op)
    local x0, y0 = math.huge, math.huge
    for i = 1, #op.pts, 2 do x0 = math.min(x0, op.pts[i]); y0 = math.min(y0, op.pts[i + 1]) end
    return x0 - op.width / 2 - 1, y0 - op.width / 2 - 1
end

-- A stand-in reflowing book: words at known boxes on known pages, which a
-- "relayout" moves.
local function rollingDoc()
    local d = { kind = "rolling", page = 3, words = {} }
    d.words["w1"] = { xp1 = "w1e", page = 3, box = { x = 100, y = 200, w = 60, h = 20 } }
    d.words["w2"] = { xp1 = "w2e", page = 3, box = { x = 300, y = 400, w = 80, h = 20 } }
    function d:wordAt(x, y)
        for xp, w in pairs(self.words) do
            local b = w.box
            if w.page == self.page and x >= b.x and x < b.x + b.w and y >= b.y and y < b.y + b.h then
                return { xp0 = xp, xp1 = w.xp1, box = b }
            end
        end
    end
    function d:nearestWord(x, y)
        local best, bd
        for xp, w in pairs(self.words) do
            if w.page == self.page then
                local dd = math.abs(w.box.x - x) + math.abs(w.box.y - y)
                if not bd or dd < bd then best, bd = { xp0 = xp, xp1 = w.xp1, box = w.box }, dd end
            end
        end
        return best
    end
    function d:pageTop() return "top" .. self.page end
    function d:pageOf(xp)
        if self.words[xp] then return self.words[xp].page end
        return tonumber(xp:match("^top(%d+)$"))
    end
    function d:boxOf(xp0)
        local w = self.words[xp0]
        if w and w.page == self.page then return w.box end
    end
    return d
end

-- ---- a stroke under a word follows it to a new layout ---------------------------
do
    local doc = rollingDoc()
    local stroke = { kind = "ink", style = "solid", width = 4, alpha = 255, pts = { 100, 222, 160, 222 } }
    local item = Place.anchor(stroke, doc)
    ok(item and item.a.xp0 == "w1", "rolling: an underline anchors to the word above it")
    local back = Place.place(item, doc)
    local x0, y0 = bbox(back)
    local ox, oy = bbox(stroke)
    ok(math.abs(x0 - ox) < 1 and math.abs(y0 - oy) < 1, "rolling: placed back where it was drawn")
    -- the book is laid out again with a bigger font: the word moves to page 4
    doc.words.w1.page, doc.words.w1.box = 4, { x = 40, y = 520, w = 90, h = 30 }
    ok(Place.pageOf(item, doc) == 4, "rolling: it now belongs to page 4")
    doc.page = 3
    ok(Place.place(item, doc) == nil, "rolling: not shown on page 3 any more")
    doc.page = 4
    local moved = Place.place(item, doc)
    local mx, my = bbox(moved)
    -- (an underline keeps its distance from the bottom of its word: 20 px tall then, 30 now)
    ok(math.abs(mx - (40 + (ox - 100))) < 1 and math.abs(my - (520 + 30 + (oy - 220))) < 1,
        "rolling: on page 4 it sits under its word again")
end

-- ---- an underline anchors to the word above it; margin ink stays in the margin --
do
    local doc = rollingDoc()
    doc.width = function() return 600 end
    -- an underline under w1, its middle in the gap below the word
    local ul = { kind = "ink", style = "solid", width = 3, alpha = 255, pts = { 100, 226, 160, 226 } }
    ok(Place.anchor(ul, doc).a.xp0 == "w1", "underline: anchors to the word above it")
    -- a note in the right margin, beside w2
    local note = { kind = "ink", style = "solid", width = 3, alpha = 255, pts = { 520, 400, 560, 430 } }
    local item = Place.anchor(note, doc)
    ok(item.a.xp0 == "w2" and item.a.mr ~= nil, "margin: right-margin ink keeps its distance from the edge")
    doc.words.w2.box = { x = 60, y = 600, w = 80, h = 20 }      -- the word moves left and down
    local back = Place.place(item, doc)
    local bx, by = bbox(back)
    ok(bx > 500 and by > 590, "margin: it moved down with its word but stayed in the right margin")
end

-- ---- a margin note anchors to the nearest word; a page with no words to the page
do
    local doc = rollingDoc()
    local note = { kind = "ink", style = "solid", width = 3, alpha = 255, pts = { 200, 420, 240, 440 } }
    local item = Place.anchor(note, doc)
    ok(item.a.xp0 == "w2", "margin: anchors to the nearest word")
    doc.words = {}
    local pic = { kind = "ink", style = "solid", width = 3, alpha = 255, pts = { 500, 500, 520, 520 } }
    local pi = Place.anchor(pic, doc)
    ok(pi.a.pxp == "top3" and pi.a.dx > 0, "picture page: anchored to the page itself")
    local back = Place.place(pi, doc)
    local bx = bbox(back)
    ok(math.abs(bx - bbox(pic)) < 1, "picture page: placed back on the same spot")
end

-- ---- a fixed-page book: page units, and the zoom ------------------------------------
do
    local doc = { kind = "paging", zoom = 2, page = 7, ox = 30, oy = 10 }
    function doc:toPage(x, y) return self.page, (x - self.ox) / self.zoom, (y - self.oy) / self.zoom, self.zoom end
    function doc:toScreen(page, px, py)
        if page ~= self.page then return nil end
        return self.ox + px * self.zoom, self.oy + py * self.zoom, self.zoom
    end
    local stroke = { kind = "ink", style = "solid", width = 8, alpha = 255, pts = { 230, 410, 430, 410 } }
    local item = Place.anchor(stroke, doc)
    ok(item.a.page == 7 and math.abs(item.op.width - 4) < 1e-6, "paging: kept at page scale (width halved)")
    doc.zoom = 1                         -- zoomed out
    local back = Place.place(item, doc)
    ok(math.abs(back.width - 4) < 1e-6, "paging: at zoom 1 it is drawn at page size")
    local x0 = bbox(back)
    ok(math.abs(x0 - (30 + (bbox(stroke) - 30) / 2)) < 1.5, "paging: and on the same spot of the page")
    doc.page = 8
    ok(Place.place(item, doc) == nil, "paging: not on another page")
end

-- ---- the page index -------------------------------------------------------------------
do
    local doc = rollingDoc()
    local items = {
        Place.anchor({ kind = "ink", width = 3, alpha = 255, pts = { 110, 205, 150, 205 } }, doc),
        Place.anchor({ kind = "ink", width = 3, alpha = 255, pts = { 310, 405, 350, 405 } }, doc),
    }
    doc.words.w2.page = 9
    local idx = Place.index(items, doc)
    ok(idx[3] and #idx[3] == 1 and idx[9] and #idx[9] == 1, "index: items by page for this layout")
end

-- ---- kept in the book's folder ------------------------------------------------------------
do
    local dir = os.tmpname(); os.remove(dir)
    local data = BookInk.load(dir)
    ok(#data.items == 0, "store: a book with no ink")
    data.items[1] = { op = { kind = "ink", width = 3, alpha = 255, pts = { 0, 0, 10, 10 } },
                      a = { xp0 = "/body/p[2]/text().4", xp1 = "/body/p[2]/text().9", dx = -3, dy = 18 } }
    ok(BookInk.save(dir, data), "store: saved (the folder made if needed)")
    local back = BookInk.load(dir)
    ok(#back.items == 1 and back.items[1].a.xp0 == "/body/p[2]/text().4" and back.items[1].a.dy == 18,
        "store: read back")
    back.items = {}
    BookInk.save(dir, back)
    ok(io.open(BookInk.path(dir)) == nil, "store: a book whose ink is all gone leaves no file")
    os.remove(dir)
end

-- ---- the book's KOReader folder ------------------------------------------------------
-- A stand-in for KOReader's DocSettings, as it places, moves and removes a
-- book's ".sdr" folder (frontend/docsettings.lua), over real temporary folders.
do
    local root = os.tmpname(); os.remove(root)
    os.execute("mkdir -p '" .. root .. "/books' '" .. root .. "/ko'")
    local DS_DIR, HASH_DIR = root .. "/ko/docsettings", root .. "/ko/hashdocsettings"
    local setting = "doc"
    local function sh(c) os.execute(c .. " 2>/dev/null") end
    local function isfile(p) local f = io.open(p, "rb"); if f then f:close(); return true end return false end
    local function isdir(p) return os.execute("test -d '" .. p .. "'") == 0 or os.execute("test -d '" .. p .. "'") == true end
    local function write(p, s) sh("mkdir -p '" .. p:match("^(.*)/") .. "'"); local f = io.open(p, "wb"); f:write(s); f:close() end
    local function read(p) local f = io.open(p, "rb"); if not f then return nil end local s = f:read("*a"); f:close(); return s end
    local META = "metadata.epub.lua"
    local DS = {}
    function DS.isHashLocationEnabled() return isdir(HASH_DIR) end
    function DS:getSidecarDir(doc, loc)
        local base = doc:match("(.*)%.") or doc
        loc = loc or setting
        if loc == "dir" then return DS_DIR .. base .. ".sdr" end
        if loc == "hash" then return HASH_DIR .. "/ab/abcd" .. #doc .. ".sdr" end
        return base .. ".sdr"
    end
    local function order()
        if setting == "hash" then return { "hash", "doc", "dir" } end
        local l = setting == "doc" and { "doc", "dir" } or { "dir", "doc" }
        if DS.isHashLocationEnabled() then l[#l + 1] = "hash" end
        return l
    end
    function DS:findSidecarFile(doc)
        for _, loc in ipairs(order()) do
            local f = self:getSidecarDir(doc, loc) .. "/" .. META
            if isfile(f) then return f, loc end
        end
    end
    function DS:getCustomLocationCandidates(doc)
        local f = self:findSidecarFile(doc)
        if f then return { f:match("^(.*)/[^/]+$") } end
        if setting == "doc" then return { self:getSidecarDir(doc, "doc"), self:getSidecarDir(doc, "dir") } end
        return { self:getSidecarDir(doc, setting) }
    end
    function DS.removeSidecarDir(dir) sh("rmdir '" .. dir .. "'") end
    -- KOReader's own: its metadata file only, then the old folder if empty
    function DS.updateLocation(doc, new, copy)
        local f = DS:findSidecarFile(doc)
        if not f then return end
        local old_dir = f:match("^(.*)/[^/]+$")
        if new then
            if setting == "hash" and doc ~= new then return end
            write(DS:getSidecarDir(new) .. "/" .. META, read(f))
            if copy then return end
        end
        os.remove(f)
        DS.removeSidecarDir(old_dir)
    end
    package.loaded["docsettings"] = DS
    local function opened(doc) write(DS:findSidecarFile(doc) or (DS:getSidecarDir(doc) .. "/" .. META), "return {}") end
    local some = { version = 1, items = { { op = { kind = "ink", width = 3, alpha = 255, pts = { 0, 0, 9, 9 } },
                                            a = { page = 2, x = 5, y = 6 } } } }

    -- the docsettings location: kept there, nothing next to the book
    setting = "dir"
    local book = root .. "/books/a.epub"; write(book, "x")
    opened(book)
    local w = BookInk.locate(book)
    ok(w.dir == DS_DIR .. root .. "/books/a.sdr", "folder: with the docsettings location, the ink goes there")
    BookInk.save(w.dir, some)
    ok(isfile(w.dir .. "/inkaway.lua") and not isdir(root .. "/books/a.sdr"),
        "folder: and nothing is made next to the book")
    ok(read(w.dir .. "/" .. META) == "return {}", "folder: the reader's own file is left as it was")

    -- a book already with a folder (and ink): read, kept, backed up on the next save
    local again = BookInk.load(w.dir)
    ok(#again.items == 1, "existing: ink already in the folder is read")
    again.items[2] = some.items[1]
    BookInk.save(w.dir, again)
    ok(#BookInk.load(w.dir).items == 2 and isfile(w.dir .. "/inkaway.lua.old"),
        "existing: saved again, the previous copy kept as .old")

    -- damaged: put aside, never written over; the backup is read instead
    write(w.dir .. "/inkaway.lua", "return {{{ not lua")
    local d = BookInk.load(w.dir)
    ok(#d.items == 1 and isfile(w.dir .. "/inkaway.lua.unreadable"), "damaged: kept aside, the backup read")
    os.remove(w.dir .. "/inkaway.lua.old")
    write(w.dir .. "/inkaway.lua", "garbage(")
    ok(#BookInk.load(w.dir).items == 0, "damaged, no backup: starts empty")
    BookInk.save(w.dir, some)
    ok(read(w.dir .. "/inkaway.lua.unreadable") == "return {{{ not lua", "damaged: the put-aside file is never written over")

    -- from a newer Ink Away: shown, not changed
    local Project = require("ink/project")
    write(w.dir .. "/inkaway.lua", Project.encode({ version = 99, items = some.items, extra = true }))
    local newer = BookInk.load(w.dir)
    ok(newer.read_only and not BookInk.save(w.dir, newer), "newer: read, but not saved over")

    -- the location setting changed (KOReader moved its file): the ink follows
    setting = "doc"
    local b2 = root .. "/books/b.epub"; write(b2, "x")
    setting = "dir"; opened(b2); BookInk.save(BookInk.locate(b2).dir, some)
    setting = "doc"; DS.updateLocation(b2, b2)        -- KOReader's "Move book metadata"
    local moved = BookInk.locate(b2)
    ok(moved.dir == root .. "/books/b.sdr" and BookInk.exists(moved.dir), "setting changed: the ink is brought beside the settings")
    ok(not isdir(DS:getSidecarDir(b2, "dir")), "setting changed: and the old folder is gone")

    -- moved, copied and deleted in the file browser: the ink goes with the book
    BookInk.installFollow()
    BookInk.installFollow()                                -- once only
    local b3 = root .. "/books/moved.epub"
    os.rename(b2, b3); DS.updateLocation(b2, b3)
    ok(BookInk.exists(root .. "/books/moved.sdr") and not isdir(root .. "/books/b.sdr"),
        "move: the ink went with the book, no folder left behind")
    local b4 = root .. "/books/copy.epub"
    write(b4, "x"); DS.updateLocation(b3, b4, true)
    ok(BookInk.exists(root .. "/books/copy.sdr") and BookInk.exists(root .. "/books/moved.sdr"), "copy: both have the ink")
    -- deleted: the ink waits in Ink Away's trash, the book's folder goes
    local lib = root .. "/lib"; sh("mkdir -p '" .. lib .. "'")
    local had_G = rawget(_G, "G_reader_settings")
    _G.G_reader_settings = { readSetting = function(_, k) if k == "inkaway_library_dir" then return lib end end }
    local Trash = require("ink/trash")
    os.remove(b4); DS.updateLocation(b4)
    ok(not isdir(root .. "/books/copy.sdr"), "delete: the book's folder is gone with the book")
    local t = Trash.list(lib)[1]
    ok(t and t.kind == "bookink" and t.gone and t.name == "copy" and t.book == b4,
        "delete: its ink is in Ink Away's trash, named for the book")
    ok(Trash.restore(lib, t.id) == root .. "/books/copy.sdr" and BookInk.exists(root .. "/books/copy.sdr"),
        "delete: put back where the book was, for when it comes back")
    _G.G_reader_settings = had_G

    -- moved onto a folder that already has ink: the two put together
    local b5 = root .. "/books/other.epub"; write(b5, "x"); opened(b5)
    local mine = { version = 1, items = { { op = { kind = "ink", width = 2, alpha = 255, pts = { 1, 1, 3, 3 } },
                                            a = { page = 9, x = 1, y = 1 } }, some.items[1] } }
    BookInk.save(root .. "/books/other.sdr", mine)
    BookInk.transfer(root .. "/books/moved.sdr", root .. "/books/other.sdr", false)
    ok(#BookInk.load(root .. "/books/other.sdr").items == 2, "merge: ink on both sides kept, nothing twice")

    package.loaded["docsettings"] = nil
    sh("rm -rf '" .. root .. "'")
end

-- ---- the words wrapped for exact room live in the book's ink file ------------------------
do
    local tmp = (os.getenv("TMPDIR") or "/tmp") .. "/inkaway_exact_marks"
    os.execute("rm -rf '" .. tmp .. "'; mkdir -p '" .. tmp .. "'")
    local mark = function(id, off) return { id = id, frag = 3, steps = { { name = "p", idx = 4 } }, text = 1, off = off, word = "tripod" } end
    local data = BookInk.new()
    ok(BookInk.empty(data), "exact: a fresh book has nothing")
    data.exact_marks = { mark("a", 10), mark("b", 99) }
    ok(not BookInk.empty(data), "exact: marks alone are worth keeping")
    ok(BookInk.save(tmp .. "/one.sdr", data), "exact: saved")
    local back = BookInk.load(tmp .. "/one.sdr")
    local raw = io.open(BookInk.path(tmp .. "/one.sdr"), "rb"):read("*a")
    ok(raw:find('"version"%]=2') ~= nil, "exact: a book with marks is written as version 2, so an older Ink Away leaves it alone")
    ok(not back.read_only, "exact: and this version changes it")
    ok(back.exact_marks and #back.exact_marks == 2 and back.exact_marks[2].off == 99 and back.exact_marks[1].steps[1].name == "p",
        "exact: the marks come back whole")
    local peek = BookInk.peekMarks(tmp .. "/one.sdr")
    ok(peek and #peek == 2 and peek[1].id == "a", "exact: the marks alone are read from the head of the file")
    -- with ink after the head, still only the head is needed
    data.items[1] = { op = { kind = "ink", width = 2, alpha = 255, pts = { 1, 1, 3, 3 } }, a = { page = 9, x = 1, y = 1 } }
    BookInk.save(tmp .. "/two.sdr", data)
    local p2 = BookInk.peekMarks(tmp .. "/two.sdr")
    ok(p2 and #p2 == 2, "exact: the marks are read with ink after them")
    ok(BookInk.peekMarks(tmp .. "/nothing.sdr") == nil, "exact: a book without a file has no marks")
    data.exact_marks = nil
    BookInk.save(tmp .. "/three.sdr", data)
    ok(BookInk.peekMarks(tmp .. "/three.sdr") == nil, "exact: a book without marks has none")
    -- two readers' copies put together: every mark of both, once
    local a, b = BookInk.new(), BookInk.new()
    a.exact_marks = { mark("a", 10), mark("c", 30) }
    b.exact_marks = { mark("a", 10), mark("b", 20) }
    BookInk.save(tmp .. "/ma.sdr", a); BookInk.save(tmp .. "/mb.sdr", b)
    local text = BookInk.merge(BookInk.path(tmp .. "/ma.sdr"), BookInk.path(tmp .. "/mb.sdr"))
    local merged = text and require("ink/project").decode(text)
    local ids = {}
    for _i, m in ipairs(merged and merged.exact_marks or {}) do ids[#ids + 1] = m.id end
    table.sort(ids)
    ok(table.concat(ids, ",") == "a,b,c", "exact: a sync merge keeps every mark once (" .. table.concat(ids, ",") .. ")")
    os.execute("rm -rf '" .. tmp .. "'")
end

-- ---- several pages on the screen; only the ink shown is replaced ------------------------
do
    local Book = require("ink/reader/book")
    local doc = { kind = "paging", zoom = 1 }
    function doc:toPage(x, y) if y < 400 then return 5, x, y, 1 end return 6, x, y - 400, 1 end
    function doc:toScreen(page, px, py) if page == 5 then return px, py, 1 end if page == 6 then return px, py + 400, 1 end end
    local states = { { page = 5 }, { page = 6 } }
    local ui = { paging = true, view = { page_scroll = true, page_states = states, state = { page = 5 } } }
    local b = setmetatable({ ui = ui, rev = 0, has_file = true }, Book)
    b._doc = doc
    b.layoutKey = function() return "L" end
    local function ink(x, y) return { kind = "ink", width = 2, alpha = 255, pts = { x, y, x + 20, y } } end
    local a5, a6 = Place.anchor(ink(10, 100), doc), Place.anchor(ink(10, 500), doc)
    local hidden = Place.anchor(ink(10, 120), doc)            -- on page 5, but not shown (say, unplaceable)
    b._data = { version = 1, items = { a5, a6, hidden, Place.anchor(ink(10, 100), { kind = "paging",
        toPage = function() return 9, 10, 100, 1 end }) } }
    local pages = b:visiblePages()
    ok(#pages == 2 and pages[1] == 5 and pages[2] == 6, "pages: a continuous scroll shows pages 5 and 6")
    local placed = b:pageOps()
    ok(#placed.ops == 4 - 1, "pages: the ink of both pages is placed (page 9's is not)")
    -- the view drops page 6's stroke and draws a new one; page 5's comes back unchanged
    local shown = { a5, a6 }
    local from = { [placed.ops[1]] = a5 }
    local map, now = b:setPageOps({ placed.ops[1], ink(50, 450) }, from, shown)
    ok(map[placed.ops[1]] == a5 and #now == 2, "save: the unchanged stroke keeps its item")
    -- a stroke never waits for the annotations index: nothing is grouped at the
    -- lift, nor written by a save, until the annotation mode closes
    do
        local grouped, wrote = 0, 0
        local group, save, data = Book.annGroupPages, Book.annSave, b._data
        Book.annGroupPages = function(...) grouped = grouped + 1; return group(...) end
        Book.annSave = function() wrote = wrote + 1 end
        local BI = require("ink/reader/bookink")
        local saveAny = BI.saveAny
        BI.saveAny = function(dirs) return dirs[1] end
        b._view, b.sidecar, b.dirs = {}, "/nonexistent", { "/nonexistent" }
        local items, rev, index, pl = data.items, b.rev, b._index, b._placed
        for i = 1, 20 do b:setPageOps({ placed.ops[1], ink(50, 450 + i) }, from, now) end
        b:save()
        ok(grouped == 0 and wrote == 0 and b._ann_late == true, "pen: strokes and saves leave the index for later")
        BI.saveAny, Book.annGroupPages, Book.annSave = saveAny, group, save
        data.items, b.rev, b._index, b._placed = items, rev, index, pl
        b._view, b.sidecar, b.dirs, b._ann_late, b._ann_dirty = nil, nil, nil, nil, nil
    end
    local has = {}
    for _, it in ipairs(b._data.items) do has[it] = true end
    ok(has[a5] and not has[a6] and has[hidden] and #b._data.items == 4,
        "save: the erased stroke is gone, ink that was not shown is kept")
    -- the page index followed the change, as a full rebuild would have it
    b:pageOps()
    b._placed = nil
    local shown2 = b:pageOps().items
    local map2, now2 = b:setPageOps({ placed.ops[1] }, { [placed.ops[1]] = a5 }, shown2)
    local full = Place.index(b._data.items, doc)
    local same = true
    for p, l in pairs(full) do
        local inc = b._index and b._index[p] or {}
        if #inc ~= #l then same = false end
        for i = 1, #l do if inc[i] ~= l[i] then same = false end end
    end
    ok(b._index ~= nil and same and map2 and #now2 == 1, "index: changed on the shown pages only, as a full rebuild has it")
end

-- ---- the pen's eraser end while reading (#59) ------------------------------------------
do
    local Book = require("ink/reader/book")
    local doc = { kind = "paging", zoom = 1 }
    function doc:toPage(x, y) return 5, x, y, 1 end
    function doc:toScreen(_, px, py) return px, py, 1 end
    local hl = { text = "words", pos0 = "a", pos1 = "b" }
    local anns = { hl }
    local view = { state = { page = 5, zoom = 1 }, highlight = { visible_boxes = {
        { index = 1, rect = { x = 100, y = 300, w = 200, h = 30 } } } } }
    function view:screenToPageTransform(pos) return { x = pos.x, y = pos.y, page = 5 } end
    local ui = { paging = true, view = view, annotation = { annotations = anns },
        highlight = { deleteHighlight = function(_, i) table.remove(anns, i) end } }
    local b = setmetatable({ ui = ui, rev = 0, has_file = true }, Book)
    b._doc = doc
    b.layoutKey = function() return "L" end
    local saved = 0
    b.save = function() saved = saved + 1 end
    local function ink(x0, y, x1) return { kind = "ink", width = 2, alpha = 255, pts = { x0, y, x1, y } } end
    local long, apart = Place.anchor(ink(100, 100, 300), doc), Place.anchor(ink(100, 600, 300), doc)
    b._data = { version = 1, items = { long, apart } }
    -- a stroke down through the middle of the long line, and one across the highlight
    ok(b:eraseAlong({ 200, 60, 200, 140 }, 20) > 0 and saved == 1, "pen eraser: it erases and saves")
    local has = {}
    for _, it in ipairs(b._data.items) do has[it] = true end
    ok(#b._data.items == 3 and has[apart] and not has[long],
        "pen eraser: the line it crossed is cut in two, the ink away from it untouched")
    ok(#anns == 1, "pen eraser: a stroke away from the highlight leaves it")
    ok(b:eraseAlong({ 150, 315, 250, 315 }, 20) == 1 and #anns == 0 and #b._data.items == 3,
        "pen eraser: across a highlight it goes, the ink stays")
    ok(b:eraseAlong({ 700, 900, 750, 900 }, 20) == 0 and saved == 1, "pen eraser: over nothing, nothing changes or is saved")
end

-- ---- the file is written from each item's kept text ------------------------------------
do
    local Project = require("ink/project")
    local data = { version = 1, notes = "/x/Book notes/A.inkaway", items = {
        { op = { kind = "ink", width = 3, alpha = 255, pts = { 1, 2, 3, 4 } }, a = { page = 2, x = 1, y = 2 } },
        { op = { kind = "text", x = 1, y = 2, w = 50, h = 20, text = "a \"note\"" }, a = { xp0 = "/b/p[2].4", dyb = 3 } },
    } }
    local back = Project.decode(BookInk.encode(data))
    ok(back and back.version == 1 and back.notes == data.notes and #back.items == 2
        and back.items[2].op.text == data.items[2].op.text and back.items[1].a.page == 2,
        "file: written from kept item texts, read back the same")
    data.items[3] = { op = { kind = "ink", width = 2, alpha = 255, pts = { 9, 9 } }, a = { page = 3, x = 0, y = 0 } }
    ok(#Project.decode(BookInk.encode(data)).items == 3, "file: a new item is added to the kept ones")
end

-- ---- a book with a great deal of ink still loads (#92) ---------------------------------
do
    local Project = require("ink/project")
    local data = { version = 1, notes = "/x/N.inkaway", exact_marks = { { id = "m1", xp = "/b/p[3].2" } }, items = {} }
    for i = 1, 30000 do
        data.items[i] = { op = { kind = "ink", width = 3, alpha = 255, color = { 0, 0, 0 }, pts = { i, 2, i + 1.5, 4 } },
            a = { page = 1 + i % 300, x = 1, y = 2 } }
    end
    local s = BookInk.encode(data)
    local c = load(s, "x", "t", {})
    local good, back = c ~= nil, nil
    if c then good, back = pcall(c) end
    ok(good and back and #back.items == 30000 and back.items[30000].op.pts[3] == 30001.5,
        "#92: 30000 ink items load, in older versions too")
    local tmp = os.tmpname(); os.remove(tmp); os.execute("mkdir -p '" .. tmp .. "/big.sdr'")
    local f = io.open(BookInk.path(tmp .. "/big.sdr"), "wb"); f:write(s); f:close()
    local peek = BookInk.peekMarks(tmp .. "/big.sdr")
    ok(peek and peek[1] and peek[1].id == "m1", "#92: the marks before the items are still read on their own")
    os.execute("rm -rf '" .. tmp .. "'")
end

-- ---- ink an earlier version put aside comes back (#92) ------------------------------------
-- Up to 4.5.2 a book's ink past LuaJIT's limit could not be read: it was renamed
-- inkaway.lua.unreadable (its backup .unreadable.2) and the book opened empty.
do
    local Project = require("ink/project")
    local tmp = os.tmpname(); os.remove(tmp)
    local dir = tmp .. "/journal.sdr"
    os.execute("mkdir -p '" .. dir .. "'")
    local function write(name, text) local f = io.open(dir .. "/" .. name, "wb"); f:write(text); f:close() end
    local function exists(name) local f = io.open(dir .. "/" .. name, "rb"); if f then f:close() end; return f ~= nil end
    local function stroke(i) return { op = { kind = "ink", width = 3, alpha = 255, pts = { i, 1, i + 0.5, 2 } }, a = { page = 1 + i % 30, x = 1, y = 2 } } end
    -- what 4.5.2 left: the journal (and the same in its backup) put aside, and a
    -- new file with the ink written since the book opened empty
    local old = { version = 1, notes = "/x/Book notes/Journal.inkaway", hl_notes = { ["2026-11-01 10:00:00"] = "(Handwritten note)" }, items = {} }
    for i = 1, 500 do old.items[i] = stroke(i) end
    write("inkaway.lua.unreadable", BookInk.encode(old))
    write("inkaway.lua.unreadable.2", BookInk.encode(old))
    local since = { version = 1, items = { stroke(9001), stroke(9002) } }
    write("inkaway.lua", BookInk.encode(since))
    write("inkaway.lua.unreadable.3", "return {broken")   -- truly damaged: left as it is
    local d = BookInk.load(dir)
    ok(#d.items == 502, "#92: the journal put aside comes back, with no copy twice (" .. #d.items .. ")")
    ok(d.items[1].op.pts[1] == 1 and d.items[501].op.pts[1] == 9001, "#92: the old ink comes first, the ink written since after it")
    ok(d.notes == old.notes and d.hl_notes and d.hl_notes["2026-11-01 10:00:00"], "#92: its book notes and handwritten-note links come back too")
    ok(exists("inkaway.lua.recovered") and exists("inkaway.lua.recovered.2") and not exists("inkaway.lua.unreadable"),
        "#92: the files put aside are kept, as .recovered")
    ok(exists("inkaway.lua.unreadable.3"), "#92: a file that is really damaged is left as it is")
    local again = BookInk.load(dir)
    ok(#again.items == 502, "#92: the ink brought back is saved: it is all there the next time")
    local back = Project.decode(io.open(dir .. "/inkaway.lua", "rb"):read("*a"))
    ok(back and #back.items == 502 and back.recovered == nil, "#92: written to the book's file, with nothing extra in it")
    os.execute("rm -rf '" .. tmp .. "'")
end

-- ---- a change outside the ops is undone and redone through the history -----------------
do
    local Canvas = require("ink/canvas")
    local c = Canvas.new(100, 100)
    c:startStroke("ink", 2, 255, nil, "solid"); c:addPoint(5, 5); c:addPoint(50, 50); c:finishStroke()
    ok(#c.ops == 1, "mark: a stroke drawn")
    c:undo(); c.redo_stack = {}                     -- the stroke taken over
    c:pushMark({ item = "hl" })
    ok(#c.ops == 0, "mark: the taken stroke is gone")
    local u, m = c:undo()
    ok(u and m and m.item == "hl" and #c.ops == 0, "mark: undo hands the mark back")
    local r, m2 = c:redo()
    ok(r and m2 == m and c:canUndo(), "mark: and so does redo")
end

-- ---- book notes: a page per chapter, in the book's order -------------------------------
do
    local BookNotes = require("ink/reader/booknotes")
    ok(BookNotes.fileName('A/B: "C"?') == "A B C", "notes: a title made a file name")
    ok(BookNotes.fileName("  ...  ") == "Book", "notes: an empty title still names the file")
    local blank = { { ops = {} } }
    ok(BookNotes.placeFor(blank, 3).claim, "notes: a new notebook's blank page takes the first chapter")
    local pages = {
        { ops = { 1 }, book = { toc = 2 } },        -- chapter 2
        { ops = { 1 } },                             -- added by hand after it
        { ops = { 1 }, book = { toc = 5 } },        -- chapter 5
    }
    ok(BookNotes.placeFor(pages, 2).index == 2, "notes: a chapter opens on its last page (one added by hand)")
    ok(BookNotes.placeFor(pages, 5).index == 3, "notes: and another chapter on its own")
    ok(BookNotes.placeFor(pages, 3).insert == 3, "notes: a new chapter goes between the ones around it")
    ok(BookNotes.placeFor(pages, 1).insert == 1, "notes: an earlier chapter goes first")
    ok(BookNotes.placeFor(pages, 9).insert == 4, "notes: a later one last")
    ok(BookNotes.placeFor(pages, nil).index == 3, "notes: a book without contents opens the last page")
    ok(BookNotes.otherBook({ { book = { toc = 1, md5 = "a" } } }, "b"), "notes: another book's notebook of the same name is told apart")
    ok(not BookNotes.otherBook({ { ops = {} } }, "b"), "notes: a notebook with no chapter pages is not another book's")
    -- handwritten notes on highlights: a page each, after its chapter's pages
    local hl = { dt = "2026-11-06 22:31:23", pos0 = "/p[3]/text().5", pos1 = "/p[3]/text().20" }
    local hpages = {
        { ops = { 1 }, book = { toc = 2 } },
        { ops = { 1 }, book = { toc = 2, hl = { dt = "2026-11-01 10:00:00" } } },   -- an earlier highlight's note
        { ops = { 1 }, book = { toc = 5 } },
    }
    ok(BookNotes.placeForHighlight(hpages, 2, hl).insert == 3, "hl notes: a new one after its chapter's pages")
    ok(BookNotes.placeForHighlight(hpages, 3, hl).insert == 3, "hl notes: a chapter with no page: before the next chapter")
    ok(BookNotes.placeForHighlight(hpages, 9, hl).insert == 4, "hl notes: a later chapter: last")
    ok(BookNotes.placeForHighlight(hpages, 2, { dt = "2026-11-01 10:00:00" }).index == 2, "hl notes: its own page again")
    ok(BookNotes.placeForHighlight({ { ops = {} } }, 2, hl).claim, "hl notes: a new notebook's blank page takes it")
    ok(BookNotes.placeFor(hpages, 2).index == 1, "hl notes: the chapter's notes do not open on a highlight's page")
    ok(BookNotes.isNoteOf({ hl = { dt = "x", pos0 = "a" } }, { dt = "x", pos0 = "b" }), "hl notes: found by date and time when the ends moved")
    ok(not BookNotes.isNoteOf({ toc = 2 }, hl), "hl notes: a chapter page is no highlight's")
    ok(BookNotes.quote("A  monstrous tripod,") == "\u{201C}A monstrous tripod,\u{201D}", "hl notes: the title quotes the words")
    local long = BookNotes.quote(string.rep("word ", 40), 30)
    ok(long:find("\u{2026}\u{201D}$") ~= nil and #long < 60, "hl notes: a long highlight is cut at a word")
    local Notebook = require("ink/notebook")
    local nb = Notebook.fromData({ w = 10, h = 10, pages = { { id = 1, ops = {}, title = "One", book = { toc = 4, md5 = "x" } } } })
    ok(nb.pages[1].book and nb.pages[1].book.toc == 4, "notes: a page keeps its chapter through saving")
end

-- ---- the book gestures: set where free, never over the reader's own ------------------------
do
    local EntryGestures = require("ink/reader/entrygestures")
    local Welcome = require("ink/welcome")
    local R_UP, R_DOWN = "one_finger_swipe_right_edge_up", "one_finger_swipe_right_edge_down"
    local NW, SW = "two_finger_swipe_northwest", "two_finger_swipe_southwest"

    -- a reader without warmth: both along the right edge
    local data = { gesture_fm = {}, gesture_reader = {} }
    local placed, busy, n = EntryGestures.apply(data)
    ok(data.gesture_reader[R_UP].inkaway_booknotes and data.gesture_fm[R_UP].inkaway_booknotes,
        "gestures: book notes along the right edge, in the reader and the file browser")
    ok(data.gesture_reader[R_DOWN].inkaway_annotate and data.gesture_fm[R_DOWN] == nil,
        "gestures: annotating along the right edge, in a book only")
    ok(n == 4 and #busy == 0 and placed.booknotes.gesture_reader == R_UP and placed.annotate.gesture_reader == R_DOWN,
        "gestures: all four placed, nothing in the way")
    local p2, b2, n2 = EntryGestures.apply(data)
    ok(n2 == 0 and #b2 == 0 and p2.booknotes.gesture_fm == R_UP, "gestures: running again changes nothing")
    local c = Welcome.content({ placed = placed, held = {} })
    ok(c.rows[1].gesture == "Swipe down along the right edge" and c.rows[2].gesture == "Swipe up along the right edge"
        and c.rows[2].outside == "Outside a book, it opens Ink Away." and not c.info and #c.warnings == 0,
        "notice: the edge swipes, said plainly, no warning")

    -- a reader with warmth on the right edge (most colour readers): two-finger swipes
    local warm = { increase_frontlight_warmth = 0 }
    local cool = { decrease_frontlight_warmth = 0 }
    data = { gesture_fm = { [R_UP] = warm, [R_DOWN] = cool }, gesture_reader = { [R_UP] = warm, [R_DOWN] = cool } }
    placed, busy, n = EntryGestures.apply(data)
    ok(data.gesture_reader[R_UP] == warm and data.gesture_reader[R_DOWN] == cool, "warmth: the reader's own are kept")
    ok(data.gesture_reader[NW].inkaway_booknotes and data.gesture_fm[NW].inkaway_booknotes,
        "warmth: book notes on the two-finger swipe from bottom right to top left")
    ok(data.gesture_reader[SW].inkaway_annotate and data.gesture_fm[SW] == nil,
        "warmth: annotating on the two-finger swipe from top right to bottom left")
    ok(#busy == 3, ("warmth: the right edge listed as in use (%d)"):format(#busy))
    local held = {}
    for _i, b in ipairs(busy) do
        held[#held + 1] = { feature = b.feature, section = b.section, ges = b.ges,
            what = b.current == warm and "Warmth up" or "Warmth down" }
    end
    c = Welcome.content({ placed = placed, held = held })
    ok(c.rows[1].glyph == "ges_two_swipe_sw" and c.rows[2].glyph == "ges_two_swipe_nw", "notice: the two-finger glyphs")
    ok(c.info and c.info:find("Warmth up") and c.info:find("two%-finger"), "notice: says why two fingers")
    ok(#c.warnings == 0, "notice: no warning when both got a gesture")

    -- the edge in the reader taken, free in the file browser: the same gesture everywhere when one is free in both
    data = { gesture_fm = {}, gesture_reader = { [R_UP] = warm } }
    placed = EntryGestures.apply(data)
    ok(placed.booknotes.gesture_reader == NW and placed.booknotes.gesture_fm == NW and data.gesture_fm[R_UP] == nil,
        "gestures: one gesture free in both is used in both")

    -- everything taken: nothing set, a warning naming what holds them
    data = { gesture_fm = { [R_UP] = warm, [NW] = { toc = true } },
        gesture_reader = { [R_UP] = warm, [R_DOWN] = cool, [NW] = { toc = true }, [SW] = { bookmarks = true },
            two_finger_swipe_southeast = { screenshot = true } } }
    placed, busy, n = EntryGestures.apply(data)
    ok(n == 0 and placed.booknotes.gesture_reader == nil and placed.annotate.gesture_reader == nil,
        "full: nothing set over the reader's gestures")
    held = {}
    for _i, b in ipairs(busy) do held[#held + 1] = { feature = b.feature, section = b.section, ges = b.ges, what = "X" } end
    c = Welcome.content({ placed = placed, held = held })
    ok(not c.rows[1].gesture and #c.warnings == 3 and c.warnings[1]:find("Annotate the book has no gesture")
        and c.warnings[3]:find("Gesture manager"), "notice: a warning for each, and where to set them")

    -- an emptied gesture counts as free
    local d3 = { gesture_reader = { [R_UP] = {} } }
    EntryGestures.apply(d3)
    ok(d3.gesture_reader[R_UP].inkaway_booknotes, "gestures: an emptied gesture counts as free")

    -- the gesture manager off, or the setup never ran
    c = Welcome.content({ off = true })
    ok(#c.rows == 2 and not c.rows[1].gesture and c.warnings[1]:find("gesture manager is off"), "notice: gesture manager off")
    c = Welcome.content(nil)
    ok(#c.warnings == 2, "notice: no setup yet reads as off")
end

-- ---- the notice's sentences are whole messages a translation can reorder ------------------
do
    local Welcome = require("ink/welcome")
    local R_UP, R_DOWN = "one_finger_swipe_right_edge_up", "one_finger_swipe_right_edge_down"
    local NW, SW = "two_finger_swipe_northwest", "two_finger_swipe_southwest"
    local seen = {}
    local ES = {
        ["Annotate the book"] = "Anotar el libro", ["Book notes"] = "Notas del libro",
        ["Swipe up along the right edge"] = "Deslizar hacia arriba por el borde derecho",
        ["Swipe down along the right edge"] = "Deslizar hacia abajo por el borde derecho",
        ["Two-finger swipe from the top right to the bottom left"] = "Deslizar con dos dedos de arriba a la derecha hacia abajo a la izquierda",
        ["Two-finger swipe from the bottom right to the top left"] = "Deslizar con dos dedos de abajo a la derecha hacia arriba a la izquierda",
        ["%1 and %2"] = "%1 y %2",
        ["%1 has no gesture: %2 already do something else."] = "%1 no tiene gesto: %2 ya hacen otra cosa.",
        ["%1 has no gesture: its gestures are taken."] = "%1 no tiene gesto: sus gestos están ocupados.",
        ["Outside a book, it opens Ink Away."] = "Fuera de un libro, abre Ink Away.",
        ["Outside a book, %1 opens Ink Away."] = "Fuera de un libro, %1 abre Ink Away.",
        ["The swipes along the right edge already do something on your reader (%1), so Ink Away uses two-finger swipes."]
            = "Los gestos del borde derecho ya hacen algo en tu lector (%1), así que Ink Away usa gestos de dos dedos.",
    }
    local function es(s, ...)
        seen[s] = true
        return Welcome.fill(ES[s] or s, ...)
    end

    -- the plain English is what it always was
    ok(Welcome.fill("%1 of %2", "a", 3) == "a of 3", "notice: fill puts the values in")

    -- a feature with no gesture: names the ones in the way, in the translator's words and order
    local c = Welcome.content({ placed = {}, held = {
        { feature = "annotate", section = "gesture_reader", ges = R_DOWN, what = "Warmth down" },
        { feature = "annotate", section = "gesture_reader", ges = SW, what = "" } } }, es)
    ok(c.warnings[1] == "Anotar el libro no tiene gesto: deslizar hacia abajo por el borde derecho (Warmth down) y "
        .. "deslizar con dos dedos de arriba a la derecha hacia abajo a la izquierda ya hacen otra cosa.",
        "notice, translated: a feature without a gesture: " .. tostring(c.warnings[1]))
    ok(c.warnings[2] == "Notas del libro no tiene gesto: sus gestos están ocupados.",
        "notice, translated: and one whose gestures are all taken: " .. tostring(c.warnings[2]))
    ok(seen["%1 (%2)"], "notice: a gesture with what holds it is one message")
    ok(seen["Open them from the reader menu: Tools, Ink Away. Or give them a gesture in Settings, Taps and gestures, "
        .. "Gesture manager: the actions are \u{201C}Ink Away: annotate the book\u{201D} and \u{201C}Ink Away: book notes\u{201D}."],
        "notice: the closing line is a message")

    -- the swipe note, and what a gesture does outside a book
    local placed = { annotate = { gesture_reader = SW }, booknotes = { gesture_reader = NW, gesture_fm = R_UP } }
    c = Welcome.content({ placed = placed, held = {
        { section = "gesture_reader", ges = R_UP, what = "Warmth up" },
        { section = "gesture_reader", ges = R_DOWN, what = "Warmth down" } } }, es)
    ok(c.info == "Los gestos del borde derecho ya hacen algo en tu lector (Warmth up, Warmth down), así que Ink Away usa gestos de dos dedos.",
        "notice, translated: the swipe note: " .. tostring(c.info))
    ok(c.rows[2].outside == "Fuera de un libro, deslizar hacia arriba por el borde derecho abre Ink Away.",
        "notice, translated: outside a book, a different gesture: " .. tostring(c.rows[2].outside))
    c = Welcome.content({ placed = { booknotes = { gesture_reader = NW, gesture_fm = NW } }, held = {} }, es)
    ok(c.rows[2].outside == "Fuera de un libro, abre Ink Away.", "notice, translated: outside a book, the same gesture")
    ok(seen["The swipes along the right edge already do something on your reader, so Ink Away uses two-finger swipes."],
        "notice: the swipe note without a list is a message")

    -- the gesture manager off
    Welcome.content({ off = true }, es)
    ok(seen["KOReader's gesture manager is off, so Ink Away couldn't give these a gesture."], "notice: gesture manager off is a message")
end

-- ---- what the eraser leaves of a shape stays together -------------------------------
do
    local doc = rollingDoc()
    local shape = { kind = "shape", shape = "rect", width = 4, alpha = 255, pts = { 90, 190, 400, 430 } }
    local base = Place.anchor(shape, doc)
    local left = { kind = "ink", width = 4, alpha = 255, pts = { 90, 190, 180, 190 } }
    local right = { kind = "ink", width = 4, alpha = 255, pts = { 320, 430, 400, 430 } }
    local a, b = Place.anchorWith(left, doc, base.a), Place.anchorWith(right, doc, base.a)
    ok(a.a.xp0 == base.a.xp0 and b.a.xp0 == base.a.xp0, "cut shape: both pieces keep the shape's word")
    local w = doc.words[base.a.xp0]
    w.box = { x = w.box.x + 50, y = w.box.y + 300, w = w.box.w, h = w.box.h }   -- laid out again
    local pa, pb = Place.place(a, doc), Place.place(b, doc)
    ok(pa.pts[1] == 140 and pa.pts[2] == 490 and pb.pts[1] == 370 and pb.pts[2] == 730,
        "cut shape: they move together, as the shape would")
end

-- ---- an underline stays under its word when the word gets taller ----------------------
do
    local doc = rollingDoc()
    local ul = { kind = "ink", width = 3, alpha = 255, pts = { 100, 224, 160, 224 } }   -- under w1 (200..220)
    local item = Place.anchor(ul, doc)
    ok(item.a.dyb ~= nil and item.a.dy == nil, "underline: kept from the bottom of its word")
    doc.words.w1.box = { x = 100, y = 200, w = 90, h = 40 }                      -- a bigger font
    local placed = Place.place(item, doc)
    local _x, y = bbox(placed)
    ok(y > 239, ("underline: still under the taller word (top %.1f)"):format(y))
    local circle = { kind = "ink", width = 3, alpha = 255, pts = { 95, 195, 165, 195, 165, 225, 95, 225 } }
    ok(Place.anchor(circle, rollingDoc()).a.dy ~= nil, "a circle around a word keeps its top offset")
end

-- ---- ink by a word a hyphen splits over two lines stays by that part ---------------------
do
    -- "gal-" ends one line and "loping" starts the next; the reader gives the
    -- word with the box of both lines together, and its parts one by one
    local doc = rollingDoc()
    doc.words.s1 = { xp1 = "s1e", page = 3, box = { x = 20, y = 600, w = 520, h = 40 },
        parts = { { x = 500, y = 600, w = 40, h = 20 }, { x = 20, y = 620, w = 70, h = 20 } } }
    -- as the adapter in ink/reader/book.lua: the part nearest the point
    function doc:partOf(w, x, y)
        local parts = self.words[w.xp0].parts
        if not parts or #parts < 2 then return w end
        local best, bd
        for k, b in ipairs(parts) do
            local dx = math.max(b.x - x, 0, x - (b.x + b.w))
            local dy = math.max(b.y - y, 0, y - (b.y + b.h))
            if not bd or dx * dx + dy * dy < bd then best, bd = k, dx * dx + dy * dy end
        end
        return { xp0 = w.xp0, xp1 = w.xp1, box = parts[best], seg = best }
    end
    local plainBox, plainPage = doc.boxOf, doc.pageOf
    function doc:boxOf(xp0, xp1, seg)
        local w = self.words[xp0]
        if w and w.parts and w.page == self.page then return w.parts[math.min(seg or 1, #w.parts)] end
        return plainBox(self, xp0, xp1, seg)
    end
    function doc:pageOf(xp)
        if xp == "s1e" then return self.words.s1.page_end or self.words.s1.page end
        return plainPage(self, xp)
    end
    -- a note under "loping"
    local note = { kind = "ink", width = 4, alpha = 255, pts = { 25, 650, 85, 650 } }
    local ox, oy = bbox(note)
    local item = Place.anchor(note, doc)
    ok(item and item.a.xp0 == "s1" and item.a.seg == 2, "split word: anchored to its second part")
    local x0, y0 = bbox(Place.place(item, doc))
    ok(math.abs(x0 - ox) < 1 and math.abs(y0 - oy) < 1,
        ("split word: placed back where it was drawn (%.0f,%.0f, drawn at %.0f,%.0f)"):format(x0, y0, ox, oy))
    -- ink by the first part stays there
    local tick = { kind = "ink", width = 4, alpha = 255, pts = { 505, 590, 535, 590 } }
    local tx, ty = bbox(tick)
    local t_item = Place.anchor(tick, doc)
    x0, y0 = bbox(Place.place(t_item, doc))
    ok(t_item.a.seg == 1 and math.abs(x0 - tx) < 1 and math.abs(y0 - ty) < 1, "split word: ink by its first part stays there")
    -- a new layout where the word is whole: by the word
    doc.words.s1.parts = { { x = 300, y = 700, w = 110, h = 24 } }
    x0, y0 = bbox(Place.place(item, doc))
    ok(math.abs(x0 - (300 + ox - 20)) < 1 and math.abs(y0 - (724 + oy - 640)) < 1, "split word: by the whole word in a layout that keeps it whole")
    -- split over two pages: the note is on the page with the second part
    doc.words.s1.page_end = 4
    ok(Place.pageOf(item, doc) == 4 and Place.pageOf(t_item, doc) == 3, "split word over two pages: each part's ink on its own page")
end

-- ---- pictures are kept in the book's folder --------------------------------------------
do
    local root = os.tmpname(); os.remove(root)
    os.execute("mkdir -p '" .. root .. "/pics' '" .. root .. "/a.sdr'")
    local pic = root .. "/pics/photo.png"
    local f = io.open(pic, "wb"); f:write(string.rep("x", 300)); f:close()
    local sdr = root .. "/a.sdr"
    local ref = BookInk.keepPicture(sdr, pic)
    ok(ref:match("^@book/") ~= nil, "picture: named in the book's folder (" .. ref .. ")")
    local file = BookInk.picturePath(sdr, ref)
    local g = io.open(file, "rb")
    ok(g ~= nil and #g:read("*a") == 300, "picture: copied there")
    if g then g:close() end
    ok(BookInk.keepPicture(sdr, pic) == ref, "picture: placed again, kept once")
    ok(BookInk.keepPicture(sdr, file) == ref, "picture: one already there keeps its name")
    os.remove(pic)
    ok(io.open(BookInk.picturePath(sdr, ref), "rb") ~= nil, "picture: the original can go, the book keeps its copy")
    -- moved with the book's folder
    os.execute("mkdir -p '" .. root .. "/b.sdr'")
    local d = io.open(BookInk.path(sdr), "wb"); d:write("return {version=1,items={}}"); d:close()
    BookInk.transfer(sdr, root .. "/b.sdr", false)
    ok(io.open(BookInk.picturePath(root .. "/b.sdr", ref), "rb") ~= nil
        and io.open(BookInk.picturePath(sdr, ref), "rb") == nil, "picture: moves with the book's ink")
    -- unused pictures go (and the emptied folder)
    BookInk.prunePictures(root .. "/b.sdr", { { op = { kind = "image", path = ref } } })
    ok(io.open(BookInk.picturePath(root .. "/b.sdr", ref), "rb") ~= nil, "prune: a picture in use stays")
    BookInk.prunePictures(root .. "/b.sdr", {})
    ok(io.open(BookInk.picturePath(root .. "/b.sdr", ref), "rb") == nil, "prune: an unused one goes")
    os.execute("rm -rf '" .. root .. "'")
end

-- ---- a book's pictures stay out of Kobo's library ----------------------------------------------
-- Kobo's software lists every .png/.jpg it finds as a book, the book's folder
-- (<book>.sdr) included: a picture is kept there under a name that is not an image's.
do
    local root = os.tmpname(); os.remove(root)
    os.execute("mkdir -p '" .. root .. "/pics' '" .. root .. "/a.sdr'")
    local function exists(p) local h = io.open(p, "rb"); if h then h:close() end; return h ~= nil end
    local function ls(dir)
        local out = {}
        local h = io.popen("ls '" .. dir .. "' 2>/dev/null")
        for line in h:lines() do out[#out + 1] = line end
        h:close()
        return out
    end
    local function imageNamed(dir)
        for _i, n in ipairs(ls(dir)) do if n:lower():match("%.png$") or n:lower():match("%.jpe?g$") then return n end end
    end
    local pic = root .. "/pics/sticker.png"
    local f = io.open(pic, "wb"); f:write(string.rep("y", 200)); f:close()
    local sdr = root .. "/a.sdr"
    local dir = BookInk.picturesDir(sdr)
    local ref = BookInk.keepPicture(sdr, pic)
    ok(ref:match("^@book/.+%.png$") ~= nil, "kobo: the ink still names it as a .png (" .. ref .. ")")
    ok(imageNamed(dir) == nil and #ls(dir) == 1, "kobo: on disk it is not named as an image (" .. tostring(ls(dir)[1]) .. ")")
    ok(BookInk.picturePath(sdr, ref):sub(-#BookInk.PICTURE_SUFFIX) == BookInk.PICTURE_SUFFIX
        and exists(BookInk.picturePath(sdr, ref)), "kobo: and its ink finds it")
    ok(BookInk.keepPicture(sdr, BookInk.picturePath(sdr, ref)) == ref, "kobo: one already there keeps its name in the ink")
    -- a book as an earlier Ink Away left it: the picture under its own name
    local old_name = ref:sub(#"@book/" + 1)
    os.rename(BookInk.picturePath(sdr, ref), dir .. "/" .. old_name)
    ok(exists(BookInk.picturePath(sdr, ref)) and BookInk.picturePath(sdr, ref) == dir .. "/" .. old_name,
        "kobo: a picture an earlier Ink Away kept still shows before it is renamed")
    ok(BookInk.hidePictures(sdr) == 1 and imageNamed(dir) == nil, "kobo: opening the book renames it out of Kobo's library")
    ok(exists(BookInk.picturePath(sdr, ref)), "kobo: and its ink, unchanged, finds it under the new name")
    ok(BookInk.hidePictures(sdr) == 0, "kobo: renamed once")
    -- placed again while the old copy is still there: renamed, not copied twice
    os.rename(BookInk.picturePath(sdr, ref), dir .. "/" .. old_name)
    ok(BookInk.keepPicture(sdr, pic) == ref and imageNamed(dir) == nil and #ls(dir) == 1,
        "kobo: placing it again moves the old copy instead of making a second")
    -- both names there (copied back by hand): the image-named one goes
    local c = io.open(dir .. "/" .. old_name, "wb"); c:write("y"); c:close()
    BookInk.hidePictures(sdr)
    ok(imageNamed(dir) == nil and #ls(dir) == 1, "kobo: with both, only the hidden one stays")
    -- pruning sees the hidden name as the ink's
    BookInk.prunePictures(sdr, { { op = { kind = "image", path = ref } } })
    ok(exists(BookInk.picturePath(sdr, ref)), "kobo: prune keeps a picture in use")
    BookInk.prunePictures(sdr, {})
    ok(not exists(BookInk.picturePath(sdr, ref)), "kobo: and removes it once unused")
    os.execute("rm -rf '" .. root .. "'")
end

-- ---- a book's annotations to the trash and back ------------------------------------------------
do
    local Trash = require("ink/trash")
    local root = os.tmpname(); os.remove(root)
    os.execute("mkdir -p '" .. root .. "/lib' '" .. root .. "/book.sdr' '" .. root .. "/pics'")
    local lib, sdr = root .. "/lib", root .. "/book.sdr"
    local function exists(p) local f = io.open(p, "rb"); if f then f:close() end; return f ~= nil end
    local ko = sdr .. "/metadata.epub.lua"
    local k = io.open(ko, "wb"); k:write("return {}"); k:close()
    local pic = root .. "/pics/p.png"
    local f = io.open(pic, "wb"); f:write("png"); f:close()
    local ref = BookInk.keepPicture(sdr, pic)
    local stroke = { a = { page = 1, x = 1, y = 1 }, op = { kind = "ink", width = 2, alpha = 255, pts = { 1, 1, 5, 5 } } }
    local image = { a = { page = 1, x = 1, y = 1 }, op = { kind = "image", path = ref, x = 0, y = 0, w = 10, h = 10 } }
    BookInk.save(sdr, { version = 1, items = { stroke, image } })
    BookInk.save(sdr, { version = 1, items = { stroke, image } })   -- leaves a .old as well
    ok(exists(BookInk.path(sdr) .. ".old"), "trash: a backup to go too")

    local item = Trash.putBookInk(lib, sdr, { name = "The Book", book = root .. "/book.epub" })
    ok(item and item.kind == "bookink" and item.name == "The Book", "trash: the book's annotations are in")
    ok(not BookInk.exists(sdr) and not exists(BookInk.path(sdr) .. ".old"), "trash: its ink file and backup left the book")
    ok(not exists(BookInk.picturePath(sdr, ref)), "trash: its pictures too")
    ok(exists(ko), "trash: KOReader's own file stays")
    ok(BookInk.load(sdr).items[1] == nil, "trash: the book reads as having no ink")
    ok(#Trash.list(lib) == 1 and Trash.list(lib)[1].id == item.id, "trash: listed")

    -- ink made since is kept when they come back, the two put together
    local fresh = { a = { page = 2, x = 3, y = 3 }, op = { kind = "ink", width = 2, alpha = 255, pts = { 3, 3, 9, 9 } } }
    BookInk.save(sdr, { version = 1, items = { fresh }, notes = "/notes.inkn" })
    local back = Trash.restore(lib, item.id)
    ok(back == sdr, "restore: back in the book's folder (the book file is gone, so its old folder)")
    local data = BookInk.load(sdr)
    ok(#data.items == 3 and data.notes == "/notes.inkn", ("restore: joined with what was made since (%d items)"):format(#data.items))
    ok(exists(BookInk.picturePath(sdr, ref)), "restore: the pictures are back")
    ok(#Trash.list(lib) == 0, "restore: gone from the trash")

    -- deleted for good
    item = Trash.putBookInk(lib, sdr, { name = "The Book" })
    ok(item ~= nil, "forget: in again")
    Trash.forget(lib, item.id)
    ok(#Trash.list(lib) == 0 and not exists(lib .. "/" .. Trash.DIR .. "/" .. item.id), "forget: gone for good")
    ok(Trash.putBookInk(lib, sdr, { name = "x" }) == nil, "trash: nothing to move, nothing done")
    os.execute("rm -rf '" .. root .. "'")
end

-- ---- the highlights a path crosses, as KOReader drew them (#21) -----------------
do
    local Book = require("ink/reader/book")
    local h1 = { text = "first", pos0 = "a", pos1 = "b", drawer = "lighten" }
    local h2 = { text = "second", pos0 = "c", pos1 = "d", drawer = "lighten" }
    local note = { text = "a note", pos0 = "e", pos1 = "f" }
    -- a reflowing book: the boxes are on the screen
    local view = { highlight = { visible_boxes = {
        { index = 1, rect = { x = 100, y = 100, w = 200, h = 30 } },
        { index = 1, rect = { x = 100, y = 140, w = 80, h = 30 } },   -- its second line
        { index = 2, rect = { x = 400, y = 300, w = 20, h = 30 } },   -- a short one
    } } }
    function view:screenToPageTransform(pos) pos.page = 1; return pos end
    local ui = { rolling = true, view = view, annotation = { annotations = { h1, h2, note } } }
    local b = setmetatable({ ui = ui }, Book)
    local hits = b:highlightsAt({ 50, 115, 350, 115 }, 4)
    ok(#hits == 1 and hits[1] == h1, "highlights: a stroke across the first highlights it, once for its two lines")
    hits = b:highlightsAt({ 300, 315, 600, 315 }, 4)
    ok(#hits == 1 and hits[1] == h2, "highlights: a short highlight between two far points is still crossed")
    hits = b:highlightsAt({ 50, 250, 600, 250 }, 4)
    ok(#hits == 0, "highlights: a stroke between them crosses none")
    hits = b:highlightsAt({ 150, 97 }, 4)
    ok(#hits == 1 and hits[1] == h1, "highlights: a point just above one, within the eraser's reach, counts")
    hits = b:highlightsAt({ 50, 115, 350, 115, 410, 330 }, 4)
    ok(#hits == 2, "highlights: one stroke can cross both")
    ui.view.highlight.visible_boxes = {}
    ok(#b:highlightsAt({ 50, 115, 350, 115 }, 4) == 0, "highlights: none drawn, none crossed")
    -- a fixed page zoomed in: page coordinates, the reach scaled with them
    local pview = { state = { zoom = 2 }, highlight = { visible_boxes = {
        { index = 1, rect = { x = 50, y = 50, w = 100, h = 15 } } } } }
    function pview:screenToPageTransform(pos) return { x = pos.x / 2, y = pos.y / 2, page = 1 } end
    local pb = setmetatable({ ui = { paging = true, view = pview, annotation = { annotations = { h1 } } } }, Book)
    ok(#pb:highlightsAt({ 120, 130 }, 4) == 1, "highlights (PDF): inside the box on the zoomed page")
    ok(#pb:highlightsAt({ 120, 175 }, 4) == 0, "highlights (PDF): the reach is in page coordinates, not more")
end

-- ---- pinned ink: it keeps its page number and its spot on the screen --------------------------
do
    local doc = rollingDoc()
    doc.size = function() return 1000, 1400 end
    doc.pageCount = function() return 200 end
    local note = { kind = "ink", style = "solid", width = 4, alpha = 255, pts = { 200, 700, 260, 760 }, pin = true }
    local item = Place.pinned(note, doc, 3)
    ok(item and item.a.pg == 3 and math.abs(item.a.fx - 0.2) < 0.01 and math.abs(item.a.fy - 0.5) < 0.01,
        "pin: kept as a page number and fractions of the screen")
    ok(item.a.xp0 == nil, "pin: with no word to follow")
    ok(item.op.pin == true, "pin: the item remembers it is pinned (the button shows it)")
    local back = Place.place(item, doc)
    local bx, by = bbox(back)
    local ox, oy = bbox(note)
    ok(math.abs(bx - ox) < 1.5 and math.abs(by - oy) < 1.5, "pin: placed back where it was drawn")
    ok(Place.pageOf(item, doc) == 3, "pin: on page 3")
    -- the text is laid out again, a bigger font: every word moves to other pages. It stays
    doc.words.w1.page, doc.words.w1.box = 4, { x = 40, y = 520, w = 90, h = 30 }
    doc.words.w2.page = 5
    ok(Place.pageOf(item, doc) == 3, "pin: still on page 3 after a reflow")
    local again = Place.place(item, doc)
    local ax, ay = bbox(again)
    ok(math.abs(ax - bx) < 1 and math.abs(ay - by) < 1, "pin: and at the same spot")
    -- another screen: the same place by fractions
    doc.size = function() return 2000, 2800 end
    local big = Place.place(item, doc)
    local Canvas = require("ink/canvas")
    local sx0, sy0 = Canvas.opBox(back)
    local gx, gy = Canvas.opBox(big)
    ok(math.abs(gx - 2 * sx0) <= 1 and math.abs(gy - 2 * sy0) <= 1, "pin: a bigger screen keeps it in the same place")
    doc.size = function() return 1000, 1400 end
    -- a book laid out shorter than the page it was pinned to
    doc.pageCount = function() return 2 end
    ok(Place.pageOf(item, doc) == 2, "pin: past the last page it is on the last page, not lost")
    doc.pageCount = function() return 200 end
    -- a piece cut from a pinned shape stays pinned
    local piece = { kind = "ink", style = "solid", width = 4, alpha = 255, pts = { 210, 710, 230, 730 } }
    local pa = Place.anchorWith(piece, doc, item.a)
    ok(pa and pa.a.pg == 3, "pin: a piece cut from it stays pinned")
    -- no pin without a screen to take fractions of: anchored as usual
    local plain = rollingDoc()
    ok(Place.pinned({ kind = "ink", width = 3, pts = { 100, 205, 150, 205 } }, plain, 3).a.xp0 == "w1",
        "pin: a book that cannot say its size anchors to the word as usual")
    -- a fixed-page book has nothing to pin to
    local pdf = { kind = "paging", zoom = 1 }
    function pdf:toPage(x, y) return 7, x, y, 1 end
    ok(Place.pinned({ kind = "ink", width = 3, pts = { 10, 10, 20, 20 } }, pdf, 7).a.page == 7, "pin: a PDF is anchored by page as usual")
    -- the pin comes off: anchored to the nearest word at the spot it has now
    local free = Place.anchor({ kind = "ink", style = "solid", width = 4, alpha = 255, pts = { 300, 405, 380, 405 } }, rollingDoc())
    ok(free.a.xp0 == "w2" and free.a.pg == nil, "pin: unpinned, it follows a word again")
end

-- ---- the book: what can be pinned, and what saving keeps pinned ---------------------------
do
    local Book = require("ink/reader/book")
    local doc = rollingDoc()
    doc.size = function() return 1000, 1400 end
    doc.pageCount = function() return 200 end
    local function newBook(view_mode, count)
        local ui = { paging = false, view = { view_mode = view_mode },
            document = { getCurrentPage = function() return 3 end, getPageCount = function() return 200 end,
                getVisiblePageCount = function() return count or 1 end } }
        local b = setmetatable({ ui = ui, rev = 0, has_file = true }, Book)
        b._doc = doc
        b._data = { version = 1, items = {} }
        return b
    end
    ok(newBook("page"):canPin(), "book: a reflowing book showing one page can pin")
    ok(not newBook("scroll"):canPin(), "book: not in continuous scroll")
    ok(not newBook("page", 2):canPin(), "book: not with two pages side by side")
    local pdf = setmetatable({ ui = { paging = true, view = {} }, rev = 0 }, Book)
    ok(not pdf:canPin(), "book: not a fixed-page book")
    local b = newBook("page")
    local pinned = { kind = "ink", style = "solid", width = 4, alpha = 255, pts = { 200, 700, 260, 760 }, pin = true }
    local loose = { kind = "ink", style = "solid", width = 4, alpha = 255, pts = { 100, 205, 150, 205 } }
    local map = b:setPageOps({ pinned, loose }, {}, {})
    ok(map[pinned].a.pg == 3, "book: a pinned drawing is saved against its page")
    ok(map[loose].a.xp0 == "w1", "book: another is saved against its word")
    -- shown again (as the reader opens it), the button still reads pinned
    local placed = b:pageOps()
    local pins = 0
    for _, op in ipairs(placed.ops) do if op.pin then pins = pins + 1 end end
    ok(pins == 1, "book: shown again, the pinned one still says it is pinned")
    -- unpinned in the annotation mode (the button), it is saved against a word
    local copy = {}
    for k, v in pairs(placed.ops[1]) do copy[k] = v end
    local was_pinned = copy.pin
    copy.pin = nil
    local m2 = b:setPageOps({ copy }, {}, placed.items)
    ok(was_pinned and m2[copy].a.pg == nil and m2[copy].a.xp0 ~= nil, "book: unpinned, it is saved against a word again")
end

-- ---- the book laid out again for its rooms, with KOReader's partial re-layout -------------
-- (on by default on readers: a part of the book is laid out again only when one of
-- its pages is drawn, so the page shown is drawn before the room is checked)
do
    local Book = require("ink/reader/book")
    local function newBook(delayed)
        local seen = { events = {}, drawn = 0, told = 0 }
        local document = {
            getPageCount = function() return 200 end,
            isRerenderingDelayed = function() return delayed end,
            drawCurrentView = function(_d, target, x, y, rect)
                seen.drawn = seen.drawn + 1
                seen.target, seen.rect = target, rect
            end,
        }
        local ui = { paging = false, document = document,
            view = { visible_area = { x = 0, y = 0, w = 600, h = 800 } },
            rolling = { handlePartialRerendering = function()
                ok(seen.drawn > 0, "rooms: KOReader is told after the page was drawn")
                seen.told = seen.told + 1
            end },
            handleEvent = function(_ui, ev) seen.events[#seen.events + 1] = tostring(ev.handler or ev.name) end }
        local b = setmetatable({ ui = ui, rev = 0 }, Book)
        return b, seen
    end
    local b, seen = newBook(true)
    b._blocks = { key = "old" }
    b:relayout()
    ok(seen.events[1] and seen.events[1]:find("ApplyStyleSheet", 1, true) ~= nil, "rooms: the book's style rules are applied again")
    ok(seen.drawn == 1 and seen.told == 1, "rooms: with the partial re-layout, the page shown is drawn and KOReader told")
    ok(seen.rect and seen.rect.w == 600 and seen.target and seen.target:getWidth() == 1,
        "rooms: drawn off the screen, at the page's size")
    ok(b._blocks == nil and b.rev == 1, "rooms: what was found in the old layout is forgotten")
    local b2, seen2 = newBook(false)
    b2:relayout()
    ok(seen2.drawn == 0 and seen2.told == 0, "rooms: laid out whole at once, nothing is drawn")
end

-- ---- ink drawn on another reader keeps its size against the text (#133) -----
do
    local function w(op) local x0, x1 = math.huge, -math.huge
        for i = 1, #op.pts, 2 do x0 = math.min(x0, op.pts[i]); x1 = math.max(x1, op.pts[i]) end
        return x1 - x0 end
    local big = rollingDoc()
    big.unit = function() return 3.1 end           -- a Scribe: 1860 px across
    local stroke = { kind = "ink", style = "solid", width = 6, alpha = 255, pts = { 110, 190, 410, 190, 410, 260 } }
    local item = Place.anchor(stroke, big)
    ok(item.a.u == 3.1, "units: the item keeps the unit it was drawn at")
    local same = Place.place(item, big)
    ok(math.abs(w(same) - 300) < 1e-6 and same.width == 6, "units: on the same reader it is not scaled")
    -- a Kindle 10: 600 px across, its text a third as big; the word is there now
    local small = rollingDoc()
    small.unit = function() return 1.0 end
    small.words.w1.box = { x = 32, y = 64, w = 19, h = 6 }
    local placed = Place.place(item, small)
    local f = 1 / 3.1
    ok(math.abs(w(placed) - 300 * f) < 0.01, "units: scaled to the text of the smaller reader (" .. w(placed) .. ")")
    ok(math.abs(placed.width - 6 * f) < 0.01, "units: its line is thinner too")
    -- (its first point: where the word puts it, then that far from it, scaled)
    local px, py, sx, sy = placed.pts[1], placed.pts[2], same.pts[1], same.pts[2]
    ok(math.abs(px - (32 + (sx - 100) * f)) < 0.01 and math.abs(py - (64 + (sy - 200) * f)) < 0.01,
        "units: its distance from its word is scaled too")
    ok(item.a.u == 3.1 and item.a.dx == 3 and item.a.dy == -17, "units: the item itself is never changed")
    -- old ink, saved without a unit, is placed as it was
    local old = Place.anchor(stroke, rollingDoc())
    ok(old.a.u == nil and math.abs(w(Place.place(old, small)) - 300) < 1e-6, "units: ink without a unit is not scaled")
    -- a fixed-page book is in page units already
    local pd = { kind = "paging" }
    function pd.toPage(_, x, y) return 1, x, y, 1 end
    function pd.toScreen(_, _p, x, y) return x, y, 1 end
    pd.unit = function() return 3.1 end
    local pi = Place.anchor(stroke, pd)
    ok(pi.a.u == nil, "units: a fixed-page book's ink gets no unit")
end

-- Short notes on highlights (ink/reader/shortnote.lua): written as version 3, read
-- back, joined by the newest, and enough to keep the file.
do
    local function note(x, t) return { ops = { { kind = "ink", width = 5, pts = { x, 1, x + 9, 9 } } }, sw = 1264, t = t } end
    local d = BookInk.new()
    ok(BookInk.empty(d), "short: an empty book")
    d.hl_short = { ["2026-12-29 10:00:00"] = note(1, 5) }
    ok(not BookInk.empty(d), "short: a note keeps the file")
    local back = require("ink/project").decode(BookInk.encode(d))
    ok(back.version == 3 and back.hl_short["2026-12-29 10:00:00"].ops[1].pts[3] == 10, "short: written and read back")
    d.hl_short = {}
    ok(require("ink/project").decode(BookInk.encode(d)).version == 1, "short: without notes the version is as before")
    local m = BookInk.mergeShort({ a = note(1, 5), b = note(2, 1) }, { a = note(3, 4), c = note(4, 1) })
    ok(m.a.ops[1].pts[1] == 1 and m.b and m.c, "short: both copies' notes, the newest of one in both")
    ok(BookInk.mergeShort(nil, nil) == nil, "short: none")
end

print(("bookink: %d checks, %d failures"):format(checks, failures))
os.exit(failures == 0 and 0 or 1)
