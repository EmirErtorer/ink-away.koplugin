--[[
Hiding parts of a card (a cover card, as Anki's image occlusion): the card's
question side large, and a box dragged over each part to hide; a tap on a box
takes it away. Each box becomes a question of its own: in review the part asked
is covered in the deck's colour, the others shown ("One at a time") or covered
in grey ("Hide all"). Saved, the card asks the boxes; with none left, it asks
its question side as before.
]]

local Geom = require("ui/geometry")
local UIManager = require("ui/uimanager")
local _ = require("ink/l10n")
local Base = require("ink/cards/ui/base")
local Look = require("ink/cards/look")

local S = Look.S
local floor, max, min, abs = math.floor, math.max, math.min, math.abs

local Cover = Base:extend{
    name = "inkaway_cards_cover",
    wants_pan = true,
    no_hold_tap = true,
    doc = nil,
    page = nil,
    on_saved = nil,     -- function() once saved
    on_cancel = nil,    -- function() when left without saving
}

function Cover:setup()
    local card = type(self.page.card) == "table" and self.page.card or {}
    self.rects = {}
    for _i, m in ipairs(card.masks or {}) do
        self.rects[#self.rects + 1] = { x = m.x, y = m.y, w = m.w, h = m.h, id = m.id }
    end
    self.mode = card.mode == "all" and "all" or "one"
    self.history = {}
    self.colour = self.host:cardsColour(self.doc.nb.deck)
end

-- Page rect to screen rect, and back.
function Cover:toScreen(r)
    local f = self.face
    return { x = f.ox + floor(r.x * f.s), y = f.oy + floor(r.y * f.s), w = max(4, floor(r.w * f.s)),
        h = max(4, floor(r.h * f.s)) }
end
function Cover:toPage(r)
    local f = self.face
    return { x = (r.x - f.ox) / f.s, y = (r.y - f.oy) / f.s, w = r.w / f.s, h = r.h / f.s }
end

function Cover:draw(bb, x, y, keeps)
    local sw, sh, pad = self.sw, self.sh, self.pad
    local acts = {}
    if #self.history > 0 then acts[1] = { nil, function() self:undo() end, icon = "undo" } end
    self:topBar(bb, x, y, _("Hide parts"), acts, function() self:cancel() end, keeps,
        _("Drag over what to hide. Tap a part to take it away."))
    local bar_h = S(150)
    local top = y + self.top_h + pad
    local area_h = sh - self.top_h - bar_h - 2 * pad
    local area_w = sw - 2 * pad
    local front, _b, scale = self.host:cardsFaces(self.doc, self.page, area_w, area_h)
    if not front then
        Look.text(bb, _("Could not draw this card."), x + sw / 2, top + area_h / 2, 16, Look.MUTED, { align = "center" })
        return
    end
    -- the question side on a card-like panel
    local fw, fh = front:getWidth(), front:getHeight()
    local fx, fy = x + floor((sw - fw) / 2), top + floor((area_h - fh) / 2)
    Look.shadow(bb, fx - S(8), fy - S(8), fw + S(16), fh + S(16), S(14), S(5))
    Look.rounded(bb, fx - S(8), fy - S(8), fw + S(16), fh + S(16), S(14), Look.EDGE)
    Look.rounded(bb, fx - S(6), fy - S(6), fw + S(12), fh + S(12), S(12), Look.WHITE)
    bb:blitFrom(front, fx, fy, 0, 0, fw, fh)
    keeps[#keeps + 1] = { fx, fy, fw, fh, 0 }
    self.face = { ox = fx, oy = fy, s = scale, w = fw, h = fh }
    -- the parts, numbered
    for i, r in ipairs(self.rects) do
        local s = self:toScreen(r)
        Look.mask(bb, s.x, s.y, s.w, s.h, true, self.colour, keeps)
        if s.w >= S(26) and s.h >= S(22) then
            Look.disc(bb, s.x + S(11), s.y + S(11), S(9), Look.WHITE)
            Look.text(bb, tostring(i), s.x + S(11), s.y + S(11), 10, Look.BLACK, { align = "center", bold = true })
        end
        self:hit(s, function() self:remove(i) end)
    end
    if self.drag then
        local d = self.drag
        local r = { x = min(d.x0, d.x1), y = min(d.y0, d.y1), w = abs(d.x1 - d.x0), h = abs(d.y1 - d.y0) }
        bb:paintBorder(r.x, r.y, max(2, r.w), max(2, r.h), max(2, S(2)), Look.BLACK, S(4))
    end
    -- the choices
    local by = y + sh - bar_h
    local seg_h = S(48)
    local half = floor((sw - 2 * pad - S(8)) / 2)
    local modes = { { "one", _("One at a time") }, { "all", _("Hide all, ask one") } }
    for i, m in ipairs(modes) do
        local on = self.mode == m[1]
        self:hit(Look.pill(bb, x + pad + (i - 1) * (half + S(8)), by, half, seg_h, m[2], on and "accent" or "outline",
            nil, 15, keeps), function() self.mode = m[1]; self:refresh() end)
    end
    local note = self.mode == "one" and _("Each part is asked on its own; the others stay shown.")
        or _("Every part stays hidden; one is asked at a time.")
    Look.text(bb, note, x + sw / 2, by + seg_h + S(16), 12, Look.MUTED, { align = "center", max_w = sw - 2 * pad })
    local bh = S(52)
    local bw = floor((sw - 2 * pad - S(12)) / 2)
    local yb = y + sh - bh - S(14)
    self:hit(Look.pill(bb, x + pad, yb, bw, bh, _("Cancel"), "outline", nil, 16), function() self:cancel() end)
    local save = #self.rects > 0 and string.format(_("Save %d parts"), #self.rects) or _("Save")
    if #self.rects == 1 then save = _("Save 1 part") end
    self:hit(Look.pill(bb, x + pad + bw + S(12), yb, bw, bh, save, "accent", nil, 16, keeps), function() self:save() end)
end

function Cover:remove(i)
    local r = table.remove(self.rects, i)
    if r then self.history[#self.history + 1] = { add = r, at = i } end
    self:refresh()
end

function Cover:undo()
    local h = table.remove(self.history)
    if not h then return end
    if h.add then table.insert(self.rects, h.at, h.add) else table.remove(self.rects, h.at) end
    self:refresh()
end

local function onFace(self, p)
    local f = self.face
    return f and p and p.x >= f.ox and p.x < f.ox + f.w and p.y >= f.oy and p.y < f.oy + f.h
end

local function clampToFace(self, p)
    local f = self.face
    return { x = max(f.ox, min(f.ox + f.w - 1, p.x)), y = max(f.oy, min(f.oy + f.h - 1, p.y)) }
end

function Cover:onCdTouch(_, ges)
    local p = ges and ges.pos
    if onFace(self, p) and not self:hitAt(p) then
        self.drag = { x0 = p.x, y0 = p.y, x1 = p.x, y1 = p.y }
    else
        self.drag = nil
    end
end

function Cover:onCdPan(_, ges)
    local d = self.drag
    if not d then return end
    local p = clampToFace(self, ges.pos)
    local ox0, oy0, ox1, oy1 = min(d.x0, d.x1), min(d.y0, d.y1), max(d.x0, d.x1), max(d.y0, d.y1)
    d.x1, d.y1 = p.x, p.y
    local nx0, ny0, nx1, ny1 = min(d.x0, d.x1), min(d.y0, d.y1), max(d.x0, d.x1), max(d.y0, d.y1)
    local m = S(6)
    local r = Geom:new{ x = min(ox0, nx0) - m, y = min(oy0, ny0) - m,
        w = max(ox1, nx1) - min(ox0, nx0) + 2 * m, h = max(oy1, ny1) - min(oy0, ny0) + 2 * m }
    UIManager:setDirty(self, function() return "fast", r end)
    return true
end
Cover.onCdHoldPan = Cover.onCdPan

-- A pen's drag is often taken for a swipe (fast and far enough), which does not
-- end a pan: the box being dragged would be left behind and never kept. A swipe
-- during a drag finishes it where the drag last was, as a pan release would.
function Cover:onSwipe()
    if self.drag then return self:onCdPanRel(nil) end
    return true
end

function Cover:onCdPanRel(_, ges)
    local d = self.drag
    self.drag = nil
    if not d then return true end
    -- (where the finger came up: the last move seen may be short of it)
    if ges and ges.pos then
        local p = clampToFace(self, ges.pos)
        d.x1, d.y1 = p.x, p.y
    end
    local r = { x = min(d.x0, d.x1), y = min(d.y0, d.y1), w = abs(d.x1 - d.x0), h = abs(d.y1 - d.y0) }
    if r.w >= S(12) and r.h >= S(10) then
        local pr = self:toPage(r)
        self.rects[#self.rects + 1] = pr
        self.history[#self.history + 1] = { at = #self.rects }
    end
    self:refresh()
    return true
end
Cover.onCdHoldRel = Cover.onCdPanRel

function Cover:save()
    local Deck = require("ink/cards/deck")
    Deck.setMasks(self.page, self.rects, self.mode)
    self.saved = true
    self.host:cardsSave(self.doc, { self.page })
    self:close()
    if self.on_saved then self.on_saved(#self.rects) end
end

function Cover:cancel()
    self:close()
end

function Cover:cleanup()
    if not self.saved and self.on_cancel then pcall(self.on_cancel) end
end

-- Leaving with Back is cancelling.
function Cover:goBack() self:cancel() end

return Cover
