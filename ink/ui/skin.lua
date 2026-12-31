--[[
The theme in use. Classic is Ink Away's own look: everything is drawn by the code
that has always drawn it and nothing here takes part. The other themes, Cyber,
Solar and Comic, give every colour, face and size by role, and bring their own
versions of the controls. ink/ui/cyber/ draws them all; where Solar's or Comic's
differ, their own are in ink/ui/solar/ and ink/ui/comic/.

The KOReader theme draws nothing of its own at all: its sheets are KOReader's own
windows (ink/ui/stock/), and Skin.stockVariants puts them beside a module's classic
functions. What is not a sheet is Classic's, in black and white.

A screen asks Skin.themed() whether to draw itself in a theme, and Skin.c("ink")
for a colour. Skin.variants puts the themes' version beside a module's classic
functions, and Skin.restyle puts one theme's beside Cyber's, so the ones before stay
as they are and a caller never has to know.

KOReader's night mode turns the whole screen's colours over after they are
painted, so with it on the opposite of each colour is painted here and the
screen shows the scheme as it was chosen. (Classic inverts what it painted
instead, see ink/ui/theme.lua.)
]]

local Device = require("device")
local Color = require("ink/ui/cyber/color")
local Themes = require("ink/ui/themes")

local Screen = Device.screen

local Skin = {}

Skin.SETTING = "inkaway_ui_theme"            -- "classic" | "koreader" | "cyber" | "solar" | "comic"
Skin.MONO = "inkaway_solar_mono"             -- Solar in black and white: true, false, or nil to go by the screen

-- Each theme keeps its own choices: its scheme's id, "dark", "light" or
-- "system", and the two colours of the reader's own scheme.
local KEYS = {
    cyber = { scheme = "inkaway_cyber_scheme", mode = "inkaway_cyber_mode",
        accent = "inkaway_cyber_accent", accent2 = "inkaway_cyber_accent2" },
    solar = { scheme = "inkaway_solar_scheme", mode = "inkaway_solar_mode",
        accent = "inkaway_solar_accent", accent2 = "inkaway_solar_accent2" },
    comic = { scheme = "inkaway_comic_scheme", mode = "inkaway_comic_mode",
        accent = "inkaway_comic_accent", accent2 = "inkaway_comic_accent2" },
}

local current        -- the look worked out, false for Classic
local stock          -- is it the KOReader theme (nil until asked)
local grey_screen    -- set by Skin.setGrey
local version = 0

local function setting(k)
    local G = rawget(_G, "G_reader_settings")
    return G and G.readSetting and G:readSetting(k)
end

-- Is KOReader's night mode on (the whole screen inverted)?
local function nightMode()
    if Screen and Screen.night_mode ~= nil then return Screen.night_mode == true end
    local G = rawget(_G, "G_reader_settings")
    return G ~= nil and G.isTrue ~= nil and G:isTrue("night_mode") or false
end

-- Can the screen show colours? (INKAWAY_FORCE_MONO previews a grey one in the
-- desktop emulator, see InkAwayView:colorScreen.)
function Skin.colourScreen()
    if grey_screen ~= nil then return not grey_screen end
    if Device.isEmulator and Device:isEmulator() and os.getenv("INKAWAY_FORCE_MONO") then return false end
    return (Device.hasColorScreen and Device:hasColorScreen()) and true or false
end

-- Draw as on a grey screen (true) or a colour one (false), nil to ask the reader.
function Skin.setGrey(on)
    grey_screen = on
    Skin.refresh()
end

-- The theme's id.
function Skin.id()
    local id = setting(Skin.SETTING)
    return (KEYS[id] or id == "koreader") and id or "classic"
end

-- The setting that holds `what` ("scheme", "mode", "accent", "accent2") for
-- theme `id`, the one in use when not given.
function Skin.key(what, id)
    return (KEYS[id or Skin.id()] or KEYS.cyber)[what]
end

-- The colour scheme of theme `id` (the one in use when not given): the reader's
-- choice, else the theme's first, and on a grey screen one that suits it (a
-- scheme made of colours would lose its contrast there).
function Skin.scheme(id)
    id = id or Skin.id()
    local colour, chosen = Skin.colourScreen(), setting(Skin.key("scheme", id))
    if chosen == "custom" and colour then
        return Themes.custom(id, setting(Skin.key("accent", id)), setting(Skin.key("accent2", id)))
    end
    local s = Themes.scheme(id, chosen)
    if s and (colour or s.grey) then return s end
    return Themes.default(id, colour)
end

-- "dark", "light" or "system", for theme `id`: until the reader changes it Cyber
-- is dark and the others go with the system.
function Skin.mode(id)
    id = id or Skin.id()
    local m = setting(Skin.key("mode", id))
    if m == "light" or m == "system" or m == "dark" then return m end
    return id == "cyber" and "dark" or "system"
end

-- Does theme `id` look dark?
function Skin.dark(id)
    local m = Skin.mode(id)
    if m == "system" then return nightMode() end
    return m == "dark"
end

-- Is Solar drawn in black and white, ink on the page and drawings as outlines?
-- So on a grey screen until the reader says otherwise: nothing is left in grey,
-- which ghosts and takes a slower refresh.
function Skin.monochrome()
    local on = setting(Skin.MONO)
    if on == nil then return not Skin.colourScreen() end
    return on == true
end

-- The opposite colour.
local function turned(rgb) return { 255 - rgb[1], 255 - rgb[2], 255 - rgb[3] } end

-- The roles that are ink in black and white; every other is the page.
local INK_ROLES = { ink = true, muted = true, line = true, accent = true, accent2 = true }

-- Work out every colour of the theme for the settings, the screen and night mode.
local function resolve()
    version = version + 1
    local id = Skin.id()
    if not KEYS[id] then current = false; return end
    local scheme, colour, night = Skin.scheme(), Skin.colourScreen(), nightMode()
    local mono = id == "solar" and Skin.monochrome()
    local seen = {}
    for role, c in pairs(Skin.dark() and scheme.dark or scheme.light) do
        local rgb = Color.parse(c)
        if not colour then
            local g = Color.grey(rgb)
            rgb = { g, g, g }
        end
        seen[role] = rgb
    end
    local black, white = { 0, 0, 0 }, { 255, 255, 255 }
    if mono then
        local ink, page = Skin.dark() and white or black, Skin.dark() and black or white
        for role in pairs(seen) do seen[role] = INK_ROLES[role] and ink or page end
    end
    seen.on_accent = Color.readableOn(seen.accent, seen.bg, seen.ink, black, white)
    seen.on_accent2 = Color.readableOn(seen.accent2, seen.bg, seen.ink, black, white)
    seen.on_ink = seen.bg
    -- a tab or a notice floating over the page: ink, unless that is as light as paper
    local inky = Color.contrast(seen.ink, white) >= 1.3
    seen.plate, seen.on_plate = inky and seen.ink or seen.bg, inky and seen.bg or seen.ink
    if seen.pop then   -- (Comic's are on its yellow, and what it does not say is ink)
        seen.plate, seen.on_plate = seen.pop, Color.readableOn(seen.pop, black, white)
        seen.shade, seen.edge = seen.shade or seen.ink, seen.edge or seen.ink
        -- (its lettering is heavy, so white does wherever it reads at all well)
        if Color.contrast(seen.accent, white) >= 4 then seen.on_accent = white end
    end
    -- a mark over the page, which is light whatever the look is: the light
    -- palette's accent, dark enough to read on paper
    local mark = colour and not mono and Color.parse(scheme.light.accent) or black
    if Color.contrast(mark, white) < 3 then mark = Color.mix(mark, black, 0.35) end
    seen.mark, seen.on_mark = mark, white
    -- the same over a dark page
    local light = colour and not mono and Color.parse(scheme.dark.accent) or white
    if Color.contrast(light, black) < 4.5 then light = Color.mix(light, white, 0.3) end
    seen.mark_light = light
    local c, own = {}, {}
    for role, rgb in pairs(seen) do
        c[role] = Color.toScreen(night and turned(rgb) or rgb, colour)
        own[c[role]] = true
    end
    current = { id = id, solar = id == "solar", comic = id == "comic", mono = mono, c = c, rgb = seen, own = own, scheme = scheme, colour = colour,
        night = night, faces = {},
        key = table.concat({ id, scheme.id, Color.hex(seen.accent), Color.hex(seen.accent2), Skin.dark() and "d" or "l",
            night and "n" or "", mono and "m" or "" }, "|") }
end

-- The look: { c (role -> colour to paint), rgb (role -> {r,g,b} as seen), key,
-- colour, night }, or false for Classic. Follows KOReader's night mode by itself.
function Skin.get()
    if current == nil or (current and current.night ~= nightMode()) then resolve() end
    return current
end

-- Is a theme on that draws in its own way (not Classic, nor KOReader's)?
function Skin.themed() return Skin.get() and true or false end

-- Is it the KOReader theme, whose windows are KOReader's own?
function Skin.stock()
    if stock == nil then stock = Skin.id() == "koreader" end
    return stock
end

-- Is it Solar?
function Skin.solar()
    local t = Skin.get()
    return t and t.solar or false
end

-- Is it Comic?
function Skin.comic()
    local t = Skin.get()
    return t and t.comic or false
end

-- Are its small marks (a handle, a pin, a light) round?
function Skin.round() return Skin.solar() or Skin.comic() end

-- The type and buttons of the theme in use as data, nil for Cyber's.
function Skin.style()
    if Skin.solar() then return require("ink/ui/solar/style") end
    if Skin.comic() then return require("ink/ui/comic/style") end
end

-- The face for bold text that has to be read letter by letter.
function Skin.exact() return (Skin.style() or {}).EXACT or "title" end

-- Is it Solar in black and white?
function Skin.mono()
    local t = Skin.get()
    return t and t.mono or false
end

-- Work the look out again (a setting changed, a view opens).
function Skin.refresh() current, stock = nil, nil; Skin.get() end

-- Counts how often the look was worked out, for what is drawn once and kept.
function Skin.version() Skin.get(); return version end

-- The colour to paint for a role; a colour passes through.
function Skin.c(role)
    if type(role) ~= "string" then return role end
    local t = Skin.get()
    return t.c[role] or t.c.ink
end

-- A colour the reader chose, {r,g,b}, as it has to be painted to look so.
function Skin.show(rgb)
    local t = Skin.get()
    return Color.toScreen(t.night and turned(rgb) or rgb, t.colour)
end

-- Scale base pixels to the screen.
function Skin.px(n) return Screen:scaleBySize(n) end

-- The sizes of the theme's shapes, in base pixels.
local SIZE = { stroke = 2, hair = 1, bold = 3, cut = 12, cut_small = 8, bracket = 16, gap = 2 }
local SOLAR_SIZE = { stroke = 2, hair = 1, cut = 16, cut_small = 10, bracket = 16, gap = 2 }   -- (its corners are round)
function Skin.size(k) return Screen:scaleBySize((Skin.solar() and SOLAR_SIZE or SIZE)[k]) end

-- A classic control's colour as this theme has it, for a widget that was given
-- one. `use` says what it paints: "fill" (a background), "text" or "line". A
-- role's own colour and a real colour stay as they are.
function Skin.translate(color, use)
    local t = Skin.get()
    if not color then return nil end
    if type(color) == "string" then return t.c[color] end
    if t.own[color] then return color end
    local rgb = color:getColorRGB32()
    if rgb.r ~= rgb.g or rgb.g ~= rgb.b then return color end
    local v = rgb.r
    if use == "fill" then
        if v >= 0xF0 then return t.c.bg elseif v >= 0xD8 then return t.c.soft elseif v >= 0x80 then return t.c.line end
        return t.c.accent
    end
    if use == "line" then
        return v < 0x60 and t.c.ink or t.c.line
    end
    if v >= 0xF0 then return t.c.on_accent elseif v >= 0xB0 then return t.c.line elseif v >= 0x40 then return t.c.muted end
    return t.c.ink
end

-- In module table `into`, let each function named in `names` be the one of module
-- `name` (loaded the first time one is needed), or of its part `part`, whenever
-- when() says so, with the same arguments.
local function swap(when, into, name, names, part)
    for _i, fn in ipairs(names) do
        local before = into[fn]
        into[fn] = function(...)
            if when() then
                local own = require(name)
                return (part and own[part] or own)[fn](...)
            end
            return before(...)
        end
    end
end

-- Give a module the themes' own versions of its functions, beside the classic ones.
function Skin.variants(into, name, names, part) return swap(Skin.themed, into, name, names, part) end

-- Give a module the KOReader theme's versions of its functions, beside the others.
function Skin.stockVariants(into, name, names, part) return swap(Skin.stock, into, name, names, part) end

-- Give a module of ink/ui/cyber the versions of its functions one theme has:
-- Comic's when `name` is a module of ink/ui/comic, else Solar's.
function Skin.restyle(into, name, names, part)
    return swap(name:find("^ink/ui/comic/") and Skin.comic or Skin.solar, into, name, names, part)
end

return Skin
