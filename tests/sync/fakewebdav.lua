-- A pretend WebDAV server for the tests (as Nextcloud answers): PROPFIND at depth
-- 0 and 1 (infinity refused), MKCOL, PUT with If-Match / If-None-Match, GET and
-- DELETE, Basic sign-in, kept in memory behind Http.transport.
local Hash = require("ink/sync/hash")

local Fake = {}

local function unescape(s) return (s:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end)) end
local function escape(p) return (p:gsub("[^%w%-_%.~/]", function(c) return string.format("%%%02X", c:byte()) end)) end
local function readFile(p) local f = io.open(p, "rb"); local s = f and f:read("*a"); if f then f:close() end return s end

-- `root` is the WebDAV path of the user's files ("/remote.php/dav/files/me/").
function Fake.new(o)
    o = o or {}
    local self = { host = o.host or "cloud.example.com", root = o.root or "/remote.php/dav/files/me/",
        user = o.user or "me", password = o.password or "app-pass", files = {}, dirs = {}, serial = 0, calls = {},
        hosts = {}, no_etag = false }
    self.dirs[self.root] = true
    local function count(k) self.calls[k] = (self.calls[k] or 0) + 1 end
    function self.count(k) return self.calls[k] or 0 end
    local function parent(p) return p:gsub("/$", ""):match("^(.*/)[^/]+$") end
    local function etag() self.serial = self.serial + 1; return '"e' .. self.serial .. '"' end
    -- the content of a file below Ink Away's folder
    function self.content(rel) local f = self.files[self.root .. "Ink Away/" .. rel]; return f and f.data end

    local function entry(path, f)
        local props
        if f then
            props = "<d:resourcetype/><d:getetag>" .. f.etag:gsub('"', "&quot;") .. "</d:getetag>"
                .. "<d:getcontentlength>" .. #f.data .. "</d:getcontentlength>"
                .. "<d:getlastmodified>Mon, 07 Dec 2026 10:00:00 GMT</d:getlastmodified>"
        else
            props = "<d:resourcetype><d:collection/></d:resourcetype><d:getetag>\"dir\"</d:getetag>"
        end
        return "<d:response><d:href>" .. escape(path) .. "</d:href><d:propstat><d:prop>" .. props
            .. "</d:prop><d:status>HTTP/1.1 200 OK</d:status></d:propstat>"
            .. (f and "" or "<d:propstat><d:prop><d:getcontentlength/></d:prop><d:status>HTTP/1.1 404 Not Found</d:status></d:propstat>")
            .. "</d:response>"
    end

    function self.transport(spec)
        local host, path = spec.url:match("^https://([^/]+)(/[^?]*)")
        self.hosts[host] = true
        count(spec.method)
        if host ~= self.host then return { code = 404, headers = {}, body = "" } end
        local h = spec.headers or {}
        local want = "Basic " .. Hash.base64(self.user .. ":" .. self.password)
        if h["Authorization"] ~= want then return { code = 401, headers = {}, body = "unauthorized" } end
        path = unescape(path)
        local m = spec.method
        if m == "PROPFIND" then
            local depth = h["Depth"]
            if depth ~= "0" and depth ~= "1" then return { code = 403, headers = {}, body = "infinity refused" } end
            local dpath = path:sub(-1) == "/" and path or (path .. "/")
            local parts = {}
            if self.dirs[dpath] then
                parts[#parts + 1] = entry(dpath)
                if depth == "1" then
                    for d in pairs(self.dirs) do if d ~= dpath and parent(d) == dpath then parts[#parts + 1] = entry(d) end end
                    for p, f in pairs(self.files) do if parent(p) == dpath then parts[#parts + 1] = entry(p, f) end end
                end
            elseif self.files[path] then
                parts[#parts + 1] = entry(path, self.files[path])
            else
                return { code = 404, headers = {}, body = "" }
            end
            return { code = 207, headers = {}, body = '<?xml version="1.0"?><d:multistatus xmlns:d="DAV:">'
                .. table.concat(parts) .. "</d:multistatus>" }
        elseif m == "MKCOL" then
            local d = path:sub(-1) == "/" and path or (path .. "/")
            if self.dirs[d] or self.files[path] then return { code = 405, headers = {}, body = "" } end
            if not self.dirs[parent(d)] then return { code = 409, headers = {}, body = "" } end
            self.dirs[d] = true
            return { code = 201, headers = {}, body = "" }
        elseif m == "PUT" then
            if not self.dirs[parent(path)] then return { code = 409, headers = {}, body = "" } end
            local cur = self.files[path]
            if h["If-None-Match"] == "*" and cur then return { code = 412, headers = {}, body = "" } end
            if h["If-Match"] and (not cur or cur.etag ~= h["If-Match"]) then return { code = 412, headers = {}, body = "" } end
            local data = spec.body_file and readFile(spec.body_file) or spec.body or ""
            local f = { data = data, etag = etag() }
            self.files[path] = f
            return { code = cur and 204 or 201, headers = self.no_etag and {} or { etag = f.etag }, body = "" }
        elseif m == "GET" then
            local f = self.files[path]
            if not f then return { code = 404, headers = {}, body = "" } end
            local data = self.corrupt and (f.data .. "x") or f.data
            if spec.sink_file then local out = io.open(spec.sink_file, "wb"); out:write(data); out:close() end
            return { code = 200, headers = self.no_etag and {} or { etag = f.etag }, body = spec.sink_file and "" or data }
        elseif m == "DELETE" then
            local f = self.files[path]
            if not f then return { code = 404, headers = {}, body = "" } end
            if h["If-Match"] and f.etag ~= h["If-Match"] then return { code = 412, headers = {}, body = "" } end
            self.files[path] = nil
            return { code = 204, headers = {}, body = "" }
        end
        return { code = 405, headers = {}, body = "" }
    end
    return self
end

return Fake
