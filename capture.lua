--[[
  x8stuff / LARP loader payload capture wrapper.

  Purpose: dump every Lua chunk the loader compiles — including the real,
  decrypted per-game script that is served only after you sign in — to files
  in your executor's workspace folder, WITHOUT changing what the loader does.

  Usage (in your executor, while in the "Fight in a Town" game):
    1. Paste and RUN this whole file FIRST.
    2. Then run the normal loader one-liner:
         loadstring(game:HttpGet("https://api.x8stuff.lol/scripts/larptown.lua"))()
    3. Sign in through the loader UI and launch the Fight-in-a-Town script.
    4. Look in your executor's workspace folder for files named  x8_dump_N.lua
       Send me the LARGEST / last one(s) — that is the captured payload.

  Notes:
    - This only reads what passes through loadstring/load; it changes nothing.
    - The captured payload may itself be obfuscated (SARPvm). That is expected;
      hand it over and it gets devirtualized the same way the loader was.
]]

local gg = (getgenv and getgenv()) or _G
local dumpn = 0

local function save(src, tag)
    dumpn = dumpn + 1
    local name = string.format("x8_dump_%d_%s_%dB.lua", dumpn, tag or "chunk", #src)
    local ok = pcall(function() writefile(name, src) end)
    if ok then
        print(("[capture] saved %s (%d bytes)"):format(name, #src))
    else
        -- fallback: stash in a global so it can be read out later
        gg.__X8_CAPTURES = gg.__X8_CAPTURES or {}
        table.insert(gg.__X8_CAPTURES, src)
        print(("[capture] writefile failed; kept chunk #%d in getgenv().__X8_CAPTURES[%d] (%d bytes)")
            :format(dumpn, #gg.__X8_CAPTURES, #src))
    end
end

local function wrap(name, fn)
    if type(fn) ~= "function" then return fn end
    return function(src, ...)
        if type(src) == "string" and #src >= 2000 then
            pcall(save, src, name)
        end
        return fn(src, ...)
    end
end

-- Hook the compile entry points the loader uses. HttpGet'd chunks run in the
-- global environment, so overriding the globals catches every stage.
if rawget(gg, "loadstring") or loadstring then
    gg.loadstring = wrap("loadstring", gg.loadstring or loadstring)
end
if rawget(gg, "load") or load then
    gg.load = wrap("load", gg.load or load)
end

print("[capture] armed. Now run the loader and launch the script.")
