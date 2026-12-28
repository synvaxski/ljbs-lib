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

---@param filemod string
---@param filepath string
---@param content string
---@return string
local function createFromPattern(filemod, filepath, content)
    content = content:gsub("^#!", "--#!")
    return pattent:format(filemod, filepath, content)
end

---@param filepath string
---@return string
local function getFilemod(filepath)
    assert(filepath:sub(-#".lua") == ".lua", "filepath when parser must normalize")
    local res = filepath:sub(1, -#".lua" - 1):gsub("/", "."):gsub("^.-%.", "", 1)
    return res
end

---@param paths string[]
---@return string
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

---@param optiont ljbs_optiont
---@return string[]
function M.handleOption(optiont)
    local res = table_new(4096, 1)
    local filters = optiont.filters
    local num_filters = filters and #filters or 0
    local blacklist_file = optiont.blacklist_file
    local index = 1

    for i = 1, #optiont.root do
        local list = fs.listfiles(optiont.root[i])
        for j = 1, #list do
            local item = list[j]
            local keep = true

            if blacklist_file[item] then
                keep = false
            end

            if keep and num_filters > 0 then
                local has_whitelist = false
                local matched_whitelist = false
                for k = 1, num_filters do
                    local filter = filters[k]
                    if type(filter) == "string" then
                        local is_blacklist = filter:sub(1, 1) == "!"
                        local pattern = is_blacklist and filter:sub(2) or filter

                        if pattern ~= "" then
                            local found = item:find(pattern, 1) ~= nil
                            if is_blacklist then
                                if found then
                                    keep = false
                                    break
                                end
                            else
                                has_whitelist = true
                                if found then
                                    matched_whitelist = true
                                end
                            end
                        end
                    elseif type(filter) == "function" then
                        local filter_res = filter(item)
                        if filter_res == nil then
                        elseif not filter_res then
                            keep = false
                            break
                        else
                            item = filter_res
                        end
                    end
                end
                if keep and has_whitelist and not matched_whitelist then
                    keep = false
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