-- WebDAV and git (ink/sync/providers/webdav.lua, git.lua) against pretend servers
-- that answer as theirs do (tests/sync/fakewebdav.lua, fakegit.lua): connecting
-- with a form, then the real sync engine run by two readers that share one
-- server, with a new provider object every run, as the sync does it.
--   luajit tests/sync/selfhosted.lua
local KO = os.getenv("KO_SRC") or (os.getenv("HOME") .. "/koreader-emulator")
package.path = "./?.lua;./tests/?.lua;./tests/mock/?.lua;" .. KO .. "/base/?.lua;" .. package.path
require("testenv")
local Engine = require("ink/sync/engine")
local Hash = require("ink/sync/hash")
local Http = require("ink/sync/http")
local Project = require("ink/project")
local State = require("ink/sync/state")

local checks, fails = 0, 0
local function ok(cond, what)
    checks = checks + 1
    if not cond then fails = fails + 1; print("FAIL: " .. what) end
end
local function eq(a, b, what)
    checks = checks + 1
    if a ~= b then fails = fails + 1; print("FAIL: " .. what .. " (" .. tostring(a) .. " vs " .. tostring(b) .. ")") end
end
local function read(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local s = f:read("*a")
    f:close()
    return s
end
local function write(path, data)
    os.execute("mkdir -p '" .. path:match("^(.*)/[^/]*$") .. "'")
    local f = assert(io.open(path, "wb"))
    f:write(data)
    f:close()
end
local function doc(n) return string.format('return {["w"]=600,["h"]=800,["pages"]={{["ops"]={},["n"]=%d}}}', n) end

local BASE = (os.getenv("INKAWAY_TMP") or "/tmp") .. "/inkaway-selfhosted-test-" .. os.time()
os.execute("rm -rf '" .. BASE .. "'; mkdir -p '" .. BASE .. "'")

local current
Http.transport = function(spec) return current.transport(spec) end

local clock = 1000000
local function files(dir)
    local out = {}
    local p = io.popen("cd '" .. dir .. "' && find . -type f ! -name '.*' | sort")
    for l in p:lines() do out[#out + 1] = l:sub(3) end
    p:close()
    return out
end

------------------------------------------------------------------------------
-- the engine on a provider, two readers
------------------------------------------------------------------------------
local function suite(label, Provider, fake, acct)
    current = fake
    local function reader(name)
        local dir = BASE .. "/" .. label .. "-" .. name
        os.execute("mkdir -p '" .. dir .. "/lib' '" .. dir .. "/sync'")
        return { name = name, root = dir .. "/lib", sync = dir .. "/sync", backup = dir .. "/backup", state = State.load(dir .. "/sync") }
    end
    local function new(r) return Provider.new(acct, { dir = r.sync, now = function() return clock end }) end
    local function run(r)
        clock = clock + 100
        r.state = State.load(r.sync)
        local res = Engine.run({ root = r.root, provider = new(r), state = r.state, backup_dir = r.backup, device = r.name,
            now = function() return clock end, sleep = function() end, stop = function() return false end,
            validate = function(rel, path)
                if not rel:match("%.inkaway$") then return true end
                return Project.load(path) and true or false, "not a notebook"
            end })
        for _i, e in ipairs(res.errors or {}) do print("  " .. label .. " " .. r.name .. " error", e.rel, e.err.code, e.err.detail) end
        if res.fatal then print("  " .. label .. " fatal", res.fatal.code, res.fatal.detail) end
        return res
    end

    local A, B = reader("A"), reader("B")
    write(A.root .. "/Math.inkaway", doc(1))
    write(A.root .. "/School/Bio.inkaway", doc(2))
    write(A.root .. "/.inkaway-folder", "return {}")
    local r = run(A)
    eq(r.fatal, nil, label .. ": first run has no fatal error")
    eq(r.uploaded, 3, label .. ": first run sends the three files")
    ok(fake.content("Math.inkaway") == doc(1) and fake.content("School/Bio.inkaway") == doc(2),
        label .. ": the server has them in Ink Away's folder, under their own paths")
    r = run(A)
    eq(r.uploaded + r.downloaded + r.conflicts + r.deleted, 0, label .. ": a second run changes nothing")

    -- a book's ink, deep in .areas with spaces in a name
    do
        local p = new(A)
        local tmp = BASE .. "/" .. label .. "-area.tmp"
        local deep = ".areas/books/0123456789abcdef0123456789abcdef"
        write(tmp, "Calculus - Spivak")
        local m = p:upload(tmp, deep .. "/inkaway-book-Calculus - Spivak.txt")
        ok(m, label .. ": a file deep in .areas goes up, folders made on the way")
        local seen = {}
        for _i, e in ipairs((p:list() or {}).entries or {}) do seen[e.rel] = true end
        ok(seen[deep .. "/inkaway-book-Calculus - Spivak.txt"], label .. ": and is listed under its path")
        local got = BASE .. "/" .. label .. "-area.got"
        ok(p:download(deep .. "/inkaway-book-Calculus - Spivak.txt", m and m.rev, got) and read(got) == "Calculus - Spivak",
            label .. ": and comes back whole")
        ok(p:delete(deep .. "/inkaway-book-Calculus - Spivak.txt", m and m.rev), label .. ": and can be removed")
    end

    r = run(B)
    eq(r.downloaded, 3, label .. ": the other reader downloads them")
    eq(read(B.root .. "/School/Bio.inkaway"), doc(2), label .. ": the notebook in a folder arrived whole")

    write(A.root .. "/Math.inkaway", doc(11))
    eq(run(A).uploaded, 1, label .. ": an edit is sent")
    eq(run(B).downloaded, 1, label .. ": and comes to the other reader")
    eq(read(B.root .. "/Math.inkaway"), doc(11), label .. ": with the new content")

    os.remove(A.root .. "/School/Bio.inkaway")
    run(A)
    ok(fake.content("School/Bio.inkaway") == nil, label .. ": a deletion reaches the server")
    eq(run(B).deleted, 1, label .. ": and the other reader")
    local saved = io.popen("find '" .. B.backup .. "' -name 'Bio.inkaway' | head -1"):read("*a")
    ok(saved:find("Bio.inkaway", 1, true), label .. ": a safety copy was made first")

    write(A.root .. "/Math.inkaway", doc(21))
    write(B.root .. "/Math.inkaway", doc(22))
    run(A)
    eq(run(B).conflicts, 1, label .. ": two edits of one notebook are a conflict")
    local n = 0
    for _i, f in ipairs(files(B.root)) do if f:find("^Math") then n = n + 1 end end
    eq(n, 2, label .. ": both versions are kept")
    eq(read(B.root .. "/Math.inkaway"), doc(21), label .. ": the server's keeps the name")

    -- a damaged download is thrown away
    if Provider.id == "git" then
        write(A.root .. "/Fresh.inkaway", doc(31))
        run(A)
        fake.corrupt = true
        r = run(B)
        fake.corrupt = false
        eq(r.errors[1] and r.errors[1].err.code, "IA-S403", label .. ": a download that differs from its blob id is IA-S403")
        ok(read(B.root .. "/Fresh.inkaway") == nil, label .. ": and nothing was written")
        run(B)
        eq(read(B.root .. "/Fresh.inkaway"), doc(31), label .. ": it comes right the next time")
    end

    -- nothing is overwritten that changed meanwhile
    local p = new(A)
    local src = BASE .. "/" .. label .. "-x.bin"
    write(src, "one")
    local m1 = p:upload(src, "Deep/er/x.bin", nil)
    ok(m1 ~= nil, label .. ": a new file in new folders goes up")
    eq(select(2, p:upload(src, "Deep/er/x.bin", nil)).code, "IA-S305", label .. ": a file that must be new but is there is refused")
    write(src, "two")
    local m2 = p:upload(src, "Deep/er/x.bin", m1.rev)
    ok(m2 and m2.rev ~= m1.rev, label .. ": an update on the known revision goes through")
    eq(select(2, p:upload(src, "Deep/er/x.bin", m1.rev)).code, "IA-S305", label .. ": an update on an old one is refused")
    eq(fake.content("Deep/er/x.bin"), "two", label .. ": the newer content is still there")
    eq(select(2, p:delete("Deep/er/x.bin", m1.rev)).code, "IA-S305", label .. ": a delete on an old revision is refused")
    ok(p:delete("Deep/er/x.bin", m2.rev), label .. ": a delete on the current one works")
    local dest = BASE .. "/" .. label .. "-x.out"
    eq(select(2, p:download("Deep/er/x.bin", nil, dest)).code, "IA-S307", label .. ": a file that is gone is IA-S307")
    return A, B, run, p
end

------------------------------------------------------------------------------
-- WebDAV
------------------------------------------------------------------------------
local WebDAV = require("ink/sync/providers/webdav")
do
    local fake = dofile("tests/sync/fakewebdav.lua").new()
    current = fake
    local url = "https://cloud.example.com/remote.php/dav/files/me"
    eq(select(2, WebDAV.connect({ url = "http://cloud.example.com/dav/", user = "me", password = "app-pass" })).code, "IA-S209",
        "webdav: a plain http address is refused before anything is sent")
    eq(fake.count("PROPFIND"), 0, "webdav: and nothing went out")
    eq(select(2, WebDAV.connect({ url = url, user = "me", password = "wrong" })).code, "IA-S208", "webdav: a wrong password is IA-S208")
    eq(select(2, WebDAV.connect({ url = "https://cloud.example.com/nothing/here/", user = "me", password = "app-pass" })).code,
        "IA-S209", "webdav: an address that is not a WebDAV folder is IA-S209")
    local acct = WebDAV.connect({ url = " " .. url .. " ", user = "me ", password = "app-pass" })
    ok(acct and acct.url == url .. "/Ink%20Away/" and acct.user == "me" and acct.secret == "app-pass",
        "webdav: the details are tidied and Ink Away's folder is the address")
    ok(fake.dirs["/remote.php/dav/files/me/Ink Away/"], "webdav: the folder was made on the server")
    ok(WebDAV.connect({ url = url, user = "me", password = "app-pass" }), "webdav: connecting again finds the folder there")
    local who = WebDAV.new(acct):accountInfo()
    ok(who.name:find("me", 1, true) and who.name:find("cloud.example.com", 1, true), "webdav: the account shows the user and server")

    suite("webdav", WebDAV, fake, acct)
    ok(fake.count("PROPFIND") > 0 and fake.hosts["cloud.example.com"], "webdav: the server was used")
    local others = 0
    for h in pairs(fake.hosts) do if h ~= "cloud.example.com" then others = others + 1 end end
    eq(others, 0, "webdav: no other host was spoken to")

    -- a server that gives no ETag on PUT or GET: the record is read back
    fake.no_etag = true
    local p = WebDAV.new(acct, {})
    local src = BASE .. "/noetag.bin"
    write(src, "abc")
    local m = p:upload(src, "NoTag.txt", nil)
    ok(m and m.rev and m.size == 3, "webdav: without an ETag in the answer, the file's record is read back")
    local got = p:download("NoTag.txt", m.rev, BASE .. "/noetag.out")
    ok(got and got.rev == m.rev, "webdav: and so for a download")
    fake.no_etag = false
    eq(select(2, p:revisions("NoTag.txt")).code, "IA-S308", "webdav: earlier versions are not offered (IA-S308)")
    eq(WebDAV.VERSIONS, false, "webdav: and the screens know not to show them")

    -- the parser: other prefixes, absolute hrefs, &quot; etags, a 404 propstat
    local list = WebDAV.parseMultistatus('<D:multistatus xmlns:D="DAV:"><D:response><D:href>https://h/dav/a%20b.txt</D:href>'
        .. '<D:propstat><D:prop><D:getetag>W/&quot;x1&quot;</D:getetag><D:getcontentlength>5</D:getcontentlength>'
        .. '<D:resourcetype/></D:prop><D:status>HTTP/1.1 200 OK</D:status></D:propstat></D:response>'
        .. '<D:response><D:href>/dav/sub/</D:href><D:propstat><D:prop><D:resourcetype><D:collection/></D:resourcetype>'
        .. '</D:prop><D:status>HTTP/1.1 200 OK</D:status></D:propstat></D:response></D:multistatus>')
    ok(#list == 2 and list[1].path == "/dav/a b.txt" and list[1].etag == 'W/"x1"' and list[1].size == 5 and not list[1].dir
        and list[2].dir, "webdav: a multistatus with other prefixes and full addresses is read")
end

------------------------------------------------------------------------------
-- git
------------------------------------------------------------------------------
local Git = require("ink/sync/providers/git")
do
    local h, o, n = Git.parseRepo("https://github.com/me/notes.git")
    ok(h == "github.com" and o == "me" and n == "notes", "git: an https address with .git is read")
    h, o, n = Git.parseRepo("git@codeberg.org:me/my.notes.git")
    ok(h == "codeberg.org" and o == "me" and n == "my.notes", "git: an ssh address is read")
    h = Git.parseRepo(" GitHub.com/me/notes/ ")
    eq(h, "github.com", "git: a bare address with spaces and a slash is read")
    eq(Git.parseRepo("notes"), nil, "git: a name alone is not an address")
    eq(Git.parseRepo("github.com/me"), nil, "git: nor an owner alone")
end

for _i, flavour in ipairs({ "github", "gitea" }) do
    local fake = dofile("tests/sync/fakegit.lua").new({ flavour = flavour })
    current = fake
    local repo = flavour == "github" and "github.com/me/notes" or "https://codeberg.org/me/notes"
    local label = "git " .. flavour
    eq(select(2, Git.connect({ repo = repo, token = "bad" })).code, "IA-S208", label .. ": a wrong token is IA-S208")
    eq(select(2, Git.connect({ repo = repo:gsub("notes", "other"), token = "tok" })).code, "IA-S210", label .. ": a repository it can't see is IA-S210")
    fake.push = false
    eq(select(2, Git.connect({ repo = repo, token = "tok" })).code, "IA-S210", label .. ": a token that can't write is IA-S210")
    fake.push = true
    local acct = Git.connect({ repo = repo, token = " tok\n" })
    ok(acct and acct.branch == "main" and acct.owner == "me" and acct.repo == "notes" and acct.secret == "tok",
        label .. ": connecting keeps the repository, its branch and the token")
    local who = Git.new(acct):accountInfo()
    ok(who.name == "me/notes" and who.email == "me-user", label .. ": the account shows the repository and the token's user")
    eq(#Git.new(acct):list().entries, 0, label .. ": an empty repository lists nothing (not an error)")

    if flavour == "gitea" then fake.page = 2 end
    local A, B, run, p = suite(label, Git, fake, acct)
    ok(fake.count("tree") > 0, label .. ": the branch's tree was read")
    local api = flavour == "github" and "api.github.com" or "codeberg.org"
    local others = 0
    for host in pairs(fake.hosts) do if host ~= api then others = others + 1 end end
    eq(others, 0, label .. ": only " .. api .. " was spoken to")

    -- every change is a commit; earlier versions come from them, and one can be put back
    local src = BASE .. "/" .. flavour .. "-hist.txt"
    write(src, "version one")
    local v1 = p:upload(src, "Hist.txt", nil)
    write(src, "version two")
    p:upload(src, "Hist.txt", v1.rev)
    local revs = p:revisions("Hist.txt")
    ok(revs and #revs == 2 and revs[1].current and revs[1].mtime, label .. ": the commits are the versions, newest first")
    ok(p:restore("Hist.txt", revs[2].rev), label .. ": an earlier version can be brought back")
    eq(fake.content("Hist.txt"), "version one", label .. ": and is the content again")
    eq(#p:revisions("Hist.txt"), 3, label .. ": as a new commit, so nothing is lost")

    -- the hash is git's own blob id, so a notebook already on both sides is not a conflict
    write(src, "hello\n")
    eq(p:hashFile(src), "ce013625030ba8dba906f756967f9e9ca394464a", label .. ": a local file's hash is its git blob id")
    write(A.root .. "/Same.inkaway", doc(77))
    run(A)
    write(B.root .. "/Same.inkaway", doc(77))
    local r = run(B)
    eq(r.conflicts, 0, label .. ": the same notebook on both sides is adopted, not a conflict")
    ok(fake.count("PUT") + fake.count("POST") > 0, label .. ": files went up as commits")
end

-- GitHub's rate limit is waited out, not taken for a refusal
do
    local Errors = require("ink/sync/errors")
    local p = Git.new({ host = "github.com", owner = "me", repo = "notes", branch = "main", secret = "t" }, { now = function() return 100 end })
    local e = p:replyError({ code = 403, headers = { ["x-ratelimit-remaining"] = "0", ["x-ratelimit-reset"] = "400" }, body = "" })
    ok(e.code == "IA-S302" and e.retry_after == 300, "git: a rate limit is IA-S302 with the time to wait")
    eq(p:replyError({ code = 403, headers = {}, body = "" }).code, "IA-S204", "git: a plain 403 is a refusal")
    ok(Errors.isRetryable(e), "git: and a rate limit is tried again")
end

-- the services are offered with no registration, and the account file keeps a secret
do
    local Providers = require("ink/sync/providers")
    local ids = {}
    for _i, p in ipairs(Providers.offered(function() return nil end)) do ids[p.id] = true end
    ok(ids.webdav and ids.git, "WebDAV and git are offered without any app key")
    local Account = require("ink/sync/account")
    local dir = BASE .. "/acct"
    Account.save(dir, { provider = "webdav", url = "https://h/x/", user = "u", secret = "s" })
    local a = Account.load(dir)
    ok(a and a.secret == "s", "an account with a password or token loads")
    local mode = io.popen("stat -f %Lp '" .. dir .. "/account.lua' 2>/dev/null || stat -c %a '" .. dir .. "/account.lua'"):read("*l")
    eq(mode, "600", "and its file is readable by the owner only")
    Account.save(dir, { provider = "webdav" })
    eq(Account.load(dir), nil, "an account with neither a token nor a secret does not")
end

os.execute("rm -rf '" .. BASE .. "'")
print(string.format("selfhosted: %d checks, %d failed", checks, fails))
os.exit(fails == 0 and 0 or 1)
