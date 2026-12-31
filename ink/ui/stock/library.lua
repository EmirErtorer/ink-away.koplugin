--[[
The library in the KOReader theme: a list of the folder's folders and documents,
as KOReader lists files, with small covers for who turns them on (see
ink/ui/stock/grid.lua, which shows it). What the other themes keep in its header is
in its menu, from the icon at the left of the title.
]]

local HorizontalGroup = require("ui/widget/horizontalgroup")
local Library = require("ink/library")
local Storage = require("ink/storage")
local _ = require("ink/l10n")

local Lib = {}

Lib.COVERS = "inkaway_stock_covers"   -- true: small covers in the library, pages as pictures

-- Are covers and pages shown as pictures?
function Lib.covers(view) return view:getSetting(Lib.COVERS) == true end

-- Turn them on or off.
function Lib.setCovers(view, on) view:setSetting(Lib.COVERS, on or nil) end

-- Is `name` something the library lists as a file?
local function listed(name) return Library.isDocument(name) or Library.isPicture(name) end

-- How much is in folder `path`, as KOReader's file list says it: its folders, when it
-- has any, and its files.
function Lib.holds(path)
    local folders, files = Storage.tally(path, listed)
    return (folders > 0 and folders .. " \u{F114}  " or "") .. files .. " \u{F016}"
end

-- The path from the library down to folder `dir`, "Library" alone at the top.
function Lib.path(view, dir)
    local names = {}
    for i, c in ipairs(view:libraryCrumbs(dir) or { { view:libraryTitle(view:libraryDir()) } }) do names[i] = c[1] end
    return table.concat(names, " / ")
end

-- What the line of `it` says at its end: what a folder holds, when a document was
-- last changed, and a check mark for the open one.
local function ending(it)
    if it.folder then return Lib.holds(it.path) end
    if not it.mtime then return nil end
    return (it.selected and "\u{2713}  " or "") .. os.date("%Y-%m-%d", it.mtime)
end

-- What `it` is, under its name in the list with covers.
local function kind(view, it)
    if it.folder or it.action then return nil end
    if it.picture then return _("Picture") end
    if view:isNotebookPath(it.path, it.mtime) then return _("Notebook") end
    return Library.isBoardFile(it.path) and _("Board") or _("Drawing")
end

-- Add to `o`, what the library asks its window for, what makes it a list.
function Lib.dress(view, o)
    o.look = function() return Lib.covers(view) and "lines" or "list" end
    o.pictures = true
    o.right = ending
    o.note = function(it) return kind(view, it) end
    o.on_menu = function() view:libraryMenu() end
    o.on_menu_hold = function() view:libraryNewSheet() end
end

-- The first rows of the library's menu, what the header holds in the other themes:
-- add(widget) puts a row in it, close() closes it.
function Lib.menuTop(view, add, content_w, close)
    local function act(label, cb) return view:actionButton(label, content_w, function() close(); cb() end) end
    add(HorizontalGroup:new{ act("+ " .. _("New"), function() view:libraryNewSheet() end),
        act(_("Search"), function() view:openSearch("library") end) })
    add(act(_("Cards"), function() view:openCards() end))
end

-- The switch for the covers, `menu` the sheet it is in; changed() runs after it.
function Lib.coversSwitch(view, menu, width, changed)
    return require("ink/ui/controls").ToggleRow:new{ label = _("Show covers"), is_on = Lib.covers(view), width = width,
        parent = menu, callback = function(on) Lib.setCovers(view, on); changed() end }
end

-- What the switch says on a long press.
function Lib.coversHint(view, width)
    return view:sheetHint(_("Small pictures of your notebooks, drawings and pages. Lists open faster without them."), width)
end

return Lib
