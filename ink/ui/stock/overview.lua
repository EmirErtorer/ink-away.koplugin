--[[
The pages of a notebook in the KOReader theme (see ink/view/overview.lua): a list of
them, or cards with pictures when covers are shown, in KOReader's list window
(ink/ui/stock/grid.lua). The title is the notebook's name. Its menu, from the icon at
the left, holds what the other themes keep in the header, and one step up is the list
of the folder's notebooks and folders, which are the tabs of the other themes.
]]

local Lib = require("ink/ui/stock/library")
local Storage = require("ink/storage")
local ThumbGrid = require("ink/ui/thumbgrid")
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local _ = require("ink/l10n")

local Overview = {}

-- The name of the notebook shown, or of the folder when it has none.
function Overview.overviewTitle(self)
    local ov = self._ov
    return ov.path and Storage.stem(ov.path) or self:overviewFolderTitle(ov.dir)
end

-- One step up from the pages is the list of notebooks.
function Overview.overviewUp(self)
    return function() Overview.openNotebooks(self) end
end

-- The line under the title: the folder, and what is left out.
local function about(view)
    local ov = view._ov
    if not ov then return nil end
    return view:overviewFolderTitle(ov.dir) .. (ov.starred and " \u{00B7} " .. _("Starred pages") or "")
end

-- Add to `o`, what the overview asks its window for, what this theme shows.
function Overview.dress(view, o)
    o.look = function() return Lib.covers(view) and "grid" or "list" end
    o.cols, o.rows = 3, 2   -- (as many pages to draw as in the other themes)
    o.about = function() return about(view) end
    o.name = function(it) return it.page.title and it.label or string.format(_("Page %d"), it.index) end
    o.right = function(it) return it.star and "\u{2605}" or nil end
    o.on_menu = function() Overview.menu(view) end
    local gone = o.on_close
    o.on_close = function()
        gone()
        if view._ov_list then view._ov_list:close() end
    end
end

-- The overview's menu.
function Overview.menu(view)
    local ov = view._ov
    if ov.picked then return view:overviewPickedMenu() end
    local field = "_ov_options"
    local function close() view:closeSheet(field) end
    view:showSheet(field, function(menu)
        local function act(label, cb) return view:actionButton(label, 0, function() close(); cb() end) end
        return VerticalGroup:new{
            view:sheetTitle(view:overviewTitle(), 0, _("Close"), close),
            view:navRow(nil, _("Notebooks"), 0, function() close(); Overview.openNotebooks(view) end),
            act(_("Library"), function()
                local dir = view._ov.dir
                view._overview:close()
                view:openLibrary(dir, true)
            end),
            act(_("Search"), function() view:openSearch("overview") end),
            act(_("Select pages"), function() view:overviewStartPicking() end),
            require("ink/ui/controls").ToggleRow:new{ label = _("Starred pages"), is_on = ov.starred, parent = menu,
                callback = function() close(); view:overviewToggleStarred() end },
            Lib.coversSwitch(view, menu, 0, function() close(); view:refreshOverview() end),
            Lib.coversHint(view) }
    end)
end

-- The folders and notebooks of the overview's folder as a list: a tap goes into a folder
-- or shows a notebook's pages, a hold opens its menu.
function Overview.openNotebooks(view)
    local list
    list = ThumbGrid:new{
        look = function() return "list" end,
        title = "", about = function() return Lib.path(view, view._ov.dir) end,
        items = {}, tab_marks = true,
        right = function(tab) return tab.folder and Lib.holds(tab.path) or tab.selected and "\u{2713}" or nil end,
        on_pick = function(tab)
            if tab.folder then
                list.came_from = nil
                return Overview.goTo(view, tab.path)
            end
            view._ov.path = tab.path
            list:close()
        end,
        on_hold = function(tab) view:overviewTabMenu(tab) end,
        actions = {
            { "+ " .. _("Folder"), function()
                view:promptNewFolder(view._ov.dir, function() view:refreshOverview() end)
            end },
            { "+ " .. _("Notebook"), function() view:openNotebookPaper(view._ov.dir) end },
        },
        -- (closed: the pages of the notebook chosen, in its own folder)
        on_close = function()
            view._ov_list = nil
            local ov = view._ov
            if not ov then return end
            if ov.path then ov.dir = Storage.dirName(ov.path) end
            view:overviewShowTab(ov.path)
        end,
    }
    view._ov_list = list
    Overview.refreshList(view)
    UIManager:show(list)
end

-- Show folder `dir` in the list of notebooks. The pages under it stay as they are until
-- a notebook is chosen.
function Overview.goTo(view, dir)
    view._ov_list.came_from = view._ov.dir
    view._ov_list.gpage = 0
    view._ov.dir = dir
    Overview.refreshList(view)
end

-- Show the list of notebooks again, after something in it changed.
function Overview.refreshList(view)
    local ov, list = view._ov, view._ov_list
    list.on_back = ov.dir ~= ov.root and Storage.within(ov.dir, ov.root)
        and function() Overview.goTo(view, Storage.dirName(ov.dir)) end or nil
    list:setItems((view:overviewTabs(ov.dir, ov.path)), view:overviewFolderTitle(ov.dir))
end

return Overview
