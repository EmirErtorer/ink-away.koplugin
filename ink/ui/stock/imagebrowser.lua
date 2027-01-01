--[[
The online image browser in the KOReader theme (see ink/view/imagebrowser.lua): what
was found or went wrong under the title, the controls as lines, the results as
buttons that show their pictures, and the pages.
]]

local HorizontalGroup = require("ui/widget/horizontalgroup")
local ImageWidget = require("ui/widget/imagewidget")
local Screen = require("device").screen
local VerticalGroup = require("ui/widget/verticalgroup")
local _ = require("ink/l10n")
local Part = require("ink/ui/stock/part")

local Browser = {}

local COLUMNS = 3

-- The button of result `index`: its picture, or its name when that could not be loaded.
local function cell(self, st, index, w, h)
    local function add() self:imageBrowserTap(index) end
    local bb = st.thumbs[index]
    return Part:new{ kind = "button", grid = true, cb = add, hold = add, text = not bb and st.results[index].title or nil, height = h,
        picture = bb and ImageWidget:new{ image = bb, width = w, height = h, scale_factor = 0, image_disposable = false } }
end

-- What the sheet shows, for what was found so far.
function Browser.imageBrowserBuild(self, menu)
    local st = self._image_browser or {}
    local content_w, gap = self:sheetWidth()
    local c = self:imageBrowserControls(menu, content_w)
    if st.query and st.query ~= "" then c.search.text = _("Search") .. ": " .. st.query end
    local g = VerticalGroup:new{ c.title }
    local said = #st.results == 0 and st.status or c.caption
    if said then g[#g + 1] = self:sheetHint(said) end
    for _i, w in ipairs({ c.search, c.source, self:sheetHint(c.source_note), c.png, self:sheetHint(c.png_note), c.full }) do
        g[#g + 1] = w
    end
    local w = math.floor(content_w / COLUMNS) - Screen:scaleBySize(16)
    local h = math.min(w, Screen:scaleBySize(110))
    for i = 1, #st.results, COLUMNS do
        local row = HorizontalGroup:new{}
        for k = i, math.min(i + COLUMNS - 1, #st.results) do row[#row + 1] = cell(self, st, k, w, h) end
        g[#g + 1] = row
    end
    local half = math.floor((content_w - gap) / 2)
    local prev = self:actionButton("\u{2039} " .. _("Prev"), half, function() self:imageBrowserGo(-1) end)
    local next = self:actionButton(_("Next") .. " \u{203A}", half, function() self:imageBrowserGo(1) end)
    prev.enabled, next.enabled = (st.page or 1) > 1, st.has_next and true or false
    g[#g + 1] = HorizontalGroup:new{ prev, next }
    return g
end

return Browser
