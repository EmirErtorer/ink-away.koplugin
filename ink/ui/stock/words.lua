--[[
Words for the buttons that are an icon alone in the other themes: KOReader's windows
are made of words. A name that is missing here shows the icon's file name, so it
is noticed.
]]

local _ = require("ink/l10n")

local WORDS = {
    cloud = _("Sync"), coffee = _("Support"), menu = _("Options"), folder = _("Folder"), exit = _("Close"),
}

local Words = {}

-- What to write for icon `name`.
function Words.of(name) return WORDS[name] or name end

return Words
