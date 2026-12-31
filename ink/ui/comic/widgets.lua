--[[
How the Comic theme draws a button's shape and a frame (see
ink/ui/cyber/widgets.lua for the widgets): caption boxes that lean, panels in a
thick line, and hard shadows down to the right.
]]

local Shapes = require("ink/ui/comic/shapes")
local Skin = require("ink/ui/skin")
local Style = require("ink/ui/comic/style")
local Tone = require("ink/ui/comic/tone")

local floor, min = math.floor, math.min
local S = Skin.px

local Widgets = {}

-- How deep the shadow of a box w x h is.
local function shadeOf(w, h) return min(w, h) >= S(24) and S(3) or 0 end

-- How far the sides of a button h tall lean; a large tile stands straight.
local function leanOf(w, h) return w >= S(40) and h <= S(64) and min(S(7), floor(h * 0.18)) or 0 end

-- Paint a button's shape: its box and its variant. (The corners and the cut are
-- for the other themes.)
function Widgets.paintShape(bb, x, y, w, h, variant)
    local look = Style.VARIANTS[variant] or Style.VARIANTS.soft
    x, y, w, h = floor(x), floor(y), floor(w), floor(h)
    if w <= 0 or h <= 0 then return end
    if look.dots then Tone.dots(bb, x, y, w, h, "line", S(7), 0.4) end
    Shapes.box(bb, x, y, w, h, look.lean and leanOf(w, h) or 0, Skin.size(look.thin and "hair" or "stroke"),
        look.fill and Skin.c(look.fill), look.line and Skin.c(look.line), look.shade and shadeOf(w, h) or 0)
end

-- A frame: a panel over the page with tone in its corner and its shadow, a
-- notice on its caption, or a plain box.
function Widgets.paintFrame(frame, bb, x, y, w, h, _cut, _corners, fill, line)
    local t = math.max(1, frame.bordersize or 0)
    local pad = frame.padding or 0
    if fill and line and pad >= S(8) and w >= S(150) and h >= S(60) then
        local thick, d = Skin.size("bold"), S(5)
        Shapes.box(bb, x, y, w, h, 0, thick, fill, line, d)
        if pad >= S(12) then
            local s = min(S(72), floor(h * 0.4))
            Tone.fade(bb, x + w - d - thick - s, y + h - d - thick - s, s, s, "tone", "corner")
        end
        return
    end
    if frame.fill == "plate" then
        return Shapes.box(bb, x, y, w, h, min(S(8), floor(h * 0.18)), Skin.size("stroke"), fill, Skin.c("ink"), S(4))
    end
    Shapes.box(bb, x, y, w, h, 0, t, fill, line)
end

return Widgets
