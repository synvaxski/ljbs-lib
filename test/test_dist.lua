-- Tests for the built ljbs.lua. Each case runs in a child process,
-- so that the modules under src/ cannot leak into it.
local H = require "helper"
local commander = require "ljbs.cmd"

local built = io.open("ljbs.lua", "rb")
if not built then
    print("  skip ljbs.lua not found, run the build first")
    return
end
built:close()

local function run_child(script, args)
    local path = H.write("child.lua", script)
    local out, code = commander.exec(('%s %s %s'):format(arg[-1], path, args or ""), "string", true)
    assert(code == 0, out)
    return out
end

H.test("built ljbs.lua can build itself, and the result works", function()
    local out_dir = H.track(H.tmp .. "_dist")
    H.track(out_dir .. "/ljbs.lua")
    H.track(out_dir .. "/ljbs.ljbc")
    run_child([=[
        local function build_with(ljbs, out_dir, name, method)
            local b = ljbs.new()
            b:addRoot("src/")
            b:setMain('return require "ljbs.lib"')
            b:setOutputFolder(out_dir)
            b[method](b, name)
        end
        local out_dir = ...
        local first = dofile("ljbs.lua")
        build_with(first, out_dir, "ljbs.lua", "build")
        build_with(first, out_dir, "ljbs.ljbc", "buildBC")
    ]=], out_dir)

    for _, name in ipairs({ "ljbs.lua", "ljbs.ljbc" }) do
        run_child([=[
            local ljbs = assert(loadfile((...)))()
            local b = ljbs.new()
            b:addRoot("src/")
            assert(b:parse():find('package.preload["ljbs.fs"]', 1, true))
        ]=], out_dir .. "/" .. name)
    end
end)

H.test("isRunStandalone is true when run directly and false when required", function()
    H.write("standalone.lua", [=[
        local ljbs = dofile("ljbs.lua")
        return ljbs.isRunStandalone(...)
    ]=])
    run_child(([=[
        package.path = "%s/?.lua;" .. package.path
        assert(require("standalone") == false, "required module")
    ]=]):format(H.tmp))

    local script = [=[
        local ljbs = dofile("ljbs.lua")
        assert(ljbs.isRunStandalone(...) == true, "direct run")
    ]=]
    run_child(script)
    run_child(script, "one two")
end)
