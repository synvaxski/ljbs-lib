-- Usage (from the repository root): luajit test/run.lua
package.path = "src/?.lua;test/?.lua;" .. package.path

local H = require "helper"

local suites = { "test_bundle", "test_filter", "test_loader_cache", "test_task", "test_cmd", "test_fs", "test_module", "test_option", "test_dist" }
for _, suite in ipairs(suites) do
    print(suite)
    require(suite)
end

print(("\n%d passed, %d failed"):format(H.passed, H.failed))
os.exit(H.failed == 0 and 0 or 1)
