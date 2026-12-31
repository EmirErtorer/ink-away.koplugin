--[[
The parts of the grid of cards the Comic theme has its own of (see
ink/ui/cyber/thumbgrid.lua): covers that throw a hard shadow, folders as the
covers of a comic, and a speech bubble where there is nothing to show.
]]

local _ = require("ink/l10n")
local Color = require("ink/ui/cyber/color")
local Base = require("ink/ui/cyber/shapes")
local Draw = require("ink/ui/cyber/draw")
local Skin = require("ink/ui/skin")
local Text = require("ink/ui/cyber/text")
local Tone = require("ink/ui/comic/tone")

local floor, max, min = math.floor, math.max, math.min
local S = Skin.px
local fill = Base.fill

local Grid = {}

function Grid.backButton(bb, x, y, h) Draw.button(bb, x, y, h, h, nil, "nav_prev", "icon") end

-- The screen's name, on the band of its header.
function Grid.paintTitle(bb, title, x, y, room, h) require("ink/ui/comic/draw").name(bb, title, x, y, room, h, 26) end

-- The box of a cover, its picture painted already, or of an empty card.
function Grid.cardFrame(bb, x, y, w, h, soft)
    local t, d = Skin.size("stroke"), S(4)
    if soft then
        fill(bb, x, y, w, h, Skin.c("soft"))
        Tone.fade(bb, x, y, w, h, "tone", "corner", S(9))
        return Base.frame(bb, x, y, w, h, t, Skin.c("ink"))
    end
    local c = Skin.c("shade")
    fill(bb, x + w, y + d, d, h, c)
    fill(bb, x + d, y + h, w - d, d, c)
    Base.frame(bb, x, y, w, h, t, Skin.c("ink"))
end

function Grid.selectedFrame(bb, x, y, w, h)
    local m, t = S(6), S(4)
    Base.frame(bb, x - m, y - m, w + 2 * m, h + 2 * m, t, Skin.c("accent"))
end

-- A lighter shade of a colour the reader chose, for the rays on it.
local function paler(rgb) return Skin.show(Color.mix(rgb, { 255, 255, 255 }, 0.35)) end

-- A folder: the cover of a comic. Its masthead says what it is, the icon goes off
-- in the middle, and the price in its corner is how many things are in it.
function Grid.folder(bb, it, x, y, w, h)
    local G = require("ink/ui/cyber/thumbgrid")
    local rgb, icon = G.lookOf(it)
    local t, d = Skin.size("stroke"), S(5)
    local ink = Skin.c("ink")
    fill(bb, x + d, y + d, w - d, h - d, Skin.c("shade"))
    w, h = w - d, h - d
    local head = S(24)
    fill(bb, x, y, w, h, rgb and Skin.show(rgb) or Skin.c("cover"))
    Tone.rays(bb, x, y + head, w, h - head, rgb and paler(rgb) or "cover_ray", 11)
    fill(bb, x, y, w, head, Skin.c("accent"))
    fill(bb, x, y + head - t, w, t, ink)
    Draw.centred(bb, Text.spec("title", 14, true, 2), _("Folder"), x + S(4), y, w - S(8), head - t, "on_accent")
    local room = h - head
    local bw, bh = floor(min(w * 0.86, room * 1.05)), floor(min(room * 0.8, w * 0.72))
    local bx, by = x + floor((w - bw) / 2), y + head + floor((room - bh) / 2) - S(2)
    Tone.burst(bb, bx, by, bw, bh, "bg", "ink", 14)
    Draw.icon(bb, icon, bx, by, bw, bh, floor(bh * 0.44), "ink")
    local n = G.countOf(it)
    if n then
        local s = S(n > 99 and 34 or 28)
        Tone.burst(bb, x + w - s - S(2), y + h - s - S(2), s, s, "pop", "ink", 9)
        Draw.centred(bb, Text.spec("title", n > 99 and 11 or 13, true), tostring(n), x + w - s - S(2), y + h - s - S(2), s, s, "on_plate")
    end
    Base.frame(bb, x, y, w, h, t, ink)
end

-- A burst over the words, which are in a speech bubble.
function Grid.emptyHead() return S(96) end
function Grid.emptyBox(bb, x, y, w, h)
    local t, r, tail = Skin.size("bold"), S(26), S(26)
    local top = y + S(74)
    local bh = h - S(74)
    local ink, bg = Skin.c("ink"), Skin.c("bg")
    local Round = require("ink/ui/solar/shapes")
    Tone.fade(bb, x + S(8), top + S(8), w, bh, "tone", "corner", S(9))
    Round.chamferBox(bb, x, top, w, bh, r, "trbl", t, bg, ink)
    -- (its tail, drawn over the bubble's own line)
    local tx, ty = x + floor(w * 0.24), top + bh - t
    for i = 0, tail - 1 do
        local left, right = tx - floor(i * 0.35), tx + floor(tail * (1 - i / tail))
        fill(bb, left - t, ty + i, right - left + 2 * t, 1, ink)
        if i < tail - t then fill(bb, left, ty + i, max(0, right - left), 1, bg) end
    end
    local s = S(78)
    Tone.burst(bb, x + floor((w - s * 1.3) / 2), y, floor(s * 1.3), s, "pop", "ink", 13, S(3))
    Draw.icon(bb, "inbox", x, y, w, s, S(32), "on_plate")
end

return Grid
