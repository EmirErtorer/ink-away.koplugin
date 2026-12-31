--[[
The colour wheel (see ink/ui/colorpicker.lua) in the KOReader theme: the wheel, the
brightness slider and the colour with its numbers in one of KOReader's windows,
with its buttons under them. Only the wheel is painted again while a finger moves
on it, not the window.
]]

local Blitbuffer = require("ffi/blitbuffer")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local Screen = require("device").screen
local Size = require("ui/size")
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local _ = require("ink/l10n")
local ColorPicker = require("ink/ui/colorpicker")
local Part = require("ink/ui/stock/part")
local Window = require("ink/ui/stock/window")

-- The wheel, slider and preview, `width` wide and at most `height` high.
local Wheel = ColorPicker:extend{ width = nil, height = nil, not_focusable = true,
    numbers_w = Screen:scaleBySize(140),
    stop_events_propagation = false }   -- (its buttons are the window's)

-- Its sizes: as big a wheel as fits, up to a hand's breadth.
function Wheel:init()
    ColorPicker.setColour(self)
    self.pad, self.title_h = Screen:scaleBySize(8), Screen:scaleBySize(8)   -- (room for the marker and the knob)
    self.slider_h, self.preview_h = Screen:scaleBySize(32), Screen:scaleBySize(44)
    self.box_w = self.width
    local rest = self.title_h + 2 * self.pad + self.slider_h + self.preview_h
    self.wheel_d = math.max(Screen:scaleBySize(120), math.min(Screen:scaleBySize(260), self.width - 2 * self.pad, self.height - rest))
    self.wheel_bb = ColorPicker.cachedWheel(self.wheel_d)
    self.dimen = Geom:new{ x = 0, y = 0, w = self.width, h = rest + self.wheel_d }
    local rate = Screen.low_pan_rate and 2.0 or 30.0
    local function on(ges, r) return { GestureRange:new{ ges = ges, range = function() return self.dimen end, rate = r } } end
    -- (the swipe that ends a quick drag would move the window)
    self.ges_events = { CpTap = on("tap"), CpPan = on("pan", rate), CpHoldPan = on("hold_pan", rate), CpEnd = on("swipe") }
end

-- What the window keeps for it.
function Wheel:getSize() return self.dimen end

-- The wheel in the middle.
function Wheel:wheelRect()
    return self.dimen.x + math.floor((self.width - self.wheel_d) / 2), self.box_y + self.title_h, self.wheel_d, self.wheel_d
end

-- Paint the colours and the marks over them.
function Wheel:paintTo(bb, x, y)
    self.dimen.x, self.dimen.y = x, y
    self.box_x, self.box_y = x, y
    bb:paintRect(x, y, self.dimen.w, self.dimen.h, Blitbuffer.COLOR_WHITE)
    self:paintColours(bb, 0, 0)
    self:paintMarks(bb, 0, 0, false)
end

-- Show another colour: only this is painted again.
function Wheel:refresh()
    UIManager:widgetRepaint(self, self.dimen.x, self.dimen.y)
    UIManager:setDirty(nil, "ui", self.dimen)
end

-- A tap picks the colour under it.
function Wheel:onCpTap(_arg, ges)
    self:onCpPan(nil, ges)
    return true
end

-- The end of a drag is nothing for the window.
function Wheel:onCpEnd() return true end

-- (it has no window of its own to refresh)
function Wheel:onShow() end

local ColorWheel = {}

-- The window, for the options of ColorPicker:new.
function ColorWheel.new(_class, o)
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    local width = math.floor(math.min(sw * 0.9, sh * 0.9, Screen:scaleBySize(360)))
    -- (what the window's edge and its buttons take, and the title and the buttons in height)
    local inner = width - 2 * (Size.border.window + Size.padding.button + Size.padding.default + Size.margin.default)
    local wheel = InputContainer.new(Wheel, { color = o.color, width = inner, height = sh - Screen:scaleBySize(150) })
    local window
    -- Close, then give the colour to `use`.
    local function done(use)
        return function()
            UIManager:close(window)
            if use then use({ wheel:selectedRGB() }) end
        end
    end
    local extra = { { label = _("Use"), cb = done(o.on_pick) } }
    if o.on_save then extra[2] = { label = _("Save"), cb = done(o.on_save) } end
    window = Window:new{ width = width, build = function()
        return VerticalGroup:new{ Part:new{ kind = "title", text = o.title or _("Custom colour"), extra = extra,
            close_text = _("Cancel"), close = done() }, wheel }
    end }
    return window
end

return ColorWheel
