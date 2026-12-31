--[[
The Comic theme's lettering, panel and header for the screens that paint
themselves (see ink/ui/cyber/draw.lua, whose arguments these take).
]]

local Base = require("ink/ui/cyber/shapes")
local Shapes = require("ink/ui/comic/shapes")
local Skin = require("ink/ui/skin")
local Text = require("ink/ui/cyber/text")
local Tone = require("ink/ui/comic/tone")

local floor, max, min = math.floor, math.max, math.min
local S = Skin.px

local Draw = {}

-- How much larger than its letters a line of lettering comes out.
function Draw.outline() return max(1, S(1)) end
function Draw.shadow() return S(2) end

-- A line of comic lettering: the letters in colour, a line round them, and a hard
-- shadow. `s` is as shown already, its top left at (x, y).
function Draw.lettering(bb, spec, s, x, y)
    local t, d = Draw.outline(), Draw.shadow()
    local edge, shade = Skin.c("edge"), Skin.c("shade")
    for i = t + d, t + 1, -max(1, t) do
        Text.draw(bb, x + i, y + i, spec, s, shade)
        Text.draw(bb, x + i - 2 * t, y + i, spec, s, shade)
        Text.draw(bb, x + i, y + i - 2 * t, spec, s, shade)
    end
    for dy = -t, t, t do
        for dx = -t, t, t do if dx ~= 0 or dy ~= 0 then Text.draw(bb, x + dx, y + dy, spec, s, edge) end end
    end
    Text.draw(bb, x, y, spec, s, Skin.c("pop"))
end

-- A panel over the page.
function Draw.panel(bb, x, y, w, h)
    local big = min(w, h) >= S(120)
    Shapes.box(bb, x, y, w, h, 0, Skin.size(big and "bold" or "stroke"), Skin.c("bg"), Skin.c("ink"), S(big and 5 or 3))
end

-- What fills a title's row after the name: tone that fades out.
function Draw.tail(bb, x, y, w, h)
    local th = min(S(18), h)
    if w >= S(30) then Tone.fade(bb, x, y + floor((h - th) / 2), min(w, S(260)), th, "tone", "right") end
end

-- A name as lettering in a row w x h; gives back how wide it came out.
function Draw.name(bb, text, x, y, w, h, size)
    size = size or 23
    local spec = Text.spec("display", size, true, 2)
    while size > 14 and Text.width(spec, text) > w - S(6) do
        size = size - 1
        spec = Text.spec("display", size, true, size > 17 and 2 or 1)
    end
    local s = Text.fit(spec, text, max(1, w - S(4)))
    local t = Draw.outline()
    Draw.lettering(bb, spec, s, floor(x + t), floor(y + (h - spec.height) / 2))
    return Text.width(spec, s)
end

-- A window's title in a row w x h: the name, then its tail.
function Draw.title(bb, text, x, y, w, h, size)
    local tw = Draw.name(bb, text, x, y, w, h, size)
    Draw.tail(bb, floor(x + tw + S(14)), y, floor(w - tw - S(14)), h)
end

function Draw.ruleHeight() return Skin.size("bold") end

-- The masthead: a screen's header on its band of colour, tone falling from the
-- top right corner.
function Draw.band(bb, x, y, w, h)
    Base.fill(bb, x, y, w, h, Skin.c("band"))
    local tw = floor(w * 0.6)
    Tone.fade(bb, x + w - tw, y, tw, h, "band_tone", "band", S(9))
end

function Draw.rule(bb, x, y, w)
    local t = Skin.size("bold")
    Base.fill(bb, x, y - t, w, t, Skin.c("ink"))
end

return Draw
