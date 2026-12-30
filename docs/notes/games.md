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
