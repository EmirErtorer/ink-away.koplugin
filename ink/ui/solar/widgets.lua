--[[
How the Solar theme draws a button's shape and dresses a frame (see
ink/ui/cyber/widgets.lua for the widgets): leaves for the large buttons, buds for
the small ones, and a panel with a second fine line inside its edge.
]]

local Art = require("ink/ui/solar/art")
local Shapes = require("ink/ui/cyber/shapes")
local Skin = require("ink/ui/skin")
local Style = require("ink/ui/solar/style")

local floor, min = math.floor, math.min
local S = Skin.px

local Widgets = {}

-- A bud taller than this would be a barrel, so it is a leaf instead.
local BUD = 56

-- Paint a button's shape: its box, its variant, and corners and a radius of its
-- own if it has them.
function Widgets.paintShape(bb, x, y, w, h, variant, corners, cut)
    local look = Style.VARIANTS[variant] or Style.VARIANTS.soft
    x, y, w, h = floor(x), floor(y), floor(w), floor(h)
    local fill, line = look.fill and Skin.c(look.fill), look.line and Skin.c(look.line)
    local round = look.cut == "round"
    local spec, r = corners or "tb", 0
    if round and h <= S(BUD) then spec, r = "trbl", floor(min(w, h) / 2)
    elseif look.cut then r = cut or min(Skin.size(round and "cut" or look.cut), floor(h * 0.42)) end
    Shapes.chamferBox(bb, x, y, w, h, r, spec, Skin.size("stroke"), fill, line)
    -- (in black and white a quiet fill is the page itself, so its edge shows it)
    if look.fill == "soft" and Skin.mono() then
        Shapes.chamferFrame(bb, x, y, w, h, r, spec, Skin.size("hair"), Skin.c("ink"))
    end
    local gap = S(3)
    if look.inner and h >= 11 * gap and w >= 20 * gap then
        Shapes.chamferFrame(bb, x + gap, y + gap, w - 2 * gap, h - 2 * gap, r - gap, spec, Skin.size("hair"), Skin.c(look.text))
    end
    if look.mark then
        local mw = floor(w * 0.36)
        Shapes.strip(bb, x + floor((w - mw) / 2), y + h - 2 * gap, mw, gap, Skin.c("accent"))
    end
end

-- A frame: its shape, and besides it a panel its second line and a tendril in
-- two of its corners, and in black and white a quiet box its edge.
function Widgets.paintFrame(frame, bb, x, y, w, h, cut, corners, fill, line)
    Shapes.chamferBox(bb, x, y, w, h, cut, corners, math.max(1, frame.bordersize), fill, line)
    if line and fill and h >= S(150) and w >= S(200) and cut > 0 then
        local g = S(4)
        Shapes.chamferFrame(bb, x + g, y + g, w - 2 * g, h - 2 * g, cut - g, corners, Skin.size("hair"), Skin.c("line"))
        if frame.padding and frame.padding >= S(12) then
            local s = S(24)
            Art.draw(bb, "corner", x + w - g - s, y + g, s, s, 1)
            Art.draw(bb, "corner", x + g, y + h - g - s, s, s, 3)
        end
    elseif not line and Skin.mono() and frame.background and fill then
        Shapes.chamferFrame(bb, x, y, w, h, cut, corners, Skin.size("hair"), Skin.c("ink"))
    end
end

return Widgets
