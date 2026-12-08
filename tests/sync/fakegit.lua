-- A pretend git service for the tests: the parts of GitHub's REST API (or, with
-- flavour "gitea", Gitea's and Forgejo's) that ink/sync/providers/git.lua uses,
-- one repository and one branch kept in memory, behind Http.transport.
local Json = require("ink/sync/json")

local Fake = {}

local function unescape(s) return (s:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end)) end
local function readFile(p) local f = io.open(p, "rb"); local s = f and f:read("*a"); if f then f:close() end return s end
local function blob(data) return require("ffi/sha2").sha1("blob " .. #data .. "\0" .. data) end

local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local function unbase64(s)
    s = s:gsub("[^%w%+/=]", "")
    local out = {}
    for i = 1, #s, 4 do
        local n, pad = 0, 0
        for j = 0, 3 do
            local c = s:sub(i + j, i + j)
            if c == "=" or c == "" then pad = pad + 1; n = n * 64 else n = n * 64 + (B64:find(c, 1, true) - 1) end
        end
        local b = string.char(math.floor(n / 65536) % 256, math.floor(n / 256) % 256, n % 256)
        out[#out + 1] = b:sub(1, 3 - pad)
    end
    return table.concat(out)
end

-- o: { flavour = "github" | "gitea", host, owner, repo, token, empty }
function Fake.new(o)
    o = o or {}
    local self = { flavour = o.flavour or "github", host = o.host or "codeberg.org", owner = o.owner or "me",
        repo = o.repo or "notes", token = o.token or "tok", files = {}, commits = {}, history = {}, serial = 0,
        calls = {}, hosts = {}, page = 1000, push = true }
    local gh = self.flavour == "github"
    local api_host = gh and "api.github.com" or self.host
    local base = gh and ("/repos/" .. self.owner .. "/" .. self.repo) or ("/api/v1/repos/" .. self.owner .. "/" .. self.repo)
    local root = gh and "" or "/api/v1"
    local function count(k) self.calls[k] = (self.calls[k] or 0) + 1 end
    function self.count(k) return self.calls[k] or 0 end
    function self.content(rel) return self.files["Ink Away/" .. rel] end
    local function reply(code, v, headers) return { code = code, headers = headers or {}, body = v and Json.encode(v) or "" } end
    local function commit(path, data, msg)
        self.serial = self.serial + 1
        local sha = string.format("c%039d", self.serial)
        self.files[path] = data
        local snap = {}
        for k, v in pairs(self.files) do snap[k] = v end
        self.history[sha] = snap
        table.insert(self.commits, 1, { sha = sha, path = path, msg = msg,
            date = os.date("!%Y-%m-%dT%H:%M:%SZ", 1765000000 + self.serial * 60) })
        return sha
    end
    local function raw(spec, data)
        -- (one byte changed, the size the same: only the blob id can tell)
        if self.corrupt then data = data:sub(1, -2) .. (data:sub(-1) == "x" and "y" or "x") end
        if spec.sink_file then local out = io.open(spec.sink_file, "wb"); out:write(data); out:close() end
        return { code = 200, headers = {}, body = spec.sink_file and "" or data }
    end

    function self.transport(spec)
        local host, path, query = spec.url:match("^https://([^/]+)(/[^?]*)%??(.*)$")
        self.hosts[host] = true
        count(spec.method)
        if host ~= api_host then return reply(404, { message = "Not Found" }) end
        local h = spec.headers or {}
        local want = (gh and "Bearer " or "token ") .. self.token
        if h["Authorization"] ~= want then return reply(401, { message = "Bad credentials" }) end
        local q = {}
        for k, v in (query or ""):gmatch("([^&=]+)=([^&]*)") do q[k] = unescape(v) end
        local m = spec.method
        if m == "GET" and path == root .. "/user" then return reply(200, { login = "me-user" }) end
        if path:sub(1, #base) ~= base then return reply(404, { message = "Not Found" }) end
        local rest = path:sub(#base + 1)
        if m == "GET" and rest == "" then
            return reply(200, { name = self.repo, owner = { login = self.owner }, default_branch = "main",
                permissions = { push = self.push }, empty = next(self.files) == nil })
        end
        if m == "GET" and rest:match("^/git/trees/") then
            count("tree")
            if next(self.files) == nil then
                if gh then return reply(409, { message = "Git Repository is empty." }) end
                return reply(404, { message = "not found" })
            end
            local all = {}
            for p, d in pairs(self.files) do all[#all + 1] = { path = p, type = "blob", sha = blob(d), size = #d } end
            table.sort(all, function(a, b) return a.path < b.path end)
            if gh then return reply(200, { tree = all, truncated = false }) end
            local per, pg = math.min(tonumber(q.per_page) or 1000, self.page), tonumber(q.page) or 1
            local out = {}
            for i = (pg - 1) * per + 1, math.min(#all, pg * per) do out[#out + 1] = all[i] end
            return reply(200, { tree = out, truncated = pg * per < #all, page = pg, total_count = #all })
        end
        if m == "GET" and rest:match("^/git/blobs/") then
            local sha = rest:match("^/git/blobs/(.+)$")
            for _p, d in pairs(self.files) do if blob(d) == sha then return raw(spec, d) end end
            for _c, snap in pairs(self.history) do for _p, d in pairs(snap) do if blob(d) == sha then return raw(spec, d) end end end
            return reply(404, { message = "Not Found" })
        end
        local function atRef(fpath)
            local ref = q.ref or "main"
            local files = ref == "main" and self.files or self.history[ref]
            return files and files[fpath]
        end
        if m == "GET" and (rest:match("^/raw/") or (gh and rest:match("^/contents/"))) then
            local fpath = unescape(rest:match("^/[^/]+/(.+)$"))
            local d = atRef(fpath)
            if not d then return reply(404, { message = "Not Found" }) end
            return raw(spec, d)
        end
        if rest:match("^/contents/") then
            local fpath = unescape(rest:match("^/contents/(.+)$"))
            local body = Json.decode(spec.body_file and readFile(spec.body_file) or spec.body or "") or {}
            local cur = self.files[fpath]
            if m == "DELETE" then
                if not cur then return reply(404, { message = "Not Found" }) end
                if body.sha ~= blob(cur) then return reply(gh and 409 or 422, { message = "sha does not match" }) end
                self.serial = self.serial + 1
                self.files[fpath] = nil
                table.insert(self.commits, 1, { sha = string.format("c%039d", self.serial), path = fpath, date = "2026-12-08T10:00:00Z" })
                return reply(200, { commit = {} })
            end
            local creating = (gh and not body.sha) or (not gh and m == "POST")
            if creating and cur then return reply(422, { message = "sha wasn't supplied" }) end
            if not creating then
                if not cur then return reply(404, { message = "Not Found" }) end
                if body.sha ~= blob(cur) then return reply(409, { message = "does not match" }) end
            end
            if m ~= "PUT" and m ~= "POST" then return reply(405) end
            if not gh and m == "PUT" and creating then return reply(422) end
            local data = unbase64(body.content or "")
            commit(fpath, data, body.message)
            return reply(creating and 201 or 200, { content = { sha = blob(data), size = #data, path = fpath }, commit = {} })
        end
        if m == "GET" and rest == "/commits" then
            local out = {}
            for _i, c in ipairs(self.commits) do
                if c.path == q.path then out[#out + 1] = { sha = c.sha, commit = { committer = { date = c.date } } } end
            end
            return reply(200, out)
        end
        return reply(404, { message = "Not Found" })
    end
    return self
end

return Fake
