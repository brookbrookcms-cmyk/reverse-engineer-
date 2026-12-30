--[[
  x8stuff / LARP loader payload capture wrapper (clipboard-friendly).

  Usage in Delta (while in "Fight in a Town"):
    1. Paste + Execute this whole file FIRST.  It prints "[capture] armed."
    2. Clear editor, paste + Execute:
         loadstring(game:HttpGet("https://api.x8stuff.lol/scripts/larptown.lua"))()
    3. Sign in, then launch the Fight-in-a-Town script.
    4. Read Delta's OUTPUT/console. It prints a numbered list like:
         [capture] #1  size=539893
         [capture] #2  size=2660117
         [capture] #3  size=NNNNN   <-- the payload
    5. Tell me the sizes. To copy one to your clipboard, Execute:
         __x8copy(3)      -- replace 3 with the payload's number
       then paste it to me in chat.

  Changes nothing the loader does; only reads what passes through
  loadstring/load.
]]

local gg = (getgenv and getgenv()) or _G
gg.__X8_CAPTURES = {}
local caps = gg.__X8_CAPTURES

local function note(src, tag)
    caps[#caps + 1] = src
    local n = #caps
    print(("[capture] #%d  size=%d  via=%s"):format(n, #src, tag or "?"))
    pcall(function() writefile(("x8_dump_%d.lua"):format(n), src) end)
end

local function wrap(name, fn)
    if type(fn) ~= "function" then return fn end
    return function(src, ...)
        if type(src) == "string" and #src >= 2000 then pcall(note, src, name) end
        return fn(src, ...)
    end
end

if gg.loadstring or loadstring then gg.loadstring = wrap("loadstring", gg.loadstring or loadstring) end
if gg.load or load then gg.load = wrap("load", gg.load or load) end

-- helper you call afterwards to put a captured chunk on the clipboard
gg.__x8copy = function(i)
    local s = caps[i]
    if not s then print("[capture] no capture #" .. tostring(i)); return end
    local ok = pcall(function() setclipboard(s) end)
    print(ok and ("[capture] copied #" .. i .. " (" .. #s .. " bytes) to clipboard")
             or  "[capture] setclipboard unavailable")
end

print("[capture] armed. Run the loader, sign in, launch. Then check output.")
