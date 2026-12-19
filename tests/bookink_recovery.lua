-- A book's ink with a big head (#129): written so it loads, checked before it
-- takes the last file's place, and every file the fault left behind repaired and
-- brought back with nothing lost or doubled.
--   luajit tests/bookink_recovery.lua
package.path = "./?.lua;./tests/mock/?.lua;" .. package.path
local BookInk = require("ink/reader/bookink")
local Project = require("ink/project")

local checks, failures = 0, 0
local function ok(cond, what)
    checks = checks + 1
    if not cond then failures = failures + 1; print("FAIL: " .. what) end
end

local root = os.tmpname(); os.remove(root)
os.execute("mkdir -p '" .. root .. "'")
local folders = 0
local function folder()
    folders = folders + 1
    local d = root .. "/b" .. folders .. ".sdr"
    os.execute("mkdir -p '" .. d .. "'")
    return d
end
local function write(p, s) local f = assert(io.open(p, "wb")); f:write(s); f:close() end
local function read(p) local f = io.open(p, "rb"); if not f then return nil end local s = f:read("*a"); f:close(); return s end
local function exists(p) return read(p) ~= nil end

local function eq(a, b)
    if type(a) ~= type(b) then return false end
    if type(a) ~= "table" then return a == b end
    for k, v in pairs(a) do if not eq(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end

local function item(i, y)
    return { op = { kind = "ink", style = "solid", width = 3, alpha = 255, pts = { i, y or 1, i + 1, 2 } },
             a = { xp0 = "/body/p[" .. i .. "]/text().0", dx = 1, dy = 2 } }
end
local function mark(i)
    return { id = "y12_1_" .. i, frag = 12, text = 1, off = i, word = "w\"{}", lead = true, node_md5 = ("a"):rep(32),
             steps = { { name = "body", idx = 1 }, { name = "p", idx = i } } }
end
local function room(i) return { id = "r" .. i, kind = "band", xp = "/body/p[" .. i .. "]/text().0", h = 80 } end
local function ink(o)
    local d = { version = 1, items = {} }
    for i = 1, o.items or 0 do d.items[i] = item(i) end
    if o.marks then d.exact_marks = {}; for i = 1, o.marks do d.exact_marks[i] = mark(i) end end
    if o.rooms then d.rooms = {}; for i = 1, o.rooms do d.rooms[i] = room(i) end end
    if o.hl then d.hl_notes = {}; for i = 1, o.hl do d.hl_notes["2026-01-01 " .. i] = "note {" .. i .. "}" end end
    if o.board then
        d.board = "/x/board.inkaway"; d.board_marks = {}
        for i = 1, o.board do d.board_marks[i] = { id = "m" .. i, xp0 = "a" .. i, xp1 = "b" .. i } end
    end
    d.notes = o.notes
    return d
end
local FIELDS = { "items", "exact_marks", "rooms", "hl_notes", "board", "board_marks", "notes" }
local function same(a, b)
    for _, k in ipairs(FIELDS) do if not eq(a[k], b[k]) then return false, k end end
    return true
end

-- What 4.5.3 to 4.7.2 wrote: the head's last character cut off, then the items.
local function oldEncode(d)
    local head = Project.encode({ version = d.exact_marks and 2 or 1, notes = d.notes, rooms = d.rooms,
        exact_marks = d.exact_marks, hl_notes = d.hl_notes, board = d.board, board_marks = d.board_marks })
    local parts, costs, total = {}, {}, 0
    for i, it in ipairs(d.items) do
        parts[i] = Project.encode(it):sub(8); costs[i] = Project.cost(parts[i]); total = total + costs[i]
    end
    if total <= Project.ROOM then return head:sub(1, -2) .. '["items"]={' .. table.concat(parts, ",") .. "},}" end
    return head:sub(1, -2) .. '["items"]=' .. Project.listOf(parts, costs) .. ",}"
end
local function broken(s) return load(s, "x", "t", {}) == nil end

-- ---- every head field, either side of the limits, saves and loads -------------------
do
    local cases = {
        { items = 0, rooms = 1 }, { items = 3 }, { items = 6794, marks = 735, rooms = 500 },
        { items = 1, marks = 3000 }, { items = 1, rooms = 9000 }, { items = 1, hl = 25000 },
        { items = 1, board = 8000 }, { items = 0, marks = 6000 }, { items = 20000, marks = 4000, rooms = 4000, hl = 4000, board = 400 },
        { items = 5, notes = "/a \"b\" {c}\n\\d" },
    }
    for _, n in ipairs({ 700, 800, 850, 870, 880, 890, 900, 950, 1100 }) do cases[#cases + 1] = { items = 4, marks = n } end
    for _, n in ipairs({ 2800, 3000, 3300, 4000 }) do cases[#cases + 1] = { items = 4, rooms = n } end
    for i, c in ipairs(cases) do
        local d, data = folder(), ink(c)
        local saved = BookInk.save(d, data)
        local back = BookInk.load(d)
        local good, k = same(data, back)
        ok(saved and good and not back.recovered and not back.repaired and not back.unreadable,
            "case " .. i .. ": saved and read back the same (" .. tostring(k) .. ")")
        ok(BookInk.save(d, back) and same(data, BookInk.load(d)) and not exists(d .. "/inkaway.lua.unreadable"),
            "case " .. i .. ": and again, with its backup")
        if data.exact_marks then ok(eq(BookInk.peekMarks(d), data.exact_marks), "case " .. i .. ": the marks alone read too") end
    end
end

-- ---- a value that is not a number never makes a file unreadable ---------------------
do
    local d, data = folder(), ink({ items = 2 })
    data.items[1].op.pts = { 0 / 0, math.huge, -math.huge, -(0 / 0) }
    BookInk.save(d, data)
    local back = BookInk.load(d)
    ok(#back.items == 2 and back.items[1].op.pts[1] == 0 and back.items[1].op.pts[2] == 0, "nan and inf are written as 0")
    local bytes = {}
    for i = 0, 255 do bytes[#bytes + 1] = string.char(i) end
    local all = table.concat(bytes) .. 'return t end)(["items"]=' .. "\\"
    d, data = folder(), ink({ items = 1, marks = 1000 })
    data.notes, data.items[1].op.text = all, all
    BookInk.save(d, data)
    back = BookInk.load(d)
    ok(back.notes == all and back.items[1].op.text == all and not back.repaired, "every byte in a string comes back")
end

-- ---- the files the fault wrote are repaired, with nothing lost ----------------------
local CASES = { { items = 6794, marks = 735, rooms = 1500 }, { items = 3, marks = 1000 }, { items = 0, marks = 1200 },
    { items = 2, rooms = 4000 }, { items = 9000, hl = 25000, notes = "/n" }, { items = 1, board = 9000 } }
for i, c in ipairs(CASES) do
    local d, data = folder(), ink(c)
    local text = oldEncode(data)
    ok(broken(text), "old " .. i .. ": the old writer's file does not load (the fault)")
    write(d .. "/inkaway.lua", text)
    if data.exact_marks then ok(eq(BookInk.peekMarks(d), data.exact_marks), "old " .. i .. ": its marks read before the book opens") end
    local seen = BookInk.read(d .. "/inkaway.lua")
    ok(same(data, seen) and read(d .. "/inkaway.lua") == text and not exists(d .. "/inkaway.lua.recovered"),
        "old " .. i .. ": read() repairs it and changes nothing")
    ok(BookInk.valid(d .. "/inkaway.lua"), "old " .. i .. ": the cloud sync takes it")
    local back = BookInk.load(d)
    local good, k = same(data, back)
    ok(good and not back.unreadable, "old " .. i .. ": repaired with everything (" .. tostring(k) .. ")")
    ok(not broken(read(d .. "/inkaway.lua")), "old " .. i .. ": written again, loading")
    ok(read(d .. "/inkaway.lua.recovered") == text, "old " .. i .. ": the damaged file is kept")
    BookInk.load(d)
    ok(not exists(d .. "/inkaway.lua.recovered.2"), "old " .. i .. ": once")
end

-- ---- what a reader already hit has: two set aside, and nothing or new ink -----------
local function hit(data, older)
    local d = folder()
    write(d .. "/inkaway.lua.unreadable.2", oldEncode(older or data))
    os.execute("touch -t 202601010000 '" .. d .. "/inkaway.lua.unreadable.2'")
    write(d .. "/inkaway.lua.unreadable", oldEncode(data))
    return d
end
do
    local data = ink({ items = 6794, marks = 735, rooms = 500 })
    local d = hit(data)
    ok(BookInk.hasAside(d) and eq(BookInk.peekMarks(d), nil), "hit: only the copies are there")
    local back = BookInk.load(d)
    ok(same(data, back) and back.recovered == 6794, "hit: all of it back, once")
    ok(not BookInk.hasAside(d) and exists(d .. "/inkaway.lua.recovered") and exists(d .. "/inkaway.lua.recovered.2"),
        "hit: both copies kept as recovered")
    local again = BookInk.load(d)
    ok(same(data, again) and not again.recovered, "hit: the next opening changes nothing")

    -- ink, a room and a mark made after the reset are all kept, the old ink first
    d = hit(data)
    local new = ink({ items = 0 })
    new.items[1] = item(90001)
    new.rooms = { room(90001) }
    new.exact_marks = { mark(90001) }
    BookInk.save(d, new)
    back = BookInk.load(d)
    ok(#back.items == 6795 and eq(back.items[1], data.items[1]) and eq(back.items[6795], new.items[1]),
        "new ink since: both, old first")
    ok(#back.exact_marks == 736, "new ink since: every mark")
    local ids = {}
    for _, r in ipairs(back.rooms) do ids[r.id] = true end
    ok(ids.r1 and ids.r500 and ids.r90001, "new ink since: every room")

    -- the older copy still holds strokes erased, and places from before room was
    -- made: neither comes back over the newer one
    local older = ink({ items = 100, marks = 1000 })
    local newer = ink({ items = 100, marks = 1000 })
    for _ = 1, 3 do table.remove(newer.items, 10) end
    for i = 1, 40 do newer.items[i].a = { xp0 = "/moved/" .. i } end
    d = hit(newer, older)
    back = BookInk.load(d)
    ok(same(newer, back), "generations: the newer copy, nothing erased or moved back")

    older = ink({ items = 40, marks = 1000, rooms = 3 })
    newer = ink({ items = 40, marks = 1000 })
    back = BookInk.load(hit(newer, older))
    ok(back.rooms == nil, "generations: a room removed since stays removed")

    -- two that share little are both kept
    local first, second = ink({ items = 50, marks = 1000 }), ink({ items = 0, marks = 1000 })
    for i = 1, 30 do second.items[i] = item(1000 + i, 9) end
    d = hit(second, first)
    ok(#BookInk.load(d).items == 80, "two different inks: both")

    -- already brought back by hand (keys in another order, some erased since)
    d = hit(data)
    local mine = ink({ items = 6794, marks = 735, rooms = 500 })
    for _ = 1, 20 do table.remove(mine.items) end
    write(d .. "/inkaway.lua", BookInk.encode(Project.decode(Project.encode(mine))))
    back = BookInk.load(d)
    ok(#back.items == 6774 and not back.recovered, "recovered by hand: nothing doubled or brought back")
    ok(not BookInk.hasAside(d) and exists(d .. "/inkaway.lua.recovered"), "recovered by hand: the copies are kept")

    -- only partly recovered by hand: the rest comes back
    d = hit(data)
    local part = ink({ items = 3000 })
    BookInk.save(d, part)
    back = BookInk.load(d)
    ok(#back.items == 6794 and #back.exact_marks == 735 and #back.rooms == 500, "partly recovered by hand: the rest joins")

    -- the two broken files still under their own names (not yet set aside)
    d = folder()
    write(d .. "/inkaway.lua", oldEncode(data)); write(d .. "/inkaway.lua.old", oldEncode(data))
    ok(same(data, BookInk.load(d)) and not BookInk.hasAside(d), "both files broken: repaired in place")
end

-- ---- the saving of recovered ink fails: the copies stay where they are --------------
do
    local data = ink({ items = 10, marks = 1000 })
    local d = hit(data)
    local loads = Project.loads
    Project.loads = function() return false end
    local back = BookInk.load(d)
    ok(same(data, back) and BookInk.hasAside(d), "not saved: shown, and the copies stay as they are")
    Project.loads = loads
    ok(same(data, BookInk.load(d)) and not BookInk.hasAside(d), "next time it is saved")
end

-- ---- a text that would not load never takes the last file's place -------------------
do
    local d, data = folder(), ink({ items = 5, marks = 1500 })
    BookInk.save(d, data); data.items[6] = item(6); BookInk.save(d, data)
    local file, old = read(d .. "/inkaway.lua"), read(d .. "/inkaway.lua.old")
    local loads = Project.loads
    Project.loads = function() return false end
    data.items[7] = item(7)
    local saved, why = BookInk.save(d, data)
    local dir, why2 = BookInk.saveAny({ d, folder() }, data)
    Project.loads = loads
    ok(not saved and why == "encode" and dir == nil and why2 == "encode", "refused, and says why")
    ok(read(d .. "/inkaway.lua") == file and read(d .. "/inkaway.lua.old") == old, "the file and its backup are untouched")
    ok(exists(d .. "/inkaway.lua.rejected"), "what was refused is kept to look at")
end

-- ---- files that really are damaged --------------------------------------------------
do
    local garbage = { "", "return {", "return {{{ not lua", "\0\0\0\0", oldEncode(ink({ items = 9, marks = 1000 })):sub(1, 30000),
        oldEncode(ink({ items = 9000, marks = 1000 })):sub(1, -5000), "return 7", 'return {["version"]=1}' }
    for i, g in ipairs(garbage) do
        local d = folder()
        write(d .. "/inkaway.lua", g)
        local back = BookInk.load(d)
        ok(#back.items == 0 and back.unreadable == d and not back.read_only, "damaged " .. i .. ": empty, and says so")
        ok(read(d .. "/inkaway.lua") == g and read(d .. "/inkaway.lua.unreadable") == g,
            "damaged " .. i .. ": left in place, and copied")
        ok(BookInk.save(d, back) and read(d .. "/inkaway.lua") == g, "damaged " .. i .. ": nothing drawn, nothing removed")
        BookInk.load(d); BookInk.load(d)
        ok(not exists(d .. "/inkaway.lua.unreadable.2"), "damaged " .. i .. ": copied once")
        back = BookInk.load(d)
        back.items[1] = item(1)
        ok(BookInk.save(d, back) and #BookInk.load(d).items == 1 and read(d .. "/inkaway.lua.unreadable") == g,
            "damaged " .. i .. ": new ink is kept, the copy too")
    end
    -- no copy can be made: nothing may be written over it
    local d = folder()
    write(d .. "/inkaway.lua", "return {")
    os.execute("mkdir '" .. d .. "/inkaway.lua.unreadable.tmp'")
    local back = BookInk.load(d)
    ok(back.read_only and not BookInk.save(d, back) and read(d .. "/inkaway.lua") == "return {",
        "no copy possible: read only, the file untouched")
    -- a newer Ink Away's is not touched
    d = folder()
    local newer = 'return {["version"]=9,["items"]={},}'
    write(d .. "/inkaway.lua", newer)
    back = BookInk.load(d)
    ok(back.read_only and read(d .. "/inkaway.lua") == newer and not BookInk.hasAside(d), "newer: shown only")
end

-- ---- merging (cloud sync, a moved book) ---------------------------------------------
do
    local d, data = folder(), ink({ items = 300 })
    for _, it in ipairs(data.items) do it.op.layer, it.op.color, it.a.ref, it.a.page = 1, 0, "w", 1 end
    local text = BookInk.encode(data)
    local gen = { text }
    for g = 2, 5 do gen[g] = BookInk.encode(Project.decode(gen[g - 1])) end
    for g = 2, 5 do
        write(d .. "/a", gen[1]); write(d .. "/b", gen[g])
        ok(#Project.decode(BookInk.merge(d .. "/a", d .. "/b")).items == 300, "merge: no stroke doubled, save " .. g)
    end
    local big = ink({ items = 100, marks = 1500 })
    write(d .. "/a", oldEncode(big)); write(d .. "/b", BookInk.encode(ink({ items = 1 })))
    local m = BookInk.merge(d .. "/a", d .. "/b")
    ok(m and not broken(m) and #Project.decode(m).exact_marks == 1500, "merge: a broken cloud copy comes out whole")
end

-- ---- the copies move with the ink ---------------------------------------------------
do
    local src, dst = folder(), folder()
    BookInk.save(src, ink({ items = 2 }))
    write(src .. "/inkaway.lua.recovered", "r"); write(src .. "/inkaway.lua.unreadable", "return {")
    ok(BookInk.transfer(src, dst, false), "move")
    ok(read(dst .. "/inkaway.lua.recovered") == "r" and exists(dst .. "/inkaway.lua.unreadable")
        and not exists(src .. "/inkaway.lua.recovered") and not exists(src .. "/inkaway.lua.unreadable"),
        "move: nothing left behind to come back later")
    local third = folder()
    write(third .. "/inkaway.lua.recovered", "other")
    ok(BookInk.transfer(dst, third, true) and read(third .. "/inkaway.lua.recovered") == "other"
        and read(third .. "/inkaway.lua.recovered.2") == "r" and exists(dst .. "/inkaway.lua.recovered"),
        "copy: never over an earlier copy")
    local only, to = hit(ink({ items = 7, marks = 1000 })), folder()
    ok(BookInk.transfer(only, to, false) and #BookInk.load(to).items == 7, "move: a folder holding only copies")
end

-- ---- pictures a copy may still show are not removed ---------------------------------
do
    local d = folder()
    os.execute("mkdir -p '" .. d .. "/inkaway-pictures'")
    write(d .. "/inkaway-pictures/s.png.inkaway", "png")
    write(d .. "/inkaway.lua.unreadable", "return {")
    BookInk.prunePictures(d, {})
    ok(exists(d .. "/inkaway-pictures/s.png.inkaway"), "ink put aside: its pictures stay")
end

-- ---- a board's head is never cut either ---------------------------------------------
do
    local Model = require("ink/board/model")
    local m = Model.new()
    local list = {}
    for i = 1, 30000 do list[i] = "p" .. i end
    local s = m:serialize(600, 800, { book = "/b.epub", export = list })
    local back = Project.deserialize(s)
    ok(back and back.kind == "board" and #back.export == 30000, "board: a big head loads")
end

os.execute("chmod -R u+w '" .. root .. "'; rm -rf '" .. root .. "'")
print(string.format("bookink_recovery: %d checks, %d failures", checks, failures))
os.exit(failures == 0 and 0 or 1)
