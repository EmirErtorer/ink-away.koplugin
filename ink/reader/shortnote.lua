--[[
A short handwritten note on one of the reader's highlights (#135): a small window
right under the highlight, or above it when there is no room below, as wide as the
text and about a fifth of the screen tall until its grip is held and dragged (it then opens
in that size), the page still showing around it. It is the canvas itself, laid out small, with a strip of tools along its bottom: pen,
eraser, undo, the highlight's menu, Open as full page and close.

  * its ink is kept with the book's ink (hl_short, see ink/reader/bookink.lua), as
    the canvas saves itself; a note left empty is no note;
  * a tap outside the window closes it;
  * Open as full page gives it a page of the book's notes (NotesView:takeShortNote),
    and Small window there brings it back (NotesView:toSmallWindow);
  * on closing, the highlight gets KOReader's note "(Handwritten note)", or loses it
    (Book:linkHighlightNote).

The ink is in screen pixels, at the size it was written. A window of another size
(resized, the screen turned, another reader) shows it at its real size as far as it
fits.
]]

local Blitbuffer = require("ffi/blitbuffer")
local Kit = require("ink/ui/kit")
local Button = require("ink/ui/kit").Button
local CenterContainer = require("ui/widget/container/centercontainer")
local Device = require("device")
local FrameContainer = require("ink/ui/kit").FrameContainer
local Geom = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local flatIcon = require("ink/ui/flaticon")
local TextWidget = require("ink/ui/kit").TextWidget
local UIManager = require("ui/uimanager")
local logger = require("logger")
local _ = require("ink/l10n")
local Canvas = require("ink/canvas")
local InkAwayView = require("ink/view")
local Look = require("ink/cards/look")
local Place = require("ink/reader/place")
local Skin = require("ink/ui/skin")
local Theme = require("ink/ui/theme")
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

-- Its size as last dragged: { w, h }, shares of the screen's width and height.
ShortNote.SIZE = "inkaway_shortnote_size"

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

-- The strip along the window's free edge (the one away from the highlight), with the
-- grip that resizes it.
function ShortNote:gripSize() return S(20) end

-- The smallest window (the tools in a row, and room for a line of writing), and
-- the widest.
function ShortNote:sizeLimits()
    local widest = self.screen_w - 2 * S(14)
    return min(widest, S(48) * 6 + S(16)), S(44) + self:gripSize() + S(68), widest
end

-- How tall it is until it was dragged.
function ShortNote:usualHeight() return max(floor(self.screen_h * 0.2), S(150)) + self:gripSize() end

-- The size it opens in: the one it was last dragged to (kept as shares of the
-- screen), else as wide as the text and a little over a fifth of the screen tall.
function ShortNote:wantedSize()
    local W, H = self.screen_w, self.screen_h
    local min_w, min_h, widest = self:sizeLimits()
    local kept = self:getSetting(ShortNote.SIZE)
    if type(kept) ~= "table" then kept = {} end
    local w = tonumber(kept.w) and floor(kept.w * W + 0.5) or widest
    local h = tonumber(kept.h) and floor(kept.h * H + 0.5) or self:usualHeight()
    return max(min_w, min(widest, w)), max(min_h, min(floor(H * 0.9), h))
end

-- The top and bottom a window may reach.
function ShortNote:edges()
    local view, bottom = self.book.ui.view, self.screen_h - S(8)
    if view and view.footer_visible and view.footer and view.footer.getHeight then
        bottom = min(bottom, self.screen_h - view.footer:getHeight() - S(4))
    end
    return S(8), bottom
end

-- Where a window `h` tall goes: under the highlight, or over it, less tall where it
-- would cover the highlight and there is fair room beside it. Returns its top, its
-- height, and whether its free edge is the top one.
function ShortNote:placeWindow(h)
    local gap = S(6)
    local edge, bottom = self:edges()
    local y0, y1 = self:highlightSpan()
    if not y0 then return floor((self.screen_h - h) / 2), h, false end
    local under, over = floor(bottom - y1 - gap), floor(y0 - gap - edge)
    if h <= under then return floor(y1 + gap), h, false end
    if h <= over then return floor(y0 - gap - h), h, true end
    local _w, least = self:sizeLimits()
    local room = max(under, over)
    if room >= max(least, floor(self.screen_h * 0.2)) then
        if under >= over then return floor(y1 + gap), under, false end
        return floor(y0 - gap - over), over, true
    end
    if self.screen_h - y1 > y0 then return floor(max(edge, bottom - h)), h, true end
    return edge, h, false
end

-- Lay the window out at `p` ({ x, y, w, h }): the ink, the tools under it, and the
-- grip along the free edge. Returns the ink's width and height.
function ShortNote:layoutPanel(p)
    local bar, pad, grip = S(44), S(4), self:gripSize()
    self._panel = p
    local top = p.y + (self._grip_top and grip or pad)
    local foot = p.y + p.h - (self._grip_top and pad or grip)
    self._grip = { x = p.x, y = self._grip_top and p.y or foot, w = p.w, h = grip }
    self._bar_x, self._bar_y = p.x + pad, foot - bar
    self:buildToolbar(p.w - 2 * pad, bar)
    self[1] = self.toolbar
    return p.w - 2 * pad, self._bar_y - top, p.x + pad, top
end

-- How the ink `ops` shows in aw x ah: at its real size, or smaller to fit.
function ShortNote:inkZoom(ops, aw, ah)
    local z = min(self.screen_w, self.screen_h) / self._sw
    for _i, op in ipairs(ops or {}) do
        local ok, _a, _b, x1, y1 = pcall(Canvas.opBox, op)
        if ok and x1 then z = min(z, aw / max(1, x1), ah / max(1, y1)) end
    end
    return math.abs(z - 1) < 0.01 and 1 or z
end

function ShortNote:initLayout(W, H)
    local w, h = self:wantedSize()
    local y
    y, h, self._grip_top = self:placeWindow(h)
    local aw, ah, ax, ay = self:layoutPanel({ x = floor((W - w) / 2), y = y, w = w, h = h })
    local note = self.book:shortNote(self.highlight.dt)
    self._note = note
    self._sw = note and note.sw or min(W, H)
    local z = self:inkZoom(note and note.ops, aw, ah)
    local cw, ch = max(1, floor(aw / z + 0.5)), max(1, floor(ah / z + 0.5))
    self.canvas = Canvas.new(cw, ch)
    self.view = { area_x = ax, area_y = ay, area_w = aw, area_h = ah,
        canvas_w = cw, canvas_h = ch, zoom = z, pan_x = 0, pan_y = 0 }
    self.zoom_min = z
end

------------------------------------------------------------------------------
-- Resizing: the grip dragged up or down makes it taller or shorter, one of the
-- strip's ends sideways too makes it wider or narrower. The size is kept.
------------------------------------------------------------------------------

function ShortNote:gripHit(pos)
    local g, slack = self._grip, S(10)
    if not (g and pos) then return false end
    -- (a finger's room around it, on the page's side)
    local y0, y1 = g.y - (self._grip_top and slack or 0), g.y + g.h + (self._grip_top and 0 or slack)
    return pos.x >= g.x - slack and pos.x < g.x + g.w + slack and pos.y >= y0 and pos.y < y1
end

-- The window for a drag that reached `pos`: the edge by the highlight stays, and it
-- stays in the middle of the screen.
function ShortNote:sizeAt(pos)
    local d, p = self._resize, self._panel
    local min_w, min_h, widest = self:sizeLimits()
    local edge, bottom = self:edges()
    local dy = pos.y - d.y
    local h, y
    if self._grip_top then
        h = max(min_h, min(p.y + p.h - edge, p.h - dy))
        y = p.y + p.h - h
    else
        h = max(min_h, min(bottom - p.y, p.h + dy))
        y = p.y
    end
    local w = max(min_w, min(widest, p.w + 2 * d.side * (pos.x - d.x)))
    w, h = floor(w + 0.5), floor(h + 0.5)
    return { x = floor((self.screen_w - w) / 2), y = floor(y + 0.5), w = w, h = h }
end

-- What a window at `p` covers, with its shadow.
function ShortNote:panelRect(p)
    local m = S(8)
    local x, y = max(0, p.x - m), max(0, p.y - m)
    return Geom:new{ x = x, y = y, w = min(self.screen_w, p.x + p.w + m) - x, h = min(self.screen_h, p.y + p.h + m) - y }
end

function ShortNote:showOutline(p)
    local r = self:panelRect(p)
    if self._outline then r = r:combine(self:panelRect(self._outline)) end
    self._outline = p
    self._paint_all = true
    UIManager:setDirty(self, "fast", r)
end

-- A touch on the grip, to its end: held first, then dragged, as the line between the
-- book and its notes (see ink/reader/split.lua), so a brush of the hand or a swipe
-- resizes nothing. Its outline shows once it is held. Returns whether the gesture
-- was the grip's.
function ShortNote:gripGesture(ev)
    local g, d = ev.ges, self._resize
    if g == "touch" then
        self._resize = nil
        -- (the writing hand resting there is not a drag)
        if not self:gripHit(ev.pos) or self:fingerRejected(ev.pos) then return false end
        self:flushPending()
        local near = self._grip.w / 4
        local side = ev.pos.x < self._grip.x + near and -1 or (ev.pos.x >= self._grip.x + self._grip.w - near and 1 or 0)
        self._resize = { x = ev.pos.x, y = ev.pos.y, side = side }
        return true
    end
    if not d then return false end
    if g == "hold" then
        d.held, d.last = true, self:sizeAt(ev.pos)
        self:showOutline(d.last)
    elseif g == "pan" or g == "hold_pan" then
        if not d.held then return true end
        d.last = self:sizeAt(ev.pos)
        local now = self:nowMs()
        if not d.at or now - d.at > 120 then
            d.at = now
            self:showOutline(d.last)
        end
    else   -- (lifted, or a second finger came)
        local shown, p = self._outline, self._panel
        local to = d.held and (g == "pan_release" or g == "hold_release") and (ev.pos and self:sizeAt(ev.pos) or d.last)
        self._resize, self._outline = nil, nil
        if to and (math.abs(to.w - p.w) >= S(4) or math.abs(to.h - p.h) >= S(4)) then
            self:resizeTo(to, shown)
        elseif shown then   -- (held and let go: as it was)
            self._paint_all = true
            UIManager:setDirty(self, "ui", self:panelRect(shown):combine(self:panelRect(p)))
        end
    end
    return true
end

function ShortNote:onGesture(ev)
    if ev and self:gripGesture(ev) then return true end
    local base = InkAwayView.onGesture   -- (KOReader's InputContainer dispatching)
    return base and base(self, ev)
end

-- The window at `p`, its ink and undo as they were, and the size kept for the next
-- one: only the side that was dragged, as the room here may be less than it wants.
function ShortNote:resizeTo(p, outline)
    local old, r = self._panel, self:panelRect(self._panel):combine(self:panelRect(p))
    if outline then r = r:combine(self:panelRect(outline)) end
    local kept = self:getSetting(ShortNote.SIZE)
    kept = type(kept) == "table" and { w = kept.w, h = kept.h } or {}
    if math.abs(p.w - old.w) >= S(4) then kept.w = p.w / self.screen_w end
    if math.abs(p.h - old.h) >= S(4) then kept.h = p.h / self.screen_h end
    if next(kept) then self:setSetting(ShortNote.SIZE, kept) end
    local v = self.view
    v.area_w, v.area_h, v.area_x, v.area_y = self:layoutPanel(p)
    v.zoom = self:inkZoom(self.canvas.ops, v.area_w, v.area_h)
    v.pan_x, v.pan_y = 0, 0
    self.zoom_min = v.zoom
    self:resizePage(max(1, floor(v.area_w / v.zoom + 0.5)), max(1, floor(v.area_h / v.zoom + 0.5)))
    if self.area_bb then self.area_bb:free() end
    self.area_bb = self:newAreaBuffer()
    self:composeCanvas()
    self:renderView()
    self._paint_all = true
    UIManager:setDirty(self, "ui", r)
end

function ShortNote:paintTo(bb, x, y)
    InkAwayView.paintTo(self, bb, x, y)
    local p = self._outline
    if not p then return end
    -- where it would be, while it is dragged
    Kit.edge(bb, x + p.x, y + p.y, p.w, p.h, max(2, S(3)), Blitbuffer.COLOR_BLACK, Skin.stock() and 0 or S(12), "mark")
end

-- The grip: a bar in the middle, and a corner at each end.
function ShortNote:paintGrip(bb, x, y)
    local g, ink = self._grip, Blitbuffer.Color8(0x55)
    if Theme.invert() then   -- (dark, as the tools beside it)
        local b, r = max(1, S(1.5)), S(12)
        ink = Blitbuffer.Color8(0xBB)
        Look.rounded(bb, x + g.x + b, y + g.y + (self._grip_top and b or 0), g.w - 2 * b, g.h - b, r - b, Blitbuffer.COLOR_BLACK)
        bb:paintRect(x + g.x + b, y + g.y + (self._grip_top and floor(g.h / 2) or 0), g.w - 2 * b, floor(g.h / 2),
            Blitbuffer.COLOR_BLACK)
    end
    local len, t = S(44), max(2, S(5))
    Kit.box(bb, x + g.x + floor((g.w - len) / 2), y + g.y + floor((g.h - t) / 2), len, t, ink, floor(t / 2), "accent", "tb")
    local arm, th, inset = S(11), max(2, S(3)), S(7)
    local cy = self._grip_top and y + g.y + inset or y + g.y + g.h - inset - th
    local ay = self._grip_top and cy or cy + th - arm
    local lx, rx = x + g.x + inset, x + g.x + g.w - inset
    Kit.fill(bb, lx, cy, arm, th, ink, "ink")
    Kit.fill(bb, lx, ay, th, arm, ink, "ink")
    Kit.fill(bb, rx - arm, cy, arm, th, ink, "ink")
    Kit.fill(bb, rx - th, ay, th, arm, ink, "ink")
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
        local ok, icon = pcall(flatIcon, { file = path, width = isz, height = isz })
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
function ShortNote:smallRect() return self:panelRect(self._panel) end

-- It shows whole: no page bar, no zoom, nothing to hide, no floating buttons.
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
    else Kit.fill(bb, x, y, self.screen_w, self.screen_h, Blitbuffer.COLOR_WHITE) end
    local b = max(1, S(1.5))
    Look.shadow(bb, x + p.x, y + p.y, p.w, p.h, r, S(5))
    Look.rounded(bb, x + p.x, y + p.y, p.w, p.h, r, Blitbuffer.COLOR_BLACK)
    Look.rounded(bb, x + p.x + b, y + p.y + b, p.w - 2 * b, p.h - 2 * b, r - b, Blitbuffer.COLOR_WHITE)
    self:paintGrip(bb, x, y)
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
        note = { ops = ops, sw = self._sw, t = os.time() }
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

-- KOReader's title bar and buttons, in its theme.
Skin.stockVariants(ShortNote, "ink/ui/stock/shortnote", { "sizeLimits", "usualHeight", "layoutPanel",
    "updateToolbarActive", "paintSurround" })

return ShortNote
