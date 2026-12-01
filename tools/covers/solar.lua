--[[
Renders SolarUI's eight Art Nouveau notebook boards and eight drawing frames
(SolarUI.koplugin's art/inkcovers.lua and art/inkframes.lua) once, on
KOReader's own SVG renderer, into pictures Ink Away ships: the boards at the
cover's size (ink/data/covers/), the frames at the 2:3 frame cover's size with
their windows see-through (ink/data/frames/), and what Ink Away needs to know
of each (the plate a board's name goes on, a frame's window) in
ink/data/covers/solar.lua. Run again whenever SolarUI's art changes:

    cd <emulator>/koreader && ./luajit <ink-away>/tools/covers/solar.lua <SolarUI> <ink-away>
]]

local SOLAR, INK = arg[1], arg[2]
assert(SOLAR and INK, "usage: solar.lua <SolarUI repo> <ink-away repo>")
dofile(SOLAR .. "/tests/kit.lua").boot(SOLAR)
local Blitbuffer = require("ffi/blitbuffer")
local RenderImage = require("ui/renderimage")
local Svg = require("solarui/art/svg")
local InkCovers = require("solarui/art/inkcovers")
local InkFrames = require("solarui/art/inkframes")

-- Ink Away's cover sizes (ink/notebookcover.lua, ink/framecover.lua)
local CW, CH = 480, 672
local FW, FH = 480, 720
local SW, SH = 300, 450   -- SolarUI's board canvas

local tmp = (os.getenv("TMPDIR") or "/tmp") .. "/inkaway-solar.svg"
local function raster(doc, w, h)
    local f = assert(io.open(tmp, "w"))
    f:write(doc)
    f:close()
    return assert(RenderImage:renderSVGImageFile(tmp, w, h, 1), "not rendered")
end

local out = { boards = {}, frames = {} }
os.execute(string.format("mkdir -p '%s/ink/data/covers' '%s/ink/data/frames'", INK, INK))
local kx, ky = CW / SW, CH / SH
for _, l in ipairs(InkCovers.LOOKS) do
    if l.draw then
        local doc = Svg.document(CW, CH, string.format('<g transform="scale(%.5f %.5f)">%s</g>', kx, ky, l.draw()))
        local img = raster(doc, CW, CH)
        -- (opaque, on white)
        local bb = Blitbuffer.new(CW, CH, Blitbuffer.TYPE_BBRGB32)
        bb:paintRectRGB32(0, 0, CW, CH, Blitbuffer.ColorRGB32(0xFF, 0xFF, 0xFF, 0xFF))
        bb:alphablitFrom(img, 0, 0, 0, 0, CW, CH)
        bb:writePNG(string.format("%s/ink/data/covers/solar-%s.png", INK, l.id))
        local p = l.plate
        out.boards[#out.boards + 1] = string.format(
            '    { key = "solar_%s", name = %q, file = "solar-%s.png", plate = { %d, %d, %d, %d }, ink = %q },',
            l.id, l.name, l.id, math.floor(p[1] * kx + 0.5), math.floor(p[2] * ky + 0.5),
            math.floor(p[3] * kx + 0.5), math.floor(p[4] * ky + 0.5), l.ink)
        img:free(); bb:free()
    end
end
for _, l in ipairs(InkFrames.LOOKS) do
    local img = raster(Svg.document(FW, FH, InkFrames.svg(l.id, FW, FH)), FW, FH)
    img:writePNG(string.format("%s/ink/data/frames/solar-%s.png", INK, l.id))
    local x, y, w, h = InkFrames.window(l.id, FW, FH)
    out.frames[#out.frames + 1] = string.format(
        '    { key = "solar_%s", name = %q, file = "solar-%s.png", window = { %d, %d, %d, %d } },',
        l.id, l.name, l.id, x, y, w, h)
    img:free()
end
local f = assert(io.open(INK .. "/ink/data/covers/solar.lua", "w"))
f:write("-- SolarUI's boards and frames as Ink Away ships them (made by tools/covers/solar.lua).\n")
f:write("-- Boards: the plate the name goes on (x, y, w, h on the 480 x 672 cover) and its ink.\n")
f:write("-- Frames: the window the drawing goes in (on the 480 x 720 frame cover).\n")
f:write("return {\n  boards = {\n" .. table.concat(out.boards, "\n") .. "\n  },\n  frames = {\n" .. table.concat(out.frames, "\n") .. "\n  },\n}\n")
f:close()
print("boards", #out.boards, "frames", #out.frames)
