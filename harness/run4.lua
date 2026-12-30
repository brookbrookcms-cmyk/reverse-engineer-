local HARNESS = "/tmp/claude-0/s/896158952086/scratchpad/harness/"
package.path = HARNESS .. "?.lua;" .. package.path

local bit32  = require("bit32_54")
local buffer = require("luaubuffer")
local lvector = require("luauvector")
local rbx = require("roblox")

local LOGPATH = os.getenv("X8_LOG") or "/tmp/x8_trace.log"
local DUMPDIR = os.getenv("X8_DUMPDIR") or "/tmp/x8dump"
os.execute("mkdir -p " .. DUMPDIR)

----------------------------------------------------------------------
-- logging: dedupe + cap ------------------------------------------------
----------------------------------------------------------------------
local logfile = assert(io.open(LOGPATH, "w"))
local seen, nlines = {}, 0
local MAXLINES = tonumber(os.getenv("X8_MAXLINES") or "20000")
local function log(s)
  if nlines >= MAXLINES then return end
  nlines = nlines + 1
  logfile:write(s, "\n"); logfile:flush()
end
local function logonce(key, s)
  if seen[key] then
    seen[key] = seen[key] + 1
    return
  end
  seen[key] = 1
  log(s or key)
end

----------------------------------------------------------------------
-- traced proxy ---------------------------------------------------------
----------------------------------------------------------------------
local function mkproxy(path)
  local store = {}
  return setmetatable({}, {
    __index = function(_, k)
      if store[k] ~= nil then return store[k] end
      local full = path .. "." .. tostring(k)
      local _, depth = full:gsub("%.", "")
      if depth <= 5 then logonce("I:" .. full, "INDEX  " .. full) end
      local c = mkproxy(full); store[k] = c; return c
    end,
    __newindex = function(_, k, v)
      logonce("S:" .. path .. "." .. tostring(k), "SET    " .. path .. "." .. tostring(k))
      store[k] = v
    end,
    __call = function(_, ...)
      local a = {}
      for i = 1, select('#', ...) do a[#a+1] = tostring((select(i, ...))) end
      logonce("C:" .. path, "CALL   " .. path .. "(" .. table.concat(a, ", ") .. ")")
      return mkproxy(path .. "()")
    end,
    __tostring = function() return "<" .. path .. ">" end,
    __len = function() return 0 end,
    __concat = function(a, b) return tostring(a) .. tostring(b) end,
  })
end

----------------------------------------------------------------------
-- sandbox --------------------------------------------------------------
----------------------------------------------------------------------
local G = {}
G.string, G.table, G.math, G.utf8, G.coroutine = string, table, math, utf8, coroutine
G.os = { time = os.time, clock = os.clock, date = os.date, difftime = os.difftime }
G.pcall, G.xpcall, G.select, G.type, G.tostring = pcall, xpcall, select, type, tostring
G.setmetatable, G.getmetatable = setmetatable, getmetatable
G.rawget, G.rawequal, G.rawlen = rawget, rawequal, rawlen
G.error, G.assert, G.pairs, G.ipairs, G.next = error, assert, pairs, ipairs, next
G.unpack, G.table.unpack = table.unpack, table.unpack
G.bit32, G.buffer = bit32, buffer
G._VERSION = "Luau"

-- Luau stdlib extensions -------------------------------------------------
local ltable = {}
for k, v in pairs(table) do ltable[k] = v end
function ltable.create(n, v)
  local t = {}
  if v ~= nil then for i = 1, n do t[i] = v end end
  return t
end
function ltable.clear(t) for k in pairs(t) do t[k] = nil end end
function ltable.find(t, val, init)
  for i = (init or 1), #t do if t[i] == val then return i end end
  return nil
end
function ltable.clone(t)
  local n = {}
  for k, v in pairs(t) do n[k] = v end
  return setmetatable(n, getmetatable(t))
end
local frozen = setmetatable({}, { __mode = "k" })
function ltable.freeze(t) frozen[t] = true; return t end
function ltable.isfrozen(t) return frozen[t] == true end
G.rawset = function(t, k, v)
  if frozen[t] then error("attempt to modify a readonly table", 2) end
  return rawset(t, k, v)
end
local realinsert, realremove, realsort = table.insert, table.remove, table.sort
ltable.insert = function(t, ...)
  if frozen[t] then error("attempt to modify a readonly table", 2) end
  return realinsert(t, ...)
end
ltable.remove = function(t, ...)
  if frozen[t] then error("attempt to modify a readonly table", 2) end
  return realremove(t, ...)
end
ltable.sort = function(t, ...)
  if frozen[t] then error("attempt to modify a readonly table", 2) end
  return realsort(t, ...)
end
local realclear = ltable.clear
ltable.clear = function(t)
  if frozen[t] then error("attempt to modify a readonly table", 2) end
  return realclear(t)
end
ltable.getn = function(t) return #t end
ltable.foreach = function(t, f) for k, v in pairs(t) do f(k, v) end end
ltable.foreachi = function(t, f) for i, v in ipairs(t) do f(i, v) end end
G.table = ltable

local lstring = {}
for k, v in pairs(string) do lstring[k] = v end
function lstring.split(s, sep)
  sep = sep or ","
  local out = {}
  if sep == "" then
    for i = 1, #s do out[i] = s:sub(i, i) end
    return out
  end
  local pos = 1
  while true do
    local a, b = s:find(sep, pos, true)
    if not a then out[#out+1] = s:sub(pos); break end
    out[#out+1] = s:sub(pos, a - 1)
    pos = b + 1
  end
  return out
end

-- Luau string.format supports the %* directive (tostring any value)
local realformat = string.format
function lstring.format(fmt, ...)
  if type(fmt) == "string" and fmt:find("%%%*") then
    local args = table.pack(...)
    local ai, out, i, n = 0, {}, 1, #fmt
    while i <= n do
      local c = fmt:sub(i, i)
      if c == "%" then
        local nx = fmt:sub(i + 1, i + 1)
        if nx == "%" then out[#out+1] = "%%"; i = i + 2
        elseif nx == "*" then
          ai = ai + 1
          out[#out+1] = (tostring(args[ai]):gsub("%%", "%%%%"))
          i = i + 2
        else
          local spec = fmt:match("^%%[-+ #0]*%d*%.?%d*[diouxXeEfgGqscaA]", i)
          if spec then
            ai = ai + 1
            out[#out+1] = (realformat(spec, args[ai]):gsub("%%", "%%%%"))
            i = i + #spec
          else out[#out+1] = "%%"; i = i + 1 end
        end
      else
        out[#out+1] = (c == "%") and "%%" or c:gsub("%%", "%%%%")
        i = i + 1
      end
    end
    return (table.concat(out):gsub("%%%%", "%%"))
  end
  return realformat(fmt, ...)
end
lvector.lerp = function(a, b, t)
  return lvector.create(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, a.z + (b.z - a.z) * t)
end

G.string = lstring

local lmath = {}
for k, v in pairs(math) do lmath[k] = v end
function lmath.clamp(x, lo, hi) if x < lo then return lo elseif x > hi then return hi end return x end
function lmath.round(x) return x >= 0 and math.floor(x + 0.5) or math.ceil(x - 0.5) end
function lmath.sign(x) return x > 0 and 1 or (x < 0 and -1 or 0) end
function lmath.pow(a, b) return a ^ b end
function lmath.ldexp(m, e) return m * 2.0 ^ e end
function lmath.lerp(a, b, t) return a + (b - a) * t end
lmath.huge = math.huge

-- fill in Luau members the script probes for
lmath.atan2 = function(y, x) return math.atan(y, x) end
lmath.log10 = function(x) return math.log(x, 10) end
lmath.cosh  = function(x) return (math.exp(x) + math.exp(-x)) / 2 end
lmath.sinh  = function(x) return (math.exp(x) - math.exp(-x)) / 2 end
lmath.tanh  = function(x) local a, b = math.exp(x), math.exp(-x) return (a - b) / (a + b) end
lmath.frexp = function(x)
  if x == 0 then return 0, 0 end
  local e = math.floor(math.log(math.abs(x), 2)) + 1
  local m = x / 2.0 ^ e
  return m, e
end
lmath.noise = require("luauperlin").noise
lmath.map   = function(x, a, b, c, d) return c + (x - a) * (d - c) / (b - a) end
ltable.maxn = function(t)
  local m = 0
  for k in pairs(t) do if type(k) == "number" and k > m then m = k end end
  return m
end

G.math = lmath

G.gcinfo = function() return 1024 end
G.newproxy = function(withmt)
  if withmt then return setmetatable({}, {}) end
  return setmetatable({}, {})
end
G.setfenv = function(f) return f end
G.getfenv = function() return G end
G.tonumber = function(v, base)
  if base ~= nil and type(v) ~= "string" then
    logonce("tonum-bad", "TONUMBER-BAD type=" .. type(v))
    return nil
  end
  return tonumber(v, base)
end
G.typeof = function(v)
  local rt = rbx.RBXTYPE[v]
  if rt then return rt end
  local mt = getmetatable(v)
  if mt == buffer.__bufmt then return "buffer" end
  if mt == lvector.__vecmt then return "vector" end
  return type(v)
end
G.vector = lvector
G.debug = { traceback = function() return "" end,
            info = function() return nil end,
            getinfo = function() return {} end,
            profilebegin = function() end, profileend = function() end,
            setmemorycategory = function() end, resetmemorycategory = function() end }

-- http -----------------------------------------------------------------
local fetch_n = 0
local function http_get(_, url)
  if type(_) == "string" and url == nil then url = _ end
  fetch_n = fetch_n + 1
  log("HTTPGET " .. tostring(url))
  local out = DUMPDIR .. "/fetch_" .. fetch_n .. ".txt"
  os.execute(string.format("curl -sS -o %q %q", out, tostring(url)))
  local f = io.open(out, "rb")
  if not f then return "" end
  local body = f:read("*a"); f:close()
  log("HTTPGET -> " .. #body .. " bytes -> " .. out)
  return body
end

local load_n = 0
local function hooked_loadstring(src, chunkname)
  load_n = load_n + 1
  local path = DUMPDIR .. "/stage_" .. load_n .. ".lua"
  local f = io.open(path, "wb"); f:write(tostring(src)); f:close()
  log("LOADSTRING #" .. load_n .. " " .. #tostring(src) .. " bytes -> " .. path)
  local fn, err = load(src, chunkname or ("=stage" .. load_n), "t", G)
  if not fn then log("  compile error: " .. tostring(err)); return nil, err end
  return fn
end
G.loadstring, G.load = hooked_loadstring, hooked_loadstring

-- scheduler --------------------------------------------------------------
local deferred = {}
G.wait = function(n) return n or 0 end
G.tick = os.clock
G.time = os.time
G.spawn = function(f) deferred[#deferred+1] = f end
G.delay = function(_, f) deferred[#deferred+1] = f end
G.task = { wait = function(n) return n or 0 end,
           spawn = function(f) deferred[#deferred+1] = f; return f end,
           defer = function(f) deferred[#deferred+1] = f; return f end,
           delay = function(_, f) deferred[#deferred+1] = f; return f end,
           cancel = function() end }

-- datatypes ---------------------------------------------------------------
local function mkdt(name, extra)
  local t = extra or {}
  t.new = t.new or function() return mkproxy(name .. ".new()") end
  return setmetatable(t, { __index = function(_, k) return mkproxy(name .. "." .. tostring(k)) end })
end
G.Vector3 = rbx.Vector3
G.Vector2 = rbx.Vector2
G.CFrame = rbx.CFrame
G.Color3 = rbx.Color3
G.UDim2, G.UDim = rbx.UDim2, rbx.UDim
G.NumberSequence, G.ColorSequence = mkdt("NumberSequence"), mkdt("ColorSequence")
G.NumberRange, G.Rect, G.Ray, G.Region3 = mkdt("NumberRange"), mkdt("Rect"), mkdt("Ray"), mkdt("Region3")
G.TweenInfo, G.BrickColor, G.Font = mkdt("TweenInfo"), mkdt("BrickColor"), mkdt("Font")
G.NumberSequenceKeypoint = mkdt("NumberSequenceKeypoint")
G.ColorSequenceKeypoint  = mkdt("ColorSequenceKeypoint")
G.PhysicalProperties = mkdt("PhysicalProperties")
G.Faces, G.Axes = mkdt("Faces"), mkdt("Axes")
G.OverlapParams, G.RaycastParams = mkdt("OverlapParams"), mkdt("RaycastParams")
G.FontFace, G.PathWaypoint = mkdt("FontFace"), mkdt("PathWaypoint")
G.DateTime = mkdt("DateTime")
G.Random = { new = function()
  local st = 0
  return { NextNumber = function(_, a, b) return a and (a + b) / 2 or 0.5 end,
           NextInteger = function(_, a, b) return math.floor(((a or 0) + (b or 1)) / 2) end,
           Shuffle = function() end }
end }
G.Instance = { new = function(cls, parent)
  log("Instance.new(" .. tostring(cls) .. ")")
  local i = rbx.instance(tostring(cls), tostring(cls), parent, "new:" .. tostring(cls))
  return i
end }
G.Enum = rbx.Enum

-- game -------------------------------------------------------------------
rbx.setlog(log)
rbx.httpget = function(_, url) return http_get(url) end
local gameinst = rbx.instance("DataModel", "game", nil, "game")
G.game, G.Game = gameinst, gameinst
local wsinst = gameinst:GetService("Workspace")
G.workspace, G.Workspace = wsinst, wsinst
G.script = rbx.instance("LocalScript", "script", nil, "script")
G.shared, G.plugin = {}, nil
G.require = function(m) logonce("req:" .. tostring(m), "require(" .. tostring(m) .. ")")
  return mkproxy("required") end
G.print = function(...) local a = {}
  for i = 1, select('#', ...) do a[#a+1] = tostring((select(i, ...))) end
  log("PRINT  " .. table.concat(a, "\t")) end
G.warn = function(...) local a = {}
  for i = 1, select('#', ...) do a[#a+1] = tostring((select(i, ...))) end
  log("WARN   " .. table.concat(a, "\t")) end

-- exploit API ---------------------------------------------------------------
G.getgenv, G.getrenv = function() return G end, function() return G end
G.identifyexecutor = function() return "Synapse X", "3.0" end
G.getexecutorname = function() return "Synapse X" end
G.request = function(t)
  local url = type(t) == "table" and tostring(t.Url or t.url) or tostring(t)
  local method = type(t) == "table" and tostring(t.Method or "GET") or "GET"
  local body = type(t) == "table" and t.Body or nil
  log("REQUEST " .. method .. " " .. url)
  if type(t) == "table" and type(t.Headers) == "table" then
    for k, v in pairs(t.Headers) do log("  HDR  " .. tostring(k) .. ": " .. tostring(v)) end
  end
  if body then log("  BODY " .. tostring(body)) end
  return { StatusCode = 200, Body = "{}", Success = true, Headers = {} }
end
G.http_request, G.http = G.request, { request = G.request }
G.syn = { request = G.request, protect_gui = function() end }
G.setclipboard = function(s) log("SETCLIPBOARD " .. tostring(s)) end
G.writefile = function(p, c) log("WRITEFILE " .. tostring(p) .. " " .. #tostring(c) .. "b") end
G.appendfile = function(p) log("APPENDFILE " .. tostring(p)) end
G.readfile = function(p)
  log("READFILE " .. tostring(p))
  if tostring(p):find("session") then
    return [[{"sessionToken":"FAKE_SESSION_TOKEN_000","token":"FAKE_SESSION_TOKEN_000","isAuthed":true,"authed":true,"license":{"method":"discord","hours":336,"expiresAt":9999999999},"discordUserId":"111111111111111111","robloxUserId":1234567,"robloxUsername":"Player","displayName":"Player","level":99,"firstSeenAt":1700000000,"expiresAt":9999999999}]]
  end
  error("not found", 0)
end
G.isfile, G.isfolder = function(p) logonce("isfile:"..tostring(p), "ISFILE " .. tostring(p)); return tostring(p):find("session") ~= nil end,
                       function() return false end
G.makefolder = function(p) log("MAKEFOLDER " .. tostring(p)) end
G.listfiles, G.delfile = function() return {} end, function(p) log("DELFILE " .. tostring(p)) end
G.getcustomasset = function(p) return "rbxasset://" .. tostring(p) end
G.hookfunction = function(a) return a end
G.hookmetamethod = function(_, _, c) return c end
G.newcclosure, G.checkcaller = function(f) return f end, function() return true end
G.getrawmetatable = function() return {} end
G.setreadonly, G.isreadonly = function() end, function() return false end
G.getnamecallmethod, G.setnamecallmethod = function() return "" end, function() end
G.getconnections = function() return {} end
G.firetouchinterest, G.fireproximityprompt, G.fireclickdetector =
  function() end, function() end, function() end
G.queue_on_teleport = function(s) log("QUEUE_ON_TELEPORT " .. #tostring(s) .. "b") end
G.getcallingscript = function() return G.script end
local huiinst = rbx.instance("Folder", "gethui", nil, "gethui")
G.gethui = function() return huiinst end
G.cloneref = function(o) return o end
G.getreg, G.getgc, G.getloadedmodules = function() return {} end, function() return {} end, function() return {} end
G.crypt = { generatebytes = function(n) return string.rep("A", n or 16) end,
            generatekey = function() return "AAAAAAAAAAAAAAAA" end,
            hash = function(s) return ("0"):rep(64) end,
            encrypt = function(s) return s end, decrypt = function(s) return s end,
            base64encode = function(s) return s end, base64decode = function(s) return s end,
            base64 = { encode = function(s) return s end, decode = function(s) return s end } }
G.base64 = { encode = function(s) return s end, decode = function(s) return s end }
G.base64encode, G.base64decode = function(s) return s end, function(s) return s end
G._X8LOG = function(id, a, b)
  log(("X8LOG %-4s a=%-20s b=%s"):format(tostring(id), tostring(a), tostring(b)))
end
G._G = G


-- log unknown library members ------------------------------------------

buffer.readbits = function(b, bitoff, count)
  local v = 0
  for i = 0, count - 1 do
    local bo = bitoff + i
    local byte = b.d[bo >> 3] or 0
    v = v | (((byte >> (bo & 7)) & 1) << i)
  end
  return v
end
buffer.writebits = function(b, bitoff, count, value)
  for i = 0, count - 1 do
    local bo = bitoff + i
    local idx = bo >> 3
    local bit = (value >> i) & 1
    local byte = b.d[idx] or 0
    if bit == 1 then byte = byte | (1 << (bo & 7)) else byte = byte & ~(1 << (bo & 7)) end
    b.d[idx] = byte & 0xFF
  end
end

bit32.byteswap = function(x)
  x = math.floor(x) & 0xFFFFFFFF
  return ((x & 0xFF) << 24) | ((x & 0xFF00) << 8) | ((x >> 8) & 0xFF00) | ((x >> 24) & 0xFF)
end
local function watchlib(name, t)
  return setmetatable({}, {
    __index = function(_, k)
      local v = rawget(t, k)
      if v ~= nil then return v end
      logonce("LIB:" .. name .. "." .. tostring(k), "LIBMISS " .. name .. "." .. tostring(k))
      return function(...) return 0 end
    end,
    __newindex = function(_, k, v) rawset(t, k, v) end,
    __pairs = function() return pairs(t) end,
  })
end

for _, n in ipairs({"string","table","math","bit32","buffer","os","coroutine","debug","utf8","vector"}) do
  local real = G[n]
  if type(real) == "table" then G[n] = watchlib(n, real) end
end


-- string harvester -------------------------------------------------------
local harvest, harvest_n = {}, 0
local HARVEST_MIN = 4
local function keep(s)
  if type(s) ~= "string" then return s end
  local n = #s
  if n < HARVEST_MIN or n > 4096 then return s end
  if not harvest[s] then harvest[s] = true; harvest_n = harvest_n + 1 end
  return s
end
G.__harvest_dump = function()
  local f = io.open(DUMPDIR .. "/strings.txt", "w")
  local arr = {}
  for k in pairs(harvest) do arr[#arr+1] = k end
  table.sort(arr)
  for _, v in ipairs(arr) do f:write(v, "\n") end
  f:close()
  log("HARVEST " .. #arr .. " distinct strings -> " .. DUMPDIR .. "/strings.txt")
end
do
  local rc, rs, rr, rg = lstring.char, lstring.sub, lstring.rep, lstring.gsub
  lstring.char = function(...) return keep(rc(...)) end
  lstring.sub  = function(...) return keep(rs(...)) end
  lstring.rep  = function(...) return keep(rr(...)) end
  local rconcat = ltable.concat
  ltable.concat = function(...) return keep(rconcat(...)) end
  local rreadstring = buffer.readstring
  buffer.readstring = function(...) return keep(rreadstring(...)) end
  local rformat = lstring.format
  lstring.format = function(...) return keep(rformat(...)) end
end

setmetatable(G, {
  __index = function(t, k)
    local ks = tostring(k)
    logonce("G:" .. ks, "GLOBAL? " .. ks)
    return nil
  end,
  __newindex = function(t, k, v)
    logonce("GS:" .. tostring(k), "GLOBALSET " .. tostring(k))
    rawset(t, k, v)
  end,
})

----------------------------------------------------------------------
-- replicate larptown.lua's stub: set the deeplink before booting the loader
rawset(G, "__X8_DEEPLINK", os.getenv("X8_DEEPLINK") or "fightinatown")
rawset(G, "__X8_DEEPLINK_VARIANT", nil)
local TARGET = assert(os.getenv("X8_TARGET"))
local f = assert(io.open(TARGET, "rb")); local src = f:read("*a"); f:close()
log("=== target " .. TARGET .. " (" .. #src .. " bytes) ===")
local chunk, err = load(src, "=target", "t", G)
if not chunk then log("COMPILE ERROR: " .. tostring(err)); logfile:close(); return end
local t0 = os.clock()
local ok, res = pcall(chunk)
log(("=== returned ok=%s res=%s  (%.1fs) ==="):format(tostring(ok), tostring(res), os.clock() - t0))
for i = 1, #deferred do
  local ok2, e2 = pcall(deferred[i])
  log("deferred#" .. i .. " ok=" .. tostring(ok2) .. " err=" .. tostring(e2))
end
-- inspect the control tables the core published
local function dumptable(name, t, depth)
  if type(t) ~= "table" then log("DUMP " .. name .. " = " .. type(t) .. " " .. tostring(t)); return end
  local keys = {}
  for k, v in pairs(t) do keys[#keys+1] = tostring(k) .. "(" .. type(v) .. ")" end
  table.sort(keys)
  log("DUMP " .. name .. " {" .. table.concat(keys, ", ") .. "}")
end
log("=== control tables ===")
-- DRIVE openScript with real-debug upvalue introspection + auth flip
local RD = debug  -- the REAL Lua 5.4 debug library (sandbox G.debug is a stub)
local upf = assert(io.open(DUMPDIR .. "/upvals.txt", "w"))
local function ulog(s) upf:write(s, "\n"); upf:flush() end

-- collect every unique upvalue cell reachable from a set of closures, up to `maxdepth`
local function introspect(fn, label, maxdepth, seenfns, seencells)
  if type(fn) ~= "function" then return end
  if seenfns[fn] then return end
  seenfns[fn] = true
  local i = 1
  while true do
    local name, val = RD.getupvalue(fn, i)
    if name == nil then break end
    local id = RD.upvalueid(fn, i)
    local tag = seencells[id]
    if not tag then
      tag = "cell" .. (seencells.__n + 1); seencells.__n = seencells.__n + 1
      seencells[id] = tag
    end
    local disp = tostring(val)
    if type(val) == "string" and #val > 120 then disp = val:sub(1,120) .. "..(" .. #val .. ")" end
    ulog(("%-28s uv[%d] %-18s %-8s %s = %s"):format(label, i, name, type(val), tag, disp))
    if type(val) == "function" and maxdepth > 0 then
      introspect(val, label .. ">" .. name, maxdepth - 1, seenfns, seencells)
    end
    i = i + 1
  end
end

-- set every boolean upvalue reachable from fn to `target`; also set string upvalues
-- whose current value looks empty-ish and whose name smells like a token, to tok.
local function force(fn, target, maxdepth, seenfns, touched)
  if type(fn) ~= "function" then return end
  if seenfns[fn] then return end
  seenfns[fn] = true
  local i = 1
  while true do
    local name, val = RD.getupvalue(fn, i)
    if name == nil then break end
    if type(val) == "boolean" and val ~= target then
      local lname = name:lower()
      if lname:find("auth") or lname:find("activ") or lname:find("valid")
         or lname:find("ready") or lname:find("ok") or lname:find("lic")
         or lname:find("prem") or lname == "a" or lname == "b" then
        RD.setupvalue(fn, i, target)
        touched[#touched+1] = name .. "(bool->" .. tostring(target) .. ")"
      end
    elseif type(val) == "function" and maxdepth > 0 then
      force(val, target, maxdepth - 1, seenfns, touched)
    end
    i = i + 1
  end
end

do
  local L = rawget(G, "__X8_LOADER")
  if type(L) == "table" then
    -- 1) introspect the auth-relevant closures
    local seencells = { __n = 0 }
    for _, nm in ipairs({ "getAuth","isAuthed","setAuth","getState","openScript","getCatalog" }) do
      introspect(L[nm], nm, 3, {}, seencells)
    end
    log("DRIVE introspected upvalues -> " .. DUMPDIR .. "/upvals.txt")

    -- Deep-serialize the loader's shared VM state table _9u and sandbox _ENV.
    local _, state = RD.getupvalue(L.isAuthed, 2)   -- uv[2] == _9u (shared)
    local sf = assert(io.open(DUMPDIR .. "/state.txt", "w"))
    local function esc(v)
      if type(v) == "string" then
        if #v > 400 then return string.format("%q", v:sub(1,400)) .. "..(#"..#v..")" end
        return string.format("%q", v)
      end
      return tostring(v)
    end
    local seen = {}
    local function dump(v, path, depth)
      if type(v) ~= "table" then sf:write(path .. " = " .. type(v) .. " " .. esc(v) .. "\n"); return end
      if seen[v] then sf:write(path .. " = <ref " .. seen[v] .. ">\n"); return end
      seen[v] = path
      local mt = RD.getmetatable and RD.getmetatable(v)
      sf:write(path .. " = {} " .. (mt and "(has mt)" or "") .. "\n")
      if depth <= 0 then sf:write(path .. "  <max depth>\n"); return end
      local keys = {}
      for k in pairs(v) do keys[#keys+1] = k end
      table.sort(keys, function(a,b) return tostring(a) < tostring(b) end)
      for _, k in ipairs(keys) do
        dump(v[k], path .. "." .. tostring(k), depth - 1)
      end
    end
    local okd, errd = pcall(function() dump(state, "_9u", 6) end)
    sf:write("-- dump ok=" .. tostring(okd) .. " err=" .. tostring(errd) .. "\n")
    sf:close()
    log("DRIVE dumped _9u state -> " .. DUMPDIR .. "/state.txt")

    local okb, pre = pcall(L.isAuthed); log("DRIVE isAuthed(pre) ok=" .. tostring(okb) .. " val=" .. tostring(pre))

    -- 2) brute-flip boolean auth upvalues across all loader closures
    local touched = {}
    for _, nm in ipairs({ "isAuthed","getAuth","setAuth","openScript","getState","applyStatus" }) do
      force(L[nm], true, 3, {}, touched)
    end
    log("DRIVE forced upvalues: " .. table.concat(touched, ", "))

    local oka, post = pcall(L.isAuthed); log("DRIVE isAuthed(post) ok=" .. tostring(oka) .. " val=" .. tostring(post))

    -- 3) now attempt openScript; http_get logs any URL it builds
    local attempts = {
      function() return L.openScript("fightinatown") end,
      function() return L.openScript("fightinatown", "main") end,
      function() return L.openScript({ id = "fightinatown", variant = "main" }) end,
    }
    for i, f in ipairs(attempts) do
      log("DRIVE openScript attempt#" .. i)
      local ok2, err2 = pcall(f)
      log("DRIVE openScript#" .. i .. " ok=" .. tostring(ok2) .. " err=" .. tostring(err2))
    end
  else
    log("DRIVE no __X8_LOADER table")
  end
  upf:close()
end
dumptable("__X8_LOADER", rawget(G, "__X8_LOADER"))
dumptable("__X8_LOADER_HOOKS", rawget(G, "__X8_LOADER_HOOKS"))
G.__harvest_dump()
log("--- repeated-event counts (top) ---")
local arr = {}
for k, v in pairs(seen) do if v > 1 then arr[#arr+1] = { k, v } end end
table.sort(arr, function(a, b) return a[2] > b[2] end)
for i = 1, math.min(#arr, 40) do log(("%8d  %s"):format(arr[i][2], arr[i][1])) end
logfile:close()
