-- Tests for addContent, addModule and the packageloader snippet.
local H = require "helper"
local ljbs = require "ljbs.lib"
local commander = require "ljbs.cmd"

-- The root must be a single folder, because only the first directory is dropped from module names.
local function builder()
    local b = ljbs.new()
    b:addRoot(H.tmp .. "/")
    return b
end

---Create a file in a folder outside the root.
local function write_outside(name, content)
    local dir = H.tmp .. "_vendor"
    assert(require("ljbs.fs").mkdir(dir))
    H.track(dir)
    local path = H.track(dir .. "/" .. name)
    local file = assert(io.open(path, "wb"))
    file:write(content)
    file:close()
    return path
end

---Run a bundle in a child process, so that package.loaders and package.path stay untouched here.
local function run_bundle(b)
    local source = b:parse()
    local path = H.write("bundle.lua", source)
    local out, code = commander.exec(arg[-1] .. " " .. path, "string", true)
    assert(code == 0, out)
    return out
end

H.test("addContent is placed after the modules and before main, in call order", function()
    H.write("app/util.lua", "return 1")
    local b = builder()
    b:addContent("local first = 1")
    b:addContent("local second = first + 1")
    b:setMain("return second")
    local source = b:parse()
    local module_at = assert(source:find('package.preload["app.util"]', 1, true))
    local first_at = assert(source:find("local first", 1, true))
    assert(module_at < first_at, "content must follow the modules")
    H.eq(assert(loadstring(source))(), 2)
end)

H.test("addModule registers a file under the given name", function()
    H.write("app/util.lua", "return 1")
    local extra = write_outside("lib.lua", "#!/usr/bin/env luajit\nreturn 'vendored'")
    local b = builder()
    b:addModule("./" .. extra, "third.party")
    b:setMain('io.write(require "third.party")')
    H.eq(H.modules(b:parse()), "app.util,third.party")
    assert(b:parse():find('# 1 "' .. extra .. '"', 1, true), "leading ./ must be stripped")
    H.eq(run_bundle(b), "vendored")
end)

H.test("addModule overrides a scanned module with the same name", function()
    H.write("app/util.lua", "return 'scanned'")
    local other = write_outside("util.lua", "return 'added'")
    local b = builder()
    b:addModule(other, "app.util")
    b:setMain('io.write(require "app.util")')
    H.eq(run_bundle(b), "added")
end)

H.test("addModule raises an error for a missing file", function()
    local ok, err = pcall(function() builder():addModule(H.tmp .. "/missing.lua", "x") end)
    H.eq(ok, false)
    assert(tostring(err):find("add module"), err)
end)

H.test("packageloader resolves relative package.path entries from preload", function()
    H.write("app/util.lua", "return 'util'")
    H.write("app/net/init.lua", "return 'net'")
    local b = builder()
    b:addContent(ljbs.packageloader)
    b:setMain([[
        package.path = "./app/?.lua;./app/?/init.lua"
        io.write(require "util", ",", require "net")
    ]])
    H.eq(run_bundle(b), "util,net")
end)

H.test("packageloader lists the preload keys it tried", function()
    H.write("app/util.lua", "return 1")
    local b = builder()
    b:addContent(ljbs.packageloader)
    b:setMain([[
        package.path = "./app/?.lua"
        local ok, err = pcall(require, "nothing")
        assert(not ok)
        io.write(err)
    ]])
    local out = run_bundle(b)
    assert(out:find("no field package.preload['app.nothing']", 1, true), out)
end)
