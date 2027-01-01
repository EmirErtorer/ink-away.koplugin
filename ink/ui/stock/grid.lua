--[[
The KOReader theme's full screen lists and grids: KOReader's own Menu (its title
bar, its lines, its page arrows, its way to a page or a letter), answering to all
that ink/ui/thumbgrid.lua does, which hands over to it while the theme is on. So
the library, the pages of a notebook and every chooser of pictures are KOReader
windows, and the code that opens them stays the same.

It shows its items in one of three looks: "list", KOReader's plain list, which
reads and draws no picture; "lines", taller lines with a note under each name and
a small picture when there are any; and "grid", cards with a picture and a name.
Only what is on the page shown is made.
]]

local BD = require("ui/bidi")
local BottomContainer = require("ui/widget/container/bottomcontainer")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device = require("device")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local InputContainer = require("ui/widget/container/inputcontainer")
local Menu = require("ui/widget/menu")
local Size = require("ui/size")
local TextBoxWidget = require("ui/widget/textboxwidget")
local UIManager = require("ui/uimanager")
local Cells = require("ink/ui/stock/cells")

local Screen = Device.screen

local Grid = Menu:extend{
    -- (what ThumbGrid takes: title, items, render, on_pick, on_hold, on_back, on_back_top,
    -- crumbs, on_crumbs_more, on_close, actions, empty_text, folder_tile, tabs, start,
    -- cols, rows, modal; and in this theme only:)
    look = nil,         -- function() -> "list", "lines" or "grid" (the default)
    on_menu = nil,      -- function(): what the icon at the left of the title opens; without
    on_menu_hold = nil, -- it the actions are buttons along the bottom
    foot = nil,         -- true: buttons along the bottom as well
    about = nil,        -- function() -> the line under the title (the path when not given)
    right = nil,        -- function(item) -> what a line says at its end
    note = nil,         -- function(item) -> what a line says under the name
    name = nil,         -- function(item) -> its name in a list, when not its label
    tab_marks = nil,    -- the lines have room for the colour of a notebook's tab
    line_h = 64,        -- the height of a line in the "lines" look (as Cover Browser's)
    pictures = nil,     -- the lines have a picture (with render)
    is_borderless = true,
    is_popout = false,
    covers_fullscreen = true,
    stop_events_propagation = true,
}

------------------------------------------------------------------------------
-- What it says
------------------------------------------------------------------------------

-- The line under the title: about(), or the path down to the folder shown.
function Grid:underTitle()
    if self.about then return self.about() or "" end
    local names = {}
    for i, c in ipairs(self.crumbs or {}) do names[i] = c[1] end
    return table.concat(names, " / ")
end

-- The name of item `it` in a list.
function Grid:nameOf(it)
    if self.name then return self.name(it) end
    return it.folder and it.label .. "/" or it.label
end

-- The colour a notebook was given, before its name.
local function colourMark(color)
    return FrameContainer:new{ background = color, bordersize = Size.border.thin, padding = 0,
        CenterContainer:new{ dimen = Geom:new{ w = Screen:scaleBySize(10), h = Screen:scaleBySize(20) },
            HorizontalSpan:new{ width = 0 } } }
end

-- The items as entries of KOReader's Menu, after the line that goes up a folder.
-- A document is bold, as in KOReader's file list.
function Grid:entries()
    local list = {}
    if self.on_back and self.kind ~= "grid" then
        list[1] = { text = BD.mirroredUILayout() and BD.ltr("../ \u{2B06}") or "\u{2B06} ../", is_go_up = true }
    end
    for _i, it in ipairs(self.items) do
        local e = { it = it, text = self:nameOf(it), bold = it.bold or (it.path ~= nil and not (it.folder or it.picture)) or nil }
        list[#list + 1] = e
        if it.color then e.state = colourMark(it.color) end
        if it.selected then list.current = #list end
    end
    return list
end

-- What an empty list says, under the line that goes up.
function Grid:sayEmpty()
    local gap = Size.padding.fullscreen
    table.insert(self.item_group, CenterContainer:new{
        dimen = Geom:new{ w = Screen:getWidth(), h = Screen:scaleBySize(160) },
        TextBoxWidget:new{ text = self.empty_text, face = Font:getFace("cfont", 20), alignment = "center",
            width = Screen:getWidth() - 4 * gap } })
    self.item_group:resetLayout()
    self.content_group:resetLayout()
end

-- What entry `e` says at its end, asked when it is shown.
function Grid:rightOf(e)
    local it = e.it
    if not it then return nil end
    if it.checked ~= nil then return it.checked and "\u{2713}" or "\u{25A2}" end
    return self.right and self.right(it) or nil
end

------------------------------------------------------------------------------
-- The buttons along the bottom
------------------------------------------------------------------------------

-- The actions to show there: all when nothing else holds them, and while several
-- items are being chosen.
function Grid:footActions()
    local choosing = self.items[1] and self.items[1].checked ~= nil
    if self.on_menu and not (self.foot or choosing) then return nil end
    return self.actions and #self.actions > 0 and self.actions or nil
end

-- Make the buttons again for the actions there are now.
function Grid:makeFoot()
    local acts = self:footActions()
    if self.foot_table then self.foot_table:free(); self.foot_box[1] = nil end
    self.foot_table, self.foot_h = nil, 0
    if not acts then return end
    local row = {}
    for i, a in ipairs(acts) do row[i] = { text = a[1], callback = a[2] } end
    self.foot_table = require("ui/widget/buttontable"):new{ width = Screen:getWidth(), buttons = { row },
        zero_sep = true, show_parent = self }
    self.foot_h = self.foot_table:getSize().h
    self.foot_box = self.foot_box or BottomContainer:new{ dimen = Geom:new{} }
    self.foot_box[1] = self.foot_table
end

-- Put the buttons over the page arrows.
function Grid:placeFoot()
    local box = self.foot_box
    if not box then return end
    box.dimen.w, box.dimen.h = self.inner_dimen.w, self.inner_dimen.h - self.page_info:getSize().h
    local content = self[1][1]
    for i = #content, 1, -1 do if content[i] == box then table.remove(content, i) end end
    if self.foot_table then table.insert(content, box) end
end

------------------------------------------------------------------------------
-- Laying it out
------------------------------------------------------------------------------

function Grid:init()
    self.items = self.items or {}
    self.kind = self.look and self.look() or "grid"
    local under = self:underTitle()
    self.subtitle = (self.about or self.crumbs or self.on_menu) and under or nil
    self.title_bar_fm_style = self.subtitle ~= nil or nil
    self.title_bar_left_icon = self.on_menu and "appbar.menu" or nil
    self.state_w = self.tab_marks and Screen:scaleBySize(20) or nil
    self.item_table = self:entries()
    if not self.item_table.current and (self.start or 1) > 1 then self.first = self.start end
    self:makeFoot()
    Menu.init(self)
    self:placeFoot()
    self:offerUp()
    if self.first then self:onGotoPage(self:getPageNumber(self.first)); self.first = nil end
end

-- In a grid the way up is KOReader's arrow at the bottom left.
function Grid:offerUp()
    local up = self.kind == "grid" and self.on_back or nil
    if not up and not self.onReturn then return end
    self.onReturn = up
    self.onHoldReturn = self.on_back_top or up
    self.paths = { up and true }
    self.page_return_arrow:showHide(up ~= nil)
    self.page_return_arrow:enableDisable(up ~= nil)
end

-- The room for the items, how many are on a page and how large each is. KOReader
-- works out the room and its own lines; the buttons at the bottom take their part.
function Grid:_recalculateDimen(no_recalculate_dimen)
    local whole, page = self.inner_dimen, self.page
    self.inner_dimen = Geom:new{ w = whole.w, h = whole.h - self.foot_h }
    Menu._recalculateDimen(self, no_recalculate_dimen)
    self.inner_dimen = whole
    if self.kind ~= "list" then
        local room = self.available_height or self.item_dimen.h * self.perpage
        if self.kind == "lines" then
            self.perpage = math.max(1, math.floor(room / Screen:scaleBySize(self.line_h)))
            self.item_dimen = Geom:new{ x = 0, y = 0, w = whole.w, h = math.floor(room / self.perpage) }
        else
            local wide = Screen:getWidth() > Screen:getHeight()
            self.across, self.down = self.cols or (wide and 4 or 3), self.rows or (wide and 2 or 3)
            self.perpage = self.across * self.down
            self.item_dimen = Geom:new{ x = 0, y = 0, w = math.floor(whole.w / self.across), h = math.floor(room / self.down) }
        end
        self.page = page
        self.page_num = math.max(1, math.ceil(#self.item_table / self.perpage))
        if self.page > self.page_num then self.page = self.page_num end
    end
    self.per = self.perpage
end

-- The picture of item `it` in w x h, { bb, keep }, nil when it has none; second,
-- whether it is a drawn folder, which needs no border.
function Grid:pictureOf(it, w, h)
    if it.folder then
        local bb = self.folder_tile and self.folder_tile(it, math.min(w, h), Screen.night_mode and 0x00 or 0xFF)
        return bb and { bb = bb, keep = true } or nil, true
    end
    if it.icon then
        local ok, bb = pcall(require("ink/folderlook").iconPreview, it.icon, math.floor(math.min(w, h) * 0.6), 0xFF)
        return ok and bb and { bb = bb } or nil, true
    end
    local ok, bb = pcall(self.render, it, w, h)
    return ok and bb and { bb = bb } or nil
end

-- The line of entry `e` in the "lines" look.
function Grid:lineOf(e)
    local it = e.it
    local o = { entry = e, text = e.text, bold = e.bold, right = self:rightOf(e), dimen = self.item_dimen:copy() }
    if it then
        o.note = it.sub or (self.note and self.note(it))
        o.selected = it.selected
        if self.pictures then
            local room = Cells.lineRoom(o.dimen.h)
            local picture, bare = self:pictureOf(it, room, room)
            -- (a folder without a look of its own has only its name)
            if picture or not it.folder then o.pictures, o.picture, o.bare = true, picture, bare and picture ~= nil end
        end
    end
    return Cells.line(self, o)
end

-- The card of entry `e` in the "grid" look.
function Grid:cardOf(e)
    local it = e.it
    local text = it.star and "\u{2605} " .. it.label or it.label
    if it.checked ~= nil then text = (it.checked and "\u{2713} " or "\u{25A2} ") .. text end
    self.name_h = self.name_h or Cells.nameHeight()
    local w, h = Cells.cardRoom(self.item_dimen.w, self.item_dimen.h, self.name_h)
    local picture, bare = self:pictureOf(it, w, h)
    return Cells.card(self, { entry = e, text = text, picture = picture, bare = bare, name_h = self.name_h,
        selected = it.selected or it.checked, dimen = self.item_dimen:copy() })
end

-- Make the page of lines or cards, as Menu:updateItems makes its own.
function Grid:layOut(select_number)
    self.layout = {}
    self.item_group.align = "left"
    self.item_group:clear()
    self.page_info:resetLayout()
    self.return_button:resetLayout()
    self.content_group:resetLayout()
    self:_recalculateDimen()
    local row
    for i = 1, self.perpage do
        local index = (self.page - 1) * self.perpage + i
        local e = self.item_table[index]
        if not e then break end
        e.idx = index
        if self.kind == "lines" or not e.it then
            local line = self:lineOf(e)
            table.insert(self.item_group, line)
            table.insert(self.layout, { line })
        else
            if (i - 1) % self.across == 0 then
                row = HorizontalGroup:new{}
                table.insert(self.item_group, row)
                table.insert(self.layout, {})
            end
            local card = self:cardOf(e)
            table.insert(row, card)
            table.insert(self.layout[#self.layout], card)
        end
    end
    self:updatePageInfo(select_number)
    if self.mergeTitleBarIntoLayout then self:mergeTitleBarIntoLayout() end
    UIManager:setDirty(self.show_parent, function() return "ui", self.dimen end)
end

-- Show the page: KOReader's own lines in a list, whose ends are worked out for the
-- lines on it alone.
function Grid:updateItems(select_number, no_recalculate_dimen)
    if self.kind == "list" then
        self:_recalculateDimen(no_recalculate_dimen)
        for i = (self.page - 1) * self.perpage + 1, math.min(#self.item_table, self.page * self.perpage) do
            local e = self.item_table[i]
            e.mandatory = self:rightOf(e)
        end
        Menu.updateItems(self, select_number, true)
    else
        self:layOut(select_number)
    end
    if #self.items == 0 and self.empty_text then self:sayEmpty() end
    -- (the arrow keys reach the buttons at the bottom too)
    if self.foot_table then
        for _i, r in ipairs(self.foot_table.layout or {}) do table.insert(self.layout, r) end
    end
end

------------------------------------------------------------------------------
-- What ThumbGrid answers to
------------------------------------------------------------------------------

-- Replace the items, and the title when given, keeping the page; gpage = 0 before it
-- goes to the first, and came_from (a path) to the page that item is on.
function Grid:setItems(items, title, tabs)
    self.items = items or {}
    if tabs then self.tabs = tabs end
    local kind = self.look and self.look() or "grid"
    local first = kind ~= self.kind and (self.page - 1) * self.perpage + 1
    self.kind = kind
    if self.gpage then self.page, self.gpage = self.gpage + 1, nil end
    self:makeFoot()
    self:placeFoot()
    self.item_table = self:entries()
    if self.title_bar then
        if title then self.title = title; self.title_bar:setTitle(title, true) end
        self.title_bar:setSubTitle(self:underTitle(), true)
    end
    self:offerUp()
    if first then   -- (as many to a page as before no longer: the same ones are shown)
        self:_recalculateDimen()
        self.page = self:getPageNumber(first)
    end
    if self.came_from then
        self:_recalculateDimen()
        for i, e in ipairs(self.item_table) do
            if e.it and e.it.path == self.came_from then self.page = self:getPageNumber(i) end
        end
        self.came_from = nil
    end
    self:updateItems(1)
end

function Grid:showSelectedTab() end

function Grid:onMenuSelect(e)
    if e.is_go_up then
        self.on_back()
    elseif e.it and self.on_pick then
        self.on_pick(e.it)
    end
    return true
end

-- A hold on the line that goes up offers every folder above, or goes to the one there is.
function Grid:onMenuHold(e)
    if e.it then
        if self.on_hold then self.on_hold(e.it) end
    elseif e.is_go_up then
        if self.crumbs and #self.crumbs > 1 then
            require("ink/ui/thumbgrid").crumbTapped(self, { from = 1, to = #self.crumbs - 1 })
        elseif self.on_back_top then
            self.on_back_top()
        end
    end
    return true
end

function Grid:onLeftButtonTap()
    if self.on_menu then self.on_menu() end
end

function Grid:onLeftButtonHold()
    if self.on_menu_hold then self.on_menu_hold() end
end

function Grid:close() UIManager:close(self) end

-- Closed with its X or Back, as opposed to by its owner.
function Grid:onClose()
    self.closed_by_button = true
    self:close()
    return true
end
Grid.onCloseAllMenus = Grid.onClose

function Grid:onCloseWidget()
    self.item_group:free()
    Menu.onCloseWidget(self)
    if self.on_close then self.on_close() end
end

local Module = {}

-- A window of this theme for what ThumbGrid:new was asked for. The Menu of KOReader
-- before 2024.11 works its pages out in another way: there it is the other themes' grid.
function Module.new(class, o)
    if Menu.getPageNumber then return Grid:new(o) end
    o.render = o.render or function() end
    return InputContainer.new(class, o)
end

return Module
