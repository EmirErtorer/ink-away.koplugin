-- The base of KOReader's widgets: a class with new and init, and nothing drawn.
local Widget = {}
Widget.__index = Widget
function Widget:extend(o)
    o = o or {}
    o.__index = o
    return setmetatable(o, self)
end
function Widget:new(o)
    o = setmetatable(o or {}, self)
    self.__index = self
    if o.init then o:init() end
    return o
end
function Widget:getSize() return self.dimen end
function Widget:paintTo() end
function Widget:free() end
return Widget
