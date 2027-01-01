--[[
A sheet with tabs (Settings) as KOReader's top menu (TouchMenu), for the KOReader
theme: the tabs along the top, a line for each control, check marks, choices as a
list to pick from one level down, and explanations on a long press. A tab is built
when it is opened. It answers to what ink/ui/stock/window.lua does.
]]

local CenterContainer = require("ui/widget/container/centercontainer")
local Device = require("device")
local TouchMenu = require("ui/widget/touchmenu")
local UIManager = require("ui/uimanager")
local Numbers = require("ink/ui/stock/numbers")
local Part = require("ink/ui/stock/part")
local Reading = require("ink/ui/stock/reading")
local Rows = require("ink/ui/stock/rows")

local Screen = Device.screen

local TopMenu = CenterContainer:extend{
    ignore = "height",
    modal = true,
    covers_fullscreen = false,
    build = nil,        -- function(menu): the sheet's content
    on_close = nil,     -- (as for ink/ui/stock/window.lua)
    on_closed = nil,
    on_uncover = nil,
    model = nil,        -- what the sheet said when it was read last
}

local line = {}

-- The menu's line for a part, nil when it has none.
function line.button(p) return { text = p.text .. (p.opens and " \u{25B8}" or ""), callback = p.cb, hold_callback = p.hold } end
function line.text(p) return { text = p.text, enabled = false } end
line.hint = line.text

function line.check(p)
    return { text = p.text, checked_func = function() return p.on end, callback = function()
        p.on = not p.on
        p.is_on = p.on
        if p.cb then p.cb(p.on) end
    end }
end

function line.value(p, menu)
    return { text_func = function() return p.label .. ": " .. Numbers.shown(p) end, callback = function()
        Numbers.open(p, nil, function(fn) menu:change(fn) end)
    end }
end

function line.choice(p)
    local sub = {}
    for i, o in ipairs(p.options) do
        sub[i] = { text = o[2], radio = true, checked_func = function() return p.current == o[1] end,
            callback = function() p.current = o[1]; p.onpick(o[1]) end }
    end
    return { text_func = function()
        local now = Rows.chosen(p)
        if not p.label then return now or "" end
        return p.label .. (now and ": " .. now or "")
    end, sub_item_table = sub }
end

-- The lines of a tab.
function TopMenu:lines(model)
    local list = {}
    for _i, text in ipairs(model.intro) do list[#list + 1] = { text = text, enabled = false } end
    for _i, row in ipairs(model.rows) do
        for _j, p in ipairs(row) do
            local item = line[p.kind] and line[p.kind](p, self)
            if item then
                item.keep_menu_open = true
                item.help_text = p.help
                item.menu_item_id = p.label or p.text   -- (coming back from its choices shows its page)
                list[#list + 1] = item
            end
        end
    end
    return list
end

-- Build the open tab's content and take from it what the menu shows.
function TopMenu:read()
    self.model = Reading.read(Part.collect(self.build, self))
    return self.model
end

-- Which tab the content was built for.
function TopMenu:tabIndex()
    local t = self.model.tabs
    for i, tab in ipairs(t.tabs) do if tab[1] == t.current then return i end end
    return 1
end

-- Put the lines of the content in the tab they belong to.
function TopMenu:fill()
    local tab = self.tables[self:tabIndex()]
    for i = #tab, 1, -1 do tab[i] = nil end
    for i, item in ipairs(self:lines(self.model)) do tab[i] = item end
end

function TopMenu:init()
    self.dimen = Screen:getSize()
    self:read()
    self.tables = {}
    for i, t in ipairs(self.model.tabs.tabs) do
        self.tables[i] = { icon = t.stock_icon or "appbar.settings", callback = function()
            if self:tabIndex() == i then return end
            -- (picking the tab builds the sheet again, which fills this table)
            self.switching = true
            self.model.tabs.onpick(t[1])
            self.switching = false
        end }
    end
    self:fill()
    self.menu = TouchMenu:new{ is_fresh = false, width = Screen:getWidth(), last_index = self:tabIndex(), tab_item_table = self.tables,
        show_parent = self, close_callback = function() self:onClose() end }
    -- (KOReader's menu lists its lines again after a callback, which may have closed it)
    self.menu.updateItems = function(menu, ...)
        if not self.gone then return TouchMenu.updateItems(menu, ...) end
    end
    -- (without KOReader's full screen flash: the page under it has not changed)
    self.menu.onCloseWidget = function(menu)
        UIManager:setDirty(nil, "ui", menu.dimen)
    end
    self[1] = self.menu
end

function TopMenu:onShow()
    UIManager:setDirty(self, function() return "ui", self.menu.dimen end)
end

-- Build the open tab again, after something changed. A list of choices that is
-- open stays open.
function TopMenu:rebuild()
    if self.gone then return end
    self.built = (self.built or 0) + 1
    self:read()
    self:fill()
    if not self.switching then self.menu:updateItems() end
end

-- As Window:change.
function TopMenu:change(fn)
    local built = self.built
    fn()
    if not self.gone and built == self.built then self:rebuild() end
end

function TopMenu:onClose()
    UIManager:close(self)
    if self.on_close then self.on_close() end
    return true
end
TopMenu.onCloseMenu = TopMenu.onClose

function TopMenu:onCloseWidget()
    self.gone = true
    if self.on_uncover then self.on_uncover() end
    self:free()
    if self.on_closed then self.on_closed() end
end

return TopMenu
