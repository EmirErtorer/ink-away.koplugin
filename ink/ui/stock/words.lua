--[[
Words for the buttons that are an icon alone in the other themes: KOReader's windows
are made of words. A name that is missing here shows the icon's file name, so it
is noticed.
]]

local _ = require("ink/l10n")

local WORDS = {
    cloud = _("Sync"), coffee = _("Support"), menu = _("Options"), folder = _("Folder"), exit = _("Close"),
    sh_line = _("Line"), sh_arrow = _("Arrow"), sh_darrow = _("Double arrow"),
    sh_curve = _("Curve"), sh_carrow = _("Curved arrow"), sh_cdarrow = _("Curved double arrow"),
    sh_rect = _("Rectangle"), sh_ellipse = _("Ellipse"), sh_triangle = _("Triangle"),
}

local Words = {}

-- What to write for icon `name`.
function Words.of(name) return WORDS[name] or name end

return Words
