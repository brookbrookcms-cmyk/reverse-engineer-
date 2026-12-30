--[[ X8 engine grabber — run in Delta.
     Fetches the real per-game engine (fightinatown.lua) straight from the
     server. Delta's HttpGet is treated as an executor, so the server returns
     the RAW script (not the "paste this" webpage a browser/PC gets).
     Shows size on screen + copies the whole thing to your clipboard. ]]

local URL = "https://api.x8stuff.lol/scripts/releases/fightinatown.lua"

local ok, src = pcall(function() return game:HttpGet(URL) end)
if not ok or type(src) ~= "string" then
    src = "FETCH FAILED: " .. tostring(src)
end
getgenv().__X8_ENGINE = src
pcall(function() if writefile then writefile("x8_engine.lua", src) end end)

-- is it the real script or the webpage?
local head = src:sub(1, 80)
local isPage = head:lower():find("<!doctype") or head:lower():find("<html")
local kind = isPage and "GOT WEBPAGE (not raw)" or "GOT RAW SCRIPT"

-- on-screen HUD + copy button (no console needed)
pcall(function()
    local pg = game:GetService("CoreGui")
    local old = pg:FindFirstChild("X8Engine"); if old then old:Destroy() end
    local gui = Instance.new("ScreenGui"); gui.Name = "X8Engine"; gui.ResetOnSpawn = false
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling; gui.Parent = pg

    local f = Instance.new("Frame"); f.Size = UDim2.new(0, 300, 0, 170)
    f.Position = UDim2.new(0.5, -150, 0.25, 0); f.BackgroundColor3 = Color3.fromRGB(16, 18, 24)
    f.BorderSizePixel = 0; f.Parent = gui
    local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, 12); c.Parent = f

    local function lbl(txt, y, size, color)
        local t = Instance.new("TextLabel"); t.BackgroundTransparency = 1
        t.Size = UDim2.new(1, -20, 0, size + 6); t.Position = UDim2.new(0, 10, 0, y)
        t.Font = Enum.Font.GothamBold; t.TextSize = size; t.TextXAlignment = Enum.TextXAlignment.Left
        t.TextColor3 = color or Color3.fromRGB(235, 235, 245); t.Text = txt; t.TextWrapped = true
        t.Parent = f; return t
    end

    lbl(kind, 12, 18, isPage and Color3.fromRGB(255, 120, 120) or Color3.fromRGB(120, 255, 160))
    lbl(#src .. " bytes", 40, 15)
    lbl(head:gsub("[\r\n]", " "), 66, 11, Color3.fromRGB(150, 150, 165))

    local btn = Instance.new("TextButton"); btn.Size = UDim2.new(1, -20, 0, 44)
    btn.Position = UDim2.new(0, 10, 1, -54); btn.BackgroundColor3 = Color3.fromRGB(40, 180, 99)
    btn.Font = Enum.Font.GothamBold; btn.TextSize = 17; btn.TextColor3 = Color3.fromRGB(255, 255, 255)
    btn.Text = "COPY ENGINE TO CLIPBOARD"; btn.Parent = f
    local bc = Instance.new("UICorner"); bc.CornerRadius = UDim.new(0, 8); bc.Parent = btn
    btn.MouseButton1Click:Connect(function()
        if setclipboard then setclipboard(src) end
        btn.Text = "COPIED! (" .. #src .. " b)"
    end)
end)
