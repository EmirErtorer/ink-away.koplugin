-- Eraser vs notebook ruling on KOReader's REAL blitter, colour (RGB32, like the
-- Kobo Libra Colour) and grey (BB8). The ruling is part of the paper: neither the
-- normal eraser nor "Erase pictures" may remove it -- live, after the stroke
-- commits, after a recompose, or in the page-overview thumbnail.
-- Run (the test runner does this):  cd <emulator>/koreader && ./luajit <repo>/tests/realbb/eraser.lua <repo>
local REPO = arg[1] or "."
require("ffi/loadlib")
local BB = require("ffi/blitbuffer")
package.path = REPO .. "/?.lua;" .. REPO .. "/tests/mock/?.lua;" .. package.path
_G.G_reader_settings = { data = require("testenv").settings(),
    readSetting = function(self, k) return self.data[k] end,
    saveSetting = function(self, k, v) self.data[k] = v end,
    isTrue = function(self, k) return self.data[k] == true end, nilOrTrue = function() return true end }
-- (the page is scaled when it is shown whole, #64: mupdf's own scaler, as
-- KOReader's RenderImage uses, not the mock's blank buffer)
do
    local Mupdf = require("ffi/mupdf")
    package.loaded["ui/renderimage"] = setmetatable({
        scaleBlitBuffer = function(_, bb, w, h)
            if not w or not h or (bb:getWidth() == w and bb:getHeight() == h) then return bb end
            return Mupdf.scaleBlitBuffer(bb, w, h)
        end,
    }, { __index = require("ui/renderimage") })
end
local Device = require("device")
local UIManager = require("ui/uimanager")

local checks, failures = 0, 0
local function ok(c, what) checks = checks + 1; if not c then failures = failures + 1; print("FAIL: " .. what) end end
local function grey(bb, x, y) return bb:getPixel(x, y):getColorRGB32().r end

for _, typ in ipairs({ BB.TYPE_BBRGB32, BB.TYPE_BB8 }) do
    for _, hard in ipairs({ false, true }) do
      -- the page filling the width (1:1) and shown whole (scaled, #64)
      for _, whole in ipairs({ false, true }) do
        local tag = (typ == BB.TYPE_BBRGB32 and "colour" or "grey") .. (hard and " / Erase pictures" or " / normal eraser")
            .. (whole and " / whole page" or "")
        G_reader_settings.data.inkaway_nb_fit_page = whole
        local W, H = 1264, 1680
        Device.screen.bb = BB.new(W, H, typ)
        Device.screen:setSize(W, H)
        Device.hasColorScreen = function() return typ == BB.TYPE_BBRGB32 end
        Device.input.wacom_protocol = false
        G_reader_settings.data.inkaway_erase_bg = hard
        UIManager.reset()
        local view = dofile(REPO .. "/ink/view.lua"):new{}
        UIManager:show(view)
        view:startNotebook({ style = "lines", size = 40, strength = 45 })
        local v = view.view
        local ry
        for y = 100, 400 do if grey(view.canvas_bb, 300, y) < 250 then ry = y; break end end
        local rule = ry and grey(view.canvas_bb, 300, ry)
        ok(rule and rule < 250, tag .. ": the page has ruling")
        local function scr(cx, cy) return v.area_x + (cx - v.pan_x) * v.zoom, v.area_y + (cy - v.pan_y) * v.zoom end
        local x0, y = scr(200, ry)
        local x1 = scr(400, ry)
        local ax = math.floor(scr(300, ry) - v.area_x)
        local ay = math.floor(y - v.area_y)
        -- what the screen shows there before any ink (the ruling, scaled with the page)
        view:renderView()
        local shown = grey(view.area_bb, ax, ay)
        ok(shown < 250 and shown > 20, tag .. ": the screen shows the ruling there before any ink (" .. shown .. ")")
        local function stroke(tool)
            view:setTool(tool)
            view:onIaTouch(nil, { pos = { x = x0, y = y } })
            for x = x0, x1, 4 do view:onIaPan(nil, { pos = { x = x, y = y } }) end
        end
        stroke("pen")
        view:onIaPanRelease(nil, { pos = { x = x1, y = y } }); view:flushPending()
        ok(grey(view.canvas_bb, 300, ry) == 0, tag .. ": ink covers the ruling")
        stroke("erase")
        -- (scaled, the live erase may land the ruling a pixel off within the
        -- erased rect: the lift scales the page whole again, checked below)
        local live = grey(view.area_bb, ax, ay)
        ok(grey(view.canvas_bb, 300, ry) == rule and (live == shown or (whole and live > 20)),
            tag .. ": live erase reveals the ruling")
        view:onIaPanRelease(nil, { pos = { x = x1, y = y } }); view:flushPending()
        ok(grey(view.canvas_bb, 300, ry) == rule, tag .. ": committed erase keeps the ruling")
        UIManager.fireScheduled()   -- (the eraser rests: a scaled page is scaled whole again)
        ok(grey(view.area_bb, ax, ay) == shown, tag .. ": once the eraser rests the screen shows the ruling exactly as before")
        view:composeCanvas(); view:renderView()
        ok(grey(view.canvas_bb, 300, ry) == rule and grey(view.area_bb, ax, ay) == shown,
            tag .. ": the ruling survives a recompose")
        view:nbSyncOut()
        local scratch = BB.new(v.canvas_w, v.canvas_h, typ)
        view:composeInto(scratch, view.notebook.pages[view.notebook.index].ops, nil, view.notebook.template)
        ok(grey(scratch, 300, ry) == rule, tag .. ": the page thumbnail keeps the ruling")
        scratch:free()
        view:onCloseWidget()
      end
    end
end
-- An eraser that leaves the glass for a moment: the lift must not scale the
-- whole page (slow on a large screen, and the pen waits for it), nor later: each
-- piece is scaled exactly (see exactpiece.lua). Where that can't be done it happens
-- once, when the eraser rests, and never under a stroke.
for _, exact in ipairs({ true, false }) do
    local Scaler = require("ink/scaler")
    local piece = Scaler.piece
    if not exact then Scaler.piece = function() return nil end end
    G_reader_settings.data.inkaway_nb_fit_page = true
    Device.screen.bb = BB.new(1264, 1680, BB.TYPE_BB8)
    Device.screen:setSize(1264, 1680)
    UIManager.reset()
    local view = dofile(REPO .. "/ink/view.lua"):new{}
    UIManager:show(view)
    view:newNotebook("music", require("testenv").libraryDir() .. "/lifts" .. tostring(exact))
    ok(math.abs(view.view.zoom - 1) > 1e-6, "lifts: the page is shown scaled")
    view:setTool("erase")
    local whole, orig = 0, view.renderView
    view.renderView = function(self) whole = whole + 1; return orig(self) end
    local y = view.view.area_y + 500
    for i = 0, 5 do
        view:onIaTouch(nil, { pos = { x = 200 + i * 100, y = y } })
        for x = 1, 80, 8 do view:onIaPan(nil, { pos = { x = 200 + i * 100 + x, y = y } }) end
        view:onIaPanRelease(nil, { pos = { x = 280 + i * 100, y = y } }); view:flushPending()
    end
    ok(whole == 0, "lifts: six lifts scale the page whole no time (" .. whole .. ")")
    view:onIaTouch(nil, { pos = { x = 300, y = y + 200 } })
    view:runRescale()
    ok(whole == 0 and (view._rescale ~= nil) == not exact, "lifts: nor while the eraser is down; it waits")
    view:onIaPanRelease(nil, { pos = { x = 300, y = y + 200 } }); view:flushPending()
    UIManager.fireScheduled()
    ok(whole == (exact and 0 or 1) and view._rescale == nil,
        "lifts: " .. (exact and "nothing is left" or "once") .. " when it rests (" .. whole .. ")")
    view:onCloseWidget()
    Scaler.piece = piece
end
G_reader_settings.data.inkaway_nb_fit_page = nil
print(("realbb eraser: %d checks, %d failures"):format(checks, failures))
require("testenv").cleanup()
os.exit(failures == 0 and 0 or 1)
