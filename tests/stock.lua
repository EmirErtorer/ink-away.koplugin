-- The KOReader theme (ink/ui/stock/): a sheet is read into a title, what it says
-- and rows of controls, the rows become KOReader's own buttons, and changing the
-- theme changes nothing for the others.
--
--   luajit tests/stock.lua

package.path = "./?.lua;./tests/mock/?.lua;" .. package.path

-- KOReader's window classes as far as the theme uses them.
local Movable = require("ui/widget/container/movablecontainer")
local function class(init)
    local C = {}
    function C:extend(o) o = o or {}; setmetatable(o, self); self.__index = self; return o end
    function C:new(o) o = self:extend(o); if o.init then o:init() end; return o end
    C.init = init
    function C:free() self.freed = (self.freed or 0) + 1 end
    return C
end
local ButtonDialog = class(function(self)
    local by_id, n = {}, 0
    for _i, row in ipairs(self.buttons) do for _j, b in ipairs(row) do n = n + 1; if b.id then by_id[b.id] = b end end end
    self.buttontable = { button_by_id = by_id }
    self.movable = Movable:new{ { getSize = function() return { w = 400, h = 40 * #self.buttons } end } }
    self.movable.dimen = { x = 100, y = 100, w = 400, h = 40 * #self.buttons }
    self.key_events = self.key_events or {}
end)
ButtonDialog.info_padding, ButtonDialog.info_margin = 1, 1
function ButtonDialog.addWidget() end
function ButtonDialog:getScrolledOffset() return self.scrolled end
function ButtonDialog:setScrolledOffset(p) self.scrolled = p end
function ButtonDialog:moveFocusTo() end
package.loaded["ui/widget/buttondialog"] = ButtonDialog
local TouchMenu = class()
function TouchMenu:updateItems() self.updated = (self.updated or 0) + 1 end
package.loaded["ui/widget/touchmenu"] = TouchMenu
package.loaded["ui/widget/scrolltextwidget"] = class()
local CenterContainer = class()
package.loaded["ui/widget/container/centercontainer"] = CenterContainer
local TextBoxWidget = require("ui/widget/textboxwidget")
TextBoxWidget.PTF_HEADER, TextBoxWidget.PTF_BOLD_START, TextBoxWidget.PTF_BOLD_END = "", "<b>", "</b>"

local settings = require("testenv").settings()
_G.G_reader_settings = {
    readSetting = function(_, k) return settings[k] end,
    saveSetting = function(_, k, v) settings[k] = v end,
    isTrue = function(_, k) return settings[k] == true end,
}

local UIManager = require("ui/uimanager")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local SpinWidget = require("ui/widget/spinwidget")
local TextWidget = require("ui/widget/textwidget")
local VerticalGroup = require("ui/widget/verticalgroup")
local Skin = require("ink/ui/skin")

local checks, failures = 0, 0
local function ok(cond, what)
    checks = checks + 1
    if not cond then failures = failures + 1; print("FAIL: " .. what) end
end
local function theme(id) settings[Skin.SETTING] = id; Skin.refresh() end
theme("koreader")

local Controls = require("ink/ui/stock/controls")
local Numbers = require("ink/ui/stock/numbers")
local Part = require("ink/ui/stock/part")
local Reading = require("ink/ui/stock/reading")
local Rows = require("ink/ui/stock/rows")
local Sheets = require("ink/ui/stock/sheets")
local TopMenu = require("ink/ui/stock/topmenu")
local Window = require("ink/ui/stock/window")

local function group(list) return VerticalGroup:new(list) end
local function side(list) return HorizontalGroup:new(list) end
local function text(t, bold, grey)
    return Part:new{ kind = "text", text = t, bold = bold,
        color = grey and { getColor8 = function() return { a = 0x80 } end } or nil }
end
local function hint(t) return Sheets.sheetHint(nil, t) end
local function button(t, dark, cb) return Sheets.actionButton(nil, t, 100, cb, dark) end
-- The buttons of a sheet's rows, by what they say.
local function rowsOf(list, sheet)
    local rows, by = Rows.make(Reading.read(group(list)), sheet), {}
    for _i, row in ipairs(rows) do for _j, b in ipairs(row) do by[b.text] = b end end
    return rows, by
end
-- What a long press on `b` shows.
local function held(b)
    UIManager.shown = nil
    if b.hold_callback then b.hold_callback() end
    return UIManager.shown and UIManager.shown.text
end

-- ---- a sheet read: what it says, and its controls in order -------------------------
do
    local picture = { getSize = function() return { w = 9, h = 9 } end, paintTo = function() end }
    local m = Reading.read(group{
        Sheets.sheetTitle(nil, "Sync", 300, "Done"), hint("What it does."), text("Warning", true), picture,
        button("First"), hint("About the first."), text("More about it.", false, true),
        text("Scan this", false, true), hint("https://example.org/x"),
        side{ button("Left"), HorizontalSpan:new{ width = 5 }, button("Right") }, hint("About the right one."),
        text("Page turn buttons"), hint("Which these are."), button("Forward"),
    })
    ok(m.title.text == "Sync" and m.title.close_text == "Done", "read: the title and what closes the sheet")
    ok(m.intro[1] == "What it does." and m.intro[2] == "Warning", "read: what is said before the first control")
    ok(m.bold and m.bold[2] and not m.bold[1], "read: a bold line of it stays bold")
    ok(#m.pictures == 1 and m.pictures[1] == picture, "read: a picture is shown as it is")
    ok(m.rows[1][1].text == "First" and m.rows[1][1].help == "About the first.\n\nMore about it.\n\nScan this",
        "read: a hint and a grey paragraph explain the control over them")
    ok(m.intro[3] == "https://example.org/x", "read: an address to type is never hidden")
    ok(#m.rows[2] == 2 and m.rows[2][2].help == "About the right one.", "read: buttons side by side are one row")
    ok(m.rows[3][1].kind == "text" and m.rows[4][1].help == "Which these are.",
        "read: a hint right under a heading explains the control after it")

    m = Reading.read(group{ side{ TextWidget:new{ text = "4 of 9", face = {} }, HorizontalSpan:new{ width = 5 },
        TextWidget:new{ text = "pages", face = {} } }, button("Stop") })
    ok(#m.intro == 1 and m.intro[1] == "4 of 9 pages", "read: words side by side are one line")
    m = Reading.read(group{ side{ group{ button("") , text("Lines") }, group{ button(""), text("Dots") } } })
    ok(m.rows[1][1].text == "Lines" and m.rows[1][2].text == "Dots", "read: a button is called what is written under it")
    m = Reading.read(group{ button("One"), text("Width"), Sheets.segmentedRow(nil, { { 1, "Thin" }, { 2, "Wide" } }, 1, 100) })
    ok(#m.rows == 2 and m.rows[2][1].label == "Width", "read: a heading over choices names them")
end

-- ---- rows: KOReader's ways of saying things ----------------------------------------
do
    local closed, coffee, own = 0, 0, 0
    local rows, by = rowsOf{
        Sheets.sheetTitle(nil, "T", 300, "Done", function() closed = closed + 1 end, nil,
            { icon = "coffee", cb = function() coffee = coffee + 1 end }),
        button("Main thing", true), button("Other thing"),
        Controls.toggle{ label = "A switch", is_on = true, callback = function(on) own = on end }, hint("What it is for."),
        Sheets.navRow(nil, "x", "Opens", 100), Sheets.listRow(nil, "x", "Row", { "3 pages", "today" }, 100),
        Sheets.makeTile(nil, "x", 9, 9, 9, nil, nil, "Tile", "Its note"),
    }
    ok(not by["Main thing"].checked_func and not by["Other thing"].checked_func, "rows: no check mark on something to do")
    ok(by["A switch"].checked_func() == true, "rows: a switch that is on has a check mark")
    by["A switch"].callback()
    ok(own == false and by["A switch"].checked_func() == false, "rows: and none once it is tapped")
    ok(held(by["A switch"]) == "What it is for.", "rows: a long press explains it")
    ok(not by["Main thing"].hold_callback, "rows: nothing to hold where there is nothing to say")
    ok(by["Opens \u{25B8}"] and by["Row  (3 pages, today)"], "rows: what opens a sheet says so, a list's notes are in brackets")
    local last = rows[#rows]
    ok(#last == 2 and last[1].text == "Support" and last[2].text == "Done", "rows: what closes the sheet is last, words for icons")
    last[1].callback(); last[2].callback()
    ok(coffee == 1 and closed == 1, "rows: and both work")

    by = select(2, rowsOf{ Sheets.makeTile(nil, "x", 9, 9, 9, true, nil, "Pencil"), Sheets.makeTile(nil, "x", 9, 9, 9, false, nil, "Marker"),
        button("Save", true) })
    ok(by["Pencil"].checked_func() and not by["Marker"].checked_func() and not by["Save"].checked_func,
        "rows: the tile in use is ticked, and not the main button under the tiles")
    rows, by = rowsOf{ button("Portrait", true), button("Landscape", false) }
    ok(#rows == 2 and by["Portrait"].checked_func() and not by["Landscape"].checked_func(),
        "rows: one of several chosen has the check mark")
    local kept
    by = select(2, rowsOf{ Sheets.listRow(nil, "x", "Held", nil, 9, nil, function() kept = true end), hint("Help") })
    by["Held"].hold_callback()
    ok(kept, "rows: a button's own long press stays its own")
    local _r, pager = rowsOf{ Sheets.pagerRow(nil, 0, 3, 100, 5, function() end) }
    ok(pager["\u{25C0}"].enabled == false and pager["\u{25B6}"].enabled and pager["1 / 3"], "rows: pages, no way back from the first")
end

-- ---- choices, in a window of their own ----------------------------------------------
do
    local picked, changed = nil, 0
    local sheet = { change = function(_, fn) changed = changed + 1; fn() end }
    local _r, by = rowsOf({ Sheets.labelledRow(nil, "Side", { { "top", "Top" }, { "left", "Left" } }, "top", 100,
        function(v) picked = v end), hint("Where it is.") }, sheet)
    ok(by["Side: Top"] and held(by["Side: Top"]) == "Where it is.", "choices: one line says the name and what is chosen")
    by["Side: Top"].callback()
    local w = UIManager.shown
    ok(w.modal and w.title == "Side" and #w.buttons == 2 and w.buttons[1][1].checked_func() and not w.buttons[2][1].checked_func(),
        "choices: the one in use is ticked, over the sheet")
    w.buttons[2][1].callback()
    ok(picked == "left" and changed == 1 and w.buttons[2][1].checked_func == nil,
        "choices: a pick is used, and its button is left alone after")
    local rows = rowsOf({ Sheets.segmentedRow(nil, { { 1, "a" }, { 2, "b" }, { 3, "c" }, { 4, "d" }, { 5, "e" } }, 2, 100, function() end) }, sheet)
    ok(#rows == 2 and #rows[1] == 3 and rows[1][2].checked_func(), "choices: without a name they are buttons, three to a row")
end

-- ---- numbers -------------------------------------------------------------------------
do
    local set, released
    local function slider(o)
        o.label, o.on_set, o.on_release = "Size", function(v) set = v end, function(v) released = v end
        return Controls.slider(o)
    end
    local px = slider{ value = 40, min = 10, max = 90, step = 5, format = function(v) return v .. " px" end }
    local _r, by = rowsOf({ px }, { change = function(_, fn) fn() end })
    ok(by["Size: 40 px"] ~= nil, "numbers: the line says the value as the slider does")
    by["Size: 40 px"].callback()
    local spin = SpinWidget.last
    ok(spin.modal and spin.value == 40 and spin.value_min == 10 and spin.value_max == 90 and spin.value_step == 5 and spin.unit == "px",
        "numbers: KOReader's number window with the slider's range and unit")
    spin.value = 55; spin:callback()
    ok(set == 55 and released == 55 and px.value == 55, "numbers: Apply sets it as letting go of the slider does")

    local named = slider{ value = 0, min = 0, max = 3, format = function(v) return v == 0 and "off" or v .. " strokes" end }
    spin = Numbers.window(named)
    ok(spin.value_table and spin.value_table[1] == "off" and spin.value_table[4] == "3 strokes" and spin.value_index == 1,
        "numbers: values with names are listed by name")
    spin.value_index = 3; spin:callback()
    ok(set == 2, "numbers: and set by their place")

    local many = slider{ value = 7, min = 0, max = 5000, format = function(v) return "no. " .. v end, edit_text = tostring }
    ok(Numbers.window(many) == nil, "numbers: too many names for a list are typed")
    local InputDialog, typed = require("ui/widget/inputdialog"), nil
    InputDialog.getInputText = function() return typed end
    InputDialog.onShowKeyboard = InputDialog.onShowKeyboard or function() end
    Numbers.open(many, "Size")
    local d = UIManager.shown
    ok(d.modal and d.input == "7" and d.input_type == "number", "numbers: the field starts with the value")
    typed = "9999"; d.buttons[1][2].callback()
    ok(set == 5000, "numbers: what is typed stays in the range")
    typed, set = "", nil; Numbers.open(many, "Size"); UIManager.shown.buttons[1][2].callback()
    ok(set == nil, "numbers: nothing typed changes nothing")
end

-- ---- the window -----------------------------------------------------------------------
do
    local built, on, closes, gone, uncovered = 0, false, 0, 0, 0
    local w
    local function build(win)
        built = built + 1
        return group{ Sheets.sheetTitle(nil, "T", 300, "Done", function() UIManager:close(win) end),
            Controls.toggle{ label = "Plain", is_on = on, callback = function(v) on = v end },
            Controls.toggle{ label = "Again", is_on = on, callback = function(v) on = v; win:rebuild() end },
            Sheets.labelledRow(nil, "Side", { { 1, "One" }, { 2, "Two" } }, 1, 100, function() end) }
    end
    w = Window:new{ build = build, on_close = function() closes = closes + 1 end, on_closed = function() gone = gone + 1 end,
        on_uncover = function() uncovered = uncovered + 1 end }
    UIManager.reset(); UIManager:show(w)
    ok(w.modal and w.title == "T" and #w.buttons == 4 and built == 1, "window: built once, a row for each control")
    local plain, again = w.buttons[1][1], w.buttons[2][1]
    plain.callback()
    ok(built == 1 and plain.checked_func, "window: a plain switch builds nothing again")
    w.scrolled = { x = 0, y = 120 }
    UIManager.refreshes = {}
    again.callback()
    ok(built == 2 and again.checked_func == nil, "window: a button that built it again is left alone after")
    ok(w.scrolled.y == 120, "window: it keeps its place")
    ok(#UIManager.refreshes == 1 and UIManager.last().widget == w, "window: refreshed once, alone, when its size is the same")
    w:change(function() end)
    ok(built == 3, "window: a change shows")
    w:change(function() w:rebuild() end)
    ok(built == 4, "window: once, when the change showed itself")
    w:onTapClose(nil, { pos = { x = 5, y = 5, notIntersectWith = function() return false end } })
    ok(closes == 0, "window: a tap on it leaves it open")
    w:onTapClose(nil, { pos = { x = 5, y = 5, notIntersectWith = function() return true end } })
    ok(closes == 1 and gone == 1 and uncovered == 1 and w.gone and UIManager.stackCount() == 0 and w.tap_pos.x == 5,
        "window: a tap beside it closes it")
    w:rebuild(); w:change(function() end)
    ok(built == 4, "window: closed, it is not built again")

    w = Window:new{ build = build, keep_open = true }
    UIManager:show(w)
    w:onTapClose(nil, { pos = { notIntersectWith = function() return true end } })
    ok(not w.gone and w.dismissable == false, "window: one to keep open stays")
    local done = w.buttons[4][1]
    done.callback()
    ok(w.gone and w.freed >= 1, "window: Done closes and frees it")
end

-- ---- the top menu, for a sheet with tabs ----------------------------------------------
do
    local tab, side_now, on = "page", "top", true
    local m
    local function build(menu)
        local g = group{ Sheets.sheetTitle(nil, "Settings", 300), Sheets.tabBar(nil, { { "page", "Page" }, { "files", "Files" } }, tab, 300,
            function(id) tab = id; menu:rebuild() end) }
        if tab == "page" then
            g[#g + 1] = Sheets.labelledRow(nil, "Side", { { "top", "Top" }, { "left", "Left" } }, side_now, 100,
                function(v) side_now = v; menu:rebuild() end)
            g[#g + 1] = hint("Where the bar is.")
            g[#g + 1] = Controls.toggle{ label = "Map", is_on = on, callback = function(v) on = v end }
        else
            g[#g + 1] = Sheets.navRow(nil, "x", "Trash", 100, function() end)
        end
        return g
    end
    m = TopMenu:new{ build = build }
    local page, files = m.tables[1], m.tables[2]
    ok(#page == 2 and #files == 0, "menu: only the open tab is built")
    ok(page[1].text_func() == "Side: Top" and page[1].help_text == "Where the bar is." and page[1].keep_menu_open,
        "menu: a choice says what is chosen, and explains itself")
    ok(page[2].checked_func() == true, "menu: a switch has its check mark")
    page[1].sub_item_table[2].callback()
    ok(side_now == "left" and page[1].text_func() == "Side: Left" and m.menu.updated == 1, "menu: a pick is used and shown")
    files.callback()
    ok(tab == "files" and #files == 1 and files[1].text == "Trash \u{25B8}", "menu: a tab is built when it is opened")
    UIManager:show(m); m:onClose(); m.menu:updateItems()
    ok(m.gone and m.menu.updated == 1, "menu: nothing is listed again once it is closed")
end

-- ---- the view: every theme its own, and nothing left of this one in the others ---------
do
    local BB = require("ffi/blitbuffer")
    local IconMenu = require("ink/ui/iconmenu")
    theme("classic")
    BB.out_of_bounds = 0
    UIManager.reset()
    local InkAwayView = dofile("ink/view.lua")
    local view = InkAwayView:new{}
    local function plain() return not Part.is(view:actionButton("x", 100, function() end)) end
    local function open(name)
        view[name](view)
        for f in pairs(view._sheet_fields or {}) do if view[f] then return view[f], f end end
    end
    local function closeAll() for f in pairs(view._sheet_fields or {}) do view:closeSheet(f) end end

    ok(not Skin.stock() and plain(), "Classic: its own controls")
    local w = open("openGestureSettings")
    ok(w and getmetatable(w) ~= Window and getmetatable(w).__index ~= Window, "Classic: its own sheet")
    closeAll()

    theme("koreader")
    ok(Skin.stock() and not Skin.themed() and not Skin.dark(), "KOReader: a theme with no colours of its own")
    for _i, name in ipairs({ "openGestureSettings", "openGuide", "openSupport", "openSync", "syncWhenSheet", "syncWhatSheet",
            "openGridSettings", "openUpdates" }) do
        local sheet = open(name)
        ok(sheet and getmetatable(sheet) == Window, name .. ": a window of KOReader")
        local blank, rows = 0, sheet and sheet.buttons or {}
        for _j, row in ipairs(rows) do
            for _k, b in ipairs(row) do if (b.text or "") == "" and not b.stock_rgb then blank = blank + 1 end end
        end
        ok(#rows > 0 and blank == 0, name .. ": every button has a name")
        closeAll()
    end
    open("openGestureSettings")
    local line
    for _i, row in ipairs(view._gestures_dialog.buttons) do if row[1].text:find("^Two%-finger tap: ") then line = row[1] end end
    ok(line and not line.checked_func, "gestures: a trigger and what it does are one line")
    closeAll()
    ok(IconMenu.building == nil and Part.building == false, "KOReader: nothing left half built")

    theme("classic")
    ok(plain(), "back to Classic: its own controls again")
    w = open("openGestureSettings")
    ok(w and getmetatable(w) ~= Window, "back to Classic: its own sheet again")
    closeAll()
    for _i, id in ipairs({ "cyber", "solar", "comic" }) do
        theme(id)
        ok(Skin.themed() and not Skin.stock(), id .. ": not touched by this theme")
    end
end

print(("stock: %d checks, %d failures"):format(checks, failures))
os.exit(failures == 0 and 0 or 1)
