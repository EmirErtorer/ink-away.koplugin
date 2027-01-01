--[[
A full screen with something to look at in its middle, for the KOReader theme (a
flashcard, a card whose parts are being hidden): KOReader's title bar on top, its
rows of buttons at the bottom, and between them what the screen draws itself, in
plain black borders. The screens are made on ink/cards/ui/base.lua, which paints
them in one go and hands them their taps; the title and the buttons get theirs
first, as widgets of KOReader.
]]

local ButtonTable = require("ui/widget/buttontable")
local Size = require("ui/size")
local TextBoxWidget = require("ui/widget/textboxwidget")
local TitleBar = require("ui/widget/titlebar")
local Device = require("device")
local Look = require("ink/cards/look")

local Page = {}

local floor, max = math.floor, math.max
local S = Look.S

-- Draw the title and the buttons round `screen` at (x, y) and give the room between
-- them: its top and its height. o: { title, subtitle, close (function), buttons
-- (rows for a ButtonTable) }.
function Page.frame(screen, bb, x, y, o)
    for i = #screen, 1, -1 do
        screen[i]:free()
        screen[i] = nil
    end
    local bar = TitleBar:new{ width = screen.sw, fullscreen = "true", align = "center", title = o.title,
        subtitle = o.subtitle or "", title_shrink_font_to_fit = true, with_bottom_line = true,
        title_top_padding = Device.screen:scaleBySize(6), button_padding = Device.screen:scaleBySize(5),
        right_icon_size_ratio = 1, close_callback = o.close, show_parent = screen }
    local pad = Size.padding.default
    local buttons = ButtonTable:new{ width = screen.sw - 2 * pad, buttons = o.buttons, zero_sep = true, show_parent = screen }
    screen[1], screen[2] = bar, buttons
    local top, foot = bar:getHeight(), buttons:getSize().h
    bar:paintTo(bb, x, y)
    buttons:paintTo(bb, x + pad, y + screen.sh - foot)
    return y + top, screen.sh - top - foot
end

-- Text in the middle of the screen `screen`, wrapped, from (y); returns where it ends.
-- `face` is a size of KOReader's font.
function Page.say(screen, bb, x, y, text, size, bold)
    local pad = Size.padding.fullscreen
    local t = TextBoxWidget:new{ text = text, face = require("ui/font"):getFace("infofont", size), bold = bold,
        width = screen.sw - 2 * pad, alignment = "center" }
    t:paintTo(bb, x + pad, y)
    local h = t:getSize().h
    t:free()
    return y + h
end

-- The picture `side` of a card in the box (x, y, w, h), centred, its colours kept in
-- night mode. Returns where it is.
local function place(bb, side, x, y, w, h, keeps)
    local sw, sh = side:getWidth(), side:getHeight()
    local sx, sy = x + floor((w - sw) / 2), y + floor((h - sh) / 2)
    bb:blitFrom(side, sx, sy, 0, 0, sw, sh)
    keeps[#keeps + 1] = { sx, sy, sw, sh, 0 }
    return { ox = sx, oy = sy }
end

-- The border round a card and the margin inside it.
local MARGIN = 6

-- How large the sides of a card are at most in w x h: half of the height each, or
-- the whole of it for a card with one side to show (`whole`).
function Page.sideRoom(w, h, whole)
    local m = S(MARGIN)
    if whole then return w - 2 * m, h - 2 * m end
    return w - 2 * m, floor((h - 4 * m - 1) / 2)
end

-- Draw a card in the middle of the box (x, y, w, h): its question side and, under a
-- line, the lower half: `back` a picture, a text, or false for an empty one; nil for a
-- card with one side to show. Returns { all (the card), front (where its picture is),
-- back (the lower half's box) }.
function Page.card(bb, x, y, w, h, front, back, keeps)
    local m = S(MARGIN)
    local fw, fh = front:getWidth(), front:getHeight()
    local ch = back == nil and fh + 2 * m or 2 * fh + 4 * m + 1
    local cw = fw + 2 * m
    local cx, cy = x + floor((w - cw) / 2), y + max(0, floor((h - ch) / 2))
    Look.outline(bb, cx, cy, cw, ch, 0, Size.border.default, Look.BLACK)
    local out = { all = { x = cx, y = cy, w = cw, h = ch }, front = place(bb, front, cx + m, cy + m, fw, fh, keeps) }
    if back == nil then return out end
    local by = cy + fh + 2 * m
    Look.rect(bb, cx + m, by, fw, 1, Look.LINE)
    out.back = { x = cx + m, y = by + 1 + m, w = fw, h = fh }
    if type(back) == "string" then
        Look.text(bb, back, cx + cw / 2, by + 1 + m + fh / 2, 18, Look.BLACK, { align = "center", max_w = fw })
    elseif back then
        place(bb, back, cx + m, by + 1 + m, fw, fh, keeps)
    end
    return out
end

-- A hidden part of a card at (x, y): a grey box; `mark` (a "?" or a number) makes it
-- white with a border and that in it.
function Page.part(bb, x, y, w, h, mark)
    Look.rect(bb, x, y, w, h, mark and Look.WHITE or Look.SOFT)
    Look.outline(bb, x, y, w, h, 0, Size.border.default, Look.BLACK)
    if mark and mark ~= "" and h >= S(12) and w >= S(12) then
        Look.text(bb, mark, x + w / 2, y + h / 2, max(10, math.min(20, floor(h / S(1) * 0.6))), Look.BLACK,
            { align = "center", bold = true })
    end
end

return Page
