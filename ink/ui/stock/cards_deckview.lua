--[[
One deck (ink/cards/ui/deckview.lua) in the KOReader theme: KOReader's own list, with
its review, its numbers and then a line per card. A tap on a card shows it whole on a
screen of its own, between KOReader's title bar and buttons, with what can be done
with it. The title's menu is the deck's.
]]

local UIManager = require("ui/uimanager")
local _ = require("ink/l10n")
local Base = require("ink/cards/ui/base")
local Deck = require("ink/cards/deck")
local DeckView = require("ink/cards/ui/deckview")
local Fill = require("ink/cards/fill")
local Look = require("ink/cards/look")
local Page = require("ink/ui/stock/page")
local PlainList = require("ink/ui/stock/plainlist")
local Storage = require("ink/storage")

local S = Look.S
local floor, max = math.floor, math.max
local DOT = " \u{00B7} "

------------------------------------------------------------------------------
-- A card, whole
------------------------------------------------------------------------------

local CardPage = Base:extend{
    name = "inkaway_cards_card",
    flash_open = false,
    deck = nil,        -- the deck's screen, whose `preview` is the card shown
}

function CardPage:draw(bb, x, y, keeps)
    local deck = self.deck
    local c = deck.preview
    if not c then return end
    local page = c.page
    local card = type(page.card) == "table" and page.card or {}
    local rows = {}
    local source = self.host:cardsSourceLabel(card.src)
    if source then
        rows[1] = { { text = "\u{2197} " .. source, callback = function() self.host:cardsGoSource(card.src, deck.path) end } }
    end
    for i, a in ipairs(deck:cardActions(c)) do
        if (i - 1) % 3 == 0 then rows[#rows + 1] = {} end
        table.insert(rows[#rows], { text = a[1], callback = a[2] })
    end
    local at, n = deck:indexOf(c), #deck.cards
    rows[#rows + 1] = { { text = "\u{25C0}", enabled = at > 1, callback = function() deck:onSwipe("east") end },
        { text = "\u{25B6}", enabled = at < n, callback = function() deck:onSwipe("west") end } }
    local said = { c.draft and _("Draft") or DeckView.when(c, os.time()) }
    if card.rev then said[2] = _("Asked both ways") end
    local top, h = Page.frame(self, bb, x, y, { title = string.format(_("Card %d of %d"), at, n),
        subtitle = table.concat(said, DOT), close = function() self:goBack() end, buttons = rows })
    local m = S(10)
    local w = self.sw - 2 * m
    local front, back, scale = self.host:cardsFaces(deck.doc, page, Page.sideRoom(w, h - 2 * m))
    if not front then
        Page.say(self, bb, x, top + floor(h / 3), _("Could not draw this card."), 20)
        return
    end
    local out = Page.card(bb, x + m, top + m, w, h - 2 * m, front, back, keeps)
    if card.kind == "cover" and type(card.masks) == "table" then
        for _i, p in ipairs(card.masks) do
            Page.part(bb, out.front.ox + floor(p.x * scale), out.front.oy + floor(p.y * scale),
                max(4, floor(p.w * scale)), max(4, floor(p.h * scale)))
        end
    end
end

-- Back to the deck.
function CardPage:goBack()
    self.deck.preview = nil
    self.deck:refresh()
end

function CardPage:onSwipe(dir)
    if dir == "south" then return self:goBack() end
    self.deck:onSwipe(dir)
end
function CardPage:onKeyFwd() self.deck:onSwipe("west") end
function CardPage:onKeyPrev() self.deck:onSwipe("east") end

------------------------------------------------------------------------------
-- The deck
------------------------------------------------------------------------------

local Stock = PlainList.screen(DeckView)

-- The line of card `c`: what is typed on it, or its number, and when it comes back.
function Stock:cardLine(c, now)
    local half = floor(self.doc.nb.h / 2)
    local words = Fill.faceText(c.page, { y = 0, h = half })
    local text = string.format(_("Card %d"), self:indexOf(c))
    if words then text = text .. DOT .. PlainList.cut(words) end
    return { text = text, mandatory = DeckView.when(c, now), dim = c.sus and true or nil, callback = function()
        self.preview = c
        self:refresh()
    end }
end

-- The reviews of the coming week, a day a line, in a window.
function Stock:showWeek()
    local lines = {}
    for i, n in ipairs(Deck.forecast(self.sum, os.time(), 7)) do
        lines[i] = (i == 1 and _("Today") or "+" .. (i - 1)) .. ": " .. n
    end
    self.host:tell(table.concat(lines, "\n"), { title = _("Coming up") })
end

-- The name of the choice of cards listed.
function Stock:filterName()
    for _i, f in ipairs(DeckView.filters()) do if f[1] == self.filter then return f[2] end end
end

-- The choice of which cards are listed.
function Stock:chooseCards()
    local rows = {}
    for _i, f in ipairs(DeckView.filters()) do
        rows[#rows + 1] = { { text = f[2], on = self.filter == f[1], callback = function()
            self.filter = f[1]
            self.from_top = true
            self:refresh()
        end } }
    end
    PlainList.menu(_("Cards"), rows)
end

function Stock:deckLines()
    local due = self.counts.due
    local items = {
        { text = due > 0 and string.format(_("Review %d"), due) or _("All done today"), bold = true,
            callback = function() self:review() end },
        { text = _("Study all"), callback = function() self:review(true) end },
        { text = _("Write a new card"), callback = function() self.host:cardsWriteNew(self.path) end },
    }
    for _i, s in ipairs(self:numbers()) do items[#items + 1] = { text = s[2], mandatory = tostring(s[1]) } end
    items[#items + 1] = { text = _("Coming up"), mandatory = table.concat(Deck.forecast(self.sum, os.time(), 7), "  "),
        callback = function() self:showWeek() end }
    local note = self:noteText()
    if note then items[#items + 1] = { text = note } end
    local list, now = self:shown(), os.time()
    items[#items + 1] = { text = _("Cards") .. ": " .. self:filterName(), mandatory = tostring(#list), bold = true,
        callback = function() self:chooseCards() end }
    for _i, c in ipairs(list) do items[#items + 1] = self:cardLine(c, now) end
    if #list == 0 then
        items[#items + 1] = { text = _("No cards here."), dim = true }
    end
    return items
end

function Stock:fill()
    local items, title, folder
    if self.doc then
        items, title, folder = self:deckLines(), self.name, Storage.baseName(Storage.dirName(self.path))
    else
        items, title = { { text = _("Could not open that deck."), dim = true } }, _("Deck")
    end
    PlainList.fill(self.list, { title = title, subtitle = folder, items = items, back = function() self:goBack() end,
        at = self.from_top and 1 or nil })
    self.from_top = nil
    self:showCard()
end

-- The card chosen, on its own screen over the list; gone when none is.
function Stock:showCard()
    local shown = self.card_page
    if self.preview and shown then
        shown:refresh()
    elseif self.preview then
        self.card_page = CardPage:new{ host = self.host, deck = self, on_close = function() self.card_page = nil end }
        UIManager:show(self.card_page)
    elseif shown then
        shown:close()
    end
end

function Stock:cleanup()
    if self.card_page then self.card_page:close() end
    DeckView.cleanup(self)
end

function Stock:openMenu()
    if not self.doc then return end
    self.host:cardsDeckMenu(self.path, function(p) self:deckChanged(p) end, self)
end

return Stock
