---@diagnostic disable: unnecessary-if
local parser = require "ljbs.parser"
local fs = require "ljbs.fs"
---@enum ljbs_TaskStatus
local TaskStatus = {
    VISITING = 1,
    DONE = 2,
    FAILED = 3,
}

---@class ljbs_optiont
---@field root string[]
---@field filters (string | function)[]
---@field blacklist_file table<string, boolean>
---@field main string?
---@field outfolder string?
---@field loaders {filter: string, fn: (fun(path: string): boolean, string?)}[]
---@field cachefolder string?
---@field tasks (table<string, {deps: (string[])?, fn: (fun(b: ljbs_optiont): boolean?, string?)}>)
---@field task_status table<string, ljbs_TaskStatus>
---@field task_call_stack string[]
---@field task_error table<string, string>
---@field othercontent string[]
local M = {}
M.__index = M

M.pattent = [[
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
    return M.pattent:format(filemod, filepath, content)
end

---@param filepath string
---@return string
local function getFilemod(filepath)
    assert(filepath:sub(-#".lua") == ".lua", "filepath when parser must normalize")
    local res = filepath:sub(1, -#".lua" - 1):gsub("/", "."):gsub("^.-%.", "", 1)
    if res:sub(1, 1) == "." then res = res:sub(2) end
    return res
end

---@return ljbs_optiont
function M.new()
    local obj = {
        root = {},
        filters = {},
        blacklist_file = {},
        loaders = {},
        tasks = {},
        task_status = {},
        task_call_stack = {},
        task_error = {},
        othercontent = {},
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
---@return integer?
function M:addFilter(filter, is_static_file)
    local filters = self.filters
    if is_static_file then
        assert(type(filter) == "string")
        self.blacklist_file[filter] = true
        return
    end
    filters[#filters+1] = filter
    return #filters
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
---@param fn fun(path: string): boolean, string?
---@return integer
function M:addLoader(filter, fn)
    self.loaders[#self.loaders + 1] = {
        filter = filter,
        fn = fn,
    }
    return #self.loaders
end

--- This fn using FNV-1a 64-bit
---@param str string
---@return string
local function hash64(str)
    local h = 0xcbf29ce484222325ULL
    for i = 1, #str do
        h = bit.bxor(h, str:byte(i)) * 0x100000001b3ULL
    end
    return bit.tohex(h)
end

---@param allfile string[]
---@return string key
function M.getBuildKey(allfile)
    local strbuf = require "string.buffer".new(4096)
    for i = 1, #allfile do
        local filepath = allfile[i]
        local file, err = io.open(filepath, "rb")
        if not file then error("Error while hash build file: " .. err, 2) end
        local content = file:read("*a") file:close()
        strbuf:put(content)
    end
    return hash64(strbuf:get())
end

---@param path string
function M:setCacheFolder(path)
    local status, err = fs.mkdir(path)
    if not status then error(err) end
    self.cachefolder = path
end

---@param path string
---@param key string
---@return string?, string?
function M:getCache(path, key)
    if not self.cachefolder then return nil, "Cache folder not yet declared" end
    local cachepath = self.cachefolder .. "/" .. hash64(path)
    local file, err = io.open(cachepath, "rb")
    if not file then return nil, err end
    local first_line = file:read("*l")
    local size, mtime = fs.size_mtime(path)
    if not size then return nil, "Read stat file failed: "..mtime end
    local cachekey = ("--LJBS-CACHE(%s):%s:%s:%s"):format(key, mtime, size, path)
    if cachekey == first_line then
        local content = file:read("*a") file:close()
        return content
    end
    file:close()
    return nil, "Old cache"
end

---@param path string
---@param content string
---@param key string
function M:cacheFile(path, content, key)
    if not self.cachefolder then return nil, "Cache folder not yet declared" end
    local size, mtime = fs.size_mtime(path)
    if not size then return nil, "Read stat file failed: "..mtime end

    local file, err = io.open(self.cachefolder .. "/" .. hash64(path), "wb")
    if not file then error("Error while cache file: "..err) end

    local cachekey = ("--LJBS-CACHE(%s):%s:%s:%s"):format(key, mtime, size, path)
    file:write(cachekey .. "\n")
    file:write(content)
    file:close()
    return true
end

---@param name string
---@param option string[]?
---@param fn (fun(b: ljbs_optiont): boolean?, string?)
---@return {deps: (string[])?, fn: (fun(b: ljbs_optiont): boolean?, string?)}?, string?
---@overload fun(name: string, fn: (fun(b: ljbs_optiont): boolean?, string?)): {deps: (string[])?, fn: (fun(b: ljbs_optiont): boolean?, string?)}?, string?
function M:addTask(name, option, fn)
    if self.tasks[name] then return nil, "Already have this task" end
    if type(option) == "function" then
        fn = option
        option = nil
    end
    assert(type(name) == "string", "Task's name must be string")
    assert(type(fn) == "function", "fn must be function")
    assert(type(option) == "table" or option == nil, "option must be table(array of string name)")
    self.tasks[name] = {
        deps = option,
        fn = fn,
    }
    return self.tasks[name]
end

---@param name string?
---@return boolean?, string?
function M:runTask(name)
    if self.task_status[name] == TaskStatus.DONE then return end
    if self.task_status[name] == TaskStatus.FAILED then return false, self.task_error[name] end
    if self.task_status[name] == TaskStatus.VISITING then
        error(("Circular dependency: task '%s' is already running"):format(name), 2)
    end

    ---@type {deps: (string[])?, fn: (fun(b: ljbs_optiont): boolean?, string?)}
    local runner = self.tasks[name]
    if not runner then error(("Can't run task: unknown task: '%s'"):format(name), 2) end

    self.task_call_stack[#self.task_call_stack + 1] = name
    self.task_status[name] = TaskStatus.VISITING
    for i = 1, (runner.deps and #runner.deps or 0) do
        local task_deps = runner.deps[i]
        if self.task_status[task_deps] == TaskStatus.DONE then
            continue
        elseif self.task_status[task_deps] == TaskStatus.VISITING then
            error("Circular dependency: " .. table.concat(self.task_call_stack, " -> ") .. " -> " .. task_deps)
        end
        local status, err = self:runTask(task_deps)
        if status == false then
            self.task_status[name] = TaskStatus.FAILED
            self.task_error[name] = err
            self.task_call_stack[#self.task_call_stack] = nil
            return status, err
        end
    end
    local status, err = runner.fn(self)
    if status == false then
        self.task_status[name] = TaskStatus.FAILED
        self.task_error[name] = err
    else
        self.task_status[name] = TaskStatus.DONE
    end
    self.task_call_stack[#self.task_call_stack] = nil
    return status, err
end

function M.isRunStandalone(...)
    local a1, a2 = ...
    return arg ~= nil and
        select("#", ...) == #arg
        and a1 == arg[1]
        and a2 == arg[2]
end

local BOOLEAN_MAP = { ["true"] = true, ["false"] = false }

---@overload fun(arg: string[]): table<string, any>
---@overload fun(...: string): table<string, any>
function M.getOption(...)
    local first = ...
    ---@type string[]
    local t = type(first) == "table" ? first : {...}
    local res = {}
    for i = 1, #t do
        local option = t[i]
        if option:sub(1, 2) == "-D" then
            local pos = option:find("=", 1, true)
            if pos then
                local key = option:sub(3, pos - 1)
                local rawvalue = option:sub(pos + 1)
                local value = tonumber(rawvalue) or BOOLEAN_MAP[rawvalue] ?? rawvalue
                res[key] = value
            else
                res[option:sub(3)] = true
            end
        end
    end
    return res
end

---@param content string
function M:addContent(content)
    self.othercontent[#self.othercontent + 1] = content
end

---@param path string
function M:addModule(path, mod)
    local f, err = io.open(path, "rb")
    if not f then error("Error while add module " .. err) end
    local content = f:read("*a") f:close()
    if path:sub(1, 2) == "./" then path = path:sub(3) end
    self:addContent(createFromPattern(mod, path, content))
end

---@param mainexec string
---@param mod string?
function M.getFullPath(mainexec, mod)
    mainexec = mainexec:gsub("\\", "/"):match("^(.*/)") or "./"
    mod = mod and mod:gsub("%.", "/") or ""
    return mainexec .. mod
end

M.packageloader = [[

table.insert(package.loaders, 2, function(module_name)
    if type(package.path) ~= "string" then
        error("'package.path' must be a string")
    end
    if type(package.preload) ~= "table" then
        error("'package.preload' must be a table")
    end

    local errors = {}
    for template in package.path:gmatch("[^;]+") do
        local norm = template:gsub("\\", "/")

        if norm:sub(1, 2) == "./" and norm:sub(-#".lua") == ".lua" then
            local key = norm:sub(3, -#".lua" - 1)
                            :gsub("%?", module_name)
                            :gsub("[/\\]", ".")
            local chunk = package.preload[key]
            if chunk ~= nil then
                return chunk, ":preload:" .. key
            end
            table.insert(errors, ("\n\tno field package.preload['%s']"):format(key))
        end
    end
    return table.concat(errors)
end)

]]

return M
