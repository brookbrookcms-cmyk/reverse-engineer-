-- Luau `buffer` library emulated on Lua 5.4 (byte-indexed table, little-endian)
local M = {}
local BUF = {}            -- marker metatable
BUF.__index = BUF
BUF.__name  = "buffer"
M.__bufmt = BUF

local function chk(b, off, n)
  if getmetatable(b) ~= BUF then error("invalid buffer", 3) end
  off = math.floor(off)
  if off < 0 or off + n > b.size then
    error(("buffer access out of bounds (off=%d n=%d size=%d)"):format(off, n, b.size), 3)
  end
  return off
end

function M.create(size)
  size = math.floor(size)
  local b = setmetatable({ size = size, d = {} }, BUF)
  local d = b.d
  for i = 0, size - 1 do d[i] = 0 end
  return b
end

function M.fromstring(s)
  local b = setmetatable({ size = #s, d = {} }, BUF)
  local d = b.d
  for i = 1, #s do d[i-1] = s:byte(i) end
  return b
end

function M.tostring(b)
  local t, d = {}, b.d
  for i = 0, b.size - 1 do t[i+1] = string.char(d[i]) end
  return table.concat(t)
end

function M.len(b) return b.size end

-- unsigned reads
function M.readu8(b, off)  off = chk(b, off, 1); return b.d[off] end
function M.readu16(b, off) off = chk(b, off, 2); local d=b.d; return d[off] | (d[off+1] << 8) end
function M.readu32(b, off)
  off = chk(b, off, 4); local d = b.d
  return d[off] | (d[off+1] << 8) | (d[off+2] << 16) | (d[off+3] << 24)
end
-- signed reads
function M.readi8(b, off)  local v = M.readu8(b, off);  return v >= 0x80 and v - 0x100 or v end
function M.readi16(b, off) local v = M.readu16(b, off); return v >= 0x8000 and v - 0x10000 or v end
function M.readi32(b, off) local v = M.readu32(b, off); return v >= 0x80000000 and v - 0x100000000 or v end

-- writes
function M.writeu8(b, off, v)
  off = chk(b, off, 1); b.d[off] = math.floor(v) & 0xFF
end
function M.writeu16(b, off, v)
  off = chk(b, off, 2); v = math.floor(v) & 0xFFFF
  local d = b.d; d[off] = v & 0xFF; d[off+1] = (v >> 8) & 0xFF
end
function M.writeu32(b, off, v)
  off = chk(b, off, 4); v = math.floor(v) & 0xFFFFFFFF
  local d = b.d
  d[off] = v & 0xFF; d[off+1] = (v >> 8) & 0xFF
  d[off+2] = (v >> 16) & 0xFF; d[off+3] = (v >> 24) & 0xFF
end
M.writei8, M.writei16, M.writei32 = M.writeu8, M.writeu16, M.writeu32

-- floats via string.pack
function M.readf32(b, off)
  off = chk(b, off, 4); local d = b.d
  return (string.unpack("<f", string.char(d[off], d[off+1], d[off+2], d[off+3])))
end
function M.readf64(b, off)
  off = chk(b, off, 8); local d = b.d
  local t = {}
  for i = 0, 7 do t[i+1] = string.char(d[off+i]) end
  return (string.unpack("<d", table.concat(t)))
end
function M.writef32(b, off, v)
  off = chk(b, off, 4); local s = string.pack("<f", v); local d = b.d
  for i = 1, 4 do d[off+i-1] = s:byte(i) end
end
function M.writef64(b, off, v)
  off = chk(b, off, 8); local s = string.pack("<d", v); local d = b.d
  for i = 1, 8 do d[off+i-1] = s:byte(i) end
end

function M.readstring(b, off, count)
  off = chk(b, off, count); local d, t = b.d, {}
  for i = 0, count - 1 do t[i+1] = string.char(d[off+i]) end
  return table.concat(t)
end
function M.writestring(b, off, s, count)
  count = count or #s
  off = chk(b, off, count); local d = b.d
  for i = 1, count do d[off+i-1] = s:byte(i) or 0 end
end
function M.copy(dst, doff, src, soff, count)
  soff = soff or 0
  count = count or (src.size - soff)
  chk(dst, doff, count); chk(src, soff, count)
  local sd, dd = src.d, dst.d
  if dst == src and doff > soff then
    for i = count - 1, 0, -1 do dd[doff+i] = sd[soff+i] end
  else
    for i = 0, count - 1 do dd[doff+i] = sd[soff+i] end
  end
end
function M.fill(b, off, value, count)
  count = count or (b.size - off)
  off = chk(b, off, count); local d = b.d
  value = math.floor(value) & 0xFF
  for i = 0, count - 1 do d[off+i] = value end
end
return M
