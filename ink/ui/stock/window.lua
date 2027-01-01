--[[
A sheet as one of KOReader's own windows (ButtonDialog), for the KOReader theme:
in the middle of the screen, with the sheet's title and what it says on top and
its controls as rows of buttons. It answers to what the sheets of the other themes
do (see ink/ui/iconmenu.lua): rebuild(), the callbacks when it closes, pages turned
with the page turn buttons.
]]

local ButtonDialog = require("ui/widget/buttondialog")
local Device = require("device")
local Font = require("ui/font")
local Geom = require("ui/geometry")
local ScrollTextWidget = require("ui/widget/scrolltextwidget")
local Size = require("ui/size")
local TextBoxWidget = require("ui/widget/textboxwidget")
local UIManager = require("ui/uimanager")
local Part = require("ink/ui/stock/part")
local Reading = require("ink/ui/stock/reading")
local Rows = require("ink/ui/stock/rows")

local Window = ButtonDialog:extend{
    modal = true,
    title_align = "center",
    build = nil,          -- function(window): the sheet's content, as for IconMenu
    on_close = nil,       -- a tap outside it or Back closed it
    on_closed = nil,      -- it is gone, however it closed
    on_uncover = nil,     -- it left part of the screen to be painted again
    keep_open = nil,      -- taps beside it leave it open
    on_page = nil,        -- function(delta): turns its pages
    tap_pos = nil,        -- where the tap that closed it landed
    anchor = nil,         -- function() -> { x, y, w, h, gap }: sit beside this screen
                          -- rect, `gap` away, instead of in the middle
    edge = nil,           -- { y, down }: its bottom at y, or its top with `down`
}

local Screen = Device.screen

-- `text` in bold, inside a text that marks it so.
local function bold(text) return TextBoxWidget.PTF_BOLD_START .. text .. TextBoxWidget.PTF_BOLD_END end

-- What the sheet says before its first control, as one text: a line between two
-- things said, none between the points of a list. nil when it says nothing.
local function said(model)
    local text
    for i, line in ipairs(model.intro) do
        local sep = line:sub(1, 3) == "\u{2022}" and "\n" or "\n\n"
        if model.bold and model.bold[i] then line = bold(line) end
        text = text and text .. sep .. line or line
    end
    return text
end

-- About how high `text` is, `width` wide in KOReader's face for a window.
local function roughHeight(text, width, face)
    local per_line, lines = math.max(1, width / (face.size * 0.52)), 0
    for line in (text .. "\n"):gmatch("([^\n]*)\n") do
        local _s, letters = line:gsub("[^\128-\191]", "")
        local _t, wide = line:gsub("[\227-\237]", "")   -- (Chinese, Japanese, Korean)
        lines = lines + math.max(1, math.ceil((letters + wide) / per_line))
    end
    return lines * face.size * 1.3
end

-- Build the sheet's content and take from it what the window shows.
function Window:read()
    local IconMenu = require("ink/ui/iconmenu")
    self.on_page = nil
    IconMenu.building = self
    local content = Part.collect(self.build, self)
    IconMenu.building = nil
    local model = Reading.read(content)
    self.model = model
    self.buttons = self:guarded(Rows.make(model, self))
    self:head(model)
    self.layout = nil
end

-- The sizes of what a window says: KOReader's own, and smaller ones for a long text.
local SIZES = { 24, 20, 18, 16 }

-- What stands over the buttons: the title in bold with what the sheet says under it,
-- then its pictures. A text that leaves no room for the buttons is made smaller, as
-- KOReader's messages are, and scrolls when that is not enough.
function Window:head(model)
    local title, text, over = model.title and model.title.text, said(model), {}
    if title == "" then title = nil end
    for i, w in ipairs(model.pictures) do over[i] = w end
    if text then
        local width = math.floor(math.min(Screen:getWidth(), Screen:getHeight()) * (self.width_factor or 0.9))
            - 2 * (Size.border.window + Size.padding.button + self.info_padding + self.info_margin)
        local room = 0.95 * (Screen:getHeight() - (math.min(#self.buttons, 5) + 0.5) * Screen:scaleBySize(50))
        for _i, w in ipairs(over) do room = room - w:getSize().h end
        local fits
        for _i, size in ipairs(SIZES) do
            self.info_face = Font:getFace("infofont", size)
            fits = roughHeight((title or "") .. "\n\n" .. text, width, self.info_face) <= room
            if fits then break end
        end
        local header = (title or model.bold) and TextBoxWidget.PTF_HEADER or ""
        if fits then
            title = header .. (title and bold(title) .. "\n\n" or "") .. text
        else
            title = title and header .. bold(title)
            self.info_face = Font:getFace("infofont", 20)
            table.insert(over, 1, ScrollTextWidget:new{ text = header .. text, face = self.info_face, width = width,
                height = math.floor(room * 0.85), dialog = self })
        end
    end
    self.title = title
    for _i, w in ipairs(over) do w.not_focusable = true end
    self._added_widgets = #over > 0 and over or nil
end

-- KOReader's button paints its check mark again after its callback. Once that
-- rebuilt or closed the window it must not: the button is no longer there.
function Window:guarded(rows)
    self.built = (self.built or 0) + 1
    for i, row in ipairs(rows) do
        for j, b in ipairs(row) do
            local cb = b.callback
            b.id = b.id or (i .. "." .. j)
            b.callback = function()
                local built, button = self.built, self.buttontable and self.buttontable.button_by_id[b.id]
                cb()
                if button and (self.gone or built ~= self.built) then button.checked_func = nil end
            end
        end
    end
    return rows
end

function Window:init()
    if self.keep_open then self.dismissable = false end
    if self.edge then
        self.anchor = function()
            local x = math.floor((Device.screen:getWidth() - self.movable:getSize().w) / 2)
            return Geom:new{ x = x, y = self.edge.y, w = 0, h = 0 }, self.edge.down
        end
    end
    if self.anchor and not self.edge then
        local beside = self.anchor
        self.width_factor = self.width_factor or 0.62
        self.anchor = function()
            local r = beside()
            if not r then return nil end
            local gap = r.gap or 0
            return Geom:new{ x = r.x, y = r.y - gap, w = r.w, h = r.h + 2 * gap }
        end
    end
    self:read()
    self:layOut()
    if Device:hasKeys() then
        local g = Device.input.group
        if self.keep_open then self.key_events.Close = { { g.Back } } end
        if g.PgFwd then self.key_events.WindowPageFwd = { { g.PgFwd } } end
        if g.PgBack then self.key_events.WindowPageBack = { { g.PgBack } } end
    end
end

-- KOReader's window from what was read, and what its buttons show besides words. (Before August 2025 it had no place for
-- widgets over its buttons: they are put there afterwards.)
function Window:layOut()
    ButtonDialog.init(self)
    Rows.dress(self.buttons, self.buttontable)
    if ButtonDialog.addWidget then return end
    local group = self.movable[1][1]
    for i, w in ipairs(self._added_widgets or {}) do table.insert(group, 1 + i, w) end
end

-- What moves the focus with the arrow keys: the window, or in an older KOReader its
-- table of buttons.
function Window:focuser() return self.moveFocusTo and self or self.buttontable end

-- Build it again in place, after a control changed something.
function Window:rebuild()
    if self.gone then return end
    local before = self.movable:getSize()
    local moved = self.movable:getMovedOffset()
    local scrolled = self:getScrolledOffset()
    local focus = self:focuser()
    local x, y = focus.selected and focus.selected.x, focus.selected and focus.selected.y
    local item = x and focus.layout and focus.layout[y] and focus.layout[y][x]
    local shown = item and item.frame and item.frame.invert
    self:free()
    self.cropping_widget = nil
    self:read()
    self:layOut()
    if moved then self.movable:setMovedOffset(moved) end
    if scrolled then self:setScrolledOffset(scrolled) end
    if shown then   -- (the arrow keys were in use: they go on from there)
        focus = self:focuser()
        y = math.min(y, #focus.layout)
        focus:moveFocusTo(math.min(x, #focus.layout[y]), y)
    end
    local now = self.movable:getSize()
    if now.w == before.w and now.h == before.h then
        self.movable._anchor_ensured = true   -- (it stays where it is)
        UIManager:setDirty(self, function() return "ui", self.movable.dimen end)
        return
    end
    local old = self.dimen and self.dimen:copy()
    UIManager:setDirty("all", function()
        local new = self.movable.dimen
        return "ui", old and new and old:combine(new) or new
    end)
    if self.on_uncover then self.on_uncover() end
end

-- Run fn(), which changes something the sheet shows, and build the sheet again if
-- fn did not (nor closed it).
function Window:change(fn)
    local built = self.built
    fn()
    if not self.gone and built == self.built then self:rebuild() end
end

-- (without KOReader's flash: the page under it has not changed)
function Window:onCloseWidget()
    self.gone = true
    local region = self.movable and self.movable.dimen
    UIManager:setDirty(nil, function() return "ui", region end)
    if self.on_uncover then self.on_uncover() end
    self:free()
    if self.on_closed then self.on_closed() end
end

-- A tap outside it, or Back.
function Window:onClose()
    UIManager:close(self)
    if self.on_close then self.on_close() end
    return true
end
Window.onCloseMenu = Window.onClose
Window.onCloseDialog = Window.onClose

function Window:onTapClose(_arg, ges)
    if self.keep_open then return true end
    if ges.pos:notIntersectWith(self.movable.dimen) then
        self.tap_pos = { x = ges.pos.x, y = ges.pos.y }
        self:onClose()
    end
    return true
end

function Window:onWindowPageFwd()
    if not self.on_page then return false end
    self.on_page(1)
    return true
end

function Window:onWindowPageBack()
    if not self.on_page then return false end
    self.on_page(-1)
    return true
end

return Window
