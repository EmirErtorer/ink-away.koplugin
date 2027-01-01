--[[
Reviewing (ink/cards/ui/review.lua) in the KOReader theme: the card in a plain border
between KOReader's title bar and its buttons. The question first, then Show answer
(or a tap on the card), then the four answers with when the card would come
back under each. The buttons take the same room on both sides, so the card stays
where it is when it is turned over.
]]

local Size = require("ui/size")
local _ = require("ink/l10n")
local Look = require("ink/cards/look")
local Page = require("ink/ui/stock/page")
local Review = require("ink/cards/ui/review")

local S = Look.S
local floor = math.floor

local Stock = Review:extend{ flash_open = false }

-- The first row of buttons: take the last answer back, and where the card came from.
function Stock:sideRow()
    local it = self.item
    local row = { { text = _("Undo"), enabled = #self.undos > 0, callback = function() self:undo() end } }
    local source = self.host:cardsSourceLabel(it.src)
    if source then
        row[2] = { text = "\u{2197} " .. source, callback = function() self.host:cardsGoSource(it.src, it.doc.path, self) end }
    end
    return row
end

-- The buttons on the question side.
function Stock:frontRows()
    local write = { { text = self.wpad and _("Stop writing") or _("Write first"), callback = function() self:togglePad() end } }
    if self.wpad then write[2] = { text = _("Clear"), callback = function() self:clearPad() end } end
    return { self:sideRow(), write, { { text = _("Show answer"), callback = function() self:show() end } } }
end

-- The buttons on the answer side: the four answers, and under each when the card
-- would come back.
function Stock:backRows()
    local answers, times = {}, {}
    local back = self:comesBack()
    for g, name in ipairs(Review.grades()) do
        local function answer() self:grade(g) end
        answers[g] = { text = name, callback = answer }
        times[g] = { text = back[g], font_bold = false, callback = answer }
    end
    return { self:sideRow(), answers, times }
end

function Stock:draw(bb, x, y, keeps)
    local left = self.session:left()
    local done = self.state == "done"
    local rows
    if done then rows = { { { text = _("Done"), callback = function() self:close() end } } }
    elseif self.state == "front" then rows = self:frontRows()
    else rows = self:backRows() end
    local top, h = Page.frame(self, bb, x, y, { title = self.title or _("Review"),
        subtitle = not done and (self:tagOf() .. " \u{00B7} " .. self:howFar(left)) or nil,
        close = function() self:close() end, buttons = rows })
    if done then return self:drawDone(bb, x, top + floor(h * 0.2)) end
    self:drawItem(bb, x + S(10), top + S(10), self.sw - S(20), h - S(20), keeps)
end

-- The card asked, in the box (x, y, w, h).
function Stock:drawItem(bb, x, y, w, h, keeps)
    local it = self.item
    local asking = self.state == "front"
    -- (a card with hidden parts is one picture; with the pad, the pad is under it)
    local cover = it.group ~= nil
    local pad = self.pad_used or (asking and self.wpad ~= nil)
    local whole = cover and not pad
    local front, back, scale = self.host:cardsFaces(it.doc, it.page, Page.sideRoom(w, h, whole))
    if not front then return end
    if it.rev then front, back = back, front end
    local lower
    if whole then lower = nil
    elseif pad then lower = false
    elseif asking then lower = _("Tap to see the answer")
    else lower = back end
    local out = Page.card(bb, x, y, w, h, front, lower, keeps)
    if cover then self:drawMasks(bb, out.front, scale, keeps) end
    if asking and pad then self:drawPad(bb, out.back)
    elseif asking then self:hit(out.all, function() self:show() end)
    elseif pad then self:drawCompare(bb, out.back, not cover and back or nil, keeps) end
end

-- A hidden part: a box with a "?" for the one asked, grey for the others; the answer
-- is the part itself in a frame.
function Stock:paintMask(bb, x, y, w, h, how)
    if how == "answer" then
        local t = Size.border.thick
        return Look.outline(bb, x - t, y - t, w + 2 * t, h + 2 * t, 0, t, Look.BLACK)
    end
    Page.part(bb, x, y, w, h, how == "asked" and "?" or nil)
end

-- The pad to write the answer on first: lines, and Clear is among the buttons.
function Stock:drawPad(bb, box)
    self:padFor(box)
    self:drawPadInk(bb, box)
end

-- Nothing left: how it went.
function Stock:drawDone(bb, x, y)
    local done = self.session.done
    y = Page.say(self, bb, x, y, done > 0 and _("All done for now") or _("Nothing to review"), 26, true) + S(20)
    if done > 0 then
        for _i, r in ipairs(self:results()) do y = Page.say(self, bb, x, y, r[1] .. " " .. r[2], 22) end
        local streak = self:streakText()
        if streak then y = Page.say(self, bb, x, y + S(10), streak, 22) end
    end
    local later = self:laterText()
    if later then Page.say(self, bb, x, y + S(20), later, 20) end
end

return Stock
