# TV sync (MN, 2026-11-29)

MN: "ich will dass du für tv plugin allen voran youtube und twitch kanäle
listen usw bereitstellen kannst. so dass das auf meinen server kann" and a
phone version of the TV plugin that syncs too. Built as plan D of the
YouTube backend plan (project folder `youtube-backend-plan.md`): an own
small sync service, no Invidious, no downloads.

- `crates/tv-sync`: the record format and merge (lib, used by the app) and
  the server `gc-tv-sync` (feature `server`, tiny_http, 4 workers, ends on
  SIGTERM/SIGINT). Docker: `crates/tv-sync/Dockerfile`, `compose.yaml`
  (builds from the repo folder), `README.md` for Unraid.
- The shared spec with the phone project lives in
  `Xzero3007/Android-Handy-APP-Hub` `docs/tv-sync-spec.md` (PR #13 first);
  changes only by PR there, questions as issues labelled `tv-sync`.
- Records `{kind, key, data, updated, device, deleted, rev}`; last writer
  wins per record (`Record::beats`: updated, device, deleted, data text);
  tombstones kept 180 days, then `floor` rises and an older `since` gets
  `reset` (the whole set). `updated` ahead of the server's clock is set to
  the server's time. Kinds: `yt.channel`, `yt.playlist`, `yt.item`
  (`<pid>/<vid>`, `order`), `yt.watched`, `yt.hidden-channel`,
  `yt.hidden-word`, `tw.favourite`, `tw.follow`, `pref` (`yt.quick`).
  Unknown well-formed kinds pass through (the phone's own).
- App: `src/tv_sync.rs`. Server address: home network or Tailscale only
  (`ip_ok`: `jellyfin::local_ip` or 100.64.0.0/10, fd7a:115c:a1e0::/48;
  `name_ok`: local names or `*.ts.net`, all addresses checked;
  `jellyfin::parse_server_in` / `addresses_in` take the rules). curl with
  the address pinned, no proxy, no redirects, `Authorization: Bearer` on
  stdin. `tv-sync.json` (server, key, auto, follows; 0600) and
  `tv-sync-state.json` (rev, shadow = last server version of every record,
  last, follows_at) beside settings.json.
- A sync (`sync_now`, one at a time): local records from the Streams
  settings (channels incl. FreeTube's while `freetube_live`, favourites,
  hidden) and the library (playlists, items with `order` = index, quick,
  history); `changes` = differs from the shadow (`updated` = the thing's
  own time, else now, always above the shadow's) plus tombstones for own
  kinds gone here, except a watched video that only fell off a full
  history; one POST; `take_answer` fills the shadow and returns what others
  changed; `apply_streams` / `apply_library`, playlists with changed items
  rebuilt from the shadow (`rebuild_playlists`). Twitch follows: read with
  the twitch.tv token (`twitch_followed`) at most every 6 h, only when on;
  only then are missing ones tombstoned.
- QML: `TvSync` singleton (`src/tv_sync_object.rs`): `connectTo` (checks
  `/v1/me`), `disconnect`, `syncNow`, `syncSoon` (20 s, debounced),
  `setAuto`, `setFollows`, `begin` (a sleeping thread syncs every 5 min
  while auto is on; no UI timer), signal `synced(streams, library)` →
  `Streams.reloadLists()` / `Library.refresh()` (Main.qml). Library and
  Streams changes call `syncSoon`. Settings → Streams → Sync.
  `GC_DEMO=settings,tvsync`.
- Check the server: `cargo test -p tv-sync`; by hand
  `GC_TV_SYNC_DATA=<scratch> target/debug/gc-tv-sync add-device mn pc`,
  `serve`, curl with the key.

## Shared settings and profiles (MN, 2026-11-29)

- MN: "ja alles soll synchronisiert werden". `pref` records the app keeps
  (`tv_sync::PREFS`, `stream_prefs`, `apply_stream_pref`): `yt.quick`,
  `yt.hide-shorts`, `yt.hide-watched`, `yt.hide-indian`, `yt.sponsorblock`,
  `yt.languages`, `yt.trend-searches`, `tw.languages`, `tw.hide-reruns`.
  Deleted = back to the default, wrong form = no change; `yt.group-order`
  is the phone's (the app has no group order) and passes through. Not
  shared: quality, volume, player, windows, hwdec. `Streams.reloadLists`
  also sets sponsorblock, trendCustom, videoLanguages, twitchFilter.
- Twitch follows: no app can follow or unfollow (Twitch closed that API in
  2023); any device signed in to Twitch reads them and replaces the list.
- Profiles (issue Android-Handy-APP-Hub#19; MN chose the admin web page
  on the server, 2026-11-29): `devices.json` has `profiles` ({id, name,
  created}; id fixed, name shown) and `Device.admin`. Profiles only named
  by devices (older files) are listed with name = id. `/v1/me` adds `name`
  and `admin`. Admin page `/admin` (+ `/admin.js`, `/admin.css`, files in
  `crates/tv-sync/src/admin/`, CSP self only, key in sessionStorage),
  calls `/v1/admin/profiles`, `/export?profile=`, `/profile/add|rename|remove`
  (remove needs `confirm` = id, keeps `exports/<id>-<time>.json`),
  `/device/add` (key, pairing link, QR as SVG), `/device/remove`,
  `/device/admin`. A key can't remove itself, its own profile or its own
  admin right. Checked with Playwright against a local server.
