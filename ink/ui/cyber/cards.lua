--[[
The Cyber theme's version of what the Cards screens and the annotation browser
are drawn from (ink/cards/look.lua): cut boxes for round ones, square marks for
discs, its own type, pills as its buttons, and a flashcard as a data card: paper
in a cut frame, a band with the deck's name, striped and locked until the answer
is shown. Every part is as large as the classic one, so screens keep their layout.
What Solar and Comic have their own of is in ink/ui/solar/cards.lua and
ink/ui/comic/cards.lua.
]]

local _ = require("ink/l10n")
local Color = require("ink/ui/cyber/color")
local Draw = require("ink/ui/cyber/draw")
local Icons = require("ink/ui/cyber/icons")
local Shapes = require("ink/ui/cyber/shapes")
local Skin = require("ink/ui/skin")
local Text = require("ink/ui/cyber/text")
local Widgets = require("ink/ui/cyber/widgets")

local floor, max, min = math.floor, math.max, math.min
local S = Skin.px
local fill = Shapes.fill

local Cards = {}

local function look() return require("ink/cards/look") end

------------------------------------------------------------------------------
-- Colours
------------------------------------------------------------------------------

-- The colours made here, which are painted as they are.
local ready = setmetatable({}, { __mode = "k" })
local function made(rgb)
    local c = Skin.show(rgb)
    ready[c] = true
    return c
end

-- The colour to paint for one a screen asked for: `use` is "fill" or "text".
function Cards.colourOf(color, use)
    if type(color) == "string" then return Skin.c(color) end
    if not color then return Skin.c("ink") end
    if ready[color] or Skin.get().own[color] then return color end
    local L = look()
    if color == L.WHITE then return Skin.c("bg") end
    if color == L.BLACK or color == L.EDGE then return Skin.c("ink") end
    if color == L.MUTED then return Skin.c("muted") end
    if color == L.SOFT or color == L.LINE then return Skin.c("line") end
    if color == L.PANEL or color == L.TILE then return Skin.c("soft") end
    local rgb = color:getColorRGB32()
    if rgb.r ~= rgb.g or rgb.g ~= rgb.b then return Skin.show({ rgb.r, rgb.g, rgb.b }) end
    return Skin.translate(color, use or "fill")
end

local function paper() return made({ 255, 255, 255 }) end

-- A deck's colour ready to paint: the accent unless it has its own.
function Cards.colour(rgb)
    local t = Skin.get()
    local own = type(rgb) == "table" and type(rgb[1]) == "number" and rgb or nil
    local c = own or t.rgb.accent
    if own and not t.colour then local g = Color.grey(own); c = { g, g, g } end
    return { rgb = c, fill = made(c), text = made(own and Color.readableOn(c, { 0, 0, 0 }, { 255, 255, 255 }) or t.rgb.on_accent),
        tint = made(Color.mix(c, t.rgb.bg, 0.72)), ink = made(c), chromatic = false, tint_chromatic = false,
        key = Color.hex(c) }
end

------------------------------------------------------------------------------
-- Shapes
------------------------------------------------------------------------------

local colourOf = Cards.colourOf

-- The cut and the cut corners of a box this tall.
function Cards.cutFor(w, h)
    if min(w, h) < S(14) then return 0 end
    if h >= S(90) then return Skin.size("cut"), "tb" end
    return min(Skin.size("cut_small"), floor(h / 3)), "r"
end

local edge   -- the last outlined box, whose inside the classic look fills next

function Cards.rounded(bb, x, y, w, h, _r, color)
    if w <= 0 or h <= 0 then return end
    x, y, w, h = floor(x), floor(y), floor(w), floor(h)
    local L = look()
    if color == L.WHITE and edge and x >= edge.x and y >= edge.y and x + w <= edge.x + edge.w and y + h <= edge.y + edge.h
        and x - edge.x <= S(4) then return end   -- (filled with its outline already)
    local cut, corners = Cards.cutFor(w, h)
    if (color == L.EDGE or color == L.BLACK) and min(w, h) >= S(16) then
        Shapes.chamferBox(bb, x, y, w, h, cut, corners, Skin.size("stroke"), Skin.c("bg"), Skin.c("ink"))
        edge = { x = x, y = y, w = w, h = h }
        return
    end
    Shapes.chamfer(bb, x, y, w, h, cut, corners, colourOf(color))
    if Skin.comic() and (color == L.PANEL or color == L.TILE) and h >= S(40) then
        Shapes.frame(bb, x, y, w, h, Skin.size("hair"), Skin.c("ink"))
    end
end

function Cards.rect(bb, x, y, w, h, color)
    fill(bb, floor(x), floor(y), floor(w), floor(h), colourOf(color))
end

-- A round mark is a square one.
function Cards.disc(bb, cx, cy, r, color)
    fill(bb, floor(cx - r), floor(cy - r), 2 * r, 2 * r, colourOf(color))
end

function Cards.keepDisc() end

function Cards.ring(bb, cx, cy, r, t, color)
    Shapes.frame(bb, floor(cx - r), floor(cy - r), 2 * r, 2 * r, t, colourOf(color))
end

function Cards.outline(bb, x, y, w, h, _r, t, color)
    local cut, corners = Cards.cutFor(w, h)
    Shapes.chamferFrame(bb, floor(x), floor(y), floor(w), floor(h), cut, corners, max(1, t), colourOf(color))
end

function Cards.shadow() end

-- A mask (an icon, ink) in a colour.
function Cards.stamp(bb, mask, x, y, color) Icons.blit(bb, mask, floor(x), floor(y), colourOf(color, "text")) end

-- Paper to write on, in a frame.
function Cards.paper(bb, x, y, w, h)
    local cut = Skin.size("cut_small")
    Shapes.chamferBox(bb, x, y, w, h, cut, "r", Skin.size("stroke"), paper(), Skin.c("ink"))
end

------------------------------------------------------------------------------
-- Text
------------------------------------------------------------------------------

-- How a line is set: figures in mono, bold in the title face, the rest plain.
local function specOf(s, pt, bold)
    if bold and type(s) == "string" and s:find("^[%d%s:/%%.,+]+$") then return Text.spec("mono", pt * 1.08) end
    return Text.spec(bold and "title" or "body", pt)
end

function Cards.text(bb, s, x, cy, pt, color, o)
    o = o or {}
    local spec = o.spec or specOf(s, pt, o.bold)
    local line = Text.fit(spec, s or "", o.max_w and max(1, floor(o.max_w)))
    local w = Text.width(spec, line)
    if o.align == "center" then x = x - w / 2 elseif o.align == "right" then x = x - w end
    Text.draw(bb, floor(x), floor(cy - spec.height / 2), spec, line, colourOf(color, "text"))
    return w, spec.height
end

function Cards.textWidth(s, pt, bold) return Text.width(specOf(s, pt, bold), s or "") end

function Cards.textBox(bb, s, x, y, w, h, pt, color, o)
    o = o or {}
    local spec = specOf(nil, pt, o.bold)
    local lh = floor(spec.height * 1.15)
    local lines = Text.wrap(spec, s or "", max(S(10), floor(w)), max(1, floor(h / lh)))
    for i, l in ipairs(lines) do
        local lx = o.align == "center" and x + (w - Text.width(spec, l)) / 2 or x
        Text.draw(bb, floor(lx), floor(y + (i - 1) * lh), spec, l, colourOf(color, "text"))
    end
    return #lines * lh
end

-- (the type is in capitals and spaced by itself)
function Cards.caps(s) return s or "" end

------------------------------------------------------------------------------
-- Pills and badges
------------------------------------------------------------------------------

local STYLES = { accent = "primary", outline = "chip", grey = "soft", white = "chip" }

local function pillSpec(pt) return Text.spec("title", (pt or 15) * 0.92, true, 1) end

-- What a pill shows: a pager's "‹ Prev" without its arrow, which is drawn.
local function pillLabel(text) return (text:gsub("^\u{2039} ", ""):gsub(" \u{203A}$", "")) end

function Cards.pill(bb, x, y, w, h, text, style, c, pt)
    x, y, w, h = floor(x), floor(y), floor(w), floor(h)
    local variant = STYLES[style] or "soft"
    local role = Widgets.textRole(variant)
    local color = Skin.c(role)
    if style == "deck" and c then
        local cut, corners = Cards.cutFor(w, min(h, S(80)))
        Shapes.chamfer(bb, x, y, w, h, cut, corners, c.fill)
        color = c.text
    else
        if (style == "white" or style == "outline") and not Skin.comic() then   -- (whose own is filled)
            if Skin.solar() then Shapes.chamfer(bb, x, y, w, h, floor(h / 2), "trbl", Skin.c("bg"))
            else fill(bb, x + S(2), y + S(8), w - S(4), h - S(10), Skin.c("bg")) end
        end
        Widgets.paintShape(bb, x, y, w, h, variant)
    end
    if text and text ~= "" then
        local spec, room = pillSpec(pt), w - S(10)
        text = pillLabel(text)
        if Text.width(spec, text) > room then spec = Text.spec("title", (pt or 15) * 0.78, true, 0) end
        Draw.centred(bb, spec, text, x + S(5), y, room, h, color)
    end
    return { x = x, y = y, w = w, h = h }
end

function Cards.pillWidth(text, pt, least)
    return max(least or S(84), Text.width(pillSpec(pt), pillLabel(text)) + S(26))
end

-- A badge's shape with a rim of the page round it.
function Cards.badgeShape(bb, x, y, w, h, color)
    fill(bb, x - S(2), y - S(2), w + S(4), h + S(4), Skin.c("bg"))
    Shapes.chamfer(bb, x, y, w, h, S(6), "l", color)
end

function Cards.badge(bb, cx, cy, n, c)
    local spec = Text.spec("mono", 14)
    local s = n > 999 and "999+" or string.format(Skin.style() and "%d" or "%02d", n)
    local h = S(26)
    local w = max(S(30), Text.width(spec, s) + S(14))
    local x, y = floor(cx - w / 2), floor(cy - h / 2)
    Cards.badgeShape(bb, x, y, w, h, c and c.fill or Skin.c("accent2"))
    Draw.centred(bb, spec, s, x, y, w, h, c and c.text or "on_accent2")
end

------------------------------------------------------------------------------
-- The card
------------------------------------------------------------------------------

function Cards.pattern(bb, x, y, w, h, c)
    Shapes.stripes(bb, floor(x), floor(y), floor(w), floor(h), "d", S(14), S(4), c.tint)
end

-- The seal on a locked side, r to each side of (cx, cy).
function Cards.seal(bb, cx, cy, r, c)
    Shapes.chamferBox(bb, cx - r, cy - r, 2 * r, 2 * r, floor(r * 0.35), "rl", max(2, S(3)), Skin.c("bg"), c.fill)
end

-- The line of a fold.
function Cards.foldLine(bb, x, y, w, color) Shapes.ticks(bb, x, y - S(4), w, S(8), S(11), Skin.size("stroke"), color) end

-- The fold across a card at y: a line of ticks with a notch cut into each edge.
function Cards.fold(bb, x, y, w, n, t)
    Cards.foldLine(bb, x + n + S(10), y, w - 2 * n - S(20), made({ 150, 150, 150 }))
    for i = 0, n do
        local d = n - i
        for _j, yy in ipairs({ y - i, y + i }) do
            fill(bb, x - 1, yy, d + 1, 1, Skin.c("bg"))
            fill(bb, x + w - d, yy, d + 1, 1, Skin.c("bg"))
            fill(bb, x + d, yy, t, 1, Skin.c("ink"))
            fill(bb, x + w - d - t, yy, t, 1, Skin.c("ink"))
        end
    end
end

-- The locked side of a card: striped, in brackets, a square seal with `letter`,
-- `label` on a chip under it.
function Cards.cardBack(bb, x, y, w, h, c, letter, label)
    x, y, w, h = floor(x), floor(y), floor(w), floor(h)
    local m = S(4)
    local ix, iy, iw, ih = x + m, y + m, w - 2 * m, h - 2 * m
    if iw <= 0 or ih <= 0 then return end
    local arm = min(S(26), floor(min(iw, ih) / 4))
    if Skin.solar() then Shapes.chamfer(bb, ix, iy, iw, ih, arm, "tb", Skin.c("bg")) else fill(bb, ix, iy, iw, ih, Skin.c("bg")) end
    Cards.pattern(bb, ix, iy, iw, ih, c)
    Shapes.brackets(bb, ix, iy, iw, ih, arm, Skin.size("stroke"), Skin.c("ink"))
    local r = max(S(16), min(floor(min(iw, ih) * 0.2), S(46)))
    local cx, cy = x + floor(w / 2), y + floor(h / 2) - (label and S(20) or 0)
    Cards.seal(bb, cx, cy, r, c)
    if letter and letter ~= "" then
        Draw.centred(bb, Text.spec("display", max(13, floor(r / S(1) * 0.95)), true), letter, cx - r, cy - r, 2 * r, 2 * r, "ink")
    end
    if label then
        local lw = min(Cards.pillWidth(label, 14, S(60)), iw - S(8))
        Cards.pill(bb, cx - floor(lw / 2), cy + r + S(14), lw, S(34), label, "white", nil, 14)
    end
end

-- A picture of a face in the middle of a box, kept as it is in night mode.
local function face(bb, img, x, y, w, h, keeps)
    local r = look().centreImage(bb, img, x, y, w, h)
    if keeps then keeps[#keeps + 1] = { r.x, r.y, r.w, r.h, 0 } end
    return r
end

-- The card (see Look.card for what `o` holds and what comes back).
function Cards.card(bb, x, y, w, h, o)
    x, y, w, h = floor(x), floor(y), floor(w), floor(h)
    local c = o.c or Cards.colour(nil)
    local t = Skin.size("stroke")
    local cut = min(Skin.size("cut"), floor(min(w, h) * 0.12))
    local band_h = o.band_h or look().bandHeight(h)
    Shapes.chamfer(bb, x, y, w, h, cut, "tb", paper())
    Shapes.chamfer(bb, x, y, w, band_h, min(cut, band_h - 1), "t", c.fill)
    fill(bb, x, y + band_h, w, t, Skin.c("ink"))
    Shapes.chamferFrame(bb, x, y, w, h, cut, "tb", t, Skin.c("ink"))
    local pad = max(S(8), floor(band_h * 0.38))
    local big = band_h >= S(40)
    local tag_w = 0
    if o.tag and o.tag ~= "" then
        local spec = Text.spec("mono", big and 13 or 11, true)
        tag_w = Text.width(spec, o.tag) + S(16)
        local th = floor(band_h * 0.62)
        local tx, ty = x + w - pad - tag_w, y + floor((band_h - th) / 2)
        Shapes.chamfer(bb, tx, ty, tag_w, th, Skin.solar() and floor(th / 2) or S(5), Skin.solar() and "trbl" or "r", Skin.c("bg"))
        Draw.centred(bb, spec, o.tag, tx, ty, tag_w, th, "ink")
    end
    if o.title then
        Draw.left(bb, Text.spec("title", big and 16 or 12, true, 1), o.title, x + pad + floor(cut / 3), y,
            w - 2 * pad - tag_w - S(10), band_h, c.text)
    end
    local out = { band = { x = x, y = y, w = w, h = band_h } }
    local foot_h = o.foot and S(26) or 0
    local top, bottom = y + band_h + S(6), y + h - t - S(6) - foot_h
    local fx, fw = x + t + S(6), w - 2 * t - S(12)
    if o.back ~= nil then
        local fold = floor((top + bottom) / 2)
        out.front_box = { x = fx, y = top, w = fw, h = fold - top - S(4) }
        if o.front then out.front = face(bb, o.front, fx, top, fw, fold - top - S(4), o.keeps) end
        local n = max(S(8), floor(min(w, h) * 0.025))
        Cards.fold(bb, x, fold, w, n, t)
        local by, bh = fold + S(6), bottom - fold - S(6)
        out.back_box = { x = fx, y = by, w = fw, h = bh }
        if o.back == "covered" then
            local g = floor(n / 2)
            Cards.cardBack(bb, fx + g, by + g, fw - 2 * g, bh - g, c, o.letter, o.reveal)
        elseif o.back then
            out.back = face(bb, o.back, fx, by, fw, bh, o.keeps)
        end
    else
        out.front_box = { x = fx, y = top, w = fw, h = bottom - top }
        if o.front then out.front = face(bb, o.front, fx, top, fw, bottom - top, o.keeps) end
    end
    if o.foot then
        local spec, note = Text.spec("mono", 12), made({ 95, 95, 95 })
        local fy = y + h - t - foot_h - S(4)
        if o.foot.left then
            local lw = Draw.left(bb, spec, o.foot.left, x + pad, fy, floor(w * 0.6), foot_h, note)
            out.foot_left = { x = x + pad - S(6), y = fy - S(3), w = lw + S(12), h = S(32) }
        end
        if o.foot.right then
            local rw = Text.width(spec, o.foot.right)
            Draw.left(bb, spec, o.foot.right, x + w - pad - cut - rw, fy, rw + 1, foot_h, note)
        end
    end
    return out
end

-- A deck: two frames behind, the first card on top.
function Cards.stack(bb, x, y, w, h, c, name, thumb, due, keeps)
    x, y, w, h = floor(x), floor(y), floor(w), floor(h)
    local d = max(S(5), floor(min(w, h) * 0.045))
    local cw, ch = w - 2 * d, h - 2 * d
    local cut = min(Skin.size("cut"), floor(min(cw, ch) * 0.12))
    for k = 2, 1, -1 do
        Shapes.chamferBox(bb, x + k * d, y + (2 - k) * d, cw, ch, cut, "tb", max(1, S(1)), Skin.c("soft"),
            Skin.c(k == 2 and "line" or "ink"))
    end
    local ty, band_h = y + 2 * d, max(S(24), floor(ch * 0.2))
    local out = Cards.card(bb, x, ty, cw, ch, { c = c, band_h = band_h })
    Draw.left(bb, Text.spec("title", ch > S(150) and 15 or 12, true, 1), name or "", x + S(12), ty, cw - S(40), band_h, c.text)
    local fb = out.front_box
    if thumb then
        face(bb, thumb, fb.x, fb.y, fb.w, fb.h, keeps)
    else
        Draw.centred(bb, Text.spec("display", max(18, floor(fb.h / S(1) * 0.45)), true), look().initial(name), fb.x, fb.y, fb.w, fb.h,
            made({ 200, 200, 200 }))
    end
    if due and due > 0 then Cards.badge(bb, x + cw - S(6), ty + S(4), due) end
    return { x = x, y = ty, w = cw, h = ch }
end

-- A hidden part of a face: a block in the deck's colour with a "?" when it is
-- the one asked, else a striped one.
function Cards.mask(bb, x, y, w, h, asked, c)
    x, y, w, h = floor(x), floor(y), floor(w), floor(h)
    fill(bb, x, y, w, h, asked and c.fill or Skin.c("bg"))
    if Skin.mono() then Shapes.frame(bb, x, y, w, h, max(1, S(1)), Skin.c("ink")) end
    if asked then
        if h >= S(14) and w >= S(14) then
            Draw.centred(bb, Text.spec("mono", max(10, min(24, floor(h / S(1) * 0.7)))), "?", x, y, w, h, c.text)
        end
    else
        Shapes.stripes(bb, x, y, w, h, "d", S(8), S(3), Skin.c("line"))
        Shapes.frame(bb, x, y, w, h, max(1, S(1)), Skin.c("ink"))
    end
end

function Cards.maskFrame(bb, x, y, w, h, c)
    local t = max(2, S(3))
    Shapes.frame(bb, floor(x - t), floor(y - t), floor(w + 2 * t), floor(h + 2 * t), t, c.fill)
end

------------------------------------------------------------------------------
-- The screens' shared parts (ink/cards/ui/base.lua)
------------------------------------------------------------------------------

local Screens = {}
Cards.Screens = Screens

-- An icon as a mask, from this theme's own.
function Screens.iconMask(_self, name, sz) return Icons.mask(name, sz) or nil end

function Screens.iconPill(_self, bb, x, y, w, h, name, label, style, pt)
    local variant = STYLES[style] or "soft"
    local r = Cards.pill(bb, x, y, w, h, "", style)
    local role = Widgets.textRole(variant)
    local spec, isz, gap = pillSpec(pt), S(floor((pt or 15) * 1.35)), S(8)
    local tw = min(Text.width(spec, label), w - isz - gap - S(16))
    local ix = x + floor((w - isz - gap - tw) / 2)
    Icons.draw(bb, name, ix, y + floor((h - isz) / 2), isz, role, role == "ink" and "accent" or nil)
    Draw.left(bb, spec, label, ix + isz + gap, y, tw + 1, h, role)
    return r
end

-- A screen's name in the room it has.
function Screens.paintTitle(bb, title, x, y, room, h) Draw.title(bb, title, x, y, room, h, 23) end

function Screens.topBar(self, bb, x, y, title, actions, back, _keeps, subtitle)
    local h, gap = S(38), S(8)
    local top_h = self.top_h - (Skin.solar() and Draw.ruleHeight() or 0)
    local py = y + floor((top_h - h) / 2)
    Draw.band(bb, x, y, self.sw, self.top_h)
    local right = x + self.sw - self.pad
    local function put(label, icon, variant, fn, hold)
        local w = Draw.buttonWidth(label, icon)
        if not label then w = S(42) end
        right = right - w
        Draw.button(bb, right, py, w, h, label, icon, variant)
        self:hit({ x = right, y = py, w = w, h = h }, fn, hold)
        right = right - gap
    end
    put(_("Close"), nil, "primary", function() self:closeAll() end)
    for i = #(actions or {}), 1, -1 do
        local a = actions[i]
        local label, plus = a[1], nil
        if label and label:find("^%+ ") then label, plus = label:sub(3), "plus" end
        put(label, a.icon or plus, a[1] and "chip" or "icon", a[2], a.hold)
    end
    local tx = x + self.pad
    if back then
        Draw.button(bb, tx, py, h, h, nil, "back", Skin.style() and "icon" or "icon_on")
        self:hit({ x = x, y = y, w = h + 2 * self.pad, h = self.top_h }, back)
        tx = tx + h + S(12)
    end
    local room = max(S(40), right - tx)
    if subtitle then
        -- (where the classic ones are, as a screen may add lines under them)
        local mid = y + floor(top_h / 2)
        Draw.left(bb, Text.spec("display", 18, true, 1), title, tx, mid - S(Skin.solar() and 22 or 23), room, S(26), "ink")
        Draw.left(bb, Text.spec("mono", 12), subtitle, tx, mid + S(4), room, S(18), "muted")
    else
        Screens.paintTitle(bb, title, tx, y, room, top_h)
    end
    Draw.rule(bb, x, y + self.top_h, self.sw, title)
    return room
end

function Screens.pager(self, bb, x, y, page, pages, go)
    if pages <= 1 then return end
    local side, w = S(42), S(70)
    if page > 1 then
        Draw.button(bb, x + self.pad, y, w, side, nil, "back", "icon")
        self:hit({ x = x + self.pad, y = y, w = w, h = side }, function() go(-1) end, function() go(1 - page) end)
        self.hits[#self.hits].tag = "prev"
    end
    if page < pages then
        local rx = x + self.sw - self.pad - w
        Draw.button(bb, rx, y, w, side, nil, "forward", "icon_on")
        self:hit({ x = rx, y = y, w = w, h = side }, function() go(1) end, function() go(pages - page) end)
        self.hits[#self.hits].tag = "next"
    end
    Screens.pageMark(bb, x + w + 2 * self.pad, y, self.sw - 2 * (w + 2 * self.pad), side, page, pages)
end

-- Which page this is, in the middle of a box.
function Screens.pageMark(bb, x, y, w, h, page, pages)
    Draw.centred(bb, Text.spec("mono", 15, true), require("ink/ui/cyber/sheets").sector(page, pages), x, y, w, h, "muted")
end

------------------------------------------------------------------------------
-- The annotation browser's own parts (ink/annot/browser.lua)
------------------------------------------------------------------------------

local Browser = {}
Cards.Browser = Browser

-- One line of a passage, lit as the book shows it: a highlight keeps its colour
-- and its words are dark or light, whichever reads on it.
function Browser.paintLit(_self, bb, x, y, text, w, lh, pt, passage)
    local drawer, fg = passage.drawer, nil
    local ink = passage.ink
    if drawer == "lighten" or drawer == "invert" then
        local rgb = drawer == "invert" and Skin.get().rgb.ink or ink.rgb
        fill(bb, floor(x - S(4)), floor(y + S(2)), floor(w + S(8)), lh - S(4), made(rgb))
        fg = made(Color.readableOn(rgb, { 0, 0, 0 }, { 255, 255, 255 }))
    end
    Cards.text(bb, text, x, y + lh / 2, pt, fg)
    if drawer == "underscore" or drawer == "strikeout" then
        local yy = drawer == "underscore" and (y + lh - S(6)) or floor(y + lh / 2 - S(2))
        fill(bb, floor(x), floor(yy), floor(w), max(2, S(3)), ink.fill)
    end
end

-- A colour to pick: a square of it, in a frame when picked.
function Browser.colourMark(_self, bb, mx, my, rr, on, col)
    local r = rr - S(3)
    fill(bb, mx - r, my - r, 2 * r, 2 * r, col.fill)
    Shapes.frame(bb, mx - rr, my - rr, 2 * rr, 2 * rr, on and S(3) or max(1, S(1)), Skin.c(on and "ink" or "line"))
end

Skin.restyle(Cards, "ink/ui/solar/cards", { "cutFor", "disc", "ring", "pattern", "badgeShape", "seal", "fold", "maskFrame" })
Skin.restyle(Screens, "ink/ui/solar/cards", { "paintTitle", "pageMark" }, "Screens")
Skin.restyle(Browser, "ink/ui/solar/cards", { "colourMark" }, "Browser")
Skin.restyle(Cards, "ink/ui/comic/cards", { "cutFor", "foldLine", "disc", "ring", "pattern", "badgeShape", "seal", "maskFrame" })
Skin.restyle(Screens, "ink/ui/comic/cards", { "paintTitle" }, "Screens")
Skin.restyle(Browser, "ink/ui/comic/cards", { "colourMark" }, "Browser")

return Cards
