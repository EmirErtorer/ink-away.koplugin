--[[
The pieces of a sheet the Solar theme has its own of (see ink/ui/cyber/sheets.lua
for the rest, and for what each takes): a plant by the title and a curling line
after it, main choices whose icon sits in a flower, tabs on a vine, choices in a
round row, round colours, and "Page 1 of 4" over a dot for each page.
]]

local Geom = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local OverlapGroup = require("ui/widget/overlapgroup")
local CenterContainer = require("ui/widget/container/centercontainer")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local _ = require("ink/l10n")
local Art = require("ink/ui/solar/art")
local Draw = require("ink/ui/solar/draw")
local Flowers = require("ink/ui/solar/flowers")
local Heads = require("ink/ui/solar/heads")
local Shapes = require("ink/ui/cyber/shapes")
local Skin = require("ink/ui/skin")
local Text = require("ink/ui/cyber/text")
local Widgets = require("ink/ui/cyber/widgets")

local floor, max, min = math.floor, math.max, math.min
local S = Skin.px
local Line, Icon, button = Widgets.Line, Widgets.Icon, Widgets.button

local Sheets = {}

local function hspan(w) return HorizontalSpan:new{ width = w } end
local function drawn(w, h, fn) return require("ink/ui/cyber/sheets").drawn(w, h, fn) end

------------------------------------------------------------------------------
-- Title
------------------------------------------------------------------------------

function Sheets.ruler(w, h)
    return drawn(w, h, function(bb, x, y)
        local pad = S(10)
        Draw.tail(bb, x + pad, y, w - 2 * pad, h)
    end)
end

function Sheets.titleMark(title, room, h)
    local s = min(h, S(34))
    if room < s + S(16) then return nil end
    local name = Flowers.forTitle(title)
    return drawn(s + S(6), h, function(bb, x, y) Art.draw(bb, "plant", x, y + floor((h - s) / 2), s, s, name) end)
end

------------------------------------------------------------------------------
-- Buttons and rows
------------------------------------------------------------------------------

-- A main choice: its icon in the heart of a flower, the name over a note. A
-- quiet or compact one has the icon alone on a pale bud.
function Sheets.actionTile(self, icon, title, note, w, cb, hold_cb, glyph, style)
    local small, quiet = style == "compact" or style == "quiet", style == "quiet"
    local h, pad = S(small and 54 or 70), S(small and 10 or 12)
    local d = h - S(small and 10 or 8)                          -- the flower
    local isz = floor(d * (quiet and 0.5 or Heads.HEART * 0.66))
    local gsz = S(small and 22 or 28)
    local gw = glyph and Icon:new{ name = glyph, size = gsz, color = "muted", accent = "accent" }
    local room = w - d - 3 * pad - (gw and gsz + pad or 0)
    local texts = VerticalGroup:new{ align = "left",
        Line:new{ text = title, kind = "title", size = small and 16 or 19, max_width = room },
        VerticalSpan:new{ width = S(small and 0 or 2) },
        Line:new{ text = note, kind = "small", size = small and 12 or 13, color = "muted", max_width = room, shrink = true } }
    local kind = Flowers.forIcon(icon)
    local mark = drawn(d, h, function(bb, x, y)
        if quiet then return Shapes.dot(bb, x + floor(d / 2), y + floor(h / 2), floor(d * 0.42), Skin.c("soft")) end
        Art.draw(bb, "head", x, y + floor((h - d) / 2), d, d, kind)
    end)
    local row = HorizontalGroup:new{ align = "center", hspan(pad),
        OverlapGroup:new{ dimen = Geom:new{ w = d, h = h }, allow_mirroring = false, mark,
            CenterContainer:new{ dimen = Geom:new{ w = d, h = h }, Icon:new{ name = icon, size = isz } } },
        hspan(pad), texts, hspan(max(0, w - (d + 2 * pad + texts:getSize().w + (gw and gsz + pad or 0)))) }
    if gw then row[#row + 1] = gw; row[#row + 1] = hspan(pad) end
    return button{ variant = "secondary", cut = Skin.size(small and "cut_small" or "cut"), width = w, height = h, content = row,
        callback = cb, hold_callback = hold_cb, show_parent = self }
end

function Sheets.rowMark() end

-- The round frame of a row of choices.
function Sheets.rowFrame(row, h)
    return Widgets.Frame:new{ bordersize = Skin.size("stroke"), padding = 0, margin = 0, line = "line", cut = floor(h / 2),
        corners = "trbl", row }
end

-- The sheet's tabs on their vine: the open one a soft leaf with a mark under its
-- name.
function Sheets.tabBar(self, tabs, current, width, onpick)
    local n, h, isz = #tabs, S(44), S(19)
    local cw = floor(width / n)
    local row = HorizontalGroup:new{ align = "center" }
    for i, t in ipairs(tabs) do
        local on = t[1] == current
        local w = i == n and width - cw * (n - 1) or cw
        local text = Line:new{ text = t[2], kind = "label", size = 15, max_width = w - S(12) - (t[3] and isz + S(6) or 0) }
        local label = t[3] and HorizontalGroup:new{ align = "center", Icon:new{ name = t[3], size = isz }, hspan(S(6)), text } or text
        row[#row + 1] = button{ variant = on and "tab_on" or "plain", width = w, height = h, content = label, show_parent = self,
            callback = function() if not on then onpick(t[1]) end end }
    end
    local vine = S(12)
    return VerticalGroup:new{ align = "left", row,
        drawn(width, vine, function(bb, x, y) Art.draw(bb, "runner", x, y, width, vine) end) }
end

------------------------------------------------------------------------------
-- Pages
------------------------------------------------------------------------------

local MAX_DOTS = 12

-- "Page 2 of 5" as it is shown.
function Sheets.sector(page, pages)
    return Text.shown(Text.spec("mono", 14), string.format(_("Page %d of %d"), page, pages))
end

-- How tall the words and the dots under them are.
function Sheets.pageHeight() return Text.spec("mono", 14).height + S(9) end

-- The words in the middle of a row w wide, and a dot for each page under them,
-- the open one filled.
function Sheets.paintPages(bb, x, y, w, page, pages)
    local spec = Text.spec("mono", 14)
    local s = Text.fit(spec, Sheets.sector(page, pages), w)
    Text.draw(bb, x + floor((w - Text.width(spec, s)) / 2), y, spec, s, Skin.c("ink"))
    if pages < 2 or pages > MAX_DOTS then return end
    local r, gap = max(2, S(3)), S(6)
    local cx = x + floor((w - pages * 2 * r - (pages - 1) * gap) / 2) + r
    local cy = y + spec.height + S(6)
    for i = 1, pages do
        if i == page then Shapes.dot(bb, cx, cy, r, Skin.c("accent"))
        else Shapes.ring(bb, cx, cy, r, Skin.size("hair"), Skin.c("muted")) end
        cx = cx + 2 * r + gap
    end
end

function Sheets.pageMark(page, pages, w)
    return drawn(w, Sheets.pageHeight(), function(bb, x, y) Sheets.paintPages(bb, x, y, w, page, pages) end)
end

------------------------------------------------------------------------------
-- Colours
------------------------------------------------------------------------------

-- How round a colour's box is.
local function radius(w, h) return floor(min(w, h) * 0.36) end

function Sheets.colourBox(bb, x, y, w, h, c) Shapes.chamfer(bb, x, y, w, h, radius(w, h), "trbl", c) end

-- A colour's edge: a hairline, or a thick ring with a bud at its foot for the
-- chosen one.
function Sheets.swatchEdge(bb, x, y, w, h, selected)
    if not selected then
        local m = S(3)
        return Shapes.chamferFrame(bb, x + m, y + m, w - 2 * m, h - 2 * m, radius(w - 2 * m, h - 2 * m), "trbl", Skin.size("hair"),
            Skin.c("ink"))
    end
    Shapes.chamferFrame(bb, x, y, w, h, radius(w, h), "trbl", S(3), Skin.c("ink"))
    local r = S(6)
    Shapes.dot(bb, x + w - r, y + h - r, r, Skin.c("bg"))
    Shapes.dot(bb, x + w - r, y + h - r, r - S(2), Skin.c("accent"))
end

return Sheets
