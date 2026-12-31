--[[
Opens a sheet of Ink Away as a window of KOReader, for the KOReader theme: its top
menu when the sheet has tabs, else a ButtonDialog in the middle of the screen.
]]

local UIManager = require("ui/uimanager")

local Open = {}

-- Show the sheet `build(window)` lays out and keep it in view[field] while it is open
-- (see InkAwayView:showSheet for `opts`; opts.menu asks for the top menu).
function Open.sheet(view, field, build, opts)
    local class = opts.menu and require("ink/ui/stock/topmenu") or require("ink/ui/stock/window")
    local w = class:new{ build = build, keep_open = opts.keep_open,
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
