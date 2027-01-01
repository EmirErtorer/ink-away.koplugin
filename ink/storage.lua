--[[
Files and folders: small helpers for the paths Ink Away saves to.
]]

local Storage = {}

local function getLfs()
    local ok, m = pcall(require, "libs/libkoreader-lfs")
    return ok and m or nil
end

local function getDataStorage()
    local ok, m = pcall(require, "datastorage")
    return ok and m or nil
end

-- Return `p` if it is an existing directory, else nil. Without lfs (outside
-- KOReader) any path is taken as it is.
function Storage.existingDir(p)
    if not p then return nil end
    local fs = getLfs()
    if not fs or fs.attributes(p, "mode") == "directory" then return p end
    return nil
end

-- Is `p` an existing directory?
function Storage.isDir(p)
    local fs = getLfs()
    return fs ~= nil and p ~= nil and fs.attributes(p, "mode") == "directory"
end

-- Is there a file or folder at `p`? Without lfs, only files are seen.
function Storage.exists(p)
    if not p then return false end
    local fs = getLfs()
    if fs then return fs.attributes(p, "mode") ~= nil end
    local f = io.open(p, "rb")
    if f then f:close(); return true end
    return false
end

-- Make the directory `p` if it is missing. Returns whether it exists now.
function Storage.ensureDir(p)
    local fs = getLfs()
    if not fs then return false end
    if fs.attributes(p, "mode") ~= "directory" then pcall(fs.mkdir, p) end
    return fs.attributes(p, "mode") == "directory"
end

local function fsDirMissing(p)
    local fs = getLfs()
    return fs and fs.attributes(p, "mode") ~= "directory"
end

-- A folder and every folder above it that is missing, made. The path may be
-- relative (a Kindle's data folder is "."), and then each step stays relative.
-- Returns whether the folder is there.
function Storage.makePath(path)
    local acc = path:sub(1, 1) == "/" and "" or nil
    for part in path:gmatch("[^/]+") do
        acc = (acc and acc .. "/" or "") .. part
        if part ~= "." and fsDirMissing(acc) then Storage.ensureDir(acc) end
    end
    return Storage.ensureDir(path)
end

-- KOReader's data folder, or nil outside KOReader.
function Storage.dataDir()
    local ds = getDataStorage()
    return ds and ds:getDataDir() or nil
end

-- KOReader's settings folder, or /tmp outside KOReader.
function Storage.settingsDir()
    local ds = getDataStorage()
    return (ds and ds:getSettingsDir()) or "/tmp"
end

-- Where the "ink away" folder is in KOReader's data folder (it may not exist
-- yet), or nil outside KOReader.
function Storage.appRootPath()
    local data = Storage.dataDir()
    return data and data .. "/ink away" or nil
end

-- The "ink away" folder in KOReader's data folder, made if missing, or nil when
-- it can't be made.
function Storage.appRoot()
    local dir = Storage.appRootPath()
    if not dir then return nil end
    return Storage.ensureDir(dir) and dir or nil
end

-- A folder under "ink away", made if missing, or nil when it can't be made.
function Storage.appDir(name)
    local root = Storage.appRoot()
    if not root then return nil end
    local dir = root .. "/" .. name
    return Storage.ensureDir(dir) and dir or nil
end

-- KOReader's cache folder for Ink Away (made if missing), or the settings
-- folder outside KOReader.
function Storage.cacheDir()
    local data = Storage.dataDir()
    if not data then
        -- (outside KOReader, the tests: a folder of its own, never all of /tmp)
        local dir = Storage.settingsDir() .. "/inkaway-cache"
        return Storage.ensureDir(dir) and dir or Storage.settingsDir()
    end
    local dir = data .. "/cache/inkaway"
    Storage.ensureDir(data .. "/cache")
    return Storage.ensureDir(dir) and dir or Storage.settingsDir()
end

-- The entries of folder `dir`, without "." and "..": a list of { name, path,
-- mode = "file"|"directory", mtime }. Empty when it cannot be read.
function Storage.list(dir)
    local fs = getLfs()
    local out = {}
    if not fs then return out end
    local ok, iter, state = pcall(fs.dir, dir)
    if not ok then return out end
    for name in iter, state do
        if name ~= "." and name ~= ".." then
            local path = Storage.join(dir, name)
            local attr = fs.attributes(path)
            if attr then
                out[#out + 1] = { name = name, path = path, mode = attr.mode, mtime = attr.modification or 0,
                    size = attr.size or 0 }
            end
        end
    end
    return out
end

-- How many folders and how many files that wanted(name) accepts folder `dir` holds,
-- without the hidden ones. Such a file is told by its name alone, so a full folder is
-- counted quickly.
function Storage.tally(dir, wanted)
    local folders, files = 0, 0
    local fs = getLfs()
    local ok, iter, state = pcall(fs and fs.dir or error, dir)
    if not ok then return folders, files end
    for name in iter, state do
        if name:sub(1, 1) ~= "." then
            if wanted(name) then files = files + 1
            elseif fs.attributes(Storage.join(dir, name), "mode") == "directory" then folders = folders + 1 end
        end
    end
    return folders, files
end

-- The size of the file at `p` in bytes, or nil.
function Storage.size(p)
    local fs = getLfs()
    if fs then return fs.attributes(p, "size") end
    local f = io.open(p, "rb")
    if not f then return nil end
    local n = f:seek("end")
    f:close()
    return n
end

-- When the file or folder at `p` last changed, or nil.
function Storage.mtime(p)
    local fs = getLfs()
    return fs and p and fs.attributes(p, "modification") or nil
end

-- Make now the time the file at `p` was last changed. (Some storage refuses; then
-- it keeps its own.)
function Storage.touch(p)
    local fs = getLfs()
    if fs and fs.touch then pcall(fs.touch, p) end
end

-- Copy the file `src` to `dst` (written safely). Returns ok, err.
function Storage.copyFile(src, dst)
    local f, err = io.open(src, "rb")
    if not f then return false, err end
    local data = f:read("*a")
    f:close()
    return Storage.writeAtomic(dst, data)
end

-- Delete the file or folder at `p`, a folder with everything in it. Returns
-- whether it is gone.
function Storage.removeTree(p)
    local fs = getLfs()
    if fs and fs.attributes(p, "mode") == "directory" then
        for _, e in ipairs(Storage.list(p)) do Storage.removeTree(e.path) end
        pcall(fs.rmdir, p)
    else
        os.remove(p)
    end
    return not Storage.exists(p)
end

-- A path as the reader sees it: relative to KOReader's data folder when it is
-- inside it ("ink away/exports"), else as it is.
function Storage.shortPath(path)
    local data = Storage.dataDir()
    if data and Storage.within(path, data) and path ~= data then return path:sub(#data:gsub("/+$", "") + 2) end
    return path
end

-- Is `path` the folder `dir` or inside it?
function Storage.within(path, dir)
    if not (path and dir) then return false end
    dir = dir:gsub("/+$", "")
    return path == dir or path:sub(1, #dir + 1) == dir .. "/"
end

-- `dir` and `name` joined with a single slash.
function Storage.join(dir, name)
    return dir .. ((dir:sub(-1) == "/") and "" or "/") .. name
end

-- The folder part of a path, without the trailing slash.
function Storage.dirName(path)
    return path:match("^(.*)/[^/]*$") or "."
end

-- The last part of a path.
function Storage.baseName(path)
    return path:match("([^/]+)/*$") or path
end

-- The file name without its extension.
function Storage.stem(path)
    local base = Storage.baseName(path)
    return base:match("^(.+)%.[^.]+$") or base
end

Storage.NAME_MAX = 180   -- bytes of a document's name

-- `base` cut to a length every file system takes, with room for what is added to it
-- ("(2)", ".inkaway.old", the sync's own names), never in the middle of a letter.
local function shortBase(base)
    if #base <= Storage.NAME_MAX then return base end
    local n = Storage.NAME_MAX
    while n > 1 and base:byte(n + 1) >= 0x80 and base:byte(n + 1) < 0xC0 do n = n - 1 end
    return (base:sub(1, n):gsub("%s+$", ""))
end

-- A file name from what was typed: path separators replaced, and ".ext" added
-- unless it is already there.
function Storage.fileName(name, ext)
    name = name:gsub("[/\\]", "_")
    if name:lower():match("%." .. ext .. "$") then name, ext = name:sub(1, -#ext - 2), name:sub(-#ext) end
    return shortBase(name) .. "." .. ext
end

-- A path in `dir` for `base`.`ext` that nothing uses yet: "base.ext", else
-- "base (2).ext", "base (3).ext" and so on.
function Storage.uniquePath(dir, base, ext)
    base = shortBase((base:gsub("[/\\]", "_")))
    local path = Storage.join(dir, base .. "." .. ext)
    local n = 2
    -- (a name whose document is gone but whose copy is not could bring back the wrong one)
    while Storage.exists(path) or Storage.exists(path .. ".old") do
        path = Storage.join(dir, string.format("%s (%d).%s", base, n, ext))
        n = n + 1
    end
    return path
end

-- What the system answers when the data did not reach the disk: EIO, ENOSPC and
-- EDQUOT, on Linux and macOS. Anything else means the file system cannot sync,
-- which some cannot, and is no failure to write.
local NOT_WRITTEN = { [5] = true, [28] = true, [122] = true, [69] = true }

-- Send what was written to the open file `f` to the disk. Returns false and why
-- when the disk refused it (full, or failing).
local function syncFile(f)
    local flushed, ferr = f:flush()
    if not flushed then return false, ferr end
    local uok, util = pcall(require, "ffi/util")
    if not (uok and util and util.fsyncOpenedFile) then return true end
    local ran, synced, why = pcall(util.fsyncOpenedFile, f)
    if not ran or synced ~= false then return true end
    if NOT_WRITTEN[require("ffi").errno()] then return false, why end
    return true
end

Storage.SHORT = "the file came out short"

-- Is all of `s` in the file at `path`? When the size the system gives does not
-- match, the file itself is read before it is called short.
local function allThere(path, s)
    if Storage.size(path) == #s then return true end
    local f = io.open(path, "rb")
    if not f then return false end
    local same = f:read("*a") == s
    f:close()
    return same
end

-- Does `err`, from a write that failed, say there is no room left?
function Storage.isFull(err)
    err = tostring(err)
    return err:find("No space", 1, true) ~= nil or err:lower():find("quota", 1, true) ~= nil
        or err == Storage.SHORT
end

-- Send the names in the folder of `path` to the disk, so a rename there outlives
-- a restart.
function Storage.syncDir(path)
    local uok, util = pcall(require, "ffi/util")
    if uok and util and util.fsyncDirectory then pcall(util.fsyncDirectory, Storage.dirName(path)) end
end

-- Rename `tmp` over `path`. Where a file cannot be renamed over another, the old
-- one is moved aside until the new one is in its place. Returns ok, err.
local function takePlace(tmp, path)
    local ok, err = os.rename(tmp, path)
    if ok then return true end
    local aside = path .. ".aside"
    os.remove(aside)
    if not os.rename(path, aside) then return false, err end
    ok, err = os.rename(tmp, path)
    if ok then os.remove(aside) else os.rename(aside, path) end
    return ok, err
end

-- Write `s` to `path` without ever leaving a half-written file: it goes to a
-- temporary file first, which takes the old one's place only once all of it is on
-- the disk. With `keep`, the old one stays as that path; `ext` names the temporary
-- file (".tmp"). Returns ok, err; when it fails the file at `path` is as it was.
function Storage.writeAtomic(path, s, keep, ext)
    local tmp = path .. (ext or ".tmp")
    local f, err = io.open(tmp, "wb")
    if not f then return false, err end
    local ok, werr = f:write(s)
    if ok then ok, werr = syncFile(f) end
    local closed, cerr = f:close()
    if ok and not closed then ok, werr = closed, cerr end
    if ok and not allThere(tmp, s) then ok, werr = false, Storage.SHORT end
    if not ok then os.remove(tmp); return false, werr end
    if keep then
        -- (the folder is synced between the renames, so a power cut at any of them
        -- leaves one of the files under a name that is looked for)
        Storage.syncDir(path)
        os.remove(keep)
        if os.rename(path, keep) then Storage.syncDir(path) else keep = nil end
    end
    ok, err = takePlace(tmp, path)
    if not ok then
        if keep then os.rename(keep, path) end
        os.remove(tmp)
        return false, err
    end
    return true
end

return Storage
