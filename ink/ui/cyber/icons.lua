--[[
The themes' icons, drawn in any colour: Cyber's square ones (ink/icons/cyber) and
Solar's round ones, which are SolarUI's (ink/icons/solar). Each is turned once per size into a mask of where its lines are, and
reused. An icon may have a second layer (<name>.accent.svg: a tip, a light)
drawn over it in another colour. A name the theme has no icon for falls back on
the classic one.
]]

local Blitbuffer = require("ffi/blitbuffer")
local RenderImage = require("ui/renderimage")
local lfs = require("libs/libkoreader-lfs")
local Color = require("ink/ui/cyber/color")
local Skin = require("ink/ui/skin")

local Icons = {}

local DIR = (debug.getinfo(1, "S").source:match("^@(.*/)ui/cyber/icons%.lua$") or "./ink/") .. "icons/"
local masks = { cyber = {}, solar = {}, comic = {} }   -- theme -> "name|size" -> a mask, or false when there is none

-- The file of icon `name`, or nil (an accent layer most icons lack).
local function fileOf(name)
    if name:find("/", 1, true) then return name end
    local own = DIR .. Skin.id() .. "/" .. name .. ".svg"
    if lfs.attributes(own, "mode") == "file" then return own end
    if name:find(".accent", 1, true) then return nil end
    -- (Ink Away's own, and for the ones only the themes have, Cyber's)
    for _i, file in ipairs({ DIR .. name .. ".svg", DIR .. "cyber/" .. name .. ".svg" }) do
        if lfs.attributes(file, "mode") == "file" then return file end
    end
end

-- The icon as a mask: 255 where its lines are, 0 elsewhere.
local function render(file, size)
    local raw, straight = RenderImage:renderSVGImageFile(file, size, size)
    if not raw then return false end
    local w, h = raw:getWidth(), raw:getHeight()
    local mask = Blitbuffer.new(w, h, Blitbuffer.TYPE_BB8)
    mask:fill(Blitbuffer.COLOR_WHITE)
    if straight then mask:alphablitFrom(raw, 0, 0, 0, 0, w, h)
    else mask:pmulalphablitFrom(raw, 0, 0, 0, 0, w, h) end
    raw:free()
    -- (the pixels themselves turned over; invert() only sets a flag some
    -- builds' blitters ignore)
    mask:invertRect(0, 0, w, h)
    return mask
end

-- The kept mask of an icon at a size, or false.
local function maskOf(name, size)
    local key, kept = name .. "|" .. size, masks[Skin.id()]
    if kept[key] == nil then
        local file = fileOf(name)
        local ok, m = pcall(function() return file and render(file, size) end)
        kept[key] = ok and m or false
    end
    return kept[key]
end

-- The mask of icon `name` (255 where its lines are), or false; not to be freed.
function Icons.mask(name, size) return maskOf(name, size) end

-- Is there an icon called `name`?
function Icons.has(name) return name ~= nil and fileOf(name) ~= nil end

-- Paint a mask (where it is 255) in a colour at (x, y).
function Icons.blit(bb, m, x, y, color)
    local w, h = m:getWidth(), m:getHeight()
    if Color.isRGB(color) then bb:colorblitFromRGB32(m, x, y, 0, 0, w, h, color)
    else bb:colorblitFrom(m, x, y, 0, 0, w, h, color) end
end

-- Draw icon `name` at size x size with its top left at (x, y), its second layer
-- in `accent` (`color` when not given).
function Icons.draw(bb, name, x, y, size, color, accent)
    size = math.max(8, math.floor(size))
    x, y, color = math.floor(x), math.floor(y), Skin.c(color or "ink")
    local m = maskOf(name, size)
    if not m then return false end
    Icons.blit(bb, m, x, y, color)
    local a = not name:find("/", 1, true) and maskOf(name .. ".accent", size)
    if a then Icons.blit(bb, a, x, y, accent and Skin.c(accent) or color) end
    return true
end

Skin.restyle(Icons, "ink/ui/comic/icons", { "draw" })

return Icons
