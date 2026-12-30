--[[
The copy kept beside a notebook, drawing or board, so one that is damaged (the
reader ran out of space or restarted in the middle of a save) can come back.
"Name.inkaway.old" is an earlier save of "Name.inkaway": it is replaced every few
minutes at most, and never by a file that does not look whole. The copy follows
its document when that is renamed, moved, put in the trash or deleted. The copies
can be turned off (Settings, Files), which deletes them, and one gives up its space
when a full reader could not save otherwise. They stay on this reader: the cloud
sync does not send them.
]]

local Storage = require("ink/storage")

local SafeCopy = {}

SafeCopy.EXT = ".old"
SafeCopy.EVERY = 300   -- seconds between two copies
SafeCopy.SETTING = "inkaway_keep_copies"

-- Are copies kept? (On unless turned off.)
function SafeCopy.on()
    local G = rawget(_G, "G_reader_settings")
    return not (G and G.readSetting and G:readSetting(SafeCopy.SETTING) == false)
end

-- Does the file at `path` start as a saved document does? (Empty ones and ones
-- full of zeros, what a cut-off write leaves, do not.)
function SafeCopy.looksWhole(path)
    local f = io.open(path, "rb")
    if not f then return false end
    local head = f:read(6)
    f:close()
    return head == "return"
end

-- Does the document at `path` start and end as a saved one does?
local function complete(path)
    if not SafeCopy.looksWhole(path) then return false end
    local f = io.open(path, "rb")
    if not f then return false end
    f:seek("end", -math.min(16, f:seek("end")))
    local tail = f:read("*a") or ""
    f:close()
    return tail:match("}%s*$") ~= nil
end

-- Is it time to keep the document at `path` as its copy, before a new save takes
-- its place?
function SafeCopy.due(path)
    if not SafeCopy.on() or not complete(path) then return false end
    local at = Storage.mtime(path .. SafeCopy.EXT)
    return at == nil or math.abs(os.time() - at) >= SafeCopy.EVERY
end

-- Rename or move the document at `from` to `to`, its copy with it. Returns what
-- os.rename does.
function SafeCopy.move(from, to)
    local ok, err = os.rename(from, to)
    if not ok then return ok, err end
    os.remove(from .. ".tmp")   -- (left by a save that was cut off long ago)
    if Storage.exists(from .. SafeCopy.EXT) then
        -- (a change of case only is the same file on a case-blind file system)
        if from:lower() ~= to:lower() then os.remove(to .. SafeCopy.EXT) end
        os.rename(from .. SafeCopy.EXT, to .. SafeCopy.EXT)
    end
    return ok
end

-- Delete the copy of the document at `path`. Returns whether there was one.
function SafeCopy.forget(path)
    return os.remove(path .. SafeCopy.EXT) and true or false
end

-- Delete the document at `path` and its copy.
function SafeCopy.remove(path)
    SafeCopy.forget(path)
    os.remove(path .. ".tmp")
    return os.remove(path)
end

-- Delete the copies of the documents in the folder `dir` and those inside it, the
-- trash too. A copy whose document is missing or damaged stays: it may be all that
-- is left. Returns how many were deleted.
function SafeCopy.clear(dir, depth)
    local n = 0
    depth = depth or 0
    if depth > 12 then return n end
    for _i, e in ipairs(Storage.list(dir)) do
        if e.mode == "directory" then
            if (e.name:sub(1, 1) ~= "." or e.name == ".trash") and not e.name:match("%.sdr$") then
                n = n + SafeCopy.clear(e.path, depth + 1)
            end
        elseif e.name:lower():match("%.inkaway%.old$") then
            local doc = e.path:sub(1, -#SafeCopy.EXT - 1)
            if complete(doc) and SafeCopy.forget(doc) then n = n + 1 end
        end
    end
    return n
end

-- Did the reader stop in the middle of saving the document at `path`, with the
-- new save finished but not in its place, and the old one not there either?
function SafeCopy.cutOff(path)
    return not Storage.exists(path) and complete(path .. ".tmp")
end

-- Is there something to open at `path`: the document, or what can stand in for it?
function SafeCopy.present(path)
    return Storage.exists(path) or complete(path .. ".tmp") or complete(path .. SafeCopy.EXT)
end

-- What to read when the document at `path` cannot be: the save that was not
-- finished, then the copy. Returns the list of paths that exist.
function SafeCopy.others(path)
    local out = {}
    for _i, ext in ipairs({ ".tmp", SafeCopy.EXT }) do
        if SafeCopy.looksWhole(path .. ext) then out[#out + 1] = path .. ext end
    end
    return out
end

-- Put `text`, read from `from` (one of SafeCopy.others), back as the document at
-- `path`. What was there is kept as "Name.inkaway.damaged" when it holds anything.
function SafeCopy.putBack(path, from, text)
    if (Storage.size(path) or 0) > 0 and not Storage.exists(path .. ".damaged") then
        os.rename(path, path .. ".damaged")
    end
    -- (written through a name of its own: the cut-off save may be the only good one,
    -- and a restart here must not cost it)
    local ok, err = Storage.writeAtomic(path, text, nil, ".put")
    if ok then
        Storage.syncDir(path)
        os.remove(path .. ".tmp")
    elseif from == path .. ".tmp" then
        ok, err = os.rename(from, path)   -- (no room to write it again)
    end
    return ok, err
end

return SafeCopy
