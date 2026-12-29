local H = require "helper"
local ljbs = require "ljbs.lib"

H.test("dependencies run first and only once", function()
    local b, log = ljbs.new(), {}
    local function step(name) return function() log[#log + 1] = name end end
    b:addTask("a", step("a"))
    b:addTask("b", { "a" }, step("b"))
    b:addTask("c", { "a", "b" }, step("c"))
    b:runTask("c")
    H.eq(table.concat(log, ","), "a,b,c")
end)

H.test("a failing dependency stops the dependent task", function()
    local b, ran = ljbs.new(), false
    b:addTask("a", function() return false, "boom" end)
    b:addTask("b", { "a" }, function() ran = true end)
    local ok, err = b:runTask("b")
    H.eq(ok, false)
    H.eq(err, "boom")
    H.eq(ran, false)
end)

H.test("duplicate task names are rejected", function()
    local b = ljbs.new()
    b:addTask("a", function() end)
    local task, err = b:addTask("a", function() end)
    H.eq(task, nil)
    assert(err)
end)

H.test("unknown tasks raise an error", function()
    H.eq(pcall(function() ljbs.new():runTask("missing") end), false)
end)

H.test("circular dependencies raise an error", function()
    local b = ljbs.new()
    b:addTask("a", { "b" }, function() end)
    b:addTask("b", { "a" }, function() end)
    local ok, err = pcall(function() b:runTask("a") end)
    H.eq(ok, false)
    assert(tostring(err):find("Circular dependency"), err)
end)

H.test("a failed task stays failed and is not run again", function()
    local b, runs = ljbs.new(), 0
    b:addTask("test", function() runs = runs + 1 return false, "boom" end)
    b:addTask("release", { "test" }, function() error("must not run") end)

    H.eq(b:runTask("test"), false)
    -- "release" is called twice to catch a task stuck in VISITING.
    for _ = 1, 2 do
        local ok, err = b:runTask("release")
        H.eq(ok, false)
        H.eq(err, "boom")
    end
    H.eq(runs, 1)
end)

H.test("a task cannot run itself", function()
    local b = ljbs.new()
    b:addTask("a", function(self) self:runTask("a") end)
    local ok, err = pcall(function() b:runTask("a") end)
    H.eq(ok, false)
    assert(tostring(err):find("already running"), err)
end)