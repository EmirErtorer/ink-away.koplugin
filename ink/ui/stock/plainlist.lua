--[[
A list that fills the screen, for the KOReader theme: KOReader's own list (its
Menu) as its bookmark list shows it, with the menu button at the left of the
title, Close at the right, the pages at the bottom and, on a list opened from
another one, KOReader's arrow back at the bottom left.

A line is { text, mandatory (at the right), bold, dim, callback, hold }; a line
without a callback only says something.
]]

local Device = require("device")
local Geom = require("ui/geometry")
local InputContainer = require("ui/widget/container/inputcontainer")
local Menu = require("ui/widget/menu")
local UIManager = require("ui/uimanager")

local PlainList = {}

-- A list for the screen `o.parent` (the widget shown, which holds the list). o.menu()
-- opens the title's menu and o.close() closes the screen.
function PlainList.new(o)
    local list = Menu:new{ title = "", item_table = {}, is_borderless = true, is_popout = false,
        title_bar_fm_style = true, title_shrink_font_to_fit = true, title_bar_left_icon = o.menu and "appbar.menu" or nil,
        items_per_page = G_reader_settings:readSetting("bookmarks_items_per_page"),
        items_font_size = G_reader_settings:readSetting("bookmarks_items_font_size"),
        show_parent = o.parent }
    function list:onMenuSelect(item)
        if item.callback then item.callback() end
        return true
    end
    function list:onMenuHold(item)
        if item.hold then item.hold() end
        return true
    end
    function list:onLeftButtonTap() if o.menu then o.menu() end end
    function list:onClose()
        o.close()
        return true
    end
    -- (the Back key goes where the arrow goes; Close closes the whole screen)
    function list:onListBack()
        if self.onReturn then self:onReturn() else self:onClose() end
        return true
    end
    if list.key_events and list.key_events.Close then
        list.key_events.ListBack, list.key_events.Close = list.key_events.Close, nil
    end
    return list
end

-- Show o.items under o.title and o.subtitle, from the page with line `o.at` (without
-- it, the page stays). o.back(): the arrow back, for a list opened from another.
function PlainList.fill(list, o)
    list.onReturn = o.back and function() o.back() end or nil
    list.paths = o.back and { true } or {}
    list:switchItemTable(o.title, o.items, o.at or -1, nil, o.subtitle or "")
end

-- A screen of Ink Away (`Class`, made on ink/cards/ui/base.lua) shown as a list: what
-- it knows and does stays, its drawing goes. The class made from it gives its lines
-- in fill() (into self.list) and opens the title's menu in openMenu().
function PlainList.screen(Class)
    local New = Class:extend{}
    function New:init()
        self.sw, self.sh = Device.screen:getWidth(), Device.screen:getHeight()
        self.dimen = Geom:new{ x = 0, y = 0, w = self.sw, h = self.sh }
        self.icons = {}
        self:setup()
        self.list = PlainList.new{ parent = self, menu = function() self:openMenu() end,
            close = function() self:closeAll() end }
        self[1] = self.list
        self:fill()
    end
    New.paintTo = InputContainer.paintTo
    function New:onShow()
        UIManager:setDirty(self, "ui")
        return true
    end
    -- (what changed shows: the lines again, on the page they were)
    function New:refresh() self:fill() end
    return New
end

-- The menu of a list, in KOReader's window of buttons: rows of { text, callback, on
-- (true or false: with a check mark or without), enabled }. A tap closes it first.
function PlainList.menu(title, rows)
    local dialog
    for _i, row in ipairs(rows) do
        for _j, b in ipairs(row) do
            local run, on = b.callback, b.on
            if on ~= nil then
                b.checked_func = function() return on end
                b.no_refresh_checkmark = true
            end
            b.callback = function()
                UIManager:close(dialog)
                run()
            end
        end
    end
    dialog = require("ui/widget/buttondialog"):new{ modal = true, title = title, title_align = "center", buttons = rows }
    UIManager:show(dialog)
end

-- The part of `text` a line has room for, `most` bytes of it: a passage can be pages
-- long.
function PlainList.cut(text, most)
    most = most or 300
    if #text <= most then return text end
    return (text:sub(1, most):gsub("[\192-\255][\128-\191]*$", "")) .. "\u{2026}"
end

return PlainList
