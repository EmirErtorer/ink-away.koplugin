-- luacheck: globals io os
-- Power cuts during saves, on a pretend disk that keeps only what was synced:
-- anything else may or may not have reached it, a rename even half done. After
-- every one of them the notebook must open, from the newest save that was
-- finished or the one being made.
-- Run:  luajit tests/powercut.lua
package.path = "./?.lua;./tests/?.lua;./tests/mock/?.lua;" .. package.path
local TestEnv = require("testenv")
local Storage = require("ink/storage")
local Project = require("ink/project")
local Library = require("ink/library")

local DIR = Storage.join(TestEnv.libraryDir(), "powercut")
Storage.ensureDir(DIR)
local NAME = "Field notes.inkaway"
local PATH = Storage.join(DIR, NAME)
local real = { open = io.open, rename = os.rename, remove = os.remove, time = os.time }
local fails, states, seen_fail = 0, 0, {}

local function fail(what)
    fails = fails + 1
    if not seen_fail[what] then seen_fail[what] = true; print("FAIL: " .. what) end
end
local function put(p, s) local f = assert(real.open(p, "wb")); f:write(s); f:close() end
local function base(p) return Storage.baseName(p) end

local function book(n)
    local nb = { w = 100, h = 100, template = { style = "lines" }, pages = {} }
    for i = 1, n do nb.pages[i] = { id = i, ops = { { kind = "pen", pts = { 1, 2, 3, i } } } } end
    return nb
end
local text = {}
for i = 1, 9 do text[i] = Project.serializeNotebook(book(i)) end

-- The disk: `live` and `safe` are { name = file }, a file is { data, synced };
-- `pending` are the changes of names since the folder was last synced.
local disk
local function change(name, file) disk.pending[#disk.pending + 1] = { name = name, file = file }; disk.live[name] = file or nil end
local function settle() for _i, c in ipairs(disk.pending) do disk.safe[c.name] = c.file or nil end; disk.pending = {} end

-- (once the power is cut nothing more happens, even where the caller goes on)
local stop_at, step_n, clock
local function step() step_n = step_n + 1; if stop_at and step_n >= stop_at then error("power cut", 0) end end
local function cut() return stop_at ~= nil and step_n >= stop_at end
local handles = {}
local function plug()
    io.open = function(p, mode)
        if not (mode or ""):find("w") then return real.open(p, mode) end
        step()
        local file = { data = "" }
        change(base(p), file)
        local f = assert(real.open(p, mode))
        local h = { write = function(self, s) step(); file.data = file.data .. s; f:write(s); return self end,
            flush = function() return f:flush() end, close = function() return f:close() end }
        handles[h] = file
        return h
    end
    os.rename = function(a, b)
        step()
        local ok, err = real.rename(a, b)
        if ok then local file = disk.live[base(a)]; change(base(b), file); change(base(a), false) end
        return ok, err
    end
    os.remove = function(a)
        step()
        local ok, err = real.remove(a)
        if ok then change(base(a), false) end
        return ok, err
    end
    os.time = function(t) if t then return real.time(t) end return clock end
    package.loaded["ffi/util"] = {
        fsyncOpenedFile = function(h) step(); local file = handles[h]; file.synced = true; return true end,
        fsyncDirectory = function() step(); settle(); return true end }
end
local function unplug()
    io.open, os.rename, os.remove, os.time = real.open, real.rename, real.remove, real.time
    package.loaded["ffi/util"] = nil
end
local EXTS = { "", ".tmp", ".old", ".damaged", ".aside", ".put" }
local function wipe() for _i, x in ipairs(EXTS) do real.remove(PATH .. x) end end

-- Every way the disk may be after the cut: each pending change there or not, and
-- each file not synced empty, cut in half, zeros or whole.
local function eachState(fn)
    local n = #disk.pending
    for bits = 0, 2 ^ n - 1 do
        local names = {}
        for k, v in pairs(disk.safe) do names[k] = v end
        for i = 1, n do
            if math.floor(bits / 2 ^ (i - 1)) % 2 == 1 then names[disk.pending[i].name] = disk.pending[i].file or nil end
        end
        local loose = false
        for _k, f in pairs(names) do if not f.synced then loose = true end end
        for _i, how in ipairs(loose and { "empty", "half", "zeros", "whole" } or { "whole" }) do
            wipe()
            local list = {}
            for k, f in pairs(names) do
                local d = f.data
                if not f.synced then
                    d = how == "empty" and "" or how == "half" and d:sub(1, math.floor(#d / 2))
                        or how == "zeros" and ("\0"):rep(#d) or d
                end
                put(Storage.join(DIR, k), d)
                list[#list + 1] = (k:match("%.[a-z]+$") or k) .. (f.synced and "" or "(" .. how .. ")")
            end
            table.sort(list)
            fn(table.concat(list, " "))
        end
    end
end

-- Save versions 1..n, `gap` seconds apart, and cut the power at step `at` of the last.
local function run(n, gap, at)
    wipe()
    disk = { live = {}, safe = {}, pending = {} }
    handles, clock, stop_at, step_n = {}, real.time() + 10, nil, 0
    plug()
    local ok, err = pcall(function()
        for v = 1, n do
            clock = clock + gap
            if v == n then stop_at, step_n = at, 0 end
            assert(Project.write(PATH, text[v]))
        end
    end)
    unplug()
    if not ok and not cut() then error(err) end
    return not cut()
end

for _i, c in ipairs({ { 1, 0, "the first save" }, { 2, 0, "the second save" }, { 4, 0, "a save with a fresh copy" },
        { 4, 1000, "a save that renews the copy" } }) do
    local n, gap, what = c[1], c[2], c[3]
    for at = 1, 60 do
        local finished = run(n, gap, at)
        eachState(function(files)
            states = states + 1
            local docs = select(2, Library.list(DIR))
            local data = Project.load(PATH)
            local got = data and #data.pages
            local where = what .. ": left with [" .. files .. "]"
            if n > 1 and not got then fail("LOST, " .. where)
            elseif finished and got ~= n then fail("an older save opens after a finished one, " .. where)
            elseif got and got < n - 1 then fail("went back " .. (n - got) .. " saves, " .. where) end
            -- (one left with only its copy may have been deleted by the person: it is
            -- not put back in the library, only opened if it was open last)
            if got and #docs == 0 and files ~= ".old" then fail("not in the library, " .. where) end
            if got and not Project.load(PATH) then fail("opens only once, " .. where) end
        end)
        if finished then break end
        assert(at < 60)
    end
end

------------------------------------------------------------------------------
-- And a cut while the notebook is being put back
------------------------------------------------------------------------------
for _i, c in ipairs({ { nil, 2, 1 }, { "", 2, 1 }, { "", 2, nil }, { nil, 2, nil }, { "", nil, 1 }, { "return {", nil, 1 }, { nil, nil, 1 } }) do
    local main, tmp, old = c[1], c[2], c[3]
    for at = 1, 40 do
        wipe()
        disk = { live = {}, safe = {}, pending = {} }
        for x, d in pairs({ [""] = main, [".tmp"] = tmp and text[tmp], [".old"] = old and text[old] }) do
            put(PATH .. x, d); disk.live[NAME .. x] = { data = d, synced = true }; disk.safe[NAME .. x] = disk.live[NAME .. x]
        end
        handles, clock, stop_at, step_n = {}, real.time(), at, 0
        plug()
        local ok, err = pcall(Project.load, PATH)
        unplug()
        if not ok and not cut() then error(err) end
        eachState(function(files)
            states = states + 1
            if not Project.load(PATH) then
                fail(("LOST while put back from %s: left with [%s]"):format(tmp and "the cut-off save" or "the copy", files))
            end
        end)
        if not cut() then break end
    end
end
wipe()
print(("powercut: %d states of the disk, %d failures"):format(states, fails))
os.exit(fails == 0 and 0 or 1)
