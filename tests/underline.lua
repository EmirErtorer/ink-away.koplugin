-- The highlighter preview's underline strips and what changes between two of
-- them (ink/reader/underline.lua): only the parts that change are refreshed,
-- each on its own, so the e-ink update stays small (a Kindle flashed whole
-- lines of text when the box around every underlined line was refreshed).
--   luajit tests/underline.lua
package.path = "./?.lua;./tests/mock/?.lua;" .. package.path
local Underline = require("ink/reader/underline")

local checks, failures = 0, 0
local function ok(cond, what)
    checks = checks + 1
    if not cond then failures = failures + 1; print("FAIL: " .. what) end
end
local function area(rects)
    local a = 0
    for _, r in ipairs(rects) do a = a + (r.x1 - r.x0) * (r.y1 - r.y0) end
    return a
end

local AX0, AY0, AX1, AY1 = 60, 0, 1200, 1600
local function strips(boxes) return Underline.strips(boxes, 3, AX0, AY0, AX1, AY1) end

-- ---- strips ----------------------------------------------------------------------
do
    local s = strips({ { x = 100, y = 200, w = 300, h = 40 } })
    ok(#s == 1 and s[1].x0 == 100 and s[1].x1 == 400 and s[1].y0 == 237 and s[1].y1 == 240,
        "strips: one thin strip at the foot of the box")
    s = strips({ { x = 0, y = 200, w = 300, h = 40 } })
    ok(#s == 1 and s[1].x0 == AX0, "strips: kept beside a toolbar on the left")
    s = strips({ { x = 100, y = 1590, w = 300, h = 40 } })
    ok(#s == 0, "strips: none below the page area")
    s = strips({ { x = 100, y = 200, w = 2, h = 40 } })
    ok(#s == 0, "strips: none for a sliver")
    ok(#strips(nil) == 0, "strips: none for no boxes")
end

-- ---- what changes ------------------------------------------------------------------
do
    local a = strips({ { x = 100, y = 200, w = 300, h = 40 } })
    ok(#Underline.changed(a, a) == 0, "changed: the same preview again sends nothing")
    ok(#Underline.changed(a, strips({ { x = 100, y = 200, w = 300, h = 40 } })) == 0,
        "changed: equal strips from new boxes send nothing")

    -- the line grows at its end: only the new end
    local b = strips({ { x = 100, y = 200, w = 380, h = 40 } })
    local c = Underline.changed(a, b)
    ok(#c == 1 and c[1].x0 == 400 and c[1].x1 == 480 and c[1].y1 - c[1].y0 == 3,
        "changed: a line that grew sends only its new end")

    -- a second line comes: its strip alone, the first line not again
    local two = strips({ { x = 100, y = 200, w = 380, h = 40 }, { x = 70, y = 245, w = 200, h = 40 } })
    c = Underline.changed(b, two)
    ok(#c == 1 and c[1].y0 == 282 and c[1].x0 == 70 and c[1].x1 == 270, "changed: a new line sends its strip alone")

    -- the first line runs to its end as the stroke goes down: two runs on two rows, never a box over both
    local more = strips({ { x = 100, y = 200, w = 900, h = 40 }, { x = 70, y = 245, w = 260, h = 40 } })
    c = Underline.changed(two, more)
    ok(#c == 2 and c[1].y0 == 237 and c[2].y0 == 282, "changed: two rows changed, two thin refreshes")
    ok(area(c) == (1000 - 480) * 3 + (330 - 270) * 3, "changed: only the parts that changed")

    -- shrinking (the stroke went back): the part that went
    c = Underline.changed(b, a)
    ok(#c == 1 and c[1].x0 == 400 and c[1].x1 == 480, "changed: a line that shrank sends the part that went")

    -- all gone: every strip once
    c = Underline.changed(more, nil)
    ok(#c == 2 and area(c) == area(more), "changed: gone, each strip refreshed once")

    -- from nothing
    c = Underline.changed(nil, two)
    ok(#c == 2 and area(c) == area(two), "changed: shown, each strip once")

    -- two parts on one line (a highlight split by an inline picture): merged spans, the gap untouched
    local split = strips({ { x = 100, y = 200, w = 100, h = 40 }, { x = 300, y = 200, w = 100, h = 40 } })
    c = Underline.changed(nil, split)
    ok(#c == 2 and c[1].x1 == 200 and c[2].x0 == 300, "changed: the gap between two parts is not sent")
    local joined = strips({ { x = 100, y = 200, w = 300, h = 40 } })
    c = Underline.changed(split, joined)
    ok(#c == 1 and c[1].x0 == 200 and c[1].x1 == 300, "changed: the gap filled sends just the gap")
end

-- ---- the box around every line, as before, for scale --------------------------------
do
    local before = { x0 = 70, y0 = 200, x1 = 1000, y1 = 285 }   -- the old refresh: the box around both lines
    local two = strips({ { x = 100, y = 200, w = 380, h = 40 }, { x = 70, y = 245, w = 200, h = 40 } })
    local more = strips({ { x = 100, y = 200, w = 900, h = 40 }, { x = 70, y = 245, w = 260, h = 40 } })
    local now = area(Underline.changed(two, more))
    local old = (before.x1 - before.x0) * (before.y1 - before.y0)
    ok(now * 20 < old, ("scale: the strips are a small part of the old box (%d vs %d px)"):format(now, old))
end

print(("underline: %d checks, %d failures"):format(checks, failures))
os.exit(failures == 0 and 0 or 1)
