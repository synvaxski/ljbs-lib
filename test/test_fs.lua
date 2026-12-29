local H = require "helper"
local fs = require "ljbs.fs"

---Sorted, comma separated list of files under a directory.
local function list(dir)
    local files = fs.listfiles(dir)
    table.sort(files)
    return table.concat(files, ",")
end

H.test("normalize removes duplicate and trailing slashes", function()
    H.eq(fs.normalize("a//b///c/"), "a/b/c")
end)

H.test("listfiles is recursive and returns files only", function()
    H.write("a.txt", "")
    H.write("deep/er/b.txt", "")
    H.eq(list(H.tmp .. "/"), H.tmp .. "/a.txt," .. H.tmp .. "/deep/er/b.txt")
end)

H.test("listfiles returns nothing for a missing directory", function()
    H.eq(#fs.listfiles(H.tmp .. "/missing"), 0)
end)

H.test("mkdir creates parent folders and can be repeated", function()
    local path = H.tmp .. "/x/y/z"
    H.track(H.tmp)
    H.track(H.tmp .. "/x")
    H.track(H.tmp .. "/x/y")
    H.track(path)
    H.eq(fs.mkdir(path), true)
    H.eq(fs.mkdir(path), true)
    H.eq(assert(fs.stat(path)).dir, true)
end)

H.test("mkdir fails on an empty path or when a file is in the way", function()
    H.eq((fs.mkdir("")), false)
    local file = H.write("file.txt", "")
    local ok, err = fs.mkdir(file .. "/sub")
    H.eq(ok, false)
    assert(err)
end)

H.test("stat and size_mtime describe a file", function()
    local file = H.write("data.bin", "12345")
    local info = assert(fs.stat(file))
    H.eq(info.size, 5)
    H.eq(info.dir, false)
    local size, mtime = fs.size_mtime(file)
    H.eq(size, 5)
    assert(math.abs(os.time() - mtime) < 60, "unexpected mtime: " .. tostring(mtime))
end)

H.test("stat returns an error for a missing path", function()
    local info, err = fs.stat(H.tmp .. "/missing")
    H.eq(info, nil)
    assert(err)
end)
