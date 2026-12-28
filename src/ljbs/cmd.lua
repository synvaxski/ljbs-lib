---@diagnostic disable
---! Genrate by claude
--- Run shell commands and capture merged stdout/stderr plus the exit code.
--- Requires LuaJIT.
local M = {}

---@alias ExecKind "string" | "table"

---@class ExecResult
---@field content string | string[]
---@field code integer

local IS_WINDOWS = jit.os == "Windows"

-- LuaJIT's io.popen does not reliably report the exit status,
-- so the shell prints it after the output, behind this marker.
local MARKER = "__EXIT_CODE__:"

--- Wrap a command so that stderr is merged and the exit code is appended.
---@param cmd string
---@return string
local function wrap(cmd)
    if IS_WINDOWS then
        -- "call" delays %errorlevel% expansion until the command has finished.
        return ("(%s) 2>&1 & echo.& call echo %s%%^errorlevel%%"):format(cmd, MARKER)
    end
    -- A child shell survives "exit", trailing comments and syntax errors.
    local quoted = "'" .. cmd:gsub("'", "'\\''") .. "'"
    return ("/bin/sh -c %s 2>&1; printf '\\n%s%%d' \"$?\""):format(quoted, MARKER)
end

--- Separate the command output from the appended exit code.
---@param raw string
---@return string output
---@return integer code -1 if the marker is missing
local function unwrap(raw)
    -- Remove only the single newline added by wrap(), keep the rest untouched.
    local output, code = raw:match("^(.*)\r?\n" .. MARKER .. "(%-?%d+)%s*$")
    if not output then
        return raw, -1
    end
    return output, tonumber(code)
end

---@param text string
---@return string[]
local function split_lines(text)
    local lines = {}
    if text == "" then
        return lines
    end
    if text:sub(-1) ~= "\n" then
        text = text .. "\n"
    end
    for line in text:gmatch("([^\n]*)\n") do
        lines[#lines + 1] = line:gsub("\r$", "")
    end
    return lines
end

---@param kind any
local function check_kind(kind)
    if kind ~= "string" and kind ~= "table" then
        -- Level 3 points at the caller of the public function.
        error(("bad argument #2 (expected 'string' or 'table', got '%s')"):format(tostring(kind)), 3)
    end
end

--- Run a single command.
---@param cmd string
---@param kind? ExecKind defaults to "string"
---@param silent? boolean do not echo the output
---@return string | string[] content
---@return integer code
function M.exec(cmd, kind, silent)
    kind = kind or "string"
    check_kind(kind)

    local pipe, err = io.popen(wrap(cmd), "r")
    if not pipe then
        error("failed to start command: " .. tostring(err), 2)
    end
    local raw = pipe:read("*a") or ""
    pipe:close()

    local output, code = unwrap(raw)
    if not silent then
        io.write(output)
        io.flush()
    end

    if kind == "table" then
        return split_lines(output), code
    end
    return output, code
end

--- Run several commands in order, each in its own shell.
---@param cmds string | string[] a string is treated as one command per line
---@param kind? ExecKind defaults to "string"
---@param stop_on_err? boolean stop at the first non-zero exit code
---@param silent? boolean do not echo the output
---@return ExecResult[]? results nil if stopped because of an error
---@return ExecResult? failed
---@return integer? failed_index
function M.execs(cmds, kind, stop_on_err, silent)
    kind = kind or "string"
    check_kind(kind)

    if type(cmds) == "string" then
        local list = {}
        for line in cmds:gmatch("[^\r\n]+") do
            line = line:match("^%s*(.-)%s*$")
            if line ~= "" then
                list[#list + 1] = line
            end
        end
        cmds = list
    end

    local results = {}
    for i, cmd in ipairs(cmds) do
        local content, code = M.exec(cmd, kind, silent)
        results[i] = { content = content, code = code }

        if stop_on_err and code ~= 0 then
            return nil, results[i], i
        end
    end
    return results
end

return M