# gc-tv-sync

Game Companion's TV sync server. It keeps the TV plugin's lists (YouTube
channels and groups, playlists, watched videos and where they stopped,
hidden channels and words, Twitch favourites and follows) for every device
of a person: Game Companion on the PC and the phone app. It never talks to
YouTube or Twitch, so they can't block it.

**Phone app updates** (Android-Handy-APP-Hub#26; that repo is private):
with `GC_TV_SYNC_GITHUB_TOKEN` (or `GC_TV_SYNC_GITHUB_TOKEN_FILE`, a 0600
file) set to a fine-grained token for that repo only, "Contents: Read", the
server looks at the releases `tv-latest`, `micik-latest`, `kartal-latest`,
`gadgetbridge-latest`, `aufgaben-latest`, `hub-latest`, `ki-latest` and
`uebersetzer-latest` on
api.github.com at the start, every 30 minutes and on "Fetch now" on the
admin page. It downloads `update.json`, and the APK only when its
`versionCode` is higher (GitHub's redirect only to
objects.githubusercontent.com or release-assets.githubusercontent.com,
without the token; at most 200 MB), and keeps it in `apps/<app>/` with
its size and SHA-256. Devices ask `GET /v1/apps/<app>/update` and
`GET /v1/apps/<app>/apk` (Range allowed) with their sync key. Without a
token the server connects nowhere at all. "Wo bin ich?" (0.4.0) comes from
the newest release of its own public repo (`Xzero3007/wo-bin-ich-`, `v0.1.N`
with `wo-bin-ich-0.1.N.apk`, N is the version code), asked without the token.

**Maps** (0.4.0): the offline maps of "Wo bin ich?". Mount the packager's
`public` folder read-only as `/karten` (or set `GC_TV_SYNC_MAPS`).
`GET /v1/maps` is its `manifest.json` as it is, `GET
/v1/maps/<region>/<file>` one of `map.pmtiles`, `routing.tar` and
`search.sqlite` (Range allowed); nothing else of the folder comes out. Any
sync or update key may read them, without one nobody. Without the folder both
answer 404.

**Update keys** (0.3.0): a key that reads the phone apps' updates and nothing
else, for the phone's update hub. It may only `GET /v1/apps` (which updates
are here), `/v1/apps/<app>/update|apk` and `/v1/maps`; the sync lists, `/v1/me`, the admin
calls and the Gadgetbridge upload answer it 403 (but see the sealed
package below). Made and removed one by one
on the admin page ("Update keys") or with `add-update-key` /
`remove-update-key`; shown once, with the link
`gcupdates://add?url=…&key=…`. They are kept apart from the devices
(`update_keys` in `devices.json`), so an older server doesn't know them at all.
The hub never sends its key (0.3.1): it asks `GET /v1/hello?n=<nonce>&c=1`,
gets a `challenge` (good once, for a minute) and sends `Authorization: Proof
<challenge>.<nonce>.<proof>`, an HMAC over both and the path; `/v1/apps` and `/v1/maps` then
answer with its own proof over the list in `X-Proof`. So plain http at home is
enough: who reads along in the Wi-Fi learns no key, and can't change the list.

**Gadgetbridge data** (MN's own Gadgetbridge, built by the hub): the phone
sends its whole database with `PUT /v1/gadgetbridge/db` (any sync key;
body the SQLite file, header `X-Content-SHA256` in hex, `X-App-Version`
for the log; at most 1 GB, else 413; wrong hash or not SQLite: 400;
`204` when kept). It lands in `gadgetbridge/<profile>/<device>.db`; the 6
states before it stay as `<device>-<YYYY-MM-DD-HHMMSS>.db` (UTC), older
ones are deleted. The admin page lists each device's newest state.

**Sealed** (0.5.0; MN, 2027-01-02: the hub must not be able to read it): the
phone's Gadgetbridge has no internet and seals the database to this server's
public key with HPKE (RFC 9180; `src/seal.rs`), a new one-time key for every package; the hub app passes it on with `PUT
/v1/gadgetbridge/sealed`, as a proof over `PUT <path>|<size>|<SHA-256 of the
package>`. Only an update key that the admin page allows it for a profile may;
it lands in `gadgetbridge/<profile>/<update key's name>.db`. The private key is
`gadgetbridge.key` in the data folder, made on first use. The line for
Gadgetbridge is on the admin page.

The protocol and record kinds are in `src/lib.rs` and in the shared spec
(`docs/tv-sync-spec.md` in Xzero3007/Android-Handy-APP-Hub).

## On Unraid

The image `ghcr.io/xzero3007/gc-tv-sync` is built by the workflow
`.github/workflows/tv-sync-image.yml` (`beta` from the beta branch,
`latest` and the version from main). The package stays private (MN,
2026-11-29): Unraid logs in once with a classic token that has only
`read:packages` (`docker login ghcr.io`), and keeps the login over reboots
by copying `/root/.docker/config.json` from `/boot/config/ghcr/` in
`/boot/config/go`. The person's step-by-step guide (German) is kept in
the project folder `tv-sync/anleitung-unraid.md`.

1. Template: `unraid/gc-tv-sync.xml`. In Unraid's terminal:
   `wget -O /boot/config/plugins/dockerMan/templates-user/my-gc-tv-sync.xml https://raw.githubusercontent.com/Xzero3007/Game-Companion/beta/crates/tv-sync/unraid/gc-tv-sync.xml`,
   then Docker → Add Container → Template "gc-tv-sync" → Apply. Or
   `compose.yaml` with the Compose Manager plugin. The container runs as
   PUID:PGID (99:100); `start.sh` hands a root-owned data folder to them
   and drops root, for the server and console commands alike.
   Template and compose file lock it down (0.3.0): read-only except `/data`
   and a small `/tmp`, no Linux capabilities but the three `start.sh` needs
   (the server itself has none), no way to gain any, at most 64 processes and
   512 MB. A container made before needs the template's "Extra Parameters"
   entered by hand (Docker → gc-tv-sync → Edit, Advanced View).
2. Make the first key in the container's console, with the admin right:

   ```
   gc-tv-sync add-device mn pc --admin
   ```

   It shows once. Everything else works on the admin page:
   `http://<unraid>:8765/admin`, signed in with that key. There you add
   profiles (one per person, kept strictly apart), devices with their
   pairing QR code, give or take the admin right, rename, export and remove
   profiles (a removed profile's records stay in `exports/`).
3. Game Companion: Settings → Streams → Sync, server
   `http://<unraid>:8765`, the PC's key, Connect.
4. On the go and HTTPS: with Unraid's Tailscale and the Tailscale app on
   the phone, `tailscale serve --bg --https=8443 http://127.0.0.1:8765` in
   Unraid's terminal (MagicDNS and HTTPS certificates on in the tailnet)
   gives `https://<unraid>.<tailnet>.ts.net:8443`. Don't open the port on
   the router: the server speaks plain HTTP.

## Home check (0.2.0)

`GET /v1/hello?n=<nonce>` needs no key. The phone sends a fresh random nonce
(32 to 128 hex characters) and nothing else; the server answers
`{"proofs": [...]}`, one HMAC-SHA256 per device, keyed with the device key's
SHA-256 (hex) over `gc-tv-sync hello 1|<nonce>` (`hello_proof`). The phone
sends its key over plain http, or asks Jellyfin, only after its own proof
is among them: on any other network the key never leaves the phone.

## Commands

```
gc-tv-sync serve                        answer requests (GC_TV_SYNC_ADDR, default 0.0.0.0:8765)
gc-tv-sync add-device <profile> <name> [--url <address>] [--admin]
                                        make a device key (printed once; with the
                                        address, or GC_TV_SYNC_PUBLIC_URL, a QR code)
gc-tv-sync remove-device <profile> <name>
gc-tv-sync admin <profile> <name> on|off
gc-tv-sync devices                      profiles and their devices, update keys
gc-tv-sync add-update-key <name>        a key for app updates only (printed once)
gc-tv-sync remove-update-key <name>
gc-tv-sync add-profile <profile> [<display name>]
gc-tv-sync rename-profile <profile> <display name>
gc-tv-sync remove-profile <profile> --yes   (records kept in exports/ first)
gc-tv-sync export <profile>             all records as JSON (a backup)
```

The admin page (`/admin`) does the same in a browser. It loads nothing from
elsewhere (strict Content-Security-Policy), keeps the key for the tab only
and talks to `/v1/admin/...`, which only keys with the admin right may use.
A key can't remove itself, take its own admin right or remove its own
profile there.

`GC_TV_SYNC_DATA` (default `./data`, `/data` in the container) holds
`devices.json` (profiles, devices, key hashes only), `exports/` and `profiles/<profile>.json`, written
whole or not at all. `GC_TV_SYNC_CORS=<origin>` lets a web app in a
browser call it.

## Build by hand

```
cargo build --release -p tv-sync --features server
```
