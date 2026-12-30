-- The annotations index (ink/reader/annindex.lua): ink grouped into annotations,
-- read back against the ink (erased items go, new ones are found), the file,
-- and finding by kind, colour and words.
--   luajit tests/annindex.lua
package.path = "./?.lua;./tests/mock/?.lua;" .. package.path
local AnnIndex = require("ink/reader/annindex")

local checks, failures = 0, 0
local function ok(cond, what)
    checks = checks + 1
    if not cond then failures = failures + 1; print("FAIL: " .. what) end
end

local function stroke(x, y, w, h, extra)
    local op = { kind = "ink", width = 2, pts = { x, y, x + w, y + h } }
    for k, v in pairs(extra or {}) do op[k] = v end
    return op
end
local function item(op, page) return { op = op, a = { page = page or 1, x = 0, y = 0 } } end
local function opBox(op)
    local x0, y0 = math.huge, math.huge
    for i = 1, #(op.pts or {}), 2 do x0 = math.min(x0, op.pts[i]); y0 = math.min(y0, op.pts[i + 1]) end
    return x0, y0
end
local function placedOf(items, keys, kind)
    local out = {}
    for i, it in ipairs(items) do
        local p = it.op.pts
        out[#out + 1] = { key = keys[i], item = it, op = it.op, kind = (kind and kind[i]) or "ink",
            box = { math.min(p[1], p[3]), math.min(p[2], p[4]), math.max(p[1], p[3]), math.max(p[2], p[4]) } }
    end
    return out
end

-- keys: stable, an item like another gets its own
do
    local a = item(stroke(10, 10, 50, 5))
    local b = item(stroke(10, 10, 50, 5))
    local c = item(stroke(400, 400, 20, 20))
    ok(AnnIndex.itemKey(a) == AnnIndex.itemKey(item(stroke(10, 10, 50, 5))), "keys: the same item gives the same key")
    ok(AnnIndex.itemKey(a) ~= AnnIndex.itemKey(c), "keys: another item, another key")
    local keys, by_key = AnnIndex.keys({ a, b, c })
    ok(keys[1] ~= keys[2] and by_key[keys[1]] == a and by_key[keys[2]] == b, "keys: two alike are told apart")
    local cache = setmetatable({}, { __mode = "k" })
    local k1 = AnnIndex.keys({ a }, cache)
    ok(cache[a] == k1[1], "keys: kept for the next time")
end

-- grouping: near ink is one annotation, far ink another, a sticker alone unless touched
do
    local items = {
        item(stroke(100, 100, 200, 4)),          -- underline
        item(stroke(310, 90, 30, 20)),           -- its arrow, near
        item(stroke(100, 700, 80, 40)),          -- a margin note far below
        item(stroke(600, 100, 100, 100), nil),   -- a sticker near the underline but not touching
        item(stroke(100, 1200, 50, 10)),
        item(stroke(105, 1212, 50, 10)),         -- touches the one above
    }
    items[4].op.stk = "star"
    local keys = AnnIndex.keys(items)
    local placed = placedOf(items, keys, { "ink", "ink", "ink", "sticker", "ink", "ink" })
    local groups = AnnIndex.group(placed, 30)
    ok(#groups == 4, "group: four annotations (" .. #groups .. ")")
    ok(#groups[1] == 2 and groups[1][1].item == items[1], "group: an underline and its arrow are one, first")
    ok(#groups[2] == 1 and groups[2][1].kind == "sticker", "group: a sticker near ink stays its own")
    ok(#groups[3] == 1 and #groups[4] == 2, "group: down the page, the two touching strokes together")
    -- a sticker's writing (same group) is part of it, wherever it is
    items[3].op.group, items[4].op.group = 7, 7
    groups = AnnIndex.group(placedOf(items, keys, { "ink", "ink", "ink", "sticker", "ink", "ink" }), 30)
    ok(#groups == 3, "group: writing on a sticker belongs to it")
end

-- grouping: ink of several colours that touches is one annotation, found by
-- each of its colours; one split by colour by a test build is grouped again
do
    local items = {
        item(stroke(100, 100, 200, 40, { color = { 200, 0, 0 } })),
        item(stroke(150, 120, 200, 40, { color = { 190, 50, 50 } })),
        item(stroke(120, 110, 200, 40, { color = { 140, 50, 100 } })),
    }
    local keys = AnnIndex.keys(items)
    local groups = AnnIndex.group(placedOf(items, keys), 30)
    ok(#groups == 1, "group: a doodle in three colours is one annotation (" .. #groups .. ")")
    local e = AnnIndex.entry(groups[1], { page = 1 }, function() return 0, 0 end)
    local found = 0
    for _i, c in ipairs({ { 200, 0, 0 }, { 190, 50, 50 }, { 140, 50, 100 } }) do
        if AnnIndex.filter({ e }, { colour = AnnIndex.colourKey(c) })[1] == e then found = found + 1 end
    end
    ok(#e.cols == 3 and found == 3, "filter: each of its colours finds it (" .. found .. ")")
    local idx = { entries = { { keys = { keys[1] }, cols = { "c80000" }, kinds = "ink", cg = 1 },
        { keys = { keys[2], keys[3] }, cols = { "be3232", "8c3264" }, kinds = "ink" } } }
    local out, missing = AnnIndex.reconcile(idx, items)
    ok(#out == 0 and #missing == 3, "reconcile: a book with annotations split by colour is grouped again")
end

-- families of the magentas: plum and violet are purple, a bright one pink, a
-- dark crimson still red
do
    local function fam(c) return AnnIndex.family(AnnIndex.colourKey(c)) end
    ok(fam({ 0x8e, 0x2e, 0x6b }) == "purple", "family: a plum pen is purple (" .. fam({ 0x8e, 0x2e, 0x6b }) .. ")")
    ok(fam({ 140, 50, 100 }) == "purple", "family: another plum is purple")
    ok(fam({ 120, 40, 140 }) == "purple", "family: a violet is purple (" .. fam({ 120, 40, 140 }) .. ")")
    ok(fam({ 0x80, 0x00, 0xB0 }) == "purple", "family: the palette's Purple is purple")
    ok(fam({ 240, 100, 180 }) == "pink" and fam({ 0xF4, 0x8F, 0xB1 }) == "pink", "family: bright magentas are pink")
    ok(fam({ 150, 20, 30 }) == "red" and fam({ 190, 50, 50 }) == "red", "family: dark reds stay red")
end

-- an entry: its box, kinds, colours, the offsets that put each item back
do
    local items = {
        item(stroke(100, 100, 200, 4, { color = { 230, 30, 30 } })),
        item(stroke(310, 90, 30, 20)),
    }
    local keys = AnnIndex.keys(items)
    local placed = placedOf(items, keys)
    -- placed on the page 50 right, 20 down of where the item's op is
    for _i, p in ipairs(placed) do
        p.box = { p.box[1] + 50, p.box[2] + 20, p.box[3] + 50, p.box[4] + 20 }
    end
    placed[1].kind = "highlight"
    local e = AnnIndex.entry(placed, { page = 4, pages = 9, ch = "Two", chi = 2, words = "under these words" }, opBox)
    ok(e.x == 150 and e.y == 110 and e.w == 240 and e.h == 20, "entry: the box of its items")
    ok(e.kinds == "ink,highlight", "entry: its kinds in the browser's order (" .. e.kinds .. ")")
    ok(#e.cols == 2 and e.cols[1] == "f03030", "entry: its colours, coarsely (" .. table.concat(e.cols, " ") .. ")")
    -- item 1's op is at (100, 100) and drawn at (150, 120) on the page: (0, 10) in the entry
    ok(100 + e.offs[1] == 0 and 100 + e.offs[2] == 10, "entry: where item 1 goes")
    ok(AnnIndex.hasKind(e, "highlight") and not AnnIndex.hasKind(e, "note"), "entry: kinds asked by name")
end

-- against the ink: erased items go, an annotation with none left goes, new ones are found
do
    local items = { item(stroke(1, 1, 5, 5)), item(stroke(9, 9, 5, 5)), item(stroke(500, 500, 5, 5)) }
    local keys = AnnIndex.keys(items)
    local idx = { v = 1, entries = {
        { keys = { keys[1], keys[2] }, offs = { 0, 0, 8, 8 }, page = 1, y = 1 },
        { keys = { keys[3] }, offs = { 0, 0 }, page = 1, y = 500 },
    } }
    local new = item(stroke(700, 700, 5, 5))
    local entries, missing, _by, changed = AnnIndex.reconcile(idx, { items[2], new })
    ok(#entries == 1 and #entries[1].keys == 1 and entries[1].keys[1] == keys[2], "reconcile: erased items leave their annotation")
    ok(entries[1].offs[1] == 8 and entries[1].offs[2] == 8, "reconcile: the item left keeps its place")
    ok(#missing == 1 and missing[1] == new and changed, "reconcile: new ink is found, the index changed")
    entries, missing, _by, changed = AnnIndex.reconcile(idx, { items[2], new })
    ok(not changed and #missing == 1, "reconcile: nothing more to change the second time")
end

-- replacing a page's annotations by their items, not their page numbers
do
    local idx = { entries = {
        { keys = { "a", "b" }, page = 5, y = 1 }, { keys = { "c" }, page = 6, y = 1 }, { keys = { "d" }, page = 5, y = 9 },
    } }
    AnnIndex.replace(idx, { a = true, b = true, d = true }, { { keys = { "a" }, page = 7, y = 3 }, { keys = { "b", "d" }, page = 7, y = 1 } })
    ok(#idx.entries == 3 and idx.entries[1].keys[1] == "c" and idx.entries[2].keys[1] == "b", "replace: by item, in reading order")
end

-- the file
do
    local dir = os.tmpname()
    os.remove(dir)
    os.execute("mkdir -p '" .. dir .. "'")
    local idx = AnnIndex.load(dir)
    ok(#idx.entries == 0, "file: none yet, an empty index")
    idx.entries = { { keys = { "k1" }, offs = { 1.5, 2 }, page = 3, words = "it's \"quoted\"\n" } }
    ok(AnnIndex.save(dir, idx), "file: written")
    local back = AnnIndex.load(dir)
    ok(back.entries[1].words == "it's \"quoted\"\n" and back.entries[1].offs[1] == 1.5, "file: read back as it was")
    local f = io.open(dir .. "/" .. AnnIndex.FILE, "w"); f:write("return {"); f:close()
    ok(#AnnIndex.load(dir).entries == 0, "file: a damaged one is only a cache, started again")
    idx.entries = {}
    AnnIndex.save(dir, idx)
    ok(io.open(dir .. "/" .. AnnIndex.FILE) == nil, "file: no annotations, no file")
    -- the list of every book
    ok(AnnIndex.note(dir, "/b/one.epub", { title = "One", n = 3, sidecar = "/b/one.sdr" }), "registry: a book noted")
    ok(not AnnIndex.note(dir, "/b/one.epub", { title = "One", n = 3, sidecar = "/b/one.sdr" }), "registry: unchanged, not written")
    ok(AnnIndex.loadRegistry(dir)["/b/one.epub"].n == 3, "registry: read back")
    AnnIndex.note(dir, "/b/one.epub", { n = 0 })
    ok(AnnIndex.loadRegistry(dir)["/b/one.epub"] == nil, "registry: none left, off the list")
    os.execute("rm -rf '" .. dir .. "'")
end

-- finding
do
    local es = {
        { kinds = "ink", cols = { "000000" }, words = "Maybury Hill at dusk", ch = "The Falling Star" },
        { kinds = "highlight", cols = { "e0e000" }, words = "the Heat-Ray", ch = "The Heat-Ray" },
        { kinds = "note,ink", cols = { "000000", "2040e0" }, words = "a thunderstorm", ch = "In the Storm" },
    }
    ok(#AnnIndex.filter(es, nil) == 3, "filter: nothing asked, all")
    ok(#AnnIndex.filter(es, { kind = "ink" }) == 2, "filter: by kind")
    ok(#AnnIndex.filter(es, { colour = "000000" }) == 2, "filter: by colour")
    ok(#AnnIndex.filter(es, { kind = "note", colour = "2040e0" }) == 1, "filter: both")
    local r = AnnIndex.filter(es, { query = "maybury" })
    ok(#r == 1 and r[1] == es[1], "filter: the book's words, any case")
    ok(#AnnIndex.filter(es, { query = "storm" }) == 1, "filter: chapter titles too")
    local c = AnnIndex.counts(es)
    ok(c.kinds.ink == 2 and c.kinds.note == 1 and c.cols[1][1] == "000000" and c.cols[1][2] == 2, "counts: kinds and colours, most used first")
end

-- colours: very dark pens are all black, near shades are one
do
    ok(AnnIndex.colourKey({ 20, 20, 20 }) == "000000" and AnnIndex.colourKey(nil) == "000000", "colour: dark pens are black")
    ok(AnnIndex.colourKey({ 200, 30, 40 }) == AnnIndex.colourKey({ 210, 35, 30 }), "colour: near reds are one")
    ok(AnnIndex.colourKey({ 200, 30, 40 }) ~= AnnIndex.colourKey({ 30, 70, 200 }), "colour: red is not blue")
end

-- colour families
do
    local F = AnnIndex.family
    ok(F("000000") == "black" and F("303030") == "black", "family: very dark is black")
    ok(F("909090") == "grey" and F("c0c0c0") == "grey", "family: greys")
    ok(F("f00000") == "red" and F("c03030") == "red" and F("f03060") == "red", "family: shades of red")
    ok(F("905030") == "brown" and F("8b4513") == "brown" and F("a0522d") == "brown", "family: browns")
    ok(F("f09000") == "orange" and F("f0d000") == "yellow", "family: orange, yellow")
    ok(F("30a030") == "green" and F("00a0a0") == "teal" and F("3060f0") == "blue", "family: green, teal, blue")
    ok(F("9030f0") == "purple" and F("f060c0") == "pink", "family: purple, pink")
    ok(AnnIndex.colourIs("c03030", "family:red") and not AnnIndex.colourIs("3060f0", "family:red"),
        "family: a colour matches its family")
    local es = { { cols = { "f00000" } }, { cols = { "c03030" } }, { cols = { "3060f0" } } }
    ok(#AnnIndex.filter(es, { colour = "family:red" }) == 2, "family: filtering by a family finds every shade")
    ok(#AnnIndex.filter(es, { colour = "c03030" }) == 1, "family: one shade finds only that shade")
end

-- kinds of ops
do
    local wash = function(op) return op.style == "hl" end
    local cat = function(id) return id == "postit" and "notes" or "marks" end
    ok(AnnIndex.kindOf({ kind = "ink", style = "highlighter" }, wash, cat) == "highlight", "kind: a highlighter")
    for _i, st in ipairs({ "gel", "felttip", "wash", "solid", "pencil" }) do
        ok(AnnIndex.kindOf({ kind = "ink", style = st }) == "ink", "kind: the " .. st .. " pen writes")
    end
    ok(AnnIndex.kindOf({ kind = "shape", stk = "postit" }, wash, cat) == "note", "kind: a Post-it")
    ok(AnnIndex.kindOf({ kind = "shape", stk = "star" }, wash, cat) == "sticker", "kind: a sticker")
    for _i, id in ipairs({ "postit_tall", "postit_wide", "postit_curl", "postit_torn", "postit_taped", "postit_pin" }) do
        ok(AnnIndex.kindOf({ kind = "shape", stk = id }, wash, cat) == "note", "kind: " .. id .. " is a Post-it")
    end
    for _i, id in ipairs({ "index_card", "flag", "tag" }) do
        ok(AnnIndex.kindOf({ kind = "shape", stk = id }, wash, function() return "notes" end) == "sticker",
            "kind: " .. id .. " is a sticker, not a Post-it")
    end
    ok(AnnIndex.kindOf({ kind = "image" }, wash, cat) == "picture", "kind: a picture")
    ok(AnnIndex.kindOf({ kind = "text" }, wash, cat) == "text", "kind: a text box")
    ok(AnnIndex.kindOf({ kind = "erase" }, wash, cat) == nil, "kind: an eraser stroke is none")
end

-- saving after the browser has shown the entries: what it notes on them (the open
-- book itself) is not written, and stays on them
do
    local dir = os.tmpname(); os.remove(dir); os.execute("mkdir -p '" .. dir .. "'")
    local book = {}; book.me = book
    local e = { keys = { "a" }, offs = { 0, 0 }, page = 3, words = "some words", src = book, page_now = 4,
        book_title = "T", _wrap = book }
    local idx = AnnIndex.new(); idx.entries[1] = e
    local fine, saved = pcall(AnnIndex.save, dir, idx)
    local back = AnnIndex.load(dir)
    local r = back.entries[1]
    ok(fine and saved and r and r.page == 3 and r.words == "some words" and r.keys[1] == "a", "file: written after the browser")
    ok(r and r.src == nil and r._wrap == nil and r.page_now == nil and e.src == book, "file: without the browser's own notes")
    os.execute("rm -r '" .. dir .. "'")
end

print(("annindex: %d checks, %d failures"):format(checks, failures))
os.exit(failures == 0 and 0 or 1)
