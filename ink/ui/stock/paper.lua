--[[
The paper colours in the KOReader theme (see ink/view/paper.lua): the Settings line
that opens them, and each as a button of that colour with its name.
]]

local Part = require("ink/ui/stock/part")

local Paper = {}

-- The line that says the colour in use.
function Paper.paperColourButton(_self, label, w, cb)
    return Part:new{ kind = "button", w = w, text = label, cb = cb }
end

-- One colour to pick, ticked when it is `sel`.
function Paper.paperColourTile(_self, entry, w, h, sel, cb)
    return Part:new{ kind = "swatch", rgb = entry.rgb, text = entry.name, w = w, h = h, on = sel and true or false, cb = cb }
end

return Paper
