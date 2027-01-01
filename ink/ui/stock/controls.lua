--[[
The switch and the slider of the sheets (see ink/ui/controls.lua) in the KOReader
theme: parts with the same fields and callbacks, shown as a line with a check mark
and as a line with its value that opens KOReader's own number window.
]]

local Part = require("ink/ui/stock/part")

local Controls = {}

-- A switch.
function Controls.toggle(o)
    o.width = o.width or 0   -- (code that lays switches side by side adds their widths)
    o.kind, o.text, o.on, o.cb = "check", o.label, o.is_on and true or false, o.callback
    o.width = o.width or 0   -- (code that lays switches side by side adds their widths)
    return Part:new(o)
end

-- A slider.
function Controls.slider(o)
    o.kind = "value"
    o.min, o.max, o.step = o.min or 0, o.max or 100, o.step or 1
    o.value = o.value or 0
    if o.typable == nil then o.typable = true end
    return Part:new(o)
end

return Controls
