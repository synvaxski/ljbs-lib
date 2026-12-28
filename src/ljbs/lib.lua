local parser = require "ljbs.parser"
local fs = require "ljbs.fs"

---@class ljbs_optiont
---@field root string[]
---@field filters (string | function)[]
---@field blacklist_file table<string, boolean>
---@field main string?
---@field outfolder string?
local M = {}
M.__index = M

---@return ljbs_optiont
function M.new()
    local obj = {
        root = {},
        filters = {},
        blacklist_file = {},
    }
    return setmetatable(obj, M)
end

---@param path string
function M:addRoot(path)
    local root = self.root
    root[#root+1] = path
end

---@param filter string | function
---@param is_static_file boolean?
function M:addFilter(filter, is_static_file)
    local filters = self.filters
    if is_static_file then
        assert(type(filter) == "string")
        self.blacklist_file[filter] = true
        return
    end
    filters[#filters+1] = filter
end

---@param main string
function M:setMain(main)
    self.main = main
end

---@param mainfile string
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

---@param path string
function M:setOutputFolder(path)
    local ok, err = fs.mkdir(path)
    if not ok then
        error("Error while make build directory: " .. err)
    end
    self.outfolder = path
end

---@return string
function M:parse()
    local res = parser.parse(parser.handleOption(self)):gsub("[ \t]*%-%-%-%s*@[^\n]*\n?", "\n") -- Clear LuaCATS
    return res
end

---@param filename string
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

---@param filename string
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
