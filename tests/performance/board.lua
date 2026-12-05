-- The board's speed as it grows: opening, sliding, dragging a card with its strings,
-- zooming, a stroke kept on a card, saving, its tile in the library and its exports,
-- on KOReader's real blitter at a Paperwhite's size (1072 x 1448, grey), headless.
-- Run: cd <emulator>/koreader && ./luajit <repo>/tests/performance/board.lua <repo> [cards...]
local REPO = arg[1] or "."
local SIZES = {}
for i = 2, #arg do SIZES[#SIZES + 1] = tonumber(arg[i]) end
if #SIZES == 0 then SIZES = { 15, 150, 300, 600 } end
require("setupkoenv")
local ffi = require("ffi")
ffi.cdef[[ int setenv(const char *name, const char *value, int overwrite); ]]
local lfs = require("libs/libkoreader-lfs")
local tmp = os.tmpname(); os.remove(tmp); assert(lfs.mkdir(tmp))
ffi.C.setenv("KO_HOME", tmp, 1)
ffi.C.setenv("SDL_VIDEODRIVER", "dummy", 1)
ffi.C.setenv("EMULATE_READER_W", "1072", 1)
ffi.C.setenv("EMULATE_READER_H", "1448", 1)
_G.G_defaults = require("luadefaults"):open()
G_reader_settings = require("luasettings"):open(tmp .. "/settings.reader.lua")
G_reader_settings:saveSetting("screen_dpi", 300)
G_reader_settings:saveSetting("inkaway_library_dir", tmp .. "/lib")
G_reader_settings:saveSetting("inkaway_welcome_seen", "9.9.9")
local Device = require("device")
require("logger"):setLevel(require("logger").levels.warn)
require("document/canvascontext"):init(Device)
local BB = require("ffi/blitbuffer")
Device.screen.bb = BB.new(1072, 1448, BB.TYPE_BB8)
Device.hasColorScreen = function() return false end
Device.screen.isColorEnabled = function() return false end
local UIManager = require("ui/uimanager")
local time = require("ui/time")
package.path = REPO .. "/?.lua;" .. package.path
require("ink/view").showNotice = function() end
local Cards = require("ink/board/cards")
local BoardView = require("ink/board/view")
local BoardExport = require("ink/board/export")

local function now() return time.to_ms(time.now()) end
-- what is due runs, and the dirty windows paint into the screen's bitmap (without the
-- emulator's window flip, which waits for its 60 Hz)
local Screen = Device.screen
Screen.refreshFull = function() end; Screen.refreshPartial = function() end; Screen.refreshFast = function() end
Screen.refreshUI = function() end; Screen.refreshFlash = function() end
for _, k in ipairs({ "refreshFullImp", "refreshPartialImp", "refreshFastImp", "refreshUIImp", "refreshFlashPartialImp",
    "refreshFlashUIImp", "refreshWaitForLastImp" }) do Screen[k] = function() end end
local function pump() for _ = 1, 2 do UIManager:_checkTasks(); UIManager:_repaint() end end
local function avg(n, fn)
    local t0 = now()
    for i = 1, n do fn(i) end
    return (now() - t0) / n
end

-- n cards: groups of a title and eight cards with strings, a little apart
local function fill(model, n)
    local u = model.u
    local groups = math.ceil(n / 9)
    local cols = math.ceil(math.sqrt(groups))
    for g = 0, groups - 1 do
        local dx, dy = (g % cols) * 1150 * u, math.floor(g / cols) * 1050 * u
        local items = { Cards.title(u, "Part " .. (g + 1)) }
        items[1].x, items[1].y = dx, dy
        for i = 1, 8 do
            local c = i % 3 == 0 and Cards.note(u, { 255, 236, 128 }, "Who was on the pavement? " .. i)
                or Cards.quote(u, "It is a capital mistake to theorize before one has data. Insensibly one begins to twist facts. " .. g, { label = "page " .. i })
            c.x, c.y = dx + ((i - 1) % 3) * 340 * u, dy + 90 * u + math.floor((i - 1) / 3) * 300 * u
            items[#items + 1] = c
        end
        model:apply{ add = items }
        local ties = {}
        for i = 2, #items - 1 do ties[#ties + 1] = { a = items[i].id, b = items[i + 1].id, c = { 200, 30, 30 } } end
        if g > 0 then ties[#ties + 1] = { a = items[2].id, b = model.items[2].id, c = { 30, 90, 200 }, t = "the same?" } end
        model:apply{ tie = ties }
    end
end

print("cards | open | slide step | drag step | zoom | whole | stroke kept | save | tile | PDF pages | one page | Lua MB | cards kept MB")
for _, n in ipairs(SIZES) do
    local b = BoardView:new{ new_dir = tmp .. "/lib" }
    UIManager:show(b); pump()
    fill(b.model, n); b:boardChanged()
    b:saveDocument(true)
    local path = b.doc_path
    b:closeCanvas(); pump()
    collectgarbage(); collectgarbage()
    local t0 = now()
    b = BoardView:new{ open_path = path }
    UIManager:show(b); pump()
    local open = now() - t0
    b:setZoom(b:unitZoom())
    -- sliding at its own size
    local slide = avg(40, function(i) b:panByScreen(i % 2 == 0 and 30 or -30, 12); pump() end)
    b:settlePan()
    -- dragging a card with strings
    local card
    for _i, it in ipairs(b.model.items) do
        local x, y = b:toScreenXY(it.x + it.w / 2, it.y + it.h / 2)
        if it.k == "quote" and b:inArea(x, y) and #b.model:stringsOf({ [it.id] = true }) > 0 then card = it; break end
    end
    local drag = 0
    if card then
        b:beginDrag(card)
        drag = avg(30, function(i) b:dragTo(i * 6, i * 3); pump() end)
        b:endDrag(); pump()
    end
    local zoom = avg(6, function(i) b:setZoom(b.cam.z * (i % 2 == 1 and 1.5 or 1 / 1.5)); pump() end)
    local whole = avg(2, function() b._before_whole = nil; b:showWhole(); pump() end)
    b:setZoom(b:unitZoom()); pump()
    -- a stroke on a card, kept
    b:setTool("pen")
    local v = b.view
    local sx, sy = v.area_x + 300, v.area_y + 400
    b:onIaTouch(nil, { pos = { x = sx, y = sy } })
    for i = 1, 20 do b:onIaPan(nil, { pos = { x = sx + i * 6, y = sy + (i % 4) * 5 } }) end
    t0 = now()
    b:onIaPanRelease(nil, { pos = { x = sx + 126, y = sy } }); b:flushPending(); pump()
    local stroke = now() - t0
    t0 = now(); b:saveDocument(true); local save = now() - t0
    local mem = collectgarbage("count") / 1024
    local kept = b.scene.bytes / 1048576
    t0 = now(); local tile = BoardExport.thumb(b.model, 300, 400, { type = BB.TYPE_BB8 }); tile:free(); local thumb = now() - t0
    local spec = BoardExport.pages(b.model, "x")
    t0 = now()
    local job = require("ink/export").notebookPDFJob(spec.pages, spec.w, spec.h, nil, tmp .. "/p.pdf", spec.quality, tmp, spec.bg,
        { bg_opaque = true, outline = spec.outline, links = spec.links, n = spec.n, size = spec.size, box = spec.box, text = spec.text })
    local s repeat s = job.step() until s ~= "page"
    spec.done()
    local pages = (now() - t0) / spec.n
    local sj = BoardExport.sheetJob(b.model, tmp .. "/s.pdf", tmp)
    t0 = now(); repeat s = sj.step() until s ~= "page"; local sheet = now() - t0
    print(string.format("%d | %.0f ms | %.1f ms | %.1f ms | %.0f ms | %.0f ms | %.1f ms | %.1f ms | %.0f ms | %.0f ms a page (%d) | %.0f ms | %.1f | %.1f",
        b.model:count(), open, slide, drag, zoom, whole, stroke, save, thumb, pages, spec.n, sheet, mem, kept))
    b:closeCanvas(); pump()
    os.remove(path)
end
os.execute("rm -rf '" .. tmp .. "'")
