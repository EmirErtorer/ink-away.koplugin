--[[
The everyday dialogs of Ink Away (see ink/view/dialogs.lua) in the KOReader theme:
KOReader's own message, question, text field, list, number and progress windows,
and its file list to pick a file or a folder. dialogs.lua hands over to it while
the theme is on.
]]

local UIManager = require("ui/uimanager")
local _ = require("ink/l10n")
local Numbers = require("ink/ui/stock/numbers")
local Part = require("ink/ui/stock/part")
local Storage = require("ink/storage")

local Dialogs = {}

-- Show `widget` and keep it in view[field] until it is gone, however that came;
-- `gone` runs then.
local function keep(view, field, widget, gone)
    view._sheet_fields = view._sheet_fields or {}
    view._sheet_fields[field] = true
    local class_close = widget.onCloseWidget
    widget.onCloseWidget = function(w, ...)
        if view[field] == w then view[field] = nil end
        if gone then gone() end
        if class_close then return class_close(w, ...) end
    end
    view[field] = widget
    UIManager:show(widget)
    return widget
end

-- A title and a text as one, the title first.
local function both(title, text)
    if title and text then return title .. "\n\n" .. text end
    return title or text
end

-- A switch for one of KOReader's dialogs, under what it says.
local function switch(dialog, o, on_change)
    local CheckButton = require("ui/widget/checkbutton")
    local check
    check = CheckButton:new{ text = o.label, checked = o.is_on and true or false, parent = dialog,
        callback = function() on_change(check.checked) end }
    dialog:addWidget(check)
end

-- A message, see InkAwayView:tell.
function Dialogs.tell(self, text, o)
    o = o or {}
    local field = o.field or "_message"
    self:closeSheet(field)
    local widget
    if o.toggle then
        widget = require("ui/widget/confirmbox"):new{ text = both(o.title, text), icon = "notice-info",
            no_ok_button = true, cancel_text = _("OK") }
        switch(widget, o.toggle, o.toggle.on_change)
    else
        widget = require("ui/widget/infomessage"):new{ text = both(o.title, text), timeout = o.timeout,
            dismissable = not o.wait }
    end
    keep(self, field, widget)
    return function() self:closeSheet(field) end
end

-- A question to confirm, see InkAwayView:ask.
function Dialogs.ask(self, o)
    local field = o.field or "_ask"
    self:closeSheet(field)
    local answered
    -- (the answer closes the box first, as code that asks expects: it may open another)
    local function answer(fn)
        return function()
            if answered then return end
            answered = true
            self:closeSheet(field)
            if fn then fn() end
        end
    end
    local ok, cancel = answer(o.on_ok), answer(o.on_cancel)
    local box = require("ui/widget/confirmbox"):new{ text = both(o.title, o.text), ok_text = o.ok_text,
        cancel_text = o.cancel_text or _("Cancel"), ok_callback = ok, cancel_callback = cancel,
        other_buttons = o.extra and { { { text = o.extra.text, callback = answer(o.extra.callback) } } } or nil,
        other_buttons_first = true }
    -- a tap outside or Back
    local dismiss = answer(o.on_dismiss or o.on_cancel)
    box.onClose = function() dismiss(); return true end
    keep(self, field, box)
end

-- A line of text to type, see InkAwayView:promptText.
function Dialogs.promptText(self, o)
    local field = o.field or "_prompt"
    self:closeSheet(field)
    local on = o.toggle and o.toggle.is_on and true or false
    local dialog
    local function finish(fn)
        local text = dialog:getInputText()
        self:closeSheet(field)
        if fn then fn(text) end
    end
    local function cancel() finish(o.on_cancel and function() o.on_cancel() end) end
    local function ok()
        finish(function(text)
            if o.default and (not text or text == "") then text = o.default end
            o.on_ok(text, on)
        end)
    end
    local row = { { text = _("Cancel"), id = "close", callback = cancel } }
    if o.extra then row[#row + 1] = { text = o.extra.text, callback = function() finish(o.extra.callback) end } end
    row[#row + 1] = { text = o.ok_text, is_enter_default = not o.lines, callback = ok }
    dialog = require("ui/widget/inputdialog"):new{ title = o.title, input = o.input or "", input_hint = o.hint,
        description = o.description, input_type = o.input_type, text_type = o.text_type, allow_newline = o.lines ~= nil,
        text_height = o.lines and require("device").screen:scaleBySize(28) * o.lines or nil, buttons = { row } }
    if o.toggle then switch(dialog, o.toggle, function(v) on = v end) end
    keep(self, field, dialog)
    dialog:onShowKeyboard()
end

-- What a line of a list says, without the check mark some lists write before the
-- chosen one: KOReader's windows put their own.
local function plain(label) return (label:gsub("^\u{2713} ", "")) end

-- Is one of `items` the chosen one? (Then the others say they are not: a filled
-- line alone is only the main thing to do.)
local function choosing(items)
    for _i, it in ipairs(items) do if it.dark == false then return true end end
    return false
end

-- A choice from a list, see InkAwayView:chooseFromList: buttons for a few, KOReader's
-- list with pages for many.
local FEW = 10
function Dialogs.chooseFromList(self, o)
    local field = o.field or "_list"
    self:closeSheet(field)
    local picked
    local function pick(it)
        return function()
            picked = true
            self:closeSheet(field)
            if o.on_back then o.on_back() end
            it.cb()
        end
    end
    local function back()
        if o.on_back then o.on_back() end
    end
    local all = {}
    for _i, it in ipairs(o.items) do all[#all + 1] = it end
    for _i, it in ipairs(o.footer or {}) do all[#all + 1] = it end
    if #all > FEW then
        local list, one = {}, choosing(all)
        for i, it in ipairs(all) do
            list[i] = { text = plain(it.label), callback = pick(it) }
            if one and it.dark then list.current = i end
        end
        local S = require("device").screen
        local menu
        menu = require("ui/widget/menu"):new{ title = o.title, item_table = list, is_popout = true, is_borderless = false,
            width = math.floor(S:getWidth() * 0.9), height = math.floor(S:getHeight() * 0.9),
            close_callback = function()
                if picked then return end
                self:closeSheet(field)
                back()
            end }
        local box = require("ui/widget/container/centercontainer"):new{ dimen = S:getSize(), modal = true, menu }
        menu.show_parent = box
        return keep(self, field, box)
    end
    self:showSheet(field, function()
        local g = require("ui/widget/verticalgroup"):new{ self:sheetTitle(o.title, 0, o.close_text or _("Close"), function()
            self:closeSheet(field)
            back()
        end) }
        if o.note or (#o.items == 0 and o.empty) then g[#g + 1] = self:sheetHint(#o.items == 0 and o.empty or o.note, 0) end
        for _i, it in ipairs(all) do
            g[#g + 1] = Part:new{ kind = "button", text = plain(it.label), on = it.dark, cb = pick(it) }
        end
        return g
    end)
end

-- A number, see InkAwayView:askNumber.
function Dialogs.askNumber(self, o)
    local field = o.field or "_number"
    self:closeSheet(field)
    local value = o.value
    local part = require("ink/ui/stock/controls").slider{ label = o.label or "", value = value, min = o.min, max = o.max,
        step = o.step, format = o.format, on_set = function(v) value = v end }
    local spin = Numbers.window(part, o.title, nil, o.note)
    keep(self, field, spin, function() o.on_done(value) end)
end

-- A job's progress, see InkAwayView:showProgress: KOReader's message with a bar, and
-- Stop.
function Dialogs.showProgress(self, o)
    local field = o.field or "_progress"
    local handle, over, shown_at = {}, false, nil
    local bar
    local show
    local function stopNow() handle.close(); o.on_stop() end
    local function requestStop()
        if over then return end
        if not o.stop_ask then return stopNow() end
        self:ask{ field = field .. "_ask", title = _("Stop now?"), text = o.stop_ask, ok_text = _("Stop"),
            cancel_text = _("Keep going"), on_ok = stopNow }
    end
    show = function()
        self:closeSheet(field)
        self:showSheet(field, function()
            local w = require("device").screen:scaleBySize(300)
            bar = require("ui/widget/progresswidget"):new{ width = w, height = require("device").screen:scaleBySize(12),
                percentage = bar and bar.percentage or 0 }
            local g = require("ui/widget/verticalgroup"):new{ self:sheetTitle(o.title, 0, _("Stop"), requestStop) }
            if o.note then g[#g + 1] = self:sheetHint(o.note, 0) end
            g[#g + 1] = bar
            return g
        end, { keep_open = true, on_close = function() show(); requestStop() end })
    end
    function handle.report(n)
        if over or type(n) ~= "number" then return end
        bar:setPercentage(math.max(0, math.min(1, n / math.max(1, o.max or 1))))
        local now = os.time()   -- (an e-ink refresh a second at most)
        if self[field] and shown_at ~= now then
            shown_at = now
            UIManager:setDirty(self[field], "ui")
        end
    end
    function handle.close()
        over = true
        self:closeSheet(field)
        self:closeSheet(field .. "_ask")
    end
    show()
    return handle
end

-- Pick a file or a folder in KOReader's file list, see InkAwayView:browseFiles.
function Dialogs.browseFiles(self, o)
    local start = (o.start and Storage.isDir(o.start)) and o.start or self:homeDir()
    if not o.folders then return self:browseKoreaderFiles(start, o.on_pick, o.accept) end
    UIManager:show(require("ui/widget/pathchooser"):new{ modal = self.modal, path = start, select_file = false,
        select_directory = true, onConfirm = function(dir)
            self:uncovered()
            o.on_pick(dir)
        end })
end

return Dialogs
