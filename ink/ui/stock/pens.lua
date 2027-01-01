--[[
The pens and the eraser of the tool sheets in the KOReader theme (see
ink/view/pencase.lua and ink/view/menus.lua): said in words, where the other themes
draw a stroke of each. No sample is drawn, so the sheets open at once.
]]

local HorizontalGroup = require("ui/widget/horizontalgroup")
local VerticalGroup = require("ui/widget/verticalgroup")
local _ = require("ink/l10n")
local Part = require("ink/ui/stock/part")
local Penset = require("ink/penset")

local Pens = {}

local PENS_PER_ROW = 2
local KINDS_PER_ROW = 3

-- `list` as rows of `per` parts side by side.
local function inRows(list, per)
    local out = VerticalGroup:new{}
    for i, part in ipairs(list) do
        if (i - 1) % per == 0 then out[#out + 1] = HorizontalGroup:new{} end
        table.insert(out[#out], part)
    end
    return out
end

-- The saved pens: for each a button with its colour, kind and size, the one in hand
-- ticked; then the button that makes another.
function Pens.savedPens(self, _content_w, _gap, o)
    local list = {}
    local pxmm = self:pxPerMM()
    for i, p in ipairs(self:penset().favs) do
        if self:penOffered(p) then
            local take, hold = function() o.take(i) end, function() o.hold(i) end
            list[#list + 1] = Part:new{ kind = "button", grid = true, tile = true, cb = take, hold = hold,
                text = Penset.display(p, _) .. " " .. Penset.mmText(p.width, pxmm),
                on = self:penset().sel == i, tint = p.style ~= "smudge" and (p.color or { 0, 0, 0 }) or nil }
        end
    end
    list[#list + 1] = Part:new{ kind = "button", grid = true, text = "+ " .. _("New pen"), cb = o.add }
    return inRows(list, PENS_PER_ROW)
end

-- The kind of the pen in hand, and nothing to draw again when it changes.
function Pens.penInHand(self, _menu, _content_w, _gap, choose)
    return Part:new{ kind = "button", text = _("Kind of pen") .. ": " .. Penset.display(self:penset().cur, _), cb = choose,
        opens = true }, function() end
end

-- A kind of pen to choose.
function Pens.penKindTile(_self, _pen, label, _w, selected, cb, hold)
    return Part:new{ kind = "button", grid = true, tile = true, text = label, on = selected and true or false, cb = cb, hold = hold }
end

-- The kinds of a group side by side.
function Pens.penKindRows(_self, tiles) return inRows(tiles, KINDS_PER_ROW) end

-- The eraser has its size in words already.
function Pens.eraserStrip() return Part:new{ kind = "nothing" }, function() end end

return Pens
