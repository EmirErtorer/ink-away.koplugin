--[[
Opens a sheet of Ink Away as a window of KOReader, for the KOReader theme: its top
menu when the sheet has tabs, else a ButtonDialog in the middle of the screen.
]]

local Screen = require("device").screen
local UIManager = require("ui/uimanager")

local Open = {}

-- Where a window goes that must not cover what it is about (opts.away): at the bottom
-- or the top, as the other themes put it. The others open in the middle.
local function edge(view, opts)
    if not opts.away then return nil end
    local bottom = view:sheetBottomY()
    local y = not opts.top and (opts.bottom_y or bottom)
    if y then return { y = y } end
    return { y = bottom and Screen:scaleBySize(6) or view:sheetTopY(), down = true }
end

-- Show the sheet `build(window)` lays out and keep it in view[field] while it is open
-- (see InkAwayView:showSheet for `opts`; opts.menu asks for the top menu).
function Open.sheet(view, field, build, opts)
    local class = opts.menu and require("ink/ui/stock/topmenu") or require("ink/ui/stock/window")
    local w = class:new{ build = build, keep_open = opts.keep_open, edge = edge(view, opts),
        on_uncover = function() view:uncovered() end,
        on_close = function()
            view[field] = nil
            if opts.on_close then opts.on_close() end
        end,
        on_closed = opts.on_closed }
    view[field] = w
    UIManager:show(w)
end

return Open
