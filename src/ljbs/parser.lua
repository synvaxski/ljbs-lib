local string_buffer = require "string.buffer"
local table_new = require "table.new"
local fs = require "ljbs.fs"

---@class lbjs_parser
local M = {}

local pattent = [[
package.preload["%s"] = function(...)
# 1 "%s"
%s
end
]]

---@type fun(filemod: string, filepath: string, content: string): string
local function createFromPattern(filemod, filepath, content)
    content = content:gsub("^#!", "--#!")
    return pattent:format(filemod, filepath, content)
end

---@type fun(filepath: string): string
local function getFilemod(filepath)
    assert(filepath:sub(-#".lua") == ".lua", "filepath when parser must normalize")
    local res = filepath:sub(1, -#".lua" - 1):gsub("/", "."):gsub("^.-%.", "", 1)
    return res
end

---@type fun(paths: string[]): string
function M.parse(paths)
    local buf = string_buffer.new(4096)
    for i = 1, #paths do
        local path = paths[i]
        local mod = getFilemod(path)
        local file, err = io.open(path, "rb")
        if not file then
            error("Error when open file: " .. err)
        end
        local content = file:read("*a")
        file:close()

        buf:put(createFromPattern(mod, path, content))
    end
    if type(paths[0]) == "string" then
        buf:put(paths[0])
    end
    return buf:tostring()
end

---@type fun(optiont: ljbs_optiont): string[]
function M.handleOption(optiont)
    local res = table_new(4096, 1)
    local filters = optiont.filters
    local num_filters = filters and #filters or 0
    local index = 1

    for i = 1, #optiont.root do
        local list = fs.listfiles(optiont.root[i])
        for j = 1, #list do
            local item = list[j]
            local keep = true

            for k = 1, num_filters do
                local filter = filters[k]
                if type(filter) == "string" then
                    if not item:find(filter) then
                        keep = false
                        break
                    end
                elseif type(filter) == "function" then
                    item = filter(item)
                    if not item then
                        keep = false
                        break
                    end
                end
            end

            if keep then
                res[index] = item
                index = index + 1
            end
        end
    end

    res[0] = optiont.main

    return res
end


return M