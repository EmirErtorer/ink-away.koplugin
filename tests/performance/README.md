# Performance tests

Scripts that time two versions of the plugin against each other
(`run.sh`, `bench.lua`), the newer features on their own (`features.lua`), each
pen (`pens.sh`, `pens.lua`), drawing as hatching fills a layered drawing
(`hatch.sh`, `hatch.lua`), a board as it grows (`board.lua`), and the results of past runs. Like the rest of `tests/`, none of this ships with the
plugin.

## Results, 5 December 2026: the board as it grows

`board.lua` builds boards of 18, 153, 306 and 603 cards (groups of a title and
eight cards tied in a row, each group also tied to the first card, so the first
card holds a string from every group) and times them on KOReader's real blitter
at a Paperwhite's size (1072x1448, grey), headless:

```bash
cd ~/koreader-emulator/koreader-emulator-*/koreader && ./luajit <repo>/tests/performance/board.lua <repo>
```

The emulator's window flip waits for its 60 Hz, which put every step at about
16.6 ms; the bench leaves the flip out, so the numbers are the board's own work.
Apple M3: expect ten times as long or more on an e-reader. Raw numbers are in
[`results/2026-12-05-board/`](results/2026-12-05-board/).

| Mac M3, 603 cards | Before | After |
|---|---|---|
| Open | 64 ms | 21 ms |
| Slide, a step | 23.8 ms | 6.1 ms |
| Drag a card with 67 strings, a step | 47.7 ms | 11.5 ms |
| Zoom, a step | 72 ms | 15 ms |

- **Long strings were drawn whole on every repaint.** A string is up to 48
  straight pieces, each stamped pixel by pixel, and a string across the board
  was stamped along its whole length even when a corner of it was all that
  showed. Now only the pieces that come near the part being drawn are stamped,
  and the twine's turns keep their places, so the pixels are the same (a check
  in `realbb/boardlib.lua` compares them on 40 random strings).
- **Where a string's word goes** was worked out for every string with a word on
  every repaint. Now it is only for strings whose box, widened by the word's
  size, meets the part being drawn.
- What is left grows with what shows: the bench's screen is on the card that
  every group ties to, so more cards means more strings on screen.
- A sheet of the whole board as one page (603 cards, 1.2 s) and the pages PDF
  (about 30 ms a page) run in the background with the progress dialog.

## Results, 2 December 2026: hatching on a layer (#97)

[#97](https://github.com/EmirErtorer/ink-away.koplugin/issues/97), Kobo Elipsa,
4.5.4: hatching on a drawing grew laggy until it was almost unusable, while a
blank page was fine. The reporter's video shows a drawing with four layers, the
second one active (two layers above it), and each short stroke showing about
two seconds late, filling in bit by bit.

`hatch.sh` (`hatch.lua`) draws on KOReader's real blitter, headless. The page is
like the reporter's: layers 1 to 4, outlines on 1, 3 and 4, and 0 to 4000 short
hatch strokes on layer 2. It times a stroke's start, each live sample (the
handler and the paint after it), the commit, what runs once the pen rests and a
save. For comparison it runs the same page with the active layer on top,
without layers, and as a notebook page. There are two pens (fineliner, and
pencil with pressure) and three screens (the Elipsa's 1404x1872 grey, Kindle
size grey, Kobo colour). Each version runs in its own process. 4.5.4 is the
reporter's version, "before" is main at 5b1166c, "after" is the fix. Apple M3:
expect ten times as long or more on an e-reader. Raw numbers are in
[`results/2026-12-02-hatch/`](results/2026-12-02-hatch/).

### What grew with the hatching

| Mac M3, Elipsa size, 4000 strokes | Layer under others | Top layer | No layers |
|---|---|---|---|
| Live sample, pencil | 0.08 ms | 0.08 ms | 0.07 ms |
| Commit, pencil | **9.6 ms** | 0.11 ms | 0.11 ms |
| Save | 56-64 ms | 54-64 ms | 49-61 ms |

- **Live samples do not grow.** At 0 or 4000 strokes, each costs the same.
- **The commit grows only on a layer with others above it.** With pencil it
  goes from 0.54 ms with no hatching to 9.6 ms at 4000 strokes, 87 times the top
  layer's 0.11 ms. The profiler puts 94% of the commit in one call: the lift
  draws the page again from its ops over the stroke's whole box
  (`layerStrokeEnd`, then `composeRegion`). That replays every op under the new
  stroke, about 70 hatch strokes each time in this page, at 0.2-0.3 ms per
  pencil stroke (its grain is the slow part, `raster.lua:discTex`). The denser
  the hatching, the more it replays. At ten times as long on the Elipsa, that is
  about 0.1 s of extra wait after every stroke at this density, more where it is
  denser, and the panel then catches up on the strokes drawn meanwhile.
- **The save grows faster than the hatching** (6.7 ms at 1000 strokes, 29 ms at
  2000, 56 ms at 4000). 64% of it is the file-size splitter added for #92
  (`project.lua`: `skipTable`, `cost`, `skipString`, `splitTable`). It runs
  only after 8 s without a change, or once a minute while drawing goes on, so
  it causes a pause now and then, not after every stroke. Left for later (see
  below).
- 4.5.4 and main measure the same, so nothing newer caused it.

### The cause and the fix

That redraw exists for one reason. While a stroke is drawn on a lower layer,
the pixels of the layers above are laid back over it as it goes, but only the
fully opaque ones. Ink up there that blends with what is under it (a
see-through pen such as the highlighter, marker or watercolour, a picture's
soft edge) cannot be laid back that way, so the lift drew the stroke's whole
box again from the ops to put it right.

Now the cache of what lies above also notes which 16 px tiles hold such
blending pixels. The lift draws the page again only where those tiles meet the
stroke, and not at all when none do. Ink Away draws see-through solid ink and
faded layers as opaque colours blended over white, so they never need it. Only
the see-through pens and pictures do, and only where they meet the stroke.

The lower layer now behaves exactly as the top layer and a drawing without
layers always have. `tests/realbb/layerlift.lua` (148 checks, grey and colour,
five pens) shows on the real blitter that away from the layers above, a lower
layer's stroke ends byte for byte as in a drawing without layers. Wherever the
page is drawn again, it equals a fresh compose. The only other pixels that
differ from a fresh compose are a few edge pixels of the new stroke itself:
live ink differs there from the saved stroke in every drawing until the page
is next drawn again, as it always has. The old full redraw happened to hide
those on a lower layer only. On the old code the test fails 50 of its checks.

It also fixes a gap: a layer above holding only see-through ink had no cover
and no redraw at all, so a stroke under it stayed on top of it until the page
was next drawn again. It is now drawn again there.

### Before and after

The commit on a layer under others, pencil (ms, median / p90):

| Screen | | 0 | 300 | 1000 | 2000 | 4000 |
|---|---|---|---|---|---|---|
| Elipsa size, grey | 4.5.4 | 0.56 / 0.86 | 0.63 / 0.75 | 0.64 / 3.35 | 0.80 / 10.4 | 10.4 / 10.9 |
| | before | 0.54 / 0.72 | 0.57 / 0.95 | 0.64 / 3.52 | 0.82 / 10.4 | 9.58 / 10.3 |
| | after | 0.12 / 0.29 | 0.11 / 0.17 | 0.11 / 0.14 | 0.13 / 0.15 | 0.12 / 0.17 |
| Kindle size, grey | 4.5.4 | 0.20 / 0.84 | 0.23 / 1.96 | 0.33 / 3.99 | 1.27 / 5.00 | 4.50 / 5.20 |
| | before | 0.17 / 0.76 | 0.22 / 2.20 | 0.24 / 3.56 | 1.23 / 4.82 | 4.40 / 5.14 |
| | after | 0.15 / 0.21 | 0.15 / 0.19 | 0.14 / 0.16 | 0.17 / 0.19 | 0.20 / 0.61 |
| Kobo colour | 4.5.4 | 0.20 / 1.11 | 0.21 / 1.34 | 0.27 / 2.91 | 0.34 / 4.37 | 2.89 / 3.80 |
| | before | 0.17 / 0.52 | 0.22 / 1.23 | 0.26 / 2.79 | 0.32 / 3.68 | 2.81 / 4.03 |
| | after | 0.03 / 0.35 | 0.03 / 0.25 | 0.03 / 0.06 | 0.03 / 0.07 | 0.05 / 0.07 |

The commit on a layer under others, fineliner (ms, median / p90):

| Screen | | 0 | 300 | 1000 | 2000 | 4000 |
|---|---|---|---|---|---|---|
| Elipsa size, grey | before | 0.28 / 0.57 | 0.27 / 0.40 | 0.19 / 0.58 | 0.23 / 0.60 | 0.60 / 0.97 |
| | after | 0.08 / 0.16 | 0.10 / 0.21 | 0.03 / 0.09 | 0.04 / 0.09 | 0.03 / 0.06 |
| Kindle size, grey | before | 0.30 / 0.79 | 0.23 / 0.70 | 0.32 / 0.65 | 0.24 / 0.70 | 0.64 / 0.89 |
| | after | 0.10 / 0.17 | 0.09 / 0.13 | 0.05 / 0.08 | 0.02 / 0.06 | 0.03 / 0.05 |
| Kobo colour | before | 0.24 / 0.72 | 0.22 / 0.47 | 0.24 / 0.54 | 0.24 / 0.55 | 0.52 / 0.72 |
| | after | 0.05 / 0.29 | 0.07 / 0.16 | 0.03 / 0.06 | 0.02 / 0.07 | 0.03 / 0.18 |

- **At 4000 pencil strokes the lift is 78 times faster at the Elipsa's size**
  (9.6 to 0.12 ms), and no longer grows with the hatching. The p90 falls from
  10.3 to 0.17 ms.
- **Unchanged:** live samples, the stroke start, the top layer, drawings
  without layers, notebooks and the save. Check this with the alternating runs
  below, not with the full table: in one long process per screen, JIT state
  moved a few numbers between runs. The Kindle-size pencil sample read 0.01 ms
  before and 0.11 ms after there, but 12-40 us for both in the alternating runs.
- **The first stroke after the layers above change** (when their cache is made)
  costs 0.5 ms more on the M3 (about 4.6 to 5.2 ms at the Elipsa's size): the
  tiles are noted in the same pass over the pixels.

Alternating runs, Kindle size (old / new, two rounds each, us, median):

| | old 1 | new 1 | old 2 | new 2 |
|---|---|---|---|---|
| Commit, pencil, layer under others, 4000 | 4965 | 110 | 4642 | 133 |
| Commit, pencil, top layer, 4000 | 73 | 76 | 78 | 51 |
| Live sample, pencil, layer under others, 4000 | 18 | 16 | 24 | 20 |
| Live sample, pencil, top layer, 4000 | 12 | 13 | 16 | 16 |

### Not checked, and left

- **Not on an Elipsa.** The Elipsa's own paths (its handwriting helper, the
  Sage/Elipsa lift refresh) do not depend on how much is drawn, so they are left
  out of the bench; the panel's own time is not measured.
- **The save** (above): the #92 splitter reads the serialised file a second
  time. Making it cheaper would change how files are written, so it was left out
  of this fix.

## Results, 8 October 2026: every pen

`pens.sh` (`pens.lua`) times each pen on KOReader's real blitter, headless, on a
grey Kindle-size screen, a Kobo-size colour screen and a grey Scribe-size one
(5 rounds; tables in [`results/2026-10-08-pens/`](results/2026-10-08-pens/)).
Apple M3: expect about ten times as long on a Paperwhite. A "page" is a dense
worst case: 150 strokes of that one pen (for the smudge, 150 smudges over 150
strokes of ink).

| Pen | Live sample (us) | Commit (ms) | Page, first (ms) | Page, again (ms) | Export (ms) |
|---|---|---|---|---|---|
| Fineliner | 4.2 / 4.6 / 4.5 | 0.1 | 2.3 / 3.0 / 3.4 | same | 2.8 / 3.1 / 4.9 |
| Ballpoint | 5.0 / 5.4 / 5.5 | 0.2-0.5 | 2.5 / 3.1 / 3.3 | same | 2.8 / 3.2 / 4.6 |
| Fountain | 6.4 / 6.5 / 6.1 | 0.3-0.5 | 3.7 / 4.1 / 4.7 | same | 4.2 / 4.2 / 5.9 |
| Calligraphy | 8.3 / 8.4 / 7.9 | 0.4-0.6 | 7.5 / 7.9 / 7.2 | same | 7.8 / 8.1 / 8.6 |
| Pencil | 27 / 28 / 34 | 1.6-2.2 | 30 / 35 / 51 | same | 29 / 34 / 50 |
| Acrylic (3.x) | 90 / 96 / 118 | 0.3-0.4 | 96 / 130 / 199 | same | 94 / 128 / 195 |
| Highlighter | 15 / 16 / 16 | 0.8-1.2 | 22 / 26 / 30 | 7.5 / 10 / 12 | 26 / 27 / 36 |
| Marker | 12 / 13 / 13 | 0.6-0.9 | 12 / 15 / 20 | 2.3 / 3.3 / 3.5 | 18 / 22 / 32 |
| Watercolor | 61 / 66 / 64 | 3.6-4.8 | 147 / 156 / 175 | 4.8 / 6.6 / 7.5 | 163 / 178 / 203 |
| Smudge | 37 / 39 / 46 | 0.1 | 84 / 114 / 139 | same | 96 / 111 / 159 |

- **The new writing pens cost what plain ink costs.** Ballpoint, Fountain and
  Calligraphy draw a live sample in 5-8 us, against Fineliner's 4-5 us.
- **Every new pen draws a live sample faster than Acrylic** (90-118 us), the
  slowest pen already shipped.
- **Highlighter, Marker and Watercolor** blend in KOReader's C code. Each
  stroke's mask is kept, so building a page again (an undo, a page turn back, a
  selection dropped) only blends: Watercolor goes from 147-175 ms the first time
  to 5-7.5 ms after.
- **Watercolor was 489 ms for its page at first.** Working out each pixel's
  strength from its distance to the stroke, once per segment, instead of
  stamping overlapping soft discs brought it to 147 ms.
- **The smudge cannot be kept** (it depends on everything under it), so a page
  full of smudges replays them each time: 84-139 ms for 150. Real pages hold a
  few.
- **The smudge mixes as paint does** (each channel as absorbance, through two
  lookup tables), so yellow into blue makes green instead of grey: 1.2 times
  the cost of mixing the screen's colours directly (101 to 121 ms for 150
  smudges over colour ink).
- **The first run showed the smudge export at 3.2 s.** That came from a
  surface whose buffer could be freed while in use; the surface now holds its
  buffer.

## Results, 4 October 2026: search, trash, selection, links, straightening

Two runs. `run.sh 00030d8 HEAD 4` compared the branch before these features
with after them, on the same four screen setups (tables in
[`results/2026-10-04/`](results/2026-10-04/)). `features.lua` timed the new
features themselves on a grey and a colour Kindle-size screen and a grey
Scribe-size one (8 rounds; text is not drawn, the stand-ins have no fonts).
Apple M3 again: expect about ten times as long on a Paperwhite.

### What the comparison found, and what was done

| | before | first try | now |
|---|---|---|---|
| Pen stroke start, colour | 101 us | 254–535 us | back to before |
| Shape assist commit | 0.5 ms | 3–6 ms | 0.4–0.6 ms |
| Lasso drag frame, landscape | 69 us | 961 us | 121 us |

- **Stroke starts.** Hold to straighten is on by default and needed the copy of
  the page shape assist takes at every stroke start (1.5 MB, 6 MB in colour).
  The swap after a hold now composes just the stroke's footprint again, which
  gives the same pixels (checked on the real blitter), so nothing is copied.
- **Shape assist.** Composing a big shape's footprint again cost more than
  restoring it from the copy, so with shape assist on the copy is kept, as
  before.
- **Landscape drags.** A lifted selection is drawn on a card that follows the
  finger; on a screen turned in software each frame was a turned per-pixel
  blit. The card is now kept in the screen's pixel order, so a frame is a row
  copy (byte-identical, checked).
- Unchanged everywhere else: drawing per point, erasers, page turns, notebook
  open and save, PDF and PNG export, library and overview.
- Slower by design: closing a lasso loop (+0.5–0.7 ms) opens the selection's
  menu; grabbing it draws the handles. Loading the plugin's code at first open
  is about 1.5 ms longer (61 modules instead of 52).

### The new features, grey / colour / Scribe size

| | grey | colour | Scribe |
|---|---|---|---|
| Full redraw of a dense page, for scale | 2.1 ms | 2.5 ms | 3.2 ms |
| Lasso 72 strokes and open the menu | 0.8 ms | 1.3 ms | 1.2 ms |
| Lift them (drag start) | 0.9 ms | 2.0 ms | 1.6 ms |
| A drag frame (card) | 47 us | 183 us | 123 us |
| Drop (compose the two boxes again) | 1.5 ms | 2.0 ms | 1.7 ms |
| A resize frame (the card scaled) | 1.3 ms | 2.7 ms | 3.5 ms |
| A turn frame (the frame only) | 68 us | 162 us | 153 us |
| Colour, size, flip, a quarter turn, delete | 1.8–2.3 ms | 2.3–3.1 ms | 2.2–3.2 ms |
| Duplicate | 3.5 ms | 4.0 ms | 4.6 ms |
| A picture: lift / drop (full page, pictures feed the eraser) | 2.7 / 2.8 ms | 4.7 / 4.3 ms | 5.6 / 5.4 ms |
| Straightening a held stroke | 0.4 ms | 0.8 ms | 0.8 ms |
| Paint with 40 links on the page (none: 35 us) | 91 us | 227 us | 354 us |
| Contents page for 40 titled pages | 0.7 ms | 1.9 ms | 1.2 ms |
| Search 30 notebooks of 40 pages, names, first / cached | 1.6 / 0.5 ms | 1.8 / 0.5 ms | 2.2 / 0.7 ms |
| Same, inside pages, first / cached | 40 / 1.3 ms | 43 / 1.4 ms | 43 / 1.6 ms |
| Trash a 40-page notebook / put it back | 0.4 / 0.3 ms | 0.4 / 0.3 ms | 0.4 / 0.4 ms |
| Trash a page / put it back into its file | 0.3 / 2.4 ms | 0.3 / 2.4 ms | 0.3 / 2.5 ms |

A resize frame is the heaviest, but the screen takes one at most about six
times a second while dragging. The first search inside pages of a big library
reads every file once (about half a second on a reader, behind its progress
bar); after that only changed files are read again.

### Real widgets (emulator, 600x800), opening each new sheet

Selection menu 2.3 ms (2.5 in colour), its colour panel 1.1 ms (2.0), link
chooser 4.0 ms (4.7), page menu 2.7 ms (3.1), search results 4.8 ms (4.1),
trash 5.1 ms (6.2): the same range as the older sheets.

## Results, 3 October 2026: main vs notebook-library

Compared `main` at `cf9949f` (the modular refactor) with `notebook-library` at
`997ed2b` (autosave, library, folders, overview tabs, unified export). The full
tables are in [`results/2026-10-03/`](results/2026-10-03/).

All times are from an Apple M3 running the KOReader emulator build. An e-reader
is several times slower, often around ten times for Lua code. Read the
percentages, not the milliseconds, when thinking about a device.

### How it was measured

- **Headless** (`bench.lua`): KOReader's real blitter and the real plugin, with
  the test stand-ins for KOReader's widgets. Four screen setups: Kindle size
  grey portrait, grey landscape, colour, and Scribe size (1860x2480). Ten rounds
  each, old and new back to back with the order swapped every round. A second
  pass used a 120-page notebook. A third used LuaJIT's default settings to count
  how often compiled code gets thrown away.
- **Real widgets** (`emulator/perfemu.lua`): the full emulator with KOReader's
  own dialogs and menus, grey and colour, five rounds each.
- A change only counts when its 95% confidence interval is clear of ±5% in at
  least three of the four screen setups. With a few hundred metrics, some
  single-setup results will look like changes and are not.

### Unchanged

Drawing (pen, pencil, colour, translucent, symmetry, raw finger input, eraser),
shapes, lasso, images, fill, zoom and pan, undo and redo, tool switching, page
turns, adding pages, reading a notebook file, opening a notebook, and reopening
Ink Away straight into one. Both versions also ask the e-ink screen for the same
refreshes: a stroke is 123 small updates covering 7% of the screen, with no
flashing.

| Kindle size, grey | old | new |
|---|---|---|
| Pen, per point | 2.6 µs | 2.8 µs |
| Undo | 13.2 ms | 13.4 ms |
| Page turn, 40-page notebook | 2.13 ms | 2.15 ms |
| Open a 40-page notebook | 8.7 ms | 8.5 ms |
| PDF export, per page | 5.40 ms | 5.48 ms |

### Faster

| | old | new |
|---|---|---|
| Save after an edit, 40 pages | 3.33 ms | 0.44 ms (−87%) |
| Save after an edit, 120 pages | 10.6 ms | 0.76 ms (−93%) |
| Close with a 120-page notebook open | 11.4 ms | 0.8 ms |
| Page thumbnails of a 40-page notebook (page grid → overview) | 33 ms | 21 ms (−35%) |
| Same, Scribe size | 76 ms | 50 ms |
| Settings sheet, real widgets, grey / colour | 9.4 / 7.9 ms | 7.5 / 6.3 ms |

The new save rewrites only the page that changed into the file's text, then
writes through a temporary file and syncs it to disk. The old version writes
its whole session file without syncing, and by default only on exit.

### Slower

| | old | new | Why |
|---|---|---|---|
| Loading the plugin's code at first open | 9.2 ms | 11.2 ms | 50 modules instead of 41 |
| First save of a notebook | 3.7 ms | 4.3 ms | Adds it to its folder's order and syncs to disk |
| Starting a notebook, real widgets, grey | 9.8 ms | 11.9 ms | Saves the open drawing first |
| PNG of a notebook page | 22.7 ms | 26.7 ms | Paper and ruling are now included by default. With the old settings it takes 22.6 ms. |
| Eraser sheet, real widgets, grey | 1.8 ms | 2.3 ms | Has the new "Erase whole strokes" row |
| Grid sheet, real widgets, grey | 2.4 ms | 2.8 ms | |

### New features (no old equivalent)

Kindle size unless noted. "Cold" means no cached thumbnails yet.

| | |
|---|---|
| Library, first open, 8 to 9 thumbnails drawn from their files | 44–58 ms (Scribe size 137 ms) |
| Library, reopened with cached thumbnails | 3–4.5 ms |
| Library, into a folder, cold | 40 ms |
| Overview with 18 tabs | 21 ms (36 ms with real widgets) |
| Overview, switch to another notebook | 31 ms cold, 2.3 ms after |
| Overview, into a subfolder | 31 ms cold, 2 ms after. Going up: 0.3 ms |
| Telling notebooks from drawings in a folder of 24 files | 0.4 ms |
| Folder PDF, 38 pages over two subfolders | 219 ms, 5.8 ms per page |
| Lasso copy / paste | 0.3 ms / 5 ms |
| Save page as template / new page from template | 0.5 ms / 2.3 ms |
| File sheet, real widgets | 6.5 ms first, about 3 ms after |
| Paper chooser, real widgets | 4.9 ms first, 2.6 ms after |
| Export sheet, real widgets | 2.8 ms first, 2.4 ms after |

### Memory and disk

- Lua heap is 0.2 MB higher at open and 0.4–0.5 MB higher with a big notebook
  open. Most of that is the per-page save cache, which holds about as much as
  the notebook file.
- Whole process, while open: the library adds about 2.4 MB, mostly the visible
  thumbnails, and the overview about 0.2 MB. On the 40-page notebook the old
  page grid added about 4 MB and the new overview about 1.8 MB. Nothing extra
  stays behind after closing. See `memory.txt`.
- Notebook files are 0.4% bigger (page ids and dates). Exported PDFs are the
  same size.
- Every autosave writes the whole file: 321 KB for 40 pages, 974 KB for 120.
  Autosave runs at most once per 8 seconds of idle after a change, and at least
  once a minute during non-stop writing. Steady writing in a 40 to 120-page
  notebook comes to roughly 20–60 MB written per hour.

### To check on a device

1. **Autosave pauses on big notebooks.** Each save syncs a file of up to about
   1 MB to flash. This takes under a millisecond on the Mac, but a slow eMMC
   could make it noticeable when a stroke starts during a save.
2. **LuaJIT flushes.** The new version compiles about 5–20% more traces while
   drawing. With LuaJIT's default limits it flushed its compiled code two to six
   times as often on the Mac (`jit-flushes.txt`), though median timings stayed the same.
   KOReader leaves those limits at their defaults, so long sessions might show
   it as occasional short stalls.
3. **First library open.** 44–58 ms here could be half a second or more on a
   Kindle. After that the thumbnails are cached.

### Notes on the method

- The first trial runs showed PDF export at 9 ms per page against 5 ms. That
  was LuaJIT throwing away its machine code: macOS on arm64 fails to place it
  at random. The tuned JIT settings (`sizemcode`, `maxmcode`, `maxtrace`) avoid
  this, and both versions then export at about 5.4 ms per page.
- The old version's `newNotebook()` asks before starting, so `bench.lua` calls
  `startNotebook()` on it, with the same paper the new version uses by default.
- The emulator window waits for the Mac's display refresh on every update,
  which rounds each timing up to 16.6 ms. `perfemu.lua` skips that step. On a
  device it would be the e-ink refresh, which is hardware time and the same for
  both versions.
- The colour pen sheet can't be built with the test stand-in widgets, in either
  version. Only the real-widget run covers it.
- A few short memory runs overlapped the real-widget run, which may add a
  little noise to one or two of its rounds.
- The real-widget run's colour profile was not really colour for the plugin.
  The run script set `INKAWAY_FORCE_MONO=0`, and the plugin treats the
  variable being set at all as a grey screen. So both profiles ran the plugin
  in grey mode, the second on a colour framebuffer. `emulator/run.sh` now
  leaves the variable out for colour. The headless colour setup was not
  affected.

## Results, 3 October 2026: e-ink refreshes

What each action asks the e-ink panel to do, measured in the emulator by hooking
the panel's refresh calls (so after KOReader merges requests), on main, on the
branch before this round (`cce10a2`) and after it (`4dcea86`). The full table is
[`results/2026-10-03-refresh/refresh.md`](results/2026-10-03-refresh/refresh.md).
On a device the flashes matter most: about half a second to a second each on
grey, and a second or two on colour, where Kobo's controller makes the reader
wait for it to finish.

Unchanged and already following the rules from earlier work: tool switches,
undo and redo, page turns (a cleaning flash every sixth on grey, none on
colour), and the sheets on grey (a flash over the sheet as it opens over ink,
plain refreshes for everything inside it and for closing).

What changed:

| | before | after |
|---|---|---|
| Library or overview, page of thumbnails turned | flash | no flash |
| Library or overview closed | flash | no flash |
| Library opened from the overview | flash | no flash |
| Library or overview opened on colour | flash | no flash |
| Any sheet opened on colour | flash | no flash |
| Opening Ink Away on the library | two flashes on grey | one |
| Overview opened again, same notebook | 47 ms | 3 ms |
| Overview star filter turned off | 48 ms | 3 ms |

So a visit to the overview (open, turn a page, close) went from three flashes
to one on grey and to none on colour, and browsing the library to a document
from four to two on grey and one on colour.

Kept as they were, on purpose:

- Opening the library or overview over the drawing still flashes on grey, as a
  sheet does: without it the ink shows faintly through.
- Opening a document flashes (a page-wide content swap, as in 3.2.0).
- The brush maker still flashes as it closes (older, rarely used).

The emulator does not show ghosting, so whether the plain refreshes on page
turns and closing leave visible traces is for a device to tell.

## Running it

Both scripts need the KOReader emulator built, as described in
`tests/README.md`.

Headless, about 10 minutes for 10 rounds:

    tests/performance/run.sh main HEAD 10
    python3 tests/performance/analyze.py A tests/performance/out/main
    python3 tests/performance/analyze.py A tests/performance/out/big
    python3 tests/performance/analyze.py S tests/performance/out/main '^io\.'

`S` prints one line per screen setup for the metrics that match. Both refs are
exported with `git archive`, so uncommitted changes are not included.

Real widgets, about 15 minutes for 5 rounds:

    tests/performance/emulator/compare.sh main HEAD 5
    python3 tests/performance/analyze.py B tests/performance/out/emulator

This replaces the emulator's copy of the plugin while it runs and installs the
checkout again at the end. Each run uses a throwaway KOReader home with a small
driver plugin (`emulator/drive.koplugin`), so your emulator settings are not
touched.

The e-ink refresh audit, about 15 minutes for 3 rounds of three versions:

    tests/performance/emulator/refresh.sh 3 main=main before=cce10a2 after=HEAD
    python3 tests/performance/refresh_compare.py tests/performance/out/refresh main before after

Metric names in the results:

- `*.move`, `*.down`, `*.commit`: one input event plus the paint that follows it.
- `sheet.<name>.open_first` / `.open`: building a sheet, the first time and
  later. With real widgets this includes painting it.
- `io.*`: notebook files.
- `lib.*` / `ov.*`: the library and overview.
- `mem.*`: Lua heap in KB.
- `refresh.*`: e-ink refresh requests. `area` is the share of the screen
  covered (2.0 means two full screens); `flashes` counts full or flashing
  refreshes.
