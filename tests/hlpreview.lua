-- The highlighter preview's word lookups (Book:flowSelection with a memo, as
-- the preview asks while a stroke is drawn): a point inside a word already
-- found is taken as that word, so a preview costs a few lookups instead of one
-- per point. The text it picks must be exactly what the lift picks (no memo,
-- every point asked), on lines of words with a word split over two lines by a
-- hyphen, whose box covers both lines.
--   luajit tests/hlpreview.lua
package.path = "./?.lua;./tests/mock/?.lua;" .. package.path
local Book = require("ink/reader/book")

local checks, failures = 0, 0
local function ok(cond, what)
    checks = checks + 1
    if not cond then failures = failures + 1; print("FAIL: " .. what) end
end

-- a page: 14 lines of words, 40 px tall with 8 px between; line 6 ends with a
-- word split onto line 7 (its box covers both lines and the gap)
local LINE_H, GAP, X0, X1 = 40, 8, 80, 1100
local words = {}
math.randomseed(95)
for line = 1, 14 do
    local y = 100 + (line - 1) * (LINE_H + GAP)
    local x = X0
    local idx = 0
    while x < X1 - 60 do
        local w = math.random(40, 140)
        idx = idx + 1
        words[#words + 1] = { line = line, idx = idx, box = { x = x, y = y, w = w, h = LINE_H } }
        x = x + w + math.random(10, 18)
    end
end
local split = { line = 6, idx = 99, box = { x = X1 - 120, y = 100 + 5 * (LINE_H + GAP), w = 120, h = 2 * LINE_H + GAP } }
-- (it takes the end of line 6 and the start of line 7: no other word under those parts)
for i = #words, 1, -1 do
    local w = words[i]
    if (w.line == 6 and w.box.x + w.box.w > split.box.x) then table.remove(words, i) end
end
words[#words + 1] = split

local asked = 0
local function key(w) return string.format("%02d:%03d", w.line, w.idx) end
local function wordAt(_, x, y)
    asked = asked + 1
    for _i, w in ipairs(words) do
        local b = w.box
        if x >= b.x and x <= b.x + b.w and y >= b.y and y <= b.y + b.h then
            return { xp0 = key(w), xp1 = key(w) .. "e", box = b }
        end
    end
end
local document = {
    compareXPointers = function(_, a, b) if a == b then return 0 end return a < b and 1 or -1 end,
    getTextFromXPointers = function(_, a, b) return a .. "-" .. b end,
}
local book = setmetatable({ ui = { document = document } }, { __index = Book })
function book:doc() return { wordAt = wordAt } end

-- a stroke of n points from (x0, y0) to (x1, y1), with a wobble
local function stroke(x0, y0, x1, y1, n)
    local pts = {}
    for k = 0, n do
        local u = k / n
        pts[#pts + 1] = x0 + (x1 - x0) * u + math.sin(k * 0.7) * 3
        pts[#pts + 1] = y0 + (y1 - y0) * u + math.cos(k * 0.9) * 4
    end
    return { kind = "ink", style = "highlighter", width = 36, pts = pts }
end
-- the preview's asks as the stroke grows (one memo for the stroke), and the last
local function previewed(op, reach)
    local memo, sel = {}, nil
    for n = 4, #op.pts, 10 do
        local part = { kind = op.kind, style = op.style, width = op.width, pts = { unpack(op.pts, 1, n) } }
        sel = book:flowSelection(part, reach, memo)
    end
    return book:flowSelection(op, reach, memo)
end

local same, total, with_memo, without, one = 0, 0, 0, 0, 0
for s = 1, 60 do
    local line = math.random(1, 13)
    local y = 100 + (line - 1) * (LINE_H + GAP) + LINE_H / 2
    local x0 = math.random(X0, X1 - 400)
    local down = math.random(0, 2)
    local x1 = down > 0 and math.random(X0, X1) or math.random(x0 + 100, X1)
    local op = stroke(x0, y + math.random(-10, 10), x1, y + down * (LINE_H + GAP) + math.random(-10, 10), math.random(20, 80))
    if s % 10 == 0 then   -- over the split word, onto the next line
        op = stroke(X1 - 400, 100 + 5 * (LINE_H + GAP) + 20, 300, 100 + 6 * (LINE_H + GAP) + 20, 60)
    end
    local reach = 18
    asked = 0
    local exact = book:flowSelection(op, reach, nil)
    without = without + asked
    asked = 0
    local fast = previewed(op, reach)
    with_memo = with_memo + asked
    asked = 0
    book:flowSelection(op, reach, {})
    one = one + asked
    total = total + 1
    local a = exact and (exact.pos0 .. ">" .. exact.pos1) or "none"
    local b = fast and (fast.pos0 .. ">" .. fast.pos1) or "none"
    if a == b then same = same + 1 else print("differs", s, a, b) end
end
ok(same == total, ("the preview picks what the lift picks (%d of %d strokes)"):format(same, total))
-- (points inside a word found already are not asked; the gaps between words still are)
ok(one * 2 < without, ("one preview asks under half the lookups of the exact pass (%d vs %d)"):format(one, without))
-- (asked again and again as the stroke grew, every 10 points here: each point is asked once for the stroke)
ok(with_memo == one, ("a stroke previewed as it grows asks no more than one preview of it (%d vs %d)"):format(with_memo, one))

print(("hlpreview: %d checks, %d failures"):format(checks, failures))
os.exit(failures == 0 and 0 or 1)
