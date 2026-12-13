-- A notebook page larger than the others (Settings > Page): the page keeps how
-- many times wider and taller it is, the canvas takes that size while it is
-- shown and the ordinary size again on the other pages, and the file and the
-- exported pages carry it.
--   luajit tests/pagesize.lua
package.path = "./?.lua;./tests/mock/?.lua;" .. package.path
local Device = require("device")
local UIManager = require("ui/uimanager")
local Screen = Device.screen
local TestEnv = require("testenv")
_G.G_reader_settings = {
    data = TestEnv.settings(),
    readSetting = function(self, k) return self.data[k] end,
    saveSetting = function(self, k, v) self.data[k] = v end,
}
local Notebook = require("ink/notebook")
local Project = require("ink/project")
local InkGeom = require("ink/geom")

local checks, fails = 0, 0
local function ok(cond, what)
    checks = checks + 1
    if not cond then fails = fails + 1; print("FAIL: " .. what) end
end
local function near(a, b) return math.abs(a - b) < 0.01 end

-- 1. the notebook
do
    local nb = Notebook.new(1000, 2000, { style = "lines", size = 40 })
    local w, h = nb:pageSize()
    ok(w == 1000 and h == 2000 and not nb:pageIsLarge(), "a page is the notebook's size")
    ok(nb:setPageTimes(nil, 2, 1.5), "it can be made larger")
    w, h = nb:pageSize()
    ok(w == 2000 and h == 3000 and nb:pageIsLarge(), "and is then that many times the notebook's")
    w, h = nb:pageSize(nil, 500, 600)
    ok(w == 1000 and h == 900, "or another page's, for a screen that shows it otherwise")
    ok(not nb:setPageTimes(nil, 3, 3), "not larger than the area allowed")
    w, h = nb:pageSize()
    ok(w == 2000 and h == 3000, "which leaves it as it was")
    nb:addPage()
    ok(not nb:pageIsLarge(), "a page added after it is an ordinary one")
    nb:gotoPage(1)
    nb:duplicatePage()
    ok(nb:pageIsLarge() and nb.index == 2, "a copy of it is as large")
    ok(nb:setPageTimes(1) and nb.pages[1].wx == nil and nb.pages[1].hx == nil and not nb:pageHasOwnSize(1),
        "back to the notebook's size, nothing is kept")
    -- the notebook's own: every page without a size of its own
    ok(nb:setBookTimes(1.5, 1) and not nb:setBookTimes(3, 3), "the notebook's pages can be larger too, within the same bounds")
    w, h = nb:pageSize(1)
    ok(w == 1500 and h == 2000 and nb:pageIsLarge(1), "a page without its own size follows")
    w, h = nb:pageSize(2)
    ok(w == 2000 and h == 3000 and nb:pageHasOwnSize(2), "one with its own keeps it")
    ok(nb:setPageTimes(3, 1, 1) and not nb:pageIsLarge(3), "and its own can be the ordinary size")
    nb:gotoPage(1)
    ok(nb:extract({ nb.pages[1] }):pageIsLarge(1), "pages taken out as a notebook keep the notebook's size")
    nb:setPageTimes(3)
    nb.pages[1].wx, nb.pages[1].hx = "x", 99
    w, h = nb:pageSize(1)
    ok(w == 1000 and h == 6000, "nonsense in a file is brought within bounds")
    nb.pages[1].wx, nb.pages[1].hx = 3, nil
    local back = Notebook.fromData(Project.deserialize(Project.serializeNotebook(nb)))
    ok(back.pages[1].wx == 3 and back.pages[2].wx == 2 and back.pages[2].hx == 1.5, "the file keeps each page's size")
    local bx, by = back:bookTimes()
    ok(bx == 1.5 and by == 1 and back:pageIsLarge(3), "and the notebook's")
end

-- 2. on the screen
Screen:setSize(1236, 1648)
UIManager.reset()
local view = dofile("ink/view.lua"):new{}
view:startNotebook({ style = "lines", size = 40 })
local v = view.view
local function shown(w, h, tag)
    ok(v.canvas_w == w and v.canvas_h == h and view.canvas.w == w and view.canvas.h == h, tag .. ": the page is " .. w .. " x " .. h)
    ok(view.canvas_bb:getWidth() == w and view.canvas_bb:getHeight() == h, tag .. ": and so is its bitmap")
    ok(near(v.zoom, InkGeom.fitZoom(v)) and near(view.zoom_min, v.zoom), tag .. ": shown whole")
end
shown(1236, 1648, "a new notebook")
view.canvas:addOp({ kind = "ink", width = 4, alpha = 255, pts = { 100, 100, 200, 200 } })
ok(view:nbSetPageTimes(2, 1), "the page is made twice as wide")
shown(2472, 1648, "twice as wide")
ok(view.dirty and #view.canvas.ops == 1 and view.canvas.ops[1].pts[1] == 100, "what was drawn keeps its place")
ok(view.notebook.w == 1236 and view.notebook.h == 1648, "the notebook's own size is untouched")
-- far to the right, where there was no page before
view.canvas:addOp({ kind = "ink", width = 4, alpha = 255, pts = { 2300, 100, 2400, 200 } })
ok(not view:nbSetPageTimes(3, 3), "too large is refused")
shown(2472, 1648, "after the refusal")
-- the pages around it are ordinary ones
view:nbAddPage()
shown(1236, 1648, "the page added after it")
view:nbGoTo(1)
shown(2472, 1648, "back on the large page")
ok(#view.canvas.ops == 2, "with all that was drawn on it")
-- zoomed in, then made smaller: the far stroke is kept
view:setZoom(v.zoom * 3)
ok(view:nbSetPageTimes(1, 1), "made the notebook's size again")
shown(1236, 1648, "ordinary again")
ok(#view.canvas.ops == 2 and view._base_size == nil, "nothing was erased")
ok(view:nbSetPageTimes(1.5, 2), "and larger again, another way")
shown(1854, 3296, "one and a half by two")
-- a turned screen: the page stays that many times the screen's
Screen:setSize(1648, 1236)
view:handleScreenResize()
shown(2472, 2472, "landscape")
ok(view.notebook.w == 1648 and view.notebook.h == 1236, "landscape: the notebook follows the screen")
Screen:setSize(1236, 1648)
view:handleScreenResize()
shown(1854, 3296, "portrait again")
-- thumbnails: each page in its own shape
do
    local t1 = view:renderPageThumb(1, 300, 300)
    local t2 = view:renderPageThumb(2, 300, 300)
    ok(t1 and math.abs(t1:getWidth() / t1:getHeight() - 1854 / 3296) < 0.02, "the large page's thumbnail has its shape")
    ok(t2 and math.abs(t2:getWidth() / t2:getHeight() - 1236 / 1648) < 0.02, "an ordinary page's its own")
    ok(v.canvas_w == 1854 and v.canvas_h == 3296, "and the page shown is left as it was")
    if t1 then t1:free() end
    if t2 then t2:free() end
end
-- exported, the large page is a large page
do
    local spec = view:notebookSpec({})
    local w1, h1 = spec.size(1)
    local w2, h2 = spec.size(2)
    ok(w1 == 1854 and h1 == 3296 and w2 == 1236 and h2 == 1648, "export: each page at its own size")
    if spec.done then spec.done() end
    view:nbSetPageTimes(1, 1)
    spec = view:notebookSpec({})
    ok(spec.size == nil and spec.w == 1236, "export: a notebook of ordinary pages as before")
    if spec.done then spec.done() end
    view:nbSetPageTimes(2, 2)
end
-- a folder exported as one PDF: the large page is a large page there too, and
-- an ordinary page is the ordinary size even while a large page is shown
do
    local Project = require("ink/project")
    local path = os.tmpname() .. ".inkaway"
    local f = io.open(path, "wb")
    f:write(Project.serializeNotebook(view.notebook))
    f:close()
    local acc = { pages = {}, templates = {}, sources = {}, places = {} }
    local item = view:collectDocumentPages(path, acc)
    ok(item ~= nil and #acc.pages == #view.notebook.pages, "folder export: the notebook's pages gathered")
    local spec = view:pagesPdfSpec(acc, {})
    local w1, h1 = spec.size(1)
    local w2, h2 = spec.size(2)
    ok(w1 == 2472 and h1 == 3296 and w2 == 1236 and h2 == 1648, "folder export: each page at its own size")
    local b1, c1 = spec.box(1)
    ok(b1 == 2472 and c1 == 3296, "folder export: the PDF page as large as the picture")
    spec.done()
    os.remove(path)
end
-- Settings > Page: the whole notebook's, and a word when a size is too large
do
    view:nbSetPageTimes()   -- (the page follows the notebook again)
    shown(1236, 1648, "the notebook's size again")
    G_reader_settings.data.inkaway_settings_tab = "page"
    local found = {}
    local real_row, real_tell = view.labelledRow, view.tell
    view.labelledRow = function(self, label, options, current, width, onpick)
        found[#found + 1] = { options = options, current = current, onpick = onpick }
        return real_row(self, label, options, current, width, onpick)
    end
    local told
    view.tell = function(_self, text) told = text end
    view:openSettings()
    local wrow, hrow = found[#found - 1], found[#found]
    ok(wrow and hrow and #wrow.options == 4 and wrow.current == 1 and hrow.current == 1, "settings: the pages' width and height, as they are")
    hrow.onpick(2)
    ok(v.canvas_w == 1236 and v.canvas_h == 3296 and not told, "settings: a height picked is taken")
    found = {}
    view:openSettings()
    found[#found - 1].onpick(3)
    ok(v.canvas_w == 3708 and not told, "settings: three times as wide is taken")
    found = {}
    view:openSettings()
    found[#found].onpick(3)
    ok(v.canvas_h == 3296 and told ~= nil, "settings: too large a one is refused, with a word")
    view:closeSheet("_settings_dialog")
    view:nbGoTo(2)
    shown(3708, 3296, "the notebook's other pages")
    view:nbAddPage()
    shown(3708, 3296, "and a page added to it")
    -- the page menu's Size: this page alone
    found, told = {}, nil
    view:nbPageSizeSheet()
    ok(#found == 0, "page size: a page following the notebook has nothing to pick")
    ok(view:nbSetPageTimes(1, 1), "page size: given the ordinary size of its own")
    shown(1236, 1648, "a page of its own size")
    view:nbPageSizeSheet()
    ok(#found == 2 and found[1].current == 1, "page size: its width and height to pick")
    found[1].onpick(2)
    shown(2472, 1648, "its width picked")
    view:closeSheet("_page_size")
    view:nbGoTo(2)
    shown(3708, 3296, "the page before it")
    ok(view:nbSetBookTimes(1, 1), "the notebook's pages made ordinary again")
    shown(1236, 1648, "ordinary pages")
    view:nbGoTo(3)
    shown(2472, 1648, "the page of its own size, still")
    view:nbSetPageTimes(2, 2)
    view.labelledRow, view.tell = real_row, real_tell
end
-- leaving the notebook: a drawing is the screen's size again
shown(2472, 3296, "twice each way")
view:exitNotebook()
ok(v.canvas_w == 1236 and v.canvas_h == 1648 and view._base_size == nil, "a drawing after it is the screen's size")

-- 3. a drawing larger than the screen (Settings > Page, in a drawing too)
local function sized(w, h, tag)
    ok(v.canvas_w == w and v.canvas_h == h and view.canvas_bb:getWidth() == w and view.canvas_bb:getHeight() == h
        and view._base_size == nil, tag .. ": the page is the screen's " .. w .. " x " .. h)
end
do
    view:newDrawing()
    sized(1236, 1648, "a new drawing")
    view.canvas:addOp({ kind = "ink", width = 4, alpha = 255, pts = { 100, 100, 200, 200 } })
    ok(view:drawSetTimes(2, 1.5), "a drawing made twice as wide and half as tall again")
    shown(2472, 2472, "the larger drawing")
    ok(#view.canvas.ops == 1 and view.canvas.ops[1].pts[1] == 100, "what was drawn keeps its place")
    ok(not view:drawSetTimes(3, 3), "too large is refused, as a notebook's")
    ok(view:drawSetTimes(3, 2), "three by two is the most")
    shown(3708, 3296, "three by two")
    view.canvas:addOp({ kind = "ink", width = 4, alpha = 255, pts = { 3500, 3100, 3600, 3200 } })
    local got
    local runPdfJob = view.runPdfJob
    view.runPdfJob = function(_self, _path, spec) got = spec end
    view:writePDF("/dev/null")
    view.runPdfJob = runPdfJob
    ok(got and got.w == 3708 and got.h == 3296, "it exports at its size")
    -- the screen turned: still three by two, of the turned screen
    if view:orientationSupported() then
        view:setOrientation("landscape")
        ok(v.canvas_w == 1648 * 3 and v.canvas_h == 1236 * 2, "landscape: three by two of the turned screen (" .. v.canvas_w .. " x " .. v.canvas_h .. ")")
        view:setOrientation("portrait")
        shown(3708, 3296, "portrait again")
    end
    -- saved and opened again
    view:saveDocument(true)
    local path = view.doc_path
    local data = Project.load(path)
    ok(data and data.wx == 3 and data.hx == 2, "the file keeps the drawing's size")
    view:newDrawing()
    sized(1236, 1648, "a new drawing after it")
    ok(view:openDocument(path), "the larger drawing opens again")
    shown(3708, 3296, "opened again")
    ok(#view.canvas.ops == 2, "with what was drawn")
    -- a notebook after it is the notebook's size, and back to the drawing
    view:newNotebook("lines")
    ok(view.notebook and view.doc_path ~= path, "a new notebook after it")
    sized(1236, 1648, "a notebook after it")
    view:openDocument(path)
    shown(3708, 3296, "the drawing again")
    ok(view:drawSetTimes(1, 1), "made ordinary again")
    sized(1236, 1648, "ordinary again")
    ok(#view.canvas.ops == 2, "nothing erased")
    view:saveDocument(true)
    data = Project.load(path)
    ok(data and data.wx == nil and data.hx == nil, "and its file says so")
    -- a size a file should not have is the screen's
    view:drawLoadTimes(5, 7)
    sized(1236, 1648, "a size out of bounds in a file")
end

print(string.format("pagesize: %d checks, %d failed", checks, fails))
TestEnv.cleanup()
os.exit(fails == 0 and 0 or 1)
