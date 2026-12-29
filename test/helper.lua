-- Minimal test helpers, no external dependencies.
local fs = require "ljbs.fs"

local H = { passed = 0, failed = 0 }

-- Scratch directory. It is the first path component, so it is dropped from module names.
H.tmp = "tmp_test"

local created = {}

---Run one test case and record the result.
function H.test(name, fn)
    local ok, err = xpcall(fn, debug.traceback)
    if ok then
        H.passed = H.passed + 1
        print("  ok   " .. name)
    else
        H.failed = H.failed + 1
        print("  FAIL " .. name .. "\n" .. tostring(err))
    end
    H.cleanup()
end

function H.eq(actual, expected, msg)
    if actual ~= expected then
        error(("%sexpected %q, got %q"):format(msg and msg .. ": " or "",
            tostring(expected), tostring(actual)), 2)
    end
end

---Remember a path so that cleanup() removes it.
function H.track(path)
    created[#created + 1] = path
    return path
end

---Create a file (and its parent folders) inside the scratch directory.
function H.write(relpath, content)
    local path = H.tmp .. "/" .. relpath
    local dir = H.tmp
    assert(fs.mkdir(dir))
    H.track(dir)
    for part in relpath:gmatch("([^/]+)/") do
        dir = dir .. "/" .. part
        assert(fs.mkdir(dir))
        H.track(dir)
    end
    local file = assert(io.open(path, "wb"))
    file:write(content)
    file:close()
    H.track(path)
    return path
end

function H.read(path)
    local file = assert(io.open(path, "rb"))
    local content = file:read("*a")
    file:close()
    return content
end

---Return the sorted module names found in a bundled source.
function H.modules(source)
    local names = {}
    for name in source:gmatch('package%.preload%["(.-)"%]') do
        names[#names + 1] = name
    end
    table.sort(names)
    return table.concat(names, ",")
end

local ffi = require "ffi"
if ffi.os == "Windows" then
    ffi.cdef "int RemoveDirectoryA(const char *path);"
end

---Remove tracked paths, newest first.
function H.cleanup()
    for i = #created, 1, -1 do
        local path = created[i]
        -- os.remove cannot delete directories on Windows.
        if not os.remove(path) and ffi.os == "Windows" then
            ffi.C.RemoveDirectoryA(path)
        end
        created[i] = nil
    end
end

return H
