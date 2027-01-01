--[[
A part of a sheet in the KOReader theme: what a control says and does, with
nothing drawn. The sheets of Ink Away lay their controls out as widgets; in this
theme the same code lays out parts, which cost next to nothing to make, and
ink/ui/stock/reading.lua turns them into the rows of one of KOReader's windows.

A part answers what a widget is asked while a sheet is put together (its size),
so the code that builds a sheet never has to know.
]]

local Device = require("device")

local Part = {}
Part.__index = Part

-- Is a sheet of this theme being built? (While one is, the widgets of
-- ink/ui/kit.lua are parts too.)
Part.building = false

-- A part of `kind`: "title", "text", "heading", "hint", "button", "choice", "check",
-- "value", "tabs", "pager", "swatch" or "picture". The other fields of `o` are
-- what that kind needs (see ink/ui/stock/rows.lua).
function Part:new(o)
    return setmetatable(o or {}, Part)
end

-- Is `w` a part?
function Part.is(w) return type(w) == "table" and getmetatable(w) == Part end

-- As much room as a line of buttons takes: only for code that adds up sizes.
function Part:getSize()
    local s = Device.screen
    return { w = self.w or self.width or 0, h = self.h or self.height or s:scaleBySize(40) }
end

-- What a widget is told that a part has no use for.
function Part:paintTo() end
function Part:free() end
function Part:clear() end
function Part:handleEvent() return false end
function Part:setText(text) self.text = text end
function Part:isTruncated() return false end

-- Run `build(...)` with the kit's widgets made as parts, and give what it returns.
function Part.collect(build, ...)
    local before = Part.building
    Part.building = true
    local ok, content = xpcall(build, debug.traceback, ...)
    Part.building = before
    if not ok then error(content, 0) end
    return content
end

return Part
