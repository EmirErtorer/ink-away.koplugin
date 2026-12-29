--[[
The handwritten notes on KOReader's highlights, as the annotations browser shows
them: their ink, under the passage. A note written in the small window is kept with
the book's ink (hl_short, see ink/reader/bookink.lua); one on a full page is a page
of the book's notes, whose notebook is read once and what it has remembered until
that file changes.

A note here is { ops, x, y, w, h, pw }: its ink, the box around it, and the width
of the page it was written on.
]]

local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local logger = require("logger")
local Canvas = require("ink/canvas")
local Place = require("ink/reader/place")
local Project = require("ink/project")
local Storage = require("ink/storage")

local Screen = Device.screen
local max, min = math.max, math.min

local HandNotes = {}

-- Ink on a card, of its size on the page at most.
local SCALE = 0.6

-- A page's ops as a note, or nil when they draw nothing. `pw`: the page's width.
function HandNotes.of(ops, pw)
    local x0, y0, x1, y1 = math.huge, math.huge, -math.huge, -math.huge
    for _i, op in ipairs(ops or {}) do
        if op.kind ~= "erase" and op.kind ~= "link" and op.kind ~= "smudge" then
            local ok, a, b, c, d = pcall(Canvas.opBox, op)
            if ok and a then x0, y0, x1, y1 = min(x0, a), min(y0, b), max(x1, c), max(y1, d) end
        end
    end
    if x0 == math.huge then return nil end
    return { ops = ops, x = x0, y = y0, w = max(1, x1 - x0), h = max(1, y1 - y0),
        pw = pw or min(Screen:getWidth(), Screen:getHeight()) }
end

local books = {}   -- notebook file -> { mt, notes = { dt -> note } }

-- The notes on highlights in the notebook at `path`, by the highlight's date and
-- time. `cached`: only what was read before (nil when it has to be read).
function HandNotes.ofNotebook(path, cached)
    local mt = path and Storage.mtime(path)
    if not mt then return {} end
    local c = books[path]
    if c and c.mt == mt then return c.notes end
    if cached then return nil end
    c = { mt = mt, notes = {} }
    local ok, data = pcall(Project.load, path)
    if ok and data then
        for _i, p in ipairs(data.pages or {}) do
            local hl = type(p.book) == "table" and p.book.hl
            if type(hl) == "table" and hl.dt then c.notes[hl.dt] = HandNotes.of(p.ops, data.w) end
        end
    end
    books[path] = c
    return c.notes
end

-- How a note is drawn `w` wide at most and `h` tall at most: its scale, and its height.
function HandNotes.fit(note, w, h)
    local real = min(Screen:getWidth(), Screen:getHeight()) / max(1, note.pw)
    local k = min(SCALE * real, w / note.w, h / note.h)
    return k, max(1, math.ceil(note.h * k))
end

-- The image of a note, w x h, its ink at the top left. `look`: see PaintInk.ops.
function HandNotes.render(note, w, h, host, look)
    local bb = Blitbuffer.new(w, h, Blitbuffer.TYPE_BBRGB32)
    bb:fill(Blitbuffer.COLOR_WHITE)
    local k = HandNotes.fit(note, w, h)
    local ok, err = pcall(function()
        local ops = {}
        for _i, op in ipairs(note.ops) do
            if op.kind ~= "link" and op.kind ~= "smudge" then
                local o = Place.moved(op, -note.x * k, -note.y * k, k)
                -- (rubbed out: white over the ink before it)
                if o.kind == "erase" then o.kind, o.color, o.alpha, o.style = "ink", { 255, 255, 255 }, 255, nil end
                ops[#ops + 1] = o
            end
        end
        require("ink/reader/paint").ops(bb, ops, 0, 0, host, look)
    end)
    if not ok then logger.warn("Ink Away: could not draw a handwritten note:", err) end
    return bb
end

return HandNotes
