-- Tests for getOption and getFullPath.
local H = require "helper"
local ljbs = require "ljbs.lib"

H.test("getOption converts numbers and booleans", function()
    local o = ljbs.getOption("-Dlevel=2", "-Ddebug=true", "-Dstrip=false", "-Dname=app")
    H.eq(o.level, 2)
    H.eq(o.debug, true)
    H.eq(o.strip, false)
    H.eq(o.name, "app")
end)

H.test("getOption handles flags, empty values and extra '='", function()
    local o = ljbs.getOption("-Dverbose", "-Dempty=", "-Dexpr=a=b")
    H.eq(o.verbose, true)
    H.eq(o.empty, "")
    H.eq(o.expr, "a=b")
end)

H.test("getOption ignores arguments without -D", function()
    local o = ljbs.getOption("build", "--debug", "x=1")
    H.eq(next(o), nil)
end)

H.test("getOption accepts a table", function()
    H.eq(ljbs.getOption({ "-Da=1" }).a, 1)
end)

H.test("getFullPath returns the folder of the script", function()
    H.eq(ljbs.getFullPath("a/b/build.lua"), "a/b/")
    H.eq(ljbs.getFullPath("a\\b\\build.lua"), "a/b/")
    H.eq(ljbs.getFullPath("build.lua"), "./")
end)

H.test("getFullPath appends a dotted name as a path", function()
    H.eq(ljbs.getFullPath("a/build.lua", "vendor.lib"), "a/vendor/lib")
    H.eq(ljbs.getFullPath("build.lua", "vendor"), "./vendor")
end)
