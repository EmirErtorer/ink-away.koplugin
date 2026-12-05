-- The board as a hand uses it, on KOReader's real widgets, window stack and blitter:
-- a long run of random touches (writing, erasing, dragging cards with their strings,
-- tying, sizing, looping, sliding, zooming, undo). After every one of them the screen
-- must be what the board drawn from nothing gives: nothing left behind by a drag, no
-- string where it hung before, no card out of its place in the pile.
-- Run (the test runner does this): cd <emulator>/koreader && ./luajit <repo>/tests/realbb/boardview.lua <repo> [seed] [steps]
local REPO = arg[1] or "."
local SEED, STEPS = tonumber(arg[2]) or 7, tonumber(arg[3]) or 90
require("setupkoenv")
local ffi = require("ffi")
ffi.cdef[[
int setenv(const char *name, const char *value, int overwrite);
int memcmp(const void *a, const void *b, size_t n);
]]
local lfs = require("libs/libkoreader-lfs")
local tmp = os.tmpname()
os.remove(tmp)
assert(lfs.mkdir(tmp))
ffi.C.setenv("KO_HOME", tmp, 1)
ffi.C.setenv("SDL_VIDEODRIVER", "dummy", 1)
ffi.C.setenv("EMULATE_READER_W", "758", 1)
ffi.C.setenv("EMULATE_READER_H", "1024", 1)
_G.G_defaults = require("luadefaults"):open()
G_reader_settings = require("luasettings"):open(tmp .. "/settings.reader.lua")
G_reader_settings:saveSetting("screen_dpi", 212)
G_reader_settings:saveSetting("inkaway_library_dir", tmp .. "/lib")
G_reader_settings:saveSetting("inkaway_welcome_seen", "9.9.9")
local Device = require("device")
require("logger"):setLevel(require("logger").levels.warn)
require("document/canvascontext"):init(Device)
local BB = require("ffi/blitbuffer")
local UIManager = require("ui/uimanager")
local Event = require("ui/event")
local Geom = require("ui/geometry")
local time = require("ui/time")
package.path = REPO .. "/?.lua;" .. package.path
local Screen = Device.screen
require("ink/view").showNotice = function() end   -- (a notice over the board is no part of it)

local checks, failures = 0, 0
local function ok(c, what) checks = checks + 1; if not c then failures = failures + 1; print("FAIL: " .. what) end end

local Cards = require("ink/board/cards")
local Model = require("ink/board/model")
local Stickers = require("ink/stickers")
local Scene = require("ink/board/scene")
local BoardView = require("ink/board/view")

-- what is due is run and painted
local function pump(n)
    for _ = 1, n or 3 do
        UIManager:_checkTasks()
        UIManager:_repaint()
    end
end
local clock = 0
local function ges(name, x, y, o)
    local g = { ges = name, pos = Geom:new{ x = x, y = y, w = 0, h = 0 }, time = time.now() }
    for k, v in pairs(o or {}) do g[k] = v end
    UIManager:sendEvent(Event:new("Gesture", g))
    clock = clock + 12
end

-- The screen: grey or colour, upright, or turned in software as a Kindle's is in landscape.
local W, H = 758, 1024
local function screen(colour, rot)
    Screen.bb = BB.new(W, H, colour and BB.TYPE_BBRGB32 or BB.TYPE_BB8)
    Screen.bb:fill(BB.COLOR_WHITE)
    Screen.bb:setRotation(rot)
end

local function open(colour, path)
    Device.hasColorScreen = function() return colour end
    Screen.isColorEnabled = function() return colour end
    local view = BoardView:new{ open_path = path }
    view.nowMs = function() return clock end
    UIManager:show(view)
    pump()
    return view
end

-- Pixels of `a` that `b` has nothing like, there or (with `near`) beside there: a stroke
-- is drawn as it is written and again as it is kept, with its edge a pixel or two off here and there.
local function count(a, b, x0, y0, x1, y1, near)
    local n, at = 0, nil
    local W, H = b:getWidth(), b:getHeight()
    local bytes = a:getBpp() / 8
    local pa, pb = ffi.cast("uint8_t*", a.data), ffi.cast("uint8_t*", b.data)
    for y = y0, y1 - 1 do
        -- (most rows are the same, byte for byte)
        local ra, rb = pa + y * tonumber(a.stride), pb + y * tonumber(b.stride)
        local same = ffi.C.memcmp(ra + x0 * bytes, rb + x0 * bytes, (x1 - x0) * bytes) == 0
        for x = same and x1 or x0, x1 - 1 do
            local p = a:getPixel(x, y):getColorRGB32()
            local function like(u, w)
                if u < 0 or w < 0 or u >= W or w >= H then return false end
                local q = b:getPixel(u, w):getColorRGB32()
                return math.abs(p.r - q.r) + math.abs(p.g - q.g) + math.abs(p.b - q.b) <= 48
            end
            if not like(x, y) then
                local found = false
                if near then
                    for d = 0, 24 do if like(x + d % 5 - 2, y + math.floor(d / 5) - 2) then found = true; break end end
                end
                if not found then n = n + 1; at = at or { x, y } end
            end
        end
    end
    return n, at
end

-- the board drawn from nothing, with nothing kept from before
local function fresh(view)
    local v, s = view.view, view.scene
    local t = Scene.new{ model = view.model, type = view.canvas_bb:getType(), look = view:boardLook() }
    t:at(s.z, s.ox, s.oy)
    local bb = BB.new(v.canvas_w, v.canvas_h, view.canvas_bb:getType())
    t:region(bb, { x0 = 0, y0 = 0, x1 = v.canvas_w, y1 = v.canvas_h })
    t:free()
    return bb
end

local worst = 0
local function check(view, what)
    view:flushPending()
    view:settlePan()
    pump(2)
    local v = view.view
    local want = fresh(view)
    local n, at = count(view.canvas_bb, want, 0, 0, v.canvas_w, v.canvas_h, true)
    if n <= 12 then n = math.max(n, (count(want, view.canvas_bb, 0, 0, v.canvas_w, v.canvas_h, true))) end
    worst = math.max(worst, n)
    ok(n <= 24, what .. ": the window is not the board (" .. n .. " px, first at " .. (at and at[1] .. "," .. at[2] or "") .. ")")
    if n > 24 and os.getenv("BOARD_OUT") then
        view.canvas_bb:writePNG(os.getenv("BOARD_OUT") .. "/is.png"); want:writePNG(os.getenv("BOARD_OUT") .. "/want.png")
        os.exit(1)
    end
    -- the screen: the window, where no mark or button lies over it
    if not view.sel and not view._tie_from and not view._item_menu and not view.model:isEmpty() then
        local shot = BB.new(v.area_w, v.area_h, Screen.bb:getType())
        shot:blitFrom(Screen.bb, 0, 0, v.area_x, v.area_y, v.area_w, v.area_h)
        local fab = view:fabRect("zoom")
        local cut = fab and fab.x - v.area_x - 4 or v.area_w
        local m = count(shot, view.canvas_bb, 0, 0, cut, v.area_h, true)
        ok(m <= 3, what .. ": the screen is not the window (" .. m .. " px)")
        if m > 3 and os.getenv("BOARD_OUT") then
            shot:writePNG(os.getenv("BOARD_OUT") .. "/is.png"); view.canvas_bb:writePNG(os.getenv("BOARD_OUT") .. "/want.png")
            os.exit(1)
        end
        shot:free()
    end
    want:free()
    -- nothing that a touch had lifted is still held
    ok(not (view._drag or view._sizing or view._tying or view._skip), what .. ": something is still lifted")
end

local function state(view) return view.model:serialize(1, 1) end

for _, case in ipairs{ { false, 0 }, { true, 0 }, { false, 1 }, { true, 3 } } do
    local colour, rot = case[1], case[2]
    math.randomseed(SEED + rot)
    local rnd = math.random
    screen(colour, rot)
    local view = open(colour)
    local v = view.view
    local name = (colour and "colour" or "grey") .. (rot ~= 0 and ", turned" or "")
    ok(view.model:isEmpty() and not view:docHasContent(), name .. ": a new board is empty")
    local u = view.model.u
    local words = { "It is a capital mistake to theorize before one has data.", "The King opened the note and read it aloud, twice.",
        "Who sent the second letter?", "He was never there." }
    for i = 1, 7 do
        local c = i % 3 == 0 and Cards.note(u, { 255, 236, 128 }, i == 6 and words[3] or nil)
            or i == 4 and Cards.title(u, "The photograph") or Cards.quote(u, words[(i - 1) % 4 + 1], { label = "page " .. i })
        view:place(c)
    end
    view:showWhole()
    check(view, name .. ", cards added")
    local function at() return v.area_x + rnd(10, v.area_w - 120), v.area_y + rnd(10, v.area_h - 10) end
    -- (the zoom buttons are no part of the board: strokes keep clear of them)
    local function onCard()
        local list = {}
        for _, it in ipairs(view.model.items) do
            if Model.isCard(it) then
                local x, y = view:toScreenXY(it.x + it.w * (0.25 + rnd() * 0.5), it.y + it.h * (0.25 + rnd() * 0.5))
                if view:inArea(x, y) and x < v.area_x + v.area_w - 120 then list[#list + 1] = { x, y } end
            end
        end
        if #list == 0 then return at() end
        local p = list[rnd(#list)]
        return p[1], p[2]
    end
    local function path(x, y, n, step)
        ges("touch", x, y); pump(1)
        local x0, y0 = x, y
        for _ = 1, n do
            x = math.max(v.area_x + 2, math.min(v.area_x + v.area_w - 120, x + rnd(-step, step)))
            y = math.max(v.area_y + 2, math.min(v.area_y + v.area_h - 2, y + rnd(-step, step)))
            ges("pan", x, y, { relative = { x = x - x0, y = y - y0 } })
            if rnd(3) == 1 then pump(1) end
        end
        ges("pan_release", x, y); pump(1)
    end
    local undo_to = state(view)
    local seen = 0
    local acts = {
        { "write on a card", 5, function() view:setTool("pen"); local x, y = onCard(); path(x, y, 12, 14) end },
        { "write on the board", 3, function() view:setTool("pen"); local x, y = at(); path(x, y, 12, 18) end },
        { "highlight", 2, function()
            view:setTool("pen"); local was = view.pen_style
            view:setPenKind("highlighter"); local x, y = onCard(); path(x, y, 8, 30); view:flushPending(); view:setPenKind(was) end },
        { "erase", 4, function() view.erase_whole = false; view:setTool("erase"); local x, y = onCard(); path(x, y, 10, 40) end },
        { "erase strokes", 2, function() view.erase_whole = true; view:setTool("erase"); local x, y = onCard(); path(x, y, 10, 40) end },
        { "drag", 8, function() view:setTool("pan"); local x, y = onCard(); path(x, y, 8, 70) end },
        { "slide", 3, function() view:setTool("pan"); local x, y = at(); path(x, y, 6, 50) end },
        { "tie", 5, function()
            view:setTool("string"); local x, y = onCard(); local a, b = onCard()
            ges("touch", x, y); pump(1); ges("pan", (x + a) / 2, (y + b) / 2); pump(1); ges("pan", a, b); pump(1); ges("pan_release", a, b) end },
        { "select", 2, function() view:setTool("pan"); local x, y = onCard(); ges("touch", x, y); ges("tap", x, y); pump() end },
        { "size", 3, function()
            view:setTool("pan"); local x, y = onCard(); ges("touch", x, y); ges("tap", x, y); pump()
            view:closeItemMenu(true)
            local one = view:selectedOne()
            if one then
                local h = view:handles(one); h = h[rnd(#h)]
                path(v.area_x + h.x, v.area_y + h.y, 5, 40)
            end
            view:dropSelected() end },
        { "loop and drag", 3, function()
            view:setTool("lasso")
            local x0, y0, x1, y1 = v.area_x + 5, v.area_y + 5, v.area_x + v.area_w * (0.4 + rnd() * 0.4), v.area_y + v.area_h * (0.4 + rnd() * 0.5)
            ges("touch", x0, y0)
            for _, p in ipairs{ { x1, y0 }, { x1, y1 }, { x0, y1 }, { x0, y0 + 10 } } do ges("pan", p[1], p[2]); pump(1) end
            ges("pan_release", x0, y0 + 10); pump()
            view:closeItemMenu(true)
            if view.sel then
                local id = next(view.sel.ids)
                local it = view.model:get(id)
                local x, y
                if Model.isCard(it) then x, y = view:toScreenXY(it.x + it.w / 2, it.y + it.h / 2)
                    if view:inArea(x, y) then path(x, y, 5, 60) end end
            end
            view:dropSelected() end },
        { "zoom", 3, function() view:setZoom(view.cam.z * (0.6 + rnd() * 0.9)) end },
        { "undo", 4, function() view:undo() end },
        { "redo", 2, function() view:redo() end },
        { "front or back", 2, function()
            local it = view.model.items[rnd(#view.model.items)]
            if it then view:change{ [rnd(2) == 1 and "front" or "back"] = { [it.id] = true } } end end },
        { "a word on a string", 2, function()
            local s = view.model.strings[1]
            if s then view:change{ retie = { Model.with(s, { t = rnd(2) == 1 and "lied to" or false }) } } end end },
        { "delete", 1, function()
            local it = view.model.items[rnd(math.max(1, #view.model.items))]
            if it and #view.model.items > 5 then view:change{ del = { it.id } } end end },
        { "a drag given up", 2, function()
            view:setTool("pan"); local x, y = onCard(); local was = state(view)
            ges("touch", x, y); ges("pan", x + 60, y + 60); pump(1); ges("pan", x + 90, y - 40); pump(1)
            view:cancelBoardTouch()
            ok(state(view) == was, "a drag given up changes nothing") end },
    }
    local total = 0
    for _, a in ipairs(acts) do total = total + a[2] end
    for i = 1, STEPS do
        local k = rnd(total)
        for _, a in ipairs(acts) do
            k = k - a[2]
            if k <= 0 then
                local done, err = xpcall(a[3], debug.traceback)
                ok(done, name .. " step " .. i .. " " .. a[1] .. ": " .. tostring(err))
                if not done then os.exit(1) end
                view:closeItemMenu()
                check(view, name .. " step " .. i .. " (" .. a[1] .. ")")
                seen = seen + 1
                break
            end
        end
        if failures > 12 then break end
    end
    -- all the way back, all the way forward
    while #view.model.redo_stack > 0 do view:redo() end
    local last = state(view)
    local n = 0
    while #view.model.undo_stack > 0 and n < 500 do view:undo(); n = n + 1 end
    check(view, name .. ", all undone")
    while #view.model.redo_stack > 0 do view:redo() end
    check(view, name .. ", all redone")
    ok(state(view) == last, name .. ": redoing everything gives the same board")
    ok(undo_to ~= last, name .. ": something was done")
    -- the file
    ok(view:saveDocument(true), name .. ": saved")
    local file, cam = view.doc_path, { view.cam.x, view.cam.y, view.cam.z }
    local items, strings = #view.model.items, #view.model.strings
    view:closeCanvas(); pump()
    ok(#UIManager._window_stack == 0, name .. ": closed, with nothing left open")
    view = open(colour, file)
    ok(#view.model.items == items and #view.model.strings == strings, name .. ": opened again with all that was on it")
    ok(math.abs(view.cam.x - cam[1]) < 2 and math.abs(view.cam.y - cam[2]) < 2 and math.abs(view.cam.z - cam[3]) < 1e-3,
        name .. ": opened again where it was")
    check(view, name .. ", opened again")
    view:closeCanvas(); pump()
    ok(not view.canvas_bb and not view._spare_bb and not view._bare_bb, name .. ": its bitmaps are freed")
end

-- Stickers: the Add sheet's Stickers opens the sticker sheet; a built-in one goes on
-- as loose ink, one of the reader's own (Mine) as a picture card; both kept in the file
do
    screen(true, 0)
    local view = open(true)
    local function button(w, text, seen)
        seen = seen or {}
        if type(w) ~= "table" or seen[w] then return nil end
        seen[w] = true
        for k, v in pairs(w) do
            if k ~= "show_parent" and k ~= "parent" then
                local b = button(v, text, seen)
                if b then return b end
            end
        end
        if type(w.callback) == "function" then
            local function has(x, s2)
                if type(x) ~= "table" or s2[x] then return false end
                s2[x] = true
                if x.text == text then return true end
                for k, v in pairs(x) do if k ~= "show_parent" and k ~= "parent" and has(v, s2) then return true end end
                return false
            end
            if has(w, {}) then return w end
        end
    end
    -- (a sticker tile is its button in a frame: tapped as a finger would)
    local function tap(w, seen)
        seen = seen or {}
        if type(w) ~= "table" or seen[w] then return false end
        seen[w] = true
        if type(w.callback) == "function" then w.callback(); return true end
        for k, v in pairs(w) do if k ~= "show_parent" and k ~= "parent" and tap(v, seen) then return true end end
        return false
    end
    view:openAddSheet(); pump()
    local b = view._add_sheet and button(view._add_sheet, "Stickers")
    ok(b ~= nil, "stickers: the Add sheet has Stickers")
    if b then b.callback() end
    pump()
    ok(view._stickers ~= nil and view._add_sheet == nil, "stickers: it opens the sticker sheet")
    local built = view:stickerItems("notes")[1]
    tap(view:stickerTile(built, Stickers.defaultColour("pastel"), 100, 84)); pump()
    local it = view.model.items[#view.model.items]
    ok(it and it.k == "ink" and #it.ops > 0 and it.ops[1].kind == "shape", "stickers: a built-in one is loose ink on the board")
    ok(view._stickers == nil and view.sel and view.sel.ids[it.id], "stickers: the sheet closed, the sticker selected")
    local x0, y0, x1, y1 = Model.box(it)
    local sx0, sy0, sx1, sy1 = view:shownPart()
    ok(x0 >= sx0 and y0 >= sy0 and x1 <= sx1 and y1 <= sy1, "stickers: it is put where it shows")
    -- (its outline adds a little on each side)
    ok(math.abs(math.max(x1 - x0, y1 - y0) / (Cards.NOTE_W * view.model.u) - 1) < 0.12,
        ("stickers: about a sticky note's size (%d x %d)"):format(x1 - x0, y1 - y0))
    view:dropSelected(); view:closeItemMenu(); pump()
    check(view, "stickers, a built-in one")
    -- one of the reader's own
    local dir = view:userStickersDir()
    os.execute("mkdir -p '" .. dir .. "'")
    local pic = BB.new(60, 40, BB.TYPE_BBRGB32)
    pic:fill(BB.ColorRGB32(30, 120, 200, 255))
    pic:writePNG(dir .. "/mine.png")
    pic:free()
    local mine
    for _i, u in ipairs(view:stickerItems("mine")) do if u.path and u.path:find("mine.png", 1, true) then mine = u end end
    ok(mine ~= nil, "stickers: Mine lists the reader's own")
    if mine then tap(view:stickerTile(mine, nil, 100, 84)) end
    pump()
    local card = view.model.items[#view.model.items]
    ok(card and card.k == "image" and card.stk == true and card ~= it, "stickers: one of Mine is a sticker picture")
    if card then
        local a0, b0, a1, b1 = Model.box(it)
        ok(card.x >= a1 or card.x + card.w <= a0 or card.y >= b1 or card.y + card.h <= b0,
            "stickers: it is put clear of the sticker already there")
    end
    ok(card and math.max(card.w, card.h) <= Cards.NOTE_W * view.model.u + 1, "stickers: one of Mine is a sticky note's size at most")
    view:dropSelected(); view:closeItemMenu(); pump()
    check(view, "stickers, one of Mine")
    -- with no frame: the board's ground at its edge, where a picture card has its border
    if card then
        local s = view.scene
        local px, py = s:px(card.x, card.y)
        local g = view.canvas_bb:getPixel(math.floor(px + 1), math.floor(py + card.h * s.z / 2)):getColorRGB32()
        -- (the picture itself right at its edge, where a card has its black border:
        -- in colour, or as its grey where the decoder works in grey)
        local function near(r, gg, b) return math.abs(g.r - r) + math.abs(g.g - gg) + math.abs(g.b - b) < 30 end
        ok(near(30, 120, 200) or near(102, 102, 102),
            ("stickers: one of Mine has no frame (%d,%d,%d at its edge)"):format(g.r, g.g, g.b))
        ok(not view.scene:isTied(card.id), "stickers: untied, so no pin")
    end
    ok(view:saveDocument(true), "stickers: saved")
    local file, n = view.doc_path, #view.model.items
    view:closeCanvas(); pump()
    view = open(true, file)
    ok(#view.model.items == n and view.model.items[n - 1].k == "ink" and view.model.items[n].k == "image",
        "stickers: opened again with both")
    view:closeCanvas(); pump()
end

os.execute("rm -rf '" .. tmp .. "'")
print(string.format("board on the screen: %d checks, %d failures (largest difference %d px)", checks, failures, worst))
os.exit(failures == 0 and 0 or 1)
