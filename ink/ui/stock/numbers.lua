--[[
A slider of the sheets as KOReader's number window (SpinWidget): plain numbers
with their unit where that is what the slider shows, and otherwise the values as
the slider names them ("off", "5 strokes"), one step apart.
]]

local UIManager = require("ui/uimanager")
local _ = require("ink/l10n")

local Numbers = {}

local MOST = 500   -- more named values than this are typed instead

-- The value of `part` as its slider says it.
function Numbers.shown(part, v)
    v = v or part.value
    if part.format then return part.format(v) end
    return string.format("%d%%", v)
end

-- The unit when the slider shows plain numbers ("40 px"), nil when it names them.
local function plainUnit(part)
    if part.edit_text or part.parse then return nil end
    local unit
    for _i, v in ipairs({ part.min, part.max, part.value }) do
        local n, u = Numbers.shown(part, v):match("^(%-?[%d%.]+)%s*(%D*)$")
        if not n or tonumber(n) ~= v or (unit and unit ~= u) then return nil end
        unit = u
    end
    return unit
end

-- Use value v: the slider's own callbacks, inside change() (see Window:change).
local function use(part, v, change)
    change(function()
        part.value = v
        if part.on_set then part.on_set(v) end
        if part.on_release then part.on_release(v) end
    end)
end

-- What was typed as a value of `part`, nil when it is none.
local function typed(part, text)
    local v
    if part.parse then v = part.parse(text) else v = tonumber(((text or ""):gsub(",", ".")):match("%-?[%d%.]+")) end
    if not v then return nil end
    if part.step == math.floor(part.step) then v = math.floor(v + 0.5) end
    return math.max(part.min, math.min(part.max, v))
end

-- Type a value on the keyboard.
local function typeIn(part, title, change)
    local InputDialog = require("ui/widget/inputdialog")
    local function plain(v) return part.edit_text and part.edit_text(v) or Numbers.shown(part, v):match("%-?[%d%.]+") or tostring(v) end
    local dialog
    dialog = InputDialog:new{ modal = true, title = title, input = plain(part.value), input_type = "number",
        description = string.format("%s\u{2013}%s%s", plain(part.min), plain(part.max), part.unit and (" " .. part.unit) or ""),
        buttons = { {
            { text = _("Cancel"), id = "close", callback = function() UIManager:close(dialog) end },
            { text = _("OK"), is_enter_default = true, callback = function()
                local v = typed(part, dialog:getInputText())
                UIManager:close(dialog)
                if v then use(part, v, change) end
            end },
        } } }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

-- KOReader's number window for `part`, titled `title` (its label when not given), with
-- what explains it under the title; change(fn) runs what sets the value, and shows
-- it. nil when there are too many named values for one: it is typed then.
function Numbers.window(part, title, change)
    title = title or part.label
    change = change or function(fn) fn() end
    local unit = plainUnit(part)
    local count = math.floor((part.max - part.min) / part.step + 0.5) + 1
    if not unit and count > MOST then return nil end
    local SpinWidget = require("ui/widget/spinwidget")
    local o = { modal = true, title_text = title, width_factor = 0.7, value_hold_step = math.max(1, math.floor(count / 10)) }
    if unit then
        local whole = part.step == math.floor(part.step)
        o.value, o.value_min, o.value_max, o.value_step = part.value, part.min, part.max, part.step
        o.value_hold_step = o.value_hold_step * part.step
        o.precision = whole and "%1d" or "%.1f"
        o.unit = unit ~= "" and unit or nil
        o.callback = function(spin) use(part, spin.value, change) end
    else
        local names, at = {}, 1
        for i = 1, count do
            local v = math.min(part.max, part.min + (i - 1) * part.step)
            names[i] = Numbers.shown(part, v)
            if v <= part.value then at = i end
        end
        o.value_table, o.value_index = names, at
        o.callback = function(spin)
            use(part, math.min(part.max, part.min + (spin.value_index - 1) * part.step), change)
        end
        if part.typable then
            o.extra_text = _("Type a value")
            o.extra_callback = function() UIManager:nextTick(function() typeIn(part, title, change) end) end
        end
    end
    o.info_text = part.help
    -- (modal only to be put over the sheet: what a tap on the number opens is not
    -- modal, and has to go over this)
    o.onShow = function(spin)
        spin.modal = nil
        if SpinWidget.onShow then return SpinWidget.onShow(spin) end
    end
    return SpinWidget:new(o)
end

-- Open the window for `part` (see Numbers.window).
function Numbers.open(part, title, change)
    local w = Numbers.window(part, title, change)
    if w then return UIManager:show(w) end
    typeIn(part, title or part.label, change or function(fn) fn() end)
end

return Numbers
