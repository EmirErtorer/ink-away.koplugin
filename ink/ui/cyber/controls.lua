--[[
The Cyber theme's switch, slider and progress bar: CyberUI's framed ON / OFF
switch, and its row of cells with a marker where the value is. They stand in for
the parts of ink/ui/controls.lua that draw; what a tap or a drag does is the same.
Solar's switch and bars are in ink/ui/solar/controls.lua, Comic's in
ink/ui/comic/controls.lua.
]]

local Geom = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local _ = require("ink/l10n")
local Sheets = require("ink/ui/cyber/sheets")
local Shapes = require("ink/ui/cyber/shapes")
local Skin = require("ink/ui/skin")
local Text = require("ink/ui/cyber/text")
local Widgets = require("ink/ui/cyber/widgets")

local floor, max, min = math.floor, math.max, math.min
local S = Skin.px

local Controls = { Toggle = {}, Slider = {} }

-- Cells from (x, y) across w, h tall, filled in the accent up to `frac` of the way.
function Controls.cells(bb, x, y, w, h, frac)
    local gap = Skin.size("gap")
    local n = max(8, min(24, floor(w / S(11))))
    local lit = floor(frac * n + 0.5)
    if frac > 0 and lit == 0 then lit = 1 end
    local on, off = Skin.c("accent"), Skin.c("soft")
    for i = 0, n - 1 do
        local x0, x1 = floor(i * (w + gap) / n), floor((i + 1) * (w + gap) / n) - gap
        Shapes.fill(bb, x + x0, y, x1 - x0, h, i < lit and on or off)
    end
end

-- A slider: the cells, and a marker where the value is that stands out above
-- and below them.
function Controls.slide(bb, x, y, w, h, frac)
    Controls.cells(bb, x, y, w, h, frac)
    local mw = S(5)
    Shapes.fill(bb, x + floor(frac * (w - mw)), y - S(4), mw, h + S(8), Skin.c("ink"))
end

-- The switch: a framed track with a filled half, ON on the right in the accent,
-- OFF on the left in ink.
function Controls.Toggle._switch(row)
    local w, h = row.sw_w, row.sw_h
    return Sheets.drawn(w, h, function(bb, x, y) Controls.switch(bb, x, y, w, h, row.is_on) end)
end

function Controls.switch(bb, x, y, w, h, on)
    local t = Skin.size("stroke")
    local inset = t + S(2)
    Shapes.frame(bb, x, y, w, h, t, Skin.c("ink"))
    local kw, kh = floor(w / 2) - inset, h - 2 * inset
    local kx = on and x + w - inset - kw or x + inset
    Shapes.fill(bb, kx, y + inset, kw, kh, Skin.c(on and "accent" or "ink"))
    local spec = Text.spec("mono", 11, true)
    local word, color = Text.shown(spec, on and _("On") or _("Off")), Skin.c(on and "on_accent" or "on_ink")
    if Text.width(spec, word) <= kw - S(2) then
        return Text.draw(bb, kx + floor((kw - Text.width(spec, word)) / 2), y + floor((h - spec.height) / 2), spec, word, color)
    end
    -- (a longer word than the switch: a bar for on, a square for off)
    local mh = floor(kh * 0.55)
    local mw, cx, my = on and S(3) or mh, kx + floor(kw / 2), y + inset + floor((kh - mh) / 2)
    if on then Shapes.fill(bb, cx - floor(mw / 2), my, mw, mh, color)
    else Shapes.frame(bb, cx - floor(mw / 2), my, mw, mh, S(2), color) end
end

function Controls.Toggle._sizes(row)
    row.sw_w, row.sw_h = S(64), S(28)
end

-- The slider's parts: its name, the cells, and the value, framed when a tap on
-- it types one in.
function Controls.Slider._build(row)
    local gap = S(14)
    local label = Widgets.Line:new{ text = row.label, kind = "body", size = 17, max_width = floor(row.width * 0.45), shrink = true }
    local spec = Text.spec("mono", 15)
    local val_w = S(40)
    for _i, v in ipairs({ row.max, row.min, row.value }) do val_w = max(val_w, Text.width(spec, row:_fmt(v)) + S(14)) end
    local lw = label:getWidth()
    local track_w = row.width - lw - val_w - 2 * gap
    local h, ch = S(32), S(20)
    row._track_w, row._track_dx, row._val_dx = track_w, lw + gap, row.width - val_w
    local track = Sheets.drawn(track_w, h, function(bb, x, y)
        local frac = max(0, min(1, (row.value - row.min) / (row.max - row.min)))
        Controls.slide(bb, x, y + floor((h - ch) / 2), track_w, ch, frac)
    end)
    local value = Sheets.drawn(val_w, h, function(bb, x, y)
        if row.typable then
            Shapes.chamferFrame(bb, x, y, val_w, h, S(6), "r", Skin.size("hair"), Skin.c("muted"))
        end
        local text = Text.fit(spec, row:_fmt(row.value), val_w)
        Text.draw(bb, x + floor((val_w - Text.width(spec, text)) / 2), y + floor((h - spec.height) / 2), spec, text, Skin.c("ink"))
    end)
    row[1] = HorizontalGroup:new{ align = "center", label, HorizontalSpan:new{ width = gap }, track,
        HorizontalSpan:new{ width = gap }, value }
    row.dimen = Geom:new{ x = 0, y = 0, w = row.width, h = h }
end

-- (the parts read the value as they are painted)
function Controls.Slider._apply() end

-- A job's progress, w wide: cells, and a call to set how far it got (0 to 1).
function Controls.progress(w)
    local h = S(16)
    local bar
    bar = Sheets.drawn(w, h, function(bb, x, y) Controls.cells(bb, x, y, w, h, bar.percentage or 0) end)
    function bar:setPercentage(p) self.percentage = p end
    return bar
end

Skin.restyle(Controls, "ink/ui/solar/controls", { "cells", "slide", "switch" })
Skin.restyle(Controls, "ink/ui/comic/controls", { "cells", "slide", "switch" })

return Controls
