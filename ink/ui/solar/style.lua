--[[
The Solar theme's type and shapes as data: the style of SolarUI
(https://github.com/emirertorer/SolarUI.koplugin). Titles are in Griffy, names
and buttons in Milonga, the rest in Gabriela (ink/fonts), never in capitals. The
large buttons are leaves, two opposite corners round; the small ones are buds,
round all the way.
]]

local Style = {}

local FILES = { display = "Griffy-Regular.ttf", title = "Milonga-Regular.ttf", body = "Gabriela-Regular.ttf", mono = "Gabriela-Regular.ttf" }

-- Languages with letters Griffy lacks have their titles in Milonga, those in
-- Cyrillic have everything in Gabriela, and those none of the three can write
-- are in KOReader's own.
local NO_GRIFFY = { tr = true, pl = true, cs = true, hu = true, ro = true, sk = true, hr = true, lt = true, lv = true }
local CYRILLIC = { ru = true, uk = true, bg = true, sr = true, mk = true, be = true, kk = true }
local NONE = { el = true, zh = true, ja = true, ko = true, ar = true, fa = true, he = true, hi = true, ka = true, bn = true, vi = true }

-- The font file of a role in language `lang` ("en", "pt_BR"...), or nil for
-- KOReader's own.
function Style.file(role, lang)
    local short = (lang or "en"):sub(1, 2)
    if NONE[short] then return nil end
    if CYRILLIC[short] then return FILES.body end
    if role == "display" and NO_GRIFFY[short] then return FILES.title end
    return FILES[role]
end

-- How large each role is set for the size asked for.
Style.SCALE = { display = 1.1, title = 1, body = 1, mono = 1 }

-- How each kind of text is set: role and size (see KINDS in ink/ui/cyber/widgets.lua).
Style.KINDS = {
    display = { "display", 24 }, title = { "title", 19 }, label = { "title", 14 }, heading = { "title", 16 },
    body = { "body", 15 }, small = { "body", 13 }, mono = { "body", 14 }, micro = { "body", 11 }, number = { "display", 28 },
}

-- Fill, line and text colour of each kind of button; its corners ("round" is a
-- bud), and `inner`, a fine line inside the edge.
Style.VARIANTS = {
    primary   = { fill = "accent", text = "on_accent", cut = "cut", inner = true },
    secondary = { line = "ink", text = "ink", cut = "cut" },
    soft      = { fill = "soft", text = "ink", cut = "cut_small" },
    ghost     = { line = "line", text = "ink", cut = "round" },
    chip      = { line = "ink", text = "ink", cut = "round" },
    chip_on   = { fill = "accent", text = "on_accent", cut = "round" },
    tab_on    = { fill = "soft", text = "ink", cut = "cut", mark = true },
    icon      = { line = "ink", text = "ink", cut = "round" },
    icon_on   = { fill = "ink", text = "on_ink", cut = "round" },
    seg       = { text = "ink" },
    seg_on    = { fill = "accent", text = "on_accent", cut = "round" },
    danger    = { line = "accent2", text = "accent2", cut = "cut_small" },
    disabled  = { line = "line", text = "muted", cut = "cut_small" },
    plain     = { text = "ink" },
}

return Style
