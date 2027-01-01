--[[
The Cards screen (ink/cards/ui/home.lua) in the KOReader theme: KOReader's own
list. What is due today comes first, with one line to review it all, then a line per
deck with what it has due and how many cards it holds. The title's menu makes a deck
and chooses which decks are listed; a long press on a deck opens its menu.
]]

local _ = require("ink/l10n")
local Home = require("ink/cards/ui/home")
local Log = require("ink/cards/log")
local PlainList = require("ink/ui/stock/plainlist")

local Stock = PlainList.screen(Home)

local DOT = " \u{00B7} "

-- "1 card" or "8 cards".
local function cardsText(n)
    return n == 1 and _("1 card") or string.format(_("%d cards"), n)
end

-- The line of deck `d`.
function Stock:deckLine(d)
    local n = d.sum.n or 0
    local due = d.counts.due > 0
    return { text = d.name, mandatory = n == 0 and _("Empty")
        or (due and (string.format(_("%d due"), d.counts.due) .. DOT) or "") .. cardsText(n),
        callback = function() self.host:openCardsDeck(d.path, self) end,
        hold = function() self.host:cardsDeckMenu(d.path, function() self:reload() end, self) end }
end

-- The cards answered on each of the last seven days, in a window.
function Stock:showDays()
    local lines = {}
    local days = Log.lastDays(7, os.time())
    for i = #days, 1, -1 do lines[#lines + 1] = days[i].key .. ": " .. cardsText(days[i].n) end
    self.host:tell(table.concat(lines, "\n"), { title = Home.streakText(os.time()) })
end

-- The lines with no deck yet: how to start.
function Stock:emptyLines()
    return {
        { text = _("No flashcards yet"), bold = true, callback = function()
            self.host:tell(Home.howText(), { title = _("No flashcards yet") })
        end },
        { text = _("New deck"), callback = function() self:newDeck() end },
        { text = _("Guide"), callback = function() self.host:cardsGuide() end },
    }
end

-- The name of what is listed: every deck, those with something due, or a folder's.
function Stock:filterName()
    return self.filter == "all" and _("All decks") or self.filter == "due" and _("Due") or self.filter
end

function Stock:fill()
    local items
    if #self.decks == 0 then
        items = self:emptyLines()
    else
        local due = self.total.due
        items = {
            { text = due > 0 and string.format("%s (%d)", _("Review all"), due) or _("Study ahead"), bold = true,
                callback = function() self:review() end },
            { text = self:madeOf(), mandatory = Home.streakText(os.time()), callback = function() self:showDays() end },
        }
        local list = self:shown()
        for _i, d in ipairs(list) do items[#items + 1] = self:deckLine(d) end
        if #list == 0 then
            items[#items + 1] = { text = self.filter == "due" and _("Nothing is due. Well done!") or _("No decks here."),
                dim = true }
        end
    end
    local at = self.page == 1 and 1 or nil
    self.page = 0   -- (stays where it is, unless another choice of decks was made)
    PlainList.fill(self.list, { title = _("Cards"), subtitle = #self.decks > 0 and self:filterName() or nil,
        items = items, at = at })
end

function Stock:openMenu()
    local rows = { { { text = _("New deck"), callback = function() self:newDeck() end } } }
    if #self.decks > 0 then
        for _i, c in ipairs(self:filters()) do
            rows[#rows + 1] = { { text = c.label, on = c.key == self.filter, callback = function() self:choose(c.key) end } }
        end
    end
    rows[#rows + 1] = { { text = _("Guide"), callback = function() self.host:cardsGuide() end } }
    PlainList.menu(_("Cards"), rows)
end

return Stock
