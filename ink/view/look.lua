--[[
How Ink Away looks: the Appearance sheet (the theme, light or dark, and the
Cyber theme's colours), and what is drawn again when one of them changes.
Part of InkAwayView (see ink/view.lua).
]]

local Device = require("device")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local Blitbuffer = require("ffi/blitbuffer")
local _ = require("ink/l10n")
local Accent = require("ink/accent")
local Color = require("ink/ui/cyber/color")
local Kit = require("ink/ui/kit")
local Shapes = require("ink/ui/cyber/shapes")
local Skin = require("ink/ui/skin")
local Theme = require("ink/ui/theme")
local Themes = require("ink/ui/themes")

local Screen = Device.screen
local floor = math.floor
local FIELD = "_appearance"

local function S(px) return Screen:scaleBySize(px) end
local function vspan(px) return VerticalSpan:new{ width = S(px) } end

local NAMES = { classic = _("Classic"), cyber = _("Cyber") }
local SCHEME_NAMES = { mono = _("Mono"), graphite = _("Graphite"), neon = _("Neon"), synthwave = _("Synthwave"),
    bloodline = _("Bloodline"), terminal = _("Terminal"), amber = _("Amber"), custom = _("Custom") }

local InkAwayView = {}

-- A picture w x h painted by draw(bb, x, y, w, h).
local function picture(w, h, draw) return require("ink/ui/cyber/sheets").drawn(w, h, draw) end

------------------------------------------------------------------------------
-- Changing it
------------------------------------------------------------------------------

-- Draw everything again in the look the settings now hold, and come back to the
-- sheet it was changed on: `reopen` opens it.
function InkAwayView:lookChanged(reopen)
    Accent.free()
    Accent.apply(self:getSetting("inkaway_accent"), self:colorScreen())
    self:dropAccentWidgets()
    for f in pairs(self._sheet_fields or {}) do self:closeSheet(f) end
    self:relayout()
    self._paint_all = true
    UIManager:setDirty("all", "full")
    if reopen then reopen(self) end
end

-- Use theme `id` ("classic" or "cyber").
function InkAwayView:setTheme(id)
    if id == Skin.id() then return end
    self:setSetting(Skin.SETTING, id ~= "classic" and id or nil)
    self:lookChanged(self.openAppearance)
end

-- Use one of the Cyber theme's colour schemes; `reopen` as above.
function InkAwayView:setScheme(id, reopen)
    self:setSetting(Skin.SCHEME, id)
    self:lookChanged(reopen)
end

-- Choose colour `which` (Skin.ACCENT or Skin.ACCENT2) of the reader's own scheme
-- on the colour wheel.
function InkAwayView:chooseSchemeColour(which, title, reopen)
    local first = which == Skin.ACCENT
    self:closeSheet(FIELD)
    self:closeSheet("_settings_dialog")
    UIManager:show(require("ink/ui/colorpicker"):new{
        title = title,
        color = self:getSetting(which) or (first and Themes.CUSTOM_ACCENT or Themes.CUSTOM_ACCENT2),
        on_pick = function(rgb)
            self:setSetting(which, { rgb[1], rgb[2], rgb[3] })
            self:setScheme("custom", reopen)
        end,
    })
end

------------------------------------------------------------------------------
-- The pieces of the sheet
------------------------------------------------------------------------------

-- A small picture of theme `id`: a window with a toolbar and a button, in the
-- theme's own shapes and the colours it would have.
local function preview(id, chosen)
    local colour = Skin.colourScreen()
    local function c(rgb) return Color.toScreen(Color.parse(rgb), colour) end
    return function(bb, x, y, w, h)
        local cyber = Skin.cyber()
        local t = S(chosen and 4 or 1)
        local edge = cyber and Skin.c(chosen and "ink" or "line") or (chosen and Blitbuffer.COLOR_BLACK or Blitbuffer.Color8(0x99))
        Shapes.frame(bb, x, y, w, h, t, edge)
        local g = S(chosen and 6 or 5)
        x, y, w, h = x + g, y + g, w - 2 * g, h - 2 * g
        local bar, m, u = floor(h * 0.24), S(9), S(8)
        local by, bh = y + h - m - floor(h * 0.24), floor(h * 0.24)
        if id == "cyber" then
            local s = Skin.scheme()
            local p = Skin.dark() and s.dark or s.light
            Shapes.fill(bb, x, y, w, h, c(p.bg))
            Shapes.chamfer(bb, x + S(2), y + S(2), bar, bar - S(2), S(5), "r", c(p.accent))
            for i = 1, 4 do Shapes.frame(bb, x + floor(w * (0.16 + 0.19 * i)), y + floor((bar - u) / 2), u, u, S(2), c(p.ink)) end
            Shapes.fill(bb, x, y + bar, w, S(2), c(p.ink))
            Shapes.fill(bb, x + m, y + bar + m, floor(w * 0.34), S(5), c(p.ink))
            Shapes.ticks(bb, x + m + floor(w * 0.4), y + bar + m, w - 2 * m - floor(w * 0.4), S(5), S(6), S(1), c(p.muted))
            Shapes.chamfer(bb, x + m, by, floor(w * 0.42), bh, S(6), "rl", c(p.accent))
            Shapes.chamferFrame(bb, x + w - m - floor(w * 0.36), by, floor(w * 0.36), bh, S(6), "rl", S(2), c(p.ink))
            return
        end
        local a = colour and (InkAwayView._saved_accent or Accent.SIGNATURE) or { 0, 0, 0 }
        local white, grey, black = Blitbuffer.COLOR_WHITE, Blitbuffer.Color8(0xDD), Blitbuffer.COLOR_BLACK
        local accent = Color.toScreen(a, colour)
        -- (a rounded box in any colour, from rectangles)
        local function round(rx, ry, rw, rh, col)
            local r = floor(math.min(rw, rh) / 2)
            for i = 0, r - 1 do
                local inset = floor(r - math.sqrt(r * r - (r - i - 0.5) ^ 2) + 0.5)
                Shapes.fill(bb, rx + inset, ry + i, rw - 2 * inset, 1, col)
                Shapes.fill(bb, rx + inset, ry + rh - 1 - i, rw - 2 * inset, 1, col)
            end
            Shapes.fill(bb, rx, ry + r, rw, rh - 2 * r, col)
        end
        Shapes.fill(bb, x, y, w, h, white)
        round(x + S(3), y + S(3), bar, bar - S(5), accent)
        for i = 1, 4 do round(x + floor(w * (0.16 + 0.19 * i)), y + floor((bar - u) / 2), u, u, black) end
        Shapes.fill(bb, x, y + bar, w, S(1), grey)
        round(x + m, y + bar + m, floor(w * 0.44), S(5), black)
        round(x + m, by, floor(w * 0.42), bh, accent)
        round(x + w - m - floor(w * 0.36), by, floor(w * 0.36), bh, grey)
    end
end

-- The themes side by side, each as its picture with its name under it.
function InkAwayView:themeRow(width)
    InkAwayView._saved_accent = self:getSetting("inkaway_accent")
    local gap = S(14)
    local n = #Themes.LIST
    local w = floor((width - (n - 1) * gap) / n)
    local h = math.min(floor(w * 0.5), S(112))
    local row = HorizontalGroup:new{ align = "top" }
    for i, id in ipairs(Themes.LIST) do
        local on = id == Skin.id()
        if i > 1 then row[#row + 1] = HorizontalSpan:new{ width = gap } end
        local tile = Kit.Button:new{ text = "", width = w, height = h, bordersize = 0, radius = 0, margin = 0, padding = 0,
            variant = "plain", content = picture(w, h, preview(id, on)), show_parent = self,
            callback = function() self:setTheme(id) end }
        if not Skin.cyber() then self:setButtonLabel(tile, picture(w, h, preview(id, on))) end
        local name = self:sheetLabel(NAMES[id], on)
        row[#row + 1] = VerticalGroup:new{ align = "center", Theme.keep(tile), vspan(6), name }
    end
    return row
end

-- The Cyber theme's colours: a tile for each scheme, its ground, text and accent
-- as three bands, four in a row; under them the reader's own two when chosen.
function InkAwayView:schemeRow(width, reopen)
    local list = {}
    for _i, s in ipairs(Themes.SCHEMES) do if s.grey or Skin.colourScreen() then list[#list + 1] = s end end
    if Skin.colourScreen() then
        list[#list + 1] = Themes.custom(self:getSetting(Skin.ACCENT), self:getSetting(Skin.ACCENT2))
    end
    local cols, gap = 4, S(10)
    local w, h = floor((width - (cols - 1) * gap) / cols), S(40)
    local current = Skin.scheme().id
    local g, row = VerticalGroup:new{ align = "left" }, nil
    for i, s in ipairs(list) do
        if (i - 1) % cols == 0 then
            if row then g[#g + 1] = row; g[#g + 1] = vspan(10) end
            row = HorizontalGroup:new{ align = "top" }
        else
            row[#row + 1] = HorizontalSpan:new{ width = gap }
        end
        local p, on = Skin.dark() and s.dark or s.light, s.id == current
        local function show(c) return Skin.show(Color.parse(c)) end
        local tile = Kit.Button:new{ text = "", variant = "plain", width = w, height = h, show_parent = self,
            callback = function() if not on then self:setScheme(s.id, reopen) end end,
            paint = function(bb, x, y)
                local cut, m = Skin.size("cut_small"), S(on and 5 or 0)
                local tx, ty, tw, th = x + m, y + m, w - 2 * m, h - 2 * m
                local a, b = floor(tw * 0.5), floor(tw * 0.25)
                Shapes.fill(bb, tx, ty, a, th, show(p.bg))
                Shapes.fill(bb, tx + a, ty, b, th, show(p.ink))
                Shapes.fill(bb, tx + a + b, ty, tw - a - b, th, show(p.accent))
                Shapes.cutCorners(bb, tx, ty, tw, th, cut, "r", Skin.c("bg"))
                Shapes.chamferFrame(bb, x, y, w, h, on and S(11) or cut, "r", S(on and 3 or 1), Skin.c(on and "ink" or "line"))
            end }
        row[#row + 1] = VerticalGroup:new{ align = "center", tile, vspan(4),
            Kit.TextWidget:new{ text = SCHEME_NAMES[s.id], kind = "label", size = 12, color = on and "ink" or "muted", max_width = w } }
    end
    g[#g + 1] = row
    if current == "custom" then
        local half = floor((width - S(12)) / 2)
        local function pick(which, label, rgb)
            return self:paperColourButton(label, half, function() self:chooseSchemeColour(which, label, reopen) end, rgb)
        end
        g[#g + 1] = vspan(12)
        g[#g + 1] = HorizontalGroup:new{ align = "center",
            pick(Skin.ACCENT, _("Main colour"), self:getSetting(Skin.ACCENT) or Themes.CUSTOM_ACCENT),
            HorizontalSpan:new{ width = S(12) },
            pick(Skin.ACCENT2, _("Second colour"), self:getSetting(Skin.ACCENT2) or Themes.CUSTOM_ACCENT2) }
    end
    return g
end

-- The colours of the theme in use: Classic's accent, or Cyber's schemes.
function InkAwayView:themeColourRow(width, reopen)
    if Skin.cyber() then return self:schemeRow(width, reopen) end
    return self:accentRow(width)
end

------------------------------------------------------------------------------
-- The sheet
------------------------------------------------------------------------------

-- The theme, then light, dark or as KOReader's night mode, for Ink Away's own
-- controls (see ink/ui/theme.lua). The page is never changed.
function InkAwayView:openAppearance()
    self:closeSheet("_settings_dialog")
    self:closeSheet(FIELD)
    local content_w = self:sheetWidth()
    self:showSheet(FIELD, function()
        local g = VerticalGroup:new{ align = "left",
            self:sheetTitle(_("Appearance"), content_w, _("Done"), function() self:closeSheet(FIELD) end) }
        local function add(w, space) g[#g + 1] = vspan(space); g[#g + 1] = w end
        add(self:themeRow(content_w), 14)
        add(self:segmentedRow({ { "light", _("Light") }, { "dark", _("Dark") }, { "system", _("System") } },
            Skin.cyber() and Skin.mode() or Theme.mode(), content_w, function(m)
                self:setSetting(Skin.cyber() and Skin.MODE or Theme.SETTING, m)
                self:lookChanged(self.openAppearance)
            end), 16)
        add(self:sheetHint(_("Dark turns Ink Away's toolbars and menus dark; the page stays as it is. System follows KOReader's night mode."), content_w), 6)
        if Skin.cyber() then add(self:schemeRow(content_w, self.openAppearance), 14) end
        return g
    end)
end

return InkAwayView
