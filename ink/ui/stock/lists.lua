--[[
What the other themes list in a sheet, in the KOReader theme as KOReader's own full
screen list (ink/ui/stock/grid.lua): what a search found, the trash, and the pages and
notebooks a link can lead to. search.lua, trash.lua and links.lua in ink/view hand
over to it while the theme is on.
]]

local Lib = require("ink/ui/stock/library")
local Library = require("ink/library")
local Storage = require("ink/storage")
local ThumbGrid = require("ink/ui/thumbgrid")
local Trash = require("ink/trash")
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local _ = require("ink/l10n")

local Lists = {}

local TALL = 84   -- a line with two notes under its name

-- Show the list `o` describes (as for ThumbGrid) and keep it in view[field] while it is open.
local function open(view, field, o)
    view:closeSheet(field)
    view._sheet_fields = view._sheet_fields or {}
    view._sheet_fields[field] = true
    local gone, list = o.on_close, nil
    o.on_close = function()
        if view[field] == list then view[field] = nil end
        if gone then gone(list) end
    end
    o.modal = view.modal   -- (over annotation mode on a page that is modal)
    list = ThumbGrid:new(o)
    view[field] = list
    UIManager:show(list)
    return list
end

local function lines() return "lines" end
local function plain() return "list" end

-- The results of a search, see InkAwayView:showSearchResults.
function Lists.showSearchResults(self, results, query, inside, from)
    local field = "_search_sheet"
    local items = {}
    for i, hit in ipairs(results) do
        local _icon, title, notes = self:searchRow(hit)
        items[i] = { label = title, sub = notes, bold = hit.kind ~= "folder", hit = hit }
    end
    local count = #results == 1 and _("1 result") or string.format(_("%d results"), #results)
    local actions = { { _("New search"), function() self:closeSheet(field); self:openSearch(from) end } }
    if not inside then
        table.insert(actions, 1, { _("Look inside pages too"), function()
            self:closeSheet(field)
            self:runSearch(query, true, from)
        end })
    end
    open(self, field, { look = lines, line_h = TALL, title = "\u{201C}" .. query .. "\u{201D}", items = items,
        about = function()
            return count .. (inside and _(" \u{00B7} names and text inside pages") or _(" \u{00B7} names only"))
        end,
        empty_text = _("Nothing found."), actions = actions,
        on_pick = function(it)
            self:closeSheet(field)
            self:openSearchResult(it.hit, from)
        end })
end

-- What is in the trash, as items of a list.
local function trashItems(view, root)
    local items = {}
    for i, it in ipairs(Trash.list(root)) do
        local _icon, title, notes = view:trashRow(it)
        items[i] = { label = title, sub = notes, bold = it.kind ~= "folder", it = it }
    end
    return items
end

-- The trash's menu: its switch.
local function trashMenu(view)
    local field = "_trash_options"
    local width = view:sheetWidth()
    view:showSheet(field, function(menu)
        return VerticalGroup:new{
            view:sheetTitle(_("Trash"), width, _("Close"), function() view:closeSheet(field) end),
            require("ink/ui/controls").ToggleRow:new{ label = _("Keep deleted things in the trash"), is_on = view:trashOn(),
                width = width, parent = menu, callback = function(on) view:setSetting("inkaway_trash_keep", on) end },
            view:sheetHint(_("When this is off, what you delete is gone at once."), width) }
    end)
end

-- Ask before the trash is emptied.
local function emptyTrash(view, root)
    view:ask{ field = "_trash_ask", title = _("Empty the trash?"), text = _("Everything in it is deleted for good."),
        ok_text = _("Empty"), ok_icon = "trash", on_ok = function()
            Trash.empty(root)
            view:openTrash()
        end }
end

-- The trash, see InkAwayView:openTrash. It stays open under what a tap on an item
-- offers, and shows what is left when it is asked for again.
function Lists.openTrash(self)
    local root = self:libraryDir()
    pcall(Trash.purge, root)
    local items = trashItems(self, root)
    local actions = #items > 0 and { { _("Empty the trash"), function() emptyTrash(self, root) end } } or nil
    local list = self._trash_sheet
    if list then
        list.actions = actions
        return list:setItems(items)
    end
    open(self, "_trash_sheet", { look = lines, line_h = TALL, title = _("Trash"), items = items, actions = actions, foot = true,
        about = function() return string.format(_("Deleted things stay here for %d days."), Trash.KEEP_DAYS) end,
        empty_text = _("The trash is empty."),
        on_menu = function() trashMenu(self) end,
        on_pick = function(item)
            self:openActionSheet("_trash_item", item.label, item.sub[1], {
                { { _("Put back"), function() self:restoreTrashItem(item.it); self:openTrash() end },
                  { _("Delete for good"), function() self:confirmForget(item.it, item.label) end } },
            })
        end })
end

-- Choose the page a link leads to, see InkAwayView:chooseLinkTarget: the pages of a
-- notebook, and one step up the notebooks and folders of its folder.
function Lists.chooseLinkTarget(self, on_pick, on_cancel)
    local field, root = "_link_sheet", self:libraryDir()
    if self.notebook then self:nbSyncOut() end
    local list, picked, about
    local showFolder

    local function showPages(path, nb)
        local items = {}
        for i, p in ipairs(nb.pages) do
            items[i] = { label = p.title and i .. "  " .. p.title or string.format(_("Page %d"), i), to = i,
                selected = nb == self.notebook and i == nb.index }
        end
        local dir = Storage.dirName(path)
        about = Storage.stem(path)
        list.on_back = function() showFolder(dir) end
        list.actions = { { _("Another notebook\u{2026}"), list.on_back } }
        list.on_pick = function(it)
            picked = true
            self:closeSheet(field)
            on_pick(self:linkTo(path, nb, it.to))
        end
        list.gpage = 0
        list:setItems(items, _("Link to a page"))
    end

    function showFolder(dir)
        local folders, docs = Library.list(dir, root, "name")
        local items = {}
        for _i, f in ipairs(folders) do items[#items + 1] = { label = f.name, path = f.path, folder = true } end
        for _i, d in ipairs(docs) do
            if Library.isNotebookFile(d.path) then items[#items + 1] = { label = Storage.stem(d.path), path = d.path } end
        end
        about = Lib.path(self, dir)
        list.on_back = dir ~= root and Storage.within(dir, root) and function() showFolder(Storage.dirName(dir)) end or nil
        list.actions = nil
        list.on_pick = function(it)
            if it.folder then return showFolder(it.path) end
            local nb = it.path == self.doc_path and self.notebook or self:notebookFileDoc(it.path).nb
            if nb then showPages(it.path, nb) end
        end
        list.gpage = 0
        list:setItems(items, _("Choose a notebook"))
    end

    list = open(self, field, { look = plain, title = "", items = {}, empty_text = _("No notebooks here."),
        about = function() return about end,
        right = function(it) return it.folder and Lib.holds(it.path) or nil end,
        on_close = function(l) if l.closed_by_button and not picked and on_cancel then on_cancel() end end })
    if self.notebook and self.doc_path then showPages(self.doc_path, self.notebook) else showFolder(self:docDir()) end
end

return Lists
