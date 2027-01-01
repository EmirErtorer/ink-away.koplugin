--[[
The themes as data: Classic, which is Ink Away's own look and takes its colour
from ink/accent.lua, Cyber, the Cyberdeck style of CyberUI
(https://github.com/emirertorer/CyberUI.koplugin), and Solar, the Art Nouveau
garden of SolarUI (https://github.com/emirertorer/SolarUI.koplugin), each with
the same colour schemes as there, and Comic, a printed comic book. A scheme gives each role a colour, light and dark: bg (the ground), ink (text
and lines), muted (notes), line (hairlines), soft (quiet fills), accent (what is
chosen, the main action) and accent2 (a second one). What the screens show is
worked out from these in ink/ui/skin.lua.
]]

local Color = require("ink/ui/cyber/color")

local Themes = {}

-- The themes, in the order they are offered.
Themes.LIST = { "classic", "koreader", "cyber", "solar", "comic" }

-- A palette from its colours in the order of the roles.
local function pal(bg, ink, muted, line, soft, accent, accent2)
    return { bg = bg, ink = ink, muted = muted, line = line, soft = soft, accent = accent, accent2 = accent2 }
end

-- The same with the colours Solar's flowers and leaves are drawn in after them.
local function garden(bg, ink, muted, line, soft, accent, accent2, leaf, stem, gold, pale, bloom, bloom2, sky, sage, glass, cream)
    local p = pal(bg, ink, muted, line, soft, accent, accent2)
    p.leaf, p.stem, p.gold, p.pale, p.bloom, p.bloom2 = leaf, stem, gold, pale, bloom, bloom2
    p.sky, p.sage, p.glass, p.cream = sky, sage, glass, cream
    return p
end

-- The same with Comic's inks after them: pop (lettering and bursts), band (behind a
-- screen's name) and the tone on it, tone (dots on the ground), tint (the patch
-- under an icon), cover and its rays (a folder), and in the dark the shade boxes
-- throw and the edge of the letters, which are ink when not given.
local function inks(bg, ink, muted, line, soft, accent, accent2, pop, band, band_tone, tone, tint, cover, cover_ray, shade, edge)
    local p = pal(bg, ink, muted, line, soft, accent, accent2)
    p.pop, p.band, p.band_tone, p.tone, p.tint = pop, band, band_tone, tone, tint
    p.cover, p.cover_ray, p.shade, p.edge = cover, cover_ray, shade, edge
    return p
end

-- The colour schemes of each theme in the order they are offered; the reader's
-- own comes after them. `grey` ones suit a black and white screen.
Themes.SCHEMES = {}

Themes.SCHEMES.cyber = {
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

Themes.SCHEMES.solar = {
    { id = "garden", name = "Garden", grey = true,
        light = garden("#F3EAD3", "#2B2A22", "#6B6552", "#CDBF9C", "#E8DCBC", "#2F5D46", "#C8694A",
            "#5F8A4E", "#2F5D46", "#E0A83A", "#F2D27A", "#C8694A", "#D9A39A", "#A9CBD0", "#A9B88F", "#2F7A78", "#FBF4E2"),
        dark = garden("#13211B", "#F0E6CC", "#A9A38C", "#3A5045", "#22352C", "#E0A83A", "#D9765A",
            "#6FA05C", "#8FB37A", "#E8B64A", "#C9A24A", "#D9765A", "#E3B0A6", "#5F8F97", "#4F6549", "#3C8F8C", "#2A3D33") },
    { id = "peacock", name = "Peacock",
        light = garden("#ECEFE2", "#1E2A2C", "#566668", "#BFCBBE", "#DCE4D4", "#1F5F6B", "#B8862B",
            "#4F8A6A", "#1F5F6B", "#D9A63A", "#EBD68A", "#2F7FA0", "#9CC7D1", "#B5D3D6", "#A6BFA8", "#1F7A8C", "#F7FAF0"),
        dark = garden("#0F1E22", "#E3EEE6", "#93A8A6", "#2C4A50", "#1B3238", "#E0B04A", "#6FB8C9",
            "#5FA07C", "#7FB7A0", "#E3B34F", "#B9983E", "#4FA3C4", "#A9D3DC", "#3E7078", "#3F5F58", "#2C93A6", "#213A40") },
    { id = "rosewood", name = "Rosewood",
        light = garden("#F6E9E2", "#2E2024", "#735A5C", "#DDC2BC", "#EFD9D2", "#7A2E3A", "#3F6B4F",
            "#5C8A5A", "#3F6B4F", "#D9A441", "#F0D48A", "#B4405A", "#E3A5B2", "#C9B8D4", "#B3BFA0", "#7A2E3A", "#FDF5F0"),
        dark = garden("#21161A", "#F3E2DC", "#B39A9A", "#4D3338", "#33232A", "#E3A5B2", "#8FB37A",
            "#6FA05C", "#8FB37A", "#E0B45A", "#B8963F", "#D45A76", "#E8B5C0", "#8A789A", "#566650", "#A84458", "#3A2830") },
    { id = "sepia", name = "Sepia", grey = true,
        light = garden("#EFE2C4", "#33271A", "#75644B", "#CDBB93", "#E2D2AC", "#5B4026", "#8A6A3F",
            "#9A8558", "#5B4026", "#C9A865", "#E3CE98", "#8A6A3F", "#C4AC80", "#D8C9A3", "#BDA97C", "#6E5535", "#F8EFD9"),
        dark = garden("#1E1810", "#EBDDBD", "#A8987A", "#4A3C28", "#2E2518", "#D9BC7C", "#B8935A",
            "#8A7850", "#B8A070", "#D9BC7C", "#A88F58", "#C29A5E", "#D6C097", "#5E5038", "#5A4C34", "#9C7E4C", "#3A2F1F") },
}

Themes.SCHEMES.comic = {
    { id = "pop", name = "Pop",
        light = inks("#FFFFFF", "#111111", "#565656", "#C9C9C9", "#FFF3C4", "#E3262E", "#1273C4",
            "#FFD51E", "#5CC4F2", "#A9E0F9", "#A6DBF6", "#FFD51E", "#35AEE8", "#8AD3F5"),
        dark = inks("#14172B", "#FFF6DC", "#B3AEC4", "#474C70", "#262B4C", "#E8333B", "#3E8BE8",
            "#FFD51E", "#263C86", "#3A56B4", "#2B3158", "#C98A12", "#263C86", "#3A56B4", "#3E6BE0", "#000000") },
    { id = "manga", name = "Manga", grey = true,
        light = inks("#FFFFFF", "#000000", "#3C3C3C", "#8C8C8C", "#FFFFFF", "#000000", "#000000",
            "#FFFFFF", "#FFFFFF", "#000000", "#000000", "#FFFFFF", "#FFFFFF", "#000000"),
        dark = inks("#000000", "#FFFFFF", "#C8C8C8", "#777777", "#000000", "#FFFFFF", "#FFFFFF",
            "#FFFFFF", "#000000", "#FFFFFF", "#FFFFFF", "#000000", "#000000", "#FFFFFF", "#FFFFFF", "#000000") },
    { id = "newsprint", name = "Newsprint", grey = true,
        light = inks("#F5EAD0", "#2A1D16", "#6F5D4B", "#C9B793", "#E9DAB4", "#B8352C", "#2F6F73",
            "#F2C14E", "#E3B25A", "#F0CE8C", "#DCC79A", "#EFBE52", "#5E9A97", "#8DBBB4"),
        dark = inks("#211A15", "#F3E6C8", "#B5A68C", "#54463A", "#382D24", "#D9563F", "#5FA39F",
            "#F2C14E", "#4B3626", "#6B4E34", "#3D3027", "#9A6A20", "#35605E", "#4B807C", "#8A5A3C", "#000000") },
    { id = "noir", name = "Noir", grey = true,
        light = inks("#F4F1EC", "#0D0D0D", "#555555", "#BDB8B0", "#E2DDD5", "#C4121F", "#2B2B2B",
            "#FFFFFF", "#CFC9BF", "#E4DFD7", "#D3CDC3", "#E79096", "#8E8A84", "#B9B4AC"),
        dark = inks("#0A0A0A", "#F2EEE8", "#A5A09A", "#454240", "#221F1E", "#E01B2B", "#D8D3CB",
            "#F2EEE8", "#1E1B1A", "#3A3533", "#262322", "#8E0F1A", "#2B2725", "#4A4441", "#8E0F1A", "#000000") },
    { id = "villain", name = "Villain",
        light = inks("#F7F4FF", "#1D1033", "#5E5378", "#CBC1E3", "#E6DDF7", "#6B2FB3", "#2E8B3A",
            "#B6F23C", "#C3A2F2", "#DDC8FA", "#D6C6F2", "#B6F23C", "#8E5BD6", "#B08BE8"),
        dark = inks("#150B26", "#EEF9D8", "#A99BC4", "#4A3570", "#2A1A47", "#A6F02E", "#C77DFF",
            "#B6F23C", "#3F2170", "#5B349A", "#2D1C4C", "#6E9E1E", "#4C2A86", "#6B40B4", "#7A3BD0", "#000000") },
    { id = "bubblegum", name = "Bubblegum",
        light = inks("#FFF7FB", "#2B1230", "#75587A", "#E6C6DC", "#FFE1EF", "#D92B80", "#1697A6",
            "#7FE7E0", "#FFA9CE", "#FFCDE3", "#FFCBE1", "#7FE7E0", "#4FCBCB", "#9BE8E4"),
        dark = inks("#241027", "#FFE9F4", "#C7A3C0", "#593459", "#3D1E41", "#FF6FB5", "#58DDE0",
            "#7FE7E0", "#5F2566", "#85398C", "#3F1F44", "#B03A7E", "#1C6F7C", "#2B96A0", "#1C8F98", "#000000") },
}

-- The two colours the reader's own scheme starts from.
Themes.CUSTOM = {
    cyber = { accent = { 0x24, 0x57, 0xD6 }, accent2 = { 0x0F, 0x80, 0x76 } },
    solar = { accent = { 0x2F, 0x5D, 0x46 }, accent2 = { 0xC8, 0x69, 0x4A } },
    comic = { accent = { 0xE8, 0x5D, 0x04 }, accent2 = { 0x00, 0x8A, 0x8A } },
}

local WHITE, BLACK = { 255, 255, 255 }, { 0, 0, 0 }

-- On a dark ground a deep colour is lifted, so it glows rather than sinks.
local function lift(c) return Color.luminance(c) < 0.2 and Color.mix(c, WHITE, 0.35) or c end

-- The scheme of theme `id` made of the reader's two colours {r,g,b}: the softer
-- shades come from them, so every role stays readable. Solar's is on Garden's
-- cream and forest, its stems in the first colour and its flowers in the second.
function Themes.custom(id, accent, accent2)
    local own = Themes.CUSTOM[id] or Themes.CUSTOM.cyber
    accent, accent2 = accent or own.accent, accent2 or own.accent2
    local d1, d2 = lift(accent), lift(accent2)
    if id == "solar" then
        local base = Themes.SCHEMES.solar[1]
        local function made(from, a, b, line, soft)
            local p, ground = {}, Color.parse(from.bg)
            for role, c in pairs(from) do p[role] = c end
            p.line, p.soft = Color.mix(a, ground, line), Color.mix(a, ground, soft)
            p.accent, p.accent2, p.stem = a, b, a
            p.bloom, p.bloom2 = b, Color.mix(b, WHITE, 0.45)
            return p
        end
        return { id = "custom", name = "Custom", light = made(base.light, accent, accent2, 0.7, 0.85),
            dark = made(base.dark, d1, d2, 0.6, 0.8) }
    end
    if id == "comic" then
        -- the first colour is what is chosen, the second the lettering, bands and covers
        local pop, night = Color.mix(accent2, WHITE, 0.5), { 0x12, 0x12, 0x1C }
        local function dim(c, much) return Color.mix(c, night, much) end
        return { id = "custom", name = "Custom",
            light = inks(WHITE, "#111111", "#565656", "#C9C9C9", Color.mix(accent, WHITE, 0.86), accent, accent2, pop,
                Color.mix(accent2, WHITE, 0.4), Color.mix(accent2, WHITE, 0.68), Color.mix(accent2, WHITE, 0.7), pop,
                Color.mix(accent2, WHITE, 0.15), Color.mix(accent2, WHITE, 0.5)),
            dark = inks(night, "#F7F4EA", "#A9A9B4", "#4A4A58", dim(d1, 0.8), d1, d2, Color.mix(d2, WHITE, 0.4), dim(d2, 0.62),
                dim(d2, 0.4), dim(d2, 0.78), dim(d1, 0.35), dim(d2, 0.5), dim(d2, 0.25), dim(d2, 0.35), BLACK) }
    end
    return { id = "custom", name = "Custom",
        light = pal(WHITE, BLACK, "#555555", Color.mix(accent, WHITE, 0.7), Color.mix(accent, WHITE, 0.85), accent, accent2),
        dark = pal(BLACK, Color.mix(d2, WHITE, 0.6), "#A6A6A6", Color.mix(d1, BLACK, 0.6), Color.mix(d1, BLACK, 0.75),
            d1, d2) }
end

-- The scheme of theme `id` called `scheme`, or nil.
function Themes.scheme(id, scheme)
    for _i, s in ipairs(Themes.SCHEMES[id] or {}) do if s.id == scheme then return s end end
end

-- The scheme theme `id` starts with, on a colour screen or a grey one.
function Themes.default(id, colour)
    if id == "solar" then return Themes.SCHEMES.solar[1] end
    if id == "comic" then return Themes.scheme("comic", colour and "pop" or "manga") end
    return Themes.scheme("cyber", colour and "neon" or "mono")
end

return Themes
