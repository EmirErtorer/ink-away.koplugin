-- Folders for the reader's own stickers (ink/stickerfolders.lua, #91): listing,
-- making, renaming, moving a sticker in, removing a folder with its stickers kept,
-- and every clash of names. Plain Lua over a scratch folder.
--   luajit tests/stickerfolders.lua
package.path = "./?.lua;./tests/mock/?.lua;" .. package.path
local TestEnv = require("testenv")
local Storage = require("ink/storage")
local Folders = require("ink/stickerfolders")

local checks, failures = 0, 0
local function ok(cond, what)
    checks = checks + 1
    if not cond then failures = failures + 1; print("FAIL: " .. what) end
end
local root = TestEnv.libraryDir() .. "/stickers"
os.execute("mkdir -p '" .. root .. "'")
local function touch(p) local f = io.open(p, "wb"); f:write("x"); f:close() end
local function names(list) local t = {} for i, e in ipairs(list) do t[i] = e.name end return table.concat(t, ",") end

touch(root .. "/b.png"); touch(root .. "/A.jpg"); touch(root .. "/notes.txt")
local folders, files = Folders.list(root, "")
ok(#folders == 0 and names(files) == "A.jpg,b.png", "the top: pictures only, in name order")

ok(Folders.make(root, "", "Animals") == "Animals", "a folder is made")
ok(Folders.make(root, "", " .hidden/name ") == "hidden name", "a typed name loses slashes and leading dots")
local _r, why = Folders.make(root, "", "Animals")
ok(why == "exists", "the same name again is refused")
ok(select(2, Folders.make(root, "", "   ")) == "name", "an empty name is refused")
ok(Folders.make(root, "Animals", "Cats") == "Animals/Cats", "a folder in a folder")
os.execute("mkdir -p '" .. root .. "/.thumbs'")
folders = Folders.list(root, "")
ok(names(folders) == "Animals,hidden name", "folders in name order, dot folders left out")
local all = {}
for i, f in ipairs(Folders.all(root)) do all[i] = f.rel end
ok(table.concat(all, ";") == "Animals;Animals/Cats;hidden name", "every folder, depth first")

-- moving a sticker in, with a clash of file names
local moved = Folders.move(root, root .. "/b.png", "Animals")
ok(moved == root .. "/Animals/b.png" and not Storage.exists(root .. "/b.png"), "a sticker moves into a folder")
touch(root .. "/b.png")
local second = Folders.move(root, root .. "/b.png", "Animals")
ok(second == root .. "/Animals/b (2).png" and Storage.exists(second), "a second of the same name gets its own")
ok(Folders.move(root, second, "Animals") == second, "into the folder it is in: nothing moves")

-- renaming
ok(Folders.rename(root, "Animals/Cats", "Kittens") == "Animals/Kittens" and Storage.isDir(root .. "/Animals/Kittens"),
    "a folder is renamed where it is")
ok(select(2, Folders.rename(root, "hidden name", "Animals")) == "exists", "never onto another folder's name")
ok(Folders.up("Animals/Kittens") == "Animals" and Folders.up("Animals") == "" and Folders.up("") == nil, "up")

-- removing keeps what was in it, merging into a folder of the same name above
touch(root .. "/Animals/Kittens/k.png")
os.execute("mkdir -p '" .. root .. "/Kittens'")
touch(root .. "/Kittens/k.png")
ok(Folders.remove(root, "Animals"), "a folder is removed")
ok(not Storage.exists(root .. "/Animals"), "and is gone")
ok(Storage.exists(root .. "/b.png") and Storage.exists(root .. "/b (2).png"), "its stickers move up")
ok(Storage.exists(root .. "/Kittens/k.png") and Storage.exists(root .. "/Kittens/k (2).png"),
    "a folder in it joins the one of its name above, nothing lost")
ok(not Folders.remove(root, ""), "the top is never removed")

TestEnv.cleanup()
print(("stickerfolders: %d checks, %d failures"):format(checks, failures))
os.exit(failures == 0 and 0 or 1)
