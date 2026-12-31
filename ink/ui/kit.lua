--[[
The widgets every Ink Away screen is built from. In the classic look they are
KOReader's own, made exactly as asked. In another theme the same call makes that
theme's version (ink/ui/cyber/widgets.lua, which both themes share), so a screen is written once and wears
whichever theme is on.
]]

local Skin = require("ink/ui/skin")

local Kit = {}

local function own() return require("ink/ui/cyber/widgets") end

-- While a sheet of the KOReader theme is being built, the parts it is made of
-- (ink/ui/stock/part.lua).
local function parts()
    if not Skin.stock() then return nil end
    local Part = require("ink/ui/stock/part")
    return Part.building and Part or nil
end

-- A stand-in for KOReader's widget class `path`: `make(options)` builds the
-- theme's version, `part(options)` the fields of its part in a sheet of the KOReader
-- theme (none: the widget itself is used there). Everything else the class answers still comes from it.
local function standIn(path, make, part)
    return setmetatable({
        new = function(_, o)
            if Skin.themed() then return make(o or {}) end
            local Part = part and parts()
            if Part then return Part:new(part(o or {})) end
            return require(path):new(o)
        end,
    }, { __index = function(_, k) return require(path)[k] end })
end

Kit.TextWidget = standIn("ui/widget/textwidget", function(o) return own().Line:new(o) end, function(o)
    return { kind = "text", text = o.text, bold = o.bold }
end)
Kit.TextBoxWidget = standIn("ui/widget/textboxwidget", function(o) return own().textBox(o) end, function(o)
    return { kind = "text", text = o.text, bold = o.bold, w = o.width, color = o.fgcolor }
end)
Kit.IconWidget = standIn("ui/widget/iconwidget", function(o) return own().Icon:new(o) end, function()
    return { kind = "nothing" }   -- (words only)
end)
Kit.FrameContainer = standIn("ui/widget/container/framecontainer", function(o) return own().Frame:new(o) end)
Kit.Button = standIn("ui/widget/button", function(o) return own().button(o) end, function(o)
    return { kind = "button", text = o.text, w = o.width, h = o.height, cb = o.callback, hold = o.hold_callback,
        enabled = o.enabled }
end)

------------------------------------------------------------------------------
-- Painting straight onto the screen: the classic colour is what the classic
-- look paints; `role` is the colour another theme uses (its own version of the
-- classic one when none is given).
------------------------------------------------------------------------------

local function shapes() return require("ink/ui/cyber/shapes") end

-- A rectangle.
function Kit.fill(bb, x, y, w, h, classic, role)
    if not Skin.themed() then return bb:paintRect(x, y, w, h, classic) end
    shapes().fill(bb, x, y, w, h, role and Skin.c(role) or Skin.translate(classic, "fill"))
end

-- A box with round corners, the theme's own in another theme (`corners`, its top right
-- one when not given).
function Kit.box(bb, x, y, w, h, classic, radius, role, corners)
    if not Skin.themed() then return bb:paintRoundedRect(x, y, w, h, classic, radius) end
    shapes().chamfer(bb, x, y, w, h, math.min(Skin.size("cut_small"), math.floor(h / 3)), corners or "r",
        role and Skin.c(role) or Skin.translate(classic, "fill"))
end

-- The edge of such a box, `t` thick.
function Kit.edge(bb, x, y, w, h, t, classic, radius, role, corners)
    if not Skin.themed() then return bb:paintBorder(x, y, w, h, t, classic, radius) end
    local cut = radius and radius > 0 and math.min(Skin.size("cut_small"), math.floor(h / 3)) or 0
    shapes().chamferFrame(bb, x, y, w, h, cut, corners or "r", t, role and Skin.c(role) or Skin.translate(classic, "line"))
end

-- The colour of a mark over the page (a frame, a handle): the classic one is
-- black, or white on a dark paper; a theme has a colour for each.
function Kit.mark(classic)
    if not Skin.themed() then return classic end
    local dark = classic:getColor8().a < 128
    if Skin.get().night then dark = not dark end
    return Skin.c(dark and "mark" or "mark_light")
end

-- A frame t thick over the page: `classic` is the colour Classic draws it in.
function Kit.markFrame(bb, x, y, w, h, classic, t)
    local c = Kit.mark(classic)
    Kit.paint(bb, x, y, w, t, c)
    Kit.paint(bb, x, y + h - t, w, t, c)
    Kit.paint(bb, x, y, t, h, c)
    Kit.paint(bb, x + w - t, y, t, h, c)
end

-- A filled knob of radius r at (x, y), as rows, clipped to a box: a diamond in
-- Cyber, a disc in Solar and Comic.
function Kit.knob(bb, x, y, r, c, cx0, cy0, cx1, cy1)
    local round = Skin.round()
    for dy = -r, r do
        local half = round and math.floor(math.sqrt(r * r - dy * dy) + 0.5) or r - math.abs(dy)
        local x0, x1 = math.max(cx0, x - half), math.min(cx1, x + half + 1)
        if y + dy >= cy0 and y + dy < cy1 and x1 > x0 then shapes().fill(bb, x0, y + dy, x1 - x0, 1, c) end
    end
end

-- A handle s across over the page, with its corner at (x, y): a square, a disc in
-- Solar and Comic.
function Kit.handle(bb, x, y, s, color)
    if Skin.round() then return shapes().dot(bb, x + math.floor(s / 2), y + math.floor(s / 2), math.floor(s / 2), color) end
    return Kit.paint(bb, x, y, s, s, color)
end

-- Fill with a colour as it is, whichever theme made it.
function Kit.paint(bb, x, y, w, h, color)
    if not Skin.themed() then return bb:paintRect(x, y, w, h, color) end
    return shapes().fill(bb, x, y, w, h, color)
end

------------------------------------------------------------------------------
-- KOReader's own widgets that Ink Away shows: made as asked, dressed for
-- another theme (ink/ui/cyber/dress.lua). Each gives the widget back.
------------------------------------------------------------------------------

local function dressed(name)
    return function(w)
        if w and Skin.themed() then require("ink/ui/cyber/dress")[name](w) end
        return w
    end
end

Kit.field = dressed("field")         -- a text field
Kit.keyboard = dressed("keyboard")   -- the on-screen keyboard
Kit.list = dressed("list")           -- a full screen list (the file chooser)
Kit.ground = dressed("ground")       -- what a scroll area holds

-- A scrollbar showing `from` to `to` (0 to 1) of its content, w x h; false in
-- the classic look, which has KOReader's.
function Kit.scrollbar(bb, x, y, w, h, from, to)
    if not Skin.themed() then return false end
    local t = Skin.px(6)
    local bx = x + math.floor((w - t) / 2)
    shapes().fill(bb, bx + math.floor((t - 1) / 2), y, 1, h, Skin.c("line"))
    shapes().strip(bb, bx, y + math.floor(h * from), t, math.max(t, math.floor(h * (to - from))), Skin.c("accent"))
    return true
end

-- A job's progress bar, w wide, moved with :setPercentage(0 to 1).
function Kit.progress(w)
    if Skin.themed() then return require("ink/ui/cyber/controls").progress(w) end
    local ok, ProgressWidget = pcall(require, "ui/widget/progresswidget")
    return ok and ProgressWidget and ProgressWidget:new{ width = w, height = Skin.px(12), percentage = 0 }
end

return Kit
