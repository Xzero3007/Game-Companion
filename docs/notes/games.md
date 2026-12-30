# Games and Proton

Moved word for word from CLAUDE.md (2026-11-17); read it before working on this part.
Game detection, the Games tab, launch options and ProtonDB were never
written up here; their steps are in `docs/history.md` ("step 4", "games-launch").

- Get Proton (MN, 2026-11-16): `src/proton_get.rs` (logic),
  `src/proton_object.rs` (the `ProtonGet` singleton), `qml/ProtonDownloads.qml`
  at the top of the Proton overview. GE-Proton and Proton-CachyOS (its SLR
  build; x86_64_v3 when the CPU has it, `cpu_v3`) from GitHub: the latest
  release, its notes as plain text ("What's new"), the library's games the
  notes since the installed version name ("Worth it", `mentions`), Install
  for Steam (the first `steam_roots` folder's compatibilitytools.d) or
  Heroic (tools/proton). A job: checksum first (the release's `.sha512sum`,
  else GitHub's sha256 `digest`; none → refused), curl to
  ~/.cache/game-companion/proton/ (progress by the file's size every
  250 ms, only while it runs), tar into `.gc-partial-<tag>` beside the
  builds, the one folder with a `proton` file renamed into place (named as
  the archive when its own name is not a download's). curl and tar have
  PR_SET_PDEATHSIG; Cancel and `proton_get::stop` (main's `tidy`) kill
  them and remove the leftovers, which every look also removes after a
  crash. Remove: only folders named like a download, directly in a
  target, no links; asked first, with how many games use it. After an
  install or removal `TOOLS_STALE` makes the overview read the builds
  again (`ProtonGet.revision`). pacman's proton-cachyos(-slr): `pacman -Q`,
  `-Si` and `vercmp` only (no network), "comes with your system update".
  Release lists kept in ~/.cache/game-companion/proton-releases.json.
  Steam restarts after an install (MN, 2026-11-16; settings
  `proton_restart_steam`, default on, the box under GET PROTON;
  `restart_steam`: one detached `sh` (`RESTART_SCRIPT`, own session, so
  it finishes when the app quits meanwhile): `steam -shutdown`, up to 40 s
  (pgrep), then `steam -silent`; flatpak if no `steam`; the app only
  watches for Steam to come back), never while a Steam game runs
  (a "SteamLaunch" reaper, `steam_game_running`); then "Restart Steam"
  shows beside OK. A look also removes half downloads when no job runs.
  Installed downloads (MN, 0.8.70: names were cut): newest first per
  target (`sort_installed`), under STEAM / HEROIC when both hold some,
  one name column as wide as the longest name (wraps only when narrow),
  each with its own release's Notes and Release ↗ when the kept list
  (30 releases) has it. `GC_DEMO=games,proton[,protonjob|,protonmany]`;
  `GC_PROTON_FAKE=<dir>` reads
  `ge.json`/`cachyos.json` there instead of GitHub.
- Larger sound buffer (MN, 2026-12-15; suggestion `sound_buffer`,
  `PULSE_LATENCY_MSEC=60 %command%`): Path of Exile 2 froze for a moment
  whenever many sounds and effects came together. Its Proton stream asks
  for 480 frames (10 ms; pw-top's QUANT in the sound log); with 60 ms the
  freezes were gone in MN's boss fight. Not ours: the freezes also came
  with the sound module off (smaller), the sound log showed 5 xruns in
  10 h, and KWin's "Failed to allocate a graphics buffer for a swapchain"
  did not fall on the freezes. Offered to every game with a known Proton,
  recommended only for the games in `launch_options::SOUND_BUFFER_GAMES`;
  `PULSE_LATENCY_MSEC` is in data/launch-options.json (number, 1 to 2000).

- Shader cache (MN, 2026-12-30): `src/shader_cache.rs`, `qml/ShaderCacheSection.qml`
  at the end of a Steam game's LAUNCH tab. `Games.shaderCache(id)` measures,
  `Games.clearShaderCache(id, kinds)` empties (worker thread, progress by
  bytes in `Games.shaderProgress`, at most 10 a second). Kinds: "game" (the
  game's own store, only Path of Exile 1/2: `Shaders`, `Pipelines`,
  `ShaderCache*` folders and their `.tmp` in the prefix's AppData/Local and
  /Roaming → "Path of Exile 2"), "steam" (`steamapps/shadercache/<appid>`),
  "translation" (`vkd3d-proton.cache*`, `*.dxvk-cache` in the game folder).
  NVIDIA's `~/.cache/nvidia` stays (shared). Two buttons (MN: game only, or
  all three), asked first, locked while the game runs (reaper `AppId=`,
  `/compatdata/<appid>/` or the game folder in a cmdline, the prefix in
  STEAM_COMPAT_DATA_PATH/WINEPREFIX) or while Steam's fossilize works on its
  shadercache; links are removed as links, never followed. "Updated since
  the last clear": appmanifest `LastUpdated` > settings
  `games.shader_cleared[id]`. Never claims a fix: PoE 2's LMDB stores
  (`Local/.../Shaders`, `Pipelines`) fail with "Access denied" under Proton
  since July 2026 (Wine refuses their 100 GiB mapping; freeze thread), so it
  falls back to its ShaderCache* folders. `GC_DEMO=games,shaders[,ask|,run|,done|,fail]`.
- NVIDIA's part (MN, 2026-12-30, after the first real numbers: 436 MB of
  which 419 the game's own, while `~/.cache/nvidia/GLCache` held 9.8 GB):
  without PROTON_LOCAL_SHADER_CACHE=1 (or Steam's pre-caching) the driver
  keeps the game's finished shaders in its shared cache, mixed with all
  games under hash names, so nothing can pick PoE 2's out. The row says so
  with the shared size (`shared_nvidia`, `$XDG_CACHE_HOME` first) and offers
  "Keep this game's shaders separate": it puts PROTON_LOCAL_SHADER_CACHE=1
  into the options field (suggestions with the field's text, then
  combineOptions; SAVE writes it). With it proton-cachyos and GE set
  `__GL_SHADER_DISK_CACHE_PATH` to `shadercache/<appid>/nvidiav1` and vkd3d's
  to `.../VKD3D_shader_cache` (umu-protonfixes `setup_local_shader_cache`; a
  variable the user set wins, e.g. MN's global
  `__GL_SHADER_DISK_CACHE_SIZE=12000000000`), which "Clear all" counts.
  `ownDriverCache`: `shadercache/<appid>/nvidiav1` holds something. MN's
  shared cache was not full (9.8 GiB of 12 GB): never claim it evicts.
  `GC_DEMO=games,shaders,sep` / `,separate`.


- Game start shown (MN, 2026-12-30: "weiß ich nicht ob die app was gemacht
  hat"): `Games.launch` sets `starting` and emits `launching(id, name,
  launcher, what)`; the card's button says STARTING with a running gold line
  (50 ms timer, only then and only while GAMES shows; a click stops waiting,
  not the launcher), and `qml/StartNote.qml` says it in a line under the bar
  (own surface, never takes clicks): asked, waiting, runs, or after two
  minutes not started. `detected` clears `starting` after `running` is set:
  the note tells "it runs" from "given up" by that. On X11 the click-through
  mask also clips the drawing, so the note (like `HubHint`) is invisible
  under Xvfb; it shows on Wayland.
- Update hint (MN, 2026-12-30, C + D): `src/game_updates.rs` reads
  `StateFlags`, `LastUpdated` and the byte counts from Steam's appmanifests.
  Badge on the cover (UPDATE x GB, LOADING n %, UPDATED, CLEAR SHADERS) and a
  line above the list (14 days, × hides it: `games.updates_hidden`). Read
  again every 20 s, 2 s while an update waits; only while GAMES shows and no
  game runs. An update Steam itself has not noticed yet cannot be seen.
  PLAY on a game with its own shader store and a waiting update asks first:
  Steam has no known address that loads an update without starting the game,
  so `steam://open/downloads` (from Steam's own client files, undocumented)
  opens its downloads page, where the person presses the update button. When
  it is in: CLEAR SHADERS leads to the LAUNCH tab, after clearing PLAY and
  BACK TO GAMES. `GC_DEMO=games,updates|updateloading|updated[,ask]`,
  `games,starting`.
  A Steam game counts as played once it runs, not on PLAY; Steam's own
  `LastPlayed` in the manifest counts too. If `shadercache/<appid>` is
  itself a link, clearing removes the link and leaves what it points to
  (never followed, on purpose).
- CLEAR SHADERS stays (MN, 2026-12-30): `game_updates::json` "shaders" no
  longer needs "fresh": updated after the last clear and played at all,
  for games where `game_updates::shader_hint` is on (settings
  `games.shader_hint[id]`, unset = on for PoE 1/2's own store). The check
  "After an update, show CLEAR SHADERS in Games until the shaders are
  cleared" in the shader row switches it per game (`Games.setShaderHint`,
  which shows the updates again at once).
