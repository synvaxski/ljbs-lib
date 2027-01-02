local string_buffer = require "string.buffer"
local table_new = require "table.new"
local fs = require "ljbs.fs"

---@class ljbs_parser
local M = {}

---@param paths string[]
---@param optiont ljbs_optiont
---@return string
function M.parse(paths, optiont)
    local buf = string_buffer.new(4096)
    local err = {}
    for i = 1, #paths do
        local path = paths[i]
        for j = #optiont.loaders, 1, -1 do
            local loader = optiont.loaders[j]
            if path:find(loader.filter) ~= nil then
                local status, content = loader.fn(path)
                if not status then err[#err + 1] = content or ("Failed to load: " .. path) break end
                if content then buf:put(content) end
                break
            end
        end
    end
    for i = 1, #optiont.othercontent do
        local content = optiont.othercontent[i]
        buf:put(content)
        buf:put("\n")
    end
    if #err > 0 then
        for i = 1, #err do
            print(err[i])
        end
        error("Parse failed")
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
        local root = optiont.root[i]
        local info = fs.stat(fs.normalize(root))
        if not info or not info.dir then
            error(("Root is not a directory: '%s'"):format(root), 0)
        end

        local list = fs.listfiles(root)
        table.sort(list)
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