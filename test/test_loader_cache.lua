local H = require "helper"
local ljbs = require "ljbs.lib"

H.test("a custom loader handles other file types", function()
    H.write("app/notes.txt", "hello")
    local b = ljbs.new()
    b:addRoot(H.tmp .. "/")
    b:addLoader("%.txt$", function(path)
        return true, ("return %q"):format(H.read(path))
    end)
    H.eq(assert(loadstring(b:parse()))(), "hello")
end)

H.test("a failing loader makes parse fail", function()
    H.write("app/notes.txt", "hello")
    local b = ljbs.new()
    b:addRoot(H.tmp .. "/")
    b:addLoader("%.txt$", function() return false, "expected loader failure" end)
    H.eq(pcall(b.parse, b), false)
end)

H.test("cache hits, then expires when the key or the file changes", function()
    local source = H.write("app/util.lua", "return 1")
    local b = ljbs.new()
    local cache = H.track(H.tmp .. "_cache")
    b:setCacheFolder(cache)

    -- The cache file name is a hash, so find it by listing the folder.
    assert(b:cacheFile(source, "cached", "key1"))
    for _, path in ipairs(require("ljbs.fs").listfiles(cache)) do H.track(path) end

    H.eq(b:getCache(source, "key1"), "cached")
    H.eq(b:getCache(source, "key2"), nil, "different key")
    H.write("app/util.lua", "return 100")
    H.eq(b:getCache(source, "key1"), nil, "changed file")
end)

H.test("getBuildKey depends on file contents", function()
    local path = H.write("build_input.lua", "a")
    local first = ljbs.getBuildKey({ path })
    H.eq(ljbs.getBuildKey({ path }), first)
    H.write("build_input.lua", "b")
    assert(ljbs.getBuildKey({ path }) ~= first, "key must change")
end)
