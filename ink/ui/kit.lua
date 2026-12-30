--[[
The widgets every Ink Away screen is built from. In the classic look they are
KOReader's own, made exactly as asked. In another theme the same call makes that
theme's version (ink/ui/cyber/widgets.lua), so a screen is written once and wears
whichever theme is on.
]]

local Skin = require("ink/ui/skin")

local Kit = {}

local function cyber() return require("ink/ui/cyber/widgets") end

-- A stand-in for KOReader's widget class `path`: `make(options)` builds the
-- theme's version. Everything else the class answers still comes from it.
local function standIn(path, make)
    return setmetatable({
        new = function(_, o)
            if Skin.cyber() then return make(o or {}) end
            return require(path):new(o)
        end,
    }, { __index = function(_, k) return require(path)[k] end })
end

Kit.TextWidget = standIn("ui/widget/textwidget", function(o) return cyber().Line:new(o) end)
Kit.TextBoxWidget = standIn("ui/widget/textboxwidget", function(o) return cyber().textBox(o) end)
Kit.IconWidget = standIn("ui/widget/iconwidget", function(o) return cyber().Icon:new(o) end)
Kit.FrameContainer = standIn("ui/widget/container/framecontainer", function(o) return cyber().Frame:new(o) end)
Kit.Button = standIn("ui/widget/button", function(o) return cyber().button(o) end)

------------------------------------------------------------------------------
-- Painting straight onto the screen: the classic colour is what the classic
-- look paints; `role` is the colour another theme uses (its own version of the
-- classic one when none is given).
------------------------------------------------------------------------------

local function shapes() return require("ink/ui/cyber/shapes") end

-- A rectangle.
function Kit.fill(bb, x, y, w, h, classic, role)
    if not Skin.cyber() then return bb:paintRect(x, y, w, h, classic) end
    shapes().fill(bb, x, y, w, h, role and Skin.c(role) or Skin.translate(classic, "fill"))
end

-- A box with round corners, cut ones in another theme (`corners`, its top right
-- one when not given).
function Kit.box(bb, x, y, w, h, classic, radius, role, corners)
    if not Skin.cyber() then return bb:paintRoundedRect(x, y, w, h, classic, radius) end
    shapes().chamfer(bb, x, y, w, h, math.min(Skin.size("cut_small"), math.floor(h / 3)), corners or "r",
        role and Skin.c(role) or Skin.translate(classic, "fill"))
end

-- The edge of such a box, `t` thick.
function Kit.edge(bb, x, y, w, h, t, classic, radius, role, corners)
    if not Skin.cyber() then return bb:paintBorder(x, y, w, h, t, classic, radius) end
    local cut = radius and radius > 0 and math.min(Skin.size("cut_small"), math.floor(h / 3)) or 0
    shapes().chamferFrame(bb, x, y, w, h, cut, corners or "r", t, role and Skin.c(role) or Skin.translate(classic, "line"))
end

-- The colour of a mark over the page (a frame, a handle): the classic one is
-- black, or white on a dark paper; a theme has a colour for each.
function Kit.mark(classic)
    if not Skin.cyber() then return classic end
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

-- A filled diamond of radius r at (x, y), as rows, clipped to a box.
function Kit.diamond(bb, x, y, r, c, cx0, cy0, cx1, cy1)
    for dy = -r, r do
        local half = r - math.abs(dy)
        local x0, x1 = math.max(cx0, x - half), math.min(cx1, x + half + 1)
        if y + dy >= cy0 and y + dy < cy1 and x1 > x0 then shapes().fill(bb, x0, y + dy, x1 - x0, 1, c) end
    end
end

-- Fill with a colour as it is, whichever theme made it.
function Kit.paint(bb, x, y, w, h, color)
    if not Skin.cyber() then return bb:paintRect(x, y, w, h, color) end
    return shapes().fill(bb, x, y, w, h, color)
end

------------------------------------------------------------------------------
-- KOReader's own widgets that Ink Away shows: made as asked, dressed for
-- another theme (ink/ui/cyber/dress.lua). Each gives the widget back.
------------------------------------------------------------------------------

local function dressed(name)
    return function(w)
        if w and Skin.cyber() then require("ink/ui/cyber/dress")[name](w) end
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
    if not Skin.cyber() then return false end
    local t = Skin.px(6)
    local bx = x + math.floor((w - t) / 2)
    shapes().fill(bb, bx + math.floor((t - 1) / 2), y, 1, h, Skin.c("line"))
    shapes().fill(bb, bx, y + math.floor(h * from), t, math.max(t, math.floor(h * (to - from))), Skin.c("accent"))
    return true
end

-- A job's progress bar, w wide, moved with :setPercentage(0 to 1).
function Kit.progress(w)
    if Skin.cyber() then return require("ink/ui/cyber/controls").progress(w) end
    local ok, ProgressWidget = pcall(require, "ui/widget/progresswidget")
    return ok and ProgressWidget and ProgressWidget:new{ width = w, height = Skin.px(12), percentage = 0 }
end

return Kit
