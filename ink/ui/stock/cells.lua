--[[
What stands for one item in the KOReader theme's lists and grids
(ink/ui/stock/grid.lua) where KOReader's plain list line is not enough, made of
KOReader's own widgets as its Cover Browser makes them: a line with a small
picture, the name and a note under it, and a card, which is a picture with its
name under it.
]]

local BD = require("ui/bidi")
local Blitbuffer = require("ffi/blitbuffer")
local CenterContainer = require("ui/widget/container/centercontainer")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local ImageWidget = require("ui/widget/imagewidget")
local InputContainer = require("ui/widget/container/inputcontainer")
local LeftContainer = require("ui/widget/container/leftcontainer")
local OverlapGroup = require("ui/widget/overlapgroup")
local RightContainer = require("ui/widget/container/rightcontainer")
local Size = require("ui/size")
local TextWidget = require("ui/widget/textwidget")
local UnderlineContainer = require("ui/widget/container/underlinecontainer")
local VerticalGroup = require("ui/widget/verticalgroup")

local Cells = {}

-- One item of `menu`, `dimen` large: a tap picks it, a hold asks for its menu.
local Cell = InputContainer:extend{ entry = nil, menu = nil, dimen = nil, content = nil, line_color = nil }

function Cell:init()
    self.ges_events = {
        TapSelect = { GestureRange:new{ ges = "tap", range = self.dimen } },
        HoldSelect = { GestureRange:new{ ges = "hold", range = self.dimen } },
    }
    self.underline = UnderlineContainer:new{ linesize = Size.line.thin, padding = 0,
        color = self.line_color or Blitbuffer.COLOR_WHITE,
        dimen = Geom:new{ w = self.dimen.w, h = self.dimen.h }, self.content }
    self[1] = self.underline
end

function Cell:onTapSelect() self.menu:onMenuSelect(self.entry); return true end
function Cell:onHoldSelect() self.menu:onMenuHold(self.entry); return true end

-- (the item the arrow keys are on is underlined)
function Cell:onFocus() self.underline.color = Blitbuffer.COLOR_BLACK; return true end
function Cell:onUnfocus()
    self.underline.color = self.line_color or Blitbuffer.COLOR_WHITE
    return true
end

-- `picture` in a thin border, a thicker one for the item in use. { bb, keep }: keep
-- says the picture belongs to somebody else. Without one, an empty page of w x h.
local function framed(picture, selected, w, h)
    local border = selected and Size.border.thick or Size.border.thin
    local inside
    if picture then
        inside = ImageWidget:new{ image = picture.bb, image_disposable = not picture.keep }
    else
        inside = CenterContainer:new{ dimen = Geom:new{ w = w, h = h }, HorizontalSpan:new{ width = 0 } }
    end
    return FrameContainer:new{ bordersize = border, padding = 0, margin = 0, inside }
end

-- The room for a picture in a line `h` high.
function Cells.lineRoom(h) return h - 2 * Size.border.thick - Size.line.thin - 2 * Size.padding.tiny end

-- A line of `menu`. `o`: entry, text, bold, note (under it, or a list of them), right (at the end of the
-- line), picture (see `framed`), pictures (leave the room of one), selected, dimen.
function Cells.line(menu, o)
    local w, h = o.dimen.w, o.dimen.h - Size.line.thin
    local pad = Size.padding.fullscreen
    local left = 0
    local all = OverlapGroup:new{ dimen = Geom:new{ w = w, h = h } }
    if o.pictures then
        left = h
        local room = Cells.lineRoom(o.dimen.h)
        all[1] = CenterContainer:new{ dimen = Geom:new{ w = h, h = h },
            o.bare and ImageWidget:new{ image = o.picture.bb, image_disposable = not o.picture.keep }
            or framed(o.picture, o.selected, math.floor(room * 0.7), room) }
        pad = Size.padding.default
    end
    local right_w = 0
    if o.right and o.right ~= "" then
        local right = TextWidget:new{ text = o.right, face = Font:getFace("infont", 14) }
        right_w = right:getSize().w + Size.padding.fullscreen + Size.span.horizontal_default
        all[#all + 1] = RightContainer:new{ dimen = Geom:new{ w = w, h = h },
            HorizontalGroup:new{ right, HorizontalSpan:new{ width = Size.padding.fullscreen } } }
    end
    local room = w - left - pad - (right_w > 0 and right_w or Size.padding.fullscreen)
    local words = VerticalGroup:new{ align = "left",
        TextWidget:new{ text = o.text, face = Font:getFace("cfont", 20), bold = o.bold, max_width = room } }
    for _i, note in ipairs(type(o.note) == "table" and o.note or { o.note }) do
        words[#words + 1] = TextWidget:new{ text = note, face = Font:getFace("cfont", 15), max_width = room }
    end
    all[#all + 1] = LeftContainer:new{ dimen = Geom:new{ w = w, h = h },
        HorizontalGroup:new{ HorizontalSpan:new{ width = left + pad }, words } }
    return Cell:new{ entry = o.entry, menu = menu, dimen = o.dimen, content = all, line_color = Blitbuffer.COLOR_DARK_GRAY }
end

-- The height of a card's name.
function Cells.nameHeight()
    local t = TextWidget:new{ text = "Ay", face = Font:getFace("cfont", 16) }
    local h = t:getSize().h
    t:free()
    return h + Size.padding.small
end

-- The room for a picture in a card of w x h with a name `name_h` high.
function Cells.cardRoom(w, h, name_h)
    return w - 2 * Size.padding.default - 2 * Size.border.thick,
        h - name_h - Size.padding.default - 2 * Size.border.thick - Size.line.thin
end

-- A card of `menu`. `o`: entry, text, picture, selected, dimen, name_h, bare (a drawn
-- picture that needs no border).
function Cells.card(menu, o)
    local w, h = o.dimen.w, o.dimen.h - Size.line.thin
    local pw, ph = Cells.cardRoom(o.dimen.w, o.dimen.h, o.name_h)
    local pic = (o.bare and o.picture and not o.selected) and
        ImageWidget:new{ image = o.picture.bb, image_disposable = not o.picture.keep }
        or framed(o.picture, o.selected, math.floor(math.min(pw, ph * 0.75)), ph)
    local content = VerticalGroup:new{ align = "center",
        CenterContainer:new{ dimen = Geom:new{ w = w, h = h - o.name_h }, pic },
        CenterContainer:new{ dimen = Geom:new{ w = w, h = o.name_h },
            TextWidget:new{ text = BD.auto(o.text), face = Font:getFace("cfont", 16), bold = o.selected,
                max_width = w - 2 * Size.padding.default } } }
    return Cell:new{ entry = o.entry, menu = menu, dimen = o.dimen, content = content }
end

return Cells
