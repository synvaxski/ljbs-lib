---@diagnostic disable
-- This file gen by claude
local ffi, bit = require("ffi"), require("bit")
local C = ffi.C
local is_win = ffi.os == "Windows"
local scan, make, is_dir, last_error, stat
 
if is_win then
  ffi.cdef[[
    typedef struct { uint32_t attr, pad[10]; uint16_t name[260], alt[14]; } FDATA;
    void *FindFirstFileW(const uint16_t *p, FDATA *d);
    int FindNextFileW(void *h, FDATA *d);
    int FindClose(void *h);
    int MultiByteToWideChar(unsigned cp, uint32_t f, const char *s, int n, uint16_t *o, int on);
    int WideCharToMultiByte(unsigned cp, uint32_t f, const uint16_t *s, int n, char *o, int on, void *d, void *u);
    typedef struct { uint32_t attr, times[6], size_hi, size_lo; } FATTR;
    int GetFileAttributesExW(const uint16_t *path, int level, FATTR *d);
    int CreateDirectoryW(const uint16_t *path, void *security);
    uint32_t GetFileAttributesW(const uint16_t *path);
    uint32_t GetLastError(void);
  ]]
  local buf, data = ffi.new("char[1024]"), ffi.new("FDATA")
 
  local function wide(s)
    local n = C.MultiByteToWideChar(65001, 0, s, -1, nil, 0)
    local w = ffi.new("uint16_t[?]", n)
    C.MultiByteToWideChar(65001, 0, s, -1, w, n)
    return w
  end
 
  function scan(dir, out)
    local base = (dir == "/" and "" or dir) .. "/"
    local h = C.FindFirstFileW(wide(base .. "*"), data)
    if h == ffi.cast("void *", -1) then return end
    local subdirs = {}
    repeat
      C.WideCharToMultiByte(65001, 0, data.name, -1, buf, 1024, nil, nil)
      local name = ffi.string(buf)
      local path = base .. name
      if bit.band(data.attr, 0x10) == 0 then
        out[#out + 1] = path
      elseif name ~= "." and name ~= ".." and not (bit.band(data.attr, 0x400) ~= 0
        and (data.pad[8] == 0xA000000C or data.pad[8] == 0xA0000003)) then
        subdirs[#subdirs + 1] = path
      end
    until C.FindNextFileW(h, data) == 0
    C.FindClose(h)
    for _, path in ipairs(subdirs) do scan(path, out) end
  end
 
  function make(path) C.CreateDirectoryW(wide(path), nil) end
 
  function is_dir(path)
    local attr = C.GetFileAttributesW(wide(path))
    return attr ~= 0xFFFFFFFF and bit.band(attr, 0x10) ~= 0
  end
 
  function last_error() return "Windows error " .. C.GetLastError() end
 
  local attr = ffi.new("FATTR")
  local function unix(i) return math.floor((attr.times[i + 1] * 4294967296 + attr.times[i]) / 1e7 - 11644473600) end
  function stat(path)
    if C.GetFileAttributesExW(wide(path), 0, attr) == 0 then return nil, last_error() end
    return {
      size = attr.size_hi * 4294967296 + attr.size_lo,
      mtime = unix(4), atime = unix(2), ctime = unix(0),
      dir = bit.band(attr.attr, 0x10) ~= 0,
    }
  end
else
  local fields = ffi.os == "OSX"
    and "uint64_t ino, off; uint16_t reclen, namlen; uint8_t type; char name[1024];"
    or "uint64_t ino, off; uint16_t reclen; uint8_t type; char name[256];"
  local readdir = ffi.os ~= "OSX" and "readdir64" or ffi.arch == "x64" and "readdir$INODE64" or "readdir"
  local opendir = ffi.os == "OSX" and ffi.arch == "x64" and "opendir$INODE64" or "opendir"
  ffi.cdef("typedef struct { " .. fields .. " } fsutil_dirent;" ..
    "void *fsutil_opendir(const char *p) __asm__(\"" .. opendir .. "\");" ..
    "fsutil_dirent *fsutil_readdir(void *d) __asm__(\"" .. readdir .. "\");")
  ffi.cdef[[
    int closedir(void *d);
    intptr_t readlink(const char *p, char *b, size_t n);
    int mkdir(const char *path, unsigned int mode);
    int access(const char *path, int mode);
    char *strerror(int err);
  ]]
  local link = ffi.new("char[1]")
 
  function scan(dir, out, maybe_file)
    local d = C.fsutil_opendir(dir)
    if d == nil then
      if maybe_file then out[#out + 1] = dir end
      return
    end
    local subdirs = {}
    while true do
      local e = C.fsutil_readdir(d)
      if e == nil then break end
      local name = ffi.string(e.name)
      if name ~= "." and name ~= ".." then
        local path, t = (dir == "/" and "" or dir) .. "/" .. name, e.type
        if t == 4 or t == 0 and C.readlink(path, link, 1) < 0 then
          subdirs[path] = t == 0
        else
          out[#out + 1] = path
        end
      end
    end
    C.closedir(d)
    for path, unknown in pairs(subdirs) do scan(path, out, unknown) end
  end
 
  function make(path) C.mkdir(path, 511) end
 
  function is_dir(path) return C.access(path .. "/", 0) == 0 end
 
  function last_error() return ffi.string(C.strerror(ffi.errno())) end
 
  local function info(size, mtime, atime, ctime, mode)
    return { size = tonumber(size), mtime = tonumber(mtime), atime = tonumber(atime),
      ctime = tonumber(ctime), dir = bit.band(mode, 0xF000) == 0x4000 }
  end
 
  if ffi.os == "OSX" then
    local suffix = ffi.arch == "x64" and "$INODE64" or ""
    ffi.cdef("typedef struct { long sec, nsec; } fsutil_ts;" ..
      "typedef struct { int32_t dev; uint16_t mode, nlink; uint64_t ino; uint32_t uid, gid; int32_t rdev;" ..
      " fsutil_ts atime, mtime, ctime, btime; int64_t size, blocks; int32_t blksize; uint32_t flags, gen;" ..
      " int32_t lspare; int64_t qspare[2]; } fsutil_stat_t;" ..
      "int fsutil_stat(const char *p, fsutil_stat_t *s) __asm__(\"stat" .. suffix .. "\");" ..
      "int fsutil_lstat(const char *p, fsutil_stat_t *s) __asm__(\"lstat" .. suffix .. "\");")
    local st = ffi.new("fsutil_stat_t")
    function stat(path)
      if C.fsutil_stat(path, st) ~= 0 and C.fsutil_lstat(path, st) ~= 0 then return nil, last_error() end
      return info(st.size, st.mtime.sec, st.atime.sec, st.ctime.sec, st.mode)
    end
  else
    ffi.cdef[[
      typedef struct { int64_t sec; uint32_t nsec; int32_t pad; } fsutil_tm;
      typedef struct {
        uint32_t mask, blksize;
        uint64_t attributes;
        uint32_t nlink, uid, gid;
        uint16_t mode, spare0;
        uint64_t ino, size, blocks, attributes_mask;
        fsutil_tm atime, btime, ctime, mtime;
        uint32_t rdev_major, rdev_minor, dev_major, dev_minor;
        uint64_t spare2[14];
      } fsutil_statx;
      long syscall(long number, ...);
    ]]
    local NR = ({ x64 = 332, x86 = 383, arm = 397, arm64 = 291, arm64be = 291, ppc = 383,
                  mips = 4366, mipsel = 4366, mips64 = 5326, mips64el = 5326 })[ffi.arch]
    local st = ffi.new("fsutil_statx")
    local function call(path, flags)
      return C.syscall(NR, ffi.cast("intptr_t", -100), ffi.cast("const char *", path),
        ffi.cast("intptr_t", flags), ffi.cast("intptr_t", 0x7ff), st)
    end
    function stat(path)
      if not NR then return nil, "Unsupport target" end
      if call(path, 0) ~= 0 and call(path, 0x100) ~= 0 then return nil, last_error() end
      return info(st.size, st.mtime.sec, st.atime.sec, st.ctime.sec, st.mode)
    end
  end
end

---@class ljbs_fs
local M = {}

---@type fun(path: string): string
function M.normalize(path)
  if is_win then path = path:gsub("\\", "/") end
  path = path:gsub("(.)//+", "%1/"):gsub("(.)/$", "%1")
  return path
end

M.stat = stat

---Get file size (bytes) and modification time (Unix seconds).
---Returns nil and an error message on failure.
---@param path string
---@return integer? size
---@return integer|string mtime_or_err
function M.size_mtime(path)
  local info, err = stat(path)
  if not info then return nil, err end
  return info.size, info.mtime
end

---@type fun(dir: string): string[]
function M.listfiles(dir)
  local out = {}
  if dir == nil or dir == "" then dir = "." end
  scan(M.normalize(dir), out)
  return out
end

---@type fun(path: string): boolean, string?
function M.mkdir(path)
  if path == "" then return false, "empty path" end
  path = M.normalize(path)
  if is_dir(path) then return true end
  for pos in path:gmatch("()/") do
    local parent = path:sub(1, pos - 1)
    if parent ~= "" and not is_dir(parent) then make(parent) end
  end
  make(path)
  local err = last_error()
  if is_dir(path) then return true end
  return false, err
end

return M