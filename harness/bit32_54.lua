-- bit32 implemented with Lua 5.3+/5.4 native integer operators, unsigned 32-bit
local M = {}
local function u(x) return x & 0xFFFFFFFF end
local function tou(x)
  if math.type(x) == "float" then x = math.floor(x) end
  return x & 0xFFFFFFFF
end
function M.band(...)
  local r = 0xFFFFFFFF
  for i = 1, select('#', ...) do r = r & tou((select(i, ...))) end
  return u(r)
end
function M.bor(...)
  local r = 0
  for i = 1, select('#', ...) do r = r | tou((select(i, ...))) end
  return u(r)
end
function M.bxor(...)
  local r = 0
  for i = 1, select('#', ...) do r = r ~ tou((select(i, ...))) end
  return u(r)
end
function M.btest(...) return M.band(...) ~= 0 end
function M.bnot(x) return u(~tou(x)) end
function M.lshift(x, d)
  d = math.floor(d)
  if d <= -32 or d >= 32 then return 0 end
  if d < 0 then return u(tou(x) >> -d) end
  return u(tou(x) << d)
end
function M.rshift(x, d)
  d = math.floor(d)
  if d <= -32 or d >= 32 then return 0 end
  if d < 0 then return u(tou(x) << -d) end
  return u(tou(x) >> d)
end
function M.arshift(x, d)
  d = math.floor(d)
  x = tou(x)
  if d < 0 then return M.lshift(x, -d) end
  local neg = (x & 0x80000000) ~= 0
  if d >= 32 then return neg and 0xFFFFFFFF or 0 end
  local r = x >> d
  if neg then r = r | u(~((1 << (32 - d)) - 1)) end
  return u(r)
end
function M.lrotate(x, d)
  x = tou(x); d = math.floor(d) % 32
  return u((x << d) | (x >> (32 - d)))
end
function M.rrotate(x, d)
  x = tou(x); d = math.floor(d) % 32
  return u((x >> d) | (x << (32 - d)))
end
function M.extract(n, f, w)
  w = w or 1; f = math.floor(f); w = math.floor(w)
  assert(f >= 0 and w >= 1 and f + w <= 32, "bit32.extract out of range")
  return u((tou(n) >> f) & ((1 << w) - 1))
end
function M.replace(n, v, f, w)
  w = w or 1; f = math.floor(f); w = math.floor(w)
  assert(f >= 0 and w >= 1 and f + w <= 32, "bit32.replace out of range")
  local mask = u(((1 << w) - 1) << f)
  return u((tou(n) & ~mask) | ((tou(v) << f) & mask))
end
function M.countlz(x)
  x = tou(x)
  if x == 0 then return 32 end
  for i = 31, 0, -1 do if (x >> i) & 1 == 1 then return 31 - i end end
  return 32
end
function M.countrz(x)
  x = tou(x)
  if x == 0 then return 32 end
  for i = 0, 31 do if (x >> i) & 1 == 1 then return i end end
  return 32
end
return M
