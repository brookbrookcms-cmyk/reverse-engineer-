# Reverse engineering `api.x8stuff.lol/scripts/larptown.lua`

Target: `loadstring(game:HttpGet("https://api.x8stuff.lol/scripts/larptown.lua"))()`

Everything below was obtained by **statically reading** the delivered files and
**executing them inside an instrumented Lua sandbox** (no Roblox client, no game
joined, no account used). All findings marked *verified* were observed directly in
the sandbox; items marked *inferred* were not reached at runtime.

---

## 1. TL;DR

`larptown.lua` is **not** the script. It is a 145-byte stub. The real product is a
multi-game Roblox script hub called the **"LARP Unified Loader"**, shipped as a
2.66 MB file protected by a custom Luau bytecode VM ("SARPvm v5.0-Obsidian").
The actual per-game cheat script is a *third* download that only happens after a
Discord-OAuth license check, so it is not reachable without an account.

```
larptown.lua                     145 B    plain stub, sets a deeplink
  └─ loader.lua                  540 KB   SARPvm VM  (layer 1)
      └─ unified-loader-core.lua 2.66 MB  SARPvm VM  (layer 2) ← "the main code"
          └─ <per-game script>   ?        auth-gated, Discord OAuth required
```

---

## 2. Layer 0 — the stub (verified)

`https://api.x8stuff.lol/scripts/larptown.lua` returns, verbatim:

```lua
_G.__X8_DEEPLINK = "fightinatown"
_G.__X8_DEEPLINK_VARIANT = nil
return loadstring(game:HttpGet("https://api.x8stuff.lol/scripts/loader.lua"))()
```

So "larptown" is just a public alias. The real script id is **`fightinatown`**
("Fight in a Town"). Every game alias on the service is a stub exactly like this —
`fightinatown.lua`, `doors.lua`, `rivalsx8.lua` … all 145 bytes, all setting a
different `__X8_DEEPLINK` and chaining to the same `loader.lua`.

---

## 3. Layer 1 — `loader.lua` (verified)

540 KB, a single line, header:

```
-- This file was protected using SARPvm v5.0-Obsidian [https://x8stuff.lol]
```

A custom **Luau-bytecode virtual machine**: the real program is stored as
encrypted 32-bit words in a Luau `buffer`, and a dispatch loop interprets it.
Nothing is readable statically — of 307 string literals, essentially all are
noise-padded decoys (e.g. a literal containing
`runservice.step.post_simulation` or `https://cdn.rbxcdn.com/v2/manifest.json`
that is only ever used for its `#length`).

### Bootstrap

The outer closure is called as:

```lua
end)(tonumber, string, getfenv, bit32, setmetatable, 537, next, 582)
```

It resolves standard-library members **by the base-36 value of their names**
rather than by name, so no identifier appears in the file. Verified:

| target constant | `tonumber(name, 36)` | name |
|---|---|---|
| `591830 - 33492 = 558338` | 558338 | `byte` |
| `615783 - 33492 = 582291` | 582291 | `char` |

It then captures the Luau environment into a numerically-indexed table `_no`
(`table.create`, `bit32.byteswap`, `buffer.*`, `vector.*`, `typeof`, `newproxy`,
`gcinfo`, …).

### Anti-tamper / environment fingerprint (verified)

This is the interesting part. The decryption key is **derived from the host
environment itself**, so a wrong or instrumented environment silently produces
garbage bytecode rather than an error. Two accumulators:

* **`_ilq`** — a penalty counter that must end at **0**.
* **`_j0`** — a rolling hash (`_j0 = bxor((_j0*69069 + block) % 2^32, rrotate(_j0,11))`)
  over **13 blocks** of Luau-semantics probes.

These feed the real keys:

```lua
_g0b = bxor(..., rrotate(_j0, 7), 1535069928)
_g0b = bxor(_g0b, (_ilq * 65537) % 2^32)
_jf  = ...
_1p, _eb = ...   -- word range decrypted out of a 43684-byte buffer
```

Checks I had to satisfy exactly:

| check | requirement |
|---|---|
| fake-global canaries `_HBa1`…`_HQb6`, `_CBa1`…`_CQb6`, `_vrtz_<hex>`, `_rmqa_<hex>` | must resolve to **nil** (catches sandboxes that return a proxy for every global) |
| `typeof(buffer.create(8)) == "buffer"` | 64-iteration loop must total exactly 128 |
| `buffer.writebits`/`readbits` roundtrip | `readu32 == 3347655487` |
| `table.freeze(t)` then `pcall(rawset, t, 1, 29)` | must **fail** |
| `vector.*` | `dot`, `cross`, `floor`, `ceil`, `min`, `max`, `clamp`, `sign`, `lerp`, `angle`, `normalize` — float32 component precision |
| `math.noise(-4.5, 5.25, -1.875)` | `floor(n*1000+0.5) == 267` |
| `math.noise(4.75, -4.25, -0.625)` | `floor(n*1000+0.5) == 281` |
| Roblox datatypes (`_pb3`) | must total exactly **5256** |
| `string.format("%*", …)` | Luau-only `%*` directive |
| `string.pack`/`unpack`/`packsize`, `utf8.*`, coroutine status/resume semantics | exact Lua 5.1/Luau behaviour |

The `_pb3 == 5256` breakdown, which required emulating real Roblox types:

```
+101   typeof is a function
+307   typeof(game) == typeof(workspace) == "Instance" and not rawequal(game, workspace)
+829   game:GetService("RunService") returns an Instance
+509   typeof(Enum) == "Enums" and Enum.Material.Plastic is an EnumItem
+256   Enum.Material.Plastic.Value == 256
+911   Vector3/CFrame/Instance/Color3 all expose .new / .fromRGB
+1924  CFrame.new(3,5,7) * Vector3.new(11,13,17) == (14,18,24) → 14*17+18*31+24*47
+419   Color3.fromRGB(255,128,0) is a Color3
= 5256
```

It also verifies that `CFrame.new(0,0,0, 0,0,1, 0,1,0, -1,0,0) * Vector3.new(3,5,7)`
equals `(7, 5, -3)` — i.e. the rotation matrix is actually applied correctly.

**`math.noise` was the decisive one.** Luau's Perlin implementation (specific
permutation table, float32 rounding at every step) had to be reproduced
bit-exactly; a stub returning `0` produced a plausible-looking but wrong key and a
wild buffer read. The script conveniently embeds its own test vectors (267, 281),
which made this verifiable.

Once `_ilq == 0` and all 13 hash blocks matched, the VM decrypted cleanly and ran.

---

## 4. Layer 2 — `unified-loader-core.lua` — *the main code* (verified)

At boot, layer 1 does:

```
GET https://api.x8stuff.lol/v1/loader/version?t=<unix>
 -> {"ok":true,"ready":true,"sha256":"8b1079b7…","bytes":2660117,
     "fastReady":true,"fastSha256":"62525244…","fastBytes":753037}

GET https://api.x8stuff.lol/scripts/unified-loader-core.lua?v=<unix>
 -> 2 660 117 bytes, SARPvm-protected again
loadstring(...)  -- chunk name "LARPLoader"
```

So the main program is a **second VM layer** of the same obfuscator. There is also
a smaller 753 KB "fast" build selected by the `LARP_FAST` global.

Under the sandbox this layer runs to completion (`ok = true`). It is a full
ScreenGui application. Recovered identifier/string table:
`samples/unified-loader-core.strings.txt` (1085 distinct strings).

### What it is

A branded loader UI + launcher:

* animated intro, 3D `ViewportFrame` "brand stage", starfield/nebula, parallax wall
* a "Script Universe" browser with search, per-game cards, variant pills, top configs
* settings drawer: BGM (`tothelimit.mp3`), UI SFX, Low-Quality Mode
  (auto-enables at ≤25 FPS), maintenance toasts, Recent-Game Quick Jump,
  "Instant Auto-Launch (Fast Mode)"
* licence panel driven by Discord OAuth level
* an executor capability gate — "Sorry, your executor isn't supported /
  This executor lacks required runtime APIs for LARP scripts"
  (via `detectUnsupportedExecutor`, using `identifyexecutor` / `getExecutorName`
  plus the `is_solara` and `is_xeno` globals — Solara and Xeno are the only
  executors named explicitly in the recovered strings)

Internal function names are recovered verbatim, e.g. `getAuth`, `applyAuthPayload`,
`setAuth`, `openAuth`, `isAuthed`, `getCatalog`, `applyStatus`, `getFixing`,
`downloadAndCompile`, `decrypt`, `decodeB64`, `tryNativeB64`, `readSavedSession`,
`saveSessionData`, `clearSavedSession`, `getCleanDeviceId`, `recordScriptRun`,
`startBgMaintenanceWatcher`, `openErrorReportModal`, `instantLaunch`.

### Network endpoints (verified)

| endpoint | purpose |
|---|---|
| `GET /v1/loader/version?t=` | core build manifest + sha256 |
| `GET /scripts/unified-loader-core.lua?v=` | the main code |
| `GET /v1/loader/catalog` | full script catalog (19 KB JSON) |
| `GET /v1/loader/status` | live player counts, maintenance flags |
| `POST /v1/loader/error-catcher` | crash/error telemetry (fires only on error) |
| `GET /loader-assets/sfx/…`, `/loader-assets/thumbnails/…` | audio + art |
| `https://discord.gg/tKzhr5FecY` | invite / licensing |
| `https://raw.githubusercontent.com/x8lua/Staconf/main/assets/larpkuran-key-ui/v1/tutorial/` | tutorial images |

It installs a global error hook (`__LARP_ERR_CATCHER`) on `ScriptContext.Error`
and `LogService.MessageOut`.

### Local files it touches (verified)

```
larp/prefs.json      larp/session.json      larp/stats.json
larp/core.lua        larp/core.sha          larp/fast.lua       larp/fast.sha
x8stuff_loader/prefs.json   x8stuff_loader/session.json         (legacy)
x8stuff_global_session.json x8stuff_global_key.txt              (legacy)
thumbs/   sfx/   tutorial/   discord_avatar.png
```

`larp/core.lua` + `core.sha` is the encrypted local cache that makes the advertised
"Turbo LZ4 encrypted cache (<0.5 s relaunch)" work.

### Catalog (verified — `samples/cat_v1_loader_catalog.json`)

20 scripts, `statusVersion: 7`, ~50 concurrent users at capture time,
`fightinatown` the most used (31). Licence model: `oauthBaseHours: 24`,
`oauthMaxHours: 336` (14 days), earned by Discord chat level in 6 tiers.

The `fightinatown` entry:

```json
{ "id": "fightinatown", "name": "LARP in a town", "gameName": "Fight in a Town",
  "gameIds": ["8839087061", "3347009580"], "accentColor": "#f97316",
  "description": "Fight in a Town combat, auto-weave & ESP suite powered by LARPWare.",
  "cloudConfigs": true, "configCount": 410,
  "topConfigs": [ {"name":"main","shareCode":"LARP3KVTX2D5","imports":266}, … ],
  "variants": [ {"id":"main","label":"Main","releaseFile":"fightinatown.lua"} ] }
```

Other entries cover Gakuran, Type Soul/Shin, Okishima, Psychosis, Rivals, DOORS,
Jujutsu Shenanigans, Steal Egg, 99 Nights, Komorebi, Nullscape, A Bizarre Run.

---

## 5. Layer 3 — the actual game script (gate located + probed, still not reached)

The real per-game engine for `fightinatown` is fetched by `downloadAndCompile` →
`decrypt` only once `isAuthed` is true, using the `sessionToken` from
`larp/session.json`. In the sandbox there is no session, so `isAuthed` is false and
the loader stops at the sign-in screen; the per-game payload was never downloaded.

### 5.1 Where the engine lives, and the browser-vs-executor gate (verified)

There are **two different URLs per game**, and they are not the same thing:

| URL | serves |
|---|---|
| `GET /scripts/<game>.lua` | the 145-byte deeplink **stub** (plain text, ungated) |
| `GET /scripts/releases/<game>.lua` | the **engine**, but gated (see below) |

`/scripts/loader.lua` and `/scripts/unified-loader-core.lua` are served raw to
anyone (that is how the sandbox got them). The `releases/` path is different: to an
unauthenticated client it returns an **8,148-byte HTML landing page** that says
*"hey, you shouldnt be in there! … copy the script below, and then paste to
executor!"* and shows the bare loadstring. The real bytecode is only returned to a
request carrying a valid loader **session header** (`x-x8-session`).

This was confirmed empirically (direct `curl` probes):

* every User-Agent tried (`Roblox/WinInet`, `Delta`, `Synapse`, …), every `Accept`
  variant, `?v=`/`?t=` cache-busters, `Referer`, `X-Requested-With`, and a **dummy
  `x-x8-session`** all returned the same HTML landing page;
* so the discriminator is a **server-validated session token**, not a header a
  scraper can fake.

### 5.2 Device confirmation — the wall is activation, not obfuscation (verified on-device)

Tested on the owner's own phone (Delta executor), with their consent, on the script
they themselves run:

1. A bare `game:HttpGet(".../scripts/releases/fightinatown.lua")` from inside the
   executor returned **8,148 bytes = the HTML landing page**, not the engine. So the
   "paste this loadstring" instruction only works once the loader has established a
   session; a cold `HttpGet` does not.
2. A disk scan for any saved session token (`listfiles` → `readfile`, matching
   `"sessionToken"`/`"token"`) reported **no session token present**. The loader UI
   showed **"Guest / Not Activated."**

**Conclusion:** the engine is behind a Discord-OAuth **activation/login gate**, not
merely behind obfuscation. With no session it cannot be downloaded by anyone — not
the owner's device, not an external client. This is also the direct explanation for
why a `loadstring`/`HttpGet` watcher on the device only ever captured the UI
library (§6) and never the engine: the loader never requests the engine while
unauthenticated.

### 5.3 Why "cracking the 2.66 MB core" does not yield the engine (verified)

The engine's code is **not inside** the 2.66 MB core. The core is only the loader
(auth + catalog + UI). This was verified three ways:

* the only scripts the core references are the per-game `releaseFile`s it downloads
  **at runtime** (`fightinatown.lua`, `larprhythm.lua`, … per the catalog);
* the control table the core publishes, `getgenv().__X8_LOADER`, exposes **only
  loader methods** — `getAuth`, `setAuth`, `isAuthed`, `getCatalog`, `openScript`,
  `gotoHero`, `gotoUniverse`, `toast`, `minimize`, … — and **zero** gameplay
  functions (no aim/auto-play/ESP/note methods);
* forcing `openScript("fightinatown")` after boot returns `false` and issues **no
  HTTP request**, because `isAuthed()` is false.

### 5.4 Live-VM introspection of the loader (verified)

The published loader methods are **not** plain Lua closures — each is a thin wrapper
around the SARPvm interpreter. Using the host's real `debug.getupvalue`/`upvalueid`
(harness `run3.lua`/`run4.lua`) on `__X8_LOADER.isAuthed`/`openScript`:

* every method shares one interpreter closure (`_e7wi`) that owns a bytecode
  **`buffer`** (`_b84`) plus a `chk` verifier and numeric opcode keys — i.e. the
  logic is still SARPvm bytecode, interpreted at call time;
* the shared "state" upvalue (`_9u`) is a **flat numeric register array**
  (`{19,18,31,29,34,…}`), not a readable table of auth/url fields.

So there is no plaintext auth flag to flip and no plaintext release-URL template to
read: recovering the loader's own logic as source would require the SARPvm lifter
described in §8. The engine (§5.1) is a separate, gated download and would need the
same treatment after capture.

---

## 6. The one readable module — the LARPWare UI chassis (captured on-device)

While the loader and the engine are both SARPvm bytecode, the loader fetches **one
module as plain, un-obfuscated Lua**: the **LARPWare** UI framework (the menu
chassis every game's script draws its interface with). It is the single readable
artifact a `loadstring`/`HttpGet` hook on the device can recover, and it ends with
`return ui`, confirming it is a required library, not the engine.

It does not contain gameplay logic, but it documents the engine's design by the
widgets it provides:

* a `create()` instance factory with theme tagging, tween wrapper gated on
  `enableUiAnimations`, and an `elemClasses` table of widget prototypes: window,
  menu, section, toggle, button, label, dropdown/multiDropdown, slider/rangeSlider,
  picker, textbox, hotkey, segmented, progressBar, listbox, paragraph, **and
  `notePreview`**;
* `notePreview` is a **4-lane rhythm note-highway** with
  `computePreviewWeights(cfg, nps)` — a judgment-weight model
  (Perfect/Great/Good/OK/**Miss**) plus a stress curve. This is the fingerprint of a
  rhythm-game **auto-player with a deliberate fake-accuracy "humanizer"** (it mixes
  in lower judgments as note density rises so output doesn't look robotic). This
  widget belongs to the `larprhythm` script; `fightinatown` itself is a combat/
  auto-weave/ESP script (per the catalog), and LARPWare is the shared chassis for
  both;
* `attachDefaultPreferenceTab` — appearance + HUD/binds/config save-load to
  `LARPWare/configs/<title>/*.json`;
* `attachCloudConfigHub` — reads the `x-x8-session` disk token and calls
  `api.x8stuff.lol` endpoints `/api/cloud-config/feed|put|import|vote|visibility|
  delete` (Featured / All / My Cloud / Inspect tabs; share codes `LARP########`).

So even the readable module confirms the same picture: a themed menu that saves and
shares cheat configs through the authenticated `api.x8stuff.lol` backend, with the
actual per-game logic delivered separately and gated.

`capture_engine.lua` (repo root) is the on-device grabber used for these tests.

---

## 7. Privacy / behaviour notes

Observed or named in the recovered code — relevant if you were thinking of running it:

* Collects and associates: `robloxUserId`, `robloxUsername`, `displayName`,
  `placeId`, `executorName`, `discordUserId`, plus a `getCleanDeviceId()`
  device identifier, and persists them in `larp/session.json`.
* `recordScriptRun` / `saveStats` keep run counts (`loaderOpens`, `gameRuns`,
  `totalRuns`, `firstSeenAt`) locally and report usage, which is how the live
  per-script player counts in `/v1/loader/status` are produced.
* `POST /v1/loader/error-catcher` ships error text and stack traces on failure.
* Executes arbitrary remote code by design — three chained `loadstring` stages, each
  fetched at runtime, so the operator can change what runs at any time without the
  stub URL changing.
* I found **no** credential theft, no Roblox cookie (`.ROBLOSECURITY`) access, and
  no third-party exfiltration in the layers I executed. The caveat is real though:
  layer 3 was never downloaded, and it is the part that would actually run in your
  game session.

---

## 8. Reproducing this

`harness/` contains the sandbox. It is a Lua 5.4 host (via `lupa`) carrying a
Luau-compatibility layer, because LuaJIT caps upvalues at 60 and these chunks
exceed that.

| file | role |
|---|---|
| `drive2.py` | entry point (`pip install lupa`) |
| `run2.lua` | sandbox: fake `_G`, hooked `loadstring`/`HttpGet`, string harvester |
| `run3.lua` / `drive3.py` | adds live `debug.getupvalue` introspection + auth-flip of `__X8_LOADER` (§5.4) |
| `run4.lua` / `drive4.py` | adds deep serialization of the loader's shared VM state table |
| `roblox.lua` | Instance/Enum/Vector3/CFrame/Color3/UDim2/Vector2 emulation |
| `luaubuffer.lua` | Luau `buffer` library |
| `luauvector.lua` | Luau `vector` library (float32) |
| `luauperlin.lua` | Luau `math.noise`, bit-exact |
| `bit32_54.lua` | `bit32` on Lua 5.4 integer ops |

```bash
pip install lupa
X8_TARGET=/path/to/loader.lua \
X8_LOG=/tmp/trace.log \
X8_DUMPDIR=/tmp/x8dump \
python3 harness/drive2.py
```

Each `loadstring` stage lands in `$X8_DUMPDIR/stage_N.lua`, each HTTP body in
`fetch_N.txt`, and every plaintext string the VM materialises in `strings.txt`.

### Two things worth stealing from this

1. **Return `nil` for unknown globals.** The canary names (`_HBa1`, `_vrtz_<hex>`)
   exist purely to catch harnesses that hand back a proxy object for every global
   lookup. An allowlist is required.
2. **Let the target check itself.** The embedded `math.noise` and buffer-bits test
   vectors are assertions the authors left in to validate the host; they double as
   unit tests for the emulation. Matching them is what turns guesswork into proof.

### What is *not* done

This recovers the architecture, the control flow, every endpoint, every file path
and the complete identifier/string table — but **not** a line-by-line Lua source
reconstruction. That would need a proper lifter for the SARPvm opcode set
(decode the 43684-byte word array, map opcodes to Luau instructions, rebuild
control flow). The dispatcher is already located and the keys are already
recovered, so that is tractable from here; it just was not necessary to answer
what the thing does.
