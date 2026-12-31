--[[
Hiding parts of a card (ink/cards/ui/cover.lua) in the KOReader theme: the question
side in a plain border between KOReader's title bar and its buttons. What a drag, a tap
and a long press do is the same; Undo and the two ways of asking are buttons.
]]

local _ = require("ink/l10n")
local Cover = require("ink/cards/ui/cover")
local Look = require("ink/cards/look")
local Page = require("ink/ui/stock/page")

local S = Look.S
local floor = math.floor

local Stock = Cover:extend{}

function Stock:buttonRows()
    local function mode(key, name)
        return { text = name, no_refresh_checkmark = true, checked_func = function() return self.mode == key end,
            callback = function()
                self.mode = key
                self:refresh()
            end }
    end
    return {
        { mode("one", _("One at a time")), mode("all", _("Hide all, ask one")) },
        { { text = _("Undo"), enabled = #self.history > 0, callback = function() self:undo() end },
            { text = _("Join into 1 question"), enabled = self:groupCount() > 1, callback = function() self:joinAll() end } },
        { { text = _("Cancel"), callback = function() self:cancel() end },
            { text = self:saveLabel(), callback = function() self:save() end } },
    }
end

function Stock:draw(bb, x, y, keeps)
    local top, h = Page.frame(self, bb, x, y, { title = _("Hide parts"), close = function() self:cancel() end,
        buttons = self:buttonRows() })
    local help = _("Drag over what to hide. Tap a part to take it away.") .. "\n"
        .. _("Hold to group. Parts with the same number are one question.") .. "\n"
        .. _("Memory goes with the group: a moved part takes the new group's.") .. "\n" .. self:modeNote()
    local from = Page.say(self, bb, x, top + S(6), help, 16) + S(8)
    h = top + h - S(8) - from
    local w = self.sw - S(20)
    local front, _b, scale = self.host:cardsFaces(self.doc, self.page, Page.sideRoom(w, h, true))
    if not front then
        Page.say(self, bb, x, from + floor(h / 3), _("Could not draw this card."), 20)
        return
    end
    local out = Page.card(bb, x + S(10), from, w, h, front, nil, keeps)
    self.face = { ox = out.front.ox, oy = out.front.oy, s = scale, w = front:getWidth(), h = front:getHeight() }
    self:drawParts(bb, keeps)
end

-- A part: a box with its group's number, if any.
function Stock:paintPart(bb, s, number)
    Page.part(bb, s.x, s.y, s.w, s.h, number and tostring(number) or "")
end

return Stock
