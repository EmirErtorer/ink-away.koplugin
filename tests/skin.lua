-- The themes (ink/ui/skin.lua, ink/ui/themes.lua): every colour scheme is
-- complete and readable, the settings pick the right one, and with Classic on
-- a module's own functions run.
--
--   luajit tests/skin.lua

package.path = "./?.lua;" .. package.path

local settings, colour = {}, true
_G.G_reader_settings = {
    readSetting = function(_, k) return settings[k] end,
    isTrue = function(_, k) return settings[k] == true end,
}
local function hue(r, g, b) return { r = r, g = g, b = b, getColorRGB32 = function(c) return c end } end
package.loaded["ffi/blitbuffer"] = {
    Color8 = function(v) return hue(v, v, v) end,
    ColorRGB32 = function(r, g, b) return hue(r, g, b) end,
}
package.loaded["device"] = {
    screen = { scaleBySize = function(_, n) return n end },
    hasColorScreen = function() return colour end,
}

local Color = require("ink/ui/cyber/color")
local Skin = require("ink/ui/skin")
local Themes = require("ink/ui/themes")

local checks, failures = 0, 0
local function ok(cond, what)
    checks = checks + 1
    if not cond then failures = failures + 1; print("FAIL: " .. what) end
end
local function use(t) settings = t or {}; Skin.refresh() end

-- Classic until chosen, its functions its own
use()
ok(Skin.id() == "classic" and not Skin.themed(), "Classic is the theme until another is chosen")
package.loaded["test/variant"] = { draw = function() return "cyber" end }
local module = { draw = function() return "classic" end }
Skin.variants(module, "test/variant", { "draw" })
ok(module.draw() == "classic", "Classic runs the module's own function")
use{ [Skin.SETTING] = "cyber" }
ok(module.draw() == "cyber", "Cyber runs its version")
ok(Skin.scheme().id == "neon" and Skin.dark(), "Cyber starts as Neon, dark")
package.loaded["test/restyled"] = { draw = function() return "solar" end }
local shared = { draw = function() return "cyber" end }
Skin.restyle(shared, "test/restyled", { "draw" })
ok(shared.draw() == "cyber" and not Skin.solar(), "Cyber keeps a function Solar has its own of")
use{ [Skin.SETTING] = "solar" }
ok(shared.draw() == "solar" and Skin.solar() and Skin.themed(), "Solar runs its own")
ok(Skin.scheme().id == "garden" and not Skin.dark() and not Skin.mono(), "Solar starts as Garden, light by day, in colour")
use{ [Skin.SETTING] = "solar", night_mode = true }
ok(Skin.dark(), "and dark in KOReader's night mode")
use{ [Skin.SETTING] = "cyber", inkaway_solar_mode = "light", inkaway_solar_scheme = "sepia" }
ok(Skin.dark() and Skin.scheme().id == "neon" and not Skin.dark("solar") and Skin.scheme("solar").id == "sepia",
    "each theme keeps its own choices")

-- Comic, whose own versions are the ones of ink/ui/comic
package.loaded["ink/ui/comic/restyled"] = { draw = function() return "comic" end }
Skin.restyle(shared, "ink/ui/comic/restyled", { "draw" })
use{ [Skin.SETTING] = "solar" }
ok(shared.draw() == "solar" and not Skin.comic(), "Solar keeps its own beside Comic's")
use{ [Skin.SETTING] = "comic" }
ok(shared.draw() == "comic" and Skin.comic() and not Skin.solar() and not Skin.mono(), "Comic runs its own")
ok(Skin.scheme().id == "pop" and not Skin.dark(), "Comic starts as Pop, light by day")
ok(Skin.exact() == "body", "an address is not set in letters that are all capitals")
for _i, role in ipairs({ "pop", "band", "band_tone", "tone", "tint", "cover", "cover_ray", "shade", "edge", "plate" }) do
    for _j, s in ipairs(Themes.SCHEMES.comic) do
        use{ [Skin.SETTING] = "comic", inkaway_comic_scheme = s.id, inkaway_comic_mode = "dark" }
        ok(Skin.get().rgb[role], "Comic, " .. s.id .. " has " .. role)
    end
    use{ [Skin.SETTING] = "comic", inkaway_comic_scheme = "custom" }
    ok(Skin.get().rgb[role], "and so has the reader's own")
end
for _i, s in ipairs(Themes.SCHEMES.comic) do
    for _j, mode in ipairs({ "light", "dark" }) do
        use{ [Skin.SETTING] = "comic", inkaway_comic_scheme = s.id, inkaway_comic_mode = mode }
        local rgb = Skin.get().rgb
        ok(Color.contrast(rgb.band, rgb.ink) >= 4.5, s.id .. " " .. mode .. ": text reads on the header")
        ok(Color.contrast(rgb.pop, rgb.on_plate) >= 4.5, s.id .. " " .. mode .. ": and on a notice")
    end
end
colour = false
use{ [Skin.SETTING] = "comic" }
ok(Skin.scheme().id == "manga", "a grey screen gets Manga")
colour = true

-- the font files the themes name are there
for _i, theme in ipairs({ "solar", "comic" }) do
    local style = require("ink/ui/" .. theme .. "/style")
    for _j, role in ipairs({ "display", "title", "body", "mono" }) do
        for _k, lang in ipairs({ "en", "tr", "ru" }) do
            local name = style.file(role, lang)
            local f = name and io.open("ink/fonts/" .. name, "rb")
            ok(name == nil or f, theme .. ": the font of " .. role .. " in " .. lang .. " is there")
            if f then f:close() end
        end
    end
end

-- black and white: by itself on a grey screen, never when switched off
colour = false
use{ [Skin.SETTING] = "solar" }
ok(Skin.mono(), "Solar is black and white on a grey screen")
for role, c in pairs(Skin.get().rgb) do
    ok((c[1] == 0 or c[1] == 255) and c[1] == c[2] and c[2] == c[3], "black and white: nothing grey in " .. role)
end
use{ [Skin.SETTING] = "solar", [Skin.MONO] = false }
ok(not Skin.mono(), "and in greys when that is switched off")
use{ [Skin.SETTING] = "cyber", [Skin.MONO] = true }
ok(not Skin.mono(), "Cyber has no black and white")
colour = true
use{ [Skin.SETTING] = "solar", [Skin.MONO] = true }
ok(Skin.mono(), "a colour screen can choose it")

-- every theme's schemes, with one of the reader's own colours each
local function schemes()
    local all, i = {}, 0
    for id, list in pairs(Themes.SCHEMES) do
        for _i, s in ipairs(list) do all[#all + 1] = { id, s } end
        all[#all + 1] = { id, Themes.custom(id, { 200, 30, 90 }, { 20, 90, 200 }) }
    end
    return function() i = i + 1; if all[i] then return all[i][1], all[i][2] end end
end

-- every scheme, dark and light, on a colour and a grey screen
for id, s in schemes() do
    for _j, mode in ipairs({ "dark", "light" }) do
        for _k, grey in ipairs({ false, true }) do
            colour = not grey
            use{ [Skin.SETTING] = id, [Skin.key("scheme", id)] = s.id, [Skin.key("mode", id)] = mode, [Skin.MONO] = false }
            local c, name = Skin.get().rgb, id .. " " .. s.id .. " " .. mode .. (grey and " grey" or "")
            for _l, role in ipairs({ "bg", "ink", "muted", "soft", "line", "accent", "accent2" }) do
                ok(c[role] ~= nil, name .. ": has " .. role)
            end
            ok(Color.contrast(c.ink, c.bg) >= 7, name .. ": ink reads on the ground")
            ok(Color.contrast(c.ink, c.soft) >= 4.5, name .. ": ink reads on a tile")
            ok(Color.contrast(c.muted, c.bg) >= 4, name .. ": notes read on the ground")
            ok(Color.contrast(c.on_accent, c.accent) >= 4, name .. ": a label reads on the accent")
            ok(Color.contrast(c.on_accent2, c.accent2) >= 4, name .. ": a label reads on the second accent")
            ok(Color.contrast(c.mark, { 255, 255, 255 }) >= 3, name .. ": a mark shows on paper")
        end
    end
end

-- night mode turns the screen over, so the opposite is painted
colour = true
use{ [Skin.SETTING] = "cyber" }
local day = Skin.c("bg"):getColorRGB32()
use{ [Skin.SETTING] = "cyber", night_mode = true }
local night = Skin.c("bg"):getColorRGB32()
ok(day.r + night.r == 255 and day.g + night.g == 255 and day.b + night.b == 255, "night mode shows the scheme as chosen")

-- the pages other devices see: every colour the pages use, in both sides
local Web, Page = require("ink/ui/cyber/web"), require("ink/share/page")
for id, s in schemes() do
    use{ [Skin.SETTING] = id, [Skin.key("scheme", id)] = s.id }
    local css = Web.css()
    local _s, sides = css:gsub("%-%-acc%-ink:#%x%x%x%x%x%x;", "")
    ok(sides == 3 and not css:find("nil", 1, true), s.id .. ": the web pages have their colours")
end
ok(Page.accentCSS({ css = "x{}" }) == "x{}", "a theme's own CSS is used")
ok(Page.accentCSS(Page.accent({ 1, 2, 3 }, false)):find("#010203", 1, true), "Classic keeps its accent on the web pages")

print(("skin: %d checks, %d failures"):format(checks, failures))
os.exit(failures == 0 and 0 or 1)
