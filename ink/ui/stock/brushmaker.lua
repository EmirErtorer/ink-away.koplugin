--[[
The brush maker (see ink/ui/brushmaker.lua) in the KOReader theme: one of KOReader's
windows with the sample stroke on top and a line for each value, which opens
KOReader's number window.
]]

local Blitbuffer = require("ffi/blitbuffer")
local Screen = require("device").screen
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local _ = require("ink/l10n")
local Brushes = require("ink/brushes")
local BrushMaker = require("ink/ui/brushmaker")
local Controls = require("ink/ui/stock/controls")
local Part = require("ink/ui/stock/part")
local Strip = require("ink/ui/strip")
local Window = require("ink/ui/stock/window")

local Maker = {}

-- Draw the sample stroke of `params` on `strip`.
local function drawSample(strip, params)
    local bb = Blitbuffer.new(strip.w, strip.h, Screen.bb:getType())
    BrushMaker.renderPreview({ preview_bb = bb, params = params, pad = Screen:scaleBySize(16) })
    strip:setImage(bb)
end

-- The line for field `f`: in its own steps, or as a part of its range in percent.
local function valueLine(f, params, changed)
    local span = f.max - f.min
    local o = { label = _(f.label), min = f.step and f.min or 0, max = f.step and f.max or 100, step = f.step }
    o.value = f.step and params[f.id] or math.floor((params[f.id] - f.min) / span * 100 + 0.5)
    o.format = tostring
    o.on_set = function(v)
        params[f.id] = f.step and v or f.min + v / 100 * span
        changed()
    end
    return Controls.slider(o)
end

-- The window, for the options of BrushMaker:new.
function Maker.new(_class, o)
    local params = o.params or Brushes.defaults()
    local strip = Strip:new{ w = math.floor(math.min(Screen:getWidth(), Screen:getHeight()) * 0.55), h = Screen:scaleBySize(80) }
    local function changed() drawSample(strip, params) end
    changed()
    local window
    window = Window:new{ width_factor = 0.7, params = params, on_save = o.on_save, prompt = o.prompt, init_name = o.init_name,
        build = function()
            local g = VerticalGroup:new{ Part:new{ kind = "title", text = _("Create brush"),
                extra = { { label = _("Save brush"), cb = function() BrushMaker.promptName(window) end } },
                close_text = _("Cancel"), close = function() UIManager:close(window) end }, strip }
            for _i, f in ipairs(Brushes.FIELDS) do g[#g + 1] = valueLine(f, params, changed) end
            return g
        end }
    return window
end

return Maker
