-- A sync in KOReader's REAL background process, as on Android (#131), where
-- os.execute goes through Java and ends a forked process at once:
--   * a sync whose requests fail waits and tries again, and says what was wrong;
--   * a renewed sign-in is saved without starting a program;
--   * a process that ends without a result: a sync the person asked for is done in
--     KOReader's own process, an automatic one says how far it had come.
-- Run (the test runner does this):  cd <emulator>/koreader && ./luajit <repo>/tests/realbb/syncprocess.lua <repo>
local REPO = arg[1] or "."
require("ffi/loadlib")
local ffi = require("ffi")
require("ffi/posix_h")
local util = require("ffi/util")
package.path = REPO .. "/?.lua;" .. REPO .. "/tests/mock/?.lua;" .. package.path
require("testenv")
local BASE = (os.getenv("INKAWAY_TMP") or "/tmp") .. "/inkaway-syncproc-" .. os.time()
local execute = os.execute
execute("mkdir -p '" .. BASE .. "/data/ink away' '" .. BASE .. "/data/settings' '" .. BASE .. "/run'")
package.loaded["datastorage"] = { getDataDir = function() return BASE .. "/data" end,
    getSettingsDir = function() return BASE .. "/data/settings" end }
local SETTINGS = {}
_G.G_reader_settings = { readSetting = function(_, k) return SETTINGS[k] end,
    saveSetting = function(_, k, v) SETTINGS[k] = v end }
package.loaded["ui/network/manager"] = { isOnline = function() return true end }

-- a clock of our own: jobs run in order, waiting for real between looks
local jobs = {}
package.loaded["ui/uimanager"] = {
    scheduleIn = function(_, s, fn) jobs[#jobs + 1] = { s, fn } end,
    unschedule = function() end, nextTick = function(_, fn) jobs[#jobs + 1] = { 0, fn } end }
local function runUntil(cond, limit)
    local t0 = os.time()
    while not cond() and os.time() - t0 < limit do
        local j = table.remove(jobs, 1)
        if j then util.usleep(math.min(j[1], 0.1) * 1e6); j[2]() else util.usleep(1e4) end
    end
    return cond()
end

local checks, failures = 0, 0
local function ok(c, what) checks = checks + 1; if not c then failures = failures + 1; print("FAIL: " .. what) end end

-- Android's os.execute: fine in KOReader, the end of a process forked from it
local me = ffi.C.getpid()
local started = 0
os.execute = function() -- luacheck: ignore 122
    started = started + 1
    if ffi.C.getpid() ~= me then ffi.C.kill(ffi.C.getpid(), 9) end
    return 0
end
package.loaded.android = {}

local Account = require("ink/sync/account")
local Http = require("ink/sync/http")
local Errors = require("ink/sync/errors")
local Manager = require("ink/sync/manager")
local Runner = require("ink/sync/runner")

SETTINGS.inkaway_sync_dropbox_key = "abcdefgh12345678"
Account.save(Manager.dir(), { provider = "dropbox", refresh_token = "r", access_token = "a", expires_at = os.time() + 9999 })
ok(started == 0, "the sign-in is saved without starting a program")

-- the first sync, the connection failing: the reporter's case
Http.transport = function() return nil, Errors.make("IA-S101", "no route") end
local res
Manager.run("manual", { dry = true, on_done = function(r) res = r end })
ok(runUntil(function() return res ~= nil end, 30), "a failing sync ends")
ok(res and res.fatal and res.fatal.code == "IA-S101",
    "it says the connection failed (" .. tostring(res and res.fatal and res.fatal.code) .. " "
    .. tostring(res and res.fatal and res.fatal.detail) .. ")")

-- a renewed sign-in in the background process
res = nil
Runner.start({ dir = BASE .. "/run", on_done = function(r) res = r end, work = function()
    Account.save(Manager.dir(), { provider = "dropbox", refresh_token = "r2", access_token = "b", expires_at = 1 })
    return { saved = true }
end })
runUntil(function() return res ~= nil end, 10)
ok(res and res.saved and Account.load(Manager.dir()).refresh_token == "r2", "a renewed sign-in is saved in the process")

-- a process that ends for any other reason
local function dies(report)
    report({ phase = "cloud" })
    if ffi.C.getpid() ~= me then ffi.C.kill(ffi.C.getpid(), 9) end
    return { uploaded = 3 }
end
res = nil
local why
Runner.start({ dir = BASE .. "/run", inline = true, work = dies, on_done = function(r) res = r end,
    on_retry = function(w) why = w end })
runUntil(function() return res ~= nil end, 10)
ok(res and res.uploaded == 3, "asked for: the work is done in KOReader's own process")
ok(why and why:find("(at: cloud)", 1, true), "and the log can say how far the process came (" .. tostring(why) .. ")")
res = nil
Runner.start({ dir = BASE .. "/run", work = dies, on_done = function(r) res = r end })
runUntil(function() return res ~= nil end, 10)
ok(res and res.crashed and res.crashed:find("(at: cloud)", 1, true), "automatic: KOReader is not held up, and it is told")
-- stopped by the person while the process was dying: not started again
res = nil
local h = Runner.start({ dir = BASE .. "/run", inline = true, work = dies, on_done = function(r) res = r end })
h:stop()
runUntil(function() return res ~= nil end, 10)
ok(res and res.crashed and not h.inline, "stopped meanwhile: not begun again")

execute("rm -rf '" .. BASE .. "'")
print(("syncprocess: %d checks, %d failures"):format(checks, failures))
os.exit(failures == 0 and 0 or 1)
