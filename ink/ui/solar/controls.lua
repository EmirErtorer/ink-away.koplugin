--[[
The Solar theme's switch and bars, SolarUI's: a round track whose knob is a bud
when off and an open flower when on, and a round bar filled up to the value.
]]

local Shapes = require("ink/ui/cyber/shapes")
local Skin = require("ink/ui/skin")

local floor, max, min = math.floor, math.max, math.min
local S = Skin.px

local Controls = {}

-- The bar, filled up to `frac` of its way.
function Controls.cells(bb, x, y, w, h, frac)
    local r, c = floor(h / 2), Skin.c("accent")
    local lit = floor(w * max(0, min(1, frac)) + 0.5)
    if lit >= h then Shapes.chamfer(bb, x, y, lit, h, r, "trbl", c)
    elseif lit > 0 then Shapes.dot(bb, x + r, y + r, max(2, floor(r * 0.6)), c) end
    Shapes.chamferFrame(bb, x, y, w, h, r, "trbl", Skin.size("hair"), c)
end

-- A slider: the bar cut straight at the value, with a marker there.
function Controls.slide(bb, x, y, w, h, frac)
    local r, c, mw, gap = floor(h / 2), Skin.c("accent"), S(5), S(2)
    local mx = x + floor(frac * (w - mw))
    if mx > x then
        local lit = min(w, max(mx - x + r, h))
        Shapes.chamfer(bb, x, y, lit, h, r, mx + mw < x + w - r and "tl" or "trbl", c)
    end
    Shapes.fill(bb, mx, y, x + w - mx, h, Skin.c("bg"))
    Shapes.chamferFrame(bb, x, y, w, h, r, "trbl", Skin.size("hair"), c)
    Shapes.fill(bb, mx - gap, y - S(1), mw + 2 * gap, h + 2 * S(1), Skin.c("bg"))
    Shapes.chamfer(bb, mx, y - S(4), mw, h + S(8), floor(mw / 2), "trbl", Skin.c("ink"))
end

-- The switch.
function Controls.switch(bb, x, y, w, h, on)
    local t = Skin.size("stroke")
    local r = floor(h / 2)
    Shapes.chamferBox(bb, x, y, w, h, r, "trbl", t, Skin.c(on and "accent" or "bg"), Skin.c(on and "accent" or "ink"))
    local inset = t + S(3)
    local k = floor(h / 2) - inset
    local cx, cy = on and x + w - inset - k or x + inset + k, y + floor(h / 2)
    Shapes.dot(bb, cx, cy, k, Skin.c(on and "on_accent" or "ink"))
    if on then Shapes.dot(bb, cx, cy, max(2, floor(k / 3)), Skin.c("accent")) end
end

return Controls
