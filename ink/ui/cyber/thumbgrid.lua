--[[
The Cyber theme's grid of cards (ink/ui/thumbgrid.lua: the library, the page
overview, the choosers): covers with a cut corner on the bare ground, folders as
stacked frames, the path as a row of plates, and "SECTOR 01 / 04" between the
paging buttons. The cards lie where the classic ones do, and the same rectangles
are left behind for the taps. The parts Solar has its own of are in
ink/ui/solar/thumbgrid.lua.
]]

local _ = require("ink/l10n")
local Color = require("ink/ui/cyber/color")
local Draw = require("ink/ui/cyber/draw")
local FolderLook = require("ink/folderlook")
local Icons = require("ink/ui/cyber/icons")
local Sheets = require("ink/ui/cyber/sheets")
local Shapes = require("ink/ui/cyber/shapes")
local Skin = require("ink/ui/skin")
local Text = require("ink/ui/cyber/text")
local Theme = require("ink/ui/theme")
local Widgets = require("ink/ui/cyber/widgets")

local floor, max, min = math.floor, math.max, math.min
local S = Skin.px
local fill = Shapes.fill

local Grid = {}

-- A picture as it is, in KOReader's night mode too.
function Grid.picture(bb, img, x, y, w, h)
    bb:blitFrom(img, x, y, 0, 0, w, h)
    if Theme.nightMode() then bb:invertRect(x, y, w, h) end
end

-- A Blitbuffer colour as it has to be painted to look so.
function Grid.asIs(color)
    local c = color:getColorRGB32()
    return Skin.show({ c.r, c.g, c.b })
end

-- The icon an action's label stands for, and what is left of the label.
local function split(label, icon)
    if icon then return icon:match("([^/]+)%.svg$") or icon, label end
    if label == "\u{22EF}" then return "more", nil end
    if label == "+" then return "plus", nil end
    local rest = label:match("^%+ (.+)$")
    if rest then return "plus", rest end
    return nil, label
end

-- The room a cover has in cell c.
function Grid.thumbRoom(self, c)
    return c.w - 2 * S(4), c.h - self.label_h - S(8)
end

------------------------------------------------------------------------------
-- The bar at the top
------------------------------------------------------------------------------

-- The path: every folder above the one shown a plate, the shown one named after.
function Grid.paintCrumbs(self, bb, x0, y, room)
    local crumbs, n = self.crumbs, #self.crumbs
    local spec, tspec = Text.spec("body", 15), Text.spec("title", 19)
    local pad, chip_h = S(9), S(32)
    local row_h = Skin.solar() and self.top_h - Draw.ruleHeight() or self.top_h
    local chip_y = y + floor((row_h - chip_h) / 2)
    local cap_a, cap_c = max(S(56), floor(room * 0.4)) - 2 * pad, max(S(56), floor(room * 0.6))
    local ws = {}
    for k = 1, n - 1 do ws[k] = min(cap_a, Text.width(spec, Text.shown(spec, crumbs[k][1]))) + 2 * pad end
    ws[n] = min(max(cap_c, room), Text.width(tspec, Text.shown(tspec, crumbs[n][1])))
    local sep, ell = S(20), S(16) + 2 * pad
    local hits, cx = {}, x0
    local parts = require("ink/ui/thumbgrid").fitCrumbs(ws, room, sep, ell, S(40))
    for k, e in ipairs(parts) do
        if e.i == n then
            Draw.left(bb, tspec, crumbs[n][1], cx, y, e.w, row_h, "ink")
        else
            Shapes.chamfer(bb, cx, chip_y, e.w, chip_h, S(7), "r", Skin.c("soft"))
            if e.more then Draw.icon(bb, "more", cx, chip_y, e.w, chip_h, S(16), "ink")
            else Draw.centred(bb, spec, crumbs[e.i][1], cx + pad, chip_y, e.w - 2 * pad, chip_h, "ink") end
            hits[#hits + 1] = { x = cx - floor(sep / 2), y = y, w = e.w + sep, h = self.top_h,
                crumb = not e.more and crumbs[e.i] or nil, from = e.from, to = e.to }
        end
        cx = cx + e.w
        if k < #parts then
            Draw.icon(bb, "nav_next", cx, y, sep, row_h, S(12), "accent")
            cx = cx + sep
        end
    end
    self._crumb_hits = hits
end

-- The way back, h across.
function Grid.backButton(bb, x, y, h)
    Shapes.chamfer(bb, x, y, h, h, S(9), "t", Skin.c("accent"))
    Draw.icon(bb, "nav_prev", x, y, h, h, S(20), "on_accent")
end

-- The screen's name in the room it has.
function Grid.paintTitle(bb, title, x, y, room, h)
    local size = 24
    while size > 15 do
        local spec = Text.spec("display", size, true, 2)
        if Text.width(spec, Text.shown(spec, title)) <= room then break end
        size = size - 1
    end
    Draw.title(bb, title, x, y, room, h, size)
end

local function header(self, bb, x, y)
    local h, gap, t = S(36), S(6), Draw.ruleHeight()
    Draw.band(bb, x, y, self.sw, self.top_h)
    local by = y + floor((self.top_h - t - h) / 2)
    local right = x + self.sw - self.pad
    local actions = self.actions or {}
    local dark = false
    for _i, a in ipairs(actions) do dark = dark or a[3] end
    -- names on the buttons while the title keeps room beside them
    local function widthOf(a, compact)
        local icon, label = split(compact and a.short or a[1], a.icon)
        if icon and (compact or (a.icon and not a.labelled)) then label = nil end
        return Draw.buttonWidth(label, icon), icon, label
    end
    local close = self.close_label or _("Close")
    local used = Draw.buttonWidth(close) + gap
    for _i, a in ipairs(actions) do used = used + widthOf(a) + gap end
    local left = self.sw - 2 * self.pad - used - (self.on_back and S(44) or 0)
    local compact = left < S(self.crumbs and #self.crumbs > 1 and 190 or 110)
    local function put(w, label, icon, variant)
        right = right - w
        Draw.button(bb, right, by, w, h, label, icon, variant)
        local r = { x = right, y = by, w = w, h = h }
        right = right - gap
        return r
    end
    self._close = put(Draw.buttonWidth(close), close, nil, dark and "secondary" or "primary")
    self._actions = {}
    for i = #actions, 1, -1 do
        local w, icon, label = widthOf(actions[i], compact)
        self._actions[i] = put(w, label, icon, actions[i][3] and "primary" or label and "chip" or "icon")
    end
    local tx = x + self.pad
    self._back = nil
    if self.on_back then
        Grid.backButton(bb, tx, by, h)
        self._back = { x = x, y = y, w = h + 2 * self.pad, h = self.top_h }
        tx = tx + h + S(10)
    end
    local room = max(S(40), right - tx)
    self._crumb_hits = nil
    if self.crumbs and #self.crumbs > 1 then
        Grid.paintCrumbs(self, bb, tx, y, room)
    else
        Grid.paintTitle(bb, self.title, tx, y, room, self.top_h - t)
    end
    Draw.rule(bb, x, y + self.top_h, self.sw, self.title)
end

------------------------------------------------------------------------------
-- Folders and tabs
------------------------------------------------------------------------------

-- A folder's own colour and icon, when the reader gave it one.
function Grid.lookOf(it)
    local look = it.look
    if not look then return nil, "folder" end
    local rgb = look.color and FolderLook.rgb(look.color)
    return rgb, look.icon and FolderLook.iconPath(look.icon) or "folder"
end

-- How many things are in the folder an item is, counted once.
function Grid.countOf(it)
    if it._count == nil then
        it._count = false
        if it.path then
            local ok, list = pcall(function() return require("ink/storage").list(it.path) end)
            if ok and list then
                local n = 0
                for _i, e in ipairs(list) do if e.name:sub(1, 1) ~= "." then n = n + 1 end end
                it._count = n
            end
        end
    end
    return it._count
end

-- What reads on a folder of colour rgb (ink on one without).
function Grid.inkOn(rgb)
    if not rgb then return "ink" end
    return Color.toScreen(Color.readableOn(Skin.get().night and { 255 - rgb[1], 255 - rgb[2], 255 - rgb[3] } or rgb,
        { 0, 0, 0 }, { 255, 255, 255 }), Skin.get().colour)
end

-- A folder: two frames behind, the front with its icon, a strip that counts what
-- is in it.
function Grid.folder(bb, it, x, y, w, h)
    local rgb, icon = Grid.lookOf(it)
    local t, off, cut = Skin.size("stroke"), S(6), Skin.size("cut")
    local ink, front = Skin.c("ink"), rgb and Skin.show(rgb) or Skin.c("soft")
    for i = 2, 1, -1 do
        Shapes.chamferBox(bb, x + i * off, y + (2 - i) * off, w - 2 * off, h - 2 * off, cut, "r", t, Skin.c("bg"), i == 2 and Skin.c("line") or ink)
    end
    local fx, fy, fw, fh = x, y + 2 * off, w - 2 * off, h - 2 * off
    Shapes.chamferBox(bb, fx, fy, fw, fh, cut, "r", t, front, ink)
    local strip = S(20)
    fill(bb, fx, fy + fh - strip, fw, strip, ink)
    local spec, n = Text.spec("mono", 11, true), Grid.countOf(it)
    Draw.centred(bb, spec, n and string.format("%s // %02d", _("Folder"), n) or _("Folder"), fx + S(3), fy + fh - strip, fw - S(6), strip, "on_ink")
    local isz = floor(min(fw, fh - strip) * 0.5)
    local on = Grid.inkOn(rgb)
    Draw.icon(bb, icon, fx, fy, fw, fh - strip, isz, on, not rgb and "accent" or on)
end

-- The plate of a tab, lit for the one open.
function Grid.tabShape(bb, x, y, w, h, selected) Widgets.paintShape(bb, x, y, w, h, selected and "chip_on" or "soft") end

-- The column of tabs at the left.
local function tabs(self, bb, x, y)
    local L = self:tabLayout()
    local spec = Text.spec("title", 14)
    for i = 0, L.fit - 1 do
        local r = self:tabRect(L, i)
        local t = r.tab
        if t then
            local rx, ry, rw = x + r.x, y + r.y, r.w - self.pad
            Grid.tabShape(bb, rx, ry, rw, r.h, t.selected)
            local role = t.selected and "on_accent" or "ink"
            fill(bb, rx + S(4), ry + S(8), S(5), r.h - S(16), t.color and Grid.asIs(t.color) or Skin.c(role))
            local lx = rx + S(15)
            if t.folder then
                local rgb, icon = Grid.lookOf(t)
                Icons.draw(bb, icon, lx, ry + floor((r.h - S(22)) / 2), S(22), rgb and not t.selected and Skin.show(rgb) or role, role)
                lx = lx + S(29)
            end
            local tw = Widgets.textBox{ text = t.label, kind = "heading", size = spec.size, color = role,
                width = max(S(20), rx + rw - S(8) - lx), height = r.h - S(6), height_adjust = true, height_overflow_show_ellipsis = true }
            tw:paintTo(bb, lx, ry + floor((r.h - tw:getSize().h) / 2))
            tw:free()
        end
    end
    if L.arrows then
        local a, pages = L.arrows, math.ceil(#self.tabs / L.fit)
        if self.tpage > 0 then Draw.button(bb, x + a.up.x, y + a.up.y, a.up.w, a.up.h, nil, "arrow_up", "icon") end
        if self.tpage < pages - 1 then Draw.button(bb, x + a.down.x, y + a.down.y, a.down.w, a.down.h, nil, "arrow_down", "icon") end
    end
    for i, f in ipairs(L.foot) do
        local icon, label = split(self.tab_footer[i][1])
        Draw.button(bb, x + f.x, y + f.y, f.w, f.h, label, icon, "primary")
    end
    fill(bb, x + self.tab_w, y + self.top_h, Skin.size("hair"), self.sh - self.top_h - self.bot_h, Skin.c("line"))
end

------------------------------------------------------------------------------
-- Cards
------------------------------------------------------------------------------

-- The box of a cover or a page, its picture painted already; of an empty or an
-- icon's card with `soft`.
function Grid.cardFrame(bb, x, y, w, h, soft)
    local t, cut = Skin.size("stroke"), Skin.size("cut")
    if soft then return Shapes.chamferBox(bb, x, y, w, h, cut, "r", t, Skin.c("soft"), Skin.c("line")) end
    Shapes.cutCorners(bb, x, y, w, h, cut, "r", Skin.c("bg"))
    Shapes.chamferFrame(bb, x, y, w, h, cut, "r", t, Skin.c("ink"))
end

-- What frames the card that is open.
function Grid.selectedFrame(bb, x, y, w, h)
    local m, t = S(3), Skin.size("stroke")
    Shapes.chamferFrame(bb, x - m, y - m, w + 2 * m, h + 2 * m, Skin.size("cut"), "r", m + t, Skin.c("accent"))
end

-- The box a card is ticked in, d across.
function Grid.tick(bb, x, y, d, on)
    fill(bb, x, y, d, d, Skin.c(on and "accent" or "bg"))
    Shapes.frame(bb, x, y, d, d, Skin.size("stroke"), Skin.c("ink"))
    if on then Draw.icon(bb, "check", x, y, d, d, S(18), "on_accent") end
end

local function card(self, bb, x, y, c, it)
    local aw, ah = Grid.thumbRoom(self, c)
    local bx, by = x + S(4), y + S(2)
    -- the box the picture takes: a cover's own shape, the room's for the rest
    local px, py, pw, ph
    local img = not (it.folder or it.icon) and self.cache[it]
    if img then
        pw, ph = img:getWidth(), img:getHeight()
        px, py = bx + floor((aw - pw) / 2), by + floor((ah - ph) / 2)
        Grid.picture(bb, img, px, py, pw, ph)
        Grid.cardFrame(bb, px, py, pw, ph)
    elseif it.folder then
        pw = min(aw, floor(ah * 0.95))
        ph = min(ah, floor(pw * 1.05))
        px, py = bx + floor((aw - pw) / 2), by + floor((ah - ph) / 2)
        Grid.folder(bb, it, px, py, pw, ph)
    else
        pw, ph = min(aw, floor(ah * 0.8)), ah
        px, py = bx + floor((aw - pw) / 2), by
        Grid.cardFrame(bb, px, py, pw, ph, true)
        if it.icon then
            Draw.icon(bb, it.icon:match("([^/]+)%.svg$") or it.icon, px, py, pw, ph, floor(min(pw, ph) * 0.45), "ink", "accent")
        end
    end
    if it.selected then Grid.selectedFrame(bb, px, py, pw, ph) end
    if it.checked ~= nil then
        local d = S(28)
        Grid.tick(bb, px + pw - d - S(4), py + Skin.size("cut") + S(2), d, it.checked)
    end
    -- its name, on the accent when it is the one open
    local spec, lh = Text.spec("title", 14), self.label_h
    local star = it.star and S(17) or 0
    local ly, lw = y + c.h - lh, c.w - S(8)
    local name = Text.fit(spec, it.label or "", max(1, lw - star - (it.selected and S(12) or 0)))
    local nw = Text.width(spec, name) + star
    local nx = x + floor((c.w - nw) / 2)
    if it.selected then Shapes.chamfer(bb, nx - S(6), ly, nw + S(12), lh, S(5), "r", Skin.c("accent")) end
    local role = it.selected and "on_accent" or "ink"
    if it.star then Icons.draw(bb, "star", nx, ly + floor((lh - S(14)) / 2), S(14), it.selected and role or "accent") end
    Text.draw(bb, nx + star, ly + floor((lh - spec.height) / 2), spec, name, Skin.c(role))
end

------------------------------------------------------------------------------
-- The whole screen
------------------------------------------------------------------------------

-- The paging buttons and where the grid is, as a number and a row of cells.
function Grid.footer(self, bb, x, y)
    local pages, page = self:gridCount(), self.gpage
    self._prev, self._next = nil, nil
    if pages < 2 then return end
    local top, side = y + self.sh - self.bot_h, S(44)
    local by = top + floor((self.bot_h - side) / 2)
    local w = side + S(26)
    if page > 0 then
        local r = { x = x + self.pad, y = by, w = w, h = side }
        Draw.button(bb, r.x, r.y, w, side, nil, "back", "icon")
        self._prev = r
    end
    if page < pages - 1 then
        local r = { x = x + self.sw - self.pad - w, y = by, w = w, h = side }
        Draw.button(bb, r.x, r.y, w, side, nil, "forward", "icon_on")
        self._next = r
    end
    local spec = Text.spec("mono", 15, true)
    local mid_w = self.sw - 2 * (w + 2 * self.pad)
    Draw.centred(bb, spec, Sheets.sector(page + 1, pages), x + w + 2 * self.pad, by, mid_w, side - S(8), "ink")
    if pages <= 24 then
        local cw, g = S(14), S(3)
        local x0 = x + floor((self.sw - pages * (cw + g) + g) / 2)
        for i = 0, pages - 1 do
            fill(bb, x0 + i * (cw + g), by + side - S(9), cw, S(5), Skin.c(i == page and "accent" or "line"))
        end
    end
end

-- What stands over the words of a grid with nothing in it: how much room it
-- takes, and itself.
function Grid.emptyHead() return S(66) end
function Grid.emptyBox(bb, x, y, w, h)
    Shapes.brackets(bb, x, y, w, h, Skin.size("bracket"), Skin.size("stroke"), Skin.c("ink"))
    Draw.icon(bb, "inbox", x, y + S(16), w, S(36), S(36), "ink", "accent")
end

function Grid.paintTo(self, bb, x, y)
    self:prepare()
    fill(bb, x, y, self.sw, self.sh, Skin.c("bg"))
    header(self, bb, x, y)
    if self.tabs then tabs(self, bb, x, y) end
    if #self.items == 0 and self.empty_text then
        local aw, ah = self.sw - self.tab_w, self.sh - self.top_h - self.bot_h
        local w = floor(aw * 0.8)
        local tw = Widgets.textBox{ text = self.empty_text, kind = "body", size = 16, color = "ink", width = w - S(48), alignment = "center" }
        local top = Grid.emptyHead()
        local h = tw:getSize().h + top + S(24)
        local bx, by = x + self.tab_w + floor((aw - w) / 2), y + self.top_h + floor((ah - h) / 2)
        Grid.emptyBox(bb, bx, by, w, h)
        tw:paintTo(bb, bx + S(24), by + top)
        tw:free()
    end
    for slot = 0, self.per - 1 do
        local c = self:cellRect(slot)
        if c.item then card(self, bb, x + c.x, y + c.y, c, c.item) end
    end
    Grid.footer(self, bb, x, y)
end

Skin.restyle(Grid, "ink/ui/solar/thumbgrid", { "backButton", "paintTitle", "folder", "tabShape", "cardFrame", "selectedFrame",
    "tick", "footer", "emptyHead", "emptyBox" })
Skin.restyle(Grid, "ink/ui/comic/thumbgrid", { "backButton", "paintTitle", "folder", "cardFrame", "selectedFrame", "emptyHead", "emptyBox" })

return Grid
