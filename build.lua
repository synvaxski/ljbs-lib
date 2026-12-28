
---@param b ljbs_optiont
local function common_build(b)
    b:addRoot("src/")
    b:setMain[=[
# 1 "ljbs.lua"
return require "ljbs.lib"
--[[
MIT License

Copyright (c) 2026 Synvaxski

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
]]
    ]=]
end

---@type ljbs_optiont
local build = require "ljbs"
if build.isRunStandalone(...) then
    local b = build.new()

    b:addTask("build", b -> do
        common_build(b)
        b:build("ljbs.lua")
    end)
    b:addTask("buildbc", b -> do
        common_build(b)
        b:buildBC("ljbs.ljbc")
    end)
    b:addTask("test", {"build"},b -> do
        local _, code = b:exec("luajit test/run.lua")
        if code ~= 0 then return false, "tests failed" end
    end)

    local status, err = b:runTask(... or "build")
    if status == false then error(err) end
end