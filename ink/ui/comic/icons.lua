--[[
Icons in the Comic theme: Ink Away's own in a bolder line, over a patch of colour
that lies a little off, as in a comic printed in a hurry. The patch is what the
lines enclose; an icon that encloses little has its own lines for a patch.
]]

local Blitbuffer = require("ffi/blitbuffer")
local ffi = require("ffi")
local Icons = require("ink/ui/cyber/icons")
local Skin = require("ink/ui/skin")

local floor, max = math.floor, math.max

local Own = {}

local made = {}   -- a mask of ink/ui/cyber/icons.lua -> { bold, patch }

-- The mask with its lines `t` px thicker.
local function bolder(m, t)
    local w, h = m:getWidth(), m:getHeight()
    local out = Blitbuffer.new(w, h, Blitbuffer.TYPE_BB8)
    out:blitFrom(m, 0, 0, 0, 0, w, h)
    local a, b = ffi.cast("uint8_t*", m.data), ffi.cast("uint8_t*", out.data)
    local as, bs = tonumber(m.stride), tonumber(out.stride)
    for y = 0, h - 1 do
        for x = 0, w - 1 do
            local v = b[y * bs + x]
            if x >= t and a[y * as + x - t] > v then v = a[y * as + x - t] end
            if y >= t and a[(y - t) * as + x] > v then v = a[(y - t) * as + x] end
            b[y * bs + x] = v
        end
    end
    return out
end

-- What the lines enclose: everything the outside cannot be reached from.
local function enclosed(m)
    local w, h = m:getWidth(), m:getHeight()
    local a, as = ffi.cast("uint8_t*", m.data), tonumber(m.stride)
    local seen = ffi.new("uint8_t[?]", w * h)
    local stack, n = ffi.new("int32_t[?]", w * h + 2 * (w + h) + 4), 0
    local function visit(x, y)
        if x < 0 or y < 0 or x >= w or y >= h then return end
        local i = y * w + x
        if seen[i] == 0 and a[y * as + x] < 110 then
            seen[i] = 1
            stack[n] = i
            n = n + 1
        end
    end
    for x = 0, w - 1 do visit(x, 0); visit(x, h - 1) end
    for y = 0, h - 1 do visit(0, y); visit(w - 1, y) end
    while n > 0 do
        n = n - 1
        local i = stack[n]
        local x, y = i % w, floor(i / w)
        visit(x - 1, y); visit(x + 1, y); visit(x, y - 1); visit(x, y + 1)
    end
    local out = Blitbuffer.new(w, h, Blitbuffer.TYPE_BB8)
    out:fill(Blitbuffer.COLOR_BLACK)
    local b, bs, held = ffi.cast("uint8_t*", out.data), tonumber(out.stride), 0
    for y = 0, h - 1 do
        for x = 0, w - 1 do
            if seen[y * w + x] == 0 then
                b[y * bs + x] = 255
                if a[y * as + x] < 110 then held = held + 1 end
            end
        end
    end
    if held < w * h * 0.06 then out:free(); return nil end
    return out
end

-- The two layers of an icon, made once for each size.
local function layers(name, size)
    local m = Icons.mask(name, size)
    if not m then return nil end
    local l = made[m]
    if not l then
        l = { bold = bolder(m, max(1, floor(size / 30 + 0.5))) }
        l.patch = enclosed(m) or l.bold
        made[m] = l
    end
    return l
end

-- Draw icon `name` as Icons.draw does. In ink it lies on its patch of colour; in
-- any other colour (on a button in the accent) it is lines alone.
function Own.draw(bb, name, x, y, size, color)
    size = max(8, floor(size))
    x, y = floor(x), floor(y)
    local l = layers(name, size)
    if not l then return false end
    if (color or "ink") == "ink" then
        local off = max(1, floor(size / 11 + 0.5))
        Icons.blit(bb, l.patch, x + off, y + off, Skin.c("tint"))
    end
    Icons.blit(bb, l.bold, x, y, Skin.c(color or "ink"))
    return true
end

return Own
