--[[
Book notes: the book's notebook (ink/reader/booknotes.lua) in a window over the
page being read, with the book still showing around it. It is the canvas
itself, laid out small:

  * the page is the notebook's real page (the size of the screen, as every Ink
    Away page, or its own size when the notebook came from another reader),
    shown whole at about two thirds of the screen's size, so what is written
    in the window is the same page the app shows; Fullscreen turns this same
    view into the normal app, with nothing reopened;
  * the narrow toolbar down the left (ink/reader/vbar.lua), a strip with the
    chapter and the page number above the page;
  * opening it in a chapter goes to that chapter's last page, or to a new page
    titled with the chapter, put where the chapter comes in the book; a new
    page left empty is taken out again on closing;
  * a tap outside the window closes it, saved;
  * opened on one of the reader's highlights (a handwritten note on it, from
    ink/reader/hlnotes.lua), it goes to that highlight's page, or a new one after
    its chapter's pages, titled with the highlighted words; closing tells the book
    whether the note has ink (Book:linkHighlightNote). On a highlight's page the
    strip ends in a Highlight menu button: a tap on the strip opens KOReader's
    menu for that highlight (to delete it, among others).
]]

local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local Font = require("ui/font")
local TextWidget = require("ui/widget/textwidget")
local UIManager = require("ui/uimanager")
local _ = require("ink/l10n")
local BookNotes = require("ink/reader/booknotes")
local InkAwayView = require("ink/view")
local Theme = require("ink/ui/theme")
local InkGeom = require("ink/geom")
local Library = require("ink/library")
local Project = require("ink/project")
local Search = require("ink/search")
local Storage = require("ink/storage")
local VBar = require("ink/reader/vbar")

local Screen = Device.screen

local NotesView = InkAwayView:extend{
    name = "inkaway_booknotes",
    over_book = true,    -- the reader keeps its orientation; no start sheets
    floating = true,     -- a window over the book, until Fullscreen
    book = nil,          -- ink/reader/book.lua
    behind_bb = nil,     -- the book's page as it was, shown around the window
    highlight = nil,     -- opened on a highlight's note: Book:highlightKey
    split = nil,         -- beside the book (#98): the notes' side, "right", "left" or "bottom"; the book in the rest
    other_path = nil,    -- beside the book: another notebook of the library instead of the book's notes
}

-- Beside the book (#98): the layout last chosen ("bottom": the book above the
-- notes, "right": the book on their left, "left": on their right, for the
-- left-handed), the book's share of the screen in each (the setting with
-- "_bottom", "_right" or "_left" after it), the
-- side of the notes the toolbar is on and the notes page's shape (each nil:
-- what fits, see splitBarSide and splitPageClass).
local SPLIT_SETTING = "inkaway_notes_split"
local FRAC_SETTING = "inkaway_notes_split_frac"
local BAR_SETTING = "inkaway_notes_split_bar"
local PAGE_SETTING = "inkaway_notes_split_page"
local LR_SETTING = "inkaway_notes_split_lr"   -- side by side: "left" for the notes on the left
local FRAC_MIN, FRAC_MAX = 0.25, 0.75

-- The window uses the narrow toolbar; once full screen, the canvas's own.
NotesView.buildVBar = VBar.buildVBar
NotesView.vbarActive = VBar.vbarActive
NotesView.vbarHas = VBar.vbarHas
NotesView.vbarCell = VBar.vbarCell
for _i, k in ipairs({ "updateToolbarActive", "drawActiveToolPill", "drawToolbarIcons" }) do
    NotesView[k] = function(self, ...)
        if self.floating then return VBar[k](self, ...) end
        return InkAwayView[k](self, ...)
    end
end

local SCALE = 0.70        -- the page in the window, of its full size at most

local function inRect(pos, r)
    return pos and r and pos.x >= r.x and pos.x < r.x + r.w and pos.y >= r.y and pos.y < r.y + r.h
end
local inRectPos = inRect

function NotesView:init()
    InkAwayView.init(self)
    -- over a book the notes are what opens, never the library
    self._library_on_show, self._overview_on_show = nil, nil
end

-- The reader decides the orientation.
function NotesView:applyStartupOrientation() end
function NotesView:orientationSupported() return false end

------------------------------------------------------------------------------
-- Layout
------------------------------------------------------------------------------

function NotesView:initLayout(W, H)
    if not self.floating then return InkAwayView.initLayout(self, W, H) end
    self:layoutWindow()
end

-- The book's share of the screen beside its notes in layout `side`: half,
-- unless the line between them was dragged (in each layout on its own).
function NotesView:splitFrac(side)
    local f = tonumber(self:getSetting(FRAC_SETTING .. "_" .. (side or self.split or "bottom")))
    if not f then return 0.5 end
    return math.max(FRAC_MIN, math.min(FRAC_MAX, f))
end

-- The band between the book and its notes: its line, and the grip a hold drags.
function NotesView:dividerSize()
    return Screen:scaleBySize(14)
end

-- Beside the book: the book's part of the screen, the notes' and the band
-- between them, for layout `side` and the book's share `frac`. The book is at
-- the top left, but with the notes on the left (it is then drawn moved, see
-- ink/reader/shift.lua).
function NotesView:splitRects(side, frac)
    local W, H = self.screen_w, self.screen_h
    local D = self:dividerSize()
    frac = frac or self:splitFrac(side)
    if (side or self.split) == "bottom" then
        local bh = math.floor((H - D) * frac)
        return { x = 0, y = 0, w = W, h = bh }, { x = 0, y = bh + D, w = W, h = H - bh - D },
            { x = 0, y = bh, w = W, h = D }
    end
    local bw = math.floor((W - D) * frac)
    if (side or self.split) == "left" then
        local nw = W - bw - D
        return { x = nw + D, y = 0, w = bw, h = H }, { x = 0, y = 0, w = nw, h = H },
            { x = nw, y = 0, w = D, h = H }
    end
    return { x = 0, y = 0, w = bw, h = H }, { x = bw + D, y = 0, w = W - bw - D, h = H },
        { x = bw, y = 0, w = D, h = H }
end

-- The side of the notes the toolbar is on beside the book: the one chosen, else
-- across the top of notes under the book and down the side of notes beside it
-- that is next to the book.
function NotesView:splitBarSide(side)
    local saved = self:getSetting(BAR_SETTING)
    if saved == "top" or saved == "bottom" or saved == "left" or saved == "right" then return saved end
    side = side or self.split
    if side == "bottom" then return "top" end
    return side == "left" and "right" or "left"
end

-- The notes page's shape beside the book: the one chosen, else the shape of
-- the room it has (a wide strip under the book gets a landscape page).
function NotesView:splitPageClass(side)
    local saved = self:getSetting(PAGE_SETTING)
    if saved == "portrait" or saved == "landscape" then return saved end
    local _book, panel = self:splitRects(side)
    return panel.w > panel.h and "landscape" or "portrait"
end

-- Beside the book: the toolbar along its side of the notes, the strip, and the
-- rest for the page, zoomable down to the whole page (the room round a page of
-- another shape then stays empty).
function NotesView:layoutSplit()
    local strip = Screen:scaleBySize(30)
    local _book, panel = self:splitRects()
    local bar = self:splitBarSide()
    local across = bar == "top" or bar == "bottom"
    self._panel_h = across and panel.w or panel.h
    self._split_bar = bar
    self:buildToolbar()
    local t = self._vb_thick
    local room = { x = panel.x, y = panel.y, w = panel.w, h = panel.h }
    self._bar_x, self._bar_y = panel.x, panel.y
    if bar == "left" then room.x, room.w = room.x + t, room.w - t
    elseif bar == "right" then self._bar_x = panel.x + panel.w - t; room.w = room.w - t
    elseif bar == "top" then room.y, room.h = room.y + t, room.h - t
    else self._bar_y = panel.y + panel.h - t; room.h = room.h - t end
    self._panel = { x = panel.x, y = panel.y, w = panel.w, h = panel.h }
    self._strip = { x = room.x, y = room.y, w = room.w, h = strip }
    local pad = Screen:scaleBySize(6)
    local cw, ch = self.view and self.view.canvas_w or self.screen_w, self.view and self.view.canvas_h or self.screen_h
    self.view = {
        area_x = room.x + pad, area_y = room.y + strip + pad,
        area_w = room.w - 2 * pad, area_h = room.h - strip - 2 * pad,
        canvas_w = cw, canvas_h = ch, pan_x = 0, pan_y = 0,
    }
    -- the page as wide as the room, the rest reached by panning; zoom out
    -- shows it whole
    self.zoom_min = InkGeom.fitZoom(self.view)
    self.view.zoom = math.max(self.zoom_min, self.view.area_w / self.view.canvas_w)
    InkGeom.clampPan(self.view)
    self[1] = self.toolbar
end

-- The window: the toolbar, then the strip over the page shown whole, centred
-- on the screen.
function NotesView:layoutWindow()
    if self.split then return self:layoutSplit() end
    local W, H = self.screen_w, self.screen_h
    -- the page: the screen's size, or its own when the notebook came from another
    -- reader (it keeps its size, see pageNeedsFit), shown whole either way
    local cw, ch = self.view and self.view.canvas_w or W, self.view and self.view.canvas_h or H
    local strip = Screen:scaleBySize(30)
    local z = math.min(SCALE * W / cw, SCALE * H / ch, (H * 0.94 - strip) / ch)
    for _pass = 1, 2 do
        self._panel_h = math.floor(ch * z) + strip
        self:buildToolbar()
        local room = (W * 0.96 - self._bar_w) / cw   -- the toolbar beside the page must fit too
        if z <= room then break end
        z = room
    end
    local aw, ah = math.floor(cw * z), math.floor(ch * z)
    local pw, ph = self._bar_w + aw, strip + ah
    local px, py = math.floor((W - pw) / 2), math.floor((H - ph) / 2)
    self._panel = { x = px, y = py, w = pw, h = ph }
    self._strip = { x = px + self._bar_w, y = py, w = aw, h = strip }
    self._bar_x, self._bar_y = px, py
    self.view = {
        area_x = px + self._bar_w, area_y = py + strip, area_w = aw, area_h = ah,
        canvas_w = cw, canvas_h = ch,
        zoom = math.min(aw / cw, ah / ch), pan_x = 0, pan_y = 0,
    }
    self.zoom_min = self.view.zoom
    InkGeom.clampPan(self.view)
    self[1] = self.toolbar
end

function NotesView:buildToolbar()
    if not self.floating then return InkAwayView.buildToolbar(self) end
    local specs = {
        { id = "pen", icon = "pen", tool = true, cb = function()
            if self.tool == "pen" then self:openPenSettings() else self:setTool("pen") end
        end },
        { id = "erase", icon = "eraser", tool = true, cb = function()
            if self.tool == "erase" then self:openEraserSettings() else self:setTool("erase") end
        end },
        { id = "lasso", icon = "lasso", tool = true, cb = function() self:setTool("lasso") end },
        { id = "shape", icon = "shape", tool = true, cb = function()
            if self.tool == "shape" then self:openShapePicker() else self:setTool("shape") end
        end },
        { id = "text", icon = "text", tool = true, cb = function()
            if self.editing_text then self:finishTextEdit(true)
            elseif self.tool == "text" then self:openTextSettings()
            else self:setTool("text") end
        end },
        { id = "image", icon = "image", cb = function() self:chooseImage() end },
        { id = "undo", icon = "undo", cb = function() self:undo() end },
        { id = "redo", icon = "redo", cb = function() self:redo() end },
        { id = "prev", icon = "nav_prev", cb = function() self:nbGo(-1) end },
        { id = "next", icon = "nav_next", cb = function() self:nbGo(1) end },
        { id = "add", icon = "newpage", cb = function() self:nbAddPage() end },
    }
    -- beside the book (#98): the settings beside it (its layout and the notes'
    -- own), and the split button, which puts them there and back in the window
    if self.split then
        table.insert(specs, { id = "settings", icon = "menu", cb = function() self:openSplitSheet() end })
    end
    table.insert(specs, { id = "split", icon = "split", cb = function() self:toggleSplit() end })
    table.insert(specs, { id = "full", icon = "fullscreen", cb = function() self:expand() end })
    table.insert(specs, { id = "exit", icon = "exit", cb = function() self:closeCanvas() end })
    self:buildVBar(specs, self._panel_h or self.screen_h, self.split and self._split_bar or nil)
end

-- In the window there is no page bar (the toolbar turns the pages) and no zoom.
function NotesView:nbBarHeight()
    if self.floating then return 0 end
    return InkAwayView.nbBarHeight(self)
end

function NotesView:recomputeArea()
    if not self.floating then return InkAwayView.recomputeArea(self) end
    self:layoutWindow()
    if self.area_bb then self.area_bb:free() end
    self.area_bb = self:newAreaBuffer()
end

function NotesView:relayout()
    if not self.floating then return InkAwayView.relayout(self) end
    self:recomputeArea()
    self:renderView()
    self._area_only = false
end

function NotesView:setToolbarHidden(hidden)
    if not self.floating then return InkAwayView.setToolbarHidden(self, hidden) end
end

function NotesView:setNbBarHidden(hidden)
    if not self.floating then return InkAwayView.setNbBarHidden(self, hidden) end
end

-- (beside the book the page is small: there it zooms and pans as in the app)
function NotesView:setZoom(...)
    if self.floating and not self.split then return false end
    return InkAwayView.setZoom(self, ...)
end

function NotesView:pinchZoom(...)
    if not self.floating or self.split then return InkAwayView.pinchZoom(self, ...) end
end

function NotesView:panByScreen(...)
    if not self.floating or self.split then return InkAwayView.panByScreen(self, ...) end
end

-- No floating buttons in the window; beside the book, the app's zoom pill and
-- Pan button, in the notes' corner (their side as set in the app).
local SPLIT_FABS = { zoom = true, pan = true }
function NotesView:fabRect(which)
    if self.floating and not (self.split and SPLIT_FABS[which]) then return nil end
    return InkAwayView.fabRect(self, which)
end

function NotesView:fabHit(px, py)
    if self.floating and not self.split then return nil end
    return InkAwayView.fabHit(self, px, py)
end

function NotesView:drawFabs(...)
    if not self.floating or self.split then return InkAwayView.drawFabs(self, ...) end
end

-- A turned screen lays the book out again: keep the notes and leave.
function NotesView:onSetDimensions()
    self:closeCanvas()
end

------------------------------------------------------------------------------
-- Painting the window
------------------------------------------------------------------------------

-- The book around the window, the window's frame, and the strip with the
-- chapter and the page number.
function NotesView:paintSurround(bb, x, y)
    if not self.floating then return InkAwayView.paintSurround(self, bb, x, y) end
    local W, H = self.screen_w, self.screen_h
    local p = self._panel
    local b = Screen:scaleBySize(2)
    if self.split then
        -- beside the book: only the notes' part, the reader paints the book's,
        -- and the band between them with its grip. White only around the
        -- drawing area, which is blitted whole over its own part: the notes are
        -- painted again with every repaint of the book (each step of a scroll),
        -- and filling all of their part first was half of that paint
        local v = self.view
        local ax0, ay0 = math.max(p.x, v.area_x), math.max(p.y, v.area_y)
        local ax1, ay1 = math.min(p.x + p.w, v.area_x + v.area_w), math.min(p.y + p.h, v.area_y + v.area_h)
        if ax1 <= ax0 or ay1 <= ay0 then
            bb:paintRect(x + p.x, y + p.y, p.w, p.h, Blitbuffer.COLOR_WHITE)
        else
            local white = Blitbuffer.COLOR_WHITE
            if ay0 > p.y then bb:paintRect(x + p.x, y + p.y, p.w, ay0 - p.y, white) end
            if ay1 < p.y + p.h then bb:paintRect(x + p.x, y + ay1, p.w, p.y + p.h - ay1, white) end
            if ax0 > p.x then bb:paintRect(x + p.x, y + ay0, ax0 - p.x, ay1 - ay0, white) end
            if ax1 < p.x + p.w then bb:paintRect(x + ax1, y + ay0, p.x + p.w - ax1, ay1 - ay0, white) end
        end
        self:paintDivider(bb, x, y, nil, false)
        if self._divider_frac then self:paintDivider(bb, x, y, self._divider_frac, true) end
    else
        if self.behind_bb then bb:blitFrom(self.behind_bb, x, y, 0, 0, W, H)
        else bb:paintRect(x, y, W, H, Blitbuffer.COLOR_WHITE) end
        bb:paintRect(x + p.x - b, y + p.y - b, p.w + 2 * b, p.h + 2 * b, Blitbuffer.COLOR_BLACK)
        bb:paintRect(x + p.x, y + p.y, p.w, p.h, Blitbuffer.COLOR_WHITE)
    end
    local s = self._strip
    local menu = self:stripMenuButton()
    local tw = self:stripText(menu and menu.w + Screen:scaleBySize(8) or 0)
    if tw then
        local sz = tw:getSize()
        tw:paintTo(bb, x + s.x + Screen:scaleBySize(8), y + s.y + math.floor((s.h - sz.h) / 2))
    end
    if menu then
        local pad, r = Screen:scaleBySize(3), Screen:scaleBySize(4)
        local bx, by = x + s.x + s.w - menu.w - Screen:scaleBySize(6), y + s.y + pad
        local bh = s.h - 2 * pad
        bb:paintBorder(bx, by, menu.w, bh, Screen:scaleBySize(1), Blitbuffer.COLOR_BLACK, r)
        local sz = menu.text:getSize()
        menu.text:paintTo(bb, bx + math.floor((menu.w - sz.w) / 2), by + math.floor((bh - sz.h) / 2))
    end
    bb:paintRect(x + s.x, y + s.y + s.h - 1, s.w, 1, Blitbuffer.COLOR_GRAY_9)
    if Theme.invert() then bb:invertRect(x + s.x, y + s.y, s.w, s.h) end   -- dark: the strip is a control
end

-- The band between the book and its notes (with the book's share `frac`, the
-- current one by default): light, a line down its middle and a grip at its
-- centre; `dragging` draws it dark, where the line would go.
function NotesView:paintDivider(bb, x, y, frac, dragging)
    local _book, _panel, band = self:splitRects(nil, frac)
    local bx, by = x + band.x, y + band.y
    bb:paintRect(bx, by, band.w, band.h, dragging and Blitbuffer.Color8(0x44) or Blitbuffer.Color8(0xEE))
    local t = math.max(1, Screen:scaleBySize(1))
    local gl, gw = Screen:scaleBySize(44), Screen:scaleBySize(5)
    local ink = dragging and Blitbuffer.COLOR_WHITE or Blitbuffer.COLOR_BLACK
    if band.w > band.h then
        bb:paintRect(bx, by + math.floor(band.h / 2), band.w, t, dragging and ink or Blitbuffer.Color8(0x99))
        bb:paintRoundedRect(bx + math.floor((band.w - gl) / 2), by + math.floor((band.h - gw) / 2), gl, gw, ink,
            math.floor(gw / 2))
    else
        bb:paintRect(bx + math.floor(band.w / 2), by, t, band.h, dragging and ink or Blitbuffer.Color8(0x99))
        bb:paintRoundedRect(bx + math.floor((band.w - gw) / 2), by + math.floor((band.h - gl) / 2), gw, gl, ink,
            math.floor(gw / 2))
    end
end

-- The title the strip shows for page i: its own, else that of the page before
-- it with one (a page added by hand belongs to the chapter page before it).
local function titleFor(pages, i)
    for k = i, 1, -1 do
        local t = pages[k] and pages[k].title
        if t and t ~= "" then return t end
    end
end

-- "Chapter · 2/5", made again only when it changes; `room`: px kept free at its
-- right (the highlight's menu button).
function NotesView:stripText(room)
    local nb = self.notebook
    if not nb then return nil end
    local name = titleFor(nb.pages, nb.index) or self:docName()
    local text = string.format("%s \u{00B7} %d/%d", name, nb.index, nb:count())
    local max_w = self._strip.w - Screen:scaleBySize(16) - (room or 0)
    if self._strip_w and self._strip_text == text and self._strip_max == max_w then return self._strip_w end
    if self._strip_w then self._strip_w:free() end
    self._strip_text, self._strip_max = text, max_w
    self._strip_w = TextWidget:new{ text = text, face = Font:getFace("smallinfofont"), max_width = max_w }
    return self._strip_w
end

-- The reader's highlight the page shown is the note of: its place in the
-- reader's list (nil on any other page, or once the highlight is gone).
function NotesView:pageHighlightIndex()
    local nb = self.notebook
    local page = nb and nb.pages[nb.index]
    local hl = page and type(page.book) == "table" and page.book.hl
    if not (hl and self.book and self.book.findHighlight) then return nil end
    local ok, _anno, index = pcall(self.book.findHighlight, self.book, hl)
    return ok and index or nil
end

-- On a highlight's page the strip ends in a button for KOReader's menu for that
-- highlight (delete it, its colour, its typed note...): { w, text } or nil.
function NotesView:stripMenuButton()
    if not self:pageHighlightIndex() then return nil end
    if not self._strip_menu then
        local text = TextWidget:new{ text = _("Highlight menu"), face = Font:getFace("x_smallinfofont"),
            max_width = math.floor(self._strip.w * 0.45) }
        self._strip_menu = { text = text, w = text:getSize().w + Screen:scaleBySize(16) }
    end
    return self._strip_menu
end

function NotesView:freeStrip()
    if self._strip_w then self._strip_w:free(); self._strip_w = nil end
    if self._strip_menu then self._strip_menu.text:free(); self._strip_menu = nil end
end

-- A page turn changes the strip, which is chrome: paint it all.
function NotesView:nbLoad(...)
    InkAwayView.nbLoad(self, ...)
    if self.floating then self._paint_all = true; UIManager:setDirty(self, "ui") end
end

------------------------------------------------------------------------------
-- Touch
------------------------------------------------------------------------------



------------------------------------------------------------------------------
-- Beside the book (#98)
------------------------------------------------------------------------------

-- The layout beside the book: the one last chosen, else the notes on the right
-- on a landscape screen and under the book on a portrait one.
function NotesView:splitSide()
    local saved = self:getSetting(SPLIT_SETTING)
    if saved == "right" or saved == "left" or saved == "bottom" then return saved end
    return self.screen_w > self.screen_h and "right" or "bottom"
end

-- The side of the book the notes go on side by side: the one last chosen there.
function NotesView:splitLR()
    return self:getSetting(LR_SETTING) == "left" and "left" or "right"
end

-- Can the notes page change shape beside the book? Not a page imported from a
-- PDF (the PDF's own size) nor a notebook from another reader (fitted as it is).
function NotesView:canTurnPage()
    local nb = self.notebook
    return nb ~= nil and not self.nb_fit and not (nb.template and nb.template.pdf_path)
end

-- The page in the shape beside the book (see splitPageClass), as the app's
-- Landscape turns it: the same page, wider; what lies past its new edge is
-- kept, only not shown, until it is turned back.
function NotesView:applySplitPage(side)
    if not self:canTurnPage() then return end
    local a, b = math.min(self.screen_w, self.screen_h), math.max(self.screen_w, self.screen_h)
    local W, H = a, b
    if self:splitPageClass(side) == "landscape" then W, H = b, a end
    local v = self.view
    if v.canvas_w == W and v.canvas_h == H then return end
    self.notebook.w, self.notebook.h = W, H
    self:resizePage(W, H)
    self:composeCanvas()
    self._split_turned = (W ~= self.screen_w or H ~= self.screen_h) or nil
end

-- The page the size of the screen again, as the window and the app show it.
function NotesView:restoreSplitPage()
    if not self._split_turned then return end
    self._split_turned = nil
    local W, H = self.screen_w, self.screen_h
    if self.notebook then self.notebook.w, self.notebook.h = W, H end
    self:resizePage(W, H)
    self:composeCanvas()
end

-- Put the notes beside the book in layout `side` (nil: back in the window over
-- it), or lay them out again there after a change of layout, share, toolbar or
-- page. The book is laid out in its part, and takes the touches there.
function NotesView:setSplit(side, force)
    if not self.floating then return end
    if self.split == side and not force then return end
    if side and not (self.book and self.book.setReaderArea) then return end
    self:flushPending()
    self:resetLasso()
    local book = self.book
    if side then
        local area = self:splitRects(side)
        if not book:setReaderArea(area.w, area.h, area.x) then
            self:showNotice(_("This book can't be shown beside its notes."), 2)
            return
        end
        self:setSetting(SPLIT_SETTING, side)
        self.split = side
        self:applySplitPage(side)
    else
        book:setReaderArea(nil)
        self.split = nil
        self:restoreSplitPage()
        -- the page the book shows now, around the window again
        if self.behind_bb then pcall(book.snapshot, book, self.behind_bb, true) end
    end
    self.covers_fullscreen = side == nil   -- (beside it, the reader paints the book)
    self:relayout()
    self._paint_all = true
    UIManager:setDirty(side and "all" or self, "full")
end

-- From the window: beside the book, as last laid out. Beside it: back in the
-- window (its choices are under the settings button).
function NotesView:toggleSplit()
    if self.split then return self:setSplit(nil) end
    self:setSplit(self:splitSide())
end

-- The settings beside the book (the gear in its toolbar): which notebook, the
-- layout, the toolbar's side, the page's shape, where the zoom and Pan buttons
-- are, the halves made equal again, back to the window, and the app's own
-- settings for the rest (paper, templates, refreshes).
function NotesView:openSplitSheet()
    local field = "_split_sheet"
    local content_w, gap = self:sheetWidth()
    local function close() self:closeSheet(field) end
    local function vspan(n) return require("ui/widget/verticalspan"):new{ width = Screen:scaleBySize(n) } end
    local function relay(fn)
        return function(v)
            close()
            fn(v)
            self:setSplit(self.split, true)
        end
    end
    local half = math.floor((content_w - gap) / 2)
    local function pair(a, b)
        return require("ui/widget/horizontalgroup"):new{ align = "center", a,
            require("ui/widget/horizontalspan"):new{ width = gap }, b }
    end
    local build = function()
        local VerticalGroup = require("ui/widget/verticalgroup")
        local g = VerticalGroup:new{ align = "left",
            self:sheetTitle(_("Split screen"), content_w, _("Close"), close), vspan(10) }
        -- the notebook: the book's notes, or any other of the library
        table.insert(g, self:sheetLabel(_("Notebook"), true))
        table.insert(g, vspan(6))
        table.insert(g, pair(
            self:actionButton(_("This book's notes"), half, function() close(); self:useNotebook(nil) end,
                not self.other_path, nil, "booknotes"),
            self:actionButton(self.other_path and Storage.stem(self.other_path) or _("Another notebook\u{2026}"), half,
                function() close(); self:chooseOtherNotebook() end, self.other_path ~= nil, nil, "notebook")))
        table.insert(g, vspan(14))
        local stacked = self.split == "bottom"
        table.insert(g, self:labelledRow(_("Layout"),
            { { "bottom", _("Stacked") }, { "side", _("Side by side") } }, stacked and "bottom" or "side", content_w,
            relay(function(v)
                if v == "side" then v = self:splitLR() end
                self:setSetting(SPLIT_SETTING, v); self.split = v
            end)))
        if not stacked then
            -- (the left for the left-handed: the arm then lies over the notes,
            -- not over the book)
            table.insert(g, vspan(12))
            table.insert(g, self:labelledRow(_("Notes side"),
                { { "left", _("Left") }, { "right", _("Right") } }, self.split, content_w,
                relay(function(v)
                    self:setSetting(LR_SETTING, v); self:setSetting(SPLIT_SETTING, v); self.split = v
                end)))
        end
        table.insert(g, vspan(12))
        -- (four sides: a row of their own, so each name fits)
        table.insert(g, self:sheetLabel(_("Toolbar side"), true))
        table.insert(g, vspan(6))
        table.insert(g, self:segmentedRow(
            { { "top", _("Top") }, { "left", _("Left") }, { "right", _("Right") }, { "bottom", _("Bottom") } },
            self:splitBarSide(), content_w, relay(function(v) self:setSetting(BAR_SETTING, v) end)))
        if self:canTurnPage() then
            table.insert(g, vspan(12))
            table.insert(g, self:labelledRow(_("Notes page"),
                { { "portrait", _("Portrait") }, { "landscape", _("Landscape") } },
                self:splitPageClass(), content_w, relay(function(v) self:setSetting(PAGE_SETTING, v) end)))
        end
        table.insert(g, vspan(12))
        table.insert(g, self:labelledRow(_("Zoom and Pan buttons"),
            { { "right", _("Right") }, { "left", _("Left") }, { "hidden", _("Hidden") } }, self.fab_side, content_w,
            function(side)
                self.fab_side = side
                self:setSetting("inkaway_fab_side", side)
                self._paint_all = true
                UIManager:setDirty(self, "ui")
                self:rebuildSheet(field)
            end))
        table.insert(g, vspan(8))
        table.insert(g, self:sheetHint(_("Hold the line between the book and the notes, then drag it to give either more room."), content_w, 14))
        table.insert(g, vspan(14))
        table.insert(g, pair(
            self:actionButton(_("Equal halves"), half, relay(function() self:setSetting(FRAC_SETTING .. "_" .. self.split, nil) end),
                false, nil, "split"),
            self:actionButton(_("More settings\u{2026}"), half, function() close(); self:openSettings() end,
                false, nil, "menu")))
        table.insert(g, vspan(10))
        table.insert(g, self:actionButton(_("Back to the window"), content_w, function() close(); self:setSplit(nil) end,
            true, nil, "booknotes"))
        return g
    end
    self:showSheet(field, build, { top = self.split == "bottom" })
end

-- Choose another notebook of the library to go beside the book: its folders to
-- go into and its notebooks, from the library's top.
function NotesView:chooseOtherNotebook()
    local root = self:libraryDir()
    local function show(dir)
        local items = {}
        if dir ~= root and Storage.within(dir, root) then
            local up = Storage.dirName(dir)
            items[1] = { label = "\u{2039} " .. (up == root and _("Library") or Storage.baseName(up)),
                cb = function() show(up) end }
        end
        for _i, it in ipairs(self:libraryItems(dir)) do
            if it.folder then
                items[#items + 1] = { label = it.label .. "  \u{203A}", icon = "folder", cb = function() show(it.path) end }
            elseif not it.picture and it.path ~= self.doc_path and Library.isNotebookFile(it.path) then
                items[#items + 1] = { label = it.label, icon = "notebook", cb = function() self:useNotebook(it.path) end }
            end
        end
        self:chooseFromList{ field = "_split_pick", title = _("A notebook beside the book"),
            note = dir == root and _("Library") or Storage.baseName(dir), items = items,
            empty = _("No other notebook here"), close_text = _("Cancel") }
    end
    show(root)
end

-- Show the notebook at `path` (nil: the book's own notes) in place of the one
-- shown, and remember it for this book beside the book. What was shown is
-- saved first, at the screen's size.
function NotesView:useNotebook(path)
    if path == self.other_path and self.notebook then return end
    self:flushPending()
    self:resetLasso()
    self:restoreSplitPage()
    self:pruneFreshPage()
    if self.notebook then self:nbSyncOut() end
    self:saveDocument()
    if not self.other_path and self.doc_written and self.doc_path then self.book:setNotesPath(self.doc_path) end
    self.other_path = path
    if self.split then self.book:setSplitNotebook(path) end
    self:openStartDocument()
    if self.split then self:applySplitPage(self.split) end
    self:relayout()
    self:updateToolbarActive()
    self._paint_all = true
    UIManager:setDirty(self.split and "all" or self, "ui")
end

------------------------------------------------------------------------------
-- The line between the book and its notes: a hold, then a drag, resizes them
------------------------------------------------------------------------------

-- The band between them, a little wider to the touch.
function NotesView:dividerHit(pos)
    if not (self.split and pos) then return false end
    local _book, _panel, band = self:splitRects()
    local slack = Screen:scaleBySize(6)
    if self.split == "bottom" then return pos.y >= band.y - slack and pos.y < band.y + band.h + slack end
    return pos.x >= band.x - slack and pos.x < band.x + band.w + slack
end

-- The book's share for a drag that reached `pos`.
function NotesView:fracAt(pos)
    local D = self:dividerSize()
    local total, at
    if self.split == "bottom" then total, at = self.screen_h - D, pos.y - D / 2
    else total, at = self.screen_w - D, pos.x - D / 2 end
    local f = at / total
    if self.split == "left" then f = 1 - f end   -- (the book is on the line's right)
    return math.max(FRAC_MIN, math.min(FRAC_MAX, f))
end

-- Where the line would be with the book's share `frac`, while it is dragged.
function NotesView:showDividerAt(frac)
    local old = self._divider_frac
    self._divider_frac = frac
    local W, H = self.screen_w, self.screen_h
    local function rectFor(f)
        if not f then return nil end
        local _b, _p, band = self:splitRects(nil, f)
        return band
    end
    local a, b = rectFor(old), rectFor(frac)
    local r = a or b
    if a and b then
        local x0, y0 = math.min(a.x, b.x), math.min(a.y, b.y)
        r = { x = x0, y = y0, w = math.max(a.x + a.w, b.x + b.w) - x0, h = math.max(a.y + a.h, b.y + b.h) - y0 }
    end
    if not r then return end
    local Geom = require("ui/geometry")
    UIManager:setDirty("all", function()
        return "fast", Geom:new{ x = math.max(0, r.x - 2), y = math.max(0, r.y - 2),
            w = math.min(W, r.w + 4), h = math.min(H, r.h + 4) }
    end)
end

-- A touch on the band: a hold takes the line, a drag moves it, the lift lays
-- the book and its notes out at the new share. Returns whether it was the band's.
function NotesView:dividerGesture(ev)
    local g = ev.ges
    if g == "touch" then
        self._divider_touch = self:dividerHit(ev.pos) or nil
        return self._divider_touch ~= nil
    end
    -- (a hold with no touch before it: whose it is from where it is)
    if g == "hold" and self._divider_touch == nil and self:dividerHit(ev.pos) then self._divider_touch = true end
    if not self._divider_touch then return false end
    if g == "hold" then
        self._divider_drag = true
        self:showDividerAt(self:fracAt(ev.pos))
    elseif (g == "hold_pan" or g == "pan") and self._divider_drag then
        local now = self:nowMs()
        if not self._divider_at or now - self._divider_at > 120 then
            self._divider_at = now
            self:showDividerAt(self:fracAt(ev.pos))
        end
    elseif g == "hold_release" or g == "pan_release" or g == "tap" or g == "swipe" then
        local frac = self._divider_drag and self:fracAt(ev.pos or {}) or nil
        self._divider_touch, self._divider_drag, self._divider_at, self._divider_frac = nil, nil, nil, nil
        if frac and ev.pos then
            self:setSetting(FRAC_SETTING .. "_" .. self.split, frac)
            self:setSplit(self.split, true)
        else
            self._paint_all = true
            UIManager:setDirty("all", "ui")
        end
    end
    return true
end

-- Beside the book, a touch that starts on the book's part is the book's, to
-- its end: it goes to the reader (turning pages, its menus, selecting text);
-- one on the line between them resizes them.
-- The gestures that end a contact: the next one decides afresh whose it is.
local ENDS = { tap = true, double_tap = true, hold_release = true, pan_release = true, swipe = true,
    two_finger_tap = true, two_finger_swipe = true, two_finger_pan_release = true, two_finger_hold_release = true,
    multiswipe = true, spread = true, pinch = true, rotate = true }

function NotesView:onGesture(ev)
    if self.split and self.floating and ev and ev.pos and self.book and self.book.ui then
        if self:dividerGesture(ev) then return true end
        -- whose the contact is: decided where it starts (its touch, or the
        -- gesture itself when no touch came first), never left over from the
        -- one before, which would send a tap on the notes' toolbar to the book
        if ev.ges == "touch" or self._book_touch == nil then
            self._book_touch = not inRectPos(ev.pos, self._panel)
        end
        local to_book = self._book_touch
        -- the writing hand resting on the book: with the pen down, hovering or
        -- just lifted (or a palm seen), a finger contact on the book is kept
        -- from it for its whole length, as on the notes; the pen working the
        -- book still reaches it (see fingerRejected)
        if to_book and (ev.ges == "touch" or self._book_palm == nil) then
            self._book_palm = self:fingerRejected(ev.pos)
        end
        local palm = to_book and (self._book_palm or self:fingerRejected(ev.pos))
        if ENDS[ev.ges] then self._book_touch, self._book_palm = nil, nil end
        if palm then return true end
        if to_book then
            local Event = require("ui/event")
            local dx = self.book.readerX and self.book:readerX() or 0
            if dx ~= 0 then ev = require("ink/reader/shift").gesture(ev, dx) end
            self.book.ui:handleEvent(Event:new("Gesture", ev))
            return true
        end
    end
    local base = InkAwayView.onGesture   -- (KOReader's InputContainer dispatching)
    return base and base(self, ev)
end

-- Beside the book, the page turn buttons turn the book's pages.
function NotesView:onIaKeyFwd()
    if self.split then self.book:turn(1); return true end
    return InkAwayView.onIaKeyFwd(self)
end
function NotesView:onIaKeyBack()
    if self.split then self.book:turn(-1); return true end
    return InkAwayView.onIaKeyBack(self)
end

-- A tap outside the window closes it; on a highlight's page, a tap on the strip
-- opens KOReader's menu for that highlight.
function NotesView:onIaTap(arg, ges)
    if self.floating and ges and ges.pos and not inRect(ges.pos, self._panel) then
        self:closeCanvas()
        return true
    end
    if self.floating and ges and ges.pos and inRect(ges.pos, self._strip) then
        local book = self.book
        local index = self:pageHighlightIndex()
        if index then
            self:closeCanvas()
            UIManager:nextTick(function()
                local h = book.ui.highlight
                if h and h.showHighlightDialog then h:showHighlightDialog(index) end
            end)
            return true
        end
    end
    return InkAwayView.onIaTap(self, arg, ges)
end

-- A swipe that starts on the book around the window does nothing.
function NotesView:onIaSwipe(arg, ges)
    if self.floating and ges and ges.pos and not inRect(ges.pos, self._panel) then return true end
    return InkAwayView.onIaSwipe(self, arg, ges)
end

------------------------------------------------------------------------------
-- The book's notebook
------------------------------------------------------------------------------

-- The notebook the book's notes are in: the one it was last saved as (found
-- again when it was renamed or moved in the library since), else one named
-- after the book in the Book notes folder (with the author when another book
-- of that name has it).
function NotesView:notesPathFor(info)
    local linked = self.book:notesPath()
    if linked and Storage.exists(linked) then return linked end
    if linked then
        local found = self:findMovedNotes(linked, info.md5)
        if found then
            self.book:setNotesPath(found)
            return found
        end
    end
    local dir = self:bookNotesDir()
    local path = Storage.join(dir, BookNotes.fileName(info.title) .. "." .. Project.EXT)
    if Storage.exists(path) then
        local data = Project.load(path)
        if data and BookNotes.otherBook(data.pages, info.md5) then
            local name = BookNotes.fileName(info.author and (info.title .. " (" .. info.author .. ")") or info.title)
            path = Storage.join(dir, name .. "." .. Project.EXT)
            if Storage.exists(path) then
                local d2 = Project.load(path)
                if d2 and BookNotes.otherBook(d2.pages, info.md5) then
                    path = Storage.uniquePath(dir, name, Project.EXT)
                end
            end
        end
    end
    return path
end

-- Does the file at `path` hold `needle`? Read a piece at a time, so a big
-- notebook is not held whole just to look.
local function fileHas(path, needle)
    local f = io.open(path, "rb")
    if not f then return false end
    local tail = ""
    while true do
        local chunk = f:read(256 * 1024)
        if not chunk then break end
        local s = tail .. chunk
        if s:find(needle, 1, true) then f:close(); return true end
        tail = s:sub(-(#needle - 1))
    end
    f:close()
    return false
end

-- The book's notes, saved at `lost` before and not there now: their folder or
-- the notebook itself was renamed or moved in the library (#54). Looks through
-- the library's notebooks (not the trash) for the one whose chapter pages are
-- this book's (`md5`); for a book without a checksum, only a notebook of the
-- same name that is the only one and says it is for no book. Only reads.
function NotesView:findMovedNotes(lost, md5)
    local docs = {}
    for _i, e in ipairs(Search.walk(self:libraryDir(), Library.INTERNAL)) do
        if e.kind == "doc" then docs[#docs + 1] = e end
    end
    local order, name = BookNotes.searchOrder(docs, lost)
    if md5 then
        for _i, d in ipairs(order) do
            if fileHas(d.path, md5) then
                local data = Project.load(d.path)
                if data and BookNotes.ofBook(data.pages, md5) then return d.path end
            end
        end
        return nil
    end
    local same = {}
    for _i, d in ipairs(order) do
        if (d.path:match("([^/]+)$") or "") == name then same[#same + 1] = d end
    end
    if #same ~= 1 then return nil end
    local data = Project.load(same[1].path)
    if data and data.pages and not BookNotes.tagged(data.pages) then return same[1].path end
    return nil
end

function NotesView:openStartDocument()
    -- another notebook chosen to go beside the book: as it is, no chapter pages
    if self.other_path then
        if Storage.exists(self.other_path) and self:openDocument(self.other_path) then return end
        self.other_path = nil
    end
    local info = self.book:notesInfo()
    local path = self:notesPathFor(info)
    if not (Storage.exists(path) and self:openDocument(path)) then
        self:startNotebook({ style = self.nb_style,
            size = self.nb_size or self.grid_size or 40,
            strength = self.nb_strength or self.grid_strength or 45 })
        self.doc_path, self.doc_written = path, false
        self:resetSaveState()
    end
    if self.notebook then
        if self.highlight then self:goToHighlight(info) else self:goToChapter(info) end
    end
end

-- The highlight's note: its page, or a new one titled with its words, after its
-- chapter's pages.
function NotesView:goToHighlight(info)
    local nb, hl = self.notebook, self.highlight
    local place = BookNotes.placeForHighlight(nb.pages, hl.key, hl)
    if place.index and not place.claim then return self:nbGoTo(place.index) end
    local tag = { toc = hl.key, md5 = info.md5, hl = { dt = hl.dt, pos0 = hl.pos0, pos1 = hl.pos1 } }
    local title = BookNotes.quote(hl.text)
    if place.claim then
        local p = nb.pages[1]
        p.book, p.title = tag, title
        self._fresh_page = p
        self:nbLoad()
    else
        local page = nb:newPage()
        page.title, page.book = title, tag
        local at = nb:insertPage(page, place.insert)
        self._fresh_page = page
        self:markDirty()
        self:nbGoTo(at)
    end
end

-- Has the highlight's note ink now (after closing, its page left empty went)?
function NotesView:highlightNoteHasInk()
    local nb, hl = self.notebook, self.highlight
    if not (nb and hl) then return false end
    for _i, p in ipairs(nb.pages) do
        if BookNotes.isNoteOf(p.book, hl) then return #(p.ops or {}) > 0 end
    end
    return false
end

-- The chapter's last page, or a new page for it in the book's order.
function NotesView:goToChapter(info)
    local nb = self.notebook
    local place = BookNotes.placeFor(nb.pages, info.key)
    local tag = info.key and { toc = info.key, md5 = info.md5 } or nil
    local title = info.chapter and info.chapter ~= "" and info.chapter or nil
    if place.claim then
        local p = nb.pages[1]
        p.book, p.title = tag, p.title or title
        self:nbLoad()
    elseif place.insert then
        local page = nb:newPage()
        page.title, page.book = title, tag
        local at = nb:insertPage(page, place.insert)
        self._fresh_page = page
        self:markDirty()
        self:nbGoTo(at)
    else
        self:nbGoTo(place.index)
    end
end

-- A chapter page opened for this visit goes again if it was left empty, with
-- the pages added by hand after it, as long as they are all empty: a page
-- written on keeps the chapter page it belongs to.
function NotesView:pruneFreshPage()
    local nb, page = self.notebook, self._fresh_page
    self._fresh_page = nil
    if not (nb and page) then return end
    self:nbSyncOut()
    local first
    for i, p in ipairs(nb.pages) do
        if p == page then first = i; break end
    end
    if not first then return end
    local last = first
    while nb.pages[last + 1] and not nb.pages[last + 1].book do last = last + 1 end
    if last - first + 1 >= nb:count() then return end   -- a notebook keeps a page
    for i = first, last do
        if #(nb.pages[i].ops or {}) > 0 then return end
    end
    for i = last, first, -1 do table.remove(nb.pages, i) end
    if nb.index > last then nb.index = nb.index - (last - first + 1)
    elseif nb.index >= first then nb.index = first - 1 end
    nb.index = math.max(1, math.min(nb.index, #nb.pages))
    -- the canvas follows, so the save that comes with closing keeps that page
    self.canvas:setOps(nb:currentOps())
    self._page_rev = self.canvas.rev
    self.dirty = true
end

-- The "Book notes" folder is made with the notebook's first save.
function NotesView:saveDocument(force)
    if self.doc_path and not self.doc_written then Storage.ensureDir(Storage.dirName(self.doc_path)) end
    return InkAwayView.saveDocument(self, force)
end

-- In the window the notes are not the app's last document; full screen they are.
function NotesView:rememberDoc(path)
    if not self.floating then return InkAwayView.rememberDoc(self, path) end
end

------------------------------------------------------------------------------
-- Full screen, and closing
------------------------------------------------------------------------------

-- The same view, now the normal app over the whole screen: its toolbar, page
-- bar and zoom, the same page.
function NotesView:expand()
    if not self.floating then return end
    if self.split then
        -- (the book over the whole screen again first; full screen covers it)
        self.book:setReaderArea(nil)
        self.split, self.covers_fullscreen = nil, true
        self:restoreSplitPage()
    end
    self:flushPending()
    self:resetLasso()
    self.floating = false
    self._bar_x, self._bar_y = nil, nil
    if self.behind_bb then self.behind_bb:free(); self.behind_bb = nil end
    self:freeStrip()
    InkAwayView.initLayout(self, self.screen_w, self.screen_h)
    self.nb_bar_h = self:nbBarHeight()
    InkAwayView.recomputeArea(self)
    self:renderView()
    self:updateToolbarActive()
    if self.doc_written then InkAwayView.rememberDoc(self, self.doc_path) end
    self._paint_all = true
    UIManager:setDirty(self, "full")
end

function NotesView:onCloseWidget()
    local book = self.book
    if book and book._notes_view == self then book._notes_view = nil end   -- first (see ReaderInkView)
    if self.split and book then
        self.split = nil
        book:setReaderArea(nil)   -- the book over the whole screen again
    end
    -- (saved the size of the screen, as the app opens it)
    if self._split_turned and self.notebook then
        self.notebook.w, self.notebook.h = self.screen_w, self.screen_h
        self._split_turned = nil
    end
    self:pruneFreshPage()
    if self.notebook then self:nbSyncOut() end
    local has = self.highlight and self:highlightNoteHasInk()
    InkAwayView.onCloseWidget(self)
    -- (another notebook beside the book is never taken for the book's notes)
    if book and self.doc_written and self.doc_path and not self.other_path then book:setNotesPath(self.doc_path) end
    if book and self.highlight then pcall(book.linkHighlightNote, book, self.highlight, has and self.doc_written) end
end

function NotesView:free()
    if self.behind_bb then self.behind_bb:free(); self.behind_bb = nil end
    self:freeStrip()
    InkAwayView.free(self)
end

return NotesView
