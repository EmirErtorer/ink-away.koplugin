--[[
The annotations browser (ink/annot/browser.lua) in the KOReader theme: KOReader's
own list, a line per annotation as its bookmark list has them, under the
chapters (or books, or days) they belong to. The books, what is found, the filters
and the actions are the browser's; only the screen is another. A tap on a line
shows the annotation in a window, its ink drawn only then.
]]

local ImageWidget = require("ui/widget/imagewidget")
local TextBoxWidget = require("ui/widget/textboxwidget")
local UIManager = require("ui/uimanager")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local VerticalGroup = require("ui/widget/verticalgroup")
local _ = require("ink/l10n")
local AnnIndex = require("ink/reader/annindex")
local Browser = require("ink/annot/browser")
local HandNotes = require("ink/annot/handnotes")
local Look = require("ink/cards/look")
local Paint = require("ink/paint")
local PlainList = require("ink/ui/stock/plainlist")
local Preview = require("ink/annot/preview")
local Theme = require("ink/ui/theme")

local S = Look.S
local floor, max, min = math.floor, math.max, math.min

local PEEK, COLOURS = "_annot_peek", "_annot_colours"
local DOT = " \u{00B7} "

local Stock = PlainList.screen(Browser)

-- "1 annotation" or "12 annotations".
local function countText(n)
    return n == 1 and _("1 annotation") or string.format(_("%d annotations"), n)
end

-- An annotation's colours by name: "Yellow, Blue".
local function colourNames(e)
    local out, seen = {}, {}
    for _i, c in ipairs(e.cols or {}) do
        local f = AnnIndex.family(c)
        if not seen[f] then
            seen[f] = true
            out[#out + 1] = Browser.FAMILY_LABEL[f]()
        end
    end
    return table.concat(out, ", ")
end

-- The kinds of ink in an annotation: "Handwriting, Post-its".
local function kindNames(e)
    local out = {}
    for k in (e.kinds or ""):gmatch("[^,]+") do
        if Browser.KIND_LABEL[k] then out[#out + 1] = Browser.KIND_LABEL[k]() end
    end
    return table.concat(out, ", ")
end

------------------------------------------------------------------------------
-- The lines
------------------------------------------------------------------------------

-- What the line of annotation `e` says: its passage, or what kind of ink it is, in
-- which colours, and the words it is on; then its note.
function Stock:lineText(e)
    local text
    if Browser.isPassage(e) then
        text = PlainList.cut(e.words or "")
    else
        text = kindNames(e)
        local cols = colourNames(e)
        if cols ~= "" then text = text .. DOT .. cols end
        if e.words and e.words ~= "" then text = text .. DOT .. "\u{201C}" .. PlainList.cut(e.words) .. "\u{201D}" end
    end
    local note = self:typedNote(e)
    if note then text = text .. "\u{2002}\u{270E} " .. PlainList.cut(note) end
    if e.hand then text = text .. "\u{2002}\u{270E} " .. (e.hand.m or _("(Handwritten note)")) end
    local place = self:placeOf(e)
    if place and place ~= "" then text = place .. DOT .. text end
    return text
end

-- The line of annotation `e`. A highlight is on its own colour, as KOReader's
-- bookmark list shows it.
function Stock:line(e)
    local page = e.src:pageOf(e)
    local function look() self:openPeek(e) end
    return { text = self:lineText(e), mandatory = page and tostring(page) or nil, callback = look, hold = look,
        text_bgcolor = Browser.isPassage(e) and e.rgb and Look.colourScreen() and Paint.uiFill(e.rgb) or nil }
end

-- What the screen says when it has nothing to list, or not everything yet.
function Stock:pendingText()
    if #self.entries == 0 then return self:emptyText() end
    if self.pending > 0 then return self:waitingText() end
end

-- The filters that are on, in words.
function Stock:filterText()
    local out = {}
    if self.kind then out[#out + 1] = Browser.KIND_LABEL[self.kind]() end
    if self.colour then out[#out + 1] = Browser.FAMILY_LABEL[self:pickedFamily()]() end
    if self.brush then out[#out + 1] = self:brushName(self.brush) end
    if self.chapter then out[#out + 1] = self:headingTitle(self.chapter) end
    if self.noted then out[#out + 1] = _("With a note") end
    if self.query and self.query ~= "" then out[#out + 1] = "\u{201C}" .. self.query .. "\u{201D}" end
    return table.concat(out, ", ")
end

-- The annotations shown, each group under its heading, and the line to open at.
function Stock:annotationLines()
    local items, at = {}, nil
    local say = self:pendingText()
    if say then items[1] = { text = say, dim = true } end
    if self:filtered() then
        items[#items + 1] = { text = _("Reset filters") .. ": " .. self:filterText(), bold = true, callback = function()
            self:resetFilters()
            self:refresh()
        end }
    end
    local list = self:shown()
    self.order = list
    if #list == 0 and #self.entries > 0 then items[#items + 1] = { text = _("No annotations match."), dim = true } end
    local by_book = self.scope == "all" and not self:sorting()
    local last, heading
    for _i, e in ipairs(list) do
        local key, title = self:groupOf(e)
        if key ~= last then
            last, heading = key, nil
            if title and title ~= "" then
                heading = { text = title, bold = true, n = 0 }
                items[#items + 1] = heading
            end
        end
        if heading and by_book then
            heading.n = heading.n + 1
            heading.mandatory = countText(heading.n)
        end
        items[#items + 1] = self:line(e)
        if self.start_at and not at and (e.src:pageOf(e) or 0) >= self.start_at then at = #items end
    end
    self.start_at = nil
    return items, at
end

-- The books, after a line for the annotations of all of them.
function Stock:bookLines()
    local books = self:books()
    if #books == 0 then return { { text = self:emptyText(), dim = true } } end
    local items, total = {}, 0
    for _i, src in ipairs(books) do
        local by = Browser.authorsOf(src)
        items[#items + 1] = { text = src.title .. (by and (DOT .. by) or ""), mandatory = tostring(src.count or 0),
            callback = function()
                self.from_book = src.file
                self:openBookView(src)
            end }
        if src.file == self.from_book then self.from_line = #items + 1 end
        total = total + (src.count or 0)
    end
    table.insert(items, 1, { text = _("All annotations"), mandatory = tostring(total), bold = true,
        callback = function() self:showTab("cards") end })
    return items
end

-- Put the lines in the list, on the page they were (the browser asks for the first
-- with page = 1).
function Stock:fill()
    local title, subtitle = self:title()
    local books = self.scope == "all" and self.tab == "books"
    local items, at, back
    if books then
        items = self:bookLines()
        at, self.from_line, self.from_book = self.from_line or 1, nil, nil
    else
        items, at = self:annotationLines()
        if self.page == 1 then at = at or 1 end
        if self.book_src then back = function() self:backToBooks() end
        elseif self.scope == "all" then back = function() self:showTab("books") end end
        if self.scope == "all" then subtitle = _("All books") end
    end
    self.page = 0   -- (stays where it is, unless the browser says otherwise)
    PlainList.fill(self.list, { title = title, subtitle = subtitle, items = items, at = at, back = back })
end

------------------------------------------------------------------------------
-- The menu of the title
------------------------------------------------------------------------------

-- The kinds, each with how many there are within the other filters.
function Stock:kindMenu()
    local kinds = AnnIndex.counts(self:matching("kind")).kinds
    local items = {}
    for _i, k in ipairs(AnnIndex.KINDS) do
        if self.counts.kinds[k] then items[#items + 1] = { k, Browser.KIND_LABEL[k](), kinds[k] or 0 } end
    end
    self:pickMenu(_("Show"), _("All"), items, self.kind, function(v) self:setFilter("kind", v) end)
end

-- The colours: their names, and the shades of the one picked when it has several.
function Stock:colourMenu()
    local host = self:sheets()
    local function pick(value, stay)
        return function()
            self:setFilter("colour", value)
            if stay then host:rebuildSheet(COLOURS) else host:closeSheet(COLOURS) end
        end
    end
    host:showSheet(COLOURS, function()
        local g = VerticalGroup:new{ host:sheetTitle(_("Colour"), 0, _("Close"), function() host:closeSheet(COLOURS) end),
            host:actionButton(_("All"), 0, pick(nil), self.colour == nil) }
        local fams = self:families()
        local picked = self:pickedFamily()
        for _i, f in ipairs(fams) do
            g[#g + 1] = host:actionButton(string.format("%s  (%d)", Browser.FAMILY_LABEL[f.name](), f.n), 0,
                pick("family:" .. f.name, #f.shades > 1), picked == f.name)
        end
        local fam = picked and self:familyOf(fams, picked)
        if fam and #fam.shades > 1 then
            local row
            for i, sh in ipairs(fam.shades) do
                if (i - 1) % 6 == 0 then
                    row = HorizontalGroup:new{}
                    g[#g + 1] = row
                end
                row[#row + 1] = host:swatchTile(Browser.rgbOf(sh[1]), self.colour == sh[1], 0, pick(sh[1]))
            end
        end
        return g
    end)
end

-- Which books are listed.
function Stock:booksMenu()
    local items = {}
    for _i, c in ipairs(self:booksChoices()) do
        items[#items + 1] = { label = string.format("%s  (%d)", c[2], c[3]), dark = self:booksShown() == c[1],
            cb = function() self:showBooks(c[1]) end }
    end
    self:sheets():chooseFromList{ title = _("Books"), items = items, field = "_annot_pick" }
end

function Stock:openMenu()
    local rows = {}
    local function add(text, callback, on)
        rows[#rows + 1] = { { text = text, callback = callback, on = on } }
    end
    -- "Order: Newest first"
    local function choice(name, value, open)
        add(name .. ": " .. value, open)
    end
    if self.scope == "all" and self.book then
        add(_("This book"), function() self:setScope("book") end)
    elseif self.scope ~= "all" and not self.book_src then
        add(_("All books"), function() self:setScope("all") end)
    end
    local searching = self.query and self.query ~= ""
    add(searching and (_("Search") .. ": \u{201C}" .. self.query .. "\u{201D}") or _("Search"), function() self:askSearch() end)
    if self.scope == "all" and self.tab == "books" then
        if #self:booksChoices() > 0 then
            for _i, c in ipairs(self:booksChoices()) do
                if c[1] == self:booksShown() then choice(_("Books"), c[2], function() self:booksMenu() end) end
            end
        end
        return PlainList.menu(_("Annotations"), rows)
    end
    if #self.entries > 1 then
        local how = self:sorting()
        choice(_("Order"), how == "newest" and _("Newest first") or how == "oldest" and _("Oldest first") or _("Book order"),
            function() self:sortMenu() end)
    end
    if next(self.counts.kinds) then
        choice(_("Show"), self.kind and Browser.KIND_LABEL[self.kind]() or _("All"), function() self:kindMenu() end)
    end
    if #self:headings(self.entries) > 1 or self.chapter then
        local all = self.scope == "all"
        choice(all and _("Book") or _("Chapter"), self.chapter and self:headingTitle(self.chapter)
            or (all and _("All books") or _("All chapters")), function() self:chapterMenu() end)
    end
    if #self:families() > 1 or self.colour then
        choice(_("Colour"), self.colour and Browser.FAMILY_LABEL[self:pickedFamily()]() or _("All"),
            function() self:colourMenu() end)
    end
    if next(self.counts.brushes, (next(self.counts.brushes))) or self.brush then
        choice(_("Written with"), self.brush and self:brushName(self.brush) or _("All pens"), function() self:brushMenu() end)
    end
    local noted = 0
    for _i, e in ipairs(self:matching("noted")) do if AnnIndex.noted(e) then noted = noted + 1 end end
    if noted > 0 or self.noted then
        add(string.format("%s  (%d)", _("With a note"), noted), function() self:setFilter("noted", not self.noted or nil) end,
            self.noted and true or false)
    end
    add(_("Ink over the book"), function() self:setCrops(not self:cropsShown()) end, self:cropsShown())
    if self:filtered() then
        add(_("Reset filters"), function()
            self:resetFilters()
            self:refresh()
        end)
    end
    PlainList.menu(_("Annotations"), rows)
end

------------------------------------------------------------------------------
-- An annotation in a window
------------------------------------------------------------------------------

function Stock:openPeek(e)
    self.peek = e
    self:sheets():showSheet(PEEK, function() return self:peekParts() end, { on_closed = function() self.peek = nil end })
end

function Stock:closePeek()
    self:sheets():closeSheet(PEEK)
end

-- The passage in the words around it, itself in bold; or the words the ink is on.
function Stock:peekText(e)
    local words = PlainList.cut(e.full_text or e.words or "", 600)
    if words == "" then return nil end
    if not Browser.isPassage(e) then return "\u{201C}" .. words .. "\u{201D}" end
    local before, after = e.src:around(e)
    if TextBoxWidget.PTF_BOLD_START then words = TextBoxWidget.PTF_BOLD_START .. words .. TextBoxWidget.PTF_BOLD_END end
    return (before and ("\u{2026}" .. before .. " ") or "") .. words .. (after and (" " .. after .. "\u{2026}") or "")
end

-- A picture for the window.
local function picture(bb)
    return ImageWidget:new{ image = bb, image_disposable = true, original_in_nightmode = false }
end

function Stock:peekParts()
    local e, host = self.peek, self:sheets()
    local w = floor(min(self.sw, self.sh) * 0.9) - S(40)
    local passage = Browser.isPassage(e)
    local g = VerticalGroup:new{ host:sheetTitle(e.ch and e.ch ~= "" and e.ch or e.src.title, 0, _("Close"),
        function() self:closePeek() end) }
    local page = e.src:pageOf(e)
    local about = {}
    if page then about[1] = string.format(_("p. %d"), page) end
    if e.dt then about[#about + 1] = tostring(e.dt):sub(1, 10) end
    if not passage then about[#about + 1] = kindNames(e) end
    local cols = colourNames(e)
    if cols ~= "" then about[#about + 1] = cols end
    local function say(text) if text and text ~= "" then g[#g + 1] = host:sheetHint(text, 0) end end
    say(table.concat(about, DOT))
    say(self:peekText(e))
    say(self:typedNote(e) and ("\u{270E} " .. PlainList.cut(self:typedNote(e), 600)))
    if not passage then
        local h = max(S(80), min(floor(self.sh * 0.28), 2 * self:inkHeight(e, w)))
        local ok, bb = pcall(Preview.render, e.src, e, w, h, self:cropsShown(), Theme.dark())
        if ok and bb then g[#g + 1] = picture(bb) end
    end
    if e.hand then
        local n = self:handOf(e, true)
        if n then
            local _k, h = HandNotes.fit(n, w, floor(self.sh * 0.3))
            e.src._painter_host = e.src._painter_host or {}
            local ok, bb = pcall(HandNotes.render, n, w, h, e.src._painter_host, Theme.dark() and "dark" or "true")
            if ok and bb then g[#g + 1] = picture(bb) end
        else
            say(e.hand.m or _("(Handwritten note)"))
        end
    end
    g[#g + 1] = host:actionButton(_("Go to the annotation"), 0, function() self:goTo(e) end, "main")
    if e.hand then g[#g + 1] = host:actionButton(_("Open the handwritten note"), 0, function() self:goTo(e, true) end) end
    if passage then g[#g + 1] = host:actionButton(_("Copy"), 0, function() self:copyPassage(e) end) end
    if not e.kohl then
        g[#g + 1] = host:actionButton(_("Delete the annotation"), 0, function() self:confirmDelete(e) end)
    end
    local at = self:placeInList(e)
    if at and #self.order > 1 then
        g[#g + 1] = host:pagerRow(at - 1, #self.order, 0, 0, function(d)
            local to = self.order[at + d]
            if not to then return end
            self.peek = to
            host:rebuildSheet(PEEK)
        end)
    end
    return g
end

-- Where `e` is among the annotations listed.
function Stock:placeInList(e)
    for i, o in ipairs(self.order or {}) do if o == e then return i end end
end

-- Deleted: its window goes, and its line.
function Stock:deleted()
    self:closePeek()
    Browser.deleted(self)
end

-- Open the browser, see Browser.open.
function Stock.open(o)
    local b = Stock:new{ book = o.book, file = o.file, scope = o.scope or "book", start_at = o.start_at,
        before_go = o.before_go }
    UIManager:show(b)
    return b
end

return Stock
