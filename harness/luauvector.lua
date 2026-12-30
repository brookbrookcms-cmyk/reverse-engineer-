-- Luau `vector` library: 3-wide, float32 components (matches Roblox)
local M = {}
local VEC = {}
VEC.__name = "vector"
M.__vecmt = VEC

local pack, unpack = string.pack, string.unpack
local function f32(x) return (unpack("<f", pack("<f", x))) end
M.f32 = f32

local function new(x, y, z)
  return setmetatable({ x = f32(x or 0), y = f32(y or 0), z = f32(z or 0) }, VEC)
end
M.create = new

VEC.__tostring = function(v) return ("%g, %g, %g"):format(v.x, v.y, v.z) end
VEC.__add = function(a, b) return new(a.x + b.x, a.y + b.y, a.z + b.z) end
VEC.__sub = function(a, b) return new(a.x - b.x, a.y - b.y, a.z - b.z) end
VEC.__unm = function(a) return new(-a.x, -a.y, -a.z) end
VEC.__mul = function(a, b)
  if type(a) == "number" then return new(a * b.x, a * b.y, a * b.z) end
  if type(b) == "number" then return new(a.x * b, a.y * b, a.z * b) end
  return new(a.x * b.x, a.y * b.y, a.z * b.z)
end
VEC.__div = function(a, b)
  if type(b) == "number" then return new(a.x / b, a.y / b, a.z / b) end
  if type(a) == "number" then return new(a / b.x, a / b.y, a / b.z) end
  return new(a.x / b.x, a.y / b.y, a.z / b.z)
end
VEC.__eq = function(a, b) return a.x == b.x and a.y == b.y and a.z == b.z end

-- Roblox vectors accept both .x/.y/.z and .X/.Y/.Z, plus Magnitude/Unit
VEC.__index = function(v, k)
  if k == "X" then return rawget(v, "x") end
  if k == "Y" then return rawget(v, "y") end
  if k == "Z" then return rawget(v, "z") end
  if k == "Magnitude" then return M.magnitude(v) end
  if k == "Unit" then return M.normalize(v) end
  return rawget(VEC, k)
end

function M.dot(a, b) return f32(a.x * b.x) + f32(a.y * b.y) + f32(a.z * b.z) end
function M.cross(a, b)
  return new(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
end
function M.magnitude(v) return math.sqrt(M.dot(v, v)) end
function M.normalize(v)
  local m = M.magnitude(v)
  if m == 0 then return new(0, 0, 0) end
  return new(v.x / m, v.y / m, v.z / m)
end
function M.angle(a, b, axis)
  local ma, mb = M.magnitude(a), M.magnitude(b)
  if ma == 0 or mb == 0 then return 0 end
  local c = M.dot(a, b) / (ma * mb)
  if c > 1 then c = 1 elseif c < -1 then c = -1 end
  return math.acos(c)
end
function M.floor(v) return new(math.floor(v.x), math.floor(v.y), math.floor(v.z)) end
function M.ceil(v)  return new(math.ceil(v.x),  math.ceil(v.y),  math.ceil(v.z))  end
function M.abs(v)   return new(math.abs(v.x),   math.abs(v.y),   math.abs(v.z))   end
function M.sign(v)
  local function s(x) return x > 0 and 1 or (x < 0 and -1 or 0) end
  return new(s(v.x), s(v.y), s(v.z))
end
function M.clamp(v, lo, hi)
  local function c(x, a, b) if x < a then return a elseif x > b then return b end return x end
  return new(c(v.x, lo.x, hi.x), c(v.y, lo.y, hi.y), c(v.z, lo.z, hi.z))
end
function M.max(a, b) return new(math.max(a.x, b.x), math.max(a.y, b.y), math.max(a.z, b.z)) end
function M.min(a, b) return new(math.min(a.x, b.x), math.min(a.y, b.y), math.min(a.z, b.z)) end
M.zero = new(0, 0, 0)
M.one  = new(1, 1, 1)
return M
