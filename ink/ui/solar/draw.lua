--[[
The Solar theme's title, panel and header rule for the screens that paint
themselves (see ink/ui/cyber/draw.lua, whose arguments these take).
]]

local Art = require("ink/ui/solar/art")
local Flowers = require("ink/ui/solar/flowers")
local Shapes = require("ink/ui/cyber/shapes")
local Skin = require("ink/ui/skin")
local Text = require("ink/ui/cyber/text")

local floor, max = math.floor, math.max
local S = Skin.px

local Draw = {}

-- A panel over the page: a leaf in ink with a second fine line inside its edge.
function Draw.panel(bb, x, y, w, h, corners, cut)
    corners, cut = corners or "tb", cut or Skin.size("cut_small")
    Shapes.chamferBox(bb, x, y, w, h, cut, corners, Skin.size("stroke"), Skin.c("bg"), Skin.c("ink"))
    if w >= S(120) and h >= S(120) then
        local g = S(4)
        Shapes.chamferFrame(bb, x + g, y + g, w - 2 * g, h - 2 * g, cut - g, corners, Skin.size("hair"), Skin.c("line"))
    end
end

-- The line that fills a title's row from x on: a hairline that bears a leaf and
-- ends in a curl.
function Draw.tail(bb, x, y, w, h)
    local cw, ch = S(56), S(16)
    if w < cw then return end
    local cy = y + floor((h - ch) / 2)
    Shapes.fill(bb, x, cy + floor(ch / 2) - floor(Skin.size("hair") / 2), w - cw + S(1), Skin.size("hair"), Skin.c("ink"))
    Art.draw(bb, "curl", x + w - cw, cy, cw, ch)
end

-- A window's title in a row w x h: the name, then the line with its curl.
function Draw.title(bb, text, x, y, w, h, size)
    local spec = Text.spec("display", size or 23)
    local s = Text.fit(spec, text, max(1, w))
    local tw = Text.width(spec, s)
    Text.draw(bb, floor(x), floor(y + (h - spec.height) / 2), spec, s, Skin.c("ink"))
    Draw.tail(bb, floor(x + tw + S(12)), y, floor(w - tw - S(12)), h)
end

function Draw.ruleHeight() return S(17) end

-- The vine under a screen's header, whose row ends at y, with the flower of the
-- screen called `title` on it.
function Draw.rule(bb, x, y, w, title)
    local h, m = S(18), S(10)
    Art.draw(bb, "rule", x + m, y - h, w - 2 * m, h, Flowers.forTitle(title))
end

return Draw
