--[[
The themes' drawing screen around the page: the toolbar (across the top or
down a side), the notebook's bar, the floating buttons and strips, and the map
of a pan. Each function has the arguments of the classic one it stands in for
(ink/view/toolbar.lua, ink/reader/vbar.lua, ink/view/layers.lua, notebook.lua,
viewport.lua) and leaves the same rectangles behind for the taps. What Solar draws
or Comic draws its own way is in
ink/ui/solar/chrome.lua and ink/ui/comic/chrome.lua.
]]

local _ = require("ink/l10n")
local Draw = require("ink/ui/cyber/draw")
local Icons = require("ink/ui/cyber/icons")
local Layers = require("ink/layers")
local Shapes = require("ink/ui/cyber/shapes")
local Skin = require("ink/ui/skin")
local Text = require("ink/ui/cyber/text")
local Theme = require("ink/ui/theme")
local Widgets = require("ink/ui/cyber/widgets")

local floor, max, min = math.floor, math.max, math.min
local S = Skin.px
local fill = Shapes.fill
local centred, centredIcon, panel = Draw.centred, Draw.icon, Draw.panel

local Chrome = { VBar = {} }

------------------------------------------------------------------------------
-- Around the page
------------------------------------------------------------------------------

function Chrome.paintSurround(self, bb, x, y)
    local v, bg = self.view, Skin.c("bg")
    local ay0, ay1, ax0, ax1 = v.area_y, v.area_y + v.area_h, v.area_x, v.area_x + v.area_w
    fill(bb, x, y, self.screen_w, ay0, bg)
    fill(bb, x, y + ay1, self.screen_w, self.screen_h - ay1, bg)
    fill(bb, x, y + ay0, ax0, ay1 - ay0, bg)
    fill(bb, x + ax1, y + ay0, self.screen_w - ax1, ay1 - ay0, bg)
end

-- (the colours are painted as they show, so nothing is turned over after)
function Chrome.darkToolbar() end

------------------------------------------------------------------------------
-- The toolbar
------------------------------------------------------------------------------

-- The edge of a bar towards the page, the box (x, y, w, h) on its `side`; a
-- button of the bar is `_step` long.
function Chrome.edge(bb, x, y, w, h, _side, _step) fill(bb, x, y, w, h, Skin.c("ink")) end

-- The active tool's tile. Its icon is painted over it in the accent's own ink.
function Chrome.toolTile(bb, x, y, w, h)
    Shapes.chamfer(bb, x, y, w, h, min(Skin.size("cut_small"), floor(h / 3)), "r", Skin.c("accent"))
end

local function activeTile(self, bb, x, y, w, h)
    Chrome.toolTile(bb, x, y, w, h)
    self._pill_rect = { x = x, y = y, w = w, h = h, r = 0 }
end

function Chrome.drawActiveToolPill(self, bb, ox, oy)
    if self._toolbar_hidden or not self._active_btn_idx or not self._btn_w or not self._bar_h then return end
    local m = S(4)
    activeTile(self, bb, ox + self._btn_w * (self._active_btn_idx - 1) + m, oy + m, self._btn_w - 2 * m,
        self._bar_h - 2 * m - Skin.size("stroke"))
end

function Chrome.drawToolbarIcons(self, bb, ox, oy)
    self._pen_mark_rect = nil
    if not self._bar_h then return end
    ox, oy = ox or 0, oy or 0
    local t = Skin.size("stroke")
    Chrome.edge(bb, 0, (self.dimen and self.dimen.y or 0) + self._bar_h - t, self.screen_w, t, "bottom", self._btn_w)
    if self._btn_w then self:paintPenMark(bb, ox, oy, self._btn_w, self._bar_h) end
    self:paintUpdateDot(bb, ox, oy)
    self:paintLiveDot(bb, ox, oy)
end

-- The colour of the pen in hand, a cell under its icon with an edge that keeps
-- it apart from the tile behind.
function Chrome.paintPenMark(self, bb, x, y, w, h)
    local isz = self._icon_sz or floor(h * 0.6)
    local mw, mh, e = max(8, floor(isz * 0.8)), max(5, S(5)), max(1, S(1))
    local mx = x + floor((w - mw) / 2)
    local my = min(y + floor((h + isz) / 2) + S(1), y + h - S(4) - mh)
    Shapes.strip(bb, mx, my, mw, mh, Skin.c("bg"))
    Shapes.strip(bb, mx + e, my + e, mw - 2 * e, mh - 2 * e, Skin.show(self.pen_color or { 0, 0, 0 }))
    self._pen_mark_rect = { x = mx, y = my, w = mw, h = mh }
end

-- "On air" on the File button: a light in a frame.
function Chrome.paintLiveDot(self, bb, ox, oy)
    if not (self._live and self._btn_w and self._bar_h and self._toolbar_icons) or self._toolbar_hidden then return end
    for i, e in ipairs(self._toolbar_icons) do
        if e.id == "file" then
            local isz, d = self._icon_sz or floor(self._bar_h * 0.6), max(8, S(10))
            local cx = ox + self._btn_w * (i - 1)
            local x = max(cx + 1, cx + floor((self._btn_w - isz) / 2) - floor(d / 2))
            local y = max(oy + 1, oy + floor((self._bar_h - isz) / 2) - floor(d / 4))
            Chrome.light(bb, x, y, d)
        end
    end
end

-- That light, d across.
function Chrome.light(bb, x, y, d)
    fill(bb, x, y, d, d, Skin.c("bg"))
    Shapes.frame(bb, x, y, d, d, max(1, S(1)), Skin.c("ink"))
    local k = floor(d / 3)
    fill(bb, x + k, y + k, d - 2 * k, d - 2 * k, Skin.c("accent"))
end

-- A toolbar down a side: the active tile, the edge line, the pen's colour and
-- the marks of buttons that hold more.
function Chrome.VBar.drawActiveToolPill(self, bb, ox, oy)
    if not (self._active_btn_idx and self._btn_h and self._bar_w) then return end
    local x, y, w, h = self:vbarCell(self._active_btn_idx, ox, oy)
    local m = S(4)
    activeTile(self, bb, x + m, y + m, w - 2 * m, h - 2 * m)
end

function Chrome.VBar.drawToolbarIcons(self, bb, ox, oy)
    self._pen_mark_rect = nil
    if not self._bar_w then return end
    ox, oy = ox or 0, oy or 0
    local side, thick, len = self._vb_side or "left", self._vb_thick or self._bar_w, self._vbar_h or self.screen_h
    local t = Skin.size("stroke")
    if side == "right" then Chrome.edge(bb, ox, oy, t, len, "left", self._btn_h)
    elseif side == "top" then Chrome.edge(bb, ox, oy + thick - t, len, t, "bottom", self._btn_h)
    elseif side == "bottom" then Chrome.edge(bb, ox, oy, len, t, "top", self._btn_h)
    else Chrome.edge(bb, ox + thick - t, oy, t, len, "right", self._btn_h) end
    local want = self.pen_style == "highlighter" and "highlight" or "pen"
    for i, e in ipairs(self._toolbar_icons or {}) do
        if e.id == want or (want == "highlight" and e.id == "pen" and not self:vbarHas("highlight")) then
            self:paintPenMark(bb, self:vbarCell(i, ox, oy))
            break
        end
    end
    for i, e in ipairs(self._toolbar_icons or {}) do
        if e.badge then Chrome.VBar.paintBadge(bb, e.size, i == self._active_btn_idx, self:vbarCell(i, ox, oy)) end
    end
end

function Chrome.VBar.paintBadge(bb, isz, active, x, y, w, h)
    local t, gap = max(4, floor(isz * 0.3)), S(2)
    local x1 = min(x + w - S(6), floor(x + w / 2 + isz / 2) + gap)
    local y1 = min(y + h - S(6), floor(y + h / 2 + isz / 2) + gap)
    local c = Skin.c(active and "on_accent" or "accent")
    for k = 0, t - 1 do fill(bb, x1 - k, y1 - t + 1 + k, k + 1, 1, c) end
end

------------------------------------------------------------------------------
-- Floating buttons
------------------------------------------------------------------------------

-- The zoom buttons, one framed panel in two halves, and the tabs that fold a bar.
function Chrome.stampFab(_self, bb, name, x, y, w, h)
    if name == "zoom" then
        panel(bb, x, y, w, h, "tb")
        local half, t = floor(h / 2), Skin.size("stroke")
        fill(bb, x + t, y + half - floor(t / 2), w - 2 * t, t, Skin.c("ink"))
        local isz = floor(w * 0.5)
        centredIcon(bb, "zoomin", x, y, w, half, isz, "ink")
        centredIcon(bb, "zoomout", x, y + half, w, half, isz, "ink")
        return
    end
    -- a fold tab: small, so the page beside it stays free
    Shapes.chamfer(bb, x, y, w, h, S(6), name == "chev_up" and "bl" or "tr", Skin.c("plate"))
    centredIcon(bb, name == "chev_up" and "arrow_up" or "arrow_down", x, y, w, h, floor(h * 0.9), "on_plate")
end

function Chrome.drawVbarTab(self, bb, ox, oy, r)
    local x, y = ox + r.x, oy + r.y
    local left = self._vb_side == "left"
    Shapes.chamfer(bb, x, y, r.w, r.h, S(7), left and "rb" or "tl", Skin.c("plate"))
    local toward_left = left ~= (self._toolbar_hidden and true or false)
    centredIcon(bb, toward_left and "nav_prev" or "nav_next", x, y, r.w, r.h, floor(r.w * 0.85), "on_plate")
end

-- The same tab over a book, whose toolbar runs along any side.
function Chrome.drawBarTab(self, bb, r)
    local side, hidden = self._bar_side or "left", self._toolbar_hidden and true or false
    Shapes.chamfer(bb, r.x, r.y, r.w, r.h, S(7), ({ left = "rb", right = "tl", top = "bl", bottom = "tr" })[side], Skin.c("plate"))
    local toward = { left = "nav_prev", right = "nav_next", top = "arrow_up", bottom = "arrow_down" }
    local away = { left = "nav_next", right = "nav_prev", top = "arrow_down", bottom = "arrow_up" }
    centredIcon(bb, (hidden and away or toward)[side], r.x, r.y, r.w, r.h, floor(min(r.w, r.h) * 0.85), "on_plate")
end

function Chrome.drawPanFab(_self, bb, x, y, w, on)
    if on then Shapes.chamferBox(bb, x, y, w, w, Skin.size("cut_small"), "tb", Skin.size("stroke"), Skin.c("accent"), Skin.c("ink"))
    else panel(bb, x, y, w, w, "tb") end
    centredIcon(bb, "pan", x, y, w, w, floor(w * 0.6), on and "on_accent" or "ink", not on and "accent" or nil)
end

-- The way back from a followed link.
function Chrome.drawBackFab(_self, bb, x, y, w, h)
    Widgets.paintShape(bb, x, y, w, h, "primary", nil, Skin.size("cut_small"))
    local spec, isz = Text.spec("title", 14, true, 1), S(18)
    local text = Text.fit(spec, _("Back"), w - isz - S(20))
    local x0 = x + floor((w - isz - S(5) - Text.width(spec, text)) / 2)
    Icons.draw(bb, "nav_prev", x0, y + floor((h - isz) / 2), isz, "on_accent")
    Text.draw(bb, x0 + isz + S(5), y + floor((h - spec.height) / 2), spec, text, Skin.c("on_accent"))
end

-- Your first saved pens: each drawn on a slip of paper, the one in hand framed
-- in the accent.
function Chrome.drawPenStrip(self, bb, ox, oy, r)
    panel(bb, ox + r.x, oy + r.y, r.w, r.h, "tb")
    local case, zoom, inset = self:penset(), self.view.zoom or 1, S(3)
    local tw, th = r.slot - 2 * inset, r.sh - 2 * inset
    for i = 1, r.n do
        local x, y = ox + r.x + r.pad + (i - 1) * (r.slot + r.pad), oy + r.y + r.pad
        local p = case.favs[i]
        if case.sel == i then Shapes.chamfer(bb, x, y, r.slot, r.sh, Skin.solar() and S(5) or 0, "trbl", Skin.c("accent")) end
        local sample = self:cachedPenSample(p, tw, th, max(1, min(p.width * zoom, floor(th * 0.4))))
        if sample then
            bb:blitFrom(sample, x + inset, y + inset, 0, 0, tw, th)
            if Theme.nightMode() then bb:invertRect(x + inset, y + inset, tw, th) end
        end
    end
end

-- A drawing's layers, one row each from the top one down.
function Chrome.drawLayerStrip(self, bb, ox, oy, r)
    local c = self.canvas
    local x, y = ox + r.x, oy + r.y
    panel(bb, x, y, r.w, r.h, "tb")
    local spec, inset, ry = Text.spec("mono", 16, true), S(4), y + r.pad
    if r.plus then
        centredIcon(bb, "zoomin", x, ry, r.w, r.rh, S(20), "accent")
        ry = ry + r.rh
    end
    for pos = #c.layers, 1, -1 do
        local l = c.layers[pos]
        local on, shown = l.id == c.active_layer, Layers.shown(c, l.id)
        if on then
            Shapes.chamfer(bb, x + inset, ry + floor(inset / 2), r.w - 2 * inset, r.rh - inset, S(6), "r", Skin.c("accent"))
        end
        local role = on and "on_accent" or shown and "ink" or "muted"
        centred(bb, spec, self.layerShortName(Layers.label(c, l.id)), x + inset, ry, r.w - 2 * inset, r.rh, role)
        if not shown then
            Shapes.line(bb, x + 2 * inset, ry + r.rh - 2 * inset, x + r.w - 2 * inset, ry + 2 * inset, Skin.size("stroke"), Skin.c(role))
        end
        ry = ry + r.rh
    end
end

------------------------------------------------------------------------------
-- The notebook's bar and the pan map
------------------------------------------------------------------------------

-- The tile a page turn stands on, the way back when `back`.
function Chrome.turnTile(bb, x, y, w, h, back) Shapes.chamfer(bb, x, y, w, h, S(7), back and "l" or "r", Skin.c("soft")) end

-- The counter's words and frame.
function Chrome.countText(index, count) return string.format("%02d / %02d", index, count) end
function Chrome.countFrame(bb, x, y, w, h) Shapes.chamferFrame(bb, x, y, w, h, S(7), "r", Skin.size("hair"), Skin.c("ink")) end

function Chrome.paintNotebookBar(self, bb, x, y)
    local v, nb, h, w = self.view, self.notebook, self.nb_bar_h, self.screen_w
    local top, t = y + v.area_y + v.area_h, Skin.size("stroke")
    fill(bb, x, top, w, h, Skin.c("bg"))
    local isz = self._icon_sz or max(20, floor(h * 0.6))
    local zone = self._btn_w or isz * 2
    Chrome.edge(bb, x, top, w, t, "top", zone)
    local cy = top + t + floor((h - t) / 2)
    local function icon(name, cx) Icons.draw(bb, name, floor(cx - isz / 2), cy - floor(isz / 2), isz, "ink", "accent") end
    -- the page turns: a tile at each end, taps taken half a column further in
    local prev_cx = x + floor(zone / 2)
    local next_cx = x + (self._last_btn_center or (w - floor(zone / 2)))
    local bw, bh = max(isz + S(14), floor(zone * 0.92)), h - t - S(8)
    for i, cx in ipairs({ prev_cx, next_cx }) do
        local bx = max(x + S(4), min(x + w - S(4) - bw, floor(cx - bw / 2)))
        Chrome.turnTile(bb, bx, cy - floor(bh / 2), bw, bh, i == 1)
        centredIcon(bb, i == 1 and "nav_prev" or "nav_next", bx, cy - floor(bh / 2), bw, bh, isz, "ink")
    end
    self._nb_prev = { x = x, y = top, w = floor(prev_cx + zone) - x, h = h }
    self._nb_next = { x = floor(next_cx - zone), y = top, w = x + w - floor(next_cx - zone), h = h }
    -- the counter, "03 / 12" in a frame
    local spec = Text.spec("mono", 17)
    local count = Chrome.countText(nb.index, nb:count())
    local cw = Text.width(spec, count) + S(22)
    local mid = x + w / 2
    Chrome.countFrame(bb, floor(mid - cw / 2), cy - floor(bh / 2), cw, bh)
    centred(bb, spec, count, floor(mid - cw / 2), cy - floor(bh / 2), cw, bh, "ink")
    local off = max(floor(zone * 1.5), floor(cw / 2 + isz * 1.1))
    local ocx = max(floor(mid - off), prev_cx + zone)
    local icx = min(floor(mid + off), next_cx - zone)
    icon("overview", ocx)
    icon("newpage", icx)
    self._nb_overview = { x = floor(ocx - zone / 2), y = top, w = zone, h = h }
    self._nb_plus = { x = floor(icx - zone / 2), y = top, w = zone, h = h }
    self._nb_cards = nil
    if self:nbIsDeck() then
        local ccx = ocx - zone
        if ccx - zone / 2 >= prev_cx + zone / 2 then
            icon("cards", ccx)
            self._nb_cards = { x = floor(ccx - zone / 2), y = top, w = zone, h = h }
        end
    end
    local count_x = self._nb_overview.x + self._nb_overview.w
    self._nb_count = { x = count_x, y = top, w = max(1, self._nb_plus.x - count_x), h = h }
end

-- The map: a panel, the page as a soft field with ruler ticks, the part in view
-- framed in the accent with its corners marked.
function Chrome.paintPanMap(self, bb, x, y)
    local v = self.view
    local m, i, line, card = self:panMapRects()
    local ox, oy = x + v.area_x, y + v.area_y
    panel(bb, ox + card.x, oy + card.y, card.w, card.h, "tb")
    fill(bb, ox + m.x, oy + m.y, m.w, m.h, Skin.c("soft"))
    if not Skin.solar() then Shapes.ticks(bb, ox + m.x, oy + m.y, m.w, S(4), S(10), Skin.size("hair"), Skin.c("muted")) end
    fill(bb, ox + i.x, oy + i.y, i.w, i.h, Skin.c("accent"))
    if Skin.mono() then Shapes.frame(bb, ox + m.x, oy + m.y, m.w, m.h, Skin.size("hair"), Skin.c("ink"))
    elseif not Skin.solar() then Shapes.brackets(bb, ox + i.x, oy + i.y, i.w, i.h, S(8), line, Skin.c("ink")) end
end

-- The page's edges inside the drawing area: a line, its corners marked heavier.
function Chrome.paintPageEdges(self, bb, x, y)
    local v = self.view
    local ax0, ay0 = x + v.area_x, y + v.area_y
    local ax1, ay1 = ax0 + v.area_w, ay0 + v.area_h
    local toScreen = require("ink/geom").toScreen
    local fx0, fy0 = toScreen(v, 0, 0)
    local fx1, fy1 = toScreen(v, v.canvas_w, v.canvas_h)
    fx0, fy0, fx1, fy1 = floor(fx0 + x), floor(fy0 + y), floor(fx1 + x), floor(fy1 + y)
    local c = Skin.c("mark")
    -- one piece of the outline, kept to the area
    local function piece(px, py, w, h)
        local x0, y0, x1, y1 = max(px, ax0), max(py, ay0), min(px + w, ax1), min(py + h, ay1)
        if x1 > x0 and y1 > y0 then fill(bb, x0, y0, x1 - x0, y1 - y0, c) end
    end
    local len, t = S(18), S(3)
    for _i, ex in ipairs({ fx0, fx1 }) do
        if ex > ax0 and ex < ax1 then
            piece(ex, fy0, 1, fy1 - fy0)
            piece(ex - 1, fy0, t, len); piece(ex - 1, fy1 - len, t, len)
        end
    end
    for _i, ey in ipairs({ fy0, fy1 }) do
        if ey > ay0 and ey < ay1 then
            piece(fx0, ey, fx1 - fx0, 1)
            piece(fx0, ey - 1, len, t); piece(fx1 - len, ey - 1, len, t)
        end
    end
end

Skin.restyle(Chrome, "ink/ui/solar/chrome", { "edge", "light", "turnTile", "countText", "countFrame" })
Skin.restyle(Chrome, "ink/ui/comic/chrome", { "toolTile", "light", "turnTile", "countText", "countFrame" })

return Chrome
