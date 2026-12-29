--[[
Real-blitter test: a piece of a scaled page drawn alone is, to the pixel, that
piece of the whole page scaled (ink/scaler.lua), and erasing on a page shown whole
leaves the screen as a full redraw would, with nothing left to scale afterwards.
On both buffer types, every rotation, shrunk and enlarged.
Run from an emulator's KOReader folder:  ./luajit <repo>/tests/realbb/exactpiece.lua <repo>
]]
local REPO = arg[1]
require("ffi/loadlib")
local BB = require("ffi/blitbuffer")
package.path = REPO .. "/?.lua;" .. REPO .. "/tests/mock/?.lua;" .. package.path
_G.G_reader_settings = { data = require("testenv").settings(),
    readSetting = function(self, k) return self.data[k] end,
    saveSetting = function(self, k, v) self.data[k] = v end,
    isTrue = function(self, k) return self.data[k] == true end, nilOrTrue = function() return true end }
local Mupdf = require("ffi/mupdf")
package.loaded["ui/renderimage"] = setmetatable({
    scaleBlitBuffer = function(_, bb, w, h)
        if not w or not h or (bb:getWidth() == w and bb:getHeight() == h) then return bb end
        return Mupdf.scaleBlitBuffer(bb, w, h)
    end,
}, { __index = require("ui/renderimage") })
require("ui/widget/button").paintTo = function() end
package.loaded["ffi/blitbuffer"] = BB
local ffi = require("ffi")
local Device = require("device")
local UIManager = require("ui/uimanager")

local checks, failures = 0, 0
local function ok(c, m) checks = checks + 1; if not c then failures = failures + 1; print("FAIL: " .. m) end end
local function bytes(bb) return ffi.string(bb.data, bb.stride * bb.h) end

G_reader_settings.data.inkaway_nb_fit_page = true
for _i, typ in ipairs({ BB.TYPE_BB8, BB.TYPE_BBRGB32 }) do
    for rot = 0, 3 do
        local tag = (typ == BB.TYPE_BB8 and "grey" or "colour") .. ", turned " .. rot
        local W, H = 600, 800
        local pw, ph = W, H
        if rot % 2 == 1 then W, H = H, W end
        Device.screen.bb = BB.new(pw, ph, typ)
        Device.screen.bb:setRotation(rot)
        Device.screen:setSize(W, H)
        UIManager.reset()
        local view = dofile(REPO .. "/ink/view.lua"):new{}
        UIManager:show(view)
        view:newNotebook("music", require("testenv").libraryDir() .. "/exact" .. typ .. rot)
        view:paintTo(Device.screen.bb, 0, 0)
        local v = view.view
        local function whole(what)
            local live = bytes(view.area_bb)
            view:renderView()
            ok(bytes(view.area_bb) == live, tag .. ": " .. what .. " leaves what a full redraw shows")
        end
        local function stroke(tool, dy)
            view:setTool(tool)
            local x0, y0 = v.area_x + v.area_w * 0.2, v.area_y + v.area_h * 0.5 + dy
            local w = v.area_w * 0.6
            view:onIaTouch(nil, { pos = { x = x0, y = y0 } })
            for i = 1, 60 do
                view:onIaPan(nil, { pos = { x = x0 + w * i / 60, y = y0 + math.sin(i / 5) * 60 } })
            end
            view:onIaPanRelease(nil, { pos = { x = x0 + w, y = y0 } }); view:flushPending()
        end
        local fit = v.zoom
        ok(math.abs(fit - 1) > 1e-6, tag .. ": the page is shown scaled")
        for _j, zoom in ipairs({ fit, 1.37, 2.9 }) do
            v.zoom = zoom
            v.pan_x, v.pan_y = zoom == fit and v.pan_x or 41.3, zoom == fit and v.pan_y or 77.7
            require("ink/geom").clampPan(v)
            local z = ("%s at %.2f"):format("", zoom)
            view:renderView()
            local before = bytes(view.area_bb)
            for k = 1, 25 do
                local x, y = math.random(-20, v.area_w), math.random(-20, v.area_h)
                view:renderViewRect(x, y, x + math.random(1, 90), y + math.random(1, 90))
            end
            ok(bytes(view.area_bb) == before, tag .. z .. ": pieces of the page fall where they are")
            stroke("pen", 0); view:renderView()
            stroke("erase", 8)
            ok(view._rescale == nil, tag .. z .. ": no whole-page scaling is left for later")
            whole("erasing" .. z)
            view.symmetry = "quad"
            stroke("pen", -20); view:renderView()
            stroke("erase", -14); whole("erasing mirrored" .. z)
            view.symmetry = "off"
        end
        view:onCloseWidget()
    end
end
print(("realbb exactpiece: %d checks, %d failures"):format(checks, failures))
require("testenv").cleanup()
os.exit(failures == 0 and 0 or 1)
