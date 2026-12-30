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
ok(Skin.id() == "classic" and not Skin.cyber(), "Classic is the theme until another is chosen")
package.loaded["test/variant"] = { draw = function() return "cyber" end }
local module = { draw = function() return "classic" end }
Skin.variants(module, "test/variant", { "draw" })
ok(module.draw() == "classic", "Classic runs the module's own function")
use{ [Skin.SETTING] = "cyber" }
ok(module.draw() == "cyber", "Cyber runs its version")
ok(Skin.scheme().id == "neon" and Skin.dark(), "Cyber starts as Neon, dark")

-- every scheme, dark and light, on a colour and a grey screen
for _i, s in ipairs(Themes.SCHEMES) do
    for _j, mode in ipairs({ "dark", "light" }) do
        for _k, grey in ipairs({ false, true }) do
            colour = not grey
            use{ [Skin.SETTING] = "cyber", [Skin.SCHEME] = s.id, [Skin.MODE] = mode }
            local c, name = Skin.get().rgb, s.id .. " " .. mode .. (grey and " grey" or "")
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
for _i, s in ipairs(Themes.SCHEMES) do
    use{ [Skin.SETTING] = "cyber", [Skin.SCHEME] = s.id }
    local css = Web.css()
    local _s, sides = css:gsub("%-%-acc%-ink:#%x%x%x%x%x%x;", "")
    ok(sides == 3 and not css:find("nil", 1, true), s.id .. ": the web pages have their colours")
end
ok(Page.accentCSS({ css = "x{}" }) == "x{}", "a theme's own CSS is used")
ok(Page.accentCSS(Page.accent({ 1, 2, 3 }, false)):find("#010203", 1, true), "Classic keeps its accent on the web pages")

print(("skin: %d checks, %d failures"):format(checks, failures))
os.exit(failures == 0 and 0 or 1)
