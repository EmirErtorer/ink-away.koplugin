-- The board's model (ink/board/model.lua) and its strings (ink/board/rope.lua):
-- changes and undo, finding things, room for new cards, the file.
--   luajit tests/board.lua
package.path = "./?.lua;./tests/mock/?.lua;" .. package.path
local Model = require("ink/board/model")
local Rope = require("ink/board/rope")
local Project = require("ink/project")

local checks, failures = 0, 0
local function ok(cond, what)
    checks = checks + 1
    if not cond then failures = failures + 1; print("FAIL: " .. what) end
end
local function near(a, b, e) return math.abs(a - b) <= (e or 1e-6) end
local function card(x, y, w, h, k) return { k = k or "note", x = x, y = y, w = w or 100, h = h or 80 } end
local function stroke(...) return { kind = "ink", width = 4, alpha = 255, pts = { ... } } end

-- ---- strings hang from pin to pin ------------------------------------------------
do
    local pts = Rope.points(0, 0, 400, 0, 1)
    ok(pts[1] == 0 and pts[2] == 0 and pts[#pts - 1] == 400 and pts[#pts] == 0, "a string starts and ends on its pins")
    local low = 0
    for i = 2, #pts, 2 do low = math.max(low, pts[i]) end
    ok(low > 20 and low < 120, "it hangs between them: " .. low)
    local _x0, _y0, _x1, y1 = Rope.box(0, 0, 400, 0, 1)
    ok(y1 >= low, "its box holds its lowest point")
    local up = Rope.points(0, 0, 0, 300, 1)
    for i = 2, #up - 2, 2 do ok(up[i + 2] >= up[i] - 1e-6, "one pin above the other: it never goes back up") end
    local mx, my = Rope.middle(0, 0, 400, 0, 1)
    ok(near(mx, 200) and near(my, low, 1), "its word goes at the lowest point of a level string")
    ok(#Rope.points(5, 5, 5, 5, 1) >= 4, "two pins at one place are still a line")
    for _i, e in ipairs({ { 0, 0, 300, 200 }, { 500, 40, -30, 900 }, { 0, 0, 3000, 5 } }) do
        local p = Rope.points(e[1], e[2], e[3], e[4], 2)
        local x0, y0, x1, yb = Rope.box(e[1], e[2], e[3], e[4], 2)
        local inside = true
        for i = 1, #p, 2 do
            inside = inside and p[i] >= x0 and p[i] <= x1 and p[i + 1] >= y0 and p[i + 1] <= yb
        end
        ok(inside, "the box holds the whole curve")
    end
    ok(near(Rope.dist2({ 0, 0, 10, 0 }, 5, 3), 9), "the distance to a string")
    ok(#Rope.turns(Rope.points(0, 0, 400, 0, 1), 4, 10) > 30, "the twine has its turns all along")
end

-- ---- the string follows its cards ------------------------------------------------
do
    local b = Model.new(1)
    b:apply{ add = { card(0, 0), card(500, 100) } }
    local a, c = b.items[1].id, b.items[2].id
    b:apply{ tie = { { a = a, b = c } } }
    local ax, ay, bx, by = b:ends(b.strings[1])
    ok(ax == 50 and ay == Rope.PIN_Y and bx == 550 and by == 100 + Rope.PIN_Y, "tied pin to pin")
    b:apply(b:moved({ [c] = true }, 1000, -700))
    local _ax, _ay, bx2, by2 = b:ends(b.strings[1])
    ok(bx2 == bx + 1000 and by2 == by - 700, "a moved card takes its end of the string along")
    ok(b:tied(c, a) == b.strings[1], "tied whichever way round it is asked")
    b:apply{ del = { c } }
    ok(#b.strings == 0 and #b.items == 1, "a deleted card's strings go with it")
    b:undo()
    ok(#b.strings == 1 and #b.items == 2 and b:get(c) ~= nil, "one undo brings back both")
    b:redo()
    ok(#b.strings == 0, "and redo takes both")
end

-- ---- undo ------------------------------------------------------------------------
do
    local b = Model.new(1)
    b:apply{ add = { card(0, 0) } }
    local it = b.items[1]
    b:apply{ set = { Model.with(it, { x = 70, ops = { stroke(1, 1, 9, 9) } }) } }
    ok(it.x == 0 and it.ops == nil and b.items[1].x == 70, "an edit leaves the old item as it was")
    b:undo()
    ok(b.items[1] == it, "undo gives the very same item back")
    ok(b:undo() and #b.items == 0 and not b:undo(), "then nothing is left to undo")
    b:redo(); b:redo()
    ok(b.items[1].x == 70 and not b:redo(), "redo goes all the way forward")
    b:undo()
    b:apply{ add = { card(5, 5) } }
    ok(not b:redo(), "a new change ends what could be redone")
    b:apply({ add = { card(6, 6) } }, true)
    b:undo()
    ok(#b.items == 1, "a quiet change is undone with the one before it")
end

-- ---- order, and what is under a finger -------------------------------------------
do
    local b = Model.new(1)
    b:apply{ add = { card(0, 0), card(50, 40), { k = "ink", x = 0, y = 0, ops = { stroke(300, 300, 400, 300) } } } }
    local i1, i2, ink = b.items[1].id, b.items[2].id, b.items[3].id
    ok(b:cardAt(60, 50).id == i2 and b:cardAt(10, 10).id == i1 and not b:cardAt(350, 300), "the topmost card, never ink")
    b:apply{ front = { [i1] = true } }
    ok(b:cardAt(60, 50).id == i1 and b.items[3].id == i1, "brought to the front")
    b:apply{ back = { [i1] = true } }
    ok(b:cardAt(60, 50).id == i2 and b.items[1].id == i1, "sent to the back")
    ok(b:inkAt(350, 304, 6).id == ink and not b:inkAt(350, 330, 6), "loose ink by its line")
    b:apply{ tie = { { a = i1, b = i2 } } }
    local ax, ay, bx, by = b:ends(b.strings[1])
    local mx, my = Rope.middle(ax, ay, bx, by, 1)
    ok(b:stringAt(mx, my + 3, 8) == b.strings[1] and not b:stringAt(mx, my + 200, 8), "a string by its curve")
    ok(b:count() == 2 and #b:neighbours(i1) == 1 and b:neighbours(i1)[1].card.id == i2, "what a card is tied to")
end

-- ---- a group copied takes the strings inside it ----------------------------------
do
    local b = Model.new(1)
    b:apply{ add = { card(0, 0), card(200, 0), card(400, 0) } }
    local p, q, r = b.items[1].id, b.items[2].id, b.items[3].id
    b:apply{ tie = { { a = p, b = q, t = "sister" }, { a = q, b = r } } }
    local ch, map = b:duplicate({ [p] = true, [q] = true }, 10, 20)
    b:apply(ch)
    ok(#b.items == 5 and #b.strings == 3, "two cards and the string between them are copied")
    local s = b:tied(map[p], map[q])
    ok(s and s.t == "sister" and b:get(map[p]).x == 10 and b:get(map[p]).y == 20, "the copy has its word and place")
    b:undo()
    ok(#b.items == 3 and #b.strings == 2, "one undo takes the copy away")
end

-- ---- bounds and room for new cards -----------------------------------------------
do
    local b = Model.new(1)
    ok(b:bounds() == nil and b:isEmpty(), "an empty board has no bounds")
    b:apply{ add = { { k = "note", x = -500, y = -50, w = 100, h = 80, ops = { stroke(-40, 10, 60, 10) } }, card(900, 700) } }
    b:apply{ tie = { { a = 1, b = 2 } } }
    local x0, y0, x1, y1 = b:bounds()
    ok(x0 < -540 and y0 <= -50 and x1 >= 1000 and y1 >= 780, "bounds with writing over a card's edge")
    local c = Model.new(1)
    local view = { x0 = 0, y0 = 0, x1 = 700, y1 = 700 }
    local placed, clash, outside = {}, false, 0
    for i = 1, 30 do
        local x, y = c:freePlace(120, 90, 350, 350, 12, view)
        for _j, o in ipairs(placed) do
            if x < o.x + 120 and o.x < x + 120 and y < o.y + 90 and o.y < y + 90 then clash = true end
        end
        if x < 0 or y < 0 or x + 120 > 700 or y + 90 > 700 then outside = outside + 1 end
        local it = card(x, y, 120, 90)
        placed[i] = it
        c:apply{ add = { it } }
        if i == 1 then ok(x == 290 and y == 305, "the first goes where one is looking") end
    end
    ok(not clash, "new cards never land on another")
    ok(outside <= 14, "they stay in view while there is room: " .. outside)
    local at, w, h = Model.columns({ { 100, 50 }, { 100, 200 }, { 100, 50 }, { 100, 50 } }, 10, 20, 2, 10)
    ok(at[1][1] == 10 and at[2][1] == 120 and at[3][2] == 80 and at[4][2] == 140 and w == 210 and h == 200,
        "columns: the shortest one takes the next")
end

-- ---- the file --------------------------------------------------------------------
do
    local b = Model.new(1.75)
    b:apply{ add = { { k = "quote", x = 1, y = 2, w = 300, h = 200, t = "It was a \"bright\" cold day", lines = { "a", "b" },
        src = { t = "1984", md5 = "abc", xp0 = "/body/p[1]" } }, card(400, 0),
        { k = "ink", x = 9, y = 9, ops = { stroke(0, 0, 5, 5) } } } }
    b:apply{ tie = { { a = 1, b = 2, c = { 200, 30, 30 }, t = "why?" } } }
    b.cam = { x = -10, y = 4, z = 0.5 }
    local s = b:serialize(1072, 1448)
    ok(Model.isBoardText(s) and Model.isBoardText(s:sub(1, 64)), "a board's file says so at its start")
    ok(not Model.isBoardText(Project.serialize({ w = 1, h = 1, ops = {} })), "a drawing's does not")
    local data = Project.deserialize(s)
    ok(data and data.kind == "board" and data.n == 2, "it reads back as a project")
    local r = Model.fromData(data)
    ok(#r.items == 3 and r.items[1].t == b.items[1].t and r.items[1].src.xp0 == "/body/p[1]" and r.u == 1.75, "its cards")
    ok(#r.strings == 1 and r.strings[1].t == "why?" and r.strings[1].c[1] == 200, "its strings")
    ok(r.cam.z == 0.5 and r.next == b.next and r.items[3].ops[1].pts[4] == 5, "where it was looked at, and its ink")
    local w = r:words()
    ok(#w == 2 and w[1].id == 1 and w[1].t:find("bright", 1, true) and w[2].id == 1 and w[2].t == "why?",
        "its words, for the search")
    ok(#r:serialize(1072, 1448) == #s, "saved again it is as long")
end
do   -- damaged and newer files
    local r = Model.fromData({ board = { strings = { { id = 9, a = 1, b = 77 }, { id = 10, a = 1, b = 1 } } },
        items = { { id = 1, k = "note", x = 0, y = 0, w = 5, h = 5 }, { id = 2, k = "note", x = 0 }, "x",
            { id = 1, k = "note", x = 0, y = 0, w = 5, h = 5 }, { id = 3, k = "video", x = 0, y = 0, url = "u" } } })
    ok(#r.items == 1 and #r.strings == 0, "what makes no sense is left out")
    ok(r.next > 3, "ids never repeat")
    local again = Project.deserialize(r:serialize(10, 10))
    ok(#again.items == 2 and again.items[2].url == "u", "a kind of a newer version is kept for it")
    ok(Model.fromData(nil):isEmpty() and Model.fromData({}):isEmpty(), "nothing is an empty board")
end
do   -- big boards stay loadable (LuaJIT's 65536 constants) and saving is incremental
    local b = Model.new(1)
    local add = {}
    for i = 1, 3000 do
        local ops = {}
        for j = 1, 12 do ops[j] = stroke(j, 0, j, 9, j + 3, 12) end
        add[i] = { k = "note", x = i * 10, y = 0, w = 100, h = 80, t = "card " .. i, lines = { "card " .. i }, ops = ops }
    end
    b:apply{ add = add }
    local s = b:serialize(10, 10)
    local r = Model.fromData(Project.deserialize(s))
    ok(#r.items == 3000 and #r.items[3000].ops == 12 and r.items[3000].t == "card 3000", "3000 cards read back")
    b:apply{ set = { Model.with(b.items[7], { x = 1 }) } }
    local t = os.clock()
    b:serialize(10, 10)
    local ms = (os.clock() - t) * 1000
    print(("board: saving 3000 cards after one change: %.1f ms, %.1f MB"):format(ms, #s / 1e6))
end

print(("board: %d checks, %d failures"):format(checks, failures))
if failures > 0 then os.exit(1) end
