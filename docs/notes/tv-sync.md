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

## Docker image for Unraid (MN, 2026-11-29: "wer hat denn jetzt den unraid docker gebaut")

- `.github/workflows/tv-sync-image.yml` pushes `ghcr.io/xzero3007/gc-tv-sync`
  (`beta`, `beta-<sha>` from beta; `latest`, version from main) when
  `crates/tv-sync/**` changes; the workspace's Cargo.lock is copied in.
  The package stays private (MN: "es wird nichts öffentlich gestellt"):
  Unraid `docker login ghcr.io` with a classic token, `read:packages` only,
  kept over reboots through `/boot/config/go`.
- `start.sh` is the image's `gc-tv-sync`: as root it chowns a data folder
  not owned by PUID (99) and execs the binary (`/usr/local/lib/gc-tv-sync`)
  through `setpriv`, so console commands write files the server can read.
- Unraid template `crates/tv-sync/unraid/gc-tv-sync.xml` (WebUI = /admin).
- Checked locally with Docker (proxy CA added in a scratch copy of the
  Dockerfile only): root-owned volume, PID 1 as uid 99, add-device in
  `docker exec`, /v1/me, a push, SIGTERM stop in 0.2 s; image 116 MB.
- 0.3.0 (MN, 2026-12-30, step 1 of the phone hub's security plan): template
  and compose lock the container down (`--read-only`, tmpfs `/tmp`,
  `--cap-drop=ALL` plus CHOWN, SETUID, SETGID for `start.sh`,
  `no-new-privileges`, limits). Checked locally: the server has CapEff 0,
  can write only `/data`, a root-owned and a 99:100 data folder both work.
  Actions and base images are pinned by commit and digest; build and run
  image must be the same Debian (trixie: the binary asked for GLIBC_2.39,
  which bookworm lacks). Cargo checks every library against the workspace's
  lock file, a line not covered by it stops the image build.
- MN's German guide: project folder `tv-sync/anleitung-unraid.md`.

## Phone app updates through the server (Android-Handy-APP-Hub#26)

- The phone repo went private; the server fetches `tv-latest`,
  `micik-latest`, `kartal-latest` (MN, 2026-12-07) and `gadgetbridge-latest`
  (MN, 2026-12-08) with MN's fine-grained token (`GC_TV_SYNC_GITHUB_TOKEN` or
  `..._FILE`, Contents: Read, that repo only). `apps.rs`: curl with the
  config on stdin (token never in argv or logs, `hide` strips it from
  errors), `--proto =https`, asset URLs must be that repo's
  `/releases/assets/`, the redirect only to GitHub's two download hosts and
  fetched without the token, update.json at most 64 KB, APK at most 200 MB,
  fetched only for a higher versionCode, kept as `apps/<app>/app.apk` +
  `update.json` (size, sha256). Status in memory, admin page "Phone app
  updates" with "Fetch now". `/v1/apps/<app>/update|apk` for any sync key,
  Range on the APK. Image has curl + ca-certificates for it.
- Update keys (0.3.0): `Devices.update_keys`, `who()` gives
  `Caller::Device` or `Caller::Updates`; an update key may only GET
  `/v1/apps` and `/v1/apps/<app>/update|apk`, all else is 403 (test
  `an_update_key_reads_updates_and_nothing_else`). `aufgaben` is one of the
  apps too.
- 0.3.1 (MN, 2026-12-31, "Heimnetz, Schlüssel bleibt geheim"): MN uses no
  Tailscale and no https at home, so the phone hub never sends its update
  key. `GET /v1/hello?n=<nonce>&c=1` adds a `challenge` (in memory, 60 s,
  good once); then `Authorization: Proof <challenge>.<nonce>.<proof>` with
  `update_proof` over challenge, the phone's nonce and the path. `/v1/apps`
  asked this way carries `X-Proof` (`answer_proof` over the body), so the
  list, with the APKs' checksums, can't be changed on the way. Update keys
  only; a device's key can't be used so. Bearer still works for the others.
- 0.4.0 (MN, 2027-01-01, round 5): the map files of "Wo bin ich?" under
  `/v1/maps` (folder `/karten`, read-only mount, `GC_TV_SYNC_MAPS`), for every
  key, also with a proof; `/v1/maps` carries `X-Proof`. Three file names only,
  no links. Its APK comes from the newest release of the public repo
  `wo-bin-ich-`, without the token (`numbered`, app id `wobinich`). Files go
  out with Content-Length, not chunked.
  The same fixed values are tested here and in the hub (`TuerTest`).
- Test `apps::tests::fetches_a_newer_release_once` runs the whole look
  against a local stand-in (http, `Net { https_only: false }`).

## Gadgetbridge data (MN, 2026-12-08)

- MN's own Gadgetbridge (private fork Xzero3007/Gadgetbridge-Germin-Handyapp,
  built and signed by the hub as `gadgetbridge-latest`; handover in the hub's
  `docs/gadgetbridge-handover.md`) gets updates like the other apps and
  sends its database: `PUT /v1/gadgetbridge/db`, `gadgetbridge.rs`.
- Streamed to a `.upload-*.part` file in `gadgetbridge/<profile>/` (never
  in memory, not under the state lock), SHA-256 from `X-Content-SHA256`
  checked, must start with `SQLite format 3\0`, at most 1 GB. Then under
  `ROTATE`: the old `<device>.db` is renamed to `<device>-<stamp of its
  mtime>.db`, the part to `<device>.db`, and all but 6 older ones go (7
  states in all). Admin page "Gadgetbridge data" (`/v1/admin/gadgetbridge`).
- Nothing reads the data yet; the analysis on Unraid comes later.


## Gadgetbridge's sealed package (0.5.0; MN, 2027-01-02)

- The phone's hub must not be able to read the health data. Gadgetbridge (no
  internet) seals its database to this server's public key, the hub app passes
  it on (`PUT /v1/gadgetbridge/sealed`), only this server opens it.
- HPKE, RFC 9180, from the `hpke` crate (`src/seal.rs`). `seal_test.hex` is the
  same package as in Gadgetbridge's own SealTest: change both or neither.
- `gadgetbridge.key` in the data folder is the private key. Lost or damaged it
  is never replaced in silence; a new one means a new line in Gadgetbridge.
- An update key may drop a package off only with the permission from the admin
  page (`health` = the profile in devices.json).
