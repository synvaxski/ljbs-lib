local H = require "helper"
local ljbs = require "ljbs.lib"

local function builder()
    local b = ljbs.new()
    b:addRoot(H.tmp .. "/")
    return b
end

---Run a bundled chunk and remove the modules it registered.
local function run(chunk)
    local result = chunk()
    for _, name in ipairs({ "app.util", "app.init" }) do
        package.preload[name], package.loaded[name] = nil, nil
    end
    return result
end

H.test("module names drop the first directory", function()
    H.write("app/util.lua", "return 1")
    H.write("app/init.lua", "return 2")
    H.eq(H.modules(builder():parse()), "app.init,app.util")
end)

H.test("the root added last wins on duplicate module names", function()
    -- Two top-level folders, so that both files map to the module "util".
    local fs = require "ljbs.fs"
    local other = H.tmp .. "_override"
    H.write("util.lua", "return 'base'")
    assert(fs.mkdir(other))
    H.track(other)
    local file = assert(io.open(H.track(other .. "/util.lua"), "wb"))
    file:write("return 'override'")
    file:close()

    local function resolve(first, second)
        local b = ljbs.new()
        b:addRoot(first)
        b:addRoot(second)
        b:setMain('return require "util"')
        local result = assert(loadstring(b:parse()))()
        package.preload["util"], package.loaded["util"] = nil, nil
        return result
    end

    H.eq(resolve(H.tmp .. "/", other .. "/"), "override")
    H.eq(resolve(other .. "/", H.tmp .. "/"), "base")
end)

H.test("non-lua files are ignored", function()
    H.write("app/util.lua", "return 1")
    H.write("app/notes.txt", "hello")
    H.eq(H.modules(builder():parse()), "app.util")
end)

H.test("main content runs and can require bundled modules", function()
    H.write("app/util.lua", "return 'from util'")
    local b = builder()
    b:setMain('return require "app.util"')
    H.eq(run(assert(loadstring(b:parse()))), "from util")
end)

H.test("a shebang line does not break the bundle", function()
    H.write("app/util.lua", "#!/usr/bin/env luajit\nreturn 3")
    local b = builder()
    b:setMain('return require "app.util"')
    H.eq(run(assert(loadstring(b:parse()))), 3)
end)

H.test("setMainFile appends the file and does not bundle it as a module", function()
    H.write("app/util.lua", "return 4")
    local main = H.write("main.lua", 'return require "app.util"')
    local b = builder()
    b:setMainFile(main)
    local source = b:parse()
    H.eq(H.modules(source), "app.util")
    H.eq(run(assert(loadstring(source))), 4)
end)

H.test("build and buildBC write runnable files", function()
    H.write("app/util.lua", "return 5")
    local b = builder()
    b:setMain('return require "app.util"')
    local out = H.track(H.tmp .. "_out")
    b:setOutputFolder(out)
    H.track(out .. "/app.lua")
    H.track(out .. "/app.ljbc")
    b:build("app.lua")
    b:buildBC("app.ljbc")
    H.eq(run(assert(loadfile(out .. "/app.lua"))), 5)
    H.eq(run(assert(loadfile(out .. "/app.ljbc"))), 5)
end)

H.test("build rejects a bundle with a syntax error", function()
    H.write("app/util.lua", "return (")
    local ok, err = pcall(function() builder():build("never_written.lua") end)
    H.eq(ok, false)
    assert(tostring(err):find("Syntax error"), err)
end)

H.test("a missing root fails the build", function()
    local b = ljbs.new()
    b:addRoot(H.tmp .. "/missing/")
    local ok, err = pcall(b.parse, b)
    H.eq(ok, false)
    assert(tostring(err):find("not a directory"), err)
end)