--[[
The pieces of a sheet the Comic theme has its own of (see ink/ui/cyber/sheets.lua
for the rest, and for what each takes): titles in comic lettering after a burst,
main choices whose icon goes off with a bang, and colours in ink boxes.
]]

local Geom = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local OverlapGroup = require("ui/widget/overlapgroup")
local CenterContainer = require("ui/widget/container/centercontainer")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local _ = require("ink/l10n")
local Base = require("ink/ui/cyber/shapes")
local Draw = require("ink/ui/comic/draw")
local Drawn = require("ink/ui/drawn")
local Skin = require("ink/ui/skin")
local Text = require("ink/ui/cyber/text")
local Tone = require("ink/ui/comic/tone")
local Widgets = require("ink/ui/cyber/widgets")

local floor, max, min = math.floor, math.max, math.min
local S = Skin.px
local Line, Icon, button = Widgets.Line, Widgets.Icon, Widgets.button

local Sheets = {}

local function hspan(w) return HorizontalSpan:new{ width = w } end

------------------------------------------------------------------------------
-- Title
------------------------------------------------------------------------------

-- The title's line painted as lettering.
function Sheets.titleLine(line)
    function line:paintTo(bb, x, y)
        self.dimen = Geom:new{ x = x, y = y, w = self._w, h = self:getSize().h }
        Draw.lettering(bb, self.spec, self._line, floor(x), floor(y))
    end
    return line
end

function Sheets.ruler(w, h)
    return Drawn.box(w, h, function(bb, x, y)
        local pad = S(12)
        Draw.tail(bb, x + pad, y, w - 2 * pad, h)
    end)
end

-- A small burst before the name.
function Sheets.titleMark(_title, room, h)
    local s = min(h, S(30))
    if room < s + S(16) then return nil end
    return Drawn.box(s + S(8), h, function(bb, x, y)
        local top = y + floor((h - s) / 2)
        Tone.burst(bb, x + S(2), top + S(2), s, s, "shade", "shade", 11)
        Tone.burst(bb, x, top, s, s, "accent2", "edge", 11)
        Tone.burst(bb, x + floor(s * 0.28), top + floor(s * 0.28), floor(s * 0.46), floor(s * 0.46), "pop", "pop", 7, 0)
    end)
end

------------------------------------------------------------------------------
-- Buttons
------------------------------------------------------------------------------

-- A main choice: its icon on a burst (a quiet one's on a patch of tone), the name
-- over a note.
function Sheets.actionTile(self, icon, title, note, w, cb, hold_cb, glyph, style)
    local small, quiet = style == "compact" or style == "quiet", style == "quiet"
    local h, pad = S(small and 54 or 72), S(small and 8 or 10)
    local d = h - S(small and 6 or 4)
    local dw = floor(d * 1.25)
    local isz, gsz = floor(d * 0.44), S(small and 22 or 28)
    local gw = glyph and Icon:new{ name = glyph, size = gsz, color = "muted" }
    local room = w - dw - 3 * pad - (gw and gsz + pad or 0)
    local texts = VerticalGroup:new{ align = "left",
        Line:new{ text = title, kind = "title", size = small and 16 or 20, max_width = room },
        VerticalSpan:new{ width = S(small and 0 or 1) },
        Line:new{ text = note, kind = "small", size = small and 12 or 13, color = "muted", max_width = room, shrink = true } }
    local mark = Drawn.box(dw, h, function(bb, x, y)
        local top = y + floor((h - d) / 2)
        if quiet then return Tone.dots(bb, x + floor((dw - d) / 2), top + S(3), d, d - S(6), "tone", S(7), 0.6) end
        Tone.burst(bb, x, top, dw, d, "pop", "ink", 13)
    end)
    local row = HorizontalGroup:new{ align = "center", hspan(pad),
        OverlapGroup:new{ dimen = Geom:new{ w = dw, h = h }, allow_mirroring = false, mark,
            CenterContainer:new{ dimen = Geom:new{ w = dw, h = h },
                Icon:new{ name = icon, size = isz, color = not quiet and "on_plate" or nil } } },
        hspan(pad), texts, hspan(max(0, w - (dw + 2 * pad + texts:getSize().w + (gw and gsz + pad or 0)))) }
    if gw then row[#row + 1] = gw; row[#row + 1] = hspan(pad) end
    return button{ variant = "secondary", width = w, height = h, content = row, callback = cb, hold_callback = hold_cb, show_parent = self }
end

------------------------------------------------------------------------------
-- Pages and colours
------------------------------------------------------------------------------

-- "Page 2 of 5" as it is shown.
function Sheets.sector(page, pages)
    return Text.shown(Text.spec("mono", 14), string.format(_("Page %d of %d"), page, pages))
end

-- A colour's edge: an ink line, or for the chosen one a thick line, its shadow and
-- its corner in the accent.
function Sheets.swatchEdge(bb, x, y, w, h, selected)
    if not selected then
        local m = S(3)
        return Base.frame(bb, x + m, y + m, w - 2 * m, h - 2 * m, Skin.size("stroke"), Skin.c("ink"))
    end
    Base.frame(bb, x, y, w, h, S(4), Skin.c("ink"))
    local s = S(18)
    Tone.burst(bb, x + w - s, y + h - s, s, s, "pop", "ink", 8)
end

return Sheets
