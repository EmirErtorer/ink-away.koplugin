--[[
A box in a layout that paints itself: Drawn.new(w, h, fn(bb, x, y, w, h)).
]]

local Geom = require("ui/geometry")
local Widget = require("ui/widget/widget")

local Drawn = Widget:extend{}

function Drawn:getSize() return Geom:new{ w = self.w, h = self.h } end

function Drawn:paintTo(bb, x, y)
    self.dimen = Geom:new{ x = x, y = y, w = self.w, h = self.h }
    self.draw(bb, math.floor(x), math.floor(y), self.w, self.h)
end

function Drawn.box(w, h, draw) return Drawn:new{ w = w, h = h, draw = draw } end

return Drawn
