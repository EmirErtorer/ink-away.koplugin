--[[
The theme in use. Classic is Ink Away's own look: everything is drawn by the code
that has always drawn it and nothing here takes part. Another theme (Cyber)
gives every colour, face and size by role, and brings its own versions of the
controls (ink/ui/cyber/).

A screen asks Skin.cyber() which look it draws, and Skin.c("ink") for a colour.
Skin.variants puts a theme's own version beside a module's functions, so the
classic ones stay as they are and a caller never has to know.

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

Skin.SETTING = "inkaway_ui_theme"            -- "classic" | "cyber"
Skin.SCHEME = "inkaway_cyber_scheme"         -- a scheme's id
Skin.MODE = "inkaway_cyber_mode"             -- "dark" | "light" | "system"
Skin.ACCENT, Skin.ACCENT2 = "inkaway_cyber_accent", "inkaway_cyber_accent2"

local current        -- the look worked out, false for Classic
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
    return setting(Skin.SETTING) == "cyber" and "cyber" or "classic"
end

-- Cyber's colour scheme in use: the reader's choice, else Neon, and on a grey
-- screen Mono (a scheme made of colours would lose its contrast there).
function Skin.scheme()
    local id = setting(Skin.SCHEME)
    if id == "custom" and Skin.colourScreen() then return Themes.custom(setting(Skin.ACCENT), setting(Skin.ACCENT2)) end
    local s = Themes.scheme(id)
    if Skin.colourScreen() then return s or Themes.scheme("neon") end
    return s and s.grey and s or Themes.scheme("mono")
end

-- "dark" (until the reader changes it), "light" or "system".
function Skin.mode()
    local m = setting(Skin.MODE)
    if m == "light" or m == "system" then return m end
    return "dark"
end

-- Does Cyber look dark?
function Skin.dark()
    local m = Skin.mode()
    if m == "system" then return nightMode() end
    return m == "dark"
end

-- The opposite colour.
local function turned(rgb) return { 255 - rgb[1], 255 - rgb[2], 255 - rgb[3] } end

-- Work out every colour of the theme for the settings, the screen and night mode.
local function resolve()
    version = version + 1
    if Skin.id() == "classic" then current = false; return end
    local scheme, colour, night = Skin.scheme(), Skin.colourScreen(), nightMode()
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
    seen.on_accent = Color.readableOn(seen.accent, seen.bg, seen.ink, black, white)
    seen.on_accent2 = Color.readableOn(seen.accent2, seen.bg, seen.ink, black, white)
    seen.on_ink = seen.bg
    -- a tab or a notice floating over the page: ink, unless that is as light as paper
    local inky = Color.contrast(seen.ink, white) >= 1.3
    seen.plate, seen.on_plate = inky and seen.ink or seen.bg, inky and seen.bg or seen.ink
    -- a mark over the page, which is light whatever the look is: the light
    -- palette's accent, dark enough to read on paper
    local mark = colour and Color.parse(scheme.light.accent) or black
    if Color.contrast(mark, white) < 3 then mark = Color.mix(mark, black, 0.35) end
    seen.mark, seen.on_mark = mark, white
    -- the same over a dark page
    local light = colour and Color.parse(scheme.dark.accent) or white
    if Color.contrast(light, black) < 4.5 then light = Color.mix(light, white, 0.3) end
    seen.mark_light = light
    local c, own = {}, {}
    for role, rgb in pairs(seen) do
        c[role] = Color.toScreen(night and turned(rgb) or rgb, colour)
        own[c[role]] = true
    end
    current = { c = c, rgb = seen, own = own, scheme = scheme, colour = colour, night = night, faces = {},
        key = table.concat({ "cyber", scheme.id, Color.hex(seen.accent), Color.hex(seen.accent2), Skin.dark() and "d" or "l",
            night and "n" or "" }, "|") }
end

-- The look: { c (role -> colour to paint), rgb (role -> {r,g,b} as seen), key,
-- colour, night }, or false for Classic. Follows KOReader's night mode by itself.
function Skin.get()
    if current == nil or (current and current.night ~= nightMode()) then resolve() end
    return current
end

-- Is the Cyber theme on?
function Skin.cyber() return Skin.get() and true or false end

-- Work the look out again (a setting changed, a view opens).
function Skin.refresh() current = nil; Skin.get() end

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
local SIZE = { stroke = 2, hair = 1, cut = 12, cut_small = 8, bracket = 16, gap = 2 }
function Skin.size(k) return Screen:scaleBySize(SIZE[k]) end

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

-- Give module table `into` a theme's own versions of its functions: while the
-- theme is on, each function named in `names` is the one of module `name`
-- (loaded the first time one is needed), or of its part `part`, in place of the
-- classic one, with the same arguments.
function Skin.variants(into, name, names, part)
    for _i, fn in ipairs(names) do
        local classic = into[fn]
        into[fn] = function(...)
            if Skin.cyber() then
                local own = require(name)
                return (part and own[part] or own)[fn](...)
            end
            return classic(...)
        end
    end
end

return Skin
