--[[
A piece of a scaled page, exactly as it is in the whole page scaled.

KOReader scales a whole buffer. Scaling just a crop of the page instead rounds
the crop's size, which can land a line of the ruling a pixel off, so the page had
to be scaled whole again after erasing: slow on a large screen, and the pen waits
for it. MuPDF's scaler takes a clip, and works out only the pixels inside it.

Scaler.piece returns nil where that can't be used (another kind of buffer,
KOReader's nearest neighbour scaling, a MuPDF without it): the caller then scales
a crop as before.
]]

local Scaler = {}

local ok_ffi, ffi = pcall(require, "ffi")
local Blitbuffer = require("ffi/blitbuffer")
local logger = require("logger")

local lib, ctx, Mupdf   -- lib: nil not tried yet, false not there

local function load()
    if lib ~= nil then return lib end
    lib = false
    if not ok_ffi then return false end
    pcall(function()
        Mupdf = require("ffi/mupdf")
        local l = ffi.loadlib("wrap-mupdf")
        -- (the calls must all be there; a missing one raises here)
        for _i, name in ipairs({ "fz_scale_pixmap", "mupdf_new_pixmap_with_data", "fz_pixmap_samples",
                "fz_pixmap_width", "fz_pixmap_height", "fz_pixmap_components", "fz_drop_pixmap",
                "fz_device_gray", Mupdf.bgr and "fz_device_bgr" or "fz_device_rgb" }) do
            assert(l[name] ~= nil)
        end
        ffi.new("fz_irect")
        -- KOReader keeps its MuPDF context to itself, except on a document
        local doc = Mupdf.openDocumentFromText("<p></p>", "html")
        ctx = doc.ctx
        doc:close()
        if ctx ~= nil then lib = l end
    end)
    logger.info("Ink Away: pieces of a scaled page", lib and "are scaled alone" or "can't be scaled alone")
    return lib
end

-- Hand the box (x, y, w, h) of `bb` scaled to dw x dh to `use`, as a buffer that
-- is gone once it returns. Returns true, or nil when it couldn't be made.
function Scaler.piece(bb, dw, dh, x, y, w, h, use)
    local typ = bb:getType()
    local grey = typ == Blitbuffer.TYPE_BB8
    if not grey and typ ~= Blitbuffer.TYPE_BBRGB32 then return nil end
    if x < 0 or y < 0 or w < 1 or h < 1 or x + w > dw or y + h > dh then return nil end
    local M = load()
    if not M then return nil end
    if G_reader_settings and G_reader_settings:isTrue("legacy_image_scaling") then return nil end
    local cs
    if grey then cs = M.fz_device_gray(ctx)
    elseif Mupdf.bgr then cs = M.fz_device_bgr(ctx)
    else cs = M.fz_device_rgb(ctx) end
    local src = M.mupdf_new_pixmap_with_data(ctx, cs, bb:getWidth(), bb:getHeight(), nil, grey and 0 or 1,
        tonumber(bb.stride), ffi.cast("unsigned char*", bb.data))
    if src == nil then return nil end
    local clip = ffi.new("fz_irect", { x, y, x + w, y + h })
    local out = M.fz_scale_pixmap(ctx, src, 0, 0, dw, dh, clip)
    M.fz_drop_pixmap(ctx, src)
    if out == nil then return nil end
    local done
    if M.fz_pixmap_width(ctx, out) == w and M.fz_pixmap_height(ctx, out) == h
            and M.fz_pixmap_components(ctx, out) == (grey and 1 or 4) then
        use(Blitbuffer.new(w, h, typ, M.fz_pixmap_samples(ctx, out)))
        done = true
    end
    M.fz_drop_pixmap(ctx, out)
    return done
end

return Scaler
