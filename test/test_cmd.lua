---@diagnostic disable: need-check-nil
local H = require "helper"
local ljbs = require "ljbs.lib"

H.test("exec returns output and exit code", function()
    local out, code = ljbs.new():exec("echo hello", "table", true)
    H.eq(out[1], "hello")
    H.eq(code, 0)
end)

H.test("exec reports a non-zero exit code", function()
    -- arg[-1] is the running interpreter, so this does not depend on PATH.
    local _, code = ljbs.new():exec(arg[-1] .. ' -e "os.exit(3)"', "string", true)
    H.eq(code, 3)
end)

H.test("execs stops at the first failure", function()
    local cmds = { "echo one", arg[-1] .. ' -e "os.exit(2)"', "echo three" }
    local results, failed, index = ljbs.new():execs(cmds, "string", true, true)
    H.eq(results, nil)
    H.eq(failed.code, 2)
    H.eq(index, 2)
end)
