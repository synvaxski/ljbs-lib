# ljbs -- A simple LuaJIT Build System

ljbs is a library for writing LuaJIT build scripts. It is not just a bundler: you describe the build in Lua.

- Build into a single LuaJIT source file or a single bytecode file
- Multiple source roots
- Path filters
- Custom loaders for other file types
- Extra modules and raw content
- `-D` command line options
- Tasks with dependencies
- Shell command helpers
- Per-file cache helpers

*...and more in the future (if any).*

## Highlights

- **Pure LuaJIT**, **zero dependencies**
- **Self-hosting**: ljbs builds itself
- Small: the built `ljbs.lua` is a single file of about 900 lines
- Lists files and creates directories through FFI and the OS API (Linux, Windows, macOS)

## Requirements

A **recent LuaJIT 2.1**. ljbs uses FFI, `string.buffer` and newer syntax (`continue`, `x -> do ... end`), so it **does not run on vanilla Lua or older LuaJIT**.

## Building ljbs

`build.lua` itself does `require "ljbs"`, so the first build has to load ljbs from the sources (bash):

```sh
LUA_PATH="src/?.lua;;" luajit -e 'package.loaded.ljbs = require "ljbs.lib"' build.lua
```

This creates `ljbs.lua`. After that:

```sh
luajit build.lua           # build ljbs.lua
luajit build.lua buildbc   # build ljbs.ljbc (bytecode)
```

## Quick start

Copy `ljbs.lua` next to your project:

```
project/
├── ljbs.lua
├── build.lua
└── src/
    └── app/
        └── util.lua
```

```lua
-- build.lua
local build = require "ljbs"
local b = build.new()

b:addRoot("src/")
b:addFilter("!/test/")               -- skip test folders
b:setMain('require "app.util"')      -- entry code, appended to the output
b:setOutputFolder("out")

b:build("app.lua")                   -- out/app.lua
b:buildBC("app.ljbc")                -- out/app.ljbc
```

```sh
luajit build.lua
luajit out/app.lua
```

## How bundling works

Each `.lua` file found under the roots is wrapped in `package.preload[name]`, and the main content is appended at the end. Line number directives keep error messages pointing at the original files.

The module name is the file path **without its first directory and the `.lua` extension**, with `/` replaced by `.`:

| File | Module name |
| --- | --- |
| `src/app/util.lua` | `app.util` |
| `src/app/init.lua` | `app.init` (not `app`) |

`init.lua` gets no special handling, just like a relative path in the default `package.path` on POSIX systems, where `./?/init.lua` is not searched.

If several files map to the same module name, the one from the root added last wins, so a later root can override an earlier one. The others are still included in the output.

Symlinked directories are not followed. Add the target folder as another root instead.

> **Warning:** do **not** use `../` in a root path. It produces wrong module names.

Write roots as plain relative paths such as `src/`. With `./src/`, the module above becomes `src.app.util` instead of `app.util`.

## API

### Setup

| API | Description |
| --- | --- |
| `build.new()` | Create a new builder |
| `b:addRoot(path)` | Add a source root, scanned recursively |
| `b:addFilter(filter, is_static_file?)` | Add a path filter, see [Filters](#filters) |
| `b:addLoader(pattern, fn)` | Add a loader for paths matching a Lua pattern, see [Loaders](#loaders) |
| `b:setMain(content)` | Set the code appended to the end of the output |
| `b:setMainFile(path)` | Same, read from a file. That file is not bundled as a module if `path` is spelled as the scanner lists it (e.g. `src/main.lua`) |
| `b:setOutputFolder(path)` | Set the output folder (created if missing, default `.`) |
| `b:addModule(path, name)` | Bundle one file as module `name`, see [Extra modules and content](#extra-modules-and-content) |
| `b:addContent(code)` | Add raw Lua code to the output |

### Build

| API | Description |
| --- | --- |
| `b:parse()` | Return the bundled source as a string |
| `b:build(filename)` | Bundle, check the syntax and write the source file |
| `b:buildBC(filename)` | Bundle, compile and write the bytecode file |

### Filters

Filters apply to every file path, such as `src/app/util.lua`.

| Filter | Effect |
| --- | --- |
| `"pattern"` | Include filter: if any exist, a path must match at least one of them |
| `"!pattern"` | Exclude filter: matching paths are dropped |
| `function(path)` | Return `nil` to leave the path as is, `false` to drop it, or a string to replace it |
| `"exact/path.lua", true` | Drop exactly this path (no pattern matching) |

String filters are [Lua patterns](https://www.lua.org/manual/5.1/manual.html#5.4.1), so write `%.` for a literal dot.

### Loaders

Only `.lua` files are loaded by default; other files are ignored. A loader receives the path and returns `true, content`, or `false, error_message`. The content is copied into the output as is.

```lua
b:addLoader("%.txt$", function(path)
    local file, err = io.open(path, "rb")
    if not file then return false, err end
    local text = file:read("*a")
    file:close()
    return true, ("package.preload[%q] = function() return %q end\n"):format(path, text)
end)
```

The first matching loader wins. The built-in `.lua` loader is registered first, so it cannot be overridden with `addLoader`.

### Extra modules and content

`b:addModule(path, name)` bundles a single file under a module name you choose. The file does not need to be inside a root. The file is read immediately, and a missing file raises an error. Filters do not apply to it.

```lua
b:addModule("vendor/json.lua", "json")  -- require "json"
```

`b:addContent(code)` adds Lua code as is, without wrapping it in a module.

The output is ordered as follows:

1. Files found under the roots
2. `addModule` and `addContent` entries, in call order
3. The main content

So `addModule` overrides a scanned module with the same name.

### Package loader

A bundled program that relies on relative `package.path` entries such as `./lib/?.lua` would not find its modules, because they now live in `package.preload`. `build.packageloader` is a Lua snippet that fixes this. Add it to the output:

```lua
b:addContent(build.packageloader)
```

At run time it inserts a searcher into `package.loaders`, right after the preload searcher. For every `package.path` entry that starts with `./` (or `.\`) and ends with `.lua`, it builds a `package.preload` key:

| `package.path` entry | `require "x"` looks up |
| --- | --- |
| `./?.lua` | `x` |
| `./lib/?.lua` | `lib.x` |
| `./?/init.lua` | `x.init` |

Other entries are ignored. The snippet only runs when the main content starts, so `require` calls that need it must come from the main content or later.

### Command line options

`build.getOption(...)` reads `-D` arguments into a table. It accepts the arguments themselves or a table such as `arg`. Other arguments are ignored.

| Argument | Result |
| --- | --- |
| `-Ddebug` | `debug = true` |
| `-Ddebug=false` | `debug = false` |
| `-Dlevel=2` | `level = 2` (number) |
| `-Dname=app` | `name = "app"` |
| `-Dexpr=a=b` | `expr = "a=b"` |

Anything `tonumber` accepts becomes a number, so `-Dversion=1.10` gives `1.1`.

```lua
local opt = build.getOption(...)
if opt.debug then b:addContent("DEBUG = true") end
```

If your script also takes a task name from `...`, make sure a `-D` argument is not passed to `runTask` as the name.

### Paths

`build.getFullPath(script, name?)` returns the folder of `script` (usually `arg[0]`), with `/` separators. It returns `./` if `script` has no folder. If `name` is given, its dots become `/` and it is appended. The result is absolute only if `script` is absolute.

```lua
local here = build.getFullPath(arg[0])  -- "tools/" for "tools/build.lua"
b:addModule(here .. "vendor/json.lua", "json")
```

> **Warning:** be careful when passing the result to `addRoot`. Module names only drop the **first** directory of a path, so a deeper root such as `tools/src/` produces names like `src.app.util`.

### Tasks

| API | Description |
| --- | --- |
| `b:addTask(name, deps?, fn)` | Register a task. `fn` receives the builder. Returns `nil, error` if the name is taken |
| `b:runTask(name)` | Run a task after its dependencies, each at most once. Errors on unknown tasks, circular dependencies and a task running itself |
| `build.isRunStandalone(...)` | `true` when the script is run directly rather than `require`d |

A task that returns `false, error` is marked as failed, and so is every task that depends on it. Running a failed task again returns the same `false, error` without calling `fn`. To retry, use a new builder or run the script again.

```lua
local build = require "ljbs"

if build.isRunStandalone(...) then
    local b = build.new()

    b:addTask("build", function(b)
        b:addRoot("src/")
        b:build("app.lua")
    end)
    b:addTask("test", { "build" }, function(b)
        local _, code = b:exec("luajit app.lua")
        if code ~= 0 then return false, "test failed" end
    end)

    local ok, err = b:runTask(... or "build")
    if ok == false then error(err) end
end
```

### Shell commands

| API | Description |
| --- | --- |
| `b:exec(cmd, kind?, silent?)` | Run a command. Returns the output (stdout and stderr) and the exit code. `kind` is `"string"` (default) or `"table"` (lines) |
| `b:execs(cmds, kind?, stop_on_err?, silent?)` | Run a list of commands, or one per line of a string. Returns a list of `{ content, code }`; with `stop_on_err`, a failure returns `nil, result, index` |

### Cache

These are helpers for your own loaders. `build` and `buildBC` do not cache anything by themselves.

| API | Description |
| --- | --- |
| `b:setCacheFolder(path)` | Set the cache folder (created if missing) |
| `build.getBuildKey(files)` | Hash the contents of a list of files, e.g. your build scripts |
| `b:cacheFile(path, content, key)` | Cache `content` for a source file |
| `b:getCache(path, key)` | Return the cached content, or `nil, reason` if the key, size or modification time changed |

## License

MIT, see [LICENSE.txt](LICENSE.txt).