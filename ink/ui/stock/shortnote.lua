--[[
The small note window on a highlight (ink/reader/shortnote.lua) in the KOReader
theme: a square window with KOReader's title bar (the highlight's menu and Open as
full page in its menu, and close) and its buttons under the ink for the pen, the
eraser and undo. Where it opens, writing in it and the strip that resizes it are as in
the other themes.
]]

local Blitbuffer = require("ffi/blitbuffer")
local ButtonTable = require("ui/widget/buttontable")
local Screen = require("device").screen
local Size = require("ui/size")
local TitleBar = require("ui/widget/titlebar")
local _ = require("ink/l10n")
local PlainList = require("ink/ui/stock/plainlist")

local floor, max, min = math.floor, math.max, math.min
local function S(n) return Screen:scaleBySize(n) end

local BORDER = Size.border.window

local Note = {}

-- KOReader's title bar for a window `w` wide inside its border.
local function titleBar(self, w)
    return TitleBar:new{ width = w, align = "left", with_bottom_line = true, title = _("Handwritten note"),
        title_shrink_font_to_fit = true, left_icon = "appbar.menu", left_icon_tap_callback = function() Note.openMenu(self) end,
        close_callback = function() self:closeCanvas() end, show_parent = self }
end

-- The buttons under the ink; the tool in hand is ticked, and tapped again it opens
-- its settings.
local function buttons(self, w)
    local function tool(name, id, settings)
        return { text = name .. (self.tool == id and "  \u{2713}" or ""), callback = function()
            if self.tool == id then settings(self) else self:setTool(id) end
        end }
    end
    return ButtonTable:new{ width = w, zero_sep = true, show_parent = self, buttons = { {
        tool(_("Pen"), "pen", self.openPenSettings), tool(_("Eraser"), "erase", self.openEraserSettings),
        { text = _("Undo"), callback = function() self:undo() end } } } }
end

-- What the title bar's menu holds.
function Note.openMenu(self)
    PlainList.menu(_("Handwritten note"), {
        { { text = _("Highlight menu"), callback = function() self:openHighlightMenu() end } },
        { { text = _("Open as full page"), callback = function() self:openFullPage() end } },
    })
end

-- How tall the title bar and the buttons are together.
local function chromeHeight(self)
    if not self._chrome_h then
        local bar, row = titleBar(self, S(300)), buttons(self, S(300))
        self._chrome_h = bar:getHeight() + row:getSize().h
        bar:free()
        row:free()
    end
    return self._chrome_h
end

function Note.sizeLimits(self)
    local widest = self.screen_w - 2 * S(14)
    return min(widest, S(300)), chromeHeight(self) + self:gripSize() + S(68) + 2 * BORDER, widest
end

function Note.usualHeight(self)
    return max(floor(self.screen_h * 0.12), S(100)) + chromeHeight(self) + self:gripSize()
end

function Note.layoutPanel(self, p)
    local grip, w = self:gripSize(), p.w - 2 * BORDER
    local x, top, foot = p.x + BORDER, p.y + BORDER, p.y + p.h - BORDER
    self._panel = p
    self._grip = { x = p.x, y = self._grip_top and p.y or p.y + p.h - grip, w = p.w, h = grip }
    if self._grip_top then top = p.y + grip else foot = p.y + p.h - grip end
    for i = #self, 1, -1 do self[i]:free(); self[i] = nil end
    self._title = titleBar(self, w)
    self._title_at = { x = x, y = top }
    self.toolbar = buttons(self, w)
    self[1], self[2] = self.toolbar, self._title
    self._bar_x, self._bar_y = x, foot - self.toolbar:getSize().h
    self._vb_side = "bottom"
    top = top + self._title:getHeight()
    local pad = S(4)
    return w - 2 * pad, self._bar_y - top, x + pad, top
end

-- Another tool is in hand: the buttons again, its name ticked.
function Note.updateToolbarActive(self)
    if not self.toolbar then return end
    self.toolbar:free()
    self.toolbar = buttons(self, self._panel.w - 2 * BORDER)
    self[1] = self.toolbar
end

function Note.paintSurround(self, bb, x, y)
    local p, at = self._panel, self._title_at
    if self.behind_bb then bb:blitFrom(self.behind_bb, x, y, 0, 0, self.screen_w, self.screen_h)
    else bb:paintRect(x, y, self.screen_w, self.screen_h, Blitbuffer.COLOR_WHITE) end
    bb:paintRect(x + p.x, y + p.y, p.w, p.h, Blitbuffer.COLOR_WHITE)
    bb:paintBorder(x + p.x, y + p.y, p.w, p.h, BORDER, Blitbuffer.COLOR_BLACK)
    self._title:paintTo(bb, x + at.x, y + at.y)
    self:paintGrip(bb, x, y)
end

return Note
