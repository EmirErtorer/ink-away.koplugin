--[[
An icon drawn on white, for a button that inverts it (white on black when its
tool is active). SimpleUI and ZenOS make every icon transparent while they show
a wallpaper, right after the icon is built, whatever it asked for: its black
lines then landed on the black pill, and inverted the button was a blank white
square. The icon is only rendered when first painted, so setting it back here
is in time.
]]

local IconWidget = require("ink/ui/kit").IconWidget

return function(o)
    local icon = IconWidget:new(o)
    icon.alpha = false
    return icon
end
