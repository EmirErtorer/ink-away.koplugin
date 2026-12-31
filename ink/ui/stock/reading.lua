--[[
Reads what a sheet's build function laid out (groups of parts, spans and now and
then a widget) and gives it back as plain data: the title, what it says before its
first control, and the rows of controls in order. KOReader's windows are made
from that (ink/ui/stock/window.lua, ink/ui/stock/topmenu.lua).
]]

local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local OverlapGroup = require("ui/widget/overlapgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local Part = require("ink/ui/stock/part")

local Reading = {}

-- What does nothing but take room.
local function isSpan(w)
    local class = getmetatable(w)
    return class == HorizontalSpan or class == VerticalSpan
end

-- The text of KOReader's own text widgets, nil for anything else.
local function textOf(w)
    if type(w.text) == "string" and w.callback == nil and (w.face ~= nil or w.fgcolor ~= nil) then return w.text end
end

local cells

-- Everything in `w`, in order: parts, { row = parts side by side } and widgets
-- to show as they are (as "picture" parts), added to `out`.
local function walk(w, out)
    if type(w) ~= "table" then return end
    if Part.is(w) then
        if w.kind ~= "nothing" then out[#out + 1] = w end
        return
    end
    if isSpan(w) then return end
    local text = textOf(w)
    if text then
        if text ~= "" then out[#out + 1] = Part:new{ kind = "text", text = text, bold = w.bold } end
        return
    end
    if w.image or w.file or w.icon or rawget(w, "paintTo") or getmetatable(w) == OverlapGroup then
        out[#out + 1] = Part:new{ kind = "picture", widget = w }
        return
    end
    if getmetatable(w) == HorizontalGroup then
        local row = {}
        for _i, c in ipairs(w) do cells(c, row) end
        if #row == 1 then out[#out + 1] = row[1] elseif #row > 1 then out[#out + 1] = { row = row } end
        return
    end
    if #w == 0 then
        if w.getSize and w.paintTo then out[#out + 1] = Part:new{ kind = "picture", widget = w } end
        return
    end
    for _i, c in ipairs(w) do walk(c, out) end
end

-- What `w` puts in a row: a button with its name written under it is one button.
function cells(w, row)
    local found = {}
    walk(w, found)
    local flat = {}
    for _i, f in ipairs(found) do
        if f.row then for _j, c in ipairs(f.row) do flat[#flat + 1] = c end else flat[#flat + 1] = f end
    end
    if #flat == 2 and not Part.is(w) then
        local a, b = flat[1], flat[2]
        if a.kind == "text" then a, b = b, a end
        if b.kind == "text" and a.kind ~= "text" and a.kind ~= "picture" and (a.text == nil or a.text == "") then
            a.text = b.text
            flat = { a }
        end
    end
    for _i, c in ipairs(flat) do row[#row + 1] = c end
end

-- A heading right over a row of choices names it: one line that says both.
local function nameChoices(list)
    local out = {}
    for i, p in ipairs(list) do
        local before = out[#out]
        if p.kind == "choice" and not p.label and before and before.kind == "text" and i > 1 then
            p.label = before.text
            out[#out] = p
        else
            out[#out + 1] = p
        end
    end
    return out
end

-- An explanation belongs to the control over it: it shows on a long press there.
local function giveHelp(target, text)
    if target.row then target = target.row[#target.row] end
    target.help = target.help and (target.help .. "\n\n" .. text) or text
end

-- Read `content`: { title (its part), intro (the lines said before the first
-- control), pictures (widgets shown on top), tabs, rows }. Each row is a list of
-- parts side by side.
function Reading.read(content)
    local list = {}
    walk(content, list)
    list = nameChoices(list)
    local model = { intro = {}, pictures = {}, rows = {} }
    local last
    for _i, p in ipairs(list) do
        if p.kind == "title" then
            model.title = p
        elseif p.kind == "tabs" then
            model.tabs = p
        elseif p.kind == "picture" then
            model.pictures[#model.pictures + 1] = p.widget
        elseif p.kind == "hint" then
            if last then giveHelp(last, p.text) else model.intro[#model.intro + 1] = p.text end
        elseif p.kind == "text" and not last then
            model.intro[#model.intro + 1] = p.text
        else
            model.rows[#model.rows + 1] = p.row or { p }
            if p.kind ~= "text" then last = p end
        end
    end
    return model
end

return Reading
