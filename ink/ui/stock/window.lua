--[[
A sheet as one of KOReader's own windows (ButtonDialog), for the KOReader theme:
in the middle of the screen, with the sheet's title and what it says on top and
its controls as rows of buttons. It answers to what the sheets of the other themes
do (see ink/ui/iconmenu.lua): rebuild(), the callbacks when it closes, pages turned
with the page turn buttons.
]]

local ButtonDialog = require("ui/widget/buttondialog")
local Device = require("device")
local Geom = require("ui/geometry")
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

-- The title in bold and under it what the sheet says before its first control.
local function heading(model)
    local title = model.title and model.title.text
    local said = table.concat(model.intro, "\n\n")
    if not title or title == "" then return said ~= "" and said or nil end
    if said == "" then return title end
    if not TextBoxWidget.PTF_HEADER then return title .. "\n\n" .. said end
    return TextBoxWidget.PTF_HEADER .. TextBoxWidget.PTF_BOLD_START .. title .. TextBoxWidget.PTF_BOLD_END .. "\n\n" .. said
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
    self.title = heading(model)
    self.buttons = self:guarded(Rows.make(model, self))
    self._added_widgets = nil
    if #model.pictures > 0 then
        self._added_widgets = {}
        for i, w in ipairs(model.pictures) do
            w.not_focusable = true
            self._added_widgets[i] = w
        end
    end
    self.layout = nil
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
                if button and (self.gone or built ~= self.built) then button.no_refresh_checkmark = true end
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
    ButtonDialog.init(self)
    if Device:hasKeys() then
        local g = Device.input.group
        if self.keep_open then self.key_events.Close = { { g.Back } } end
        if g.PgFwd then self.key_events.WindowPageFwd = { { g.PgFwd } } end
        if g.PgBack then self.key_events.WindowPageBack = { { g.PgBack } } end
    end
end

-- Build it again in place, after a control changed something.
function Window:rebuild()
    if self.gone then return end
    local before = self.movable:getSize()
    local moved = self.movable:getMovedOffset()
    local scrolled = self:getScrolledOffset()
    self:free()
    self.cropping_widget = nil
    self:read()
    ButtonDialog.init(self)
    if moved then self.movable:setMovedOffset(moved) end
    if scrolled then self:setScrolledOffset(scrolled) end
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
