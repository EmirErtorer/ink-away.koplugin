--[[
Which flower the Solar theme gives a screen or a choice. The same one always
grows in the same place: a few are picked, the others follow from the name.
]]

local _ = require("ink/l10n")
local Heads = require("ink/ui/solar/heads")

local Flowers = {}

local NAMES = { "daisy", "narcissus", "tulip", "pansy", "rose", "crocus", "dandelion", "blossom" }

local TITLES = { [_("Settings")] = "daisy", [_("Library")] = "narcissus", [_("Theme")] = "rose", [_("Cards")] = "pansy",
    [_("Annotations")] = "dandelion", [_("Pages")] = "crocus" }

-- The flower heads for the icons of the usual main choices.
local ICONS = { notebook = 2, sketchbook = 1, pdfpen = 7, library = 3, cards = 4, board = 9, image = 6, export = 8, open = 5, folder = 2,
    file = 3, cloud = 8, globe = 8, pen = 5, trash = 7 }

-- A number from a name, the same each time.
local function sum(s)
    local n = 0
    for i = 1, #(s or "") do n = (n * 31 + s:byte(i)) % 65521 end
    return n
end

-- The plant beside a title.
function Flowers.forTitle(title) return TITLES[title] or NAMES[sum(title) % #NAMES + 1] end

-- The head that holds an icon.
function Flowers.forIcon(icon) return ICONS[icon] or sum(icon) % Heads.COUNT + 1 end

return Flowers
