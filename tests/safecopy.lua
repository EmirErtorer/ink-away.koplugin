-- luacheck: globals io os
-- A notebook survives whatever happens to a save: a full disk, a disk error, or
-- the reader stopping at any point of it (ink/storage.lua, ink/safecopy.lua).
-- Run:  luajit tests/safecopy.lua
package.path = "./?.lua;./tests/?.lua;./tests/mock/?.lua;" .. package.path
local TestEnv = require("testenv")
local Storage = require("ink/storage")
local SafeCopy = require("ink/safecopy")
local Project = require("ink/project")
local Library = require("ink/library")
local Trash = require("ink/trash")
local BookInk = require("ink/reader/bookink")

local checks, failures = 0, 0
local function ok(cond, what)
    checks = checks + 1
    if not cond then failures = failures + 1; print("FAIL: " .. what) end
end

local DIR = TestEnv.libraryDir()
local PATH = Storage.join(DIR, "Field notes.inkaway")

local function writeAll(p, s) local f = assert(io.open(p, "wb")); f:write(s); f:close() end
local function readAll(p) local f = io.open(p, "rb"); if not f then return nil end; local s = f:read("*a"); f:close(); return s end
local function clean() for _i, x in ipairs({ "", ".tmp", ".old", ".damaged", ".aside" }) do os.remove(PATH .. x) end end

-- A notebook of `n` pages, told apart by how many it has.
local function book(n)
    local nb = { w = 100, h = 100, template = { style = "lines" }, pages = {} }
    for i = 1, n do nb.pages[i] = { id = i, ops = { { kind = "pen", pts = { 1, 2, 3, i } } } } end
    return nb
end
local function pagesAt(p)
    local data, _err, restored = Project.load(p)
    return data and #data.pages, restored
end

------------------------------------------------------------------------------
-- The reader stops at step `stop` of a save
------------------------------------------------------------------------------
local real = { open = io.open, rename = os.rename, remove = os.remove }

-- Save `nb` with every disk operation counted, stopping before operation `stop`.
-- Returns whether it was stopped, and how many there were.
local function saveUntil(nb, stop)
    local n = 0
    local function step() n = n + 1; if n == stop then error("the reader stopped", 0) end end
    io.open = function(p, mode)
        if not (mode or ""):find("w") then return real.open(p, mode) end
        step()
        local f, err = real.open(p, mode)
        if not f then return nil, err end
        return { write = function(self, s)
                step()
                f:write(s:sub(1, math.floor(#s / 2))); f:flush()   -- (half of it, then the rest)
                step()
                f:write(s:sub(math.floor(#s / 2) + 1)); return self
            end,
            flush = function() step(); return f:flush() end,
            close = function() step(); return f:close() end }
    end
    os.rename = function(a, b) step(); return real.rename(a, b) end
    os.remove = function(a) step(); return real.remove(a) end
    local ran = pcall(Project.saveNotebook, nb, PATH)
    io.open, os.rename, os.remove = real.open, real.rename, real.remove
    return not ran, n
end

for _i, with_copy in ipairs({ false, true }) do
    local name = with_copy and "with a copy due" or "without"
    local steps
    for stop = 1, 40 do
        clean()
        assert(Project.saveNotebook(book(3), PATH))
        if not with_copy then writeAll(PATH .. ".old", readAll(PATH)) end   -- (a fresh copy: none is due)
        local stopped, n = saveUntil(book(4), stop)
        if not stopped then steps = n; break end
        -- the library is what is seen first after the restart
        local _f, docs = Library.list(DIR)
        ok(#docs == 1, name .. ", stopped at step " .. stop .. ": the notebook is in the library")
        local pages = pagesAt(PATH)
        ok(pages == 3 or pages == 4, name .. ", stopped at step " .. stop .. ": it opens (" .. tostring(pages) .. ")")
        assert(Project.saveNotebook(book(5), PATH))
        ok(pagesAt(PATH) == 5, name .. ", stopped at step " .. stop .. ": and saves again")
    end
    ok(steps and steps >= 5, name .. ": every step was tried")
    ok(pagesAt(PATH) == 4, name .. ": a save that is not stopped holds the new pages")
end

------------------------------------------------------------------------------
-- The disk refuses the data, at the write, the flush or the close
------------------------------------------------------------------------------
for _i, at in ipairs({ "write", "flush", "close" }) do
    clean()
    assert(Project.saveNotebook(book(3), PATH))
    local good = readAll(PATH)
    io.open = function(p, mode)
        local f, err = real.open(p, mode)
        if not f or not (mode or ""):find("w") then return f, err end
        local function answer(what, fn) return function(self, ...)
            if what == at then
                if what == "close" then f:close() end
                return nil, "No space left on device"
            end
            fn(f, ...); return self
        end end
        return { write = answer("write", f.write), flush = answer("flush", f.flush), close = answer("close", f.close) }
    end
    local saved, err = Project.saveNotebook(book(4), PATH)
    io.open = real.open
    ok(not saved and tostring(err):find("space"), "a full disk at the " .. at .. " is reported")
    ok(readAll(PATH) == good, "and the notebook is as it was")
    ok(not Storage.exists(PATH .. ".tmp"), "with nothing left behind")
end

------------------------------------------------------------------------------
-- A disk that cannot sync still saves; one that lost the data does not
------------------------------------------------------------------------------
do
    local ffi, had, size = require("ffi"), package.loaded["ffi/util"], Storage.size
    for code, saves in pairs({ [1] = true, [9] = true, [22] = true, [38] = true, [95] = true, [5] = false, [28] = false, [122] = false }) do
        clean()
        assert(Project.saveNotebook(book(3), PATH))
        package.loaded["ffi/util"] = { fsyncOpenedFile = function() ffi.errno(code); return false, "error " .. code end }
        local saved = Project.saveNotebook(book(4), PATH)
        package.loaded["ffi/util"] = had
        ok((saved and true or false) == saves, "sync error " .. code .. (saves and ": it is saved" or ": it is refused"))
        ok(pagesAt(PATH) == (saves and 4 or 3), "sync error " .. code .. ": the right pages are there")
    end
    -- a size the system gives late, or not at all
    for _i, wrong in ipairs({ 0, false }) do
        clean()
        Storage.size = function() return wrong or nil end
        local saved = Project.saveNotebook(book(4), PATH)
        Storage.size = size
        ok(saved and pagesAt(PATH) == 4, "a wrong size alone does not stop a save")
    end
    -- a folder whose files cannot be renamed over one another, stopped or not
    clean()
    assert(Project.saveNotebook(book(3), PATH)); writeAll(PATH .. ".old", readAll(PATH))
    os.rename = function(from, to)
        if Storage.exists(to) then return nil, "exists" end
        return real.rename(from, to)
    end
    ok(Project.saveNotebook(book(4), PATH), "saved where a rename never replaces")
    os.rename = real.rename
    ok(pagesAt(PATH) == 4 and not Storage.exists(PATH .. ".aside"), "with nothing left aside")
end

------------------------------------------------------------------------------
-- A file already damaged comes back from its copy
------------------------------------------------------------------------------
for what, text in pairs({ empty = "", zeros = ("\0"):rep(500), half = Project.serializeNotebook(book(6)):sub(1, 200) }) do
    clean()
    assert(Project.saveNotebook(book(3), PATH))
    assert(Project.saveNotebook(book(4), PATH))   -- (the first save becomes the copy)
    writeAll(PATH, text)
    local pages, restored = pagesAt(PATH)
    ok(pages == 3 and restored == true, what .. ": the copy is opened, and said to be")
    ok(select(2, pagesAt(PATH)) == nil, what .. ": and is the file again")
    ok((readAll(PATH .. ".damaged") == text) == (text ~= ""), what .. ": what was there is kept if it held anything")
    writeAll(PATH, "")
    assert(Project.saveNotebook(book(5), PATH))
    ok(readAll(PATH .. ".old") ~= "", what .. ": a damaged file never becomes the copy")
end
clean()
writeAll(PATH, "")
ok(select(2, Project.load(PATH)) == "empty", "an empty file with no copy says so")
writeAll(PATH, "return { something = 'else' }")
writeAll(PATH .. ".old", Project.serializeNotebook(book(2)))
ok(Project.load(PATH) == nil and readAll(PATH) == "return { something = 'else' }", "a file that reads but is something else is left alone")

------------------------------------------------------------------------------
-- The copy follows its document
------------------------------------------------------------------------------
clean()
assert(Project.saveNotebook(book(3), PATH)); assert(Project.saveNotebook(book(4), PATH))
local new = Storage.join(DIR, "Renamed.inkaway")
ok(SafeCopy.move(PATH, new) and Storage.exists(new .. ".old") and not Storage.exists(PATH .. ".old"), "renamed with its copy")
ok(Storage.uniquePath(DIR, "Renamed", "inkaway") == Storage.join(DIR, "Renamed (2).inkaway"), "its name is taken")
local item = Trash.putDocument(DIR, new, true)
ok(item and not Storage.exists(new) and not Storage.exists(new .. ".old"), "to the trash with its copy")
local back = item and Trash.restore(DIR, item.id)
ok(back == new and Storage.exists(new .. ".old"), "and back")
item = Trash.putDocument(DIR, new, true)
Trash.forget(DIR, item.id)
local left = 0
for _i, e in ipairs(Storage.list(Storage.join(DIR, ".trash"))) do if e.name:find("%.old$") then left = left + 1 end end
ok(left == 0, "deleted for good, its copy too")

------------------------------------------------------------------------------
-- A full reader gives the copy up for the new save; the copies can be turned off
------------------------------------------------------------------------------
do
    local writeAtomic, calls = Storage.writeAtomic, 0
    -- the disk has room only when the copy is gone, or never
    local function full(ever)
        calls = 0
        Storage.writeAtomic = function(p, s, keep)
            calls = calls + 1
            if ever and not Storage.exists(p .. ".old") then return writeAtomic(p, s, keep) end
            return false, "No space left on device"
        end
    end
    local function two() clean(); assert(Project.saveNotebook(book(3), PATH)); assert(Project.saveNotebook(book(4), PATH)) end
    two(); full(true)
    ok(Project.saveNotebook(book(5), PATH) and calls == 2, "a full reader: saved on the second try")
    Storage.writeAtomic = writeAtomic
    ok(pagesAt(PATH) == 5 and not Storage.exists(PATH .. ".old"), "in the copy's space")
    ok(Project.saveNotebook(book(6), PATH) and Storage.exists(PATH .. ".old"), "and the copy comes back with room")
    two(); full(false)
    ok(not Project.saveNotebook(book(5), PATH) and calls == 2, "no room even so: it says so")
    Storage.writeAtomic = writeAtomic
    ok(pagesAt(PATH) == 4, "and the notebook is as it was")
    two(); writeAll(PATH, "return { broken"); full(true)
    ok(not Project.saveNotebook(book(5), PATH) and Storage.exists(PATH .. ".old"), "the copy of a damaged file is never given up")
    Storage.writeAtomic = function() calls = calls + 1; return false, "Input/output error" end
    two = nil; calls = 0
    ok(not Project.saveNotebook(book(5), PATH) and calls == 1 and Storage.exists(PATH .. ".old"), "nor for another error")
    Storage.writeAtomic = writeAtomic

    local had = rawget(_G, "G_reader_settings")
    local off = false
    rawset(_G, "G_reader_settings", { readSetting = function(_self, k) if k == SafeCopy.SETTING and off then return false end end })
    ok(SafeCopy.on(), "copies are kept unless turned off")
    clean(); assert(Project.saveNotebook(book(3), PATH)); assert(Project.saveNotebook(book(4), PATH))
    local sub = Storage.join(DIR, "Folder"); Storage.ensureDir(sub)
    local inside, hurt = Storage.join(sub, "Inside.inkaway"), Storage.join(sub, "Hurt.inkaway")
    for _i, p in ipairs({ inside, hurt }) do assert(Project.saveNotebook(book(1), p)); assert(Project.saveNotebook(book(2), p)) end
    writeAll(hurt, readAll(hurt):sub(1, -20))
    writeAll(Storage.join(sub, "mine.old"), "not ours")
    off = true
    ok(SafeCopy.clear(DIR) == 2, "turned off: the copies are deleted, in folders too")
    ok(not Storage.exists(PATH .. ".old") and not Storage.exists(inside .. ".old"), "those of whole files")
    ok(pagesAt(PATH) == 4 and pagesAt(inside) == 2, "the notebooks stay")
    ok(pagesAt(hurt) == 1, "a damaged one still opens from its copy")
    ok(Storage.exists(Storage.join(sub, "mine.old")), "other files are not touched")
    assert(Project.saveNotebook(book(5), PATH))
    ok(not Storage.exists(PATH .. ".old"), "and none is made")
    rawset(_G, "G_reader_settings", had)
end

------------------------------------------------------------------------------
-- When the copy is replaced: every 5 minutes at most, however often it is saved
------------------------------------------------------------------------------
do
    clean()
    local now, renewed, last, oldest = os.time(), 0, nil, 0
    local time, mtime, touch, stamp = os.time, Storage.mtime, Storage.touch, {}
    local clock = now
    os.time = function(t) if t then return time(t) end return clock end
    Storage.touch = function(p) stamp[p] = clock end
    Storage.mtime = function(p) return Storage.exists(p) and (stamp[p] or clock) or nil end
    local bytes, by = 0, {}
    io.open = function(p, mode)
        local f, err = real.open(p, mode)
        if not f or not (mode or ""):find("w") then return f, err end
        return { write = function(self, s) bytes = bytes + #s; f:write(s); return self end,
            flush = function() return f:flush() end, close = function() return f:close() end }
    end
    -- half an hour of drawing, saved every 10 seconds
    local size = 0
    for i = 1, 180 do
        clock = now + i * 10
        bytes = 0
        assert(Project.saveNotebook(book(1 + i % 7), PATH))
        size = Storage.size(PATH)
        ok(bytes == size, "save " .. i .. " writes the notebook once")
        local c = readAll(PATH .. ".old")
        if c and c ~= last then renewed = renewed + 1; by[#by + 1] = i * 10; last = c end
        if c and #by > 0 then oldest = math.max(oldest, i * 10 - by[#by]) end
    end
    io.open, os.time, Storage.mtime, Storage.touch = real.open, time, mtime, touch
    ok(renewed >= 6 and renewed <= 7, "180 saves in half an hour renew the copy 6 or 7 times (" .. renewed .. ")")
    ok(oldest <= 310, "it is never more than about 5 minutes old (" .. oldest .. " s)")
end

------------------------------------------------------------------------------
-- Names: long ones, and a stale temporary file
------------------------------------------------------------------------------
do
    local long = ("\207\137"):rep(200)   -- (Greek, two bytes a letter)
    local p = Storage.uniquePath(DIR, long, "inkaway")
    ok(Project.saveNotebook(book(1), p) and Project.saveNotebook(book(2), p) and Storage.exists(p .. ".old"), "a very long name is cut to one that saves")
    ok(#Storage.stem(p) % 2 == 0, "never in the middle of a letter")
    ok(Storage.fileName(long .. ".inkaway", "inkaway") == Storage.baseName(p), "renaming to it, too")
    ok(Storage.fileName("Short.INKAWAY", "inkaway") == "Short.INKAWAY" and Storage.fileName("a/b", "inkaway") == "a_b.inkaway", "others are as typed")
    SafeCopy.remove(p)
    clean()
    assert(Project.saveNotebook(book(3), PATH))
    writeAll(PATH .. ".tmp", Project.serializeNotebook(book(1)))
    local it = Trash.putDocument(DIR, PATH, true)
    local _f, docs = Library.list(DIR)
    local back2 = false
    for _i, d in ipairs(docs) do if d.path == PATH then back2 = true end end
    ok(it and not back2 and not Storage.exists(PATH), "a deleted notebook does not come back from an old temporary file")
end

------------------------------------------------------------------------------
-- A book's ink: an empty file never takes the good copy's place
------------------------------------------------------------------------------
local side = Storage.join(DIR, "Book.sdr")
Storage.ensureDir(side)
local ink = BookInk.new()
ink.items[1] = { kind = "pen", pts = { 1, 2 } }
ok(BookInk.save(side, ink), "a book's ink is saved")
ok(BookInk.save(side, ink), "and again, with a copy")
writeAll(BookInk.path(side), "")
ok(#BookInk.read(BookInk.path(side)).items == 1, "emptied, it is read from the copy")
local keep = readAll(BookInk.path(side) .. ".old")
ok(BookInk.save(side, ink) and readAll(BookInk.path(side) .. ".old") == keep, "and the next save leaves the good copy")

print(("safecopy: %d checks, %d failures"):format(checks, failures))
os.exit(failures == 0 and 0 or 1)
