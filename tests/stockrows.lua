-- The rows of buttons of the KOReader theme's windows (ink/ui/stock/rows.lua,
-- reading.lua, sheets.lua): what is ticked, what stays together, the colours.
--   luajit tests/stockrows.lua
package.path = "./?.lua;./tests/mock/?.lua;" .. package.path
_G.G_reader_settings = { readSetting = function() end, isTrue = function() return false end, saveSetting = function() end }

local Part = require("ink/ui/stock/part")
local Reading = require("ink/ui/stock/reading")
local Rows = require("ink/ui/stock/rows")
local Sheets = require("ink/ui/stock/sheets")
local VerticalGroup = require("ui/widget/verticalgroup")
local HorizontalGroup = require("ui/widget/horizontalgroup")

local checks, failures = 0, 0
local function ok(cond, what)
    checks = checks + 1
    if not cond then failures = failures + 1; print("FAIL: " .. what) end
end
local function nothing() end
-- the rows of a sheet holding `list`, one under the other
local function rowsOf(list)
    return Rows.make(Reading.read(Part.collect(function() return VerticalGroup:new(list) end)), {})
end
local function ticked(b) return b.checked_func ~= nil and b.checked_func() == true end

-- what is ticked: the chosen one of several, never the main thing to do
local action = function(label, dark) return Sheets.actionButton({}, label, 100, nothing, dark) end
local rows = rowsOf{ action("Marks", true), action("Tape", false), action("Convert", "main"), action("Close", nil) }
ok(ticked(rows[1][1]) and not ticked(rows[2][1]), "the chosen one is ticked")
ok(rows[2][1].checked_func ~= nil and rows[3][1].checked_func == nil, "the main thing to do is no choice")
ok(rows[4][1].checked_func == nil, "a plain button is no choice")
ok(rowsOf{ action("Save", true) }[1][1].checked_func == nil, "one filled button alone is not a choice")
ok(rowsOf{ action("\u{1F50D}  cats") }[1][1].text == "cats", "a sign that stands for an icon goes")

-- a heading stays over its controls
rows = rowsOf{ Sheets.sheetLabel({}, "Write", false, true), action("Pencil") }
ok(#rows == 2 and rows[1][1].text == "Write" and rows[1][1].enabled == false, "a heading is a row of its own")

-- a grid's last row keeps the size of its cells, and another grid has its own
local function cell(kind) return Part:new{ kind = "button", grid = kind, text = "x", cb = nothing } end
local function swatch(rgb, on) return Part:new{ kind = "swatch", rgb = rgb, on = on, cb = nothing } end
rows = rowsOf{ HorizontalGroup:new{ swatch({ 0, 0, 0 }, true), swatch({ 255, 255, 0 }, true), swatch({ 255, 0, 0 }), swatch({ 0, 0, 255 }) },
    HorizontalGroup:new{ cell(true), cell(true), cell(true) }, HorizontalGroup:new{ cell(true), cell(true) } }
ok(#rows[2] == 3, "a row of another grid is not filled up")
ok(#rows[3] == 3 and rows[3][3].enabled == false and rows[3][3].text == "", "a short row of a grid is")

-- the tick on a colour reads on it
local Blitbuffer = require("ffi/blitbuffer")
ok(rows[1][1].text == "\u{2713}" and rows[1][1].ink == Blitbuffer.COLOR_WHITE, "white on black")
ok(rows[1][2].text == "\u{2713}" and rows[1][2].ink == nil, "black on yellow")
ok(rows[1][3].text == "", "a colour not in use has none")
ok(Rows.swatch{ rgb = { 255, 255, 255 }, text = "White", on = true }.text == "White  \u{2713}", "a colour with a name says it")

print(("stockrows: %d checks, %d failures"):format(checks, failures))
os.exit(failures == 0 and 0 or 1)
