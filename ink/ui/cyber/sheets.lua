--[[
The Cyber theme's sheet pieces: what ink/view/sheetkit.lua builds its sheets
from (title row, buttons, tiles, rows of choices, tabs, swatches, brush samples),
in CyberUI's shapes; the ones Solar and Comic have their own of are in
ink/ui/solar/sheets.lua and ink/ui/comic/sheets.lua.
Each takes the same arguments as the classic function of the same name, which
hands over to it while a theme is on (Skin.variants).
]]

local Blitbuffer = require("ffi/blitbuffer")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device = require("device")
local Geom = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local _ = require("ink/l10n")
local Color = require("ink/ui/cyber/color")
local Drawn = require("ink/ui/drawn")
local Icons = require("ink/ui/cyber/icons")
local Paint = require("ink/paint")
local Raster = require("ink/raster")
local Shapes = require("ink/ui/cyber/shapes")
local Skin = require("ink/ui/skin")
local Text = require("ink/ui/cyber/text")
local Widgets = require("ink/ui/cyber/widgets")

local floor, max, min = math.floor, math.max, math.min
local S = Skin.px
local Line, Icon, button = Widgets.Line, Widgets.Icon, Widgets.button

local Sheets = {}

local function hspan(w) return HorizontalSpan:new{ width = w } end
local function vspan(px) return VerticalSpan:new{ width = S(px) } end

-- A box of w x h that paints itself with fn(bb, x, y, w, h).
Sheets.drawn = Drawn.box

------------------------------------------------------------------------------
-- Title and text
------------------------------------------------------------------------------

-- Ruler ticks filling what is left of a title row, w wide.
function Sheets.ruler(w, h)
    return Sheets.drawn(w, h, function(bb, x, y)
        local pad, th = S(10), S(8)
        if w > S(44) then
            Shapes.ticks(bb, x + pad, y + floor((h - th) / 2), w - 2 * pad, th, S(12), Skin.size("hair"), Skin.c("muted"))
        end
    end)
end

-- The title as it is painted, from its line of text.
function Sheets.titleLine(line) return line end

-- What stands before a sheet's title where there is room for it: nothing here, a
-- small plant in Solar, a burst in Comic.
function Sheets.titleMark(_title, _room, _h) return nil end

-- The title, ruler ticks, the extra buttons and the main one in the accent.
function Sheets.sheetTitle(self, title, content_w, pill_label, pill_cb, title_size, extra)
    local h, gap = S(36), S(6)
    local right, right_w = {}, 0
    local function add(b, w)
        if #right > 0 then right[#right + 1] = hspan(gap); right_w = right_w + gap end
        right[#right + 1] = b; right_w = right_w + w
    end
    for _i, e in ipairs(extra and (extra[1] and extra or { extra }) or {}) do
        if e.icon then
            add(button{ variant = "icon", width = h, height = h, callback = e.cb, show_parent = self,
                content = Icon:new{ name = e.icon, size = S(20) } }, h)
        else
            local label = Line:new{ text = e.label or "", kind = "label" }
            local w = label:getWidth() + S(24)
            add(button{ variant = "chip", width = w, height = h, callback = e.cb, show_parent = self, content = label }, w)
        end
    end
    local label = Line:new{ text = pill_label or _("Done"), kind = "label", color = "on_accent", max_width = floor(content_w * 0.4) }
    local pw = max(S(72), label:getWidth() + S(28))
    add(button{ variant = "primary", cut = S(9), width = pw, height = h, callback = pill_cb, show_parent = self,
        content = label }, pw)
    local tw = Sheets.titleLine(Line:new{ text = title, kind = "display", size = title_size and title_size + 1 or 23,
        max_width = content_w - right_w - S(10) })
    local mark = Sheets.titleMark(title, content_w - right_w - tw:getWidth(), h)
    local mid = max(S(6), content_w - right_w - tw:getWidth() - (mark and mark:getSize().w or 0))
    local row = HorizontalGroup:new{ align = "center", tw, Sheets.ruler(mid, h) }
    if mark then table.insert(row, 1, mark) end
    for _i, w in ipairs(right) do row[#row + 1] = w end
    return row
end

-- A section's name, or a note under a control.
function Sheets.sheetLabel(_self, text, bold)
    if bold then return Line:new{ text = text, kind = "label", size = 13, color = "ink" } end
    return Line:new{ text = text, kind = "small", color = "muted" }
end

function Sheets.sheetHint(_self, text, width, size)
    return Widgets.textBox{ text = text, width = width, kind = "small", size = (size or 13), color = "muted" }
end

------------------------------------------------------------------------------
-- Icons and buttons
------------------------------------------------------------------------------

function Sheets.tileIcon(_self, name, size, sel)
    return Icon:new{ name = name, size = size, color = sel and "on_accent" or "ink", accent = not sel and "accent" or nil }
end

-- A button in the accent with `content` on it.
function Sheets.accentButton(self, w, h, _radius, content, cb, hold_cb)
    return button{ variant = "primary", width = w, height = h, content = content, callback = cb, hold_callback = hold_cb,
        show_parent = self }
end

function Sheets.makeTile(self, name, w, h, size, sel, cb, label, sublabel, hold_cb)
    local role = sel and "on_accent" or "ink"
    local iw = Icon:new{ name = name, size = size, color = role, accent = not sel and "accent" or nil }
    local content = iw
    if label then
        content = VerticalGroup:new{ align = "center", iw, vspan(5),
            Line:new{ text = label, kind = "label", size = 13, color = role, max_width = w - S(10) } }
        if sublabel then
            table.insert(content, vspan(2))
            table.insert(content, Line:new{ text = sublabel, kind = "small", size = 11, color = sel and "on_accent" or "muted",
                max_width = w - S(10) })
        end
    end
    return button{ variant = sel and "chip_on" or "soft", width = w, height = h, content = content, callback = cb,
        hold_callback = hold_cb, show_parent = self }
end

-- A main choice: its icon on a square of the accent, the name over a note.
function Sheets.actionTile(self, icon, title, note, w, cb, hold_cb, glyph, style)
    local small, quiet = style == "compact" or style == "quiet", style == "quiet"
    local h, sq, pad = S(small and 54 or 70), S(small and 54 or 70), S(small and 12 or 16)
    local isz, gsz = S(small and 24 or 32), S(small and 22 or 28)
    local gw = glyph and Icon:new{ name = glyph, size = gsz, color = "muted", accent = "accent" }
    local room = w - sq - 2 * pad - (gw and gsz + pad or 0)
    local texts = VerticalGroup:new{ align = "left",
        Line:new{ text = title, kind = "title", size = small and 16 or 19, max_width = room }, vspan(small and 1 or 3),
        Line:new{ text = note, kind = "small", size = small and 12 or 13, color = "muted", max_width = room, shrink = true } }
    local used = sq + pad + texts:getSize().w + (gw and gsz + pad or 0)
    local row = HorizontalGroup:new{ align = "center",
        CenterContainer:new{ dimen = Geom:new{ w = sq, h = h },
            Icon:new{ name = icon, size = isz, color = quiet and "ink" or "on_accent", accent = quiet and "accent" or nil } },
        hspan(pad), texts, hspan(max(0, w - used)) }
    if gw then row[#row + 1] = gw; row[#row + 1] = hspan(pad) end
    local cut = Skin.size(small and "cut_small" or "cut")
    return button{ variant = "secondary", corners = "rl", cut = cut, width = w, height = h, content = row, callback = cb,
        hold_callback = hold_cb, show_parent = self,
        paint = function(bb, x, y, _w, hh)
            Shapes.chamfer(bb, x, y, sq, hh, cut, "l", Skin.c(quiet and "soft" or "accent"))
            Shapes.chamferFrame(bb, x, y, w, hh, cut, "rl", Skin.size("stroke"), Skin.c("ink"))
        end }
end

-- A button for one action: quiet by default, the accent when `dark`.
function Sheets.actionButton(self, label, w, cb, dark, size, icon, variant)
    local small = size == "small"
    local h = S(small and 38 or size and 50 or 44)
    variant = variant or (dark and "primary" or "soft")
    local role = Widgets.textRole(variant)
    local isz, igap = S(small and 17 or 19), S(8)
    local arrow = label == "\u{2039}" and "back" or label == "\u{203A}" and "forward"   -- (a pager's)
    if arrow then
        return button{ variant = "icon", width = w, height = h, callback = cb, show_parent = self,
            content = Icon:new{ name = arrow, size = S(20) } }
    end
    -- (an arrow written at either end of a label is drawn as an icon there)
    local tail
    label = label:gsub("^\u{2039} ", function() icon = "back"; return "" end)
    label = label:gsub("%s+\u{203A}$", function() tail = "forward"; return "" end)
    label = label:gsub("^\u{1F50D}%s+", function() icon = "search"; return "" end)
    icon = tail or icon
    local iw = icon and Icon:new{ name = icon, size = isz, color = role, accent = role == "ink" and "accent" or nil }
    local text = Line:new{ text = label, kind = "label", size = small and 13 or (size and 17 or 14), color = role,
        max_width = w - S(16) - (iw and isz + igap or 0) }
    text.fgcolor = Skin.c(role)
    local content = iw and HorizontalGroup:new{ align = "center", iw, hspan(igap), text } or text
    if tail then content = HorizontalGroup:new{ align = "center", text, hspan(igap), iw } end
    return button{ variant = variant, cut = variant == "primary" and S(9) or nil, width = w, height = h, content = content,
        text = "", callback = cb, show_parent = self }
end

-- A row to open something from a list, a hairline under it: the icon, the name
-- as it was given, the notes.
function Sheets.listRow(self, icon, title, notes, w, cb, hold_cb)
    local pad, isz = S(12), S(24)
    local tw = w - 3 * pad - isz
    local texts = VerticalGroup:new{ align = "left", Line:new{ text = title, kind = "heading", max_width = tw } }
    for _i, note in ipairs(notes or {}) do
        table.insert(texts, VerticalSpan:new{ width = S(1) })
        table.insert(texts, Line:new{ text = note, kind = "small", size = 12, color = "muted", max_width = tw, shrink = false })
    end
    local iw = icon and Icon:new{ name = icon, size = isz, accent = "accent" } or hspan(isz)
    local row = HorizontalGroup:new{ align = "center", hspan(pad), iw, hspan(pad), texts,
        hspan(max(0, w - (2 * pad + isz + texts:getSize().w))) }
    return button{ variant = "soft", width = w, height = max(S(50), texts:getSize().h + S(16)), content = row, callback = cb,
        hold_callback = hold_cb, show_parent = self,
        paint = Sheets.rowMark }
end

-- What marks a row of a list at its left edge.
function Sheets.rowMark(bb, x, y, _w, h) Shapes.fill(bb, x, y, S(3), h, Skin.c("accent")) end

-- A row that opens more of its kind: an icon, its name, and an arrow at the end
-- (none for one that acts at once: `act`).
function Sheets.navRow(self, icon, label, w, cb, act)
    local pad, isz = S(12), S(20)
    local aw = act and 0 or S(16)
    local text = Line:new{ text = label, kind = "heading", size = 16, max_width = w - 4 * pad - isz - aw }
    local row = HorizontalGroup:new{ align = "center", hspan(pad), Icon:new{ name = icon, size = isz, accent = "accent" },
        hspan(pad), text, hspan(max(0, w - 3 * pad - isz - text:getSize().w - aw)) }
    if not act then table.insert(row, Icon:new{ name = "forward", size = aw }) end
    table.insert(row, hspan(pad))
    return button{ variant = "soft", width = w, height = S(44), content = row, callback = cb, show_parent = self }
end

------------------------------------------------------------------------------
-- Rows of choices
------------------------------------------------------------------------------

-- The frame round a row of cells, `h` tall.
function Sheets.rowFrame(row, _h)
    return Widgets.Frame:new{ bordersize = Skin.size("stroke"), padding = 0, margin = 0, line = "ink", row }
end

-- Cells side by side in one frame, the chosen one filled. `cells` holds
-- { content(role), on, cb, hold }; `h` is the row's height.
local function frameRow(self, cells, width, h)
    local chosen = Widgets.textRole("seg_on")
    local n, stroke = #cells, Skin.size("stroke")
    local inner = width - 2 * stroke
    local cw = floor(inner / n)
    local row = HorizontalGroup:new{ align = "center", allow_mirroring = false }
    for i, c in ipairs(cells) do
        local w = i == n and inner - cw * (n - 1) or cw
        row[#row + 1] = button{ variant = c.on and "seg_on" or "seg", width = w, height = h - 2 * stroke,
            content = c.content(c.on and chosen or "ink", w), callback = c.cb, hold_callback = c.hold, show_parent = self }
    end
    return Sheets.rowFrame(row, h)
end

function Sheets.segmentedRow(self, options, current, width, onpick)
    local cells = {}
    for i, o in ipairs(options) do
        cells[i] = { on = current == o[1], cb = function() onpick(o[1]) end,
            content = function(role, w)
                return Line:new{ text = o[2], kind = "label", size = 13, color = role, max_width = w - S(6) }
            end }
    end
    return frameRow(self, cells, width, S(40))
end

-- The sheet's tabs: icon and name, the open one filled with the accent.
function Sheets.tabBar(self, tabs, current, width, onpick)
    local n, h, stroke = #tabs, S(44), Skin.size("stroke")
    local cw = floor(width / n)
    local row = HorizontalGroup:new{ align = "center" }
    for i, t in ipairs(tabs) do
        local on = t[1] == current
        local w = i == n and width - cw * (n - 1) or cw
        local role = on and "on_accent" or "ink"
        local isz = S(19)
        local text = Line:new{ text = t[2], kind = "label", size = 14, color = role, max_width = w - S(12) - (t[3] and isz + S(6) or 0) }
        local label = t[3] and HorizontalGroup:new{ align = "center",
            Icon:new{ name = t[3], size = isz, color = role, accent = not on and "accent" or nil }, hspan(S(6)), text } or text
        row[#row + 1] = button{ variant = on and "chip_on" or "plain", corners = "r", width = w, height = h, content = label,
            show_parent = self, callback = function() if not on then onpick(t[1]) end end }
    end
    return VerticalGroup:new{ align = "left", row,
        Sheets.drawn(width, stroke, function(bb, x, y, w, hh) Shapes.fill(bb, x, y, w, hh, Skin.c("ink")) end) }
end

function Sheets.labelledRow(self, label, options, current, width, onpick)
    local lw = floor(width * 0.42)
    local text = Line:new{ text = label, kind = "heading", size = 15, max_width = lw - S(10), shrink = true }
    return HorizontalGroup:new{ align = "center", text, hspan(lw - text:getWidth()),
        Sheets.segmentedRow(self, options, current, width - lw, onpick) }
end

-- "SECTOR 01 / 04" between two square arrow buttons.
function Sheets.pagerRow(self, page, pages, w, _gap, on_turn)
    require("ink/ui/iconmenu").pager(on_turn)
    local side = S(44)
    local function arrow(name, d, on)
        return button{ variant = on and "icon_on" or "icon", width = side, height = side, show_parent = self,
            content = Icon:new{ name = name, size = S(20), color = on and "on_ink" or "ink" }, callback = function() on_turn(d) end }
    end
    local mid = w - 2 * side
    return HorizontalGroup:new{ align = "center", arrow("back", -1, false),
        CenterContainer:new{ dimen = Geom:new{ w = mid, h = side },
            Sheets.pageMark(page + 1, pages, mid - S(8)) },
        arrow("forward", 1, page + 1 < pages) }
end

-- What stands between the arrows of a paged list, at most w wide.
function Sheets.pageMark(page, pages, w)
    return Line:new{ text = Sheets.sector(page, pages), kind = "mono", max_width = w }
end

-- "SECTOR 02 / 05": where a paged list is.
function Sheets.sector(page, pages)
    return Text.shown(Text.spec("mono", 14, true), string.format(_("Sector %02d / %02d"), page, pages))
end

-- The outline a shape is drawn with: its name, then a cell for each kind.
function Sheets.outlinePicker(self, current, width, onpick)
    local Shape = require("ink/shapes")
    local label = Line:new{ text = _("Outline"), kind = "body", size = 17 }
    local kinds = { "solid" }
    for _i, d in ipairs(Shape.DASHES) do kinds[#kinds + 1] = d end
    local cells, lw = {}, max(2, S(3))
    for i, kind in ipairs(kinds) do
        cells[i] = { on = kind == current, cb = function() onpick(kind) end, content = function(role, w)
            local bw, bh = max(8, w - 2 * S(12)), lw + 4
            return Sheets.drawn(bw, bh, function(bb, x, y)
                local c = Skin.c(role)
                Shape.render({ kind = "shape", shape = "line", width = lw, dash = kind ~= "solid" and kind or nil,
                    pts = { lw, bh / 2, bw - lw, bh / 2 } }, function(px, py, len)
                        if py < 0 or py >= bh then return end
                        if px < 0 then len, px = len + px, 0 end
                        if px + len > bw then len = bw - px end
                        if len > 0 then Shapes.fill(bb, x + px, y + py, len, 1, c) end
                    end)
            end)
        end }
    end
    local gap = S(14)
    local row = frameRow(self, cells, width - label:getWidth() - gap, S(44))
    for i, kind in ipairs(kinds) do row[1][i].outline_kind = kind end   -- (for whoever looks for it)
    return HorizontalGroup:new{ align = "center", label, hspan(gap), row }
end

------------------------------------------------------------------------------
-- Colours, papers and brushes
------------------------------------------------------------------------------

-- A tile that is the colour it gives.
function Sheets.colourTileButton(self, rgb, w, h, _radius, cb, hold_cb)
    return button{ variant = "plain", width = w, height = h, callback = cb, hold_callback = hold_cb, show_parent = self,
        paint = function(bb, x, y) Sheets.colourBox(bb, x, y, w, h, Skin.show(rgb)) end }
end

-- A box of a colour the reader can choose.
function Sheets.colourBox(bb, x, y, w, h, c) Shapes.fill(bb, x, y, w, h, c) end

-- Paint a swatch's edge: a hairline, or for the chosen one a thick frame with a
-- gap and its corner marked in the accent.
function Sheets.swatchEdge(bb, x, y, w, h, selected)
    if selected then
        Shapes.frame(bb, x, y, w, h, S(3), Skin.c("ink"))
        local k = S(11)
        Shapes.fill(bb, x + w - k, y + h - k, k, k, Skin.c("bg"))
        Shapes.fill(bb, x + w - k + S(2), y + h - k + S(2), k - S(2), k - S(2), Skin.c("accent"))
    else
        Shapes.frame(bb, x + S(3), y + S(3), w - 2 * S(3), h - 2 * S(3), Skin.size("hair"), Skin.c("ink"))
    end
end

function Sheets.swatchTile(self, rgb, selected, w, cb, hold_cb, h)
    h = h or w
    local fill = Skin.show(rgb)
    return button{ variant = "plain", width = w, height = h, callback = cb, hold_callback = hold_cb, show_parent = self,
        paint = function(bb, x, y)
            local m = selected and S(5) or S(3)
            Sheets.colourBox(bb, x + m, y + m, w - 2 * m, h - 2 * m, fill)
            Sheets.swatchEdge(bb, x, y, w, h, selected)
        end }
end

-- One row of swatches for KOReader's button dialog.
function Sheets.swatchRowFor(self, entries, current, onpick)
    local w = floor(min(self.screen_w, self.screen_h) * 0.9 / 6)
    local row = {}
    for i, e in ipairs(entries) do
        row[i] = { text = "", background = Skin.show(e.rgb), width = w, radius = 0,
            bordersize = Color.contrast(e.rgb, current or { 0, 0, 0 }) == 1 and S(3) or S(1), callback = function() onpick(e.rgb) end }
    end
    return row
end

-- The way to the colour wheel: the wheel itself in a swatch's box.
function Sheets.wheelTile(self, w, h, cb)
    local d = min(w, h) - S(14)
    local cache = self._wave_cache or {}
    self._wave_cache = cache
    local id = table.concat({ "wheel", d, Skin.get().key, Device.screen.bb:getType() }, "|")
    if not cache[id] then
        local bb = Blitbuffer.new(d, d, Device.screen.bb:getType())
        require("ink/ui/colorpicker").paintWheel(bb, d, Skin.show(Skin.get().rgb.bg))
        if Skin.get().night then bb:invertRect(0, 0, d, d) end
        cache[id] = { bb = bb }
    end
    local wheel = cache[id].bb
    return button{ variant = "plain", width = w, height = h, callback = cb, show_parent = self,
        paint = function(bb, x, y)
            bb:blitFrom(wheel, x + floor((w - d) / 2), y + floor((h - d) / 2), 0, 0, d, d)
            Sheets.swatchEdge(bb, x, y, w, h, false)
        end }
end

-- A place for a colour: its corners marked, nothing in it.
function Sheets.emptySlot(_self, w, h)
    return Sheets.drawn(w, h, function(bb, x, y)
        local m = S(3)
        Shapes.brackets(bb, x + m, y + m, w - 2 * m, h - 2 * m, S(7), Skin.size("hair"), Skin.c("muted"))
    end)
end

-- A small page of the paper over its name.
function Sheets.paperTile(self, style, label, w, h, sel, cb)
    local role = sel and "on_accent" or "ink"
    local text = Line:new{ text = label, kind = "label", size = 12, color = role, max_width = w - S(8) }
    local ph = h - text:getSize().h - S(20)
    local pw = min(floor(ph * 0.75), w - S(16))
    ph = min(ph, floor(pw / 0.75))
    local ok, page = pcall(function() return self:cachedPaperPreview(style, pw, ph) end)
    local group = VerticalGroup:new{ align = "center",
        Sheets.drawn(pw, ph, function(bb, x, y)
            if not (ok and page) then return end
            bb:blitFrom(page, x, y, 0, 0, pw, ph)
            if Skin.get().night then bb:invertRect(x, y, pw, ph) end   -- (the paper itself)
        end), vspan(5), text }
    return button{ variant = sel and "chip_on" or "soft", width = w, height = h, content = group, callback = cb, show_parent = self }
end

-- A brush's sample stroke as a mask of where its ink falls.
function Sheets.renderBrushWave(_self, key, w, h, sel)
    local st = Raster.STYLES[key] or Raster.STYLES.solid
    local mask = Blitbuffer.new(w, h, Blitbuffer.TYPE_BB8)
    mask:fill(Blitbuffer.COLOR_BLACK)
    Paint.brushSample(mask, st, Blitbuffer.COLOR_WHITE, S(6), max(3, S(5)), 0.26, 36)
    local bb = Blitbuffer.new(w, h, Device.screen.bb:getType())
    Shapes.fill(bb, 0, 0, w, h, Skin.c(sel and "accent" or "soft"))
    Icons.blit(bb, mask, 0, 0, Skin.c(sel and "on_accent" or "ink"))
    mask:free()
    return bb
end

function Sheets.brushWaveTile(self, key, w, h, sel, cb, hold_cb)
    local iw, ih = w - S(12), h - S(16)
    local ok, wave = pcall(function() return self:cachedBrushWave(key, iw, ih, sel) end)
    return button{ variant = sel and "chip_on" or "soft", width = w, height = h, callback = cb, hold_callback = hold_cb,
        show_parent = self, content = Sheets.drawn(iw, ih, function(bb, x, y)
            if ok and wave then bb:blitFrom(wave, x, y, 0, 0, iw, ih) end
        end) }
end

------------------------------------------------------------------------------
-- Notices
------------------------------------------------------------------------------

-- A short notice: KOReader's, whose timing and place it keeps, drawn as
-- CyberUI's toast.
function Sheets.showNotice(_self, text, timeout)
    UIManager:show(Sheets.toast(text, timeout))
end

function Sheets.toast(text, timeout)
    local Notification = require("ui/widget/notification")
    local n = Notification:new{ text = text, timeout = timeout }
    local width = floor(Device.screen:getWidth() * 0.8)
    local label = Line:new{ text = text, kind = "mono", color = "on_plate", shrink = false }
    if label:getWidth() > width then
        label = Widgets.textBox{ text = text, width = width, kind = "mono", color = "on_plate", alignment = "center" }
    end
    local frame = Widgets.Frame:new{ bordersize = 0, padding = 0, padding_left = S(20), padding_right = S(20),
        padding_top = S(9), padding_bottom = S(9), fill = "plate", cut = Skin.size("cut_small"), corners = "trbl", label }
    -- in the place of its own frame, among the ones already showing
    local group = n[1]
    for i = 1, group and #group or 0 do
        if group[i] == n.frame then
            group[i], n.frame = frame, frame
            if group.resetLayout then group:resetLayout() end
        end
    end
    return n
end

Skin.restyle(Sheets, "ink/ui/solar/sheets", { "ruler", "titleMark", "actionTile", "rowMark", "rowFrame", "tabBar", "pageMark",
    "sector", "colourBox", "swatchEdge" })
Skin.restyle(Sheets, "ink/ui/comic/sheets", { "titleLine", "titleMark", "ruler", "actionTile", "sector", "swatchEdge" })

return Sheets
