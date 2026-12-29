--[[
A short handwritten note on one of the reader's highlights (#135): a small window
right under the highlight, or above it when there is no room below, as wide as the
text and about a fifth of the screen tall, the page still showing around it. It is
the canvas itself, laid out small, with a strip of tools along its bottom: pen,
eraser, undo, the highlight's menu, Open as full page and close.

  * its ink is kept with the book's ink (hl_short, see ink/reader/bookink.lua), as
    the canvas saves itself; a note left empty is no note;
  * a tap outside the window closes it;
  * Open as full page gives it a page of the book's notes (NotesView:takeShortNote);
  * on closing, the highlight gets KOReader's note "(Handwritten note)", or loses it
    (Book:linkHighlightNote).

The ink is in screen pixels, at the size it was written. A window of another size
(the screen turned, another reader) shows it at its real size as far as it fits.
]]

local Blitbuffer = require("ffi/blitbuffer")
local Button = require("ui/widget/button")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device = require("device")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local IconWidget = require("ui/widget/iconwidget")
local TextWidget = require("ui/widget/textwidget")
local UIManager = require("ui/uimanager")
local logger = require("logger")
local _ = require("ink/l10n")
local Canvas = require("ink/canvas")
local InkAwayView = require("ink/view")
local Look = require("ink/cards/look")
local Place = require("ink/reader/place")
local VBar = require("ink/reader/vbar")

local Screen = Device.screen
local floor, max, min = math.floor, math.max, math.min
local function S(n) return Screen:scaleBySize(n) end

local ShortNote = InkAwayView:extend{
    name = "inkaway_shortnote",
    over_book = true,    -- the reader keeps its orientation; no start sheets
    small = true,        -- only its own part of the screen is refreshed
    book = nil,          -- ink/reader/book.lua
    behind_bb = nil,     -- the book's page, shown around the window
    highlight = nil,     -- Book:highlightKey
    anno = nil,          -- the highlight, one of KOReader's annotations
}
VBar.into(ShortNote)

local function inRect(pos, r)
    return pos and r and pos.x >= r.x and pos.x < r.x + r.w and pos.y >= r.y and pos.y < r.y + r.h
end

function ShortNote:applyStartupOrientation() end
function ShortNote:orientationSupported() return false end

------------------------------------------------------------------------------
-- Layout
------------------------------------------------------------------------------

-- The top and bottom of the highlight on the screen, or nil.
function ShortNote:highlightSpan()
    local ui, item = self.book.ui, self.anno
    local ok, y0, y1 = pcall(function()
        local a, b = math.huge, -math.huge
        if ui.paging then
            local doc = self.book:readerDoc()
            for _i, r in ipairs(item.pboxes or {}) do
                local _x, y, zoom = doc:toScreen(item.page, r.x, r.y)
                if y then a, b = min(a, y), max(b, y + r.h * zoom) end
            end
        else
            for _i, r in ipairs(ui.document:getScreenBoxesFromPositions(item.pos0, item.pos1, true) or {}) do
                a, b = min(a, r.y), max(b, r.y + r.h)
            end
        end
        return a, b
    end)
    if ok and y0 and y0 < y1 and y1 > 0 and y0 < self.screen_h then return max(0, y0), min(self.screen_h, y1) end
end

-- The window under the highlight, over it, or where there is more room.
function ShortNote:placeWindow(h)
    local H, gap, edge = self.screen_h, S(6), S(8)
    local view = self.book.ui.view
    local bottom = H - edge
    if view and view.footer_visible and view.footer and view.footer.getHeight then
        bottom = min(bottom, H - view.footer:getHeight() - S(4))
    end
    local y0, y1 = self:highlightSpan()
    if not y0 then return floor((H - h) / 2) end
    if y1 + gap + h <= bottom then return floor(y1 + gap) end
    if y0 - gap - h >= edge then return floor(y0 - gap - h) end
    return (H - y1 > y0) and floor(max(edge, bottom - h)) or edge
end

function ShortNote:initLayout(W, H)
    local bar, pad = S(44), S(4)
    local x = S(14)
    local w = W - 2 * x
    local h = max(floor(H * 0.2), S(150))
    self._panel = { x = x, y = self:placeWindow(h), w = w, h = h }
    local p = self._panel
    self._bar_x, self._bar_y = x + pad, p.y + h - pad - bar
    self:buildToolbar(w - 2 * pad, bar)
    local aw, ah = w - 2 * pad, h - 2 * pad - bar
    -- the ink there at its real size, or smaller to fit the window
    local note = self.book:shortNote(self.highlight.dt)
    local z = 1
    if note then
        z = min(W, H) / (note.sw or min(W, H))
        for _i, op in ipairs(note.ops) do
            local ok, _a, _b, x1, y1 = pcall(Canvas.opBox, op)
            if ok and x1 then z = min(z, aw / max(1, x1), ah / max(1, y1)) end
        end
        if math.abs(z - 1) < 0.01 then z = 1 end
    end
    self._note = note
    local cw, ch = max(1, floor(aw / z + 0.5)), max(1, floor(ah / z + 0.5))
    self.canvas = Canvas.new(cw, ch)
    self.view = { area_x = x + pad, area_y = p.y + pad, area_w = aw, area_h = ah,
        canvas_w = cw, canvas_h = ch, zoom = z, pan_x = 0, pan_y = 0 }
    self.zoom_min = z
    self[1] = self.toolbar
end

-- The strip of tools, `len` wide and `thick` tall: the drawing ones at the left, the
-- rest at the right, with their names while they fit.
function ShortNote:buildToolbar(len, thick)
    self:ensureUserIcons()
    len, thick = len or self._vbar_h, thick or self._vb_thick
    local isz, cell = max(16, S(24)), S(48)
    self._vb_side, self._vb_cell, self._vb_thick, self._vbar_h = "bottom", cell, thick, len
    self._btn_h, self._bar_w, self._icon_sz = cell, len, isz
    local left = {
        { id = "pen", icon = "pen", tool = true, cb = function()
            if self.tool == "pen" then self:openPenSettings() else self:setTool("pen") end
        end },
        { id = "erase", icon = "eraser", tool = true, cb = function()
            if self.tool == "erase" then self:openEraserSettings() else self:setTool("erase") end
        end },
        { id = "undo", icon = "undo", cb = function() self:undo() end },
    }
    local right = {
        { id = "menu", icon = "menu", text = _("Highlight menu"), cb = function() self:openHighlightMenu() end },
        { id = "full", icon = "fullscreen", text = _("Open as full page"), cb = function() self:openFullPage() end },
        { id = "exit", icon = "exit", cb = function() self:closeCanvas() end },
    }
    -- a name beside an icon: only when all fit
    local room, texts = len - cell * #left - S(8), 0
    for _i, s in ipairs(right) do
        if s.text then
            s.label = TextWidget:new{ text = s.text, face = Look.face(14, true), bold = true }
            s.w = isz + S(8) + s.label:getSize().w + S(20)
        else
            s.w = cell
        end
        texts = texts + s.w
    end
    if texts > room then
        for _i, s in ipairs(right) do
            if s.label then s.label:free(); s.label = nil end
            s.w = cell
        end
    end
    self.tool_buttons, self._toolbar_icons, self._cells = {}, {}, {}
    local group = HorizontalGroup:new{ align = "center" }
    local at = 0
    local function add(s)
        local w = s.w or cell
        local b = Button:new{ icon = "inkaway." .. s.icon, icon_width = isz, icon_height = isz,
            callback = function()
                local ok, err = xpcall(s.cb, debug.traceback)
                if not ok then logger.warn("Ink Away note window '" .. s.id .. "' failed: " .. tostring(err)) end
            end,
            width = w, height = thick, bordersize = 0, radius = 0, margin = 0, padding = 0, show_parent = self }
        local path = self:iconPath(s.icon)
        local ok, icon = pcall(IconWidget.new, IconWidget, { file = path, width = isz, height = isz })
        icon = ok and icon or nil
        if icon and s.label then
            self:setButtonLabel(b, CenterContainer:new{ dimen = Geom:new{ w = w, h = thick },
                HorizontalGroup:new{ align = "center", icon, HorizontalSpan:new{ width = S(8) }, s.label } })
        elseif icon then
            self:setButtonLabel(b, icon)
        end
        if b.frame then b.frame.background = nil end
        if s.tool then self.tool_buttons[s.id] = { button = b } end
        self._toolbar_icons[#self._toolbar_icons + 1] = { button = b, id = s.id, tool = s.tool == true, icon = icon,
            path = path, size = isz }
        self._cells[#self._cells + 1] = { x = at, w = w }
        at = at + w
        group[#group + 1] = b
    end
    for _i, s in ipairs(left) do add(s) end
    local wide = 0
    for _i, s in ipairs(right) do wide = wide + s.w end
    local span = max(0, len - at - wide)
    group[#group + 1] = HorizontalSpan:new{ width = span }
    at = at + span
    for _i, s in ipairs(right) do add(s) end
    self.toolbar = FrameContainer:new{ background = nil, bordersize = 0, padding = 0, margin = 0, group }
    self._bar_h = nil
    self:updateToolbarActive()
end

function ShortNote:vbarCell(i, ox, oy)
    local c = self._cells[i]
    return ox + c.x, oy, c.w, self._vb_thick
end

-- What the window covers, with its shadow (all it ever refreshes).
function ShortNote:smallRect()
    local p, m = self._panel, S(8)
    return Geom:new{ x = max(0, p.x - m), y = max(0, p.y - m), w = min(self.screen_w, p.w + 2 * m), h = p.h + 2 * m }
end

-- It is one size: no page bar, no zoom, nothing to hide, no floating buttons.
function ShortNote:nbBarHeight() return 0 end
function ShortNote:recomputeArea() end
function ShortNote:relayout() self:renderView(); self._area_only = false end
function ShortNote:setToolbarHidden() end
function ShortNote:setNbBarHidden() end
function ShortNote:setZoom() return false end
function ShortNote:pinchZoom() end
function ShortNote:panByScreen() end
function ShortNote:fabRect() return nil end
function ShortNote:fabHit() return nil end
function ShortNote:drawFabs() end

-- A turned screen lays the book out again: keep the note and leave.
function ShortNote:onSetDimensions() self:closeCanvas() end

function ShortNote:paintSurround(bb, x, y)
    local p, r = self._panel, S(12)
    if self.behind_bb then bb:blitFrom(self.behind_bb, x, y, 0, 0, self.screen_w, self.screen_h)
    else bb:paintRect(x, y, self.screen_w, self.screen_h, Blitbuffer.COLOR_WHITE) end
    local b = max(1, S(1.5))
    Look.shadow(bb, x + p.x, y + p.y, p.w, p.h, r, S(5))
    Look.rounded(bb, x + p.x, y + p.y, p.w, p.h, r, Blitbuffer.COLOR_BLACK)
    Look.rounded(bb, x + p.x + b, y + p.y + b, p.w - 2 * b, p.h - 2 * b, r - b, Blitbuffer.COLOR_WHITE)
end

------------------------------------------------------------------------------
-- The note
------------------------------------------------------------------------------

function ShortNote:openStartDocument()
    self.symmetry, self.grid_on, self.snap_grid, self.text_grid_snap = "off", false, false, false
    self.paper = nil
    if self.pen_style == "smudge" then self:choosePenType("solid") end
    -- (after highlighting: a pen to write with, the highlighter back in hand at the end)
    if self.pen_style == "highlighter" then
        self._from_highlighter = true
        if not self:swapPen() or self.pen_style == "highlighter" then self:choosePenType("solid") end
    end
    local ops = {}
    for i, op in ipairs(self._note and self._note.ops or {}) do ops[i] = Place.moved(op, 0, 0) end
    self.canvas:setOps(ops)
    self._committed_rev = self.canvas.rev
    self.dirty = false
end

function ShortNote:docChanged()
    return self.canvas ~= nil and self.canvas.rev ~= self._committed_rev
end

-- Has it ink that shows (an eraser's strokes alone are none)?
function ShortNote:hasInk()
    for _i, op in ipairs(self.canvas and self.canvas.ops or {}) do
        if op.kind ~= "erase" then return true end
    end
    return false
end

function ShortNote:saveDocument()
    if not (self.book and self.canvas) or not self:docChanged() then return true end
    local note
    if self:hasInk() then
        local ops = {}
        for i, op in ipairs(self.canvas.ops) do ops[i] = Place.moved(op, 0, 0) end
        note = { ops = ops, sw = min(self.screen_w, self.screen_h) / self.view.zoom, t = os.time() }
    end
    local ok, kept = pcall(self.book.setShortNote, self.book, self.highlight.dt, note)
    if not ok then logger.warn("Ink Away: could not keep the note:", kept) end
    if ok and kept then
        self._committed_rev = self.canvas.rev
        self.dirty = false
    end
    return ok and kept or false
end

------------------------------------------------------------------------------
-- Leaving
------------------------------------------------------------------------------

function ShortNote:onIaTap(arg, ges)
    if ges and ges.pos and not inRect(ges.pos, self._panel) then
        self:closeCanvas()
        return true
    end
    return InkAwayView.onIaTap(self, arg, ges)
end

function ShortNote:onIaSwipe(arg, ges)
    if ges and ges.pos and not inRect(ges.pos, self._panel) and not self.capturing then return true end
    return InkAwayView.onIaSwipe(self, arg, ges)
end

-- KOReader's menu for the highlight: its colour, a typed note, delete.
function ShortNote:openHighlightMenu()
    local book, hl = self.book, self.highlight
    self.after_close = nil
    self:closeCanvas()
    UIManager:nextTick(function()
        local _anno, index = book:findHighlight(hl)
        local h = book.ui.highlight
        if index and h and h.showHighlightDialog then h:showHighlightDialog(index) end
    end)
end

-- The note as a page of the book's notes.
function ShortNote:openFullPage()
    local book, hl = self.book, self.highlight
    self.after_close = nil
    self:closeCanvas()
    UIManager:nextTick(function() if not book._closed then book:openNotes(hl) end end)
end

function ShortNote:onCloseWidget()
    local book = self.book
    if book._short_note == self then book._short_note = nil end
    if self._from_highlighter and self.pen_style ~= "highlighter" then
        self:flushPending()
        self:choosePenType("highlighter")
    end
    InkAwayView.onCloseWidget(self)
    pcall(book.linkHighlightNote, book, self.highlight, book:shortNote(self.highlight.dt) ~= nil)
end

function ShortNote:free()
    if self.behind_bb then self.behind_bb:free(); self.behind_bb = nil end
    InkAwayView.free(self)
end

return ShortNote
