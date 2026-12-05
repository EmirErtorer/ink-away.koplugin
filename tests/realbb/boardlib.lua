-- A board as a document: its three exports (pages with links and bookmarks, one large
-- page, a picture), and where the library meets it (open, rename, a new one, search,
-- folder export, the shelves).
-- Run (the test runner does this): cd <emulator>/koreader && ./luajit <repo>/tests/realbb/boardlib.lua <repo>
local REPO = arg[1] or "."
require("setupkoenv")
local ffi = require("ffi")
ffi.cdef[[ int setenv(const char *name, const char *value, int overwrite); ]]
local lfs = require("libs/libkoreader-lfs")
local tmp = os.tmpname()
os.remove(tmp)
assert(lfs.mkdir(tmp))
ffi.C.setenv("KO_HOME", tmp, 1)
ffi.C.setenv("SDL_VIDEODRIVER", "dummy", 1)
_G.G_defaults = require("luadefaults"):open()
G_reader_settings = require("luasettings"):open(tmp .. "/settings.reader.lua")
local LIB = tmp .. "/lib"
G_reader_settings:saveSetting("inkaway_library_dir", LIB)
G_reader_settings:saveSetting("inkaway_welcome_seen", "9.9.9")
local Device = require("device")
require("logger"):setLevel(require("logger").levels.warn)
require("document/canvascontext"):init(Device)
local BB = require("ffi/blitbuffer")
Device.screen.bb = BB.new(758, 1024, BB.TYPE_BBRGB32)
local UIManager = require("ui/uimanager")
package.path = REPO .. "/?.lua;" .. package.path
require("ink/view").showNotice = function() end
os.execute("mkdir -p '" .. LIB .. "/School'")

local checks, failures = 0, 0
local function ok(c, what) checks = checks + 1; if not c then failures = failures + 1; print("FAIL: " .. what) end end
local function pump() for _ = 1, 4 do UIManager:_checkTasks(); UIManager:_repaint() end end
local function top() local s = UIManager._window_stack; return s[#s] and s[#s].widget end
local function read(path) local f = io.open(path, "rb"); if not f then return "" end local s = f:read("*a"); f:close(); return s end
-- the hex an invisible word is written in (see ink/pdf.lua)
local function hex(word) return (word:gsub(".", function(c) return string.format("%04X", c:byte()) end)) end
local function count(s, pat) local n = 0; for _ in s:gmatch(pat) do n = n + 1 end return n end

local Cards = require("ink/board/cards")
local Library = require("ink/library")
local BoardView = require("ink/board/view")
local BoardExport = require("ink/board/export")

-- groups of cards with strings between them, each a page or so apart
local function fill(model, groups)
    local u = model.u
    for g = 0, groups - 1 do
        local dx, dy = (g % 3) * 1500 * u, math.floor(g / 3) * 1300 * u
        local items = { Cards.title(u, "Part " .. (g + 1)) }
        items[1].x, items[1].y = dx, dy
        for i = 1, 8 do
            local c = i % 3 == 0 and Cards.note(u, { 255, 236, 128 }, "Why the pavement " .. g .. i .. "?")
                or Cards.quote(u, "The photograph was hidden behind a sliding panel " .. g .. "-" .. i .. ".", { label = "page " .. i })
            c.x, c.y = dx + ((i - 1) % 3) * 340 * u, dy + 90 * u + math.floor((i - 1) / 3) * 300 * u
            items[#items + 1] = c
        end
        model:apply{ add = items }
        local ties = {}
        for i = 2, #items - 1 do ties[#ties + 1] = { a = items[i].id, b = items[i + 1].id, c = { 200, 30, 30 } } end
        model:apply{ tie = ties }
    end
    -- strings across groups, so pages lead to each other
    model:apply{ tie = { { a = model.items[2].id, b = model.items[#model.items].id, c = { 30, 90, 200 }, t = "the same?" } } }
end

local b = BoardView:new{ new_dir = LIB .. "/School" }
UIManager:show(b); pump()
ok(b:exportOptions().fmt == "pages", "a board exports pages first")
fill(b.model, 4); b:boardChanged()
ok(b:saveDocument(true) and b.doc_path:find("/School/", 1, true), "saved in the folder asked")
local path = b.doc_path

-- pages
local n = BoardExport.pageCount(b.model)
ok(n > 2, "a large board is several pages (" .. n .. ")")
local spec = BoardExport.pages(b.model, "Bohemia")
ok(spec.n == n, "as many pages as said")
local job = require("ink/export").notebookPDFJob(spec.pages, spec.w, spec.h, nil, tmp .. "/pages.pdf", spec.quality, tmp, spec.bg,
    { bg_opaque = true, outline = spec.outline, links = spec.links, n = spec.n, size = spec.size, box = spec.box, text = spec.text })
local s repeat s = job.step() until s ~= "page"
spec.done()
ok(s == "done", "pages written")
local pdf = read(tmp .. "/pages.pdf")
ok(count(pdf, "/Type /Page[^s]") == n, "every page is in the file")
ok(count(pdf, "/Subtype /Link") >= n, "the overview and the strings lead to pages")
ok(pdf:find("/Outlines", 1, true) and pdf:find("Part 1", 1, true) ~= nil, "its titles are bookmarks")
ok(pdf:find(hex("sliding"), 1, true) ~= nil, "its words can be found")
-- one large page
local sjob, tiles = BoardExport.sheetJob(b.model, tmp .. "/sheet.pdf", tmp)
ok(sjob and tiles > 1, "one large page, in pieces")
repeat s = sjob.step() until s ~= "page"
ok(s == "done", "one large page written")
pdf = read(tmp .. "/sheet.pdf")
ok(count(pdf, "/Type /Page[^s]") == 1 and count(pdf, "/Subtype /Image") == tiles, "one page of all the pieces")
local w = tonumber(pdf:match("/MediaBox %[0 0 ([%d.]+)"))
ok(w and w > 1000, "a page as large as the board")
ok(pdf:find(hex("pavement"), 1, true) ~= nil, "its words can be found on the large page")
-- picture
local pw, ph = BoardExport.pngSize(b.model)
local pj = BoardExport.pngJob(b.model, tmp .. "/b.png")
repeat s = pj.step() until s ~= "page"
ok(s == "done" and lfs.attributes(tmp .. "/b.png", "size") > 1000, "a picture")
ok(pw * ph <= 9000000, "a picture no larger than a reader can hold")
-- the sheet
b:openExport(); pump()
ok(b._save_dialog ~= nil, "Export opens the board's own sheet")
b:closeSheet("_save_dialog")
b:closeCanvas(); pump()

-- the library
ok(Library.isBoardFile(path) and not Library.isNotebookFile(path), "a board is known by its first bytes")
local InkAwayView = require("ink/view")
local v = InkAwayView:new{ show_library = true }
UIManager:show(v); pump()
v:libraryGo(LIB .. "/School"); pump()
local items = v:libraryItems(LIB .. "/School")
ok(#items == 1 and items[1].path == path, "listed in its folder")
local tile = v:docTile(path, 200, 260)
ok(tile and tile:getWidth() > 50, "a picture of it as its tile")
v:libraryPick(items[1]); pump()
local bv = top()
ok(bv and bv.board and bv.doc_path == path and bv.model:count() > 30, "a tap opens it over the library")
bv:renameDocument("Bohemia"); pump()
ok(bv.doc_path == LIB .. "/School/Bohemia.inkaway" and Library.isBoardFile(bv.doc_path), "renamed")
path = bv.doc_path
bv:closeCanvas(); pump()
ok(top() == v._library, "closed: the library again")
v:showBoard(nil, LIB .. "/School"); pump()
bv = top()
ok(bv.board and bv.model:isEmpty(), "+ New: an empty board")
bv:closeCanvas(); pump()
ok(#v:libraryItems(LIB .. "/School") == 1, "an empty board leaves no file")
local Search = require("ink/search")
local r = Search.readDocument(path, true)
ok(r and r.board and #r.pages > 30, "the search reads its cards")
local hits = Search.find(Search.walk(LIB, Library.INTERNAL), { [path] = r }, "pavement 23", string.lower, true)
ok(#hits == 1 and hits[1].board and hits[1].id, "the search finds a card")
v:openSearchResult(hits[1], "library"); pump()
bv = top()
local card = bv.board and bv.model:get(hits[1].id)
ok(card and bv:inArea(bv:toScreenXY(card.x + card.w / 2, card.y + card.h / 2)), "a hit shows the card")
bv:closeCanvas(); pump()
local acc = { pages = {}, templates = {}, sources = {}, places = {} }
local out = v:collectFolderPages(LIB, acc)
ok(#acc.pages == n and out[1] and out[1].title == "School", "a folder's export takes the board's pages")
local fspec = v:pagesPdfSpec(acc, out)
job = require("ink/export").notebookPDFJob(fspec.pages, fspec.w, fspec.h, fspec.template, tmp .. "/folder.pdf", 85, tmp, fspec.bg,
    { outline = fspec.outline, links = fspec.links, size = fspec.size, box = fspec.box, text = fspec.text })
repeat s = job.step() until s ~= "page"
fspec.done()
ok(s == "done" and count(read(tmp .. "/folder.pdf"), "/Subtype /Link") >= n, "the folder's PDF keeps the board's links")
local Shelf = require("ink/bookshelf")
local seen = false
for _, drawings in ipairs({ false, true }) do
    for _, e in ipairs(Shelf.documents(LIB, drawings)) do seen = seen or e.path == path end
end
ok(not seen, "a board is on neither shelf")
v:closeCanvas(); pump()

-- A long string drawn only where it can show gives the pixels the whole one gives:
-- repaints of small parts meet without a seam, twine turns included.
do
    local Rope = require("ink/board/rope")
    local look = { colour = true }
    local same = true
    math.randomseed(5)
    for _t = 1, 40 do
        local ax, ay = math.random(-4000, 4000), math.random(-3000, 3000)
        local bx, by = math.random(-4000, 4000), math.random(-3000, 3000)
        local z = ({ 0.5, 1, 2.5 })[math.random(3)]
        local pts = Rope.points(ax, ay, bx, by, 1, z)
        for i = 1, #pts do pts[i] = pts[i] * z end
        local r = { x0 = math.random(-300, 300), y0 = math.random(-300, 300) }
        r.x1, r.y1 = r.x0 + math.random(20, 600), r.y0 + math.random(20, 600)
        local function into(t)
            return function(color)
                return function(x, y, len)
                    if y < r.y0 or y >= r.y1 then return end
                    for xx = math.max(x, r.x0), math.min(x + len, r.x1) - 1 do t[xx .. "," .. y] = tostring(color) end
                end
            end
        end
        local a, b = {}, {}
        Cards.string(pts, { 30, 90, 200 }, 1, z, look, into(a))
        Cards.string(pts, { 30, 90, 200 }, 1, z, look, into(b), r)
        for k, c in pairs(a) do if b[k] ~= c then same = false end end
        for k in pairs(b) do if not a[k] then same = false end end
    end
    ok(same, "a string drawn only where it shows has the same pixels")
end

os.execute("rm -rf '" .. tmp .. "'")
print(string.format("board as a document: %d checks, %d failures", checks, failures))
os.exit(failures == 0 and 0 or 1)
