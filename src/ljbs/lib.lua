local parser = require "ljbs.parser"
local fs = require "ljbs.fs"

---@class ljbs_optiont
---@field root string[]
---@field filters (string | function)[]
---@field blacklist_file table<string, boolean>
local M = {}
M.__index = M

---@type fun(): ljbs_optiont
function M.new()
    local obj = {
        root = {},
        filters = {},
        blacklist_file = {},
    }
    return setmetatable(obj, M)
end

---@type fun(self: ljbs_optiont, path: string)
function M:addRoot(path)
    local root = self.root
    root[#root+1] = path
end

---@type fun(self: ljbs_optiont, filter: string | function, is_static_file: boolean?)
function M:addFilter(filter, is_static_file)
    local filters = self.filters
    if is_static_file then
        assert(type(filter) == "string")
        self.blacklist_file[filter] = true
        return
    end
    filters[#filters+1] = filter
end

---@type fun(self: ljbs_optiont, main: string)
function M:setMain(main)
    self.main = main
end

---@type fun(self: ljbs_optiont, mainfile: string)
function M:setMainFile(mainfile)
    local file, err = io.open(mainfile)
    if not file then
        error("Error while open main file: " .. err)
    end
    local main_content = file:read("*a")
    file:close()
    
    local pattern = [[
# 1 "%s"
%s
    ]]

    self:setMain(pattern:format(mainfile, main_content))
    self:addFilter(mainfile, true)
end

---@type fun(self: ljbs_optiont, path: string)
function M:setOutputFolder(path)
    local ok, err = fs.mkdir(path)
    if not ok then
        error("Error while make build directory: " .. err)
    end
    self.outfolder = path
end

---@type fun(self: ljbs_optiont): string
function M:parse()
    local res = parser.parse(parser.handleOption(self)):gsub("[ \t]*%-%-%-%s*@[^\n]*\n?", "\n") -- Clear LuaCATS
    return res
end

---@type fun(self: ljbs_optiont, filename: string)
function M:build(filename)
    local outdir = self.outfolder or ""
    local content = self:parse()
    local file, err = io.open(outdir .. '/' .. filename, "wb")
    if not file then
        error("Error while create output file: " .. err)
    end
    file:write(content)
    file:close()
end

---@type fun(self: ljbs_optiont, filename: string)
function M:buildBC(filename)
    local outdir = self.outfolder or ""
    local bcfunc, err = loadstring(self:parse())
    if not bcfunc then
        error("Error while parse file: " .. err)
    end
    local bcstring = string.dump(bcfunc)
    local file, err = io.open(outdir .. '/' .. filename, "wb")
    if not file then
        error("Error while create output file: " .. err)
    end
    file:write(bcstring)
    file:close()
end

return M