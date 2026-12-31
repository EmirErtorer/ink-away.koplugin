--[[
The theme on the pages other devices see in their browser (Phone or
computer, Live, the page while a file is made): CSS that follows the page's own
and changes its colours and shapes. The colours are the reader's scheme; the Live
page's light and dark button picks the scheme's light or dark side.
]]

local Color = require("ink/ui/cyber/color")
local Skin = require("ink/ui/skin")

local Web = {}

local SHAPES = [[
body{font-family:"Oxanium","Share Tech Mono",ui-monospace,Menlo,Consolas,"Roboto Mono",monospace}
header{border-bottom:2px solid var(--ink)}
header h1,h1,h2,#title{text-transform:uppercase;letter-spacing:.08em}
.brand{color:var(--acc)!important}
.folder,.doc,.files,.add,#note,.btn,.levels label,button,a.stop{border-radius:0!important}
.folder,.doc,.files,.add,#note{border:2px solid var(--ink)!important}
.folder i,.folder i:before,.bar,#dot{border-radius:0!important}
.doc img{border-bottom:2px solid var(--ink)}
.btn,button,a.stop{text-transform:uppercase;letter-spacing:.06em;clip-path:polygon(0 0,calc(100% - 9px) 0,100% 9px,100% 100%,0 100%)}
.btn.main,button.main{clip-path:polygon(0 0,calc(100% - 9px) 0,100% 9px,100% 100%,9px 100%,0 calc(100% - 9px))}
button:not(.main):not(.rec){background:var(--chip)}
.bar{background:var(--chip)!important}
.bar i{background:repeating-linear-gradient(90deg,var(--acc) 0 12px,transparent 12px 15px)!important}
]]

-- Solar's: leaves for buttons and boxes, round marks and a book's letters.
local SOLAR_SHAPES = [[
body{font-family:Gabriela,"Iowan Old Style",Palatino,Georgia,serif}
header{border-bottom:2px solid var(--ink)}
.brand{color:var(--acc)!important}
.folder,.doc,.files,.add,#note{border:2px solid var(--ink)!important;border-radius:20px 0 20px 0!important;overflow:hidden}
.btn,.levels label,button,a.stop{border-radius:14px 0 14px 0!important}
button:not(.main):not(.rec){background:var(--chip)}
.doc img{border-bottom:1px solid var(--ink)}
.bar{background:var(--chip)!important;border-radius:99px!important}
.bar i{border-radius:99px!important}
]]

-- Comic's: ink boxes with hard shadows, and lettering.
local COMIC_SHAPES = [[
body{font-family:"Comic Neue","Comic Sans MS","Chalkboard SE",cursive;font-weight:700}
header{border-bottom:4px solid var(--ink)}
header h1,h1,h2,#title,.btn,button,a.stop{font-family:Bangers,Impact,"Arial Narrow Bold",sans-serif;font-weight:400;text-transform:uppercase;letter-spacing:.06em}
.brand{color:var(--acc)!important}
.folder,.doc,.files,.add,#note{border:3px solid var(--ink)!important;border-radius:0!important;box-shadow:5px 5px 0 var(--ink)}
.btn,.levels label,button,a.stop{border:2px solid var(--ink)!important;border-radius:0!important;box-shadow:3px 3px 0 var(--ink);transform:skewX(-6deg)}
button:not(.main):not(.rec){background:var(--chip)}
.doc img{border-bottom:3px solid var(--ink)}
.bar{background:radial-gradient(var(--ink) 25%,transparent 27%) 0 0/8px 8px!important;border:2px solid var(--ink);border-radius:0!important}
.bar i{border-radius:0!important}
]]

-- One side of the scheme as the pages' variables.
local function side(p)
    local rgb = {}
    for _i, k in ipairs({ "bg", "ink", "muted", "soft", "line", "accent" }) do rgb[k] = Color.parse(p[k]) end
    local on = Color.readableOn(rgb.accent, rgb.bg, rgb.ink, { 0, 0, 0 }, { 255, 255, 255 })
    if p.pop and Color.contrast(rgb.accent, { 255, 255, 255 }) >= 4 then on = { 255, 255, 255 } end   -- (as Skin has it for Comic)
    local function c(v) return "#" .. (Color.hex(v):gsub("^#", "")) end
    return string.format("--bg:%s;--card:%s;--bar:%s;--ink:%s;--mute:%s;--line:%s;--chip:%s;--acc:%s;--acc-ink:%s;--rec:%s",
        c(rgb.bg), c(rgb.bg), c(rgb.bg), c(rgb.ink), c(rgb.muted), c(rgb.line), c(rgb.soft), c(rgb.accent), c(on), c(rgb.accent))
end

-- The CSS for the reader's scheme.
function Web.css()
    local scheme = Skin.scheme()
    local dark, light = side(scheme.dark), side(scheme.light)
    return ":root{" .. (Skin.dark() and dark or light) .. "}body.light{" .. light .. "}body.dark{" .. dark .. "}"
        .. "body{background:var(--bg)!important;color:var(--ink)!important}p{color:var(--mute)!important}" .. (Skin.solar() and SOLAR_SHAPES or Skin.comic() and COMIC_SHAPES or SHAPES)
end

return Web
