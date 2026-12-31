--[[
The Solar theme's drawings, made as pictures: each is drawn as SVG in the theme's
colours at exactly the size asked for, made into a picture once and kept, so that
from then on it is only blended in. A drawing may reach past the box it is given:
it is made with room around it and trimmed to what was drawn.

On a grey screen, and in black and white, a picture is kept in grey, half the
memory of a colour one. In black and white a drawing is ink outlines on the page.
]]

local Blitbuffer = require("ffi/blitbuffer")
local RenderImage = require("ui/renderimage")
local ffi = require("ffi")
local Color = require("ink/ui/cyber/color")
local Drawings = require("ink/ui/solar/drawings")
local Skin = require("ink/ui/skin")
local Svg = require("ink/ui/solar/svg")

local Art = {}

local floor, max, min = math.floor, math.max, math.min

local ROLES = { "ink", "bg", "muted", "line", "soft", "accent", "accent2", "leaf", "stem", "gold", "pale", "bloom", "bloom2",
    "sky", "sage", "glass", "cream" }

local MAX_BYTES = 1.5 * 1024 * 1024   -- what the kept pictures may take together

-- The kinds of buffer a picture can be blended straight into: in any other
-- KOReader's blending ends the program.
local DIRECT = { [Blitbuffer.TYPE_BB8] = true, [Blitbuffer.TYPE_BBRGB16] = true, [Blitbuffer.TYPE_BBRGB32] = true }

local sprites, order, bytes = {}, {}, 0   -- key -> { bb, dx, dy, bytes } or false; the keys, oldest first
local key_now, palette                    -- the look they were drawn for, and its colours

-- Forget every picture (the look changed, or Ink Away closes).
function Art.free()
    for _k, s in pairs(sprites) do if s then s.bb:free() end end
    sprites, order, bytes, palette = {}, {}, 0, nil
end

-- How many bytes the kept pictures take.
function Art.held() return bytes end

-- The roles as "#RRGGBB" to paint with, for the look in use.
local function colours()
    local t = Skin.get()
    if t.key ~= key_now then Art.free(); key_now = t.key end
    if not palette then
        palette = {}
        for _i, role in ipairs(ROLES) do
            local c = t.rgb[role] or t.rgb.ink
            palette[role] = Color.hex(t.night and { 255 - c[1], 255 - c[2], 255 - c[3] } or c)
        end
    end
    return palette
end

-- A drawing in black and white: every outline and every ink fill in ink, any
-- other fill the page, so there is no grey to leave a ghost.
local function monochrome(svg, c)
    svg = svg:gsub('stroke="#%x%x%x%x%x%x"', 'stroke="' .. c.ink .. '"')
    return (svg:gsub('fill="(#%x%x%x%x%x%x)"', function(hex) return 'fill="' .. (hex == c.ink and c.ink or c.bg) .. '"' end))
end

-- The file a drawing goes through on its way to the renderer, in memory where
-- the system has a folder there.
local scratch
local function scratchPath()
    if scratch then return scratch end
    local lfs = require("libs/libkoreader-lfs")
    if lfs.attributes("/dev/shm", "mode") == "directory" then
        local f = io.open("/dev/shm/inkaway-art.svg", "w")
        if f then f:close(); scratch = "/dev/shm/inkaway-art.svg"; return scratch end
    end
    local dir = require("datastorage"):getDataDir() .. "/cache"
    if lfs.attributes(dir, "mode") ~= "directory" then lfs.mkdir(dir) end
    scratch = dir .. "/inkaway-art.svg"
    return scratch
end

-- The box in a 32-bit picture holding everything that is not see-through.
local function bounds(bb)
    local p, stride = ffi.cast("uint8_t*", bb.data) + 3, tonumber(bb.stride)
    local w, h = bb:getWidth(), bb:getHeight()
    local x0, y0, x1, y1 = w, h, -1, -1
    for y = 0, h - 1 do
        local row, first = p + y * stride, nil
        for x = 0, w - 1 do if row[x * 4] ~= 0 then first = x; break end end
        if first then
            local last = first
            for x = w - 1, first, -1 do if row[x * 4] ~= 0 then last = x; break end end
            if first < x0 then x0 = first end
            if last > x1 then x1 = last end
            if y < y0 then y0 = y end
            y1 = y
        end
    end
    if x1 < 0 then return nil end
    return x0, y0, x1 - x0 + 1, y1 - y0 + 1
end

-- The part (x, y, w, h) of a 32-bit picture as a picture of its own: in colour,
-- or in grey with its alpha.
local function cut(bb, x, y, w, h, grey)
    if not grey then
        local out = Blitbuffer.new(w, h, Blitbuffer.TYPE_BBRGB32)
        out:blitFrom(bb, 0, 0, x, y, w, h)
        return out
    end
    local out = Blitbuffer.new(w, h, Blitbuffer.TYPE_BB8A)
    local from, to = ffi.cast("uint8_t*", bb.data), ffi.cast("uint8_t*", out.data)
    local fs, ts = tonumber(bb.stride), tonumber(out.stride)
    for j = 0, h - 1 do
        local a, b = from + (y + j) * fs + x * 4, to + j * ts
        for i = 0, w - 1 do
            b[i * 2], b[i * 2 + 1] = a[i * 4 + 1], a[i * 4 + 3]   -- (its colours are greys already)
        end
    end
    return out
end

-- Draw `name` for a w x h pixel box from a vw x vh canvas.
local function render(name, w, h, vw, vh, param)
    local draw, c, t = Drawings[name], colours(), Skin.get()
    if not draw or w < 1 or h < 1 then return false end
    local zoom = min(w / vw, h / vh)
    local pad = math.ceil(max(8, min(40, min(vw, vh) * .4)) * zoom)
    local W, H = w + 2 * pad, h + 2 * pad
    local body = draw(c, vw, vh, param)
    if t.mono then body = monochrome(body, c) end
    local f = io.open(scratchPath(), "w")
    if not f then return false end
    f:write(Svg.document(W, H, string.format('<g transform="translate(%.2f %.2f) scale(%.4f)">%s</g>',
        pad + (w - vw * zoom) / 2, pad + (h - vh * zoom) / 2, zoom, body)))
    f:close()
    local bb = RenderImage:renderSVGImageFile(scratchPath(), W, H, 1)
    if not bb then return false end
    local x, y, bw, bh = bounds(bb)
    if not x then bb:free(); return false end
    local grey = t.mono or not t.colour
    local out = cut(bb, x, y, bw, bh, grey)
    bb:free()
    return { bb = out, dx = x - pad, dy = y - pad, bytes = bw * bh * (grey and 2 or 4) }
end

-- The kept picture of a drawing, made the first time it is asked for: { bb, dx,
-- dy } (where its corner lies from the box's), or false.
local function sprite(name, w, h, vw, vh, param)
    colours()
    local key = table.concat({ name, w, h, floor(vw), param or "" }, "|")
    local s = sprites[key]
    if s ~= nil then return s end
    local ok, made = pcall(render, name, w, h, vw, vh, param)
    s = ok and made or false
    sprites[key] = s
    order[#order + 1] = key
    bytes = bytes + (s and s.bytes or 0)
    while bytes > MAX_BYTES and #order > 1 do
        local old = table.remove(order, 1)
        local o = sprites[old]
        if o then o.bb:free(); bytes = bytes - o.bytes end
        sprites[old] = nil
    end
    return s
end

-- Blend a picture into bb with its corner at (x, y).
local function blend(bb, s, x, y)
    local w, h = s:getWidth(), s:getHeight()
    if DIRECT[bb:getType()] then return bb:alphablitFrom(s, x, y, 0, 0, w, h) end
    local tmp = Blitbuffer.new(w, h, Blitbuffer.TYPE_BBRGB32)
    tmp:blitFrom(bb, 0, 0, x, y, w, h)
    tmp:alphablitFrom(s, 0, 0, 0, 0, w, h)
    bb:blitFrom(tmp, x, y, 0, 0, w, h)
    tmp:free()
end

-- Draw `name` in the box w x h at (x, y). A canvas unit is a little over half a
-- base pixel, as in SolarUI, so a line is as bold here at the same size; `unit`
-- pixels for each instead when given.
function Art.draw(bb, name, x, y, w, h, param, unit)
    w, h = floor(w), floor(h)
    local k = unit or Skin.px(100) / 178
    local s = sprite(name, w, h, w / k, h / k, param)
    if s then blend(bb, s.bb, floor(x) + s.dx, floor(y) + s.dy) end
    return s and true or false
end

return Art
