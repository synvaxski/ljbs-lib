# ljbs -- A simple LuaJIT Build System
This isnt a bundler tool, this is a library for luajit build process, including:
- Build to single luajit source file or single luajit bytecode file
- Multi-root
- Path filter
*...and many things in future(if any)*

# Product doneness
- **Pure LuaJIT**
- It can **self-hosting(builds itself)**
- Output after build only **≈ 400 LOC**
- **Zero dependencies**
- List file and mkdir **through ffi using OS api(Linux, Win, Mac)**
- It's using ffi and **line number directive in lastest luajit**, so it **can't run on vanilla lua and old luajit**

# How to use?
You have to create a build.lua file or similar file, it require ljbs `local build = require "ljbs"`. After, we have api:
| Api | Description |
| --- | --- |
| `.new()` | Look name and guess |
| `:addRoot(path: string)` | Add new root path |
| `:addFilter(filter: string or function)` |  Add new filter for apply to the all path, if it's string, using string.find if not exist that's path will get out, if it's function, fn will handle it, if return truthy the item will be return val, if falsy the path will get out |
| `:setMain(content: string)`/`:setMainFile(path: string)` | Add main content, that content will paste to end of the output file |
| `:setOutputFolder(path: string)` | The folder for export built file |
| `:parse()` | parse and return bundled source |
| `:build(filename: string)` | Parse and export to file |
| `:buildBC(filename: string)` | Parse and build bytecode then export to file |