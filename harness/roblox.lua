-- Minimal but semantically faithful Roblox datatype layer for typeof()-based checks.
local M = {}
local RBXTYPE = setmetatable({}, { __mode = "k" })   -- object -> typeof string
M.RBXTYPE = RBXTYPE
local logfn = function() end
function M.setlog(f) logfn = f end

local function tag(obj, t) RBXTYPE[obj] = t; return obj end
M.tag = tag

----------------------------------------------------------------------
-- Vector3 -------------------------------------------------------------
----------------------------------------------------------------------
local V3 = {}
local function v3(x, y, z)
  return tag(setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, V3), "Vector3")
end
M.v3 = v3
V3.__index = function(v, k)
  if k == "x" then return rawget(v, "X") end
  if k == "y" then return rawget(v, "Y") end
  if k == "z" then return rawget(v, "Z") end
  if k == "Magnitude" then
    return math.sqrt(v.X ^ 2 + v.Y ^ 2 + v.Z ^ 2)
  end
  if k == "Unit" then
    local m = v.Magnitude
    if m == 0 then return v3(0, 0, 0) end
    return v3(v.X / m, v.Y / m, v.Z / m)
  end
  local r = rawget(V3, k)
  if r ~= nil then return r end
  logfn("DTMISS Vector3." .. tostring(k))
  return function(self) return self end
end
V3.__add = function(a, b) return v3(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
V3.__sub = function(a, b) return v3(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
V3.__unm = function(a) return v3(-a.X, -a.Y, -a.Z) end
V3.__mul = function(a, b)
  if type(a) == "number" then return v3(a * b.X, a * b.Y, a * b.Z) end
  if type(b) == "number" then return v3(a.X * b, a.Y * b, a.Z * b) end
  return v3(a.X * b.X, a.Y * b.Y, a.Z * b.Z)
end
V3.__div = function(a, b)
  if type(b) == "number" then return v3(a.X / b, a.Y / b, a.Z / b) end
  return v3(a.X / b.X, a.Y / b.Y, a.Z / b.Z)
end
V3.__eq = function(a, b) return a.X == b.X and a.Y == b.Y and a.Z == b.Z end
V3.__tostring = function(v) return ("%g, %g, %g"):format(v.X, v.Y, v.Z) end
function V3:Dot(o) return self.X * o.X + self.Y * o.Y + self.Z * o.Z end
function V3:Cross(o)
  return v3(self.Y * o.Z - self.Z * o.Y, self.Z * o.X - self.X * o.Z, self.X * o.Y - self.Y * o.X)
end
function V3:Lerp(o, t) return self + (o - self) * t end
M.Vector3 = { new = function(x, y, z) return v3(x, y, z) end,
              zero = v3(0, 0, 0), one = v3(1, 1, 1),
              xAxis = v3(1, 0, 0), yAxis = v3(0, 1, 0), zAxis = v3(0, 0, 1),
              FromNormalId = function() return v3(0, 1, 0) end }

----------------------------------------------------------------------
-- CFrame: position + 3x3 rotation (row-major) ---------------------------
----------------------------------------------------------------------
local CF = {}
local function cf(p, r)
  return tag(setmetatable({ p = p or v3(0, 0, 0),
                            r = r or { 1, 0, 0, 0, 1, 0, 0, 0, 1 } }, CF), "CFrame")
end
M.cf = cf
CF.__index = function(c, k)
  if k == "Position" or k == "p" then return rawget(c, "p") end
  if k == "X" then return rawget(c, "p").X end
  if k == "Y" then return rawget(c, "p").Y end
  if k == "Z" then return rawget(c, "p").Z end
  local r = rawget(c, "r")
  if k == "LookVector"  then return v3(-r[3], -r[6], -r[9]) end
  if k == "RightVector" then return v3(r[1], r[4], r[7]) end
  if k == "UpVector"    then return v3(r[2], r[5], r[8]) end
  if k == "Rotation"    then return cf(v3(0, 0, 0), r) end
  local rv = rawget(CF, k)
  if rv ~= nil then return rv end
  logfn("DTMISS CFrame." .. tostring(k))
  return function(self) return self end
end
CF.__mul = function(a, b)
  local bt = RBXTYPE[b]
  local ar = rawget(a, "r")
  if bt == "Vector3" then
    -- position + R * v
    return v3(a.p.X + ar[1] * b.X + ar[2] * b.Y + ar[3] * b.Z,
              a.p.Y + ar[4] * b.X + ar[5] * b.Y + ar[6] * b.Z,
              a.p.Z + ar[7] * b.X + ar[8] * b.Y + ar[9] * b.Z)
  elseif bt == "CFrame" then
    local br = rawget(b, "r")
    local nr = {}
    for i = 0, 2 do
      for j = 0, 2 do
        local s = 0
        for k = 0, 2 do s = s + ar[i * 3 + k + 1] * br[k * 3 + j + 1] end
        nr[i * 3 + j + 1] = s
      end
    end
    local bp = rawget(b, "p")
    local np = v3(a.p.X + ar[1] * bp.X + ar[2] * bp.Y + ar[3] * bp.Z,
                  a.p.Y + ar[4] * bp.X + ar[5] * bp.Y + ar[6] * bp.Z,
                  a.p.Z + ar[7] * bp.X + ar[8] * bp.Y + ar[9] * bp.Z)
    return cf(np, nr)
  end
  error("bad CFrame multiply", 2)
end
CF.__add = function(a, b) return cf(a.p + b, rawget(a, "r")) end
CF.__sub = function(a, b) return cf(a.p - b, rawget(a, "r")) end
CF.__tostring = function(c) return tostring(c.p) end
function CF:Inverse() return cf(v3(-self.p.X, -self.p.Y, -self.p.Z), rawget(self, "r")) end
function CF:ToWorldSpace(o) return self * o end
function CF:ToObjectSpace(o) return o end
function CF:Lerp(o, t) return cf(self.p + (o.p - self.p) * t, rawget(self, "r")) end
function CF:GetComponents()
  local r = rawget(self, "r")
  return self.p.X, self.p.Y, self.p.Z, r[1], r[2], r[3], r[4], r[5], r[6], r[7], r[8], r[9]
end
M.CFrame = {
  new = function(...)
    local n = select('#', ...)
    if n == 0 then return cf() end
    if n == 1 then
      local a = ...
      if RBXTYPE[a] == "Vector3" then return cf(a) end
      return cf()
    end
    if n == 3 then
      local x, y, z = ...
      return cf(v3(x, y, z))
    end
    if n == 12 then
      local x, y, z, a, b, c, d, e, f, g, h, i = ...
      return cf(v3(x, y, z), { a, b, c, d, e, f, g, h, i })
    end
    if n == 2 then
      local a, b = ...        -- CFrame.new(pos, lookAt)
      return cf(a)
    end
    return cf()
  end,
  lookAt = function(p) return cf(p) end,
  Angles = function() return cf() end,
  fromEulerAnglesXYZ = function() return cf() end,
  fromAxisAngle = function() return cf() end,
  identity = cf(),
}

----------------------------------------------------------------------
-- Color3 ----------------------------------------------------------------
----------------------------------------------------------------------
local C3 = {}
local function c3(r, g, b) return tag(setmetatable({ R = r, G = g, B = b }, C3), "Color3") end
C3.__index = function(c, k)
  local v = rawget(C3, k)
  if v ~= nil then return v end
  logfn("DTMISS Color3." .. tostring(k))
  return function(self) return self end
end
C3.__tostring = function(c) return ("%g, %g, %g"):format(c.R, c.G, c.B) end
C3.__eq = function(a, b) return a.R == b.R and a.G == b.G and a.B == b.B end
function C3:ToHex() return "000000" end
function C3:Lerp(o, t)
  return c3(self.R + (o.R - self.R) * t, self.G + (o.G - self.G) * t, self.B + (o.B - self.B) * t)
end
function C3:ToHSV() return 0, 0, 0 end
M.Color3 = {
  new = function(r, g, b) return c3(r or 0, g or 0, b or 0) end,
  fromRGB = function(r, g, b) return c3((r or 0) / 255, (g or 0) / 255, (b or 0) / 255) end,
  fromHSV = function() return c3(0, 0, 0) end,
  fromHex = function() return c3(0, 0, 0) end,
}

----------------------------------------------------------------------
-- Enums -----------------------------------------------------------------
----------------------------------------------------------------------
local EnumItemMT = { __index = function(t, k) return rawget(t, k) end,
                     __tostring = function(t) return "Enum." .. t.EnumType .. "." .. t.Name end }
local function enumitem(etype, name, value)
  return tag(setmetatable({ Name = name, Value = value, EnumType = etype }, EnumItemMT), "EnumItem")
end
-- real Roblox values that the integrity check relies on
local KNOWN = { Material = { Plastic = 256, Wood = 512, Slate = 800, Concrete = 816, Neon = 288,
                             ForceField = 1584, Air = 1792, Water = 2048, Glass = 1568 },
                KeyCode   = { E = 101, Q = 113, F = 102, Space = 32 },
                UserInputType = { MouseButton1 = 0, Keyboard = 7, Touch = 8 },
                NormalId  = { Top = 1, Bottom = 4, Front = 5, Back = 2, Right = 0, Left = 3 },
                EasingStyle = { Linear = 0, Quad = 1, Sine = 3 },
                EasingDirection = { In = 0, Out = 1, InOut = 2 } }
local enumCache = {}
local EnumTypeMT = {
  __index = function(t, k)
    local etype = rawget(t, "__etype")
    local v = KNOWN[etype] and KNOWN[etype][k]
    if v == nil then
      logfn("ENUM  Enum." .. etype .. "." .. tostring(k))
      v = 0
    end
    local it = enumitem(etype, k, v)
    rawset(t, k, it)
    return it
  end,
  __tostring = function(t) return "Enum." .. rawget(t, "__etype") end,
}
local EnumsMT = {
  __index = function(t, k)
    local et = tag(setmetatable({ __etype = tostring(k) }, EnumTypeMT), "Enum")
    rawset(t, k, et)
    return et
  end,
  __tostring = function() return "Enums" end,
}
M.Enum = tag(setmetatable({}, EnumsMT), "Enums")

----------------------------------------------------------------------
-- Instances ---------------------------------------------------------------
----------------------------------------------------------------------
local InstMT = {}
local function signal(path)
  local s
  s = tag(setmetatable({}, { __index = function(_, k)
    if k == "Connect" or k == "connect" or k == "ConnectParallel" or k == "Once" then
      return function(_, fn) logfn("CONNECT " .. path); return tag({ Disconnect = function() end,
                                                                     Connected = true }, "RBXScriptConnection") end
    end
    if k == "Wait" or k == "wait" then return function() return nil end end
    if k == "Fire" then return function() logfn("FIRE " .. path) end end
    return nil
  end, __tostring = function() return path end }), "RBXScriptSignal")
  return s
end
M.signal = signal

local function instance(className, name, parent, path)
  path = path or (name or className)
  local self
  local children, props = {}, {}
  self = setmetatable({}, InstMT)
  RBXTYPE[self] = "Instance"
  rawset(self, "__cls", className)
  rawset(self, "__name", name or className)
  rawset(self, "__path", path)
  rawset(self, "__children", children)
  rawset(self, "__props", props)
  rawset(self, "__parent", parent)
  return self
end
M.instance = instance

local SERVICE_ALIASES = { Players = "Players", Workspace = "Workspace",
  ReplicatedStorage = "ReplicatedStorage", RunService = "RunService",
  UserInputService = "UserInputService", TweenService = "TweenService",
  HttpService = "HttpService", CoreGui = "CoreGui", Lighting = "Lighting",
  StarterGui = "StarterGui", TeleportService = "TeleportService",
  VirtualUser = "VirtualUser", VirtualInputManager = "VirtualInputManager",
  MarketplaceService = "MarketplaceService", TextService = "TextService",
  GuiService = "GuiService", Stats = "Stats", SoundService = "SoundService",
  ContextActionService = "ContextActionService", PathfindingService = "PathfindingService",
  ProximityPromptService = "ProximityPromptService", Debris = "Debris",
  CollectionService = "CollectionService", ContentProvider = "ContentProvider" }

InstMT.__tostring = function(s) return rawget(s, "__name") end
-- unknown members are returned as child instances; make them callable so that
-- `obj:UnknownMethod(...)` keeps running instead of erroring
InstMT.__call = function(s, ...)
  local a = {}
  for i = 2, select('#', ...) do a[#a+1] = tostring((select(i, ...))) end
  logfn("METHOD " .. rawget(s, "__path") .. "(" .. table.concat(a, ", ") .. ")")
  return s
end
InstMT.__newindex = function(s, k, v)
  logfn("SETPROP " .. rawget(s, "__path") .. "." .. tostring(k) .. " = " .. tostring(v))
  rawget(s, "__props")[k] = v
end
-- plausible scalar defaults so arithmetic/string ops on real properties work
local PROP_DEFAULTS = {
  UserId = 1234567, PlaceId = 1818, JobId = "00000000-0000-0000-0000-000000000000",
  DisplayName = "Player", AccountAge = 365, MembershipType = 0,
  CharacterAppearanceId = 1234567, Health = 100, MaxHealth = 100, WalkSpeed = 16,
  JumpPower = 50, HipHeight = 2, Transparency = 0, Value = 0, Text = "",
  PlaceVersion = 1, GameId = 1818, FieldOfView = 70, Volume = 0.5,
  CameraSubject = false, Massless = false, CanCollide = true, Anchored = false,
  Visible = true, Enabled = true, Disabled = false, Archivable = true,
  ClassName_ = nil,
}
InstMT.__index = function(s, k)
  local props = rawget(s, "__props")
  if props[k] ~= nil then return props[k] end
  local children = rawget(s, "__children")
  if children[k] ~= nil then return children[k] end
  local path = rawget(s, "__path")

  if k == "ClassName" then return rawget(s, "__cls") end
  if k == "Name" then return rawget(s, "__name") end
  if k == "Parent" then return rawget(s, "__parent") end
  do
    local cls = rawget(s, "__cls") or ""
    local isgui = cls:match("Frame$") or cls:match("Label$") or cls:match("Button$")
                  or cls:match("Gui$") or cls:match("Box$") or cls:match("Bar$")
                  or cls == "CanvasGroup" or cls == "ViewportFrame" or cls == "ScrollingFrame"
    if isgui then
      if k == "Position" then return M.ud2(0, 0, 0, 0) end
      if k == "Size" then return M.ud2(0, 100, 0, 100) end
      if k == "AnchorPoint" then return M.v2(0, 0) end
      if k == "AbsoluteSize" then return M.v2(100, 100) end
      if k == "AbsolutePosition" then return M.v2(0, 0) end
      if k == "CanvasSize" or k == "CanvasPosition" then return M.ud2(0, 0, 0, 0) end
    end
    if k == "AbsoluteSize" or k == "AbsolutePosition" or k == "ViewportSize" then
      return M.v2(1920, 1080)
    end
    if k == "CFrame" then return M.cf() end
    if k == "Velocity" or k == "AssemblyLinearVelocity" then return M.v3(0, 0, 0) end
  end
  if PROP_DEFAULTS[k] ~= nil then
    local d = PROP_DEFAULTS[k]
    if d == false then d = nil end
    logfn("PROP " .. path .. "." .. tostring(k) .. " -> " .. tostring(d))
    return d
  end

  -- methods
  if k == "GetService" or k == "service" or k == "FindService" then
    return function(_, svc)
      svc = tostring(svc)
      logfn("GETSERVICE " .. svc)
      local c = children[svc]
      if not c then
        c = instance(SERVICE_ALIASES[svc] or svc, svc, s, "game." .. svc)
        children[svc] = c
      end
      return c
    end
  end
  if k == "FindFirstChild" or k == "WaitForChild" or k == "FindFirstChildOfClass"
     or k == "FindFirstChildWhichIsA" or k == "FindFirstAncestor" then
    return function(_, cname)
      cname = tostring(cname)
      logfn((k == "WaitForChild" and "WAITFORCHILD " or "FINDCHILD ") .. path .. "." .. cname)
      local c = children[cname]
      if not c then
        c = instance("Instance", cname, s, path .. "." .. cname)
        children[cname] = c
      end
      return c
    end
  end
  if k == "GetChildren" or k == "GetDescendants" or k == "getChildren" then
    return function() local t = {}; for _, v in pairs(children) do t[#t+1] = v end; return t end
  end
  if k == "IsA" then
    return function(_, cname) return tostring(cname) == rawget(s, "__cls") end
  end
  if k == "SetAttribute" then
    return function(_, n, v) logfn("SETATTR " .. path .. "." .. tostring(n) .. " = " .. tostring(v)) end
  end
  if k == "GetAttribute" then return function() return nil end end
  if k == "GetAttributes" then return function() return {} end end
  if k == "Clone" then return function() return instance(rawget(s, "__cls"), rawget(s, "__name"), nil, path .. "#clone") end end
  if k == "Destroy" or k == "Remove" or k == "ClearAllChildren" then return function() logfn("DESTROY " .. path) end end
  if k == "GetPropertyChangedSignal" or k == "GetAttributeChangedSignal" then
    return function(_, p) return signal(path .. ".Changed:" .. tostring(p)) end
  end
  if k == "FireServer" or k == "fireServer" then
    return function(_, ...)
      local a = {}
      for i = 1, select('#', ...) do a[#a+1] = tostring((select(i, ...))) end
      logfn("REMOTE FireServer " .. path .. "(" .. table.concat(a, ", ") .. ")")
    end
  end
  if k == "InvokeServer" or k == "invokeServer" then
    return function(_, ...)
      local a = {}
      for i = 1, select('#', ...) do a[#a+1] = tostring((select(i, ...))) end
      logfn("REMOTE InvokeServer " .. path .. "(" .. table.concat(a, ", ") .. ")")
      return nil
    end
  end
  if k == "HttpGet" or k == "HttpGetAsync" then return M.httpget end
  if k == "HttpPost" or k == "HttpPostAsync" then
    return function(_, url, body) logfn("HTTPPOST " .. tostring(url) .. "\n  BODY " .. tostring(body)); return "{}" end
  end
  if k == "JSONEncode" then return function(_, v) return "{}" end end
  if k == "JSONDecode" then return function(_, v) return {} end end
  if k == "GenerateGUID" then return function() return "{00000000-0000-0000-0000-000000000000}" end end
  if k == "GetObjects" then return function() return {} end end
  if k == "Create" then return function() return function() end end end
  if k == "Connect" then return function() return tag({ Disconnect = function() end }, "RBXScriptConnection") end end
  if k == "Wait" then return function() return nil end end

  -- signals
  if k:match("^[A-Z]") and (k:match("Changed$") or k:match("^On") or k == "Heartbeat"
     or k == "RenderStepped" or k == "Stepped" or k == "PreSimulation" or k == "PostSimulation"
     or k == "PlayerAdded" or k == "PlayerRemoving" or k == "ChildAdded" or k == "ChildRemoved"
     or k == "DescendantAdded" or k == "Touched" or k == "InputBegan" or k == "InputEnded"
     or k == "CharacterAdded" or k == "Died" or k == "AncestryChanged" or k == "Activated") then
    local sg = signal(path .. "." .. k)
    props[k] = sg
    return sg
  end

  -- unknown: treat as a child instance so traversal keeps working
  logfn("INDEX " .. path .. "." .. tostring(k))
  local c = instance("Instance", k, s, path .. "." .. k)
  children[k] = c
  return c
end


----------------------------------------------------------------------
-- UDim / UDim2 / Vector2 ------------------------------------------------
----------------------------------------------------------------------
local UD = {}
local function ud(sc, off) return tag(setmetatable({ Scale = sc or 0, Offset = off or 0 }, UD), "UDim") end
UD.__index = function(u, k)
  local v = rawget(UD, k)
  if v ~= nil then return v end
  logfn("DTMISS UDim." .. tostring(k))
  return function(self) return self end
end
UD.__add = function(a, b) return ud(a.Scale + b.Scale, a.Offset + b.Offset) end
UD.__sub = function(a, b) return ud(a.Scale - b.Scale, a.Offset - b.Offset) end
UD.__unm = function(a) return ud(-a.Scale, -a.Offset) end
UD.__tostring = function(u) return ("%g, %g"):format(u.Scale, u.Offset) end
M.UDim = { new = function(s, o) return ud(s, o) end }

local UD2 = {}
local function ud2(xs, xo, ys, yo)
  return tag(setmetatable({ X = ud(xs, xo), Y = ud(ys, yo),
                            Width = ud(xs, xo), Height = ud(ys, yo) }, UD2), "UDim2")
end
UD2.__index = function(u, k)
  local v = rawget(UD2, k)
  if v ~= nil then return v end
  logfn("DTMISS UDim2." .. tostring(k))
  return function(self) return self end
end
UD2.__add = function(a, b) return ud2(a.X.Scale + b.X.Scale, a.X.Offset + b.X.Offset,
                                      a.Y.Scale + b.Y.Scale, a.Y.Offset + b.Y.Offset) end
UD2.__sub = function(a, b) return ud2(a.X.Scale - b.X.Scale, a.X.Offset - b.X.Offset,
                                      a.Y.Scale - b.Y.Scale, a.Y.Offset - b.Y.Offset) end
UD2.__mul = function(a, k) return ud2(a.X.Scale * k, a.X.Offset * k, a.Y.Scale * k, a.Y.Offset * k) end
UD2.__tostring = function(u) return ("{%g, %g},{%g, %g}"):format(u.X.Scale, u.X.Offset, u.Y.Scale, u.Y.Offset) end
function UD2:Lerp(o, t)
  return ud2(self.X.Scale + (o.X.Scale - self.X.Scale) * t,
             self.X.Offset + (o.X.Offset - self.X.Offset) * t,
             self.Y.Scale + (o.Y.Scale - self.Y.Scale) * t,
             self.Y.Offset + (o.Y.Offset - self.Y.Offset) * t)
end
M.UDim2 = {
  new = function(xs, xo, ys, yo) return ud2(xs, xo, ys, yo) end,
  fromScale = function(x, y) return ud2(x, 0, y, 0) end,
  fromOffset = function(x, y) return ud2(0, x, 0, y) end,
}

local V2 = {}
local function v2(x, y) return tag(setmetatable({ X = x or 0, Y = y or 0 }, V2), "Vector2") end
V2.__index = function(v, k)
  if k == "Magnitude" then return math.sqrt(v.X ^ 2 + v.Y ^ 2) end
  if k == "Unit" then local m = math.sqrt(v.X ^ 2 + v.Y ^ 2); if m == 0 then return v2(0, 0) end
    return v2(v.X / m, v.Y / m) end
  local v = rawget(V2, k)
  if v ~= nil then return v end
  logfn("DTMISS Vector2." .. tostring(k))
  return function(self) return self end
end
V2.__add = function(a, b) return v2(a.X + b.X, a.Y + b.Y) end
V2.__sub = function(a, b) return v2(a.X - b.X, a.Y - b.Y) end
V2.__unm = function(a) return v2(-a.X, -a.Y) end
V2.__mul = function(a, b)
  if type(a) == "number" then return v2(a * b.X, a * b.Y) end
  if type(b) == "number" then return v2(a.X * b, a.Y * b) end
  return v2(a.X * b.X, a.Y * b.Y)
end
V2.__div = function(a, b)
  if type(b) == "number" then return v2(a.X / b, a.Y / b) end
  return v2(a.X / b.X, a.Y / b.Y)
end
V2.__tostring = function(v) return ("%g, %g"):format(v.X, v.Y) end
function V2:Lerp(o, t) return v2(self.X + (o.X - self.X) * t, self.Y + (o.Y - self.Y) * t) end
function V2:Dot(o) return self.X * o.X + self.Y * o.Y end
M.Vector2 = { new = function(x, y) return v2(x, y) end, zero = v2(0, 0), one = v2(1, 1) }
M.ud2, M.v2, M.ud = ud2, v2, ud

M.httpget = function() return "" end
return M
