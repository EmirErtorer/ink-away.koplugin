--[[
What the themes' screens that paint themselves share: text and icons in
the middle of a box, a panel, a labelled button, and the title row of a window.
]]

local Icons = require("ink/ui/cyber/icons")
local Shapes = require("ink/ui/cyber/shapes")
local Skin = require("ink/ui/skin")
local Text = require("ink/ui/cyber/text")
local Widgets = require("ink/ui/cyber/widgets")

local floor, max = math.floor, math.max
local S = Skin.px

local Draw = {}

-- Text in the middle of a box, cut to fit; gives back how wide it came out.
function Draw.centred(bb, spec, text, x, y, w, h, role)
    local s = Text.fit(spec, text, max(1, w))
    local tw = Text.width(spec, s)
    Text.draw(bb, floor(x + (w - tw) / 2), floor(y + (h - spec.height) / 2), spec, s, Skin.c(role))
    return tw
end

-- Text from the left edge of a box, cut to fit; gives back how wide it came out.
function Draw.left(bb, spec, text, x, y, w, h, role)
    local s = Text.fit(spec, text, max(1, w))
    Text.draw(bb, floor(x), floor(y + (h - spec.height) / 2), spec, s, Skin.c(role))
    return Text.width(spec, s)
end

-- An icon in the middle of a box.
function Draw.icon(bb, name, x, y, w, h, size, role, accent)
    Icons.draw(bb, name, x + floor((w - size) / 2), y + floor((h - size) / 2), size, role, accent)
end

-- A panel over the page: the ground colour with an ink edge, two corners cut.
function Draw.panel(bb, x, y, w, h, corners, cut)
    Shapes.chamferBox(bb, x, y, w, h, cut or Skin.size("cut_small"), corners or "tb", Skin.size("stroke"), Skin.c("bg"), Skin.c("ink"))
end

local LABEL = { "title", 14, true, 1 }

-- How wide a button with this icon and label has to be.
function Draw.buttonWidth(text, icon)
    local w = text and Text.width(Text.spec(unpack(LABEL)), Text.shown(Text.spec(unpack(LABEL)), text)) or 0
    if icon then w = w + S(20) + (text and S(7) or 0) end
    return w + S(text and 24 or 20)
end

-- A button of a variant (ink/ui/cyber/widgets.lua) with an icon, a label or both.
function Draw.button(bb, x, y, w, h, text, icon, variant)
    Widgets.paintShape(bb, x, y, w, h, variant or "soft", nil, not Skin.style() and variant ~= "icon" and variant ~= "icon_on" and S(8) or nil)
    local role = Widgets.textRole(variant or "soft")
    local accent = role == "ink" and "accent" or nil
    local isz = S(20)
    if not text then return Draw.icon(bb, icon, x, y, w, h, isz, role, accent) end
    local spec = Text.spec(unpack(LABEL))
    local room = w - S(12) - (icon and isz + S(7) or 0)
    if Text.width(spec, Text.shown(spec, text)) > room then spec = Text.spec("title", 11, true, 0) end
    local s = Text.fit(spec, text, max(1, room))
    local tw = Text.width(spec, s)
    local x0 = floor(x + (w - tw - (icon and isz + S(7) or 0)) / 2)
    if icon then
        Icons.draw(bb, icon, x0, y + floor((h - isz) / 2), isz, role, accent)
        x0 = x0 + isz + S(7)
    end
    Text.draw(bb, x0, y + floor((h - spec.height) / 2), spec, s, Skin.c(role))
end

-- What a screen's header stands on, before anything of it is painted: the ground
-- as it is, a band of colour in Comic.
function Draw.band() end

-- How much of a header's height the line under it takes.
function Draw.ruleHeight() return Skin.size("stroke") end

-- The line under a screen's header, whose row ends at y; `_title` picks the flower
-- Solar puts on it.
function Draw.rule(bb, x, y, w, _title)
    local t = Skin.size("stroke")
    Shapes.fill(bb, x, y - t, w, t, Skin.c("ink"))
end

-- A window's title in a row w x h: the name in display capitals, ruler ticks up
-- to its end.
function Draw.title(bb, text, x, y, w, h, size)
    local spec = Text.spec("display", size or 23, true, 2)
    local tw = Draw.left(bb, spec, text, x, y, w, h, "ink")
    local x0, th = x + tw + S(12), S(8)
    if x + w - x0 > S(20) then
        Shapes.ticks(bb, x0, y + floor((h - th) / 2), x + w - x0, th, S(12), Skin.size("hair"), Skin.c("muted"))
    end
end

Skin.restyle(Draw, "ink/ui/solar/draw", { "title", "panel", "rule", "ruleHeight" })
Skin.restyle(Draw, "ink/ui/comic/draw", { "title", "panel", "band", "rule", "ruleHeight" })

return Draw
