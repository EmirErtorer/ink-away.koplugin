--[[
A cell of the sticker sheet's grid in the KOReader theme (see ink/view/stickers.lua): a
button showing the sticker, small and on white, or the name of a folder.
]]

local Blitbuffer = require("ffi/blitbuffer")
local ImageWidget = require("ui/widget/imagewidget")
local Screen = require("device").screen
local _ = require("ink/l10n")
local Part = require("ink/ui/stock/part")

local Stickers = {}

-- One cell, for an item of the sheet's page (see InkAwayView:stickerItems).
function Stickers.stickerTile(self, item, body, w, h)
    local cb, hold = self:stickerTaps(item, body)
    local part = Part:new{ kind = "button", grid = true, cb = cb, hold = hold }
    if item.kind == "add" then
        part.text = "+ " .. _("Add")
    elseif item.kind ~= "built" and item.kind ~= "user" then
        part.text = self:stickerItemName(item)
        part.tint = item.look and require("ink/folderlook").rgb(item.look.color)
    else
        local size = math.min(Screen:scaleBySize(84), math.min(w, h) - Screen:scaleBySize(8))
        local bb = self:stickerThumb(item, body, size, Blitbuffer.COLOR_WHITE)
        part.picture = bb and ImageWidget:new{ image = bb, width = size, height = size, image_disposable = false,
            original_in_nightmode = false }   -- (drawn for night mode already)
        part.text = not bb and item.name or nil
    end
    return part
end

return Stickers
