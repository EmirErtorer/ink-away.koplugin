-- Flashcards: the scheduler, decks, sittings, making cards and the deck file (ink/cards/), headless.
--   luajit tests/cards.lua
package.path = "./?.lua;./tests/mock/?.lua;" .. package.path

local FSRS = require("ink/cards/fsrs")
local Deck = require("ink/cards/deck")
local Session = require("ink/cards/session")
local Make = require("ink/cards/make")
local Notebook = require("ink/notebook")
local Project = require("ink/project")

local checks, failures = 0, 0
local function ok(cond, what)
    checks = checks + 1
    if not cond then failures = failures + 1; print("FAIL: " .. what) end
end

local DAY, MIN = 86400, 60
local T0 = os.time({ year = 2026, month = 12, day = 5, hour = 12 })

------------------------------------------------------------------------------
-- FSRS
------------------------------------------------------------------------------
local new = FSRS.new()
ok(FSRS.valid(new) and not FSRS.valid({ st = "review" }) and not FSRS.valid(nil) and not FSRS.valid({ st = "x" }),
    "valid: a new card, not a broken one")
local a = FSRS.answer(new, FSRS.AGAIN, T0)
ok(a.st == "learn" and a.due == T0 + 60 and a.reps == 1 and new.st == "new", "new + Again: a minute, old state untouched")
local h = FSRS.answer(new, FSRS.HARD, T0)
ok(h.st == "learn" and h.due > T0 + 60 and h.due < T0 + 10 * MIN, "new + Hard: between the steps")
local g = FSRS.answer(new, FSRS.GOOD, T0)
ok(g.st == "learn" and g.due == T0 + 10 * MIN and g.step == 2, "new + Good: the second step")
local e = FSRS.answer(new, FSRS.EASY, T0)
ok(e.st == "review" and e.due >= T0 + DAY, "new + Easy: straight to days")
local g2 = FSRS.answer(g, FSRS.GOOD, T0 + 10 * MIN)
ok(g2.st == "review" and g2.due >= T0 + 10 * MIN + DAY, "learning + Good on the last step: graduates")
local ag = FSRS.answer(g, FSRS.AGAIN, T0 + 10 * MIN)
ok(ag.st == "learn" and ag.step == 1 and ag.due == T0 + 11 * MIN, "learning + Again: back to the first step")
-- reviews: intervals grow, the three answers differ, Again lapses
local c = g2
local last_ivl = 0
local grow = true
local t = c.due
for _ = 1, 6 do
    local p = FSRS.preview(c, t, 0.5)
    if not (p[2] < p[3] and p[3] < p[4] and p[1] < p[2]) then grow = false end
    local nc = FSRS.answer(c, FSRS.GOOD, t, 0.5)
    local ivl = nc.due - t
    if ivl <= last_ivl then grow = false end
    last_ivl = ivl
    c, t = nc, nc.due
end
ok(grow and c.st == "review" and last_ivl > 30 * DAY, "reviews: Good keeps growing, Hard < Good < Easy")
local lapse = FSRS.answer(c, FSRS.AGAIN, t)
ok(lapse.st == "relearn" and lapse.lapses == 1 and lapse.s < c.s and lapse.due == t + 10 * MIN,
    "review + Again: relearn in ten minutes, a lapse, less stable")
local back = FSRS.answer(lapse, FSRS.GOOD, t + 10 * MIN)
ok(back.st == "review" and back.due >= t + 10 * MIN + DAY, "relearn + Good: back to reviews")
ok(FSRS.answer({ st = "review" }, 3, T0).st == "learn", "answer: a broken state starts fresh")
ok(FSRS.fuzzOf("a") == FSRS.fuzzOf("a") and FSRS.fuzzOf("a") ~= FSRS.fuzzOf("b"), "fuzz: steady per key")
local late = FSRS.answer(c, FSRS.GOOD, t + 300 * DAY, 0.5)
ok(late.due - (t + 300 * DAY) <= FSRS.MAX_DAYS * DAY, "a very late review stays within the maximum")

------------------------------------------------------------------------------
-- Days
------------------------------------------------------------------------------
local night = os.time({ year = 2026, month = 12, day = 6, hour = 2 })
ok(Deck.dayKey(night) == "2026-12-05", "dayKey: 2 am is still yesterday")
ok(Deck.dayKey(T0) == "2026-12-05", "dayKey: noon")
local de = Deck.dayEnd(T0)
ok(os.date("%H", de) == "04" and de > T0 and de - T0 < DAY, "dayEnd: the next 4 am")

------------------------------------------------------------------------------
-- Decks
------------------------------------------------------------------------------
local W, H = 600, 800
local function stroke(x0, y0, x1, y1)
    return { kind = "ink", pts = { x0, y0, x1, y1 }, width = 3, color = { 0, 0, 0 } }
end
local nb = Make.newDeck(W, H, 40, 45, { new_per_day = 2 })
ok(Deck.isDeck(nb) and Deck.isCardPage(nb, 1) and #Deck.items(nb) == 0, "a new deck: one empty card page, no questions")
local plain = Notebook.new(W, H, { style = "lines", size = 40 })
ok(not Deck.isDeck(plain) and Deck.summary(plain) == nil, "a plain notebook is no deck")
-- a lasso card: small writing grows to fill its half, centred
local front_ops = Make.copyOps({ stroke(100, 100, 160, 120), { kind = "link", x = 1, y = 1, w = 5, h = 5 } })
ok(#front_ops == 1, "copyOps: links are left out")
local back_ops = Make.copyOps({ stroke(10, 10, 300, 40) })
local p1, i1 = Make.addCard(nb, { front = { ops = front_ops, box = Make.bounds(front_ops) },
    back = { ops = back_ops, box = Make.bounds(back_ops) }, src = { kind = "page", path = "/n.inkaway", page = 3 } }, T0)
ok(i1 == 1 and p1 == nb.pages[1], "the first card uses the empty page")
local ff, bf = Deck.faces(W, H)
local fb = Make.bounds(Deck.items(nb)[1].page.ops)
ok(fb and fb.y0 >= 0 and fb.y1 <= H, "the card's ink is on the page")
local frontbox = Make.bounds({ p1.ops[1] })
ok(frontbox.y1 <= ff.h and frontbox.y0 >= 0, "the question is on the top half")
local bb2 = Make.bounds({ p1.ops[2] })
ok(bb2.y0 >= bf.y and bb2.y1 <= H, "the answer is on the bottom half")
local fw = frontbox.x1 - frontbox.x0
ok(fw > 60 * 2 and fw <= 63 * Make.MAX_GROW + 1, "small writing grows, up to MAX_GROW")
local cx = (frontbox.x0 + frontbox.x1) / 2
ok(math.abs(cx - W / 2) < 3, "the question is centred")
ok(Deck.faceHasInk(p1, ff) and Deck.faceHasInk(p1, bf), "both sides have ink")
-- a second card: a new page on the flashcard paper
local p2 = Make.addCard(nb, { front_text = { text = "What is the powerhouse of the cell?" },
    back_text = { text = "The mitochondrion", label = "Biology, p. 12" }, rev = true }, T0)
ok(#nb.pages == 2 and p2.card.rev and #p2.ops == 3, "a card of words: a text box each side and a label")
ok(p2.ops[1].kind == "text" and p2.ops[1].y < ff.h and p2.ops[2].y >= bf.y, "the words are on their halves")
local items = Deck.items(nb)
ok(#items == 3 and items[3].key == "r", "a card asked both ways has two questions")
-- a cover card: two parts hidden, which move with the ink
local cover_ops = Make.copyOps({ stroke(0, 0, 200, 100) })
local p3 = Make.addCard(nb, { front = { ops = cover_ops, box = Make.bounds(cover_ops) },
    masks = { { x = 10, y = 10, w = 20, h = 20 }, { x = 150, y = 60, w = 30, h = 20 } }, mode = "all" }, T0)
ok(p3.card.kind == "cover" and #p3.card.masks == 2 and p3.card.mode == "all", "a cover card keeps its parts")
local k = Deck.keysOf(p3, false)
ok(#k == 2 and k[1] == "g1" and k[2] == "g2", "each part is a question")
local m1 = p3.card.masks[1]
local cb = Make.bounds(p3.ops)
ok(m1.x >= cb.x0 - 2 and m1.y >= cb.y0 - 2 and m1.w > 20, "the parts are scaled and moved with the ink")
-- a draft (only an answer written) asks nothing
local draft = nb:newPage(); draft.paper = nil
nb.pages[#nb.pages + 1] = draft
draft.ops = { stroke(100, 600, 200, 650) }
ok(#Deck.items(nb) == 5, "a page with only an answer asks nothing")
-- a plain notes page in a deck asks nothing
local notes = nb:newPage(); notes.paper = "lines"; notes.ops = { stroke(10, 10, 100, 100) }
nb.pages[#nb.pages + 1] = notes
ok(#Deck.items(nb) == 5 and #Deck.cardPages(nb) == 4, "a lined page in a deck is not a card")
-- setMasks: memory kept by place, dropped for parts that go
Deck.setState(p3, "g1", FSRS.answer(FSRS.new(), 3, T0), T0)
Deck.setState(p3, "g2", FSRS.answer(FSRS.new(), 3, T0), T0)
local keep = { x = p3.card.masks[1].x + 1, y = p3.card.masks[1].y, w = p3.card.masks[1].w, h = p3.card.masks[1].h }
Deck.setMasks(p3, { keep, { x = 5, y = 5, w = 9, h = 9 } }, "one", T0)
ok(p3.card.masks[1].id == 1 and p3.card.s.g1 and not p3.card.s.g2 and p3.card.masks[2].id == 3,
    "setMasks: a part in the same place keeps its memory, a gone one forgets, a new one gets a new id")
Deck.setMasks(p3, {}, "one", T0)
ok(p3.card.kind == "basic" and p3.card.masks == nil and #Deck.keysOf(p3, false) == 1, "no parts: a plain card again")
Deck.setMasks(p3, { keep }, "one", T0)
-- Asked once, so one of the four questions is in its learning steps: it is not
-- new any more, and it is due today. The group it is in is named by its own id,
-- which is the part's: numbering starts again at 1 for reading, but the ids stay.
local only = Deck.groupsOf(p3)[1]
Deck.setState(p3, "g" .. tostring(only and only.g or 1), FSRS.answer(FSRS.new(), 3, T0), T0)

-- A cover card saved before groups existed: its parts have no `g`, and what it
-- knows is kept per part ("m<id>"). It asks one question per part, and each one
-- still knows what it knew -- not a fresh card until the card is edited again.
do
    local ops = Make.copyOps({ stroke(0, 0, 120, 80) })
    local deck = Make.newDeck(W, H, 40, 45, { new_per_day = 2 })
    local old = Make.addCard(deck, { front = { ops = ops, box = Make.bounds(ops) },
        masks = { { x = 10, y = 10, w = 20, h = 20 }, { x = 60, y = 40, w = 20, h = 20 } }, mode = "one" }, T0)
    old.card.masks[1].g, old.card.masks[2].g = nil, nil
    old.card.s = {}
    local learned = FSRS.answer(FSRS.new(), 3, T0)
    learned.st, learned.reps = "review", 3
    old.card.s.m2 = learned
    local keys = Deck.keysOf(old, false)
    ok(#keys == 2 and keys[1] == "g1" and keys[2] == "g2", "an old cover card: one question per part")
    ok(Deck.stateOf(old, "g1").st == "new" and Deck.stateOf(old, "g2").st == "review",
        "an old cover card: the part's own memory is what its question reads")
    ok(Deck.stateOf(old, "g2").reps == 3, "an old cover card: the whole state, not just the day it is due")
end

-- What a group knows belongs to the group, not to the parts in it: a part moved
-- into another group follows that group's memory, and brings none of its own.
do
    local deck = Make.newDeck(W, H, 40, 45, { new_per_day = 2 })
    local page = Make.addCard(deck, { front_text = { text = "q" },
        masks = { { x = 10, y = 10, w = 20, h = 20, g = 1 },
                  { x = 40, y = 10, w = 20, h = 20, g = 2 } }, mode = "one" }, T0)
    local a, b = page.card.masks[1], page.card.masks[2]
    local sa, sb = FSRS.answer(FSRS.new(), 3, T0), FSRS.answer(FSRS.new(), 3, T0)
    sa.st, sa.reps, sb.st, sb.reps = "review", 11, "review", 22
    page.card.s = { g1 = sa, g2 = sb }
    -- The part of group 2 joins group 1, and comes first in the saved list. What a
    -- group knows belongs to the group, so group 1 keeps its own memory (11); the
    -- part brings nothing with it, and the group it came from is gone with its
    -- memory (22). Whichever part is listed first makes no difference.
    Deck.setMasks(page, {
        { id = b.id, x = b.x, y = b.y, w = b.w, h = b.h, g = 1 },
        { id = a.id, x = a.x, y = a.y, w = a.w, h = a.h, g = 1 } }, "one", T0)
    ok(#page.card.masks == 2 and Deck.groupOf(page.card.masks[1]) == 1
        and Deck.groupOf(page.card.masks[2]) == 1, "setMasks: the two parts are one group now")
    ok(page.card.s.g1 and page.card.s.g1.reps == 11,
        "setMasks: a part moved into a group takes that group's memory, not its own")
    ok(page.card.s.g2 == nil, "setMasks: and the group it came from is gone, with what it knew")
end

-- A group is kept by its id, which never changes, and read by a number worked out
-- from where its parts are on the page: removing a group from the middle leaves no
-- gap to look at, and nothing to move.
do
    local deck = Make.newDeck(W, H, 40, 45, { new_per_day = 2 })
    local page = Make.addCard(deck, { front_text = { text = "q" },
        masks = { { x = 10, y = 10, w = 20, h = 20, g = 1 },
                  { x = 40, y = 10, w = 20, h = 20, g = 2 },
                  { x = 70, y = 10, w = 20, h = 20, g = 3 } }, mode = "one" }, T0)
    local a, b, c = page.card.masks[1], page.card.masks[2], page.card.masks[3]
    local s1, s2, s3 = FSRS.answer(FSRS.new(), 3, T0), FSRS.answer(FSRS.new(), 3, T0), FSRS.answer(FSRS.new(), 3, T0)
    s1.st, s1.reps, s2.st, s2.reps, s3.st, s3.reps = "review", 11, "review", 22, "review", 33
    page.card.s = { g1 = s1, g2 = s2, g3 = s3 }
    -- group 2 goes: what is left is groups 1 and 3, read as numbers 1 and 2
    Deck.setMasks(page, {
        { id = a.id, x = a.x, y = a.y, w = a.w, h = a.h, g = 1 },
        { id = c.id, x = c.x, y = c.y, w = c.w, h = c.h, g = 3 } }, "one", T0)
    ok(#page.card.masks == 2 and Deck.groupOf(page.card.masks[2]) == 3,
        "setMasks: a group keeps its id, so the one after a group that went is not renumbered")
    local groups = Deck.groupsOf(page)
    ok(#groups == 2 and groups[1].g == 1 and groups[1].n == 1
        and groups[2].g == 3 and groups[2].n == 2,
        "groupsOf: the number read goes 1, 2 while the ids stay 1 and 3")
    ok(page.card.s.g1 and page.card.s.g1.reps == 11 and page.card.s.g3 and page.card.s.g3.reps == 33
        and page.card.s.g2 == nil,
        "setMasks: a group keeps what it knew under its own id, and the one that went keeps nothing")
end

-- A part that moves to another group is only that part moving: no id changes, and
-- the group it left is simply not there any more if nothing else was in it. The
-- order groups are read in is the order of their ids, not the order their parts
-- happen to lie in: the part moved into group 1 is listed first, next to the part
-- already there, and that must not make group 2 come after group 4.
do
    local deck = Make.newDeck(W, H, 40, 45, { new_per_day = 2 })
    local page = Make.addCard(deck, { front_text = { text = "q" },
        masks = { { x = 10, y = 10, w = 20, h = 20, g = 1 },
                  { x = 40, y = 10, w = 20, h = 20, g = 2 },
                  { x = 70, y = 10, w = 20, h = 20, g = 3 },
                  { x = 100, y = 10, w = 20, h = 20, g = 4 } }, mode = "one" }, T0)
    local a, b, c, d = page.card.masks[1], page.card.masks[2], page.card.masks[3], page.card.masks[4]
    local s1, s2 = FSRS.answer(FSRS.new(), 3, T0), FSRS.answer(FSRS.new(), 3, T0)
    local s3, s4 = FSRS.answer(FSRS.new(), 3, T0), FSRS.answer(FSRS.new(), 3, T0)
    s1.st, s1.reps, s2.st, s2.reps = "review", 11, "review", 22
    s3.st, s3.reps, s4.st, s4.reps = "review", 33, "review", 44
    page.card.s = { g1 = s1, g2 = s2, g3 = s3, g4 = s4 }
    -- The part of group 3 joins group 1 and is listed right after it, so the parts
    -- are 1, 3, 2, 4: group 2 first appears after the part of group 4 would have,
    -- and group 4 comes later still. Group 3 is left empty and goes.
    Deck.setMasks(page, {
        { id = a.id, x = a.x, y = a.y, w = a.w, h = a.h, g = 1 },
        { id = c.id, x = c.x, y = c.y, w = c.w, h = c.h, g = 1 },
        { id = d.id, x = d.x, y = d.y, w = d.w, h = d.h, g = 4 },
        { id = b.id, x = b.x, y = b.y, w = b.w, h = b.h, g = 2 } }, "one", T0)
    local groups = Deck.groupsOf(page)
    ok(#groups == 3 and groups[1].g == 1 and groups[1].n == 1
        and groups[2].g == 2 and groups[2].n == 2
        and groups[3].g == 4 and groups[3].n == 3,
        "groupsOf: groups are read in the order of their ids, not of where their parts lie")
    ok(page.card.s.g1 and page.card.s.g1.reps == 11 and page.card.s.g2 and page.card.s.g2.reps == 22
        and page.card.s.g4 and page.card.s.g4.reps == 44 and page.card.s.g3 == nil,
        "a part moved to another group: each group keeps what it knew, and the empty one is gone")
end
-- A group is there as long as it has a part in it: a part taken out of a group of
-- several leaves the group, and its id and what it knows, where they were.
do
    local deck = Make.newDeck(W, H, 40, 45, { new_per_day = 2 })
    local page = Make.addCard(deck, { front_text = { text = "q" },
        masks = { { x = 10, y = 10, w = 20, h = 20, g = 1 },
                  { x = 40, y = 10, w = 20, h = 20, g = 2 },
                  { x = 70, y = 10, w = 20, h = 20, g = 2 } }, mode = "one" }, T0)
    local a, b, c = page.card.masks[1], page.card.masks[2], page.card.masks[3]
    local s1, s2 = FSRS.answer(FSRS.new(), 3, T0), FSRS.answer(FSRS.new(), 3, T0)
    s1.st, s1.reps, s2.st, s2.reps = "review", 11, "review", 22
    page.card.s = { g1 = s1, g2 = s2 }
    -- one of the two parts of group 2 joins group 1: group 2 still has the other
    Deck.setMasks(page, {
        { id = a.id, x = a.x, y = a.y, w = a.w, h = a.h, g = 1 },
        { id = b.id, x = b.x, y = b.y, w = b.w, h = b.h, g = 1 },
        { id = c.id, x = c.x, y = c.y, w = c.w, h = c.h, g = 2 } }, "one", T0)
    local groups = Deck.groupsOf(page)
    ok(#groups == 2 and groups[1].g == 1 and groups[2].g == 2,
        "a part taken out of a group of several leaves that group where it was")
    ok(page.card.s.g1 and page.card.s.g1.reps == 11 and page.card.s.g2 and page.card.s.g2.reps == 22,
        "a group with a part still in it keeps what it knew, whatever parts leave it")
end



-- A group made now takes an id past every id there is, the way a part does, so an
-- id never stands for two groups one after the other.
do
    local deck = Make.newDeck(W, H, 40, 45, { new_per_day = 2 })
    local page = Make.addCard(deck, { front_text = { text = "q" },
        masks = { { x = 10, y = 10, w = 20, h = 20, g = 1 },
                  { x = 40, y = 10, w = 20, h = 20, g = 2 } }, mode = "one" }, T0)
    local a = page.card.masks[1]
    -- group 2 goes: what is left is group 1, on its own
    Deck.setMasks(page, { { id = a.id, x = a.x, y = a.y, w = a.w, h = a.h, g = 1 } }, "one", T0)
    ok(#Deck.groupsOf(page) == 1 and Deck.groupsOf(page)[1].g == 1, "one group left, its id kept")
    -- a group made now must not take the id of the one that went
    Deck.setMasks(page, {
        { id = a.id, x = a.x, y = a.y, w = a.w, h = a.h, g = 1 },
        { x = 40, y = 10, w = 20, h = 20, g = 3 } }, "one", T0)
    local groups = Deck.groupsOf(page)
    ok(#groups == 2 and groups[1].g == 1 and groups[2].g == 3,
        "a group made now takes an id past every id there is, not the one of a group that went")
end

-- The number a person reads is the group's place among the groups (1..n), while
-- the group itself is kept by its id, which does not move. A button that says "2"
-- must put the part in the group that is second, not in the group whose id is 2 --
-- once a group goes, the two are not the same number.
do
    local deck = Make.newDeck(W, H, 40, 45, { new_per_day = 2 })
    local page = Make.addCard(deck, { front_text = { text = "q" },
        masks = { { x = 10, y = 10, w = 20, h = 20, g = 1 },
                  { x = 40, y = 10, w = 20, h = 20, g = 2 },
                  { x = 70, y = 10, w = 20, h = 20, g = 3 } }, mode = "one" }, T0)
    local a, b, c = page.card.masks[1], page.card.masks[2], page.card.masks[3]
    local s1, s2 = FSRS.answer(FSRS.new(), 3, T0), FSRS.answer(FSRS.new(), 3, T0)
    local s3 = FSRS.answer(FSRS.new(), 3, T0)
    s1.st, s1.reps, s2.st, s2.reps, s3.st, s3.reps = "review", 11, "review", 22, "review", 33
    page.card.s = { g1 = s1, g2 = s2, g3 = s3 }
    -- group 2 goes, so the numbers read are 1 (id 1) and 2 (id 3)
    Deck.setMasks(page, {
        { id = a.id, x = a.x, y = a.y, w = a.w, h = a.h, g = 1 },
        { id = c.id, x = c.x, y = c.y, w = c.w, h = c.h, g = 3 } }, "one", T0)
    local groups = Deck.groupsOf(page)
    ok(#groups == 2 and groups[2].n == 2 and groups[2].g == 3, "the second group is the one whose id is 3")

    -- what a button reading "2" sends on: the id of the group that is second
    local target
    for _, grp in ipairs(groups) do if grp.n == 2 then target = grp.g end end
    ok(target == 3, "a button reading 2 puts a part in the group whose id is 3, not in the id 2")

    -- and the part then follows that group: what it knew is what the group knew
    Deck.setMasks(page, {
        { id = b.id, x = b.x, y = b.y, w = b.w, h = b.h, g = target },
        { id = a.id, x = a.x, y = a.y, w = a.w, h = a.h, g = 1 },
        { id = c.id, x = c.x, y = c.y, w = c.w, h = c.h, g = 3 } }, "one", T0)
    local after = Deck.groupsOf(page)
    ok(#after == 2 and after[1].g == 1 and after[2].g == 3,
        "the part is in the group it was sent to, and the groups keep their ids")
    ok(page.card.s.g3 and page.card.s.g3.reps == 33 and page.card.s.g1 and page.card.s.g1.reps == 11,
        "a part sent to a group is asked on that group's memory")
end


------------------------------------------------------------------------------
-- The summary in the file
------------------------------------------------------------------------------
local sum = Deck.summary(nb)
ok(sum and sum.n == #Deck.items(nb) and sum.np == 4, "summary: questions and card pages")
local cnt = Deck.counts(sum, T0)
ok(cnt.fresh == sum.n - 1 and cnt.new == 2 and cnt.learn == 1 and cnt.due == 3,
    "counts: new limited to the day's allowance")
local path = os.tmpname()
local okw = Project.saveNotebook(nb, path)
ok(okw, "save the deck")
local f = io.open(path, "rb"); local text = f:read("*a"); f:close()
local head_at = text:find('["pages"]=', 1, true)
local cards_at = text:find('["cards"]=', 1, true)
ok(cards_at and head_at and cards_at < head_at, "the summary is written before the pages")
local Search = require("ink/search")
local head = Search.readHead(path)
ok(head and head.cards and head.cards.n == sum.n and head.deck and head.deck.new_per_day == 2,
    "readHead: the summary and settings from the start of the file")
local data = Project.load(path)
local back_nb = Notebook.fromData(data)
ok(back_nb.deck and back_nb.deck.new_per_day == 2 and back_nb.pages[3].card and back_nb.pages[3].card.kind == "cover",
    "load: settings and card tables come back")
local back_g = Deck.groupsOf(back_nb.pages[3])[1]
ok(back_g and back_nb.pages[3].card.s["g" .. tostring(back_g.g)]
    and back_nb.pages[3].card.s["g" .. tostring(back_g.g)].st == "learn",
    "load: the memory comes back")
os.remove(path)
-- a duplicated card page forgets; a page moved to another deck keeps
back_nb.index = 3
back_nb:duplicatePage()
ok(back_nb.pages[4].card and back_nb.pages[4].card.s == nil and back_nb.pages[4].card.kind == "cover",
    "duplicate: a new card, what it asks kept, its memory not")
local other = Make.newDeck(W, H)
other:putPage(back_nb.pages[3])
local other_g = Deck.groupsOf(other.pages[2])[1]
ok(other_g and other.pages[2].card.s["g" .. tostring(other_g.g)],
    "putPage: a card moved to another deck keeps its memory")

------------------------------------------------------------------------------
-- Sittings
------------------------------------------------------------------------------
local function entry(deck, p, kk, st, due) return { deck = deck, p = p, k = kk, st = st, due = due } end
local list = {
    entry("A", 1, "f", "review", T0 - DAY), entry("A", 1, "r", "review", T0 - DAY),   -- siblings
    entry("A", 2, "f", "learn", T0 + 5 * MIN),
    entry("A", 3, "f", "new"), entry("A", 4, "f", "new"), entry("A", 5, "f", "new"),
    entry("B", 1, "f", "review", T0 + 3 * DAY),   -- not due
    entry("B", 2, "f", "review", T0 - 2 * DAY),
    { deck = "B", p = 3, k = "f", st = "review", due = T0 - DAY, sus = true },
}
local s = Session.new(list, T0, { new_left = { A = 2, B = 20 } })
local left = s:left()
ok(left.review == 2 and left.new == 2 and left.learn == 1, "sitting: siblings buried, paused and later left out, new limited")
local first, kind = s:next(T0)
ok(kind == "review" or kind == "new", "next: a review or a new card while the learning one waits")
local seen = {}
local now = T0
local guard = 0
while guard < 40 do
    guard = guard + 1
    local it = s:next(now)
    if not it then break end
    seen[#seen + 1] = it
    local st = FSRS.answer({ st = it.st == "new" and "new" or "review", s = 5, d = 5, due = it.due or now, last = now - 5 * DAY,
        reps = 1, lapses = 0 }, FSRS.GOOD, now)
    if it.st == "learn" then st = { st = "review", due = now + 3 * DAY } end
    s:answered(it, st, FSRS.GOOD, now)
    now = now + 30
end
ok(s:left().all == 0, "the sitting ends")
local learn_shown = false
for _, it in ipairs(seen) do if it.deck == "A" and it.p == 2 then learn_shown = true end end
ok(learn_shown, "the learning card is shown early once nothing else is left")
-- undo puts the question back
local s2 = Session.new({ entry("A", 9, "f", "new") }, T0, {})
local q = s2:next(T0)
s2:answered(q, FSRS.answer(FSRS.new(), 1, T0), FSRS.AGAIN, T0)
ok(s2:left().learn == 1 and s2.again == 1, "Again keeps it in the sitting")
local back_e = s2:undo()
ok(back_e == q and s2:left().new == 1 and s2:left().learn == 0 and q.st == "new" and s2.again == 0,
    "undo: the card is new again, first in line")
-- learning cards later today: the sitting says when
local s3 = Session.new({ entry("A", 1, "f", "learn", T0 + 2 * 3600) }, T0, {})
local none, when = s3:next(T0)
ok(none == nil and when == T0 + 2 * 3600, "next: nothing now, and when the next one comes")
-- cramming asks everything, a miss again at the end
local s4 = Session.new({ entry("A", 1, "f", "review", T0 + 9 * DAY), entry("A", 1, "r", "review", T0 + 9 * DAY) }, T0,
    { cram = true })
ok(s4:left().all == 2, "cram: every card, siblings too")
local c1 = s4:next(T0)
s4:answered(c1, { st = "review", due = T0 }, FSRS.AGAIN, T0)
ok(s4:left().all == 2, "cram: a miss comes again")

-- new cards started today count against the day
local d = { new_per_day = 3 }
Deck.noteStarted(d, T0); Deck.noteStarted(d, T0)
ok(Deck.newLeft(d, T0) == 1 and Deck.newLeft(d, T0 + DAY) == 3, "newLeft: today's, and a fresh allowance tomorrow")
Deck.unnoteStarted(d, T0)
ok(Deck.newLeft(d, T0) == 2, "unnoteStarted: one back")

-- forecast
local fsum = { list = { { st = "review", due = T0 - DAY }, { st = "review", due = Deck.dayEnd(T0) + 10 },
    { st = "new" }, { st = "review", due = Deck.dayEnd(T0) + 3 * DAY + 5, sus = true } } }
local fc = Deck.forecast(fsum, T0, 7)
ok(fc[1] == 1 and fc[2] == 1 and fc[5] == 0, "forecast: today with the late ones, then by day")

-- the review log
local Log = require("ink/cards/log")
local lp = os.tmpname()
os.remove(lp)
Log.setPath(lp)
Log.add(T0 - 2 * DAY, 3, "review", 5)
Log.add(T0 - DAY, 1, "review", 4)
Log.add(T0, 3, "new", 9)
Log.add(T0 + 10, 4, "review", 3)
Log.setPath(nil); Log.setPath(lp)   -- read back from the file
ok(#Log.lines() == 4 and Log.streak(T0) == 3, "log: lines read back, a three day streak")
local td = Log.today(T0 + 20)
ok(td.n == 2 and td.secs == 12 and td.again == 0, "log: today's answers")
ok(math.abs(Log.retention(30, T0 + 20) - 2 / 3) < 1e-6, "log: reviews remembered")
Log.dropLast()
ok(#Log.lines() == 3, "log: an undone answer goes")
local days7 = Log.lastDays(7, T0)
ok(#days7 == 7 and days7[7].n == 1 and days7[6].n == 1, "log: the last days")
ok(Log.streak(T0 + 3 * DAY) == 0, "log: a missed day ends the streak")
os.remove(lp)

-- words hidden in a passage
local Make2 = require("ink/cards/make")
ok(Make2.hasHidden("the [mitochondria] makes energy") and not Make2.hasHidden("no [ ] marks") and not Make2.hasHidden("plain"),
    "passage: hidden words found only when marked")
local fp = Make2.passageParas("the [cell] divides [in two]", "front")
local spans = fp[1].spans
ok(#spans == 4 and spans[2].hl and not spans[2].t:find("cell") and spans[4].hl, "passage: front hides each marked part")
local bp = Make2.passageParas("the [cell] divides", "back")
ok(bp[1].spans[2].t == "cell" and bp[1].spans[2].b and bp[1].spans[2].u, "passage: back shows them bold and underlined")
local face = { x = 0, y = 0, w = 600, h = 400 }
local long = string.rep("word ", 2000) .. "[end]"
local lops = Make2.textOps(long, face, { hide = "front" })
local shown = 0
for _, sp in ipairs(lops[1].paras[1].spans) do shown = shown + #sp.t end
ok(lops[1].size <= 15 and shown < #long and lops[1].paras[1].spans[#lops[1].paras[1].spans].t:find("\u{2026}", 1, true),
    "passage: one too long for the card is cut short with an ellipsis")
local sops = Make2.textOps("Short", face, {})
ok(sops[1].size >= 38, "passage: a few words are set large")
local wops = Make2.textOps("Short", { x = 0, y = 0, w = 1200, h = 800 }, {})
ok(wops[1].size >= 2 * 38, "passage: the sizes grow with a wider card")

-- filling a card's empty side from a later selection
do
    local fnb = Make2.newDeck(600, 800)
    local _p1, i1 = Make2.addCard(fnb, { front_text = { text = "Who said it?" }, link = "abc" })
    local ff, fb = Deck.faces(fnb.w, fnb.h)
    ok(fnb.pages[i1].card.link == "abc" and not Deck.faceHasInk(fnb.pages[i1], fb), "fill: a one-sided card keeps its link")
    local pg, ix = Make2.addCard(fnb, { into = { link = "abc", side = "back" }, back_text = { text = "Orwell" } })
    ok(pg and ix == i1 and Deck.faceHasInk(pg, fb) and pg.card.link == nil, "fill: the answer goes on that card")
    local n0 = #fnb.pages
    local again, err = Make2.addCard(fnb, { into = { id = pg.id, side = "back" }, back_text = { text = "x" } })
    ok(again == nil and err == "filled" and #fnb.pages == n0, "fill: a side with ink is not written over")
    local gone, gerr = Make2.addCard(fnb, { into = { link = "nope", side = "front" }, front_text = { text = "x" } })
    ok(gone == nil and gerr == "gone", "fill: a card that is not there any more")
    local ink = { ops = { { kind = "ink", width = 3, alpha = 255, pts = { 10, 10, 60, 40, 120, 20 } } },
        box = { x0 = 10, y0 = 10, x1 = 120, y1 = 40 } }
    local _p2, i2 = Make2.addCard(fnb, { back_text = { text = "Big Brother" }, link = "q" })
    local qp = Make2.addCard(fnb, { into = { link = "q", side = "front" }, front = ink })
    ok(qp and Deck.faceHasInk(qp, ff) and #Deck.keysOf(qp, true) > 0, "fill: lassoed ink is a question")
    local _ = i2
end

print(string.format("cards: %d checks, %d failures", checks, failures))
os.exit(failures == 0 and 0 or 1)
