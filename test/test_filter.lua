local H = require "helper"
local ljbs = require "ljbs.lib"

local function modules(...)
    H.write("app/util.lua", "return 1")
    H.write("app/net.lua", "return 2")
    H.write("spec/util_spec.lua", "return 3")
    local b = ljbs.new()
    b:addRoot(H.tmp .. "/")
    for _, filter in ipairs({ ... }) do b:addFilter(filter) end
    return H.modules(b:parse())
end

H.test("include filter keeps matching paths only", function()
    H.eq(modules("/app/"), "app.net,app.util")
end)

H.test("multiple include filters are combined with OR", function()
    H.eq(modules("net%.lua$", "_spec%.lua$"), "app.net,spec.util_spec")
end)

H.test("exclude filter wins over include filter", function()
    H.eq(modules("/app/", "!net"), "app.util")
end)

H.test("function filter drops a path on false", function()
    H.eq(modules(function(path) if path:find("spec") then return false end end),
        "app.net,app.util")
end)

H.test("function filter can replace a path", function()
    H.write("app/util.lua", "return 1")
    local other = H.write("other/swap.lua", "return 2")
    local b = ljbs.new()
    b:addRoot(H.tmp .. "/app/")
    b:addFilter(function() return other end)
    H.eq(H.modules(b:parse()), "other.swap")
end)

H.test("static file filter drops the exact path", function()
    H.write("app/util.lua", "return 1")
    H.write("app/net.lua", "return 2")
    local b = ljbs.new()
    b:addRoot(H.tmp .. "/")
    b:addFilter(H.tmp .. "/app/net.lua", true)
    H.eq(H.modules(b:parse()), "app.util")
end)

H.test("addFilter returns the number of filters", function()
    local b = ljbs.new()
    H.eq(b:addFilter("abc"), 1)
    H.eq(b:addFilter(function() end), 2)
end)
