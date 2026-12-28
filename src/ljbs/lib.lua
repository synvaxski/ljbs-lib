local parser = require "ljbs.parser"
local fs = require "ljbs.fs"

---@class ljbs_optiont
---@field root string[]
---@field filters (string | function)[]
---@field blacklist_file table<string, boolean>
---@field main string?
---@field outfolder string?
---@field loaders {filter: string, fn: (fun(path: string): boolean, string?)}[]
local M = {}
M.__index = M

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

---@return ljbs_optiont
function M.new()
    local obj = {
        root = {},
        filters = {},
        blacklist_file = {},
        loaders = {}
    }
    obj = setmetatable(obj, M)
    obj:addLoader("%.lua$", function(path)
        local mod = getFilemod(path)
        local file, err = io.open(path, "rb")
        if not file then
            return false, "Error when open file: " .. tostring(err)
        end
        local content = file:read("*a")
        file:close()
        return true, createFromPattern(mod, path, content)
    end)
    return obj
end

---@param path string
---@return integer
function M:addRoot(path)
    local root = self.root
    root[#root+1] = path
    return #root
end

---@param filter string | function
---@param is_static_file boolean?
---@return integer
function M:addFilter(filter, is_static_file)
    local filters = self.filters
    if is_static_file then
        assert(type(filter) == "string")
        self.blacklist_file[filter] = true
        return
    end
    filters[#filters+1] = filter
    return #filter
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
    local res = parser.parse(parser.handleOption(self), self)
    return res
end

---@param filename string
function M:build(filename)
    local outdir = self.outfolder or "."
    local content = self:parse()
    
    local ok, err = loadstring(content)
    if not ok then
        error("Syntax error in bundled output:\n" .. tostring(err), 2)
    end

    local file, err = io.open(outdir .. '/' .. filename, "wb")
    if not file then
        error("Error while create output file: " .. err)
    end
    file:write(content)
    file:close()
end

---@param filename string
function M:buildBC(filename)
    local outdir = self.outfolder or "."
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
local commander = require "ljbs.cmd"

--- Run a single command.
---@param cmd string
---@param kind? ExecKind defaults to "string"
---@param silent? boolean do not echo the output
---@return string | string[] content
---@return integer code
function M:exec(cmd, kind, silent)
    return commander.exec(cmd, kind, silent)
end

--- Run several commands in order, each in its own shell.
---@param cmds string | string[] a string is treated as one command per line
---@param kind? ExecKind defaults to "string"
---@param stop_on_err? boolean stop at the first non-zero exit code
---@param silent? boolean do not echo the output
---@return ExecResult[]? results nil if stopped because of an error
---@return ExecResult? failed
---@return integer? failed_index
function M:execs(cmds, kind, stop_on_err, silent)
    return commander.execs(cmds, kind, stop_on_err, silent)
end

---@param filter string
---@param fn function
---@return integer
function M:addLoader(filter, fn)
    self.loaders[#self.loaders + 1] = {
        filter = filter,
        fn = fn,
    }
    return #self.loaders
end

return M
