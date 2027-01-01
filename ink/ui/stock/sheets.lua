--[[
The building blocks of a sheet (see ink/view/sheetkit.lua) in the KOReader theme:
each gives the part it stands for (ink/ui/stock/part.lua) instead of drawing it.
sheetkit.lua hands over to it while the theme is on (Skin.stockVariants).
]]

local HorizontalGroup = require("ui/widget/horizontalgroup")
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local _ = require("ink/l10n")
local Part = require("ink/ui/stock/part")

local Sheets = {}

-- What `widget` says, put in a button's place: its first line of text, the rest as
-- notes, or the picture it is.
function Sheets.setButtonLabel(_self, button, widget)
    if not Part.is(button) then
        if button.label_container then button.label_widget = widget; button.label_container[1] = widget end
        return
    end
    local model = require("ink/ui/stock/reading").read(widget)
    local said = model.intro
    if said[1] then button.text = said[1] end
    if said[2] then button.notes = { unpack(said, 2) } end
    button.picture = model.pictures[1]
end

-- A button that does something. `on` is true or false for one of several choices.
local function button(o)
    o.kind = "button"
    return Part:new(o)
end

function Sheets.accentButton(self, w, h, _radius, content, cb, hold_cb)
    local b = button{ w = w, h = h, cb = cb, hold = hold_cb, on = true }
    self:setButtonLabel(b, content)
    return b
end

-- (an icon beside a label: the windows of KOReader have words only)
function Sheets.tileIcon() return Part:new{ kind = "nothing", w = 0, h = 0 } end

function Sheets.makeTile(_self, name, w, h, _size, sel, cb, label, sublabel, hold_cb)
    return button{ w = w, h = h, text = label, icon = name, notes = sublabel and { sublabel } or nil,
        tile = true, on = sel and true or false, cb = cb, hold = hold_cb }
end

-- `style` is "chosen" and "quiet" where one of several tiles is the one in use.
function Sheets.actionTile(_self, icon, title, note, w, cb, hold_cb, _glyph, style)
    local on
    if style == "chosen" then on = true elseif style == "quiet" then on = false end
    return button{ w = w, text = title, icon = icon, help = note, cb = cb, hold = hold_cb, on = on }
end

function Sheets.paperTile(_self, _style, label, w, h, sel, cb)
    return button{ w = w, h = h, text = label, tile = true, on = sel and true or false, cb = cb }
end

function Sheets.sheetTitle(_self, title, content_w, pill_label, pill_cb, _title_size, extra)
    if extra and not extra[1] then extra = { extra } end
    return Part:new{ kind = "title", w = content_w, text = title, close_text = pill_label or _("Done"),
        close = pill_cb, extra = extra }
end

-- `heading`: it names the controls right under it, so it stays over them.
function Sheets.sheetLabel(_self, text, bold, heading)
    return Part:new{ kind = heading and "heading" or "text", text = text, bold = bold }
end

function Sheets.sheetHint(_self, text, width)
    return Part:new{ kind = "hint", text = text, w = width }
end

function Sheets.labelledRow(_self, label, options, current, width, onpick)
    return Part:new{ kind = "choice", label = label, options = options, current = current, w = width, onpick = onpick }
end

function Sheets.segmentedRow(_self, options, current, width, onpick)
    return Part:new{ kind = "choice", options = options, current = current, w = width, onpick = onpick }
end

-- (`open`: the sheet is about nothing else, so its choices show at once)
function Sheets.outlinePicker(_self, current, width, onpick, open)
    return Part:new{ kind = "choice", label = not open and _("Outline") or nil, w = width, current = current, onpick = onpick,
        options = { { "solid", _("Solid") }, { "dash", _("Dashes") }, { "dot", _("Dots") }, { "dashdot", _("Dashes and dots") } } }
end

-- `dark` is true for the chosen one of several and "main" for the main thing to do,
-- which is never ticked. (A plain true is a choice only in a sheet where it is false
-- for others, see ink/ui/stock/rows.lua.) The signs some labels have for an icon go.
function Sheets.actionButton(_self, label, w, cb, dark, _size, icon)
    label = label:gsub("^\u{1F50D}%s+", ""):gsub("%s+\u{21C4}$", "")
    if dark == "main" then dark = nil end
    return button{ w = w, text = label, icon = icon, cb = cb, on = dark }
end

-- A line of a list; with the icon of a check box it is a line to tick.
local TICKED = { check = true, uncheck = false }
function Sheets.listRow(_self, icon, title, notes, w, cb, hold_cb)
    if TICKED[icon] ~= nil then
        if notes and #notes > 0 then title = title .. "  (" .. table.concat(notes, ", ") .. ")" end
        return Part:new{ kind = "check", w = w, text = title, on = TICKED[icon], cb = cb }
    end
    return button{ w = w, text = title, icon = icon, notes = notes, cb = cb, hold = hold_cb, list = true }
end

function Sheets.navRow(_self, icon, label, w, cb, act)
    return button{ w = w, text = label, icon = icon, cb = cb, opens = not act }
end

function Sheets.pagerRow(_self, page, pages, w, _gap, on_turn)
    require("ink/ui/iconmenu").pager(on_turn)   -- (the page turn buttons turn it too)
    return Part:new{ kind = "pager", w = w, page = page, pages = pages, on_turn = on_turn }
end

function Sheets.tabBar(_self, tabs, current, width, onpick)
    return Part:new{ kind = "tabs", tabs = tabs, current = current, w = width, onpick = onpick }
end

function Sheets.colourTileButton(_self, rgb, w, h, _radius, cb, hold_cb)
    return Part:new{ kind = "swatch", rgb = rgb, w = w, h = h, cb = cb, hold = hold_cb }
end

function Sheets.swatchTile(_self, rgb, selected, w, cb, hold_cb, h)
    return Part:new{ kind = "swatch", rgb = rgb, w = w, h = h or w, on = selected and true or false, cb = cb, hold = hold_cb }
end

-- One row of swatches, for a window made of rows of buttons.
function Sheets.swatchRowFor(_self, entries, current, onpick)
    local row = {}
    for _i, e in ipairs(entries) do
        row[#row + 1] = require("ink/ui/stock/rows").swatch(Part:new{ kind = "swatch", rgb = e.rgb,
            on = require("ink/palette").sameColor(current, e.rgb), cb = function() onpick(e.rgb) end })
    end
    return row
end

function Sheets.wheelTile(_self, w, h, cb)
    return button{ w = w, h = h, text = _("More…"), cb = cb, grid = "colours" }
end

function Sheets.emptySlot() return Part:new{ kind = "nothing" } end

function Sheets.brushWaveTile(_self, key, w, h, sel, cb, hold_cb)
    local st = require("ink/raster").STYLES[key]
    return button{ w = w, h = h, text = st and st.label or key, tile = true, on = sel and true or false, cb = cb, hold = hold_cb }
end

-- As many rows as KOReader's own lists show on a page.
function Sheets.listRowsFit() return 10 end

-- Actions under a title, each closing the window first.
function Sheets.openActionSheet(self, field, title, note, rows)
    self:showSheet(field, function()
        local g = VerticalGroup:new{ self:sheetTitle(title, 0, _("Close"), function() self:closeSheet(field) end) }
        if note then g[#g + 1] = self:sheetLabel(note) end
        for _i, row in ipairs(rows) do
            local hg = HorizontalGroup:new{}
            for _j, a in ipairs(row) do
                hg[#hg + 1] = button{ text = a[1], icon = a.icon, cb = function() self:closeSheet(field); a[2]() end }
            end
            g[#g + 1] = hg
        end
        return g
    end)
end

-- A short message at the top of the screen, gone by itself.
function Sheets.showNotice(_self, text, timeout)
    UIManager:show(require("ui/widget/notification"):new{ text = text, timeout = timeout })
end

return Sheets
