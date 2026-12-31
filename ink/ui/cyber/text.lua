--[[
Text for the themes: a line measured and painted in any colour (KOReader's
own text path is grey only), with letter spacing, capitals the way each language
writes them, ellipsis and word wrap. Cyber's faces are Oxanium and, for figures
and small notes, Share Tech Mono; Solar's and Comic's are in their style.lua (all
in ink/fonts). Letters they lack come from KOReader's own fonts, or are put
together from a letter and its mark. Widths are kept per
face and string.

A spec, from Text.spec, is a face with how it is set: { face, tracking, caps,
height, ascent }.
]]

local Blitbuffer = require("ffi/blitbuffer")
local Font = require("ui/font")
local RenderText = require("ui/rendertext")
local TextWidget = require("ui/widget/textwidget")
local Utf8Proc = require("ffi/utf8proc")
local Case = require("ink/ui/cyber/case")
local Color = require("ink/ui/cyber/color")
local Skin = require("ink/ui/skin")
local Utf8Safe = require("ink/ui/cyber/utf8safe")

local Text = {}

local FILES = { display = "Oxanium-Bold", title = "Oxanium-SemiBold", body = "Oxanium-Regular", mono = "ShareTechMono-Regular" }
local SCALE = { display = 0.95, title = 0.95, body = 0.95, mono = 1 }   -- (Oxanium is wide for its size)

-- The folder of the fonts as seen from KOReader's: Font:getFace puts its own
-- fonts folder in front of every name in releases up to 2026.07.
local font_dir
local function fontDir()
    if font_dir then return font_dir end
    local ffiUtil = require("ffi/util")
    local lfs = require("libs/libkoreader-lfs")
    local here = debug.getinfo(1, "S").source:match("^@(.*/)ui/cyber/text%.lua$") or "./ink/"
    if here:sub(1, 1) ~= "/" then here = lfs.currentdir() .. "/" .. here:gsub("^%./", "") end
    local to = ffiUtil.realpath(here .. "fonts") or (here .. "fonts")
    local from = ffiUtil.realpath(require("fontlist").fontdir)
    if not from then font_dir = to .. "/"; return font_dir end
    local a, b, out, same = {}, {}, {}, 0
    for part in from:gmatch("[^/]+") do a[#a + 1] = part end
    for part in to:gmatch("[^/]+") do b[#b + 1] = part end
    while same < #a and same < #b and a[same + 1] == b[same + 1] do same = same + 1 end
    for _i = same + 1, #a do out[#out + 1] = ".." end
    for i = same + 1, #b do out[#out + 1] = b[i] end
    font_dir = table.concat(out, "/") .. "/"
    return font_dir
end

-- The face `role` ("display", "title", "body" or "mono") at `size`, KOReader's
-- own when the file cannot be read.
function Text.face(role, size)
    local file, style = FILES[role] .. ".ttf", Skin.style()
    if style then
        file = style.file(role, Text.language())
        if not file then return Font:getFace((role == "display" or role == "title") and "tfont" or "cfont", size) end
    end
    return Font:getFace(fontDir() .. file, size) or Font:getFace("cfont", size)
end

-- How much the face of a role is made larger or smaller than the size asked for,
-- as faces differ in how large they look.
function Text.scale(role)
    return (Skin.style() or { SCALE = SCALE }).SCALE[role]
end

-- The spec for `role` at `size` base pixels, in capitals with `caps`; `track`
-- adds base pixels between the letters.
local specs = {}
function Text.spec(role, size, caps, track)
    size = math.max(7, math.floor(size * Text.scale(role) + 0.5))
    local style = Skin.style()
    if style and not style.CAPS then caps, track = false, nil end   -- (Solar's letters stand as they are)
    local id = table.concat({ Skin.id(), role, size, caps and "c" or "", track or 0, Skin.px(100), style and Text.language() or "" }, "|")
    local f = specs[id]
    if f then return f end
    local face = Text.face(role, size)
    local height, ascent = face.ftsize:getHeightAndAscender()
    f = { role = role, size = size, face = face, tracking = track and Skin.px(track) or 0, caps = caps or false,
        height = math.ceil(height), ascent = math.ceil(ascent) }
    specs[id] = f
    return f
end

-- The language Ink Away is shown in.
function Text.language()
    local G = rawget(_G, "G_reader_settings")
    return G and G.readSetting and G:readSetting("language") or "en"
end

local ELLIPSIS = "…"
local widths = setmetatable({}, { __mode = "k" })   -- face spec -> { str -> width }

local byte = string.byte

-- The byte at `i` of `s` when it lies before `stop`, else 0x80 (a missing
-- continuation byte counts as an empty one).
local function cont(s, i, stop)
    return i < stop and byte(s, i) or 0x80
end

-- Decode a UTF-8 string into a list of code points: each lead byte (ASCII,
-- or 0xC2 to 0xF4) with the continuation bytes after it is one code point,
-- and a stray byte is skipped. (A loop over bytes, not gmatch, which LuaJIT
-- cannot compile: every line of text drawn went through it.)
local function codepoints(s)
    local out, n, i, len = {}, 0, 1, #s
    while i <= len do
        local b1 = byte(s, i)
        if b1 < 0x80 or (b1 >= 0xC2 and b1 <= 0xF4) then
            local j = i + 1
            while j <= len do
                local c = byte(s, j)
                if c < 0x80 or c > 0xBF then break end
                j = j + 1
            end
            local cp
            if b1 < 0x80 then cp = b1
            elseif b1 < 0xE0 then cp = (b1 - 0xC0) * 0x40 + cont(s, i + 1, j) - 0x80
            elseif b1 < 0xF0 then
                cp = (b1 - 0xE0) * 0x1000 + (cont(s, i + 1, j) - 0x80) * 0x40 + cont(s, i + 2, j) - 0x80
            else
                cp = (b1 - 0xF0) * 0x40000 + (cont(s, i + 1, j) - 0x80) * 0x1000
                    + (cont(s, i + 2, j) - 0x80) * 0x40 + cont(s, i + 3, j) - 0x80
            end
            n = n + 1
            out[n] = cp
            i = j
        else
            i = i + 1
        end
    end
    return out
end

-- The code points of a string measured or drawn lately (a line is measured
-- to fit, then drawn): kept for short strings, so the same line is decoded
-- once. The list given back is shared: read it, do not change it.
local decoded, decoded_n = {}, 0
local DECODED_MAX, DECODED_LEN = 512, 160
local function cpsOf(s)
    local cps = decoded[s]
    if cps then return cps end
    cps = codepoints(s)
    if #s <= DECODED_LEN then
        if decoded_n >= DECODED_MAX then decoded, decoded_n = {}, 0 end
        decoded[s] = cps
        decoded_n = decoded_n + 1
    end
    return cps
end

-- KOReader marks bold words inside a text with three characters (TextBoxWidget's "Poor Text
-- Formatting": the found word in search results): the text has marks, bold starts, bold ends.
-- They have no width and are never drawn.
local MARK_FIRST, BOLD_START, MARK_LAST = 0xFFF1, 0xFFF2, 0xFFF3
local MARKS = "\239\191[\177-\179]"

-- Does the string hold Hebrew or Arabic letters? Those need joining and right
-- to left order, which KOReader's shaping does and the glyph by glyph path
-- below does not.
local function isRTL(s)
    return s:find("[\214-\219]") ~= nil or s:find("\239[\172-\187]") ~= nil
end

local shaped = setmetatable({}, { __mode = "k" })   -- face -> { str -> shaped line }

local glyphs = setmetatable({}, { __mode = "k" })   -- face -> { code point -> glyph }
local GLYPHS_PER_FACE = 1024

-- Letters put together where a face has the letter and the mark but not the two as
-- one: the letter, the mark, and whether it goes under it or on its right.
local COMPOSED = {
    [0x11E] = { 0x47, 0x2D8 }, [0x11F] = { 0x67, 0x2D8 }, [0x130] = { 0x49, 0x2D9 },                      -- G g with a breve, I with a dot
    [0x15E] = { 0x53, 0xB8, "under" }, [0x15F] = { 0x73, 0xB8, "under" },                                 -- S s with a cedilla
    [0x104] = { 0x41, 0x2DB, "right" }, [0x118] = { 0x45, 0x2DB, "right" },                               -- A E with an ogonek
    [0x106] = { 0x43, 0xB4 }, [0x143] = { 0x4E, 0xB4 }, [0x15A] = { 0x53, 0xB4 }, [0x179] = { 0x5A, 0xB4 },   -- C N S Z with an acute
    [0x17B] = { 0x5A, 0x2D9 },                                                                            -- Z with a dot
}

local COMBINING = { [0x2D8] = 0x306, [0x2D9] = 0x307 }   -- the same mark where only that is there

-- A letter of COMPOSED as a glyph of its own, or nil when the face has it already
-- or lacks a part of it.
local function composed(face, cp)
    local parts = COMPOSED[cp]
    local ft = face.ftsize
    if not parts or not ft.hasGlyph or ft:hasGlyph(cp) or not ft:hasGlyph(parts[1]) then return nil end
    local mark = ft:hasGlyph(parts[2]) and parts[2] or COMBINING[parts[2]]
    if not (mark and ft:hasGlyph(mark)) then return nil end
    local a, m = RenderText:getGlyph(face, parts[1], false), RenderText:getGlyph(face, mark, false)
    local aw, ah, mw, mh = a.bb:getWidth(), a.bb:getHeight(), m.bb:getWidth(), m.bb:getHeight()
    -- where the mark lies from the letter's corner
    local mx = parts[3] == "right" and aw - mw or math.floor((aw - mw) / 2 + 0.5)
    local gap = math.max(1, math.floor(ah * 0.07))
    local my = parts[3] and ah - math.floor(mh * 0.15) or -mh - gap
    local left, top = math.min(0, mx), math.min(0, my)
    local w, h = math.max(aw, mx + mw) - left, math.max(ah, my + mh) - top
    local bb = Blitbuffer.new(w, h, Blitbuffer.TYPE_BB8)
    bb:fill(Blitbuffer.COLOR_BLACK)
    bb:blitFrom(a.bb, -left, -top, 0, 0, aw, ah)
    bb:colorblitFrom(m.bb, mx - left, my - top, 0, 0, mw, mh, Blitbuffer.COLOR_WHITE)
    return { bb = bb, l = a.l + left, t = a.t - top, ax = a.ax }
end

-- A glyph of `face`: KOReader's (its cache keys each glyph by a string built
-- for every lookup), kept here by code point once asked for. The glyphs stay
-- valid while held: KOReader frees them only when nothing refers to them.
local function glyphOf(face, cp)
    local g = glyphs[face]
    if not g then g = { n = 0 }; glyphs[face] = g end
    local glyph = g[cp]
    if glyph then return glyph end
    glyph = composed(face, cp) or RenderText:getGlyph(face, cp, false)
    if g.n >= GLYPHS_PER_FACE then g = { n = 0 }; glyphs[face] = g end
    g[cp], g.n = glyph, g.n + 1
    return glyph
end

-- The shaped line for a right to left string, kept for reuse.
local function shapedLine(face, s)
    local cache = shaped[face]
    if not cache then cache = {}; shaped[face] = cache end
    local tw = cache[s]
    if not tw then
        tw = TextWidget:new({ text = (s:gsub(MARKS, "")), face = face, auto_para_direction = true })
        cache[s] = tw
    end
    return tw
end

local showns = setmetatable({}, { __mode = "k" })   -- face spec -> { language, n, map = str -> shown }
local SHOWN_PER_SPEC = 512

-- The string as it is shown with this spec (in capitals when it asks for them).
function Text.shown(spec, s)
    s = tostring(s or "")
    local lang = Text.language()
    local memo = showns[spec]
    if not memo or memo.language ~= lang or memo.n >= SHOWN_PER_SPEC then
        memo = { language = lang, n = 0, map = {} }
        showns[spec] = memo
    end
    local out = memo.map[s]
    if out then return out end
    out = Utf8Safe.clean(s)   -- (a string cut inside a character would crash the calls below)
    if spec.caps then out = Case.upper(out, lang) end
    -- composed form, so accents are part of their letter and not drawn apart
    out = Utf8Proc.normalize_NFC(out)
    memo.map[s], memo.n = out, memo.n + 1
    return out
end

-- Width in pixels of an already shown string.
local function measure(spec, s)
    local cache = widths[spec]
    if not cache then cache = {}; widths[spec] = cache end
    local w = cache[s]
    if w then return w end
    local face, track = spec.face, spec.tracking
    if isRTL(s) then
        w = shapedLine(face, s):getWidth()
        cache[s] = w
        return w
    end
    w = 0
    local prev = 0
    local cps = cpsOf(s)
    for i, cp in ipairs(cps) do
        if cp < MARK_FIRST or cp > MARK_LAST then
            local glyph = glyphOf(face, cp)
            if prev ~= 0 then w = w + face.ftsize:getKerning(prev, cp) end
            w = w + glyph.ax + (i < #cps and track or 0)
            prev = cp
        end
    end
    cache[s] = w
    return w
end

-- Width of `s` drawn with `spec`.
function Text.width(spec, s) return measure(spec, Text.shown(spec, s)) end

-- `s` shortened with an ellipsis to fit `max_w` (already shown form).
local fits = setmetatable({}, { __mode = "k" })   -- face spec -> { "max_w|str" -> fitted string }
local FITS_PER_SPEC = 2048

local function fitNow(spec, s, max_w)
    local cps = cpsOf(s)
    local function prefix(n)
        local chars = {}
        for i = 1, n do chars[i] = cps[i] end
        return Text.fromCodepoints(chars)
    end
    -- the width of each prefix with the ellipsis after it, added up in one
    -- pass exactly as measure() adds up a string (a right to left string
    -- is shaped, so it is measured whole)
    local width_of
    if isRTL(s) then
        width_of = function(n) return measure(spec, prefix(n) .. ELLIPSIS) end
    else
        local face, track = spec.face, spec.tracking
        local e = cpsOf(ELLIPSIS)[1]
        local e_ax = glyphOf(face, e).ax
        local sums, w, prev = {}, 0, 0
        local function withEllipsis()
            local x = w
            if prev ~= 0 then x = x + face.ftsize:getKerning(prev, e) end
            return x + (e_ax + 0)
        end
        sums[0] = withEllipsis()
        for i, cp in ipairs(cps) do
            if cp < MARK_FIRST or cp > MARK_LAST then
                if prev ~= 0 then w = w + face.ftsize:getKerning(prev, cp) end
                w = w + (glyphOf(face, cp).ax + track)
                prev = cp
            end
            sums[i] = withEllipsis()
        end
        width_of = function(n) return sums[n] end
    end
    -- binary search the longest prefix that fits with the ellipsis
    local lo, hi = 0, #cps
    while lo < hi do
        local mid = math.ceil((lo + hi) / 2)
        if width_of(mid) <= max_w then lo = mid else hi = mid - 1 end
    end
    local kept = prefix(lo):gsub("%s+(" .. MARKS .. ")$", "%1"):gsub("%s+$", "")   -- (no space before the ellipsis)
    return kept .. ELLIPSIS
end

-- `s` as it fits in `max_w`: whole, or shortened with an ellipsis (the same
-- strings are fitted again each time a screen is rebuilt, so answers are kept).
local function fit(spec, s, max_w)
    if measure(spec, s) <= max_w then return s end
    local kept = fits[spec]
    if not kept or kept.n >= FITS_PER_SPEC then kept = { n = 0 }; fits[spec] = kept end
    local key = max_w .. "|" .. s
    local out = kept[key]
    if not out then
        out = fitNow(spec, s, max_w)
        kept[key], kept.n = out, kept.n + 1
    end
    return out
end

-- Encode code points back into UTF-8.
function Text.fromCodepoints(cps)
    local parts = {}
    for i, cp in ipairs(cps) do
        if cp < 0x80 then parts[i] = string.char(cp)
        elseif cp < 0x800 then parts[i] = string.char(0xC0 + math.floor(cp / 0x40), 0x80 + cp % 0x40)
        elseif cp < 0x10000 then
            parts[i] = string.char(0xE0 + math.floor(cp / 0x1000), 0x80 + math.floor(cp / 0x40) % 0x40, 0x80 + cp % 0x40)
        else
            parts[i] = string.char(0xF0 + math.floor(cp / 0x40000), 0x80 + math.floor(cp / 0x1000) % 0x40,
                0x80 + math.floor(cp / 0x40) % 0x40, 0x80 + cp % 0x40)
        end
    end
    return table.concat(parts)
end

-- `s` as shown, cut with an ellipsis to fit `max_w` when given.
function Text.fit(spec, s, max_w)
    s = Text.shown(spec, s)
    return max_w and fit(spec, s, max_w) or s
end

-- Draw a string already as shown (see Text.shown) with its top-left at (x, y); returns its width.
function Text.draw(bb, x, y, spec, s, color)
    s = Utf8Safe.clean(s)
    local face, track = spec.face, spec.tracking
    local baseline = y + spec.ascent
    color = color or Skin.c("ink")
    if isRTL(s) then
        local tw = shapedLine(face, s)
        tw.fgcolor = color
        tw:paintTo(bb, x, baseline - tw:getBaseline())
        return tw:getWidth()
    end
    local rgb = Color.isRGB(color)
    local pen = 0
    local prev = 0
    local bold = 0
    for _i, cp in ipairs(cpsOf(s)) do
        if cp >= MARK_FIRST and cp <= MARK_LAST then
            bold = cp == BOLD_START and Skin.px(1) or 0
        else
            local glyph = glyphOf(face, cp)
            if prev ~= 0 then pen = pen + face.ftsize:getKerning(prev, cp) end
            local gbb, gx = glyph.bb, x + pen + glyph.l
            for dx = 0, bold, math.max(1, bold) do   -- (a bold letter is drawn twice, a hair apart)
                if rgb then
                    bb:colorblitFromRGB32(gbb, gx + dx, baseline - glyph.t, 0, 0, gbb:getWidth(), gbb:getHeight(), color)
                else
                    bb:colorblitFrom(gbb, gx + dx, baseline - glyph.t, 0, 0, gbb:getWidth(), gbb:getHeight(), color)
                end
            end
            pen = pen + glyph.ax + track
            prev = cp
        end
    end
    return pen - track
end

-- (see Text.wrap)
local function wrapNow(spec, s, max_w, max_lines)
    local lines, line = {}, ""
    -- words, with each line break kept as a word of its own
    local words = {}
    for word in s:gsub("\n", " \n "):gmatch("[^ \t]+") do words[#words + 1] = word end
    for i, word in ipairs(words) do
        if word == "\n" then
            lines[#lines + 1] = line
            line = ""
        else
            local try = line == "" and word or (line .. " " .. word)
            if measure(spec, try) <= max_w then
                line = try
            else
                if line ~= "" then lines[#lines + 1] = line end
                line = word
            end
        end
        if max_lines and #lines >= max_lines and i < #words then
            local rest = table.concat(words, " ", i + 1):gsub("%s*\n%s*", " ")
            lines[max_lines] = fit(spec, lines[max_lines] .. " " .. line .. " " .. rest, max_w)
            for j = #lines, max_lines + 1, -1 do lines[j] = nil end
            return lines
        end
    end
    if line ~= "" then lines[#lines + 1] = fit(spec, line, max_w) end
    if max_lines and #lines > max_lines then
        lines[max_lines] = fit(spec, table.concat(lines, " ", max_lines), max_w)
        for i = #lines, max_lines + 1, -1 do lines[i] = nil end
    end
    return lines
end

-- `s` split into lines that fit `max_w`, at most `max_lines` of them: the last
-- one gets an ellipsis when text is left over.
function Text.wrap(spec, s, max_w, max_lines)
    return wrapNow(spec, Text.shown(spec, s), max_w, max_lines)
end

return Text
