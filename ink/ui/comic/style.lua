--[[
The Comic theme's type and shapes as data. Titles, names and buttons are lettered
in Bangers, in capitals; everything else is in Comic Neue Bold (ink/fonts).
Buttons are caption boxes that lean, in a thick ink line, and the ones that
matter throw a hard shadow.
]]

local Style = {}

local LETTERS, HAND = "Bangers-Regular.ttf", "ComicNeue-Bold.otf"
local FILES = { display = LETTERS, title = LETTERS, body = HAND, mono = HAND }

-- Languages neither font can write are in KOReader's own.
local NONE = { el = true, ru = true, uk = true, bg = true, sr = true, mk = true, be = true, kk = true, zh = true, ja = true,
    ko = true, ar = true, fa = true, he = true, hi = true, ka = true, bn = true, vi = true }

-- The font file of a role in language `lang` ("en", "pt_BR"...), or nil for
-- KOReader's own.
function Style.file(role, lang)
    if NONE[(lang or "en"):sub(1, 2)] then return nil end
    return FILES[role]
end

-- The lettering has no small letters, so what has to be read letter by letter (an
-- address, a code, a key of the keyboard) is in the other face.
Style.EXACT = "body"

-- How large each role is set for the size asked for.
Style.SCALE = { display = 1.12, title = 1.1, body = 1, mono = 1 }

-- Are its letters set in capitals and spaced as asked?
Style.CAPS = true

-- How each kind of text is set (see KINDS in ink/ui/cyber/widgets.lua).
Style.KINDS = {
    display = { "display", 24, true, 2 }, title = { "title", 19, true, 1 }, label = { "title", 14, true, 1 },
    heading = { "body", 16 }, body = { "body", 15 }, small = { "body", 13 }, mono = { "body", 14 }, micro = { "body", 11 },
    number = { "display", 28 },
}

-- Fill, line and text colour of each kind of button; `lean`: its sides slant;
-- `shade`: it throws a shadow; `thin`: a hairline for its edge.
Style.VARIANTS = {
    primary   = { fill = "accent", line = "ink", text = "on_accent", lean = true, shade = true },
    secondary = { fill = "bg", line = "ink", text = "ink", shade = true },
    soft      = { fill = "soft", line = "ink", text = "ink", thin = true },
    ghost     = { line = "ink", text = "ink", thin = true },
    chip      = { fill = "bg", line = "ink", text = "ink", lean = true },
    chip_on   = { fill = "accent", line = "ink", text = "on_accent", lean = true },
    icon      = { fill = "bg", line = "ink", text = "ink", shade = true },
    icon_on   = { fill = "accent2", line = "ink", text = "on_accent2", shade = true },
    seg       = { text = "ink" },
    seg_on    = { fill = "accent", text = "on_accent" },
    danger    = { fill = "bg", line = "accent2", text = "accent2", lean = true },
    disabled  = { line = "line", text = "muted", dots = true },
    plain     = { text = "ink" },
}

return Style
