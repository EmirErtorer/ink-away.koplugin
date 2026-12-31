--[[
The guide (see ink/view/guide.lua) in the KOReader theme: a topic is a button with its
name, and so is a card of a topic, which says what it is about in a window of its own
with Show me on it.
]]

local _ = require("ink/l10n")

local Guide = {}

-- A topic in the index, its line on a long press.
function Guide.guideTile(self, t, w, _h, cb) return self:actionTile(t.icon, _(t.title), _(t.line), w, cb) end

-- A card of a topic.
function Guide.guideCard(self, card, w)
    local act = card.show and self:guideAction(card.show)
    local text = card.how and card.how .. "\n\n" .. card.text or card.text
    return self:actionButton(card.title, w, function()
        if not act then return self:tell(text, { title = card.title, field = "_guide_card" }) end
        self:ask{ field = "_guide_card", title = card.title, text = text, cancel_text = _("Close"),
            ok_text = _("Show me"), on_ok = function()
                self:closeSheet("_guide")
                act()
            end }
    end)
end

return Guide
