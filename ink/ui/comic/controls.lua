--[[
The Comic theme's switch and bars: a round switch whose knob bursts when it is
on, and a bar in ink, colour up to the value and screentone after it.
]]

local Round = require("ink/ui/solar/shapes")
local Shapes = require("ink/ui/comic/shapes")
local Base = require("ink/ui/cyber/shapes")
local Skin = require("ink/ui/skin")
local Tone = require("ink/ui/comic/tone")

local floor, max, min = math.floor, math.max, math.min
local S = Skin.px

local Controls = {}

-- The bar, filled up to `frac` of its way.
function Controls.cells(bb, x, y, w, h, frac)
    local t = Skin.size("stroke")
    local lit = floor((w - 2 * t) * max(0, min(1, frac)) + 0.5)
    Base.fill(bb, x, y, w, h, Skin.c("bg"))
    Tone.dots(bb, x + t, y + t, w - 2 * t, h - 2 * t, "ink", max(4, floor((h - 2 * t) / 2)), 0.32)
    Base.fill(bb, x + t, y + t, lit, h - 2 * t, Skin.c("accent"))
    Base.frame(bb, x, y, w, h, t, Skin.c("ink"))
end

-- A slider: the bar with a leaning marker where the value is.
function Controls.slide(bb, x, y, w, h, frac)
    local inset = S(3)
    Controls.cells(bb, x, y + inset, w, h - 2 * inset, frac)
    local mw, mh = S(14), h + S(6)
    Shapes.box(bb, x + floor(max(0, min(1, frac)) * (w - mw)), y - S(3), mw, mh, S(4), Skin.size("stroke"), Skin.c("pop"), Skin.c("ink"))
end

-- The switch.
function Controls.switch(bb, x, y, w, h, on)
    local t, inset = Skin.size("stroke"), S(3)
    local tx, ty, tw, th = x + inset, y + inset, w - 2 * inset, h - 2 * inset
    Round.chamferBox(bb, tx, ty, tw, th, floor(th / 2), "trbl", t, Skin.c(on and "accent" or "bg"), Skin.c("ink"))
    if on then return Tone.burst(bb, x + w - h - S(2), y, h + S(2), h, "pop", "ink", 10, t) end
    local r = floor(h / 2) - inset
    Round.dot(bb, tx + r, y + floor(h / 2), r, Skin.c("ink"))
    Round.dot(bb, tx + r, y + floor(h / 2), r - 2 * t, Skin.c("bg"))
end

return Controls
