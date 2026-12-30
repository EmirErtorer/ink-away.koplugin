--[[
The themes as data: Classic, which is Ink Away's own look and takes its colour
from ink/accent.lua, and Cyber, the Cyberdeck style of CyberUI
(https://github.com/emirertorer/CyberUI.koplugin) with the same colour schemes.
A scheme gives each role a colour, light and dark: bg (the ground), ink (text
and lines), muted (notes), line (hairlines), soft (quiet fills), accent (what is
chosen, the main action) and accent2 (a second one). What the screens show is
worked out from these in ink/ui/skin.lua.
]]

local Color = require("ink/ui/cyber/color")

local Themes = {}

-- The themes, in the order they are offered.
Themes.LIST = { "classic", "cyber" }

-- A palette from its colours in the order of the roles.
local function pal(bg, ink, muted, line, soft, accent, accent2)
    return { bg = bg, ink = ink, muted = muted, line = line, soft = soft, accent = accent, accent2 = accent2 }
end

-- Cyber's colour schemes in the order they are offered; the reader's own comes
-- after them. `grey` ones suit a black and white screen.
Themes.SCHEMES = {
    { id = "mono", name = "Mono", grey = true,
        light = pal("#FFFFFF", "#000000", "#555555", "#BDBDBD", "#DADADA", "#000000", "#000000"),
        dark = pal("#000000", "#FFFFFF", "#A6A6A6", "#4A4A4A", "#333333", "#FFFFFF", "#FFFFFF") },
    { id = "graphite", name = "Graphite", grey = true,
        light = pal("#FFFFFF", "#141414", "#5C5C5C", "#C4C4C4", "#E3E3E3", "#4A4A4A", "#7A7A7A"),
        dark = pal("#000000", "#E8E8E8", "#9E9E9E", "#4D4D4D", "#262626", "#BDBDBD", "#8C8C8C") },
    { id = "neon", name = "Neon",
        light = pal("#FFFFFF", "#1E1517", "#6B4A47", "#DCC3BF", "#EFE1DE", "#C2362B", "#0E7C86"),
        dark = pal("#1E1517", "#93E4EA", "#C9A19C", "#5A3A3C", "#3E2729", "#E0574B", "#93E4EA") },
    { id = "synthwave", name = "Synthwave",
        light = pal("#FFFFFF", "#000000", "#555555", "#F9C8E0", "#FCE4F0", "#EC4899", "#C62828"),
        dark = pal("#000000", "#F0C7C7", "#A6A6A6", "#5E1D3D", "#3B1226", "#EC4899", "#DA7373") },
    { id = "bloodline", name = "Bloodline",
        light = pal("#FFFFFF", "#1A0A0A", "#6E4A47", "#E6C4C4", "#F5E1E1", "#9E0B16", "#C1121F"),
        dark = pal("#0B0505", "#EAD7D2", "#9C7470", "#4A1A1A", "#2A0E0E", "#D01A2A", "#FF4D4D") },
    { id = "terminal", name = "Terminal",
        light = pal("#FFFFFF", "#0B1410", "#3D5A48", "#BFD6C7", "#DCEBE1", "#0F7A45", "#0F7A45"),
        dark = pal("#0B1410", "#7BF0A8", "#9FC4AE", "#2F5A43", "#1C3528", "#7BF0A8", "#7BF0A8") },
    { id = "amber", name = "Amber",
        light = pal("#FFFFFF", "#1A1206", "#6B5330", "#E2D0B2", "#F0E4CF", "#B86A00", "#C2410C"),
        dark = pal("#140E05", "#FFB347", "#C9A06A", "#4A3416", "#33240E", "#FFB347", "#FF6B35") },
}

-- The two colours the reader's own scheme starts from.
Themes.CUSTOM_ACCENT, Themes.CUSTOM_ACCENT2 = { 0x24, 0x57, 0xD6 }, { 0x0F, 0x80, 0x76 }

-- The scheme made of the reader's two colours {r,g,b}: the softer shades come
-- from them, so every role stays readable. On a dark ground a deep colour is
-- lifted, so it glows rather than sinks.
function Themes.custom(accent, accent2)
    accent, accent2 = accent or Themes.CUSTOM_ACCENT, accent2 or Themes.CUSTOM_ACCENT2
    local white, black = { 255, 255, 255 }, { 0, 0, 0 }
    local function lift(c) return Color.luminance(c) < 0.2 and Color.mix(c, white, 0.35) or c end
    local d1, d2 = lift(accent), lift(accent2)
    return { id = "custom", name = "Custom",
        light = pal(white, black, "#555555", Color.mix(accent, white, 0.7), Color.mix(accent, white, 0.85), accent, accent2),
        dark = pal(black, Color.mix(d2, white, 0.6), "#A6A6A6", Color.mix(d1, black, 0.6), Color.mix(d1, black, 0.75),
            d1, d2) }
end

-- The scheme with this id, or nil.
function Themes.scheme(id)
    for _i, s in ipairs(Themes.SCHEMES) do if s.id == id then return s end end
end

return Themes
