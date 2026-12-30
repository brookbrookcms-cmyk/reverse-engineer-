-- Luau math.noise (Perlin), float32-accurate. Verified against the script's own test vectors.
local pack, unpack = string.pack, string.unpack
local function f(x) return (unpack("<f", pack("<f", x))) end

local PH = {151,160,137,91,90,15,131,13,201,95,96,53,194,233,7,225,140,36,103,30,69,142,8,99,
37,240,21,10,23,190,6,148,247,120,234,75,0,26,197,62,94,252,219,203,117,35,11,32,57,177,33,
88,237,149,56,87,174,20,125,136,171,168,68,175,74,165,71,134,139,48,27,166,77,146,158,231,
83,111,229,122,60,211,133,230,220,105,92,41,55,46,245,40,244,102,143,54,65,25,63,161,1,216,
80,73,209,76,132,187,208,89,18,169,200,196,135,130,116,188,159,86,164,100,109,198,173,186,
3,64,52,217,226,250,124,123,5,202,38,147,118,126,255,82,85,212,207,206,59,227,47,16,58,17,
182,189,28,42,223,183,170,213,119,248,152,2,44,154,163,70,221,153,101,155,167,43,172,9,129,
22,39,253,19,98,108,110,79,113,224,232,178,185,112,104,218,246,97,228,251,34,242,193,238,
210,144,12,191,179,162,241,81,51,145,235,249,14,239,107,49,192,214,31,181,199,106,157,184,
84,204,176,115,121,50,45,127,4,150,254,138,236,205,93,222,114,67,29,24,72,243,141,128,195,
78,66,215,61,156,180}
local function p(i) return PH[(i & 255) + 1] end

local GRAD = {{1,1,0},{-1,1,0},{1,-1,0},{-1,-1,0},{1,0,1},{-1,0,1},{1,0,-1},{-1,0,-1},
              {0,1,1},{0,-1,1},{0,1,-1},{0,-1,-1},{1,1,0},{0,-1,1},{-1,1,0},{0,-1,-1}}

local function fade(t)
  local t3 = f(f(t * t) * t)
  local inner = f(f(f(f(t * 6) - 15) * t) + 10)
  return f(t3 * inner)
end
local function lerp(t, a, b) return f(a + f(t * f(b - a))) end
local function grad(h, x, y, z)
  local g = GRAD[(h & 15) + 1]
  return f(f(f(g[1] * x) + f(g[2] * y)) + f(g[3] * z))
end

local function noise(x, y, z)
  x, y, z = f(x or 0), f(y or 0), f(z or 0)
  local xflr, yflr, zflr = f(math.floor(x)), f(math.floor(y)), f(math.floor(z))
  local xi, yi, zi = math.floor(xflr) & 255, math.floor(yflr) & 255, math.floor(zflr) & 255
  local xf, yf, zf = f(x - xflr), f(y - yflr), f(z - zflr)
  local u, v, w = fade(xf), fade(yf), fade(zf)
  local a  = p(xi) + yi
  local aa, ab = p(a) + zi, p(a + 1) + zi
  local b  = p(xi + 1) + yi
  local ba, bb = p(b) + zi, p(b + 1) + zi
  local xf1, yf1, zf1 = f(xf - 1), f(yf - 1), f(zf - 1)
  local la  = lerp(u, grad(p(aa),     xf, yf,  zf),  grad(p(ba),     xf1, yf,  zf))
  local lb  = lerp(u, grad(p(ab),     xf, yf1, zf),  grad(p(bb),     xf1, yf1, zf))
  local la1 = lerp(u, grad(p(aa + 1), xf, yf,  zf1), grad(p(ba + 1), xf1, yf,  zf1))
  local lb1 = lerp(u, grad(p(ab + 1), xf, yf1, zf1), grad(p(bb + 1), xf1, yf1, zf1))
  return lerp(w, lerp(v, la, lb), lerp(v, la1, lb1))
end
return { noise = noise, f32 = f }
