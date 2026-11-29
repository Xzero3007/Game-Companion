# gc-tv-sync

Game Companion's TV sync server. It keeps the TV plugin's lists (YouTube
channels and groups, playlists, watched videos and where they stopped,
hidden channels and words, Twitch favourites and follows) for every device
of a person: Game Companion on the PC and the phone app. It never connects
anywhere itself, so YouTube or Twitch can't block it.

The protocol and record kinds are in `src/lib.rs` and in the shared spec
(`docs/tv-sync-spec.md` in Xzero3007/Android-Handy-APP-Hub).

## On Unraid

1. Install the "Docker Compose Manager" plugin, add a stack and paste
   `compose.yaml` (it builds from this folder; data lands in
   `/mnt/user/appdata/gc-tv-sync`).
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
4. On the go: with Unraid's Tailscale (Settings → Tailscale) and the
   Tailscale app on the phone, it reaches
   `http://<unraid>.<tailnet>.ts.net:8765` or `http://100.x.y.z:8765`.
   Don't open the port on the router: the server speaks plain HTTP.

## Commands

```
gc-tv-sync serve                        answer requests (GC_TV_SYNC_ADDR, default 0.0.0.0:8765)
gc-tv-sync add-device <profile> <name> [--url <address>] [--admin]
                                        make a device key (printed once; with the
                                        address, or GC_TV_SYNC_PUBLIC_URL, a QR code)
gc-tv-sync remove-device <profile> <name>
gc-tv-sync admin <profile> <name> on|off
gc-tv-sync devices                      profiles and their devices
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
