--[[
A long press on a word while annotating a book: the hold, its drag and its lift go
to the reader as they are, so what opens is whatever opens without the toolbar
(KOReader's dictionary or its menu for selected words, as set there, or what a
plugin puts in their place). Nothing is looked up here.

Only a finger that is not drawing does this: one that navigates (palm rejection
on), or one holding the lasso where fingers draw. The pen never does, and a pen that comes near while
the finger is down calls it off, since that finger was the writing hand.

The page shown here is a picture of the reader's, so the words picked are shown
with the highlighter's underline, and the picture is taken again when the reader
changed the page (a highlight or a note made from the menu, undone here like any).
What leaves the page (a search, a link) closes annotation mode, its ink saved
before the lift.

`self._lookup`, from the hold to the next touch on the page:
  h        the reader's highlight module
  held     the finger is still down
  cleared  the reader let go of the words
  changed  it changed the page's highlights meanwhile

Mixed into ReaderInkView, as the page-turn bar is (ink/reader/vbar.lua).
]]

local Device = require("device")
local Event = require("ui/event")
local UIManager = require("ui/uimanager")
local logger = require("logger")
local InkAwayView = require("ink/view")

local Screen = Device.screen

local Lookup = {}

Lookup.SETTING = "inkaway_book_lookup"

-- A finger down this soon (ms, its hold included) after a stroke is the hand
-- being put down.
local AFTER_STROKE_MS = 1000

function Lookup:lookupOn()
    local ui = self.book and self.book.ui
    return self:getSetting(Lookup.SETTING, true) ~= false and self.book.surface == nil
        and ui ~= nil and ui.highlight ~= nil and ui.handleEvent ~= nil
end

-- Did the reader's "Select" start a highlight that the next words end?
function Lookup:lookupSelecting()
    return self:lookupOn() and self.book.ui.highlight.select_mode and true or false
end

-- Is there a word at `pos` for a long press?
function Lookup:lookupWordAt(pos)
    if not (pos and self:lookupOn() and self.book.wordUnder) then return false end
    local ok, on = pcall(self.book.wordUnder, self.book, pos.x, pos.y, Screen:scaleBySize(4))
    return ok and on or false
end

-- Give the reader a gesture, as if nothing were over it.
function Lookup:lookupSend(ges)
    local ok, err = pcall(self.book.ui.handleEvent, self.book.ui, Event:new("Gesture", ges))
    if not ok then logger.warn("Ink Away: the reader's long press failed:", err) end
    if self.bounds then self._paint_all = true end   -- (the book and its notes paint again under the toolbar)
    return ok
end

-- A finger held at a word: the reader's long press begins. Returns whether it did.
function Lookup:lookupStart(ges)
    if not (ges and self:lookupWordAt(ges.pos)) then return false end
    -- a hand, not a finger: more than one contact, or right after writing
    local gd = Device.input and Device.input.gesture_detector
    if gd and (tonumber(gd.contact_count) or 0) > 1 then return false end
    if self.palm_reject and self._stroke_at and self:nowMs() - self._stroke_at < AFTER_STROKE_MS then return false end
    self:lookupEnd()
    local h = self.book.ui.highlight
    local L = { h = h, held = true }
    self._lookup = L
    if not self:lookupSend(ges) then self:lookupEnd(); return false end
    -- the reader lets go of the words (its popup closed), or searches the book
    local function follow(name, after)
        local own, orig = rawget(h, name), h[name]
        if type(orig) ~= "function" then return end
        local wrap = function(...)
            local r = orig(...)
            if self._lookup == L then after() end
            return r
        end
        h[name] = wrap
        L[#L + 1] = function() if rawget(h, name) == wrap then h[name] = own end end
    end
    follow("clear", function() if h.hold_pos == nil then self:lookupCleared() end end)
    follow("onHighlightSearch", function() self:lookupLeave() end)
    self:lookupShow()
    return true
end

-- Underline the words the reader has now.
function Lookup:lookupShow()
    local h = self._lookup.h
    local ok, boxes = pcall(self.book.selectionBoxes, self.book, h.hold_pos and h.selected_text, h.hold_pos and h.hold_pos.page)
    self:showHighlightPreview(ok and boxes or nil)
end

function Lookup:lookupCleared()
    local L = self._lookup
    if L.cleared then return end
    L.cleared = true
    if self.closing then return end
    self:clearHighlightPreview()
    self._paint_all = true   -- (a popup may have closed over the page just now)
    if L.changed then UIManager:nextTick(function() if not self.closing then self:pageChanged() end end) end
end

-- The long press is over: the reader is left as it was found. Still held, or its
-- answer still being looked for (the pen went back to the page), it is called off.
function Lookup:lookupEnd()
    local L = self._lookup
    if not L then return end
    local h = L.h
    if not L.cleared then
        if L.held and h._resetHoldTimer then pcall(h._resetHoldTimer, h, true) end
        if not L.held then self:lookupDismiss() end
        pcall(h.clear, h)
    end
    self._lookup = nil
    for i = #L, 1, -1 do L[i]() end
    if not L.cleared then self:clearHighlightPreview(self.closing) end
end

-- Call off a dictionary search that has shown nothing yet: KOReader waits for it
-- behind an invisible window, which a pen on the page never touches.
function Lookup:lookupDismiss()
    local stack = UIManager._window_stack
    local w = type(stack) == "table" and stack[#stack] and stack[#stack].widget
    if w and w.invisible and w._dismissAndResend and w.dismiss_callback then pcall(w.dismiss_callback) end
    local dict = self.book.ui.dictionary
    if dict and dict.lookup_progress_msg and dict.dismissLookupInfo then pcall(dict.dismissLookupInfo, dict) end
end

-- The reader goes to another page, or shows what it found on this one: out of the way.
function Lookup:lookupLeave()
    if not (self._lookup and not self._lookup.held) then return end
    UIManager:nextTick(function() if not self.closing then self:closeCanvas() end end)
end

-- The reader's page event: did a popup of the long press leave the page?
function Lookup:lookupMoved()
    local L = self._lookup
    if L and L.at and self.book:position() ~= L.at then self:lookupLeave() end
end

-- KOReader made, changed or took away a highlight (its event).
function Lookup:lookupAnnotated(ev)
    local L = self._lookup
    local item = type(ev) == "table" and ev[1]
    if not (L and type(item) == "table") then return end
    L.changed = true
    UIManager:nextTick(function()   -- (the highlight that starts a longer one is marked after the event)
        if self.closing then return end
        local undo = self.canvas.undo_stack
        if not self.book:hasHighlight(item) then
            local top = undo[#undo]
            if top and top.mark and top.mark.item == item then table.remove(undo) end
        elseif ev.nb_highlights_added == 1 and ev.index_modified and not ev.modify_datetime
                and not ev.nb_notes_added and not item.is_tmp then
            self.canvas:pushMark({ item = item })
            self:saveDocument()
        end
        if L.cleared then self:pageChanged() end
    end)
end

------------------------------------------------------------------------------
-- The gestures
------------------------------------------------------------------------------

function Lookup:onIaTouch(arg, ges)
    if self._lookup then self:lookupEnd() end
    return InkAwayView.onIaTouch(self, arg, ges)
end

function Lookup:onIaHoldPan(arg, ges)
    local L = self._lookup
    if not (L and L.held) then return InkAwayView.onIaHoldPan(self, arg, ges) end
    if self:fingerRejected(ges and ges.pos) then self:lookupEnd(); return true end
    -- (a drag into a corner would turn the reader's page under the ink)
    L.h.allow_hold_pan_corner_scroll = false
    self:lookupSend(ges)
    if self._lookup == L then self:lookupShow() end
    return true
end

function Lookup:onIaHoldRel(arg, ges)
    local L = self._lookup
    if not (L and L.held) then return InkAwayView.onIaHoldRel(self, arg, ges) end
    self._finger_nav = nil
    if self:fingerRejected(ges and ges.pos) then self:lookupEnd(); return true end
    -- kept now: what the popup offers can turn the page
    self:flushPending()
    self:saveDocument()
    L.held, L.at = false, self.book:position()
    self:lookupSend(ges)
    return true
end

-- The word at `ges` looked up at once (from the menu of a highlight held).
function Lookup:lookupAt(ges)
    if not self:lookupStart(ges) then return end
    local up = {}
    for k, v in pairs(ges) do up[k] = v end
    up.ges = "hold_release"
    self:onIaHoldRel(nil, up)
end

function Lookup.into(Class)
    for k, f in pairs(Lookup) do
        if k ~= "into" and k ~= "SETTING" then Class[k] = f end
    end
end

return Lookup
