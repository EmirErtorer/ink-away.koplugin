--[[
The parts of a sheet as rows of buttons for KOReader's ButtonDialog, in KOReader's
own ways of saying things: a check mark after what is on, "Name: value" for a
choice or a number that opens a window of its own, and an explanation on a long
press.
]]

local Blitbuffer = require("ffi/blitbuffer")
local Geom = require("ui/geometry")
local Screen = require("device").screen
local UIManager = require("ui/uimanager")
local Numbers = require("ink/ui/stock/numbers")
local Words = require("ink/ui/stock/words")

local Rows = {}

-- Show an explanation, as KOReader does on a long press.
function Rows.explain(text)
    UIManager:show(require("ui/widget/infomessage"):new{ text = text })
end

-- `rgb` as it has to be painted to look so: KOReader's night mode turns the screen
-- over, so the opposite is painted there.
local function painted(rgb)
    if not require("ink/ui/theme").nightMode() then return rgb end
    return { 255 - rgb[1], 255 - rgb[2], 255 - rgb[3] }
end

-- The button of a colour: filled with it, with its name when it has one, and ticked
-- when it is the one in use, in black or white, whichever reads on it.
function Rows.swatch(part)
    local rgb = painted(part.rgb)
    local text = part.text or ""
    if part.on then text = text .. (text ~= "" and "  " or "") .. "\u{2713}" end
    return { text = text, background = require("ink/paint").uiFill(rgb), grid = "colours",
        ink = not require("ink/accent").darkText(rgb) and Blitbuffer.COLOR_WHITE or nil,
        callback = part.cb or function() end, hold_callback = part.hold }
end

-- A small square of colour `rgb` before the words of KOReader's button `button`.
local function tint(button, rgb)
    local label = button.label_widget
    if label.update then return end   -- (its words needed two lines: no room)
    local Size = require("ui/size")
    local d, gap = Screen:scaleBySize(16), Screen:scaleBySize(8)
    if button.width and label.setMaxWidth then
        label:setMaxWidth(button.label_container.dimen.w - d - gap - 2 * Size.border.thin)
    end
    button.label_container[1] = require("ui/widget/horizontalgroup"):new{ align = "center",
        require("ui/widget/container/framecontainer"):new{ bordersize = Size.border.thin, padding = 0, margin = 0,
            background = require("ink/paint").uiFill(painted(rgb)),
            require("ui/widget/widget"):new{ dimen = Geom:new{ w = d, h = d } } },
        require("ui/widget/horizontalspan"):new{ width = gap }, label }
end

-- Give the buttons KOReader made for `rows` what its table of buttons cannot: the
-- colour of their words, a square of colour before them, or a picture instead.
function Rows.dress(rows, buttontable)
    for _i, row in ipairs(rows) do
        for _j, b in ipairs(row) do
            local button = (b.ink or b.tint or b.picture) and buttontable.button_by_id[b.id]
            if button and b.picture then
                b.picture.fgcolor = b.picture.fgcolor or Blitbuffer.COLOR_BLACK   -- (the tap's flash turns it over)
                button.label_widget, button.label_container[1] = b.picture, b.picture
            elseif button and b.tint then
                tint(button, b.tint)
            elseif button then
                button.label_widget.fgcolor = b.ink
                if button.label_widget.update then button.label_widget:update() end   -- (a name on two lines)
            end
        end
    end
end

-- The cells of a grid keep their size in a row that is not full: it is filled up to
-- `cells`, as many as the row above has.
local function fillUp(row, cells)
    if #row < cells then row[#row].no_vertical_sep = true end
    while #row < cells do
        row[#row + 1] = { text = "", enabled = false, no_vertical_sep = true, callback = function() end }
    end
end

-- The name of the current choice of `part`.
function Rows.chosen(part)
    for _i, o in ipairs(part.options) do if o[1] == part.current then return o[2] end end
end

-- The choices of `part` in a window of their own, the current one ticked;
-- change(fn) runs what a pick does, and shows it.
function Rows.openChoices(part, change)
    local ButtonDialog = require("ui/widget/buttondialog")
    local dialog
    local rows = {}
    for i, o in ipairs(part.options) do
        rows[i] = { { text = o[2], id = i, checked_func = function() return o[1] == part.current end,
            callback = function()
                -- (KOReader's button would paint its check mark again, over what is there then)
                dialog.buttontable.button_by_id[i].checked_func = nil
                UIManager:close(dialog)
                change(function() part.current = o[1]; part.onpick(o[1]) end)
            end } }
    end
    dialog = ButtonDialog:new{ modal = true, title = part.label, title_align = "center", buttons = rows, width_factor = 0.7,
        -- (without KOReader's flash: it would take the sheet under it along)
        onCloseWidget = function(w) UIManager:setDirty(nil, "ui", w.movable.dimen) end }
    UIManager:show(dialog)
end

-- What a button of the sheet says. (A check mark drawn before the words would read as
-- one that is on.)
local function words(part)
    local text = (part.text or ""):gsub("^\u{2713} ", "")
    if part.list and part.notes and #part.notes > 0 then text = text .. "  (" .. table.concat(part.notes, ", ") .. ")" end
    if part.opens then text = text .. " \u{25B8}" end
    return text
end

local make = {}

function make.button(part, _sheet, choosing)
    local b = { text = words(part), callback = part.cb or function() end, hold_callback = part.hold, grid = part.grid,
        tint = part.tint, height = part.height }
    if b.text == "" and part.picture then
        b.picture, b.height = part.picture, part.picture:getSize().h
        return b
    end
    if b.text == "" and part.icon then b.text = Words.of(part.icon) end
    if (part.tile or choosing) and part.on ~= nil then b.checked_func = function() return part.on end end
    if part.enabled == false then b.enabled = false end
    return b
end

function make.check(part)
    return { text = part.text, checked_func = function() return part.on end, callback = function()
        part.on = not part.on
        part.is_on = part.on
        if part.cb then part.cb(part.on) end
    end }
end

function make.value(part, sheet)
    return { text = part.label .. ": " .. Numbers.shown(part), callback = function()
        Numbers.open(part, nil, function(fn) sheet:change(fn) end)
    end }
end

function make.swatch(part) return Rows.swatch(part) end

function make.text(part)
    return { text = part.text, enabled = false, font_bold = part.bold and true or false, callback = function() end }
end
make.hint, make.heading = make.text, make.text

-- A choice with a name is one line that opens its choices; without one, its
-- choices are buttons side by side, a few to a row.
local function choiceRows(part, sheet)
    if part.label then
        return { { { text = part.label .. ": " .. (Rows.chosen(part) or ""), callback = function()
            Rows.openChoices(part, function(fn) sheet:change(fn) end)
        end } } }
    end
    local rows, per = {}, #part.options > 4 and 3 or #part.options
    for i, o in ipairs(part.options) do
        if (i - 1) % per == 0 then rows[#rows + 1] = {} end
        local row = rows[#rows]
        row[#row + 1] = { text = o[2], checked_func = function() return o[1] == part.current end,
            callback = function()
                sheet:change(function() part.current = o[1]; part.onpick(o[1]) end)
            end }
    end
    return rows
end

local function pagerRow(part)
    local function turn(d) return function() part.on_turn(d) end end
    return { { text = "\u{25C0}", enabled = part.page > 0, callback = turn(-1) },
        { text = string.format("%d / %d", part.page + 1, part.pages), enabled = false, callback = function() end },
        { text = "\u{25B6}", enabled = part.page < part.pages - 1, callback = turn(1) } }
end

-- Is one of the plain buttons of the sheet marked as not the chosen one? Then its
-- filled buttons are the chosen of several, and not the main thing to do. (A tile is
-- always one of several.)
local function choosing(model)
    for _i, row in ipairs(model.rows) do
        for _j, p in ipairs(row) do if p.kind == "button" and p.on == false and not p.tile then return true end end
    end
    return false
end

-- The rows for `model` (from ink/ui/stock/reading.lua). `sheet` runs
-- what changes a number or a choice (sheet:change(fn)). What closes the sheet is the
-- last row, with the small buttons of its title.
function Rows.make(model, sheet)
    local rows = {}
    local pick = choosing(model)
    local grid, cells   -- the last grid, and how many cells its last row has
    for _i, parts in ipairs(model.rows) do
        if #parts == 1 and parts[1].kind == "choice" then
            local help = parts[1].help
            for _j, r in ipairs(choiceRows(parts[1], sheet)) do
                if help then for _k, b in ipairs(r) do b.hold_callback = function() Rows.explain(help) end end end
                rows[#rows + 1] = r
            end
        elseif #parts == 1 and parts[1].kind == "pager" then
            rows[#rows + 1] = pagerRow(parts[1])
        else
            local row = {}
            for _j, p in ipairs(parts) do
                local fn = make[p.kind]
                if fn then
                    local b = fn(p, sheet, pick)
                    local help = p.help or not p.list and p.notes and table.concat(p.notes, "\n")
                    if help and help ~= "" and not b.hold_callback then
                        b.hold_callback = function() Rows.explain(help) end
                    end
                    row[#row + 1] = b
                end
            end
            if #row > 0 then
                if row[1].grid then
                    if row[1].grid == grid then fillUp(row, cells) end
                    grid, cells = row[1].grid, #row
                end
                rows[#rows + 1] = row
            end
        end
    end
    local t = model.title
    if t then
        local foot = {}
        for _i, e in ipairs(t.extra or {}) do
            foot[#foot + 1] = { text = e.label or Words.of(e.icon), callback = e.cb }
        end
        foot[#foot + 1] = { text = t.close_text, callback = t.close }
        rows[#rows + 1] = foot
    end
    return rows
end

return Rows
