--[[
The parts of the Cards screens the Comic theme has its own of (see
ink/ui/cyber/cards.lua): a locked side in rays and tone under a burst, how many
are due on a burst, and round colours.
]]

local Base = require("ink/ui/cyber/shapes")
local Skin = require("ink/ui/skin")
local Solar = require("ink/ui/solar/cards")
local Tone = require("ink/ui/comic/tone")

local floor, max, min = math.floor, math.max, math.min
local S = Skin.px

local Cards = { Browser = {}, Screens = {} }

-- How far a box leans: only one the size of a button.
function Cards.cutFor(w, h)
    if w < S(40) or h < S(14) or h > S(52) then return 0, "tb" end
    return min(Skin.size("cut_small"), floor(h / 3)), "r"
end

-- The fold is a row of dashes.
function Cards.foldLine(bb, x, y, w, color)
    local t, dash, gap = max(2, S(2)), S(12), S(8)
    for dx = 0, w - dash, dash + gap do Base.fill(bb, x + dx, y - floor(t / 2), dash, t, color) end
end

function Cards.Screens.paintTitle(bb, title, x, y, room, h) require("ink/ui/comic/draw").name(bb, title, x, y, room, h, 25) end

Cards.disc, Cards.ring = Solar.disc, Solar.ring

-- The locked side: tone in the deck's colour.
function Cards.pattern(bb, x, y, w, h, c) Tone.dots(bb, x, y, w, h, c.tint, S(16), 0.85) end

function Cards.badgeShape(bb, x, y, w, h, color)
    local mx, my = S(9), S(7)
    Tone.burst(bb, x - mx, y - my, w + 2 * mx, h + 2 * my, color, "ink", 11)
end

-- The seal is a burst with the letter in it.
function Cards.seal(bb, cx, cy, r)
    local w, h = floor(r * 3.6), floor(r * 2.7)
    Tone.burst(bb, cx - floor(w / 2) + S(4), cy - floor(h / 2) + S(4), w, h, "ink", "ink", 14)
    Tone.burst(bb, cx - floor(w / 2), cy - floor(h / 2), w, h, "bg", "ink", 14, S(3))
end

function Cards.maskFrame(bb, x, y, w, h, c)
    local t = S(3)
    Base.frame(bb, floor(x - 2 * t), floor(y - 2 * t), floor(w + 4 * t), floor(h + 4 * t), t, c.fill)
end

Cards.Browser.colourMark = Solar.Browser.colourMark

return Cards
