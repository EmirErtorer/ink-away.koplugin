--[[
How Ink Away looks: the choice of theme, light or dark, the theme's colours and
Solar's black and white. They are the first tab of Settings and, from a book,
a sheet of their own. Also what is drawn again when one of them changes.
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
local ToggleRow = require("ink/ui/controls").ToggleRow
local Drawn = require("ink/ui/drawn")
local Kit = require("ink/ui/kit")
local Shapes = require("ink/ui/cyber/shapes")
local Skin = require("ink/ui/skin")
local Theme = require("ink/ui/theme")
local Themes = require("ink/ui/themes")

local Screen = Device.screen
local floor, max = math.floor, math.max
local FIELD = "_appearance"

local function S(px) return Screen:scaleBySize(px) end
local function vspan(px) return VerticalSpan:new{ width = S(px) } end

local NAMES = { classic = _("Classic"), koreader = "KOReader", cyber = _("Cyber"), solar = _("Solar"), comic = _("Comic") }
local SCHEME_NAMES = { mono = _("Mono"), graphite = _("Graphite"), neon = _("Neon"), synthwave = _("Synthwave"),
    bloodline = _("Bloodline"), terminal = _("Terminal"), amber = _("Amber"),
    garden = _("Garden"), peacock = _("Peacock"), rosewood = _("Rosewood"), sepia = _("Sepia"),
    pop = _("Pop"), manga = _("Manga"), newsprint = _("Newsprint"), noir = _("Noir"), villain = _("Villain"),
    bubblegum = _("Bubblegum"), custom = _("Custom") }

local InkAwayView = {}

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

-- Use theme `id` (one of Themes.LIST); `reopen` as above.
function InkAwayView:setTheme(id, reopen)
    if id == Skin.id() then return end
    self:setSetting(Skin.SETTING, id ~= "classic" and id or nil)
    self:lookChanged(reopen)
end

-- Use one of the colour schemes of the theme in use.
function InkAwayView:setScheme(id, reopen)
    self:setSetting(Skin.key("scheme"), id)
    self:lookChanged(reopen)
end

-- Choose colour `which` ("accent" or "accent2") of the reader's own scheme
-- on the colour wheel.
function InkAwayView:chooseSchemeColour(which, title, reopen)
    local key = Skin.key(which)
    self:closeSheet(FIELD)
    self:closeSheet("_settings_dialog")
    UIManager:show(require("ink/ui/colorpicker"):new{
        title = title,
        color = self:getSetting(key) or Themes.CUSTOM[Skin.id()][which],
        on_pick = function(rgb)
            self:setSetting(key, { rgb[1], rgb[2], rgb[3] })
            self:setScheme("custom", reopen)
        end,
    })
end

------------------------------------------------------------------------------
-- The pieces of the sheet
------------------------------------------------------------------------------

-- A window with a toolbar and two buttons in Cyber's shapes and the colours `p`.
local function cyberPicture(bb, x, y, w, h, c, p, d)
    local Sharp, bar, m, u = Shapes.sharp, d.bar, d.m, d.u
    Shapes.fill(bb, x, y, w, h, c(p.bg))
    Sharp.chamfer(bb, x + S(2), y + S(2), bar, bar - S(2), S(5), "r", c(p.accent))
    for i = 1, 4 do Shapes.frame(bb, x + floor(w * (0.16 + 0.19 * i)), y + floor((bar - u) / 2), u, u, S(2), c(p.ink)) end
    Shapes.fill(bb, x, y + bar, w, S(2), c(p.ink))
    Shapes.fill(bb, x + m, y + bar + m, floor(w * 0.34), S(5), c(p.ink))
    Sharp.ticks(bb, x + m + floor(w * 0.4), y + bar + m, w - 2 * m - floor(w * 0.4), S(5), S(6), S(1), c(p.muted))
    Sharp.chamfer(bb, x + m, d.by, floor(w * 0.42), d.bh, S(6), "rl", c(p.accent))
    Sharp.chamferFrame(bb, x + w - m - floor(w * 0.36), d.by, floor(w * 0.36), d.bh, S(6), "rl", S(2), c(p.ink))
end

-- The same in Solar's: leaves for buttons, and a daisy by the title.
local function solarPicture(bb, x, y, w, h, c, p, d)
    local Round = require("ink/ui/solar/shapes")
    local bar, m, u, ink = d.bar, d.m, d.u, c(p.ink)
    Shapes.fill(bb, x, y, w, h, c(p.bg))
    Round.chamfer(bb, x + S(2), y + S(2), bar, bar - S(4), S(6), "tb", c(p.accent))
    for i = 1, 4 do
        Shapes.ring(bb, x + floor(w * (0.16 + 0.19 * i)) + floor(u / 2), y + floor(bar / 2), floor(u / 2), S(2), ink)
    end
    Shapes.fill(bb, x, y + bar, w, S(1), ink)
    local r = max(S(4), floor(h * 0.09))
    local fx, fy = x + m + r, y + bar + m + floor(r * 0.7)
    for i = 0, 5 do
        local a = math.rad(i * 60)
        Shapes.dot(bb, fx + floor(math.cos(a) * r * 0.8 + 0.5), fy + floor(math.sin(a) * r * 0.8 + 0.5), max(2, floor(r * 0.5)), c(p.accent2))
    end
    Shapes.dot(bb, fx, fy, max(2, floor(r * 0.45)), c(p.gold or p.accent))
    local tx = fx + 2 * r
    Shapes.strip(bb, tx, fy - S(2), floor(w * 0.3), S(5), ink)
    Shapes.fill(bb, tx + floor(w * 0.34), fy, max(1, x + w - m - tx - floor(w * 0.34)), S(1), c(p.muted))
    Round.chamfer(bb, x + m, d.by, floor(w * 0.42), d.bh, S(9), "tb", c(p.accent))
    Round.chamferFrame(bb, x + w - m - floor(w * 0.36), d.by, floor(w * 0.36), d.bh, S(9), "tb", S(2), ink)
end

-- The same in Comic's: a masthead with its lettering, a burst, and buttons that
-- throw a shadow.
local function comicPicture(bb, x, y, w, h, c, p, d)
    local Leaning = require("ink/ui/comic/shapes")
    local bar, m, u, ink = d.bar, d.m, d.u, c(p.ink)
    local shade = c(p.shade or p.ink)
    Shapes.fill(bb, x, y, w, h, c(p.bg))
    Shapes.fill(bb, x, y, w, bar, c(p.band))
    Leaning.box(bb, x + S(3), y + S(3), bar, bar - S(6), S(3), S(2), c(p.accent), ink)
    for i = 1, 4 do Shapes.frame(bb, x + floor(w * (0.16 + 0.19 * i)), y + floor((bar - u) / 2), u, u, S(2), ink) end
    Shapes.fill(bb, x, y + bar, w, S(3), ink)
    local lx, ly, lw, lh = x + m, y + bar + S(8), floor(w * 0.4), max(S(8), floor(h * 0.13))
    Leaning.box(bb, lx, ly, lw, lh, S(3), S(1), c(p.pop), c(p.edge or p.ink), S(2), shade)
    -- (dots that shrink away from the name)
    for i = 0, 5 do
        local r = max(1, floor(S(3) * (1 - i / 7) + 0.5))
        local dx = lx + lw + S(9) + i * S(8)
        if dx + r < x + w - S(4) then Leaning.dot(bb, dx, ly + floor(lh / 2), r, c(p.tone)) end
    end
    Leaning.box(bb, x + m, d.by, floor(w * 0.42), d.bh, S(4), S(2), c(p.accent), ink, S(3), shade)
    Leaning.box(bb, x + w - m - floor(w * 0.36), d.by, floor(w * 0.36), d.bh, 0, S(2), c(p.bg), ink, S(3), shade)
end

-- The same in Classic's: round boxes on white, in the reader's accent.
local function classicPicture(bb, x, y, w, h, colour, d)
    local bar, m, u = d.bar, d.m, d.u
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
    round(x + m, d.by, floor(w * 0.42), d.bh, accent)
    round(x + w - m - floor(w * 0.36), d.by, floor(w * 0.36), d.bh, grey)
end

-- The same in KOReader's: one of its windows, plain boxes with thin lines between.
local function koreaderPicture(bb, x, y, w, h, d)
    local white, grey, black = Blitbuffer.COLOR_WHITE, Blitbuffer.Color8(0xAA), Blitbuffer.COLOR_BLACK
    Shapes.fill(bb, x, y, w, h, white)
    Shapes.fill(bb, x + S(3), y + S(2), d.bar, d.bar - S(4), black)
    for i = 1, 4 do Shapes.frame(bb, x + floor(w * (0.16 + 0.19 * i)), y + floor((d.bar - d.u) / 2), d.u, d.u, S(1), black) end
    Shapes.fill(bb, x, y + d.bar, w, S(1), black)
    local bx, by, bw = x + d.m, y + d.bar + floor(d.m * 0.7), w - 2 * d.m
    local bh = y + h - by - floor(d.m * 0.7)
    Shapes.frame(bb, bx, by, bw, bh, S(2), black)
    for i = 0, 2 do
        local ry = by + floor(bh * i / 3)
        if i > 0 then Shapes.fill(bb, bx + S(2), ry, bw - 2 * S(2), S(1), grey) end
        local tw = floor(bw * (i == 1 and 0.3 or 0.44))
        Shapes.fill(bb, bx + floor((bw - tw) / 2), ry + floor(bh / 6) - S(1), tw, S(3), black)
    end
end

-- A small picture of theme `id`: a window with a toolbar and buttons, in the
-- theme's own shapes and the colours it would have.
local function preview(id, chosen)
    local colour = Skin.colourScreen()
    local function c(rgb) return Color.toScreen(Color.parse(rgb), colour) end
    return function(bb, x, y, w, h)
        local themed = Skin.themed()
        local t = S(chosen and 4 or 1)
        local edge = themed and Skin.c(chosen and "ink" or "line") or (chosen and Blitbuffer.COLOR_BLACK or Blitbuffer.Color8(0x99))
        Shapes.frame(bb, x, y, w, h, t, edge)
        local g = S(chosen and 6 or 5)
        x, y, w, h = x + g, y + g, w - 2 * g, h - 2 * g
        local d = { bar = floor(h * 0.24), m = S(9), u = S(8), bh = floor(h * 0.24) }
        d.by = y + h - d.m - d.bh
        if id == "classic" then return classicPicture(bb, x, y, w, h, colour, d) end
        if id == "koreader" then return koreaderPicture(bb, x, y, w, h, d) end
        local s, dark = Skin.scheme(id), Skin.dark(id)
        local p = dark and s.dark or s.light
        if id == "cyber" then return cyberPicture(bb, x, y, w, h, c, p, d) end
        if id == "comic" then return comicPicture(bb, x, y, w, h, c, p, d) end
        if Skin.monochrome() then
            local ink, bg = dark and "#FFFFFF" or "#000000", dark and "#000000" or "#FFFFFF"
            p = { bg = bg, ink = ink, muted = ink, accent = ink, accent2 = ink, gold = bg }
        end
        solarPicture(bb, x, y, w, h, c, p, d)
    end
end

-- The themes side by side, each as its picture with its name under it.
function InkAwayView:themeRow(width, reopen)
    InkAwayView._saved_accent = self:getSetting("inkaway_accent")
    local gap = S(14)
    local n = #Themes.LIST
    local w = floor((width - (n - 1) * gap) / n)
    local h = math.min(floor(w * 0.6), S(112))
    local row = HorizontalGroup:new{ align = "top" }
    for i, id in ipairs(Themes.LIST) do
        local on = id == Skin.id()
        if i > 1 then row[#row + 1] = HorizontalSpan:new{ width = gap } end
        local tile = Kit.Button:new{ text = "", width = w, height = h, bordersize = 0, radius = 0, margin = 0, padding = 0,
            variant = "plain", content = Drawn.box(w, h, preview(id, on)), show_parent = self,
            callback = function() self:setTheme(id, reopen) end }
        if not Skin.themed() then
            local pic = Drawn.box(w, h, preview(id, on))
            pic.fgcolor = Blitbuffer.COLOR_BLACK   -- (KOReader turns a tapped label's colour over)
            self:setButtonLabel(tile, pic)
        end
        local name = self:sheetLabel(NAMES[id], on)
        row[#row + 1] = VerticalGroup:new{ align = "center", Theme.keep(tile), vspan(6), name }
    end
    return row
end

-- The theme's colours: a tile for each scheme, its ground, text and accent
-- as three bands, four in a row (or all five); under them the reader's own two when chosen.
function InkAwayView:schemeRow(width, reopen)
    local list = {}
    for _i, s in ipairs(Themes.SCHEMES[Skin.id()]) do if s.grey or Skin.colourScreen() then list[#list + 1] = s end end
    if Skin.colourScreen() then
        list[#list + 1] = Themes.custom(Skin.id(), self:getSetting(Skin.key("accent")), self:getSetting(Skin.key("accent2")))
    end
    local cols, gap = #list == 5 and 5 or 4, S(10)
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
        local half, start = floor((width - S(12)) / 2), Themes.CUSTOM[Skin.id()]
        local function pick(which, label, rgb)
            return self:paperColourButton(label, half, function() self:chooseSchemeColour(which, label, reopen) end, rgb)
        end
        g[#g + 1] = vspan(12)
        g[#g + 1] = HorizontalGroup:new{ align = "center",
            pick("accent", _("Main colour"), self:getSetting(Skin.key("accent")) or start.accent),
            HorizontalSpan:new{ width = S(12) },
            pick("accent2", _("Second colour"), self:getSetting(Skin.key("accent2")) or start.accent2) }
    end
    return g
end

------------------------------------------------------------------------------
-- The choices together
------------------------------------------------------------------------------

-- Every choice about the look, added one by one with add(widget, space above):
-- the theme, then light, dark or as KOReader's night mode (for Ink Away's own
-- controls, see ink/ui/theme.lua; the page is never changed), then the theme's
-- colours. `reopen` opens the sheet they are on again, `menu` is that sheet.
function InkAwayView:addLookRows(add, width, reopen, menu)
    if Skin.stock() then
        -- (nothing else to choose: light or dark is KOReader's night mode)
        local names = {}
        for i, id in ipairs(Themes.LIST) do names[i] = { id, NAMES[id] } end
        return add(self:labelledRow(_("Theme"), names, Skin.id(), width, function(id) self:setTheme(id, reopen) end), 0)
    end
    local themed = Skin.themed()
    add(self:themeRow(width, reopen), 0)
    add(self:segmentedRow({ { "light", _("Light") }, { "dark", _("Dark") }, { "system", _("System") } },
        themed and Skin.mode() or Theme.mode(), width, function(m)
            self:setSetting(themed and Skin.key("mode") or Theme.SETTING, m)
            self:lookChanged(reopen)
        end), 14)
    add(self:sheetHint(_("Dark turns Ink Away's toolbars and menus dark; the page stays as it is. System follows KOReader's night mode."), width), 6)
    if Skin.solar() then
        add(ToggleRow:new{ label = _("Black and white"), is_on = Skin.mono(), width = width, parent = menu,
            callback = function(on)
                self:setSetting(Skin.MONO, on)
                self:lookChanged(reopen)
            end }, 12)
        -- (on a colour screen it speaks for itself, and the sheet has more on it)
        if not Skin.colourScreen() then add(self:sheetHint(_("Everything in black and white, drawings as ink outlines: clearer on screens without colour, with less ghosting."), width), 4) end
    end
    if themed and not Skin.mono() then add(self:schemeRow(width, reopen), 14) end
    if not themed and self:colorScreen() then
        add(self:sheetLabel(_("Theme Color"), true), 14)
        add(self:accentRow(width), 6)
    end
end

------------------------------------------------------------------------------
-- The sheet
------------------------------------------------------------------------------

function InkAwayView:openAppearance()
    self:closeSheet("_settings_dialog")
    self:closeSheet(FIELD)
    local content_w = self:sheetWidth()
    self:showSheet(FIELD, function(menu)
        local g = VerticalGroup:new{ align = "left",
            self:sheetTitle(_("Theme"), content_w, _("Done"), function() self:closeSheet(FIELD) end), vspan(14) }
        self:addLookRows(function(w, space)
            if space > 0 then g[#g + 1] = vspan(space) end
            g[#g + 1] = w
        end, content_w, self.openAppearance, menu)
        return g
    end)
end

return InkAwayView
