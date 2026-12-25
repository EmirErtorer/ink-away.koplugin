-- Page turners (#132), in KOReader's real emulator: keys and KOReader's page turn
-- action sent the way KOReader sends them (UIManager to the window on top, its
-- key bindings, its Dispatcher), to the real view with a notebook open:
--   * the page turn keys, also on a reader that had no keys when Ink Away opened
--     (a keyboard or page turner connected later);
--   * the arrow keys and volume keys, and their settings;
--   * the "Turn pages" action of a Bluetooth plugin or Hotkeys;
--   * the arrows move in a text box being typed in, not the page;
--   * over a book, the same keys turn the book's page.
-- Run (the test runner does this):  cd <emulator>/koreader && ./luajit <repo>/tests/realbb/pagekeys.lua <repo>
local REPO = arg[1] or "."
require("setupkoenv")
local ffi = require("ffi")
ffi.cdef[[int setenv(const char *name, const char *value, int overwrite);]]
local lfs = require("libs/libkoreader-lfs")
local tmp = os.tmpname(); os.remove(tmp); assert(lfs.mkdir(tmp))
ffi.C.setenv("KO_HOME", tmp, 1)
ffi.C.setenv("SDL_VIDEODRIVER", "dummy", 1)
_G.G_defaults = require("luadefaults"):open()
G_reader_settings = require("luasettings"):open(tmp .. "/settings.reader.lua")
local Device = require("device")
require("document/canvascontext"):init(Device)
local UIManager = require("ui/uimanager")
local Event = require("ui/event")
local Key = require("device/key")
package.path = REPO .. "/?.lua;" .. package.path
G_reader_settings:saveSetting("inkaway_library_dir", tmp .. "/lib")
G_reader_settings:saveSetting("inkaway_session_migrated", true)
G_reader_settings:saveSetting("inkaway_welcome_seen", true)
lfs.mkdir(tmp .. "/lib")
local Notebook = require("ink/notebook")
local Project = require("ink/project")
local Screen = Device.screen

local checks, failures = 0, 0
local function ok(c, what) checks = checks + 1; if not c then failures = failures + 1; print("FAIL: " .. what) end end

local nb = Notebook.new(Screen:getWidth(), Screen:getHeight(), { style = "lines", size = 40 })
for _ = 2, 6 do nb:addPage() end
nb.index = 1
local path = tmp .. "/lib/turns.inkaway"
assert(Project.saveNotebook(nb, path))

-- a key as KOReader's Input makes it, sent the way UIManager sends it
local function press(name) UIManager:sendEvent(Event:new("KeyPress", Key:new(name, {}))) end

-- a reader with no keys when Ink Away opens: a page turner connected afterwards
local hasKeys = Device.hasKeys
Device.hasKeys = function() return false end
local view = dofile(REPO .. "/ink/view.lua"):new{}
UIManager:show(view)
Device.hasKeys = hasKeys
ok(view:openDocument(path), "the notebook opens")
local function page() return view.notebook.index end

press("RPgFwd"); ok(page() == 2, "page forward key: next page (" .. page() .. ")")
press("LPgFwd"); ok(page() == 3, "the other page forward key too")
press("RPgBack"); ok(page() == 2, "page back key: previous page")
press("Right"); ok(page() == 3, "Right arrow: next page")
press("Down"); ok(page() == 4, "Down arrow: next page")
press("Left"); ok(page() == 3, "Left arrow: previous page")
press("Up"); ok(page() == 2, "Up arrow: previous page")
press("VMinus"); ok(page() == 3, "volume down: next page, the default")
press("VPlus"); ok(page() == 2, "volume up: previous page")

-- the settings
view:setSetting("inkaway_keys_volume", "up")
press("VPlus"); ok(page() == 3, "volume up set as next page")
view:setSetting("inkaway_keys_volume", "off")
press("VPlus"); press("VMinus"); ok(page() == 3, "volume keys off: no turn")
view:setSetting("inkaway_keys_arrows", false)
press("Right"); press("Left"); ok(page() == 3, "arrows off: no turn")
view:setSetting("inkaway_keys_arrows", nil); view:setSetting("inkaway_keys_volume", nil)

-- the page turn buttons' actions, chosen in Gestures and pen buttons
local b = view:gestureBindings()
b.key_fwd, b.key_back = "prev_page", "next_page"
press("RPgFwd"); ok(page() == 2, "the forward button set to Previous page")
b.key_fwd, b.key_back = "next_page", "prev_page"

-- KOReader's "Turn pages" action, as a Bluetooth plugin or Hotkeys runs it
local Dispatcher = require("dispatcher")
Dispatcher:init()
-- (KOReader runs it only with a book open: Ink Away opened from a book's reader)
local ReaderUI = require("apps/reader/readerui")
Dispatcher:execute({ page_jmp = 1 })
ok(page() == 2, "from the file manager KOReader does not run Turn pages at all")
ReaderUI.instance = {}
Dispatcher:execute({ page_jmp = 1 })
ok(page() == 3, "the Turn pages action, +1: next page (" .. page() .. ")")
Dispatcher:execute({ page_jmp = -1 })
ok(page() == 2, "the Turn pages action, -1: previous page")
ReaderUI.instance = nil
UIManager:sendEvent(Event:new("GotoViewRel", 1))
ok(page() == 3, "GotoViewRel sent to the window on top: next page")

-- typing in a text box: the arrows move in the text (view/keys.lua takes them
-- first); a page key or page turner turns the page, as the reader's buttons did
view.editing_text = true
local typed = {}
local typeKey = view.typeKey
view.typeKey = function(_, key) typed[#typed + 1] = key.key; return key.key == "Right" end
press("Right")
ok(page() == 3 and typed[1] == "Right", "typing: the Right arrow goes to the text box, no turn")
view.typeKey = typeKey
view.editing_text = nil

-- the sheet builds with the new rows (on a reader with no keys too)
view:openGestureSettings()
ok(view._gestures_dialog ~= nil, "Gestures and pen buttons opens")
local shown = {}
local function walk(w, seen)
    if type(w) ~= "table" or seen[w] then return end
    seen[w] = true
    if type(w.text) == "string" then shown[w.text] = true end
    if type(w.label) == "string" then shown[w.label] = true end
    for k, v in pairs(w) do if k ~= "parent" and k ~= "show_parent" and type(v) == "table" then walk(v, seen) end end
end
walk(view._gestures_dialog, {})
ok(shown["Page turn button forward"] and shown["Arrow keys turn pages"] and shown["Volume keys turn pages"],
    "it shows the page turn buttons, the arrows and the volume keys")
view:closeSheet("_gestures_dialog")
UIManager:close(view)

-- over a book: the same keys and action turn the book's page
local ReaderInkView = require("ink/reader/inkview")
local turns = {}
local rv = setmetatable({ getSetting = function() return nil end, turnPage = function(_, d) turns[#turns + 1] = d end,
    booxInkRelease = function() end, gestureBindings = function() return { key_fwd = "next_page", key_back = "prev_page" } end },
    { __index = ReaderInkView })
rv:onGotoViewRel(1); rv:onIaArrowBack(); rv:onIaVolDown(); rv:onIaKeyBack()
ok(table.concat(turns, ",") == "1,-1,1,-1", "over a book they turn the book's page (" .. table.concat(turns, ",") .. ")")

print(("pagekeys: %d checks, %d failures"):format(checks, failures))
os.exit(failures == 0 and 0 or 1)
