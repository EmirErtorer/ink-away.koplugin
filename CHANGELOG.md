# Changelog

All notable changes to Ink Away are listed here, newest first. Versions follow
[Semantic Versioning](https://semver.org), and the format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/). Each version's download
is on its [GitHub release](https://github.com/EmirErtorer/ink-away.koplugin/releases);
versions marked *Prerelease* were test builds.

## [Unreleased]

## [4.9.0] - 2027-01-01

Four new themes, a backup copy of every notebook, handwritten notes in a small window beside their highlight, a richer annotations browser, looking up words while annotating, and a pen that keeps up in books again.

### Added

- Themes: Theme, the first tab of Settings (and a row of its own in a book's settings),
  chooses how all of Ink Away looks, in the toolbars, menus, library, notebooks,
  annotations, flashcards, Board and keyboard. Your pages and exports never change.
  - Classic is the look it has.
  - Cyber is a cyberpunk one in the style of the CyberUI plugin, with seven colour
    schemes (Neon by default) or two colours of your own, dark or light.
  - Solar is an Art Nouveau garden in the style of the SolarUI plugin: flowers by the
    titles, vines, leaf-shaped buttons and arched folders, in four colour schemes or two
    colours of your own. Black and white, on by itself on a grey screen, draws
    everything in pure ink and paper: clearer, less ghosting and half the memory.
  - Comic is a printed comic book: lettered titles, ink outlines with hard shadows,
    dots of screentone, bursts, and folders that are comic covers. It has six colour
    schemes (Pop by default, and Manga, all ink and paper, on a grey screen) or two
    colours of your own, light or dark.
  - KOReader uses KOReader's own menus, windows and lists everywhere, for slower readers
    and for one look across the whole reader. The library is a plain list, with small
    covers when Show covers is on.
- A handwritten note on a highlight is written in a small window right beside it,
  the page still in sight: a pen, the eraser, undo and the highlight's menu. A tap
  outside closes it, a tap on the highlight opens it again. Hold the grip along
  its edge, then drag, to make it taller, or a corner of it to change its width too,
  and every note opens in that size. Open as full page gives it a page in the book's
  notes, and Small window there brings it back. Write a note after highlighting (off
  by default, in the book's settings and the Ink Away menu) opens it under every new
  highlight (#135).
- The annotations browser shows the handwritten note on a highlight in its own
  ink, under the passage. With a note keeps only the highlights that have one, typed
  or handwritten (#136).
- A tap on a card in the annotations browser shows the annotation up close: a
  highlight with the words around it, its whole note, and buttons to go there, open
  the note, copy it or delete the ink. Closing it leaves you in the browser; a tap on
  the page number goes straight there. The browser's View button also has a larger
  text size and a list, one annotation a row (#136).
- The annotations browser keeps colours in dark and in KOReader's night mode: ink
  and highlights show in their own colour (a very dark ink a little lighter, so it
  reads on black), and pictures and book covers are no longer negatives. Highlights
  there have the full colour they have in the book.
- The annotations browser sorts by time: Book order, Newest first or Oldest first,
  beside the filters, the days as headings. A long press on More or Prev goes to the
  last or the first page.
- A long press looks up words while annotating a book: hold a finger on a word and
  the dictionary opens over the ink, or drag over more words for the reader's menu
  (highlight, note, translate, Wikipedia...), whatever opens there when reading. The
  pen keeps writing; where the finger draws, it works with the lasso. Long press looks up
  words, in the book's settings and the Ink Away menu, turns it off.

### Changed

- The book's settings (Book ink) fit the screen without scrolling: what highlighting
  and a long press do has a sheet of its own, and the rest are short rows.

### Fixed

- A notebook, drawing or board could be lost: when the reader ran out of space, or
  restarted in the middle of a save, an empty file could take the good one's place
  ("Could not open that file. empty"). A save now takes its place only once all of it
  is on the disk, and one that fails says so and leaves the file as it was.
- Notebooks, drawings and boards keep an earlier save beside them (Name.inkaway.old),
  as ink in books has. A damaged one opens from it by itself. Settings, Files turns
  the copies off, which frees their space, and a full reader gives one up when a
  save would not fit otherwise. Cloud sync does not send them.
- An empty notebook is never sent to the cloud over a good one.
- A power cut at any point of a save, or while a damaged notebook is being put back,
  leaves one that opens.
- Cloud sync no longer takes a notebook that is being saved for a deleted one, and an
  emptied notebook with no copy left comes back from the cloud.
- Leaving a notebook that could not be saved (a full reader) says so and stays, once,
  in place of dropping the latest changes.
- A very long name is cut to a length that saves.
- Writing in a book is as quick as in 4.7.0 again. Since 4.7.1 every stroke sorted
  all the ink on the page for the annotations browser, longer with each one, so the
  pen lagged and froze on a page with a lot of ink. That is done after you leave
  annotation mode.
- A book's annotations written after the annotations browser was opened are in it
  the next time too, and saving no longer slows down once it has been opened.
- Kindle Scribe and reMarkable: Ink Away gives the pen back to KOReader completely when
  it closes, as before 4.7.1.
- Kobo: a pen whose side button KOReader still took for held kept highlighting (or
  erasing) even after Ink Away was closed and opened again. Opening it lets the
  button go.
- Handwritten note opens the note at once when KOReader is set to ask for the style
  of every highlight: the list of styles came first. The highlight gets KOReader's
  default style.
- The eraser's settings fit the screen in languages with long names, such as Russian.
- Erasing in a notebook could fall behind the pen on a large screen such as the
  Kindle Scribe's, while the same grid in a drawing erased smoothly: each time the
  eraser left the glass, even for a moment, the whole page was scaled again. Only
  the erased pieces are scaled, exactly as they are in the whole page.
- With SimpleUI or ZenOS showing a wallpaper, the active tool's button was a blank
  white square on black. It shows its icon.
- Pen pressure on a PocketBook InkPad One uses the pen's own range from the first
  stroke, where the system doesn't tell it. It needs a KOReader that passes the
  pen's pressure on (#134).
- The colour behind highlighted typed text keeps its hue in KOReader's night mode.

## [4.8.0] - 2026-12-25

Every annotation of a book in one place (the annotations browser), your page live on a computer with video and timelapse, writing on the book while its notes are beside it, another document beside the book, Bluetooth page turners, sync to your own WebDAV server or a git repository, larger pages and dashed lines, and fixes for books whose annotations wouldn't load, ink too big on another reader, Dropbox on Android, a freeze on Kobo and the Scribe's eraser.

### Added

- Annotations: everything written, drawn and stuck on a book's pages, as cards
  that show the ink itself, grouped by chapter. Strokes close together are one
  annotation (a circled word and its note, a Post-it with the writing on it).
  Find them by kind (handwriting, highlighter, Post-its, stickers, pictures,
  text), by pen colour, or by searching the book's words they sit on; tap one to
  go there, where it is outlined for a moment, or hold it to delete it. Outside
  a book it opens on Books: every annotated book with its cover, title and
  count, each opening its own annotations; All annotations shows every card on
  the reader. Covers come from KOReader's cover browser when it has them, else
  one small copy is kept, taken while the book is open.
  Open it from "This book's annotations" in the reader's Ink Away menu, a
  gesture, a long press on a book in the file browser, or Book annotations in
  the library's menu. Previews are ink only by default; "Ink over the book"
  shows the page under each one, for a small picture saved with it. The list
  reads a small index kept beside the book's ink, so it opens at once; ink from
  older versions is listed the first time its book is opened. Asked for on
  Reddit.
  A Highlights tab lists KOReader's highlights from every book as their
  passages, in their colours, with Copy for a whole passage; tap one to go
  there. The browser is also in Ink Away's quick menu, in a book and in the
  file browser.
- Live on a computer (#123): show the page you are drawing on a computer on
  the same Wi-Fi, for a video call, a class or a recording. Open it from File
  or Export and scan the code or type the address into the computer's
  browser. Each stroke shows once the pen lifts, so drawing stays as quick as
  ever; turn on "Show strokes as you draw" to see a stroke grow as you draw it.
  The computer follows page turns, larger pages and the screen turning between
  portrait and landscape. Its page can download the page as a PNG, record the
  drawing as a video (with pause) and save a timelapse of the whole session.
  A dot on the File button shows while it is on. It stops when Ink Away
  closes, when the reader sleeps, when Wi-Fi goes off, or after 15 minutes
  with nobody watching. Notebooks and drawings only for now. Asked for by
  THEbROCKoli.
- Write and highlight on the book itself while its notes are beside it in split
  screen. The new pen-on-page button in the notes' toolbar opens annotation mode
  on the book's part only, with the notes still showing. Its toolbar takes the
  notes' toolbar's place while you write, and its notes button brings theirs back. Only one side takes the pen at a time, so palm rejection is the
  same as anywhere else, and a hand on the notes meanwhile does nothing.
  Asked for on Reddit.
- Another document beside the book in split screen, like a second reader: any
  file KOReader opens (EPUB, PDF, DjVu, CBZ, FB2, TXT, HTML and more), or
  another place in the book you are reading. Choose Document or Both under
  "Next to the book" in the split screen settings, or pick "Split screen: a
  document beside the book" in KOReader's Ink Away menu.
  Both shows the document and your notes together, a quarter of the screen
  each. The document turns on its own (tap its right side or swipe, or use the
  arrows on its strip), and its menu goes to a page, fits a page whole or by
  width, changes the letter size, or opens another document. Split screen opens
  again as you left it, at the same place in the document. Asked for on Reddit.
- With a document and notes beside the book, the toolbar can run along the
  divider across the whole screen (Split screen settings, Toolbar position:
  Across the screen).
  Writing on the book then puts the book's toolbar in its place, so there is
  still only one toolbar.
- Page turners (#132): a Bluetooth page turner, a keyboard or a camera remote turns
  Ink Away's pages on any reader, also one connected after Ink Away opens. The page
  keys, arrow keys and volume keys turn pages, and so does KOReader's "Turn pages"
  action, which Bluetooth plugins for Kobo and the Hotkeys plugin use. They do what
  the page turn buttons do in Gestures and pen buttons, where the arrow keys and
  volume keys can be turned off and volume up made the next page. Requested by
  Justine-May.
- Cloud sync to your own WebDAV server: Nextcloud, ownCloud, a NAS or any
  WebDAV server (#113). Connect with the server's address, a user name and a
  password (an app password where the server has them), typed on the reader or
  on your phone through a page the reader shows as a QR code. Notebooks go into
  an "Ink Away" folder there.
- Cloud sync to a git repository on GitHub, Codeberg or another Gitea or
  Forgejo server (#110). Connect with the repository's address and an access
  token. Each notebook sent is a commit, so the repository's history keeps
  every version, and "Earlier versions" brings one back.
- Notebook pages larger than the screen: 1, 1.5, 2 or 3 times as wide and as
  tall, for a drawing that needs more room than one screen. Set it for the
  whole notebook in Settings > Page, or for one page with Size in the page
  menu, as paper is. A larger page is shown whole and zoomed into; thumbnails
  and exported pages take each page's own size. Not for a notebook on an
  imported PDF nor a deck of cards. Drawings can be larger too, in the same
  rows of Settings > Page, layers and all. A page is at most six screens
  (3 × 2 or 2 × 3), so 3 × 3 is not offered once the other side is 3.
- Dashed, dotted and dash-dot outlines for shapes: lines, arrows, curves and
  the outlines of closed shapes. Pick one in the Shapes sheet from samples
  drawn as the shape will have them, or with Outline in the selection's menu
  for shapes already drawn.
- On to the next page from a notebook's last page (a two-finger swipe or a page
  turn button) adds a new page on the same paper, as on a Kindle Scribe. A blank
  last page adds none, so a repeated swipe leaves no trail of empty pages. Add a
  page is also an action in Gestures and pen buttons (#117).
- Highlighting goes forward and back as a Kobo's pen selects (#114): a
  highlight runs from the word the stroke began on to the word the pen is on
  now, so going back over words takes them off again, over a page turn too.
  Highlighting with the pen's button now shows the underline while you draw.
- Moving a highlight's start or end turns its sheet into a narrow bar on the
  other half of the screen, so the words it takes or leaves stay in sight
  (#114).
- The highlighter keeps the last colour picked for a highlight (#114): the
  next highlight is in it, with the pen's button too.
- Underline the words while highlighting, a setting in the annotation mode's
  settings, Ink Away's settings and KOReader's Ink Away menu. Turned off, a
  highlight simply appears when the pen lifts, as before 4.6.
- Make a card straight from a copied part of the screen. The sheet that confirms
  the selection now has "Make card" and "Cover-up card" beside "Copy", so a
  diagram or a passage goes into a deck without copying it, opening a notebook,
  pasting it there and choosing what to make of it.
- Groups of hidden parts on a cover card. Hold a part to put it in a group:
  parts that share a group are hidden and shown together and count as one
  question, so a diagram whose parts belong together is asked as a whole. The
  parts of a group are numbered alike, and "Join into 1 question" puts every
  part in one group in a tap. A part moved to another group follows what that
  group knows. Parts drawn before this keep a question each, and a card made
  then keeps the progress it had.
- Write first on cover-up cards too: the picture moves to the top half and
  the pad takes the bottom, and what you wrote stays under the picture after
  Show answer.
- To back, in the selection's menu beside To front: what is selected goes under
  everything else on its layer, in its own order. It stops above an eraser or
  smudge stroke that crosses it, which would otherwise rub part of it out.
- Edit and Format in the selection's menu for a text box picked alone with the
  lasso: Edit opens it to type in, Format opens it with all of it selected and
  the format menu up. The lasso comes back when the box is closed.
- Stickers in the notes' toolbar beside the book.

### Changed

- Tapping a highlight now opens a small bar away from it instead of a large
  sheet over the page: its colour (tap for all colours, the wheel and labels),
  Handwritten note, Remove highlight, and its start and end a word at a time.
- The split screen settings say plainly what each choice does: what is next
  to the book, where the book is (top, left or right), where the toolbar is,
  and the notes' notebook, page orientation and zoom buttons.
- A book shown two pages side by side (Ink Away's two pages or the MuPDF two
  pages plugin) shows one page while something is beside it in split screen,
  and two again after. Its choice is kept, also if the book is closed while the
  screen is split. Asked for on Reddit.
- Split screen comes back after the screen is turned.
- The Zoom and Pan buttons get smaller in a small area, as they already did
  in split screen's notes.
- Close in the library leaves Ink Away, and Flashcards opened from a book
  closes back to the book.
- A deck of flashcards opens at once and its card pictures fill in after,
  and writing on a card's pad redraws only where the pen moved, so it keeps
  up on larger screens.
- An icon pack can now change Ink Away's icon in KOReader's top menu bar. Ink
  Away wrote its own icon back on every start; a pack's `ink_away.svg` (or
  `ink_away.png`) in KOReader's icons folder is now used instead, and Ink Away's
  own icon stays the fallback.

### Fixed

- A book with a great deal of ink and room made in its text could be saved as a
  file that would not load, and then opened with no annotations (#129). Books
  this happened to get their annotations back when opened: the files set aside
  as `inkaway.lua.unreadable` are repaired and read, and kept as
  `inkaway.lua.recovered`.
- Annotations that cannot be read are no longer dropped quietly: a message says
  where the copy of the file is, and the book's pictures are kept.
- Ink on a book keeps its size against the text on another reader (#133). Ink
  written on a big screen, such as a Kindle Scribe's, came out up to three times
  too big on a smaller one, such as a Kindle 10's, and covered the lines around
  it. Ink now keeps the size of the screen it was written on and is scaled to the
  text of the reader showing it. Ink written before this keeps its old size.
  Reported by treespringace.
- Cloud sync on Android (#131): a sync that had to wait and try again, or that
  renewed its sign-in, could end with IA-S503, "the sync process ended without a
  word". It now waits and saves the sign-in without starting another program,
  which Android does not survive in a background process. If that process still
  ends early, a sync you started is done in KOReader itself, and the sync log
  says how far it had come. Reported by thomas-selig.
- KOReader froze opening Ink Away's quick menu on a Kobo Libra Colour, and on
  any screen where a button's icon was drawn under 16 pixels (#122). A swipe
  down from the top opens KOReader's menu again, in the right edge's corner
  too. Reported by gytwo.
- The eraser on a Kindle Scribe fell far behind the pen in notebooks and
  flashcards, and often took several passes to erase: over the ruling each
  point asked for a grey screen update, and the panel waited on every one.
  It now erases with the fast update, as on the pen Kobos, and the lines show
  again as the pen lifts. A blank drawing was never affected. The same goes
  for every reader with a pen and a grey screen, the reMarkable too.
- A slow highlighter stroke broke into pieces, with gaps between words and the
  same word highlighted twice: a pen moved slowly and lightly can leave the
  glass for a frame or two, and each piece became a highlight of its own. A
  highlighter stroke now goes on when the pen comes back near where it left,
  in the annotation mode and with the pen's button. The highlight at the lift
  also reuses the words the underline already found, so it shows sooner.
- Highlighting over a page turn with the pen's button held (#109): the same
  touch now goes on over the new page and the highlight ends where the pen
  lifts, as it already did in the annotation mode.
- With "Underline the words while highlighting" off, a highlight made with
  the pen's button showed only in pieces until the page was drawn again (#109).
- Ink moved with the lasso onto a place erased earlier came out erased there
  too (#115). Moved ink now keeps what showed and stays whole where it lands.
- A stroke is no longer doubled when two copies of a book's annotations are
  combined (cloud sync, a moved book).
- A loop drawn round something inside a larger shape (a label in a box) picked
  the shape too, and a tap on a text box over a shape picked the shape when it
  was the one below. The loop now takes what it goes round, and a tap the one
  on top.
- A cover-up card's box was lost when a quick pen drag was taken for a swipe.
  The box is now finished where the drag last was.
- "Add to a card" opened an empty sheet with no way on when every card had
  both sides, and a card whose missing side had been filled was still
  offered.
- A crash tapping the back arrow in a library grid right after going back to the
  top folder: the arrow was gone but still answered taps until the next paint.
  Reported by gytwo.
- KOReader could close when a text box being moved or resized was closed by
  another touch before the finger lifted.
- On KOReader 2026.07 and older releases, a tapped highlight's colour sheet had
  no colour wheel, and a colour of your own could not be put on a highlight.
  Your own colours now work there too.
- Opening Updates checked online even with "Check once a day" turned off. With
  it off, Ink Away now goes online only when you tap Check now (#111).
- The annotations browser opened on a book with older ink held KOReader for a
  minute or more while it found the book's annotations, so taps (Close too)
  waited: it grouped every page at once. It now does a page at a time and
  answers taps in between.
- Icons in the notes' toolbar turned to noise after annotation mode was closed
  over them: closing one Ink Away view freed the coloured icons another still
  showed.

- Kindle Scribe: a selection dragged across other ink left marks on it until
  something else redrew that part of the page. They are now cleared when the
  selection is dropped.

## [4.7.0] - 2026-12-05

Handwritten flashcards with spaced repetition, the Board (a pinboard beside your book), stickers on the board, sharp ink when zoomed in, notes on the left in split screen, the Gel pen, a trash you can turn off, a new Guide, and fixes for Android flashing, see-through highlighter lines and highlight colours.

### Added

- Flashcards: handwritten cards to learn by heart, each asked again just before
  you would forget it (the FSRS schedule Anki uses). Make a card by lassoing
  writing and choosing Make card (then lasso its answer, or write it later), by
  lassoing a diagram and choosing Cover-up card to hide its labels one at a
  time, by writing straight into a deck on flashcard paper, from a book's
  selection menu (Flashcard: the passage as the question, as the answer, or
  with words hidden), or from a card on the Board. A card made with one side
  can get the other from anything selected later: the next card menu offers
  Answer to (or Question for) that card, and Add to a card lists every card
  still missing a side. The Flashcards folder holds decks only, and starts with
  a Review and study tile. Cards opens from the library (its Cards button), an
  open deck's page bar, the quick menu, a book's Ink Away menu or a gesture: today's
  reviews, a streak, decks as stacks in their own colour or the theme colour,
  grouped by folder, and each deck's cards, numbers and week ahead. Review
  shows each card as a ticket with its answer face down, with Write first to
  answer by hand before looking, undo, and Study ahead. Decks are notebooks, so
  they sync, move and go to the trash like any other, and a card leads back to
  the page, passage or board it came from.
- The Board: a pinboard for a book, beside it in split screen or over the whole
  screen. Pin a passage from the book's selection menu (Add to board), add
  sticky notes, typed notes, titles and pictures, write anywhere, and tie cards
  together with string, with a word on it if you like. Pinned passages show a
  pin in the book's margin; a tap peeks at the card, and a card leads back to
  its page. Export a board as PDF pages, one large page or a picture. Boards
  live in the library next to notebooks, and a board can be made without a book.
- Stickers on the Board: Add (on the Board's toolbar) has Stickers, with the
  whole sticker sheet, your own stickers (Mine) included. A built-in sticker
  goes on as ink, to move, size and recolour; one of yours lies on the board as
  it is, with no frame, and takes a pin when a string is tied to it. New cards
  and stickers are put clear of the stickers already there.
- Sharp ink when zoomed in (#44), in Settings, Screen, off by default. Zoomed
  in, the ink is drawn again at that size once the page stops moving, so lines,
  shapes and text stay smooth instead of showing their pixels. Nothing saved
  changes, so older notes get sharper too. Pens keep their look: Pencil and the
  textured brushes keep their own grain. The paper, its ruling, PDF pages,
  pictures and paint bucket fills are still scaled as before, and a page with a
  smudge, or a see-through pen drawn with symmetry, stays scaled. It works the
  processor harder, so it is left off for older readers to choose.
- The trash can be turned off (#104): "Keep deleted things in the trash" in the
  trash (Library, its menu, Trash). When it is off, what you delete is gone at
  once, and the question before deleting says it can't be brought back. It is on
  by default, as before.
- Notes on the left of the book in split screen, for left-handed writers, whose
  arm otherwise lies over the book while writing. In the split screen settings,
  Side by side now has "Notes side": Left or Right. With the notes on the left
  the book is laid out in the right part; its taps, page turns, word selection
  and footer work there as they do on the left. The Board beside a book has the
  same choice, "Board side". Reported on Reddit.
- Gel pen (Pens, Write): a fine pen with smooth, anti-aliased edges, for small
  handwriting that looks stepped with the other pens. It draws live as a solid
  pen does, as fast, and its edges are smoothed as the pen lifts; exports, the
  lasso, layers and the eraser treat it as any pen. Not among the starting pens:
  in the pen settings (tap the pen button again), add a pen or change a pen's
  kind, and Gel pen is under Write, next to Fineliner. Asked for on Reddit.

### Changed

- The Guide (Settings, Guide) covers what came since it was written: new topics
  for Flashcards, the Board and Beside the book (split screen, notes on the
  left, Make room, pins, two pages), and cards for stickers, the Gel pen, sharp
  zoom, covers, folder colours, the trash switch, handwritten notes on
  highlights, highlight labels, screen clips, book export, sending to a phone
  and cloud sync.

### Fixed

- A highlighter or marker line held still to straighten stays see-through
  (#105). It became a shape when it snapped straight, and shapes are drawn
  solid, so it covered the text under it. A see-through pen's line, box or
  ellipse now stays ink of the same pen, with the straightened points.
- The screen flashing on Android phones and tablets, seen on the colour wheel
  (#103). "Lighter screen updates" (Pens and input) now starts off on screens
  that are not e-ink, where the whole window is drawn anyway; Boox and other
  e-ink readers keep it on. With it on, a window of another format or size was
  sent once undrawn, showing an old frame, before the right one; it is now
  drawn first.
- Book notes written on another reader (a tablet, say) fit the notes window on
  this one. The window used this screen's page size, so the page was cut off on
  the right and a black band showed under it. It now shows the page whole, in
  its own shape, as the app and the split screen already did.
- Words picked out and looked up in the book while writing beside it in split
  screen (Scribe). Palm rejection only kept the hand off the notes: a touch on
  the book went straight to the reader. Now, while the pen is down, hovering
  or just lifted, a finger touch on the book is kept from it for its whole
  length, as on the notes. The pen tapping the book and a finger with the pen
  away still work it. Reported on Reddit.
- Highlights made with the highlighter coming out yellow whatever the pen's
  colour. KOReader before 2025.08 saves a new highlight in its default colour
  and ignores the one it is given; Ink Away now gives it the pen's colour
  afterwards (writing a PDF's annotation again). Separately, a PDF exported
  from a book drew grey highlights and ones in your own colours in yellow;
  they keep their colour now. Reported on Reddit.
- Scrolling the book in split screen does less work: the notes are painted
  again with every step of the book, and filled their whole part with white
  before drawing over it. They now fill only around the page: about a third
  less per step (4 to 6 ms down to 3 to 4 ms on a desktop), the same pixels.
  Lag on a Boox was reported on Reddit; the crash reported with it has not
  been reproduced.
- A stray line of ink a pixel off the end of a Ballpoint or Fountain stroke
  (and the eraser's path) on a page shown smaller or bigger than its own size.
  The part of the page drawn again as the pen lifted could stop a pixel short
  of its edge, leaving the stroke's last row or column as it was drawn live.

## [4.6.0] - 2026-12-02

Split screen with a notebook beside the book, highlights that go on over a page
turn, covers and frames in the library, layer opacity, choosing several pages and
merging notebooks, sticker folders, and fixes for laggy drawing on layers, the
lasso and erased ink, notebook pages that slid, and night mode.

### Added

- Split screen (#98): under Book notes in Ink Away's menu and quick menu (and a
  gesture action), it opens a notebook in part of the screen and lays the book
  out in the rest: the book's notes, or any notebook of the library (each book
  remembers which). The book turns its pages and opens its menus in its part as
  usual, and the page turn buttons turn the book. Stacked (the book above) or
  side by side; the notes' toolbar across their top or down any side; a wide
  strip of notes gets a landscape page, as Landscape gives in the app; zoom
  and Pan float on the notes as in the app; hold the line between the book and
  the notes and drag it to give either more room. A gear in its toolbar holds
  these choices and the app's own settings. Reflowing books and PDFs.
- A highlight goes on over a page turn (#60): with the highlighter (the tool,
  or picked as a pen) or the pen's highlight button, a stroke that reaches the
  page's bottom right corner turns the page, as a finger's selection does in
  KOReader, keeping what it highlighted so far. Keep going over the new page
  in the same touch: the text from the page's top to your finger is
  underlined, and the highlight ends where you lift. Lift in the corner
  instead and your next highlighter stroke ends it, if it starts in the new
  page's top part. One highlight over the pages of a reflowing book; a
  highlight on each page of a PDF. Each decision is written to KOReader's log
  (lines starting "Ink Away #60").
- Covers and frames in Ink Away's own library, no Bookshelf needed: each
  notebook shows in its cover and each drawing in the frame chosen for it. Hold
  one for Cover... or Frame...; the library menu goes back to plain pages.
  SolarUI's eight Art Nouveau boards join the six covers (the notebook's name on
  each board's plate) and its eight frames join the twelve.
- Layer opacity (#96): a slider in a layer's menu draws it see-through, from 5%
  to 100%, to trace over a picture or a sketch. It is kept with the drawing and
  is part of undo; exports show it too.
- Choose several pages at once (#93): in Browse, Select, then tap pages to move
  them together to a page number, move or copy them to another notebook, make a
  new notebook of them, or delete them. A notebook's tab has Merge into, which
  adds all its pages to another notebook and asks first which originals to
  keep: both, either one, or none.
- Type a value (#93): tap the number beside a slider to type it, any value from
  its least to its most, not only the steps. A pen's size is typed in mm.
- A dog-ear without closing the toolbar (#95): tap the page's top right corner
  while annotating a book to add or remove its bookmark.
- See and change a highlight (#95): while the highlighter is drawn over a book,
  a line under the words shows what it will highlight. Tap a highlight and move
  its start and end a word at a time, without making it again.
- Folders for your own stickers (#91): Mine shows folders to go into, + Folder
  makes one, and holding a sticker moves it into a folder. Folders made on a
  computer over USB show up too. Hold a folder to give it a colour and an icon,
  as in the library.

### Changed

- Settings' Screen, Colour, Page and Files now look like tabs instead of one more
  row of buttons: each an icon and its name, the open one bold with a bar in
  the theme colour under it, the others grey, and a line under the row.

### Fixed

- The highlighter in a book is as quick and calm as in 4.5.4 again: the
  underline that shows what a stroke will take (#95) refreshed the box around
  every underlined line, which the highlighter's own refresh turned into a
  redraw of whole lines of text every 300 ms (flashing on a Kindle), and asked
  the book for the word under every point of the stroke. Now only the bits of
  underline that changed are refreshed, the lift sends no refresh of its own
  for it, and words already found are not asked for again.
- Drawing on a layer with others above it no longer slows down as the page
  fills (#97): each stroke drew its whole box again from every stroke under it
  when it lifted, so dense hatching made every lift slower. Now only the spots
  where see-through ink above (the highlighter, marker or watercolour, a
  picture's soft edge) meets the stroke are drawn again, and usually none are:
  a lift on a lower layer costs what it does on the top layer. A stroke under
  a layer holding only see-through ink now shows that ink over it at once.
- The lasso no longer takes ink the eraser rubbed out (#102): in a notebook or
  a drawing without layers, copying, cutting, moving, duplicating or bringing
  to front ink that was partly erased carried the erased part along, and it
  showed again wherever it went. Now the lasso takes what shows: ink cut where
  the eraser went, only the pieces inside the loop, and nothing that was rubbed
  out whole. This costs no undo step of its own.
- Notebook pages are shown whole (#64): with the toolbar and the page bar on
  screen, a page filled the screen's width and ran past the bar, so it slid up
  and down under the hand and its foot was out of sight. Now the whole page
  fits, on every reader and in both orientations, with the toolbar on any side
  or hidden; zooming in still works, and a page zoomed in stays so. Settings,
  Page, Whole page on screen turns it off. Drawings are unchanged.
- Erasing on a scaled page (shown whole, or beside a side toolbar) could leave
  a line of the ruling a pixel off inside the erased stripe until the next
  redraw.
- Pen tiles were blank on grey screens (Kindles, black and white Kobos): the
  saved pens in the Pen sheet and the kinds of pen showed empty frames. The
  rounded copy of each sample came out fully see-through on a grey screen.
- A page turned in the middle of a stroke could show the new page in the
  stroke's box alone over the old one; the whole page is shown now.
- Split screen from the menu no longer shows the notes window for a moment
  before laying the book out beside it.
- KOReader's night mode (#89): pictures (your own stickers among them) showed as
  their negatives, a yellow one blue; paper colours showed inverted (cream as
  navy); the lit Pan button turned purple; ink shown on a book while reading
  kept inverted colours; and pen and sticker previews stayed light. All of them
  now show as they should, with Keep colours in night mode on (the default).
- Dark controls: light specks round the rounded buttons that keep their colour
  (white dots round a red Done), round a sheet's corners, and a white square in
  a slider's knob. KOReader's rounded corners land a pixel off a true circle,
  which the dark inversion now follows.
- Dark controls: your own stickers' previews sat on light squares.
- The highlighter's line under the words could be drawn over the toolbar, and
  stayed there until the page turned (#95).
- Convert to text could answer "The selection changed. Please read the writing
  again." when Convert was tapped, though nothing had changed (#94). The
  selection menu let the page take touches under it, and that stayed on under
  the review sheet, so the touch of the tap on Convert reached the page and
  dropped the selection.

## [4.5.4] - 2026-11-26

A fix that brings back the ink of books that showed up empty.

### Fixed

- A book with a great deal of ink (a PDF used as a daily journal, for one) could
  open with none of it, though its files were still in the book's folder. Up to
  4.5.2, a book's ink past LuaJIT's limit of 65,536 constants (the same limit as
  in #92) could not be read, so Ink Away put the file aside as
  inkaway.lua.unreadable, with its backup, and showed the book empty. 4.5.3 reads
  ink of any size, but did not look at files already put aside, and a book that
  had only those was taken for one without ink. Now that ink is brought back
  when the book is opened, before any ink drawn since, with nothing twice, and the
  files put aside are kept as inkaway.lua.recovered. Updating from inside Ink Away
  needs KOReader restarted before the new version runs.

## [4.5.3] - 2026-11-25

A fix for big notebooks that would no longer open (#92), plus night mode, Kobo and
Simplified Chinese.

### Added

- **Ink Away in Simplified Chinese**, by gytwo (#88).

### Changed

- Ink Away's controls now follow KOReader's night mode by default (Appearance:
  System), so they go dark with the rest of KOReader. Light and Dark still keep
  the look you chose (#89).

### Fixed

- A big notebook could stop opening, with "main function has more than 65536
  constants" (#92). Ink Away keeps a notebook as one file of Lua tables, and
  LuaJIT reads a file only while it holds fewer than 65,536 tables and texts in
  one piece, which some 70 pages of handwriting can pass. Such a notebook now
  opens again, nothing lost, and a big notebook, drawing or book's ink is now
  saved in parts that any Ink Away reads, so there is no limit on pages or
  strokes. Small files are written exactly as before.
- On a Kobo, pictures put on a book (your own stickers, pictures you insert, clips)
  showed up as books in Kobo's own library, after Kobo looked through the reader
  again (at a USB connection). Ink Away keeps a copy of each in the book's
  KOReader folder, which Kobo does not skip, as a .png or .jpg, and Kobo lists
  every picture it finds. They are now kept under a name Kobo does not read as a
  picture; a book's pictures from earlier versions are renamed the next time the
  book is opened, and Kobo drops them from its library at its next look. The
  annotations and their pictures stay exactly as they were. Built-in stickers
  were never affected: they are drawn from shapes and keep no file.
- In KOReader's night mode the colours in Ink Away's menus showed as their
  opposites: a yellow sticker in the sticker sheet looked blue, and rounded
  buttons such as Done had square corners round them. Sticker and picture
  previews, swatches, pen samples and the theme colour now show as themselves in
  night mode with every look (#89).

## [4.5.2] - 2026-11-17

### Added

- **Your notebooks and drawings on SolarUI's shelf.** Ink Away now keeps the pictures of your notebooks and drawings for any home screen that asks for them, not only Bookshelf, so SolarUI's notebook shelf shows them in its own covers and opens each one on the page you left. Bookshelf keeps working as before.

## [4.5.1] - 2026-11-16

A hotfix for exact-line rooms on KOReader 2026.07 and older.

### Fixed

- A book could stop opening after its first exact-line room, on KOReader 2026.07
  and older or with a book first opened before August 2026: those write a book's
  places in an older style that Exact lines did not move, so the highlights after
  the wrapped word pointed at nothing, which KOReader could not sort ("invalid
  order function for sorting"), and the room was lost. Places of both styles now
  move, a book already caught opens again with its highlights back where they
  were, and a highlight that points at nothing can no longer stop any book opening
  on an older KOReader.

## [4.5.0] - 2026-11-14

Everything from the 4.4.1, 4.4.2, 4.4.3 and 4.4.4 test builds, now stable, plus
rooms that start on any line, a quicker way to Make room and a folder path in the
library. The big ones: cloud sync with Dropbox and Google Drive, Make room in a
book's text, stickers, handwritten notes on highlights, the Boox pen layer, pins,
screen clips, two pages side by side for PDFs and comics, and Ink Away's own icon
in KOReader's top bar. With work by Kristan Laimon (the integration API for viewer
plugins and several fixes), Xinjie (lisontowind: the Boox Note X3 Pro), SimeDev42
(screen clips), jebbster88 (the panning map) and Sebas Moran (the pen plugin note).

### Added

- Cloud sync, with Dropbox or Google Drive (Library, ..., Cloud sync, or the cloud
  button in the library's top bar, in Settings and in Book ink settings). Connect
  on the reader itself: scan the QR code with a phone and tap Allow. For Dropbox,
  paste its code on a page the reader serves on your Wi-Fi (or type it, as a
  fallback); Google Drive only asks for a short code on the phone. Each reader
  syncs through your own account and only in Ink Away's own folder, and files Ink
  Away removes go to the service's bin.
- What to sync is yours to choose, part by part: notebooks and drawings, book notes,
  ink on book pages, imported PDFs and pictures, exports, screen clips, and your
  pens, colours and preferences (only the choices that suit every reader, not
  folders or screen and pen settings). Notebooks and book notes start on, the rest
  off, and a part that is off is left alone on both sides. Ink on a book is matched
  across readers by the book's checksum, whatever the file is called, and ink drawn
  on the same book on two readers while apart is combined (a stroke erased on only
  one of them can come back). KOReader's own highlights are not included.
- When it syncs is yours too: after closing a notebook, after a pause in drawing,
  on a timer, when the reader sleeps, or with Sync now, and Wi-Fi is turned on by
  itself only if you allow it. It runs in the background, and a notebook open in the
  editor is never replaced. Getting the latest when you open a notebook is off until
  you turn it on, since it can make opening wait (up to 6 seconds). The sheets say,
  and keep saying, that automatic syncing can slow the reader and use battery, and
  Manual only turns it all off.
- Cloud sync never loses work. This reader's version is copied to a backup folder
  (kept 30 days) before anything replaces or removes it; a file changed on two
  readers is kept twice, the cloud's under its own name and this reader's as "Name
  (conflict Reader date)", to settle from the Conflicts list, which says which
  version is which, with sizes, and what each choice does on both readers; a
  deletion never wins over an edit; a run that would delete much of the library
  stops; and earlier versions of a notebook can be brought back. Every problem has a
  code (IA-S101 and so on) with what happened and what to do, and the sync log says
  what went wrong, with the system's own reason when a file cannot be written.
- A notebook made on another reader keeps its own page size and is fitted to the
  screen, instead of taking the screen's size and cropping what was written beyond
  it. The pictures and PDF a notebook uses are found on the other reader, and those
  outside the library are brought along by the sync.
- Make room in a book's text, for stickers, pictures and notes: the text moves out
  of the way and the font stays the same. Pick Make room (see the Lasso button
  below), then draw a box on the page; move it or drag its corners, with a quick
  swipe too, and the page shades exactly the space it will free before you make it.
  The room is the box you drew, to the pixel: the lines beside it end at its edge
  and the text above and below keeps its width. A box at a side frees the space from
  that side of the text to the box's far edge; a wide box, or one that would leave
  too little text beside it, goes across the page. Where a room cannot start at the
  box's top (the paragraph began on the page before), the box moves to the nearest
  place one can as you draw it, so it is always where the room will be. The menu of
  anything selected (a sticker, a picture, a shape, writing) has Make room too: the
  text moves out of its way at once and it stays in its room. A room keeps its size
  whatever the font or KOReader's Zoom (dpi), and what you put in it stays in it when
  the text moves, even to another page. The first room in a book loads the book again
  once (a note says so); every room after that is a quick layout. Tap a room in the
  tool to resize or remove it; when it holds something, you choose to delete that or
  let it follow the text. The Lasso's sheet lists the rooms in the book and has a
  switch to hide them all, so the book reads as it was made. The book's file is never
  changed: the rooms are a few style rules kept with the book's ink, so they move with
  the book and go with cloud sync. Exact in the book and web render modes; in the
  legacy and flat modes a room is made of whole paragraphs. Ink on later pages still
  follows its words, and a note says when a room may have put other text under items
  pinned to later pages. Not offered in a PDF or other fixed-page book, in continuous
  scroll, or with two pages side by side.
- Make room on exact lines, an option in the Lasso's sheet ("Exact lines", off until
  you switch it on). Without it a room starts at a paragraph or at an italic, link or
  similar mark inside one. With it on, Ink Away wraps the first word of the line the
  box starts on in an invisible mark, in a private copy of the book kept in its own
  cache folder, and the room starts on that very line. The book's file is never
  changed, moved or sent: its md5 (reading progress sync) and its place stay as they
  are, and the copy is built again from the book whenever it is missing, also on a
  reader the book was moved or synced to. Highlights, notes, bookmarks, the reading
  place and Ink Away's own ink and rooms move with the mark, and "Back to the original
  book" in the same sheet takes every mark away again (once the rooms made on exact
  lines are removed). The book is loaded again only when a room needs a line that has
  no mark yet, and then the lines of the pages around get theirs too, so more rooms
  there are made at once; the marks leave the lines of the text as they were, and
  drawing and resizing the box is as quick as without the option. The sheet says it
  is slower than ordinary rooms for that reason. EPUB only, in the Book or Web render
  mode.
- The Lasso button in a book holds Make room too: a small triangle in its corner says
  so, and a hold on it offers the Lasso or Make room. The button keeps the one you
  pick and shows its icon, so Make room can be one tap away; a hold switches back.
  With the Lasso picked, a second tap still opens its sheet.
- Over a reflowing book, anything you select (ink, shapes, pictures, a sticker with
  what is written on it) can be pinned to its page: "Pin to this page" in the
  selection menu. A pinned item stays at the same spot on the same page number when
  the font, margins or screen change, as a fraction of the screen; "Let it follow the
  text" takes the pin off. Not offered in a fixed-page book, in continuous scroll or
  with two pages side by side.
- Stickers: ready-made notes, speech bubbles, marks, tape and little pictures, a few
  to a page of the sticker sheet, whose pages also turn with the reader's page turn
  buttons (#79). Post-its come in many shapes, flat, curled, torn, taped or pinned,
  and in any colour (the last one is remembered); tap one to put it on the page,
  ready to move, resize or turn. What you write on a note, with the pen or the Text
  tool, moves, turns and resizes with it. Hold a sticker to hide it (it comes back in
  the sticker options) or, for your own pictures added under Mine, to delete it. How
  many show to a page is a setting. The Stickers button takes the place of the
  quick-note button in the book toolbar and sits next to Image in the notebook
  toolbar; Settings can move it under Image for a crowded toolbar. The built-in
  stickers are drawn by a few lines of code each, so all of them take only a few
  kilobytes.
- Handwritten notes on highlights (#77): select words and pick Handwritten note in
  KOReader's menu, next to Add note, or in the colour sheet a tap on a highlight opens
  in the annotation mode (so highlights made with the pen's button can have one too).
  The words are highlighted as KOReader does, and a small writing window opens over
  the page. The note is a page of the book's notes, titled with the highlighted words
  and kept after its chapter's pages, so it has every pen, layer and tool and goes
  with the notebook's search, export and sync. Tap the highlight later to see the
  note and write more; the window's strip ends in a Highlight menu button for
  KOReader's menu of that highlight (delete, style, colour). While the note has ink,
  the highlight's KOReader note reads "(Handwritten note)" unless it has a typed one,
  so it shows as a highlight with a note in KOReader's lists and exports. A note left
  empty is not kept.
- Change a highlight's colour by tapping it in the annotation mode: a tap with a
  navigating finger, the lasso or Pan, or a single tap with the highlighter on text
  already highlighted, opens a sheet of colours (a hold still offers to remove it).
  The list is yours: hold a colour to take it off, add your own from the colour
  wheel, or Reset colours. It is one undo step, and exports follow the new colour.
- Labels for highlight colours: say what each colour means to you ("Important",
  "Look this up") with Labels in the highlight colour sheet; each shows with its
  colour there, and they sync with your other settings (#81).
- Screen clips, by SimeDev42: copy a rectangular part of a book page from the Image
  tool of the annotation mode (Clip the page), from Tools, Ink Away, Copy part of the
  screen, or with a two-finger swipe from the top left to the bottom right while
  reading (set only if that gesture is free; any other gesture can be given it in
  KOReader's gesture manager). Drag the pen or tap two opposite corners, check the
  outlined area, select again or cancel, then paste the picture into a notebook with
  the lasso or the page menu. Clips left in the "screen clips" folder are deleted
  after a week; in that folder the library's ... button turns this off, keeps clips 1,
  3, 7, 14 or 30 days, or deletes them all now. A clip you paste, add to a page or use
  as a background is copied first, so it stays.
- Boox: the firmware draws the pen's ink (#37). On a Boox with Onyx's pen layer the
  firmware draws the strokes on the screen while the pen moves, as Boox's own notes
  app does, and Ink Away puts the stroke as it really is (colour, texture, pressure)
  in place when the pen lifts. Ink shows from the first stroke, strokes written in a
  row stay together, and the page settles half a second after the pen rests. It is
  used for pens that draw opaque, dark ink inside the drawing area; the eraser end,
  held pen tools, the lasso, text, see-through or light pens, night mode, a turned
  screen, focus loss, sleep and anything shown over the page pause it at once. If
  anything fails it turns itself off and the pen draws as before; Pen and input, Draw
  with Boox's pen layer turns it off. It is found also on firmware that keeps it
  elsewhere, such as the Note X3 Pro (by Xinjie, #82), and Test pen and touch says
  whether it was found, why not, and which pen calls the firmware has.
- Android: drawing sends only the part of the screen that changed, not the whole
  screen each time (10 to 18 MB per piece of ink on a Boox), while Ink Away is open.
  Pen and input, Lighter screen updates turns it off.
- Ink Away has an icon in KOReader's own top menu bar, in the file browser and in a
  book. It opens a quick menu: annotate the book, the book's notes, copy part of the
  page, open Ink Away and its library, and the cloud sync, each with the gesture that
  does the same on that reader. It can be switched off in Settings (Files) or Tools,
  Ink Away, and the quick menu can be put on a gesture.
- Two pages side by side for a PDF, CBZ or other fixed-page book, also when all its
  pages are single ones: in the book's Ink Away menu, always or only in landscape,
  with the first page on its own if it has a cover, and optionally for every PDF.
  Ink stays on the page it was drawn on.
- Notebooks, imported PDFs included, open on the page you left them on. It is kept on
  each reader, not in the notebook, so turning pages never changes the file or the
  cloud copy; it follows the notebook when it is renamed or moved, and is written out
  when you leave a notebook or close Ink Away, so a reader that was switched off
  still knows it.
- In a book, a long press on the page number at the bottom bookmarks the page
  (KOReader's own bookmark, so it is in the reader's list), and a second long press
  takes it away. It works with any tool in hand, by finger or pen, without closing the
  toolbar, and never draws. It needs the reader's footer to be on.
- The library's top bar shows the path to the folder you are in (Library › 2026 ›
  November › 1-7): tap a folder in it to go straight there. Where the path is too long
  for the screen, the folders nearest the one you are in stay and the rest fold into a
  "…" button that lists them; every name is cut short with an ellipsis rather than
  run into the next. A hold on the back arrow still goes to the top.
- Annotation mode on a viewer plugin's page: a plugin that shows a book's pages its
  own way, such as PanelsPlus (comics panel by panel), can let Ink Away draw on its
  view, with the ink kept as on the book's own pages, and Ink Away's pickers and text
  controls show where they should over it. An experimental integration API designed
  by Kristan Laimon (#80); see docs/INTEGRATION.md. Nothing changes for anyone not
  using such a plugin.
- Ink Away says so when an older pen plugin (pencil.koplugin up to 0.5) has replaced
  KOReader's own input.lua, which turning that plugin off does not undo and which can
  make the pen act oddly, and how to put KOReader's back (#38, by Sebas Moran). "Don't
  show this again" keeps it quiet for good.

### Changed

- Settings no longer scrolls, on colour or grey screens, in portrait or landscape: it
  is four short tabs (Screen, Colour on colour screens, Page, Files), and the one used
  last opens first. The Gestures and Updates buttons stay on every tab.
- Panning a zoomed-in page on a colour reader no longer lags behind your finger: while
  you pan, a small map in the middle of the screen shows the page with a box for the
  part in view, and the page itself is drawn once, a moment after you stop (by
  jebbster88). Settings, Screen, "Map while panning" turns it off, or on for a grey
  reader whose screen is slow to follow.
- Boox: Fast refresh while drawing asks the panel about six times a second instead of
  up to 25, which piled up and left the ink behind the pen, and asks nothing while the
  Boox draws the ink itself; after the pen rests, only what changed is redrawn, not the
  whole page.

### Fixed

- On a Kindle Scribe, finger taps could stop working after a stretch of writing with
  the pen, or turn into undo ("Nothing to undo"), until the reader slept and woke,
  even after Ink Away was closed. A resting palm first seen as an ordinary touch left
  a phantom finger behind in KOReader's touch handling; it is now dropped as soon as
  the palm is recognised.
- On a grey reader that draws with the fastest screen update (a Kindle), the grey of a
  book page around a black pen stroke (a picture, shading) no longer turns black or
  white while you draw (Kristan Laimon).
- Boox: pages no longer stay frozen after writing on the Note X3 Pro, and PDFs refresh
  again there (Xinjie, #82).
- Ink on the right-hand page of a two-page view (the MuPDFtwoPages plugin) no longer
  disappears when you leave the pages: it was kept, but only the left page's ink was
  drawn back.
- With the Paper Dots plugin set to show only on the page, its texture stays while
  annotating.
- Picking a picture, a background or a folder lists hidden folders (a `.emotis` of
  reaction images) when KOReader's file list is set to show hidden files.
- A comic book (CBZ, CBR) is no longer offered the editable PDF export, which would
  have written PDF annotations into a copy of its archive; it exports as pictures. A
  PDF with a few bytes before its header still gets the editable export (Kristan
  Laimon, #80).
- On a reader with a D-pad (and in the desktop emulator), tapping a text field in one
  of Ink Away's sheets no longer fails (Kristan Laimon, #80).
- With a colour theme, the active tool and the icons on coloured buttons no longer
  show as a pale square with coloured lines on some KOReader versions.
- Colour swatches and pen tiles no longer cover the corners of their black ring with
  square white corners.

Fixed during the 4.4.1 to 4.4.4 test builds, for anyone who tried them:

- Making the first room in a book could leave "Preparing this book for rooms" over
  the page for good on a Kobo with the Kobo plugin, which drops the callback that
  closed it; the note now also closes when the reloaded book is ready, and a timer
  closes it as a last resort.
- A reader could crash and restart when cloud sync's check for newer ink on opening a
  book answered after the book had been closed or loaded again.
- A sticker given the book's first room stays in one piece, and Rooms in this book
  lists a room across the page as "Band across the page".
- Make room no longer says it "could not make room there" after the first room's
  reload, or when only the page numbers of earlier chapters changed; a box across the
  page at the top of an indented paragraph starts on its second line instead of
  failing.
- Connecting Google Drive on an Android phone or tablet no longer fails with "No
  connection" (IA-S101) after you allow it in the phone's browser, and readers that
  can open links get an "Open the sign-in page" button.
- Cloud sync on a reader with a relative data folder (a Kindle) could not make its
  safety copies, so downloads failed with IA-S402; and Sync now while a sync was
  already going no longer says "Not signed in".
- The screen clip confirmation stays above the selected area, and small pen movements
  no longer cancel the capture.
- A quick menu that fails to build is logged and Ink Away opens instead, rather than
  KOReader crashing.
- An updated Ink Away replaces an old top menu bar icon left by an earlier test build.

## [4.4.4] - 2026-11-13 *Prerelease*

### Added
- In a book, a long press on the page number at the bottom bookmarks the page (KOReader's own bookmark, so it is in the reader's list), and a second long press takes it away. It works with any tool in hand, by finger or pen, without closing the toolbar, and never draws. It needs the reader's footer to be on. A tap there does nothing.

### Changed
- Panning a zoomed-in page on a colour reader no longer lags behind your finger. While you pan, a small map in the middle of the screen shows the page with a box for the part in view, and the page itself is drawn once, a moment after you stop. Settings, Screen, "Map while panning" turns it off, or turns it on for a grey reader whose screen is slow to follow.

### Fixed
- Picking a picture, a background or a folder lists hidden folders (a `.emotis` of reaction images) when KOReader's file list is set to show hidden files.
- A notebook opens on the page you left it on again. Opening a second notebook used to store its page under the first one, so the first one came back on page 1; and the page was only kept in memory, so a reader that was switched off or crashed forgot it. It is now written out when you leave a notebook or close Ink Away.
- On a Kindle Scribe, finger taps could stop working after a stretch of writing with the pen, or turn into undo ("Nothing to undo"), until the reader slept and woke, even after Ink Away was closed. A resting palm that was first seen as an ordinary touch and then recognised as a palm left a phantom finger behind in KOReader's touch handling, so every later tap paired with it as a two-finger tap. The phantom is now dropped as soon as the palm is recognised.

## [4.4.3] - 2026-11-09 *Prerelease*

### Added
- Two pages side by side for a PDF, CBZ or other fixed-page book, also when all its pages are single ones: in the book's Ink Away menu, always or only in landscape, with the first page on its own if it has a cover, and optionally for every PDF. Ink stays on the page it was drawn on.
- Notebooks, imported PDFs included, open on the page you left them on. It is kept on each reader, not in the notebook, so turning pages never changes the file or the cloud copy, and it follows the notebook when it is renamed or moved.
- Labels for highlight colours: say what each colour means to you ("Important", "Look this up"). Set them with Labels in the highlight colour sheet; each shows with its colour there, and they sync with your other settings. (#81)
- Annotation mode on a viewer plugin's page: a plugin that shows a book's pages its own way, such as PanelsPlus (comics panel by panel), can let Ink Away draw on its view, with the ink kept as on the book's own pages. An experimental integration API, designed by Kristan Laimon (#80); see docs/INTEGRATION.md. Nothing changes for anyone not using such a plugin.

### Changed
- Make room: where a room can't start at the box's top on that page (the paragraph began on the page before, or starts at the top of the page), the box moves to the nearest place one can as you draw or move it, so the box is always where the room will be. Boxes that were already exact stay exactly as they are.
- Make room for a sticker or other selection moves it to that nearest place too, instead of leaving a tall empty space above it.
- In books given their first room from this version on, an italic or other inline element that starts inside a paragraph is one more place a room can start.

### Fixed
- Boox: Ink Away finds the firmware's pen layer on firmware that keeps it on `ViewUpdateHelper` (the Note X3 Pro), and it no longer leaves pages frozen after writing. Ink shows from the first stroke, strokes written in a row stay together, and the page settles half a second after the pen rests. By lisontowind (#82).
- Boox: the pen layer pauses at once for the eraser end and held pen tools, and on focus loss, sleep and menus.
- Boox: Fast refresh while drawing asks the panel about six times a second instead of up to 25, which piled up and left the ink behind the pen, and asks nothing while the Boox draws the ink itself.
- Boox: after the pen rests, only what changed is redrawn, not the whole page.
- Boox: Test pen and touch says whether the pen layer was found, why not, and which pen calls the firmware has.
- Ink on the right-hand page of a two-page view (the MuPDFtwoPages plugin) no longer disappears when you leave the pages: it was kept, but only the left page's ink was drawn back.
- With the Paper Dots plugin set to show only on the page, its texture stays while annotating.
- The sticker sheet turns its pages with the reader's page turn buttons, as the other sheets do. (#79)
- With a colour theme, the active tool and the icons on coloured buttons no longer show as a pale square with coloured lines on some KOReader versions.
- Colour swatches and pen tiles no longer cover the corners of their black ring with square white corners.
- Connecting Google Drive on an Android phone or tablet no longer fails with "No connection" (IA-S101) after you allow it in the phone's own browser: the reader keeps asking while it comes back to the network. Readers that can open links also get an "Open the sign-in page" button, with the code copied to paste.
- Make room no longer says it "could not make room there" when only the page numbers of earlier chapters changed (KOReader's partial re-layout), which also made a second try fail.
- A box across the page at the top of an indented paragraph starts on its second line, where the layout puts it, instead of failing.
- A comic book (CBZ, CBR) is no longer offered the editable PDF export, which would have written PDF annotations into a copy of its archive; it exports as pictures. A PDF with a few bytes before its header still gets the editable export. (Found by Kristan Laimon, #80.)
- On a reader with a D-pad (and in the desktop emulator), tapping a text field in one of Ink Away's sheets no longer fails. (Found by Kristan Laimon, #80.)

## [4.4.2] - 2026-11-07 *Prerelease*

### Fixed

- Make room: a sticker given the book's first room (Make room in its menu) stays in
  one piece. Its parts were each kept with a word instead of the room, so they came
  apart when the book loaded again.
- Rooms in this book lists a room across the page as "Band across the page", not
  "Space on the right".

## [4.4.1] - 2026-11-07 *Prerelease*

Cloud sync (Google Drive), the Boox pen layer, handwritten notes on highlights,
Make room, pins and stickers, for testing before 4.5.0.

### Added

- Boox: the firmware draws the pen's ink (#37). On a Boox with Onyx's pen layer, the
  firmware now draws the pen's strokes on the screen itself while the pen moves, as
  Boox's own notes app does, and Ink Away puts the stroke as it really is
  (its colour, texture and pressure) in place when the pen lifts. It only works for
  pens that draw opaque, dark ink, inside the drawing area and away from its floating
  buttons; the eraser, the lasso, text, see-through or light pens, night mode, a turned
  screen and anything shown over the page pause it first, so the firmware never inks
  where Ink Away would not. If anything fails it turns itself off and the pen draws as
  before. Pen and input, Draw with Boox's pen layer turns it off.
- Android: drawing sends only the part of the screen that changed to the screen, not
  the whole screen each time (10 to 18 MB per piece of ink on a Boox), while Ink Away is
  open. Pen and input, Lighter screen updates turns it off.
- Handwritten notes on highlights (#77): select words and pick Handwritten note in
  KOReader's menu, next to Add note. The words are highlighted as KOReader does, and
  a small writing window opens over the page. The note is a page of the book's notes,
  titled with the highlighted words and kept after its chapter's pages, so it has
  every pen, layer and tool, and goes with the notebook's search, export and sync.
  Tap the highlight later to see the note again and write more; tap the window's
  title strip for KOReader's menu for that highlight, whose "…" also has Handwritten
  note. While the note has ink, the highlight's KOReader note reads "(Handwritten
  note)" (unless it has a typed one), so it shows as a highlight with a note in
  KOReader's lists and exports. A note left empty is not kept.
- Make room in a book's text, for stickers, pictures and notes: the text moves out of
  the way, and the font stays the same. Tap the Lasso a second time for its sheet and
  pick Make room, then draw a box on the page. Move it or drag its corners; the page
  shades exactly the space it will free before you make it. The room is the box you
  drew, to the pixel: the lines beside it end at its edge and the text above and below
  it keeps its width. A box at a side frees the space from that side of the text to
  the box's far edge (text cannot run on both sides of a box); a wide box, or one that
  would leave too little text beside it, goes across the page. The menu of anything
  selected (a sticker, a picture, a shape, writing) also has Make room: the text moves
  out of its way at once and it stays where it is, in its room. A room keeps its size
  whatever the font, and what you draw or place in it stays in it when the text
  moves, even to another page. The first room in a book loads the book again once (a
  note says so while it does); every room after that, and any change, is a quick
  layout. A paragraph holds one room, rooms cannot overlap, and a room in the lines a
  page carries over from the page before starts where the next paragraph does. Tap a
  room in the tool to resize it or remove it; when it holds something you choose to
  delete that or let it follow the text. The Lasso's sheet lists the rooms in the book
  and has a switch to hide them all, so the book reads as it was made. The book's file
  is never changed: the rooms are a few style rules kept with the book's ink (so they
  move with the book and go with cloud sync). In the book and web render modes they
  are exact; in the legacy and flat modes, which do not float anything, a room is made
  of whole paragraphs. Ink on later pages still follows its words; items pinned to
  later pages stay on their page number, so a note says when a room may have put other
  text under them. Not offered in a PDF or other fixed-page book, in continuous
  scroll, or with two pages side by side.
- Over a reflowing book, anything you select (ink, shapes, pictures, a sticker with
  what is written on it) can be pinned to its page: the selection menu has "Pin to this
  page". A pinned item does not follow the text when the font, margins or screen change:
  it stays at the same spot on the same page number, as a fraction of the screen, so a
  bigger screen keeps it in the same place. Everything else still follows its word, and
  "Let it follow the text" takes the pin off. It is not offered in a PDF or other
  fixed-page book (they never reflow), in continuous scroll, or with two pages side by side.
- Stickers: ready-made notes, speech bubbles, marks, tape and little pictures, each
  shown as a preview, a few to a page. Post-its come in many shapes, flat, curled,
  torn, taped or pinned, and in any colour (the colour is remembered,
  and so is the last one used); tap one to put it on the page, ready to move, resize
  or turn. What you write on a note, with the pen or the Text tool, moves, turns and
  resizes with it. Hold a sticker to hide it (it comes back in the sticker options)
  or, for your own pictures added under Mine, to delete it. How many show to a page
  is a setting. The Stickers button takes the place of the quick-note button in the
  book toolbar and sits next to Image in the notebook toolbar; Settings can move it
  under Image instead, for a crowded toolbar. Book notes stay one tap away from the
  quick menu and their gesture. The built-in stickers are drawn by a few lines of
  code each, so all of them take only a few kilobytes.
- Connecting Dropbox no longer means typing a 40-letter code on the reader. When
  the reader is on Wi-Fi, the QR code leads to a page the reader serves: on the
  phone, tap Open Dropbox, tap Allow, paste the code on that page, and the reader
  carries on by itself. The page lives only while the sign-in screen is open and
  takes one code. With no Wi-Fi address, or if you prefer, "Type the code instead"
  works as before. Google Drive only asks for a short code on the phone.
- Cloud sync can carry more than notebooks, and each part is turned on or off on
  its own under "What to sync": notebooks and drawings, book notes, ink on book
  pages, imported PDFs and pictures, exports, screen clips, and your pens, colours
  and preferences (only the choices that suit every reader, not folders or
  screen and pen settings). Notebooks and
  book notes stay on as before; the rest start off. A part that is off is left
  alone on both sides. The ink on a book is matched across readers by the book's
  checksum, whatever the file is called; if two readers drew on the same book
  while apart, the ink from both is combined (a stroke erased on only one of them
  can come back). KOReader's own highlights are not included.
- Cloud sync also works with Google Drive. It shows a short code on the reader:
  scan the QR code, type the code on the phone, tap Allow, and the reader carries
  on by itself. Ink Away asks only for access to its own folder, and files it
  removes go to the service's bin. Everything else, the safety rules included, is
  the same as with Dropbox.
- Cloud sync, with Dropbox first (Library, ..., Cloud sync). Connect on the
  reader itself: scan a QR code with a phone, tap Allow, type the short code
  Dropbox shows. Notebooks and drawings are kept the same on all your readers,
  each through your own account and only in Ink Away's own folder. A newer
  version is fetched when you open a notebook, and changes are sent after closing
  a notebook, after a pause in drawing, on a timer, when the reader sleeps, or
  with Sync now; all of those are yours to choose, and Wi-Fi is turned on by
  itself only if you allow it. Syncing runs in the background, and a notebook
  open in the editor is never replaced.
- Cloud sync never loses work. The version on this reader is copied to a backup
  folder (kept 30 days) before anything replaces or removes it, a file changed on
  two readers is kept twice (the cloud's under its own name, this reader's as
  "Name (conflict Reader date)") to settle from the Conflicts list, a deletion
  never wins over an edit, a run that would delete much of the library stops, and
  earlier versions of a notebook can be brought back. Every problem has a code
  (IA-S101 and so on) with what happened and what to do, and a sync log.
- A notebook made on another reader keeps its own page size and is fitted to the
  screen, instead of taking the screen's size and cropping what was written
  beyond it. Notebooks made for the same screen are unchanged. The pictures and
  PDF a notebook uses are found on the other reader, and those outside the
  library are brought along by the sync.
- Copy a rectangular part of a book page, from the Image tool of the annotation
  mode (Clip the page) or from Tools, Ink Away, Copy part of the screen, by
  dragging the pen or tapping two opposite corners. Check the outlined area,
  select it again or cancel before copying, then paste the picture into a
  notebook with the lasso or page menu.
- Screen clips left in the "screen clips" folder are deleted after a week. In that
  folder, the ... button of the library sets it: turn it off, keep clips for 1, 3,
  7, 14 or 30 days, or delete them all now. A clip you paste or add to a page, or
  use as a background, is copied into it first, so it stays.
  Capture activates immediately, with a small corner symbol instead of an
  instruction dialog.
- Start a screen clip with a two-finger swipe from the top left to the bottom
  right while reading. The shortcut is assigned only if free, and the action
  can be assigned to another gesture in KOReader's gesture manager.
- Change a highlight's colour by tapping it in the annotation mode. A tap with a
  navigating finger, the lasso or Pan, or a single tap with the highlighter on text
  already highlighted, opens a sheet of colours (hold still offers to remove it).
  The list is yours: hold a colour to take it off, add colours of your own from the
  colour wheel, or Reset colours. It is one undo step, and exports follow the new colour.

- Ink Away has an icon in KOReader's own top menu bar, next to the main menu, in the file browser and in a book. It opens a quick menu: annotate the book, the book's notes, copy part of the page, open Ink Away and its library, and the cloud sync, each with the gesture that does the same on that reader (the one Ink Away set or the one the reader chose). The icon is the annotate pen, an SVG, so it draws the same on grey and colour screens. It can be switched off in Settings (Files) or Tools, Ink Away, and the quick menu can also be put on a gesture.
- Settings no longer scrolls, on colour or grey screens, in portrait or landscape: it is four short tabs (Screen, Colour on colour screens, Page, Files), and the one last used opens first. The Gestures and Updates buttons stay on every tab.
- The cloud sync screens now say, and keep saying, that syncing by itself can slow the reader and use battery: on the connect screen, on the main sheet while anything is automatic, and on Sync automatically, where each switch says what it costs and a Manual only button turns them all off. Getting the latest when opening a notebook is now off until you turn it on, since it is the one setting that can make opening wait (up to 6 seconds).
- A cloud icon opens the cloud sync from the library's top bar and from the settings sheets (next to the coffee in Settings, and in the book ink settings). The sync sheet no longer scrolls: when to sync and what to sync each have a screen of their own.
- Cloud sync: on a reader whose data folder is a relative path (a Kindle's), the safety copy made before a downloaded notebook replaces yours could not be created, so those downloads failed with IA-S402 ("Cannot write a file"). Fixed.
- Cloud sync: tapping Sync now while a sync was already going (the one a closing
  book starts) no longer says "Not signed in"; the sheet just shows it going. A stop
  request now belongs to one run, so an old one can never stop a later run. The
  sync log and the list of problems say what went wrong, not only the code (the system's own reason when a file cannot be written). The conflict screen says which version is this reader's and which is the other reader's (with sizes), and what each choice does here and on the other reader. Ink on a book is joined by a
  small file named after the book, so its folder in the cloud says which book it is.

### Fixed

- The screen clip confirmation stays above the selected area, and small pen
  movements no longer cancel the capture.

## [4.4.0] - 2026-10-31

Your annotations leave the reader: any book can be exported with its ink and
highlights as a PDF or as PNGs, and a PDF you annotate comes back as an editable
copy of the original. Plus Ink Away in ten languages, a toolbar you can move to
the left or right of the canvas, PDFs opened as notebooks from KOReader's own
menus, and KOReader's gestures working inside Ink Away.

### Added

- Export your annotations from any book, from Export in Book ink settings or from
  Tools, Ink Away. An EPUB, MOBI or any reflowing book becomes a fixed PDF laid out
  as you read it now, with your pen strokes, shapes, placed pictures and highlights
  exactly where they are on the screen, in the colours you chose. Each page also
  carries its text under the picture, so the PDF can be searched, selected and
  copied in any PDF viewer. The pages with ink can instead be saved as PNGs, one
  file each in a folder, or as only your ink on white pages. A progress bar shows
  the way and Stop ends an export and deletes what it wrote.
- Editable PDF export. A PDF notebook, or a PDF you annotate while reading, can be
  saved as a copy of the original with your ink and highlights added as real PDF
  annotations: the text stays selectable, the file stays about the original's size
  (a 12 page PDF no longer turns into 12 MB of pictures) and any PDF viewer can edit
  or remove them. Text boxes, pictures and fills can't be annotations, so the export
  lists them first and either leaves them out or keeps the ink of just those pages as
  a picture laid over the page, while every other page stays editable.
- PNGs of several pages for notebooks too, not only the page shown.
- Ink Away in ten languages (#24): German, Greek, Spanish, French, Italian, Polish,
  Brazilian Portuguese, Portuguese, Russian and Turkish. With KOReader set to one
  of them, Ink Away's screens, menus and guide are in that language, and Ink Away
  stays Ink Away. The report on Test pen and touch stays in English so it can go
  into a bug report. A translation is one file in `ink/l10n/`, and CONTRIBUTING.md
  says how to fix or add one. Spanish is by Sebas Moran, the translation system
  too (thanks, #68).
- The tests refuse a message that is missing from any language, so no new text
  ships untranslated: `luajit tools/l10n/lang.lua sync` adds it to every language,
  and `check` lists what is left.
- The toolbar on the canvas can run down the left or right of the screen instead
  of across the top: Settings, Toolbar side (#66). The drawing area, the notebook
  bar, the sheets and the tab that hides the toolbar follow it.
- Open as Ink Away notebook (#67): long-press a PDF in KOReader's file browser,
  or open a PDF and use the reader menu, Tools, Ink Away. It becomes a notebook
  in the library, written on over the PDF's pages.
- Holding the Back arrow in the library goes straight to the top folder, from
  any folder inside it (#57).
- A quiet Support note: a small coffee button beside the dark mode button at the
  top of Settings opens a QR code for the coffee page and a few plain words.

### Changed
- One Export sheet for drawings, notebooks and books, with the same choices for each.
- A PDF of pictures keeps the original PDF's page size, and pages with no colour are
  stored as grey images.
- New, From a PDF chooses the file from KOReader's own file list, with its
  sorting and without the .sdr folders, instead of Ink Away's grid (#67).

### Fixed
- A highlighter over a page picture (a PDF notebook, or a book's page) covered the
  text under it in exported PNGs and PDFs. It now multiplies with the page, as on the
  screen.
- KOReader's own gestures work inside Ink Away's screens (#67): a gesture Ink
  Away has no use for (a two-finger swipe or tap it has no action for, a
  multiswipe) is handed back to KOReader, so the light, a refresh and the like
  do what you set. The screenshot gesture, a tap or swipe between opposite
  corners, is no longer taken for an undo.
- A gesture shown in the middle of a sentence in the welcome notice is lowercased
  the way the language writes it, so Turkish keeps its dotted and dotless i.

## [4.3.0] - 2026-10-24

Everything from the 4.2.1 and 4.2.2 prereleases, plus the pen's eraser end and
side button while reading, Convert to text online, zoom and Pan buttons at the
left, arrows for long sheets, and fixes for the Kobo Elipsa, Elipsa 2E and Sage,
the page turn buttons and Book notes.

### Added
- Highlight while reading with the pen's side button (part of #39): hold it
  and run the pen over a line of text, and it becomes the reader's own
  highlight, made by the same smart highlighter, without opening the
  annotation mode. It uses the part of the pen set to Highlighter in Gestures
  and pen buttons; without it the pen turns pages and selects text as before.
  It can be turned off in the reader's menu, Tools, Ink Away.
- The pen's eraser end erases while reading, without opening the annotation
  mode: highlights and Ink Away's ink it runs over go. It can be switched off
  in the book's Ink Away menu (#59).
- The zoom and Pan buttons can sit at the left, out from under a resting
  right palm, or be hidden: Settings, Zoom and Pan buttons (#63).
- Convert to text online (experimental): Convert to text can use your own
  online service instead of reading on the reader. Switch it on in the Text
  tool's sheet and set the address, key and model; it is off by default.
  Thanks to acidkill (#61, #62).
- Convert to text shows what was read to check and fix before it replaces the
  writing; erased writing and hidden layers are no longer read.
- The eraser shows its size and shape (#43): the Eraser sheet shows it at its
  real size on screen, and Show the eraser while erasing (off by default, as
  e-ink leaves a trail of rings, #47) puts a ring under the pen.
- Phone or computer (Wi-Fi): get your notebooks and drawings onto a phone or
  computer, or add PDFs and pictures from one, with nothing to install. Open
  it from the library's menu, Export, or Add image; the reader shows a QR code
  and an address, and any phone or computer on the same Wi-Fi opens a page in
  its browser. The page lists your folders, documents and pictures, and gives
  each document as a PDF, a PNG (drawings) or its Ink Away file. PDFs and PNGs
  are made when you ask for them, a page at a time so the reader stays
  responsive, with progress and Cancel on both sides. The reader serves the
  page itself: nothing goes over the internet or through anyone's server. The
  address holds a secret that changes each time, and sharing stops when you
  close it, when the reader sleeps, when Wi-Fi goes, or after 15 minutes of
  nothing happening. The page takes Ink Away's theme colour (green on a reader
  without a colour screen).
- Adding files from the page, with "Allow adding files" on (on when opened
  from Add image, off otherwise, and switchable either way). Everything sent
  arrives in Library › Imported, each kind in its own folder: PDFs become
  notebooks you can write on in Imported › PDFs (the PDF itself is kept once),
  pictures go to Imported › Pictures, and Ink Away files to Imported ›
  Notebooks and drawings. The reader asks whether to open notebooks that
  arrive, saying where they are (notebooks arriving together share one
  question, and "Don't ask again" leaves a note). Pictures can be made smaller
  on the phone first (Original, Large, Medium or Small, showing how much
  smaller). Every file is checked by what it is, against size limits and the
  space left, and only kept once whole; an Ink Away file is read as data only
  and loses any reference to files elsewhere on the reader.
- Pictures in the library: JPEGs and PNGs in a library folder (Imported ›
  Pictures, for one) show as picture cards. Tap one to see it full screen;
  hold it to rename, move or delete it (deleted pictures wait in the trash).
- Add image has clearer choices: From this reader, Sent from your phone (the
  pictures in Imported › Pictures, as a grid), Get from your phone or computer
  (the QR code, ready to receive), Search online and Background.

### Changed
- Every menu and dialog is in Ink Away's style: messages, questions, typing a
  name, the lists of templates and notebooks, the arrowhead size and an
  export's progress. Picking a picture, a PDF or a folder is a grid with
  thumbnails, and short notes like "Nothing to undo" show at the top of the
  screen, out of the pen's way.
- Holding a card in the library or a tab in the overview opens a sheet with
  icons, and the main buttons of Add image, Settings, File, the page menu,
  Layers, the pen menu and Export have icons.
- The library bar has one + New button (drawing, notebook or folder) instead
  of three, so a folder's full name fits beside it.
- A sheet too tall for the screen, such as Settings, has arrow buttons above
  and below its scrollbar: a tap scrolls most of a screenful, where a drag on
  e-ink often moved a toggle or slider instead.
- The library's ⋯ menu is a sheet like the others, each option with a line
  saying what it does: Phone or computer (Wi-Fi), Write on a PDF from this
  reader, the order, and Trash.
- The cover style new notebooks get on Bookshelf is now set from a notebook's
  long press sheet ("Use for new notebooks", which was "Use for all") rather
  than in Settings.

### Fixed
- Kobo pen buttons did nothing with palm rejection off, the default on a Kobo
  (#13): the eraser end and the side button drew like the tip. They now do
  what Gestures and pen buttons says, with palm rejection on or off, and the
  side button's choices no longer mention a second side button Kobo pens
  don't have.
- Kobo Elipsa (the 2021 model): drawing keeps up with the pen and a finger. It
  trailed well behind, as each screen update held up the reader until the
  screen had taken it; now a helper makes the updates, with the screen's own
  handwriting mode on, as in Kobo's notebooks. Thanks to maks (#45, #48).
- The page turn buttons turn the pages of grids and sheets as well as the
  page: the library, folder icons, sent pictures, the guide, search, the trash
  and lists (#53). They did nothing there.
- Book notes after the Book notes folder (or a notes notebook) was renamed or
  moved in the library (#54): each book opens its own notes where they are now,
  instead of starting new ones in a new Book notes folder, and new books' notes
  go into the renamed folder. Notes left behind this way before are found again
  the next time their book opens them. Nothing in the notes themselves changes.
- Kobo Elipsa, Elipsa 2E and Sage: the eraser keeps up over a notebook's lines,
  a book or a picture (#47, #50). Each point asked the screen for its slower grey
  update, which held the eraser up; it now erases with the fast one, and the
  lines or picture under it show again as it lifts.
- Kobo Elipsa (the 2021 model): the highlighter and other see-through pens keep
  up with the pen too (#50). The helper that makes the screen updates now also
  makes the grey ones a stroke needs, so they no longer hold up the reader. A
  helper busy with a slow update is waited for instead of being given up, and
  after a failure the next stroke tries it again, so drawing no longer stays slow
  until Ink Away is reopened.
- A new drawing, notebook, copy or folder made while in Imported went into
  Imported; it goes in the library now, as Imported only holds what was sent.
- After picking a picture from Sent from your phone, the top of that grid
  stayed over the toolbar.

## [4.2.0] - 2026-10-17

Everything from the 4.1.0 and 4.1.1 prereleases, now tested on readers, plus
coloured library folders, typing on a physical keyboard and fixes for the
book toolbar and the Kindle Scribe's pen. Kobo Libra Colour and Kindle Scribe
testers confirmed the pen, colour and highlight fixes.

### Added
- Library folders in colour: hold a folder for Colour and icon, then pick one
  of twelve colours and, if you like, an icon for its front. The icons are
  the ones in your KOReader: its own, Ink Away's, and any SVG or PNG you put
  in the koreader/icons folder. The look is kept in the library, so updates
  leave it alone, and each folder is drawn once, so the library opens as fast
  as before. Renamed and moved folders keep their look.
- Typing on a physical keyboard: a Bluetooth or USB keyboard that KOReader has
  set up types into text boxes, with Shift, Caps Lock, Backspace, Delete, the
  arrows, Home and End, Enter for a new line and Esc to finish the box. Ctrl+Z
  and Ctrl+Y undo and redo, Ctrl+A selects all and Ctrl+C, Ctrl+X and Ctrl+V
  copy, cut and paste. When KOReader counts the keyboard, the on-screen one
  stays away, as in KOReader's own text fields.

### Fixed
- Over a book with the toolbar along the bottom, a tool's settings opened at
  the top of the screen. They now open just above the toolbar, as they open
  beside it on the other sides.
- On the Kindle Scribe a resting palm took the pen again once a book had been
  opened, until KOReader was restarted: the pen stopped being recognised near
  the hand and drew stray lines. Opening a book, the reader sleeping or some
  popups pause KOReader's input, and after that Ink Away no longer kept the pen
  and the palm apart. It now does, whatever came before.
- On KOReader 2026.07.1 and later, a touch panel that also reports a resting
  hand as a single point can no longer move or lift the pen.

## [4.1.1] - 2026-10-16 *Prerelease*

Notebooks and drawings on Bookshelf shelves with drawings in twelve frames,
pen pressure as a setting that starts off and a round of pen and page fixes.
A prerelease, as the pen and colour fixes could only be tested in the
emulator: reports from pen and colour readers are very welcome.

### Added
- Go to the contents page: in the page menu of a notebook that has one, and
  as an action for any gesture or page turn button, with Back to return.
  The guide now says how links are followed: a tap with Pan, or with a
  finger while palm rejection is on, on ink, shapes and pictures alike.
- On colour screens ink keeps its colour in KOReader's night mode: blue
  stays blue instead of turning yellow, and dark ink turns light so it reads
  on the dark page. Keep colours in night mode in Settings turns it off.
- In annotation mode the eraser takes away the highlights it crosses, as it
  does ink, in one undo step with whatever ink it cut. A long press on a
  highlight (with a finger while palm rejection is on, or with the lasso)
  offers to remove it. Until now a highlight could only go from KOReader's
  own menu once Ink Away was closed.
- The reader's page turn buttons work in Ink Away: they turn a notebook's
  pages, and the book's in annotation mode, where they did nothing before.
  Gestures and pen buttons can give them another action.
- Refresh the screen by hand: a long two-finger swipe down redraws the whole
  screen with a full refresh, so anything a quick refresh missed shows and
  the faint marks of fast drawing go. Any gesture can be set to it in
  Gestures and pen buttons, and Settings has a Refresh the screen button,
  in annotation mode too.
- The first time a finger drags on the page with palm rejection on, a note
  says why it doesn't draw: the pen draws and a finger moves the page, and
  palm rejection is in the pen menu, Pen and input. It shows once.
- Notebooks on a Bookshelf shelf. With the Bookshelf plugin installed, a
  shelf can show "Ink Away notebooks": a new shelf shows every notebook's
  cover front facing, and a tap opens it in Ink Away. Without Bookshelf
  nothing changes.
- Six cover styles for the shelf: Front page (the notebook's first page, with
  a spiral and its name on a coloured band), Hardcover, Composition book,
  Reporter pad, Kraft with window and Legal pad. The first time, your
  notebooks get a mix of all six, so you see what there is. A long press on a
  notebook on the shelf picks its style and colour, which follows its tab
  colour until you pick another; "Cover on the shelf" in a notebook's menu in
  the library does the same, and "Covers on Bookshelf" in Ink Away's settings
  sets the style new notebooks start with. A notebook keeps its cover through
  renames, moves and the trash.
- Covers are quick and never draw your strokes again. The first page on a
  cover is a picture Ink Away keeps of it as you close the notebook or turn
  from that page, only when it changed; writing on any other page leaves the
  cover alone. A notebook not opened since has its first page drawn once in
  the background, small and only while no notebook or book is open. The long
  press sheet opens at once, also for a notebook with smudges.
- Drawings on a Bookshelf shelf. A shelf can show "Ink Away drawings": each
  drawing hangs face out in a frame, and a tap opens it in Ink Away. There
  are twelve frames, from old to modern: Gilded Baroque, Louis XVI, Dutch
  Ripple, Carved Victorian, Arts and Crafts, Art Deco, Museum Mat, Floating
  Frame, Minimal Metal, Painted Box, Canvas Wrap and Instant Photo, each in a
  few finishes (gold, antique gold or silver gilt, oak or walnut, and so on).
  A new drawing gets a frame and finish at random, all twelve before any
  comes again. A long press on a drawing on the shelf picks its frame and
  finish, as does "Frame on the shelf" in a drawing's menu in the library.
  A drawing keeps its frame through renames and moves.
- The frames are as quick as the notebooks' covers: each was carved and lit
  once ahead of time and comes as small pieces that are fitted round the
  drawing, so a cover takes moments and the frame fits any drawing's shape.
  The drawing on a cover is a picture Ink Away keeps as you close it, only
  when it changed. With Bookshelf's "True cover aspect" on, the frame hugs
  the drawing in its own shape; with it off (Bookshelf's default, which shows
  every cover 2:3) the drawing fills a 2:3 frame, trimmed a little at its
  sides, so it is never stretched.

### Changed
- Pen pressure is now "Pen pressure (Beta)" in Pen and input, and starts off,
  also on readers that had it on. It shows on readers with a pen: the Kindle
  Scribe and the Kobo Elipsa, Sage, Elipsa 2E and Libra Colour. Another reader
  shows it once Ink Away has seen a pen on it. It works with Palm rejection
  on. While it is off the pen's pressure is not read at all: Pencil and
  Calligraphy keep an even width, and Ballpoint and Fountain follow your
  writing speed, as they do with a finger.

### Fixed
- A page with smudges could take ten times longer to open after an export or
  after Bookshelf covers were drawn: the smudge's drawing was left running
  slowly. It now runs at full speed whatever was drawn before.
- With "Fit the toolbar in the margin" on, the book's toolbar ended right
  where the text began. It now leaves a little space before the text.
- With the screen turned upside down (a Kobo Libra Colour held with its
  buttons on the left, for one) the page under Ink Away was dark: strokes
  showed as white boxes and the eraser drew white, over a book and in
  drawings alike. The page shows as it does the right way up.
- A page added to a book's notes named the notebook in the strip above it
  instead of its chapter, so it looked like another notebook had opened. It
  names the chapter it belongs to now.
- Opening a book's notes in a new chapter, adding a page and writing only on
  that one moved the notes to the chapter before when the notes closed, and
  the chapter opened on an empty page the next time. The chapter's page now
  stays when a page after it has notes, and goes with the empty pages after
  it when they are all left empty.
- On a pen reader a tap with the lasso did nothing (or said "Nothing inside
  the loop"), so what was cut or copied could not be pasted and a picture,
  shape or text box could not be picked out with a tap. A tap with the pen
  now does what a finger's tap does.
- A tool menu dragged out of the way went back to where it opens as soon as
  an option was picked in it, and a menu opened from it (Pen type, the colour
  wheel, a font) opened in the usual place too. Both now stay where the menu
  was dragged, kept whole on the screen; a menu opened later starts in its
  usual place.
- Over a book, Pen after the highlighter and another tool (the eraser, say)
  gave the highlighter back. It gives back the pen you had before the
  highlighter.
- On Android readers (a Boox, for one) "Nothing to undo" could start showing
  on every tap, with a finger or the pen, until Ink Away was closed. When the
  system took a touch away in the middle of a stroke, Ink Away later handed
  KOReader a finger that was no longer there, so every tap after it read as a
  two finger tap, which is Undo. A touch the system takes away now goes for
  Ink Away too.
- A shape being dragged out with a lowered opacity, or in a pale colour,
  showed a broken outline or none at all until a menu opened: the quick
  refresh that keeps the outline up with the pen shows only black and white.
  The outline is now drawn in the page's ink while it is dragged, and the
  shape takes its colour and opacity when it is placed.
- On colour e-ink a grey pen did not show while writing: the quick refresh
  used for live ink shows only black and white, and a grey has no colour to
  show. It now writes in the page's ink and turns grey when the pen lifts, as
  every pen does with "Colour while drawing" off, which on a dark paper now
  writes in white instead of black.
- Ballpoint and Fountain lines no longer turn thin when the pen lifts. A
  straight stroke is kept as its two ends, and its tapered ends' thinness was
  drawn all along it on the page, in thumbnails and in exports, so the width
  you pressed disappeared. Notes written before show at their proper width.
- Each lift of the pen drew the whole stroke again from its saved copy with
  the Ballpoint, Fountain and Calligraphy, and with the Pencil when pressure
  was on, which could make writing lag on a Kindle Scribe (with the Pencil it
  took about twenty times the rest of the lift). A lift now draws only what it
  changes: the thinning end of a Ballpoint or Fountain stroke, and nothing for
  the others. That end now shows on the screen at once; it often waited for
  the page's next full redraw before. A page full of Ballpoint or Fountain
  writing draws faster too.
- On a Kindle Scribe the ink could fall seconds behind the pen, and letters
  written quickly came out straightened. Ink Away asked the screen for a
  refresh at every point the pen reported, more than the Scribe's display can
  show, so the requests queued up. The live ink is now shown at a steady pace
  of up to fifty refreshes a second, as on colour readers.
- On a Kobo Sage or Elipsa the ink showed as scattered dots and dashes while
  writing, and the whole strokes only appeared when the screen was redrawn
  (closing the toolbar, say). Their display drops many of the tiny updates
  sent at every point of the pen. The live ink is now shown at a steady pace
  there too, and each stroke is shown whole once more as the pen lifts. Black
  ink is shown then in the same quick mode it was drawn with, so the screen is
  free sooner for the next letter.
- Closing Ink Away took the pen away from whatever had it before: another
  plugin that draws with the pen lost it until it was opened again, and with
  two Ink Away windows open (a book's notes and its annotation), closing one
  left the other without palm rejection, so the hand drew lines. Closing a
  window now gives the pen back to the one under it, or to the plugin that
  had it.
- On a Kobo the pen's eraser end highlighted and its side button did nothing,
  whatever Gestures and pen buttons said: Ink Away read a Kobo pen's buttons
  as a Kindle Scribe's. The eraser end now erases and the side button
  highlights, each as set in Gestures and pen buttons, also with
  pencil.koplugin's input.lua installed. The setting for a second side
  button is gone, as no Kobo or Kindle pen has one.
- On a Kindle Scribe with pencil.koplugin's input.lua installed, the pen's
  side button did nothing. It does what Gestures and pen buttons says again.
- On Android readers (a Boox, for one) the pen's eraser end was ignored until
  the pen had drawn once, taken for a resting hand. It erases from the first
  touch now, with KOReader 2026.08 or later. The pen's side button still
  can't work there: KOReader doesn't pass it on to plugins on Android.

## [4.1.0] - 2026-10-11 *Prerelease*

A text tool update, with fixes for colour readers and the Kindle Scribe. A
prerelease, as most of it could only be tested in the emulator: reports from
colour and pen readers are very welcome.

### Added
- Text boxes turn to any angle. While a box is open, drag the ring on the stem
  above it round its middle; it snaps to quarter turns. A box picked out with
  a hold or the lasso turns with the selection's handle and its quarter turn
  button too. A turned box is edited turned, with the caret, selection and
  grips following its lines, and pages, thumbnails and exports show it the
  same. The eraser and taps find it where it is drawn.
- Text colours. On a colour screen a word or a selection can be coloured
  (black, two greys, red, orange, green, blue, purple and up to three colours
  of your own from the colour wheel); a grey screen offers the greys.
- Highlight colours. Text highlights come in yellow (the default, which
  highlights made before take too), orange, blue, green and pink, plus up to
  three of your own; hold one you added to remove it. A grey screen keeps
  its grey, and on a dark paper a highlight is toned down so white letters
  read on it. Exports show the colours as the screen does.
- The Format sheet has tabs: Text (styles, size, colour, highlight and Plain
  to clear them), Paragraph (alignment, lists, line spacing, direction and the
  font) and Edit (copy, cut, paste, select all and today's date).
- Alignment: left, centre or right, for each box.
- Line spacing: tight, normal or loose, for each box.
- Reads down and Reads up turn a box on end, for a book's margins: a new box
  stands where it was tapped, an older one where it shows, and a line too
  long for the page there is shortened.
- The book annotation toolbar can fit in the book's margin: "Fit the toolbar
  in the margin" in Book ink settings (off by default) makes it as wide as
  the margin on its side, with its icons sized to it, so it stays clear of the
  text. It stays thick enough to tap, so a narrow margin needs widening in the
  reader's settings; PDFs and comics keep the usual toolbar.
- Checklists: a list with a box before each line. Tap a box to tick it, with
  the text open or closed (one undo step); a ticked item greys out.
- A second tap on a word in the text being written selects it, and the
  keyboard stays to type over it.

### Changed
- The Format sheet stays open while you pick options, so several can follow
  one another; Done, Format or a tap outside brings the keyboard back. The
  font can be changed there too, so it is at hand over a book while writing.
- A text box's grips are sized for a finger: about 9 mm to hit on any reader,
  just outside its corners so a tap near a letter still places the caret, and
  always whole on the screen. Dragging the band around the frame moves the box
  too.
- A tap away from a text box only closes it. It used to start a new box where
  you tapped and bring the keyboard straight back; a tap on another box still
  opens that one.

### Fixed
- On colour e-ink (Kobo Libra Colour and others) a shape being dragged out no
  longer falls behind the pen. Each move asked the screen to redraw the whole
  shape's box, and the screen queued every one of them; now each new outline
  waits for the last to show, so it stays with the pen at any size.
- On a Kindle Scribe a hand resting on the screen could draw lines, or keep the
  pen from drawing, until a stroke or two were written with the hand lifted.
  When the touch screen took the edge of the hand for a pen, Ink Away took it
  for the real pen. Only the pen's own digitizer is the pen now, and a hand on
  the screen while the side button is held is never taken for it either.
- A pen stroke that starts on a floating button (zoom, Pan, the toolbar's
  chevron, the pen or layer strip) is drawn instead of lost. A pen that lifts
  within about 1.3 mm of where it landed, and within KOReader's hold time,
  still presses the button.
- On colour e-ink, moving, resizing or turning a text box and dragging out the
  export area keep up with the finger, as shapes now do: each refresh waits
  for the panel to show the last.
- With "Erase whole strokes" on, the eraser takes a text box it touches unless
  text is protected, and a picture when "Erase pictures" is on. It used to
  leave both alone whatever the settings said. As with a filled shape, rubbing
  out writing on top of one keeps it. "Protect text from eraser" is in the
  Eraser's sheet now as well as the Text sheet.

## [4.0.1] - 2026-10-10

Two fixes for pen and colour readers.

### Fixed
- With palm rejection on (the default on pen readers), a text box's Done and
  Format buttons answered neither the pen nor a finger, so the keyboard could
  not be closed. Both work now, and a finger tapping away closes the box.
- Colour ink on colour e-ink settles to its true colour once the pen rests.
  Pale colours such as pink could stay invisible, and blue could stay cyan,
  until something else redrew the page.

## [4.0.0] - 2026-10-10

The biggest update yet: write on your books, a whole new set of pens, layers,
dark mode, paper colours, a guide and updates from inside Ink Away.

### Added

**Write on your books**
- Annotate any book KOReader opens (EPUB, MOBI, FB2, PDF, DjVu, CBZ and more):
  pen, eraser, shapes, text and pictures right on the page.
- Ink follows the text: on a reflowing book each stroke is anchored to the words
  it was written beside, so it stays with them when you change the font size,
  margins or orientation. On PDFs and comics it keeps its place on the page.
- Smart highlighter: a highlighter stroke over text becomes KOReader's own
  highlight, in the pen's colour, and shows in your highlights list. Strokes that
  run into the margin, wobble or cross lines still snap; over empty space it
  stays ink.
- Book notes: a notebook for each book, with a page per chapter, in a window
  over the page that expands to full screen.
- The annotation toolbar can sit on any side of the screen and folds away.
- Erasing over a book cuts strokes where you rub; "Erase whole strokes" brings
  the old eraser back.
- Annotations live beside the book's own KOReader data and follow the book when
  it is moved or renamed. KOReader's Reset keeps them; deleting a book, or
  "Delete all annotations on this book", puts them in the trash for 30 days.
- The book gestures are set up for you (swipe up or down the right edge, or
  two-finger swipes when those are taken), with a notice saying which you got.

**Pens**
- Pen pressure on pen readers (Kindle Scribe, Kobo stylus): the line follows
  how hard you press. Switch it in Pen and input.
- New pens: Ballpoint, Fountain and Calligraphy (with its own nib angle).
- See-through pens that blend with the page: Highlighter (text stays black on
  top), Marker and Watercolor.
- Smudge, which moves ink (and only ink) and mixes colours the way paint does.
- A compact pen case: up to 20 saved pens, each shown at its real size, "+" for
  a new pen of any kind, and hold to move, copy or remove one. New readers start
  with Fineliner, Ballpoint, Pencil, Calligraphy, Highlighter, Watercolor and
  Smudge.
- A floating pen strip with your first saved pens, and the pen's colour under
  the Pen button.

**Layers**
- Drawings can be drawn in layers, up to five. File, Layers turns them on, and
  what is drawn so far becomes the first layer.
- A small strip at the right, shown only while layers are on, adds a layer and
  picks the one to draw on; tap that one to show or hide it, rename, move,
  merge down or delete it. Turning layers off merges them into one drawing.
- Only the layer you draw on is touched: the lasso, both erasers and the paint
  bucket leave the others alone, and the eraser shows the layers under it as
  it goes. A stroke under other layers stays under them while it is drawn.
- Hidden layers are left out of exports and thumbnails.
- No layer is kept as a picture of its own, so drawing stays as fast as on a
  plain page.

**Gestures and pen buttons**
- Choose what each gesture and pen button does, from one list of actions, with
  a warning when two would clash.
- By default, holding the pen's side button turns it into a highlighter.

**Look**
- Dark mode for Ink Away's toolbars, menus and library: Light, Dark or
  following KOReader's night mode. Your page and colours are never changed.
- Paper colours: twelve papers on colour screens (cream, sandpaper, legal pad,
  kraft, blueprint, chalkboard and more) and white or black on grey ones. The
  ruling and grid take the paper's shade so they always show, black ink and text
  turn white on a dark paper, and exports come out on the same paper.

**Help**
- A guide: short cards on what a glance doesn't show, by topic, each with
  "Show me".
- A notice the first time Ink Away opens, with the book gestures you got.
- Test pen and touch, in Settings: shows how your pen, its buttons and your hand
  arrive, handy for bug reports.
- Check for updates: Settings, Updates shows the latest release and, apart from
  it, any newer prerelease, with their notes, and installs them after checking
  the download. Once a day, only on Wi-Fi that is already on, Ink Away looks by
  itself and puts a dot on the Settings button when there is something new. You
  can always go from a prerelease back to the latest release, never to an older
  one.

**Android and Boox**
- On a Boox, Ink Away asks the screen for its fast refresh while you draw.
- On Android readers whose pen KOReader still reports as a finger (before
  KOReader 2026.08), the pen draws again instead of scrolling the page, and a
  tip explains slow drawing on readers that need a setting changed.

### Changed
- Settings are tidier: pen settings live in Pen and input, every setting is in
  one place, and Settings fits a Paperwhite without scrolling.
- Watercolor is smoother and three times faster.
- See-through pens on grey e-ink refresh only what changed as you draw.

### Removed
- Acrylic and Stipple are no longer in the pen picker (drawings that use them
  still show them).

### Fixed
- A stroke ends exactly where the pen lifted (it could stop short).
- A quick drag on a slider no longer moves the whole menu.

### For developers
- The code passes luacheck, and the tests (about 3,800 checks, many on
  KOReader's real drawing, zip and network code) run on every push.

## [3.3.0] - 2026-10-05

Ink Away becomes a notebook app: a library, a binder-style browser, search, a
trash, links, a contents page, and handwriting you can turn into text.

### Added
- No more Save button: every drawing and notebook is its own file and saves
  itself. The File menu has rename, duplicate, export and new.
- A library with folders, thumbnails and + Drawing / + Notebook / + Folder.
- Browse: a folder's notebooks as coloured tabs beside their pages, like a
  binder. Star pages, filter by stars, move or copy pages between notebooks.
- Search by name, or inside pages for typed and converted text.
- A trash: deleted notebooks, drawings, folders and pages wait 30 days.
- Choose what Ink Away opens on: the last document, the library or your
  notebooks.
- Page titles, stars and per-page paper; new papers and planners (handwriting
  practice, checklist, storyboard, music, daily, weekly, monthly, meeting notes,
  habit tracker and more).
- Page templates, links between pages and notebooks, and a contents page built
  from your titled pages.
- PDF export with bookmarks and working links, and a whole folder as one PDF.
- Convert to text: lasso printed handwriting and it becomes a text box, read on
  the device. Nothing is sent anywhere.
- One selection for strokes, shapes, pictures and text: move, resize, rotate,
  flip, duplicate, recolour, cut, copy and paste across pages and notebooks.
- Hold to straighten a line, box, ellipse or triangle at the end of a stroke.
- An eraser mode that removes whole strokes.
- Gestures: two-finger tap to undo, double tap to redo, two-finger swipes to
  turn pages or open your notebooks; hold Prev or Next for the first or last
  page.
- A theme colour on colour screens, and colour ink while you draw.

### Changed
- Lasso has its own toolbar button; Pan is a round button above the zoom
  control.
- Saving big notebooks is about 90% faster, drawing 12-28% faster per point,
  with fewer flashes everywhere.
- Android: far fewer screen refreshes while drawing.

### Fixed
- Undo puts a moved selection back; erased shapes are no longer picked up.
- Long menus on small or landscape screens slide over the toolbar instead of
  scrolling.

## [3.2.0] - 2026-10-02

Everything since 3.1.0 in one release.

### Added
- Landscape mode, remembered between sessions, with landscape exports.
- Copy, cut and paste in text boxes, using KOReader's clipboard.
- A background remover for pictures.

### Changed
- Colour screens draw much faster: ink shows in black at once and settles to
  colour when you pause.
- Menus open about 40% faster, and landscape is as fast as portrait.

### Fixed
- Small handwriting no longer turns into straight lines, and quick writing no
  longer joins neighbouring letters. On Kindle Scribe, strokes no longer join
  when your hand rests on the screen.
- Exporting long PDFs no longer crashes: pages are written one at a time, with a
  progress bar you can stop.
- The eraser no longer removes notebook lines.
- Typing no longer zooms the page when you tap away, and toolbar taps no longer
  lag after closing a menu.

## [3.1.3] - 2026-09-28 *Prerelease*

### Changed
- Landscape rebuilt to be as fast as portrait on readers that turn the screen
  in software.
- Grid options moved to their own panel, so Settings fits without scrolling.

### Fixed
- Reopening Ink Away no longer stacks a second canvas over the old one.
- Online picture search: a tap-to-add crash and searching again.

## [3.1.2] - 2026-09-26 *Prerelease*

### Added
- A pen input test in Settings, for stylus users.

### Changed
- Faster landscape drawing, and the grid no longer slows drawing.

## [3.1.1] - 2026-09-26 *Prerelease*

### Added
- Landscape orientation.
- An early background remover for pictures.

### Fixed
- A crash when tapping a picture in the online picture browser, and editing the
  search term there.

## [3.1.0] - 2026-09-25

### Added
- Add pictures: pick a file or search Wikimedia Commons or Openverse without
  leaving Ink Away (online only when you search).
- The pen's side button switches to the lasso.
- Save a drawing as a Bookshelf plugin ornament.

### Fixed
- Smoother colour panel, more reliable palm rejection, menus that no longer
  stay after closing, and the notebook bar's font.

## [3.0.0] - 2026-09-22

### Added
- Palm rejection: rest your hand while you write. On by default on Kindle
  Scribe and reMarkable, a switch away on Kobo and other pen readers. The rear
  eraser and the side button keep working.
- Hide the toolbar for full-screen drawing.

### Changed
- Every tool menu redesigned, and the canvas now runs edge to edge.
- Zoom moved to a floating control that fades when the pen comes near.
- A cleaner Shapes menu with large icons and one Fill switch.
- The canvas no longer slows down as strokes pile up; lower memory, quicker
  undo, smoother panning and zooming.

## [2.3.0] - 2026-09-21

### Changed
- Faster tool menus, drawing and undo, and memory reclaimed without a restart.

### Fixed
- A consistent notebook interface, and a crash in Settings.

## [2.2.3] - 2026-09-20

### Changed
- Palm rejection is steadier and on by default on pen devices.
- A redesigned drawing interface: full-bleed canvas, floating zoom and a
  collapsible toolbar.

## [2.2.2] - 2026-09-18

### Added
- An on-device pen diagnostic.

## [2.2.1] - 2026-09-18

### Added
- Palm rejection for pen devices.

## [2.2.0] - 2026-09-17

### Added
- Pictures: as many as you like, with move, resize, rotate, flip, duplicate and
  bring to front.
- Shape assist turns rough strokes into clean, editable lines, rectangles,
  circles and triangles.
- Tap or hold any shape to move, rotate, flip, duplicate, recolour, resize or
  delete it.

### Changed
- The paint bucket's fill stays with its shape; faster shape and picture
  dragging.

## [2.1.2] - 2026-09-17

### Added
- First versions of pictures on the canvas, shape assist and fill-to-shape,
  finished in 2.2.0.

## [2.1.1] - 2026-09-14

### Fixed
- Toolbar icons showing as warning triangles on a first install on some devices
  (notably Kindle Scribe).

## [2.1.0] - 2026-09-13

### Added
- Text notes: text boxes with bold, italic, underline, strikethrough,
  highlight, sizes and lists, a font picker that previews each font, snapping to
  the ruling, word-by-word undo, and an option to keep text safe from the eraser.
- A redesigned toolbar with icons, and a Redo button.

### Changed
- Notebook ruling style, spacing and strength are remembered for the next
  notebook.

### Fixed
- Reopening a text box no longer shifts it; the eraser and text look the same
  on screen and in exports.

## [2.0.2] - 2026-09-13

### Added
- First versions of text notes and the icon toolbar, finished in 2.1.0.

## [2.0.1] - 2026-09-12

### Fixed
- Shapes no longer get dropped or changed when you switch tools quickly.
- A steadier lasso, without the extra popup after selecting.

## [2.0.0] - 2026-09-12

### Added
- Notebook mode: multi-page notebooks, or any PDF opened as a notebook to write
  on. Lined, grid, dotted, margin and Cornell paper.
- Page turning, a page jump and a thumbnail overview; duplicate, reorder and
  delete pages.
- Export a notebook as a real PDF: all pages, the written ones or a range, with
  optional page numbers.
- Lasso select: draw a loop around ink, shapes or fills, then move, duplicate or
  delete them.

### Changed
- Separate folders for drawings, notebooks and their projects; existing files
  are sorted into them once, with nothing deleted.
- Ink Away sits at the top of the Tools menu.

## [1.5.0] - 2026-09-11

### Added
- The first notebook mode, with PDF import and export (completed in 2.0.0).

## [1.4.0] - 2026-09-10

### Added
- Colour ink on colour screens, a colour wheel and saved colour swatches.

### Changed
- The eraser leaves a background picture alone by default, with a switch to
  erase it too.

## [1.3.3] - 2026-09-10

### Fixed
- The brush maker shows its title and buttons as soon as it opens.

## [1.3.2] - 2026-09-10

### Fixed
- Shapes vanishing when lifting the pen was taken for a swipe; arrows can be
  picked up by their heads.

## [1.3.1] - 2026-09-09

### Fixed
- Faster symmetry, background loading, crop dragging and custom brushes.

## [1.3.0] - 2026-09-09

### Added
- Symmetry (vertical, horizontal, four-way), a brush maker, a background
  picture to draw over, arrows, area export and an optional ghosting clean-up.

### Changed
- A tidier settings menu; the grid stays out of the eraser and the export.

## [1.2.2] - 2026-09-09

### Fixed
- The eraser ignores the pen style; grid and performance fixes, a default save
  folder and a cleaner exit.

## [1.2.1] - 2026-09-09

### Added
- Grid styles, and richer brush textures.

## [1.2.0] - 2026-09-09

### Added
- Shapes, colour, the paint bucket and shape editing.

## [1.1.3] - 2026-09-09

### Added
- The paint bucket's own colour and opacity.

## [1.1.2] - 2026-09-09

### Added
- Shape editing, rotation and a paint bucket.

## [1.1.1] - 2026-09-08

### Added
- The shapes tool and pen colour.

## [1.1.0] - 2026-09-08

### Added
- Pen colour and eraser size.

### Changed
- Much faster zoom and panning.

## [1.0.0] - 2026-09-08

First stable version.

## [0.0.1] - 2026-09-08

The first public release.

[Unreleased]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v4.9.0...HEAD
[4.9.0]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v4.8.0...v4.9.0
[4.8.0]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v4.7.0...v4.8.0
[4.7.0]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v4.6.0...v4.7.0
[4.6.0]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v4.5.4...v4.6.0
[4.5.4]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v4.5.3...v4.5.4
[4.5.3]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v4.5.2...v4.5.3
[4.5.2]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v4.5.1...v4.5.2
[4.5.1]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v4.5.0...v4.5.1
[4.5.0]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v4.4.0...v4.5.0
[4.4.4]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v4.4.3...v4.4.4
[4.4.3]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v4.4.2...v4.4.3
[4.4.2]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v4.4.1...v4.4.2
[4.4.1]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v4.4.0...v4.4.1
[4.4.0]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v4.3.0...v4.4.0
[4.3.0]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v4.2.0...v4.3.0
[4.2.0]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v4.1.1...v4.2.0
[4.1.1]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v4.1.0...v4.1.1
[4.1.0]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v4.0.1...v4.1.0
[4.0.1]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v4.0.0...v4.0.1
[4.0.0]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v3.3.0...v4.0.0
[3.3.0]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v3.2.0...v3.3.0
[3.2.0]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v3.1.3...v3.2.0
[3.1.3]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v3.1.2...v3.1.3
[3.1.2]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v3.1.1...v3.1.2
[3.1.1]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v3.1.0...v3.1.1
[3.1.0]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v3.0.0...v3.1.0
[3.0.0]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v2.3.0...v3.0.0
[2.3.0]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v2.2.3...v2.3.0
[2.2.3]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v2.2.2...v2.2.3
[2.2.2]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v2.2.1...v2.2.2
[2.2.1]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v2.2.0...v2.2.1
[2.2.0]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v2.1.2...v2.2.0
[2.1.2]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v2.1.1...v2.1.2
[2.1.1]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v2.1.0...v2.1.1
[2.1.0]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v2.0.2...v2.1.0
[2.0.2]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v2.0.1...v2.0.2
[2.0.1]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v2.0.0...v2.0.1
[2.0.0]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v1.5.0...v2.0.0
[1.5.0]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v1.4.0...v1.5.0
[1.4.0]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v1.3.3...v1.4.0
[1.3.3]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v1.3.2...v1.3.3
[1.3.2]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v1.3.1...v1.3.2
[1.3.1]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v1.3.0...v1.3.1
[1.3.0]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v1.2.2...v1.3.0
[1.2.2]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v1.2.1...v1.2.2
[1.2.1]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v1.2.0...v1.2.1
[1.2.0]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v1.1.3...v1.2.0
[1.1.3]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v1.1.2...v1.1.3
[1.1.2]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v1.1.1...v1.1.2
[1.1.1]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v1.1.0...v1.1.1
[1.1.0]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v1.0.0...v1.1.0
[1.0.0]: https://github.com/EmirErtorer/ink-away.koplugin/compare/v0.0.1...v1.0.0
[0.0.1]: https://github.com/EmirErtorer/ink-away.koplugin/releases/tag/v0.0.1
