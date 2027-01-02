//! `gc-tv-sync`: the server that keeps Game Companion's TV lists for every
//! device (see the crate's documentation and `docs/tv-sync.md`).
//!
//! It answers plain HTTP: run it in the home network or reach it through
//! Tailscale/WireGuard, or put a reverse proxy with TLS in front. It connects
//! nowhere itself, except GitHub's API for the phone apps' updates when
//! `GC_TV_SYNC_GITHUB_TOKEN` is set (`apps.rs`).
//!
//! ```text
//! gc-tv-sync serve                       answer requests (GC_TV_SYNC_ADDR, default 0.0.0.0:8765)
//! gc-tv-sync add-device <profile> <name> [--url <address>] [--admin]
//!                                        make a key for a device (printed once; with the
//!                                        address, or GC_TV_SYNC_PUBLIC_URL, also a QR code)
//! gc-tv-sync remove-device <profile> <name>
//! gc-tv-sync add-update-key <name>       make a key that reads the phone apps' updates
//!                                        and nothing else (the phone hub's)
//! gc-tv-sync remove-update-key <name>
//! gc-tv-sync admin <profile> <name> on|off   a device's key may use the admin page, or not
//! gc-tv-sync devices                     list profiles and devices
//! gc-tv-sync add-profile <profile> [<display name>]
//! gc-tv-sync rename-profile <profile> <display name>
//! gc-tv-sync remove-profile <profile> --yes   (its export is kept in exports/ first)
//! gc-tv-sync export <profile>            print a profile's records (a backup)
//! ```
//!
//! The admin page (`/admin`, the same address) does the profile and device
//! parts in a browser, signed in with a key that has the admin right.
//!
//! Everything lives in `GC_TV_SYNC_DATA` (default `./data`): `devices.json`
//! (profiles, device names and their keys' SHA-256), `profiles/<profile>.json`
//! `exports/` (a removed profile's records) and `gadgetbridge/<profile>/`
//! (the Gadgetbridge databases phones send, `gadgetbridge.rs`), and
//! `gadgetbridge.key`, which opens the sealed ones (`seal.rs`).

mod apps;
mod gadgetbridge;
mod seal;

use std::collections::HashMap;
use std::fs;
use std::io::{Read, Write};
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};

use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use tiny_http::{Header, Method, Request, Response, Server};
use tv_sync::{answer_proof, device_ok, hello_proof, key_hash, nonce_ok, profile_ok, same, update_proof, Push, Store, PROTOCOL};

/// A push body at most this big.
const MAX_BODY: u64 = 16 * 1024 * 1024;
/// Threads answering requests.
const WORKERS: usize = 6;

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
#[serde(default)]
struct Device {
    profile: String,
    name: String,
    key_sha256: String,
    /// Unix seconds.
    added: u64,
    /// May manage profiles and devices (the admin page).
    admin: bool,
}

/// A person's lists: `id` names its file and never changes; `name` is
/// what the apps show.
#[derive(Debug, Clone, Default, Serialize, Deserialize)]
#[serde(default)]
struct Profile {
    id: String,
    name: String,
    /// Unix seconds.
    created: u64,
}

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
#[serde(default)]
struct Devices {
    profiles: Vec<Profile>,
    devices: Vec<Device>,
    /// Keys that read the phone apps' updates and the maps, nothing else. A list of
    /// their own, not a mark on a device: a server from before it then knows
    /// no such key, instead of taking it for a full one.
    update_keys: Vec<UpdateKey>,
}

/// A key for the apps' updates only (the phone hub's): no profile, no lists.
#[derive(Debug, Clone, Default, Serialize, Deserialize)]
#[serde(default)]
struct UpdateKey {
    name: String,
    key_sha256: String,
    /// Unix seconds.
    added: u64,
    /// The profile whose sealed health data this key may drop off here
    /// (seal.rs); empty: none. Off until an admin allows it. It can read none back.
    #[serde(skip_serializing_if = "String::is_empty")]
    health: String,
}

/// What a request's key may do.
enum Caller {
    Device(Device),
    Updates(UpdateKey),
}

/// A profile's display name: one line, at most 60 characters.
fn display_name_ok(name: &str) -> bool {
    let n = name.trim();
    !n.is_empty() && n.chars().count() <= 60 && !n.chars().any(char::is_control)
}

impl Devices {
    /// Every profile: the ones made by name, and those only devices name
    /// (made before profiles had names), sorted by id.
    fn all_profiles(&self) -> Vec<Profile> {
        let mut out = self.profiles.clone();
        for d in &self.devices {
            if !out.iter().any(|p| p.id == d.profile) {
                out.push(Profile { id: d.profile.clone(), name: d.profile.clone(), created: d.added });
            }
        }
        out.sort_by(|a, b| a.id.cmp(&b.id));
        out
    }

    fn profile(&self, id: &str) -> Option<Profile> {
        self.all_profiles().into_iter().find(|p| p.id == id)
    }

    fn add_profile(&mut self, id: &str, name: &str, now: u64) -> Result<(), String> {
        if !profile_ok(id) {
            return Err("a profile id is 1 to 40 of a-z 0-9 _ -".into());
        }
        let name = if name.trim().is_empty() { id } else { name.trim() };
        if !display_name_ok(name) {
            return Err("a display name is one line of at most 60 characters".into());
        }
        if self.profile(id).is_some() {
            return Err(format!("there is a profile {id:?} already"));
        }
        self.profiles.push(Profile { id: id.into(), name: name.into(), created: now });
        Ok(())
    }

    fn rename_profile(&mut self, id: &str, name: &str) -> Result<(), String> {
        if !display_name_ok(name) {
            return Err("a display name is one line of at most 60 characters".into());
        }
        let Some(mut p) = self.profile(id) else { return Err("no such profile".into()) };
        p.name = name.trim().into();
        self.profiles.retain(|x| x.id != id);
        self.profiles.push(p);
        Ok(())
    }

    /// Takes the profile and its devices out (its records are the caller's).
    fn remove_profile(&mut self, id: &str) -> Result<(), String> {
        if self.profile(id).is_none() {
            return Err("no such profile".into());
        }
        self.profiles.retain(|p| p.id != id);
        self.devices.retain(|d| d.profile != id);
        Ok(())
    }

    /// A new device and its key (shown once). The profile is made if it is new.
    fn add_device(&mut self, profile: &str, name: &str, admin: bool, now: u64) -> Result<String, String> {
        if !profile_ok(profile) {
            return Err("a profile id is 1 to 40 of a-z 0-9 _ -".into());
        }
        if !device_ok(name) {
            return Err("a device name is 1 to 64 letters, digits, . - _ or spaces".into());
        }
        if self.devices.iter().any(|x| x.profile == profile && x.name == name) {
            return Err(format!("{profile} already has a device {name:?}: remove it first"));
        }
        if self.profile(profile).is_none() {
            self.add_profile(profile, "", now)?;
        }
        let key = new_key().map_err(|e| e.to_string())?;
        self.devices.push(Device { profile: profile.into(), name: name.into(), key_sha256: key_hash(&key), added: now, admin });
        Ok(key)
    }

    fn remove_device(&mut self, profile: &str, name: &str) -> Result<(), String> {
        let before = self.devices.len();
        self.devices.retain(|x| !(x.profile == profile && x.name == name));
        if self.devices.len() == before {
            return Err("no such device".into());
        }
        Ok(())
    }

    /// A new key for updates only (shown once).
    fn add_update_key(&mut self, name: &str, now: u64) -> Result<String, String> {
        if !device_ok(name) {
            return Err("a name is 1 to 64 letters, digits, . - _ or spaces".into());
        }
        if self.update_keys.iter().any(|x| x.name == name) {
            return Err(format!("there is an update key {name:?} already: remove it first"));
        }
        let key = new_key().map_err(|e| e.to_string())?;
        self.update_keys.push(UpdateKey { name: name.into(), key_sha256: key_hash(&key), added: now, health: String::new() });
        Ok(key)
    }

    /// Lets an update key drop off `profile`'s sealed health data (empty: no longer).
    fn set_health(&mut self, name: &str, profile: &str) -> Result<(), String> {
        if !profile.is_empty() && self.profile(profile).is_none() {
            return Err("no such profile".into());
        }
        let k = self.update_keys.iter_mut().find(|x| x.name == name).ok_or("no such update key")?;
        k.health = profile.into();
        Ok(())
    }

    fn remove_update_key(&mut self, name: &str) -> Result<(), String> {
        let before = self.update_keys.len();
        self.update_keys.retain(|x| x.name != name);
        if self.update_keys.len() == before {
            return Err("no such update key".into());
        }
        Ok(())
    }

    fn set_admin(&mut self, profile: &str, name: &str, on: bool) -> Result<(), String> {
        let d = self.devices.iter_mut().find(|x| x.profile == profile && x.name == name).ok_or("no such device")?;
        d.admin = on;
        Ok(())
    }
}

fn now_ms() -> i64 {
    SystemTime::now().duration_since(UNIX_EPOCH).map(|d| d.as_millis() as i64).unwrap_or(0)
}

fn data_dir() -> PathBuf {
    std::env::var_os("GC_TV_SYNC_DATA").map(PathBuf::from).unwrap_or_else(|| PathBuf::from("data"))
}

/// Writes a file whole or not at all (a temporary file renamed over it),
/// readable by its owner only.
fn write_atomic(path: &Path, bytes: &[u8]) -> std::io::Result<()> {
    use std::os::unix::fs::OpenOptionsExt;
    if let Some(dir) = path.parent() {
        fs::create_dir_all(dir)?;
    }
    let tmp = path.with_extension("tmp");
    {
        let mut f = fs::OpenOptions::new().write(true).create(true).truncate(true).mode(0o600).open(&tmp)?;
        f.write_all(bytes)?;
        f.sync_all()?;
    }
    fs::rename(&tmp, path)
}

fn read_devices(dir: &Path) -> Devices {
    fs::read(dir.join("devices.json")).ok().and_then(|b| serde_json::from_slice(&b).ok()).unwrap_or_default()
}

fn save_devices(dir: &Path, d: &Devices) -> std::io::Result<()> {
    write_atomic(&dir.join("devices.json"), serde_json::to_string_pretty(d).unwrap_or_default().as_bytes())
}

fn profile_path(dir: &Path, profile: &str) -> PathBuf {
    dir.join("profiles").join(format!("{profile}.json"))
}

fn load_store(dir: &Path, profile: &str) -> Store {
    fs::read(profile_path(dir, profile)).ok().and_then(|b| serde_json::from_slice(&b).ok()).unwrap_or_default()
}

/// A new device key: 32 random bytes, hex.
fn new_key() -> std::io::Result<String> {
    let mut b = [0u8; 32];
    fs::File::open("/dev/urandom")?.read_exact(&mut b)?;
    Ok(b.iter().map(|x| format!("{x:02x}")).collect())
}

/// What the server holds while it runs: each profile's records, loaded
/// when first asked.
struct State {
    dir: PathBuf,
    stores: HashMap<String, Store>,
    purged: HashMap<String, Instant>,
}

impl State {
    fn store(&mut self, profile: &str) -> &mut Store {
        if !self.stores.contains_key(profile) {
            let s = load_store(&self.dir, profile);
            self.stores.insert(profile.to_string(), s);
        }
        let due = self.purged.get(profile).is_none_or(|t| t.elapsed() > Duration::from_secs(24 * 3600));
        let store = self.stores.get_mut(profile).expect("just loaded");
        if due {
            if store.purge(now_ms()) > 0 {
                let _ = write_atomic(&profile_path(&self.dir, profile), serde_json::to_string(store).unwrap_or_default().as_bytes());
            }
            self.purged.insert(profile.to_string(), Instant::now());
        }
        store
    }

    fn save(&self, profile: &str) -> std::io::Result<()> {
        match self.stores.get(profile) {
            Some(s) => write_atomic(&profile_path(&self.dir, profile), serde_json::to_string(s).unwrap_or_default().as_bytes()),
            None => Ok(()),
        }
    }
}

fn header(name: &str, value: &str) -> Header {
    Header::from_bytes(name.as_bytes(), value.as_bytes()).expect("a valid header")
}

fn answer(req: Request, status: u16, body: &Value, cors: &Option<String>) {
    let mut r = Response::from_string(body.to_string())
        .with_status_code(status)
        .with_header(header("Content-Type", "application/json"))
        .with_header(header("Cache-Control", "no-store"));
    if let Some(origin) = cors {
        r = r.with_header(header("Access-Control-Allow-Origin", origin));
    }
    let _ = req.respond(r);
}

fn error(req: Request, status: u16, why: &str, cors: &Option<String>) {
    answer(req, status, &json!({ "error": why }), cors);
}

/// Challenges handed out with a hello and not used yet: good once, for a minute.
static CHALLENGES: Mutex<Vec<(String, Instant)>> = Mutex::new(Vec::new());
const CHALLENGE_LIFE: Duration = Duration::from_secs(60);
const MAX_CHALLENGES: usize = 256;

fn new_challenge() -> std::io::Result<String> {
    let c = new_key()?;
    let mut all = CHALLENGES.lock().unwrap_or_else(|e| e.into_inner());
    all.retain(|(_, t)| t.elapsed() < CHALLENGE_LIFE);
    if all.len() >= MAX_CHALLENGES {
        all.remove(0);
    }
    all.push((c.clone(), Instant::now()));
    Ok(c)
}

/// Takes a challenge out: whether it was one of ours, and still good.
fn use_challenge(c: &str) -> bool {
    let mut all = CHALLENGES.lock().unwrap_or_else(|e| e.into_inner());
    all.retain(|(_, t)| t.elapsed() < CHALLENGE_LIFE);
    match all.iter().position(|(x, _)| same(x, c)) {
        Some(i) => {
            all.remove(i);
            true
        }
        None => false,
    }
}

/// `Authorization: Proof <challenge>.<nonce>.<proof>`, taken apart.
fn proof_of(req: &Request) -> Option<[String; 3]> {
    let auth = req.headers().iter().find(|h| h.field.equiv("Authorization"))?.value.as_str().to_string();
    let parts: Vec<String> = auth.strip_prefix("Proof ")?.trim().split('.').map(str::to_string).collect();
    parts.try_into().ok().filter(|p: &[String; 3]| p.iter().all(|x| nonce_ok(x)))
}

/// Whose key a request carries: a device's, or one for updates only. An update key may come
/// as a proof instead of the key itself (the hub's way: the home network is plain http).
fn who(req: &Request, path: &str, dir: &Path) -> Option<Caller> {
    if let Some([challenge, nonce, proof]) = proof_of(req) {
        if !use_challenge(&challenge) {
            return None;
        }
        return read_devices(dir).update_keys.into_iter().find(|k| same(&update_proof(&k.key_sha256, &challenge, &nonce, path), &proof)).map(Caller::Updates);
    }
    let auth = req.headers().iter().find(|h| h.field.equiv("Authorization"))?.value.as_str().to_string();
    let key = auth.strip_prefix("Bearer ")?.trim();
    if key.is_empty() || key.len() > 200 {
        return None;
    }
    let hash = key_hash(key);
    let all = read_devices(dir);
    if let Some(d) = all.devices.into_iter().find(|d| same(&d.key_sha256, &hash)) {
        return Some(Caller::Device(d));
    }
    all.update_keys.into_iter().find(|k| same(&k.key_sha256, &hash)).map(Caller::Updates)
}

/// Keeps a profile's records in `exports/` (before it is removed); the file's name.
fn keep_export(dir: &Path, id: &str, store: &Store) -> Result<String, String> {
    let name = format!("{id}-{}.json", now_ms() / 1000);
    let body = serde_json::to_string_pretty(&store.pull(0)).map_err(|e| e.to_string())?;
    write_atomic(&dir.join("exports").join(&name), body.as_bytes()).map_err(|e| format!("could not keep the export: {e}"))?;
    Ok(name)
}

fn query_value<'a>(url: &'a str, name: &str) -> Option<&'a str> {
    url.split_once('?')?.1.split('&').find_map(|p| p.strip_prefix(name)?.strip_prefix('='))
}

fn handle(mut req: Request, state: &Mutex<State>, dir: &Path, cors: &Option<String>) {
    let url = req.url().to_string();
    let path = url.split('?').next().unwrap_or("").to_string();
    let method = req.method().clone();
    if method == Method::Options && cors.is_some() {
        let r = Response::empty(204)
            .with_header(header("Access-Control-Allow-Origin", cors.as_deref().unwrap_or("")))
            .with_header(header("Access-Control-Allow-Methods", "GET, POST, OPTIONS"))
            .with_header(header("Access-Control-Allow-Headers", "Authorization, Content-Type"))
            .with_header(header("Access-Control-Max-Age", "86400"));
        let _ = req.respond(r);
        return;
    }
    if path == "/v1/info" && method == Method::Get {
        return answer(req, 200, &json!({ "service": "game-companion-tv-sync", "protocol": PROTOCOL, "version": env!("CARGO_PKG_VERSION") }), cors);
    }
    // The phone's home check: a fresh nonce in, one proof per device key out (see hello_proof).
    // Needs no key, so it says nothing to anyone who doesn't hold one.
    if path == "/v1/hello" && method == Method::Get {
        let Some(n) = query_value(&url, "n").filter(|n| nonce_ok(n)) else {
            return error(req, 400, "bad nonce", cors);
        };
        let mut proofs: Vec<String> = {
            let all = read_devices(dir);
            all.devices.iter().map(|d| &d.key_sha256).chain(all.update_keys.iter().map(|k| &k.key_sha256)).map(|k| hello_proof(k, n)).collect()
        };
        proofs.sort();
        let mut body = json!({ "service": "game-companion-tv-sync", "proofs": proofs });
        // The hub asks for a challenge to answer with its update key's proof.
        if query_value(&url, "c") == Some("1") {
            match new_challenge() {
                Ok(c) => body["challenge"] = json!(c),
                Err(_) => return error(req, 500, "no randomness", cors),
            }
        }
        return answer(req, 200, &body, cors);
    }
    if method == Method::Get {
        if let Some((body, kind)) = admin_file(&path) {
            let r = Response::from_string(body)
                .with_header(header("Content-Type", kind))
                .with_header(header("Cache-Control", "no-store"))
                .with_header(header("Content-Security-Policy", "default-src 'none'; script-src 'self'; style-src 'self'; img-src 'self' data:; connect-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'"))
                .with_header(header("X-Content-Type-Options", "nosniff"))
                .with_header(header("Referrer-Policy", "no-referrer"));
            let _ = req.respond(r);
            return;
        }
    }
    if !path.starts_with("/v1/") {
        return error(req, 404, "not found", cors);
    }
    // The proof for a sealed package covers its size and hash too, so nobody in the Wi-Fi can swap it.
    let sealed = method == Method::Put && path == SEALED;
    let scope = if sealed { format!("PUT {SEALED}|{}|{}", req.body_length().unwrap_or(0), header_value(&req, "X-Content-SHA256")) } else { path.clone() };
    let Some(caller) = who(&req, &scope, dir) else {
        // A wrong key waits a little: guessing keys takes for ever.
        std::thread::sleep(Duration::from_millis(400));
        return error(req, 401, "unknown device key", cors);
    };
    // The apps' updates: for every key, and all an update key may ask for.
    if method == Method::Get && (path == "/v1/apps" || path.starts_with("/v1/apps/")) {
        return app_updates(req, &path, dir, &caller, cors);
    }
    // The map files of "Wo bin ich?" (MN, 2027-01-01): for the same keys, and only read.
    if method == Method::Get && (path == "/v1/maps" || path.starts_with("/v1/maps/")) {
        return map_files(req, &path, &maps_dir(), &caller, cors);
    }
    if sealed {
        return take_sealed(req, dir, &caller, cors);
    }
    let device = match caller {
        Caller::Device(d) => d,
        Caller::Updates(k) => {
            println!("update key {}: refused {method} {path:?}", k.name);
            return error(req, 403, "this key may only read app updates and maps", cors);
        }
    };
    match (method, path.as_str()) {
        (Method::Get, "/v1/sync") => {
            let since = query_value(&url, "since").and_then(|s| s.parse::<u64>().ok()).unwrap_or(0);
            let mut st = state.lock().unwrap_or_else(|e| e.into_inner());
            let a = st.store(&device.profile).pull(since);
            answer(req, 200, &serde_json::to_value(a).unwrap_or(Value::Null), cors);
        }
        (Method::Post, "/v1/sync") => {
            if req.body_length().is_some_and(|n| n as u64 > MAX_BODY) {
                return error(req, 413, "the push is too big", cors);
            }
            let mut body = Vec::new();
            if req.as_reader().take(MAX_BODY + 1).read_to_end(&mut body).is_err() || body.len() as u64 > MAX_BODY {
                return error(req, 413, "the push is too big", cors);
            }
            let push: Push = match serde_json::from_slice(&body) {
                Ok(p) => p,
                Err(e) => return error(req, 400, &format!("not a push: {e}"), cors),
            };
            if push.protocol != 0 && push.protocol != PROTOCOL {
                return error(req, 409, &format!("this server speaks protocol {PROTOCOL}"), cors);
            }
            let mut st = state.lock().unwrap_or_else(|e| e.into_inner());
            let before = st.store(&device.profile).rev;
            let a = st.store(&device.profile).push(&push, &device.name, now_ms());
            if a.rev != before {
                if let Err(e) = st.save(&device.profile) {
                    eprintln!("could not save {}: {e}", device.profile);
                    st.stores.remove(&device.profile);
                    return error(req, 500, "the server could not save the changes", cors);
                }
            }
            let accepted = push.changes.len() - a.refused.len() - a.rejected.len();
            println!("{} / {}: {} changes in, {} kept, {} out, rev {}", device.profile, device.name, push.changes.len(), accepted, a.changes.len(), a.rev);
            answer(req, 200, &serde_json::to_value(a).unwrap_or(Value::Null), cors);
        }
        (Method::Get, "/v1/me") => {
            let name = read_devices(dir).profile(&device.profile).map(|p| p.name).unwrap_or_else(|| device.profile.clone());
            let mut st = state.lock().unwrap_or_else(|e| e.into_inner());
            let s = st.store(&device.profile);
            let (records, tombstones) = s.counts();
            answer(req, 200, &json!({ "profile": device.profile, "name": name, "device": device.name, "admin": device.admin, "rev": s.rev, "records": records, "tombstones": tombstones }), cors);
        }
        // MN's Gadgetbridge sends its database (gadgetbridge.rs); any profile may.
        (Method::Put, "/v1/gadgetbridge/db") => {
            if req.body_length().is_some_and(|n| n as u64 > gadgetbridge::MAX_DB) {
                return error(req, 413, "the database is over 1 GB", cors);
            }
            let sha = header_value(&req, "X-Content-SHA256");
            let version = req.headers().iter().find(|h| h.field.equiv("X-App-Version")).map(|h| h.value.as_str().chars().filter(char::is_ascii_digit).take(12).collect::<String>()).unwrap_or_default();
            let now = (now_ms() / 1000) as u64;
            match gadgetbridge::receive(dir, &device.profile, &device.name, req.as_reader(), &sha, now) {
                Ok(size) => {
                    println!("{} / {}: Gadgetbridge database kept ({size} bytes, app {version})", device.profile, device.name);
                    let _ = req.respond(Response::empty(204));
                }
                Err((status, why)) => {
                    println!("{} / {}: Gadgetbridge database refused: {why}", device.profile, device.name);
                    error(req, status, &why, cors)
                }
            }
        }
        (m, p) if p.starts_with("/v1/admin/") => {
            if !device.admin {
                return error(req, 403, "this key may not manage profiles", cors);
            }
            let body = if m == Method::Post {
                let mut b = Vec::new();
                if req.as_reader().take(64 * 1024 + 1).read_to_end(&mut b).is_err() || b.len() > 64 * 1024 {
                    return error(req, 413, "too big", cors);
                }
                match serde_json::from_slice::<Value>(&b) {
                    Ok(v) if v.is_object() => v,
                    _ => return error(req, 400, "not JSON", cors),
                }
            } else {
                Value::Null
            };
            let mut st = state.lock().unwrap_or_else(|e| e.into_inner());
            match admin(&mut st, &device, &m, p, &url, &body) {
                Ok(v) => answer(req, 200, &v, cors),
                Err((status, why)) => error(req, status, &why, cors),
            }
        }
        (Method::Get, "/v1/export") => {
            let mut st = state.lock().unwrap_or_else(|e| e.into_inner());
            let s = st.store(&device.profile);
            answer(req, 200, &serde_json::to_value(s.pull(0)).unwrap_or(Value::Null), cors);
        }
        _ => error(req, 404, "not found", cors),
    }
}

/// Where the hub drops off Gadgetbridge's sealed package.
const SEALED: &str = "/v1/gadgetbridge/sealed";

fn header_value(req: &Request, name: &'static str) -> String {
    req.headers().iter().find(|h| h.field.equiv(name)).map(|h| h.value.as_str().trim().to_string()).unwrap_or_default()
}

/// `PUT /v1/gadgetbridge/sealed`: only an update key that an admin allowed it, and only with a
/// proof. The answer carries the server's own proof, so the phone knows it really is kept.
fn take_sealed(mut req: Request, dir: &Path, caller: &Caller, cors: &Option<String>) {
    let k = match caller {
        Caller::Updates(k) if !k.health.is_empty() && proof_of(&req).is_some() => k,
        _ => return error(req, 403, "this key may not drop off health data", cors),
    };
    // The package is a little bigger than what is in it.
    if req.body_length().is_none_or(|n| n as u64 > gadgetbridge::MAX_DB + 1024 * 1024) {
        return error(req, 413, "the package is too big", cors);
    }
    let sha = header_value(&req, "X-Content-SHA256");
    match gadgetbridge::receive_sealed(dir, &k.health, &k.name, req.as_reader(), &sha, (now_ms() / 1000) as u64) {
        Ok(size) => {
            println!("{} / {}: sealed Gadgetbridge database kept ({size} bytes)", k.health, k.name);
            proven(req, caller, json!({ "kept": sha }).to_string().into_bytes(), cors)
        }
        Err((status, why)) => {
            println!("{} / {}: sealed Gadgetbridge database refused: {why}", k.health, k.name);
            error(req, status, &why, cors)
        }
    }
}

/// `GET /v1/apps` (every update held), `/v1/apps/<app>/update` and `/apk`.
fn app_updates(req: Request, path: &str, dir: &Path, caller: &Caller, cors: &Option<String>) {
    if path == "/v1/apps" {
        let list: Vec<Value> = apps::APPS.iter().filter_map(|(app, _, _)| apps::stored(dir, app)).map(|s| s.answer()).collect();
        let body = json!({ "apps": list });
        return proven(req, caller, body.to_string().into_bytes(), cors);
    }
    let mut parts = path.trim_start_matches("/v1/apps/").split('/');
    let (Some(app), Some(what), None) = (parts.next(), parts.next(), parts.next()) else {
        return error(req, 404, "not found", cors);
    };
    if apps::known(app).is_none() {
        return error(req, 404, "unknown app", cors);
    }
    let Some(s) = apps::stored(dir, app) else {
        return error(req, 404, "no update fetched for this app yet", cors);
    };
    match what {
        "update" => answer(req, 200, &s.answer(), cors),
        "apk" => send_file(req, &apps::apk_path(dir, app), "application/vnd.android.package-archive", "no update fetched for this app yet", cors),
        _ => error(req, 404, "not found", cors),
    }
}

/// A JSON list. Asked with a proof, it comes with one too (the files' checksums are in it).
fn proven(req: Request, caller: &Caller, text: Vec<u8>, cors: &Option<String>) {
    let mut headers = vec![header("Content-Type", "application/json"), header("Cache-Control", "no-store")];
    if let (Some([challenge, nonce, _]), Caller::Updates(k)) = (proof_of(&req), caller) {
        headers.push(header("X-Proof", &answer_proof(&k.key_sha256, &challenge, &nonce, &text)));
    } else if let Some(origin) = cors {
        headers.push(header("Access-Control-Allow-Origin", origin));
    }
    let n = text.len();
    let _ = req.respond(Response::new(tiny_http::StatusCode(200), headers, std::io::Cursor::new(text), Some(n), None).with_chunked_threshold(usize::MAX));
}

/// Where the packager of "Wo bin ich?" publishes its files, mounted read-only.
fn maps_dir() -> PathBuf {
    std::env::var_os("GC_TV_SYNC_MAPS").filter(|v| !v.is_empty()).map(PathBuf::from).unwrap_or_else(|| "/karten".into())
}

const MAP_FILES: [&str; 3] = ["map.pmtiles", "routing.tar", "search.sqlite"];
/// The list at most this big.
const MAX_MAP_LIST: u64 = 1024 * 1024;

fn map_list(maps: &Path) -> Option<Vec<u8>> {
    let mut text = Vec::new();
    fs::File::open(maps.join("manifest.json")).ok()?.take(MAX_MAP_LIST + 1).read_to_end(&mut text).ok()?;
    (text.len() as u64 <= MAX_MAP_LIST).then_some(text)
}

/// How many regions the list has, for the admin page; none = no map folder.
fn map_regions(maps: &Path) -> Option<usize> {
    serde_json::from_slice::<Value>(&map_list(maps)?).ok()?.get("regions")?.as_object().map(|r| r.len())
}

/// `GET /v1/maps` (manifest.json as it is) and `/v1/maps/<region>/<file>`: three file names, nothing else of the folder.
fn map_files(req: Request, path: &str, maps: &Path, caller: &Caller, cors: &Option<String>) {
    if path == "/v1/maps" {
        return match map_list(maps) {
            Some(text) => proven(req, caller, text, cors),
            None => error(req, 404, "this server has no maps", cors),
        };
    }
    let Some((region, file)) = path.trim_start_matches("/v1/maps/").split_once('/') else {
        return error(req, 404, "not found", cors);
    };
    let region_ok = (1..=40).contains(&region.len()) && region.bytes().all(|b| b.is_ascii_lowercase() || b.is_ascii_digit() || b == b'-' || b == b'_');
    if !region_ok || !MAP_FILES.contains(&file) {
        return error(req, 404, "not found", cors);
    }
    send_file(req, &maps.join(region).join(file), "application/octet-stream", "this server has no such map", cors)
}

/// Sends a file, whole or the asked range.
fn send_file(req: Request, path: &Path, kind: &str, missing: &str, cors: &Option<String>) {
    // A regular file only: no folder, and no link out of the folder it lies in.
    if !fs::symlink_metadata(path).is_ok_and(|m| m.is_file()) {
        return error(req, 404, missing, cors);
    }
    let Ok(mut f) = fs::File::open(path) else { return error(req, 404, missing, cors) };
    let len = f.metadata().map(|m| m.len()).unwrap_or(0);
    let asked = req.headers().iter().find(|h| h.field.equiv("Range")).map(|h| h.value.as_str().to_string());
    let mut headers = vec![
        header("Content-Type", kind),
        header("Accept-Ranges", "bytes"),
        header("Cache-Control", "no-store"),
    ];
    if let Some(origin) = cors {
        headers.push(header("Access-Control-Allow-Origin", origin));
    }
    let (status, start, count) = match asked {
        Some(r) => match apps::range(&r, len) {
            Some((a, b)) => {
                headers.push(header("Content-Range", &format!("bytes {a}-{b}/{len}")));
                (206, a, b - a + 1)
            }
            None => {
                let _ = req.respond(Response::empty(416).with_header(header("Content-Range", &format!("bytes */{len}"))));
                return;
            }
        },
        None => (200, 0, len),
    };
    use std::io::{Seek, SeekFrom};
    if f.seek(SeekFrom::Start(start)).is_err() {
        return error(req, 500, "could not read the file", cors);
    }
    let body = f.take(count);
    let _ = req.respond(Response::new(tiny_http::StatusCode(status), headers, body, Some(count as usize), None).with_chunked_threshold(usize::MAX));
}

/// The admin page's files.
fn admin_file(path: &str) -> Option<(&'static str, &'static str)> {
    match path {
        "/admin" | "/admin/" => Some((include_str!("admin/index.html"), "text/html; charset=utf-8")),
        "/admin.js" => Some((include_str!("admin/admin.js"), "text/javascript; charset=utf-8")),
        "/admin.css" => Some((include_str!("admin/admin.css"), "text/css; charset=utf-8")),
        _ => None,
    }
}

fn field<'a>(body: &'a Value, name: &str) -> &'a str {
    body.get(name).and_then(Value::as_str).unwrap_or("")
}

/// The address a new key's link names: the admin page's, else the set one.
fn asked_address(body: &Value) -> String {
    let address = field(body, "url").trim();
    if address.starts_with("http://") || address.starts_with("https://") {
        address.to_string()
    } else {
        std::env::var("GC_TV_SYNC_PUBLIC_URL").unwrap_or_default()
    }
}

/// A QR code of `text` as an SVG picture.
fn qr_svg(text: &str) -> String {
    use qrcode::render::svg;
    match qrcode::QrCode::new(text.as_bytes()) {
        Ok(code) => code.render::<svg::Color>().min_dimensions(240, 240).quiet_zone(true).build(),
        Err(_) => String::new(),
    }
}

/// The admin page's calls (`me` has the admin right). Changes to
/// `devices.json` happen under the state's lock.
fn admin(st: &mut State, me: &Device, method: &Method, path: &str, url: &str, body: &Value) -> Result<Value, (u16, String)> {
    let dir = st.dir.clone();
    let bad = |e: String| (400u16, e);
    let save = |d: &Devices| save_devices(&dir, d).map_err(|e| (500u16, format!("could not save: {e}")));
    let now = (now_ms() / 1000) as u64;
    let mut d = read_devices(&dir);
    match (method, path) {
        (Method::Get, "/v1/admin/profiles") => {
            let mut list = Vec::new();
            for p in d.all_profiles() {
                let (records, _) = st.store(&p.id).counts();
                let devices: Vec<Value> = d
                    .devices
                    .iter()
                    .filter(|x| x.profile == p.id)
                    .map(|x| json!({ "name": x.name, "added": x.added, "admin": x.admin, "me": x.profile == me.profile && x.name == me.name }))
                    .collect();
                list.push(json!({ "id": p.id, "name": p.name, "created": p.created, "records": records, "devices": devices }));
            }
            let keys: Vec<Value> = d.update_keys.iter().map(|k| json!({ "name": k.name, "added": k.added, "health": k.health })).collect();
            Ok(json!({ "profiles": list, "updateKeys": keys }))
        }
        (Method::Get, "/v1/admin/apps") => {
            let mut all = apps::overview(&dir);
            all["maps"] = json!(map_regions(&maps_dir()));
            Ok(all)
        }
        (Method::Get, "/v1/admin/gadgetbridge") => {
            let mut all = gadgetbridge::overview(&dir);
            all["line"] = json!(seal::line(&seal::own_key(&dir).map_err(|e| (500, format!("gadgetbridge.key: {e}")))?));
            Ok(all)
        }
        (Method::Post, "/v1/admin/update-key/health") => {
            d.set_health(field(body, "name"), field(body, "profile")).map_err(bad)?;
            save(&d)?;
            Ok(json!({ "ok": true }))
        }
        (Method::Post, "/v1/admin/apps/fetch") => {
            if apps::token().is_none() {
                return Err(bad("no GitHub token set (GC_TV_SYNC_GITHUB_TOKEN)".into()));
            }
            let d = dir.clone();
            std::thread::spawn(move || apps::fetch_all(&apps::Net::github(), &d, (now_ms() / 1000) as u64));
            Ok(json!({ "ok": true }))
        }
        (Method::Get, "/v1/admin/export") => {
            let id = query_value(url, "profile").unwrap_or("");
            if d.profile(id).is_none() {
                return Err((404, "no such profile".into()));
            }
            Ok(serde_json::to_value(st.store(id).pull(0)).unwrap_or(Value::Null))
        }
        (Method::Post, "/v1/admin/profile/add") => {
            d.add_profile(field(body, "id"), field(body, "name"), now).map_err(bad)?;
            save(&d)?;
            Ok(json!({ "ok": true }))
        }
        (Method::Post, "/v1/admin/profile/rename") => {
            d.rename_profile(field(body, "id"), field(body, "name")).map_err(bad)?;
            save(&d)?;
            Ok(json!({ "ok": true }))
        }
        (Method::Post, "/v1/admin/profile/remove") => {
            let id = field(body, "id").to_string();
            if field(body, "confirm") != id {
                return Err(bad("type the profile's id to confirm".into()));
            }
            if id == me.profile {
                return Err(bad("the profile of the key in use cannot be removed here".into()));
            }
            d.remove_profile(&id).map_err(bad)?;
            let export = keep_export(&dir, &id, st.store(&id)).map_err(|e| (500, e))?;
            save(&d)?;
            st.stores.remove(&id);
            st.purged.remove(&id);
            let _ = fs::remove_file(profile_path(&dir, &id));
            println!("profile {id} removed (export kept as exports/{export})");
            Ok(json!({ "ok": true, "export": export }))
        }
        (Method::Post, "/v1/admin/device/add") => {
            let (profile, name) = (field(body, "profile"), field(body, "name"));
            if d.profile(profile).is_none() {
                return Err((404, "no such profile".into()));
            }
            let key = d.add_device(profile, name, body.get("admin").and_then(Value::as_bool).unwrap_or(false), now).map_err(bad)?;
            save(&d)?;
            let address = asked_address(body);
            let link = (!address.is_empty()).then(|| pairing_link(&address, &key));
            println!("device {profile} / {name} added on the admin page by {}", me.name);
            Ok(json!({ "key": key, "link": link, "qr": link.as_deref().map(qr_svg) }))
        }
        (Method::Post, "/v1/admin/update-key/add") => {
            let name = field(body, "name");
            let key = d.add_update_key(name, now).map_err(bad)?;
            save(&d)?;
            let address = asked_address(body);
            let link = (!address.is_empty()).then(|| updates_link(&address, &key));
            println!("update key {name} added on the admin page by {}", me.name);
            Ok(json!({ "key": key, "link": link, "qr": link.as_deref().map(qr_svg) }))
        }
        (Method::Post, "/v1/admin/update-key/remove") => {
            d.remove_update_key(field(body, "name")).map_err(bad)?;
            save(&d)?;
            Ok(json!({ "ok": true }))
        }
        (Method::Post, "/v1/admin/device/remove") => {
            let (profile, name) = (field(body, "profile"), field(body, "name"));
            if profile == me.profile && name == me.name {
                return Err(bad("the key in use cannot remove itself".into()));
            }
            d.remove_device(profile, name).map_err(bad)?;
            save(&d)?;
            Ok(json!({ "ok": true }))
        }
        (Method::Post, "/v1/admin/device/admin") => {
            let (profile, name) = (field(body, "profile"), field(body, "name"));
            let on = body.get("on").and_then(Value::as_bool).unwrap_or(false);
            if profile == me.profile && name == me.name && !on {
                return Err(bad("the key in use cannot take its own admin right".into()));
            }
            d.set_admin(profile, name, on).map_err(bad)?;
            save(&d)?;
            Ok(json!({ "ok": true }))
        }
        _ => Err((404, "not found".into())),
    }
}

/// Set by SIGTERM / SIGINT: the server stops taking requests and ends.
static STOP: AtomicBool = AtomicBool::new(false);

extern "C" fn on_signal(_: libc::c_int) {
    STOP.store(true, Ordering::SeqCst);
}

fn serve(dir: PathBuf) -> Result<(), String> {
    let addr = std::env::var("GC_TV_SYNC_ADDR").unwrap_or_else(|_| "0.0.0.0:8765".into());
    let cors = std::env::var("GC_TV_SYNC_CORS").ok().filter(|o| !o.is_empty());
    fs::create_dir_all(dir.join("profiles")).map_err(|e| format!("{}: {e}", dir.display()))?;
    let server = Arc::new(Server::http(&addr).map_err(|e| format!("{addr}: {e}"))?);
    unsafe {
        libc::signal(libc::SIGTERM, on_signal as *const () as libc::sighandler_t);
        libc::signal(libc::SIGINT, on_signal as *const () as libc::sighandler_t);
    }
    let state = Arc::new(Mutex::new(State { dir: dir.clone(), stores: HashMap::new(), purged: HashMap::new() }));
    println!("gc-tv-sync {} on {addr}, data in {}", env!("CARGO_PKG_VERSION"), dir.display());
    if read_devices(&dir).devices.is_empty() {
        println!("no devices yet: gc-tv-sync add-device <profile> <name>");
    }
    // App updates for the phones: only with a GitHub token (apps.rs).
    if apps::token().is_some() {
        println!("app updates: looking for new phone apps every 30 minutes");
        let d = dir.clone();
        std::thread::spawn(move || loop {
            apps::fetch_all(&apps::Net::github(), &d, (now_ms() / 1000) as u64);
            let until = Instant::now() + apps::EVERY;
            while Instant::now() < until {
                if STOP.load(Ordering::SeqCst) {
                    return;
                }
                std::thread::sleep(Duration::from_secs(1));
            }
        });
    }
    let workers: Vec<_> = (0..WORKERS)
        .map(|_| {
            let (server, state, dir, cors) = (server.clone(), state.clone(), dir.clone(), cors.clone());
            std::thread::spawn(move || {
                while let Ok(req) = server.recv() {
                    handle(req, &state, &dir, &cors);
                }
            })
        })
        .collect();
    while !STOP.load(Ordering::SeqCst) {
        std::thread::sleep(Duration::from_millis(200));
    }
    for _ in 0..WORKERS {
        server.unblock();
    }
    for w in workers {
        let _ = w.join();
    }
    println!("stopped");
    Ok(())
}

fn run(args: &[String]) -> Result<(), String> {
    let dir = data_dir();
    match args.iter().map(String::as_str).collect::<Vec<_>>().as_slice() {
        [] | ["serve"] => serve(dir),
        ["add-device", profile, name, rest @ ..] => {
            let mut url = std::env::var("GC_TV_SYNC_PUBLIC_URL").ok().filter(|u| !u.is_empty());
            let mut admin = false;
            let mut rest = rest.iter();
            while let Some(a) = rest.next() {
                match *a {
                    "--url" => url = Some(rest.next().ok_or("--url needs the server's address as devices reach it")?.to_string()),
                    "--admin" => admin = true,
                    _ => return Err("usage: gc-tv-sync add-device <profile> <name> [--url <the server's address as devices reach it>] [--admin]".into()),
                }
            }
            let mut d = read_devices(&dir);
            let key = d.add_device(profile, name, admin, (now_ms() / 1000) as u64)?;
            save_devices(&dir, &d).map_err(|e| e.to_string())?;
            println!("Device {name:?} in profile {profile:?}{}. Its key (shown only now):\n\n{key}\n", if admin { ", with the admin right" } else { "" });
            if let Some(url) = url {
                let link = pairing_link(&url, &key);
                println!("For the phone, scan this or copy the line:\n\n{}\n{link}\n", qr(&link));
            }
            Ok(())
        }
        ["remove-device", profile, name] => {
            let mut d = read_devices(&dir);
            d.remove_device(profile, name)?;
            save_devices(&dir, &d).map_err(|e| e.to_string())?;
            println!("removed");
            Ok(())
        }
        ["add-update-key", name] => {
            let mut d = read_devices(&dir);
            let key = d.add_update_key(name, (now_ms() / 1000) as u64)?;
            save_devices(&dir, &d).map_err(|e| e.to_string())?;
            println!("Update key {name:?}: it reads the apps' updates and the maps, nothing else (shown only now):\n\n{key}\n");
            if let Some(url) = std::env::var("GC_TV_SYNC_PUBLIC_URL").ok().filter(|u| !u.is_empty()) {
                let link = updates_link(&url, &key);
                println!("For the hub, scan this or copy the line:\n\n{}\n{link}\n", qr(&link));
            }
            Ok(())
        }
        ["remove-update-key", name] => {
            let mut d = read_devices(&dir);
            d.remove_update_key(name)?;
            save_devices(&dir, &d).map_err(|e| e.to_string())?;
            println!("removed");
            Ok(())
        }
        ["admin", profile, name, on @ ("on" | "off")] => {
            let mut d = read_devices(&dir);
            d.set_admin(profile, name, *on == "on")?;
            save_devices(&dir, &d).map_err(|e| e.to_string())?;
            println!("{profile} / {name}: admin {on}");
            Ok(())
        }
        ["devices"] => {
            let d = read_devices(&dir);
            for p in d.all_profiles() {
                println!("{}\t{}", p.id, p.name);
                for x in d.devices.iter().filter(|x| x.profile == p.id) {
                    println!("\t{}{}", x.name, if x.admin { "\t(admin)" } else { "" });
                }
            }
            for k in &d.update_keys {
                println!("(updates only)\t{}", k.name);
            }
            Ok(())
        }
        ["add-profile", id, name @ ..] => {
            let mut d = read_devices(&dir);
            d.add_profile(id, &name.join(" "), (now_ms() / 1000) as u64)?;
            save_devices(&dir, &d).map_err(|e| e.to_string())?;
            println!("profile {id} made");
            Ok(())
        }
        ["rename-profile", id, name @ ..] if !name.is_empty() => {
            let mut d = read_devices(&dir);
            d.rename_profile(id, &name.join(" "))?;
            save_devices(&dir, &d).map_err(|e| e.to_string())?;
            println!("renamed");
            Ok(())
        }
        ["remove-profile", id, "--yes"] => {
            let mut d = read_devices(&dir);
            d.remove_profile(id)?;
            let export = keep_export(&dir, id, &load_store(&dir, id))?;
            save_devices(&dir, &d).map_err(|e| e.to_string())?;
            let _ = fs::remove_file(profile_path(&dir, id));
            println!("profile {id} and its devices removed; its records are kept in exports/{export}\n(stop and start the server if it runs: it still holds them in memory)");
            Ok(())
        }
        ["export", profile] if profile_ok(profile) => {
            println!("{}", serde_json::to_string_pretty(&load_store(&dir, profile).pull(0)).unwrap_or_default());
            Ok(())
        }
        _ => Err("usage: gc-tv-sync [serve | add-device <profile> <name> [--url <address>] [--admin] | remove-device <profile> <name> | add-update-key <name> | remove-update-key <name> | admin <profile> <name> on|off | devices | add-profile <profile> [<display name>] | rename-profile <profile> <display name> | remove-profile <profile> --yes | export <profile>]".into()),
    }
}

/// Percent-encoding for a query value.
fn encode(s: &str) -> String {
    s.bytes().map(|b| if b.is_ascii_alphanumeric() || matches!(b, b'-' | b'_' | b'.' | b'~') { (b as char).to_string() } else { format!("%{b:02X}") }).collect()
}

/// The pairing line a phone takes (scanned or pasted):
/// `gctvsync://add?url=<encoded address>&key=<key>`.
fn pairing_link(url: &str, key: &str) -> String {
    format!("gctvsync://add?url={}&key={key}", encode(url.trim().trim_end_matches('/')))
}

/// The same for a key that reads updates only: a scheme of its own, so no
/// app that syncs lists takes it.
fn updates_link(url: &str, key: &str) -> String {
    format!("gcupdates://add?url={}&key={key}", encode(url.trim().trim_end_matches('/')))
}

/// A QR code of `text` in Unicode blocks for the terminal.
fn qr(text: &str) -> String {
    use qrcode::render::unicode::Dense1x2;
    match qrcode::QrCode::new(text.as_bytes()) {
        Ok(code) => code.render::<Dense1x2>().dark_color(Dense1x2::Light).light_color(Dense1x2::Dark).quiet_zone(true).build(),
        Err(_) => String::new(),
    }
}

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    if let Err(e) = run(&args) {
        eprintln!("gc-tv-sync: {e}");
        std::process::exit(1);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn pairing_link_encodes_the_address() {
        assert_eq!(pairing_link("https://tv-sync.tail1.ts.net/", "ab12"), "gctvsync://add?url=https%3A%2F%2Ftv-sync.tail1.ts.net&key=ab12");
        assert!(qr("gctvsync://add?url=x&key=y").lines().count() > 10);
    }

    #[test]
    fn profiles_and_devices() {
        let mut d = Devices::default();
        // A profile only devices name (from before profiles had names).
        d.devices.push(Device { profile: "mn".into(), name: "pc".into(), key_sha256: "x".into(), added: 5, admin: true });
        assert_eq!(d.all_profiles().len(), 1);
        assert_eq!(d.profile("mn").unwrap().name, "mn");
        d.rename_profile("mn", " MN ").unwrap();
        assert_eq!(d.profile("mn").unwrap().name, "MN");
        assert_eq!(d.profiles.len(), 1);
        d.add_profile("kids", "Kids", 9).unwrap();
        assert!(d.add_profile("kids", "", 9).is_err(), "one id once");
        assert!(d.add_profile("Bad Id", "", 9).is_err());
        assert!(d.rename_profile("kids", "line\nbreak").is_err());
        let key = d.add_device("kids", "Tablet", false, 10).unwrap();
        assert_eq!(key.len(), 64);
        assert!(same(&d.devices[1].key_sha256, &key_hash(&key)));
        assert!(d.add_device("kids", "Tablet", false, 10).is_err(), "a name once per profile");
        d.add_device("guest", "Phone", false, 10).unwrap();
        assert_eq!(d.profile("guest").unwrap().name, "guest", "a device's new profile is made");
        d.set_admin("kids", "Tablet", true).unwrap();
        assert!(d.devices[1].admin);
        d.remove_profile("kids").unwrap();
        assert!(d.profile("kids").is_none());
        assert!(d.devices.iter().all(|x| x.profile != "kids"), "its devices go with it");
        assert!(d.remove_device("kids", "Tablet").is_err());
        d.remove_device("guest", "Phone").unwrap();
        assert_eq!(d.profile("guest").unwrap().id, "guest", "a profile made by name stays without devices");
        assert!(display_name_ok("Mama & Papa"));
        assert!(!display_name_ok("  "));
    }

    #[test]
    fn devices_file_from_before_profiles_still_reads() {
        let old = r#"{"devices":[{"profile":"mn","name":"pc","key_sha256":"ab","added":1}]}"#;
        let d: Devices = serde_json::from_str(old).unwrap();
        assert!(!d.devices[0].admin);
        assert_eq!(d.all_profiles()[0].id, "mn");
    }

    /// A running server for a test: asks it over TCP.
    struct Live {
        server: Arc<Server>,
        port: u16,
        dir: PathBuf,
    }

    impl Live {
        fn new(dir: PathBuf) -> Live {
            let server = Arc::new(Server::http("127.0.0.1:0").unwrap());
            let port = server.server_addr().to_ip().unwrap().port();
            let state = Arc::new(Mutex::new(State { dir: dir.clone(), stores: HashMap::new(), purged: HashMap::new() }));
            for _ in 0..2 {
                let (server, state, dir) = (server.clone(), state.clone(), dir.clone());
                std::thread::spawn(move || {
                    while let Ok(req) = server.recv() {
                        handle(req, &state, &dir, &None);
                    }
                });
            }
            Live { server, port, dir }
        }

        fn ask(&self, method: &str, path: &str, key: &str, body: &str) -> (u16, String) {
            self.ask_as(method, path, &format!("Bearer {key}"), body)
        }

        fn put(&self, path: &str, auth: &str, sha: &str, body: &[u8]) -> (u16, String) {
            let mut c = std::net::TcpStream::connect(("127.0.0.1", self.port)).unwrap();
            write!(c, "PUT {path} HTTP/1.1\r\nHost: x\r\nConnection: close\r\nAuthorization: {auth}\r\nX-Content-SHA256: {sha}\r\nContent-Length: {}\r\n\r\n", body.len()).unwrap();
            // A refusal may come before all of it is sent.
            let _ = c.write_all(body);
            let mut text = String::new();
            c.read_to_string(&mut text).unwrap();
            (text.split(' ').nth(1).unwrap().parse().unwrap(), text)
        }

        fn ask_as(&self, method: &str, path: &str, auth: &str, body: &str) -> (u16, String) {
            let mut c = std::net::TcpStream::connect(("127.0.0.1", self.port)).unwrap();
            write!(c, "{method} {path} HTTP/1.1\r\nHost: x\r\nConnection: close\r\nAuthorization: {auth}\r\nContent-Length: {}\r\n\r\n{body}", body.len()).unwrap();
            let mut text = String::new();
            c.read_to_string(&mut text).unwrap();
            (text.split(' ').nth(1).unwrap().parse().unwrap(), text)
        }
    }

    impl Drop for Live {
        fn drop(&mut self) {
            self.server.unblock();
            self.server.unblock();
            let _ = fs::remove_dir_all(&self.dir);
        }
    }

    #[test]
    fn an_update_key_reads_updates_and_nothing_else() {
        let dir = std::env::temp_dir().join(format!("gc-tv-sync-keys-{}", std::process::id()));
        let _ = fs::remove_dir_all(&dir);
        let mut d = Devices::default();
        let admin = d.add_device("mn", "pc", true, 1).unwrap();
        let phone = d.add_device("mn", "phone", false, 1).unwrap();
        let hub = d.add_update_key("Hub", 1).unwrap();
        assert!(d.add_update_key("Hub", 1).is_err(), "a name once");
        assert!(d.add_update_key("bad\nname", 1).is_err());
        save_devices(&dir, &d).unwrap();
        fs::create_dir_all(dir.join("apps/tv")).unwrap();
        fs::write(dir.join("apps/tv/app.apk"), "APK-CONTENT").unwrap();
        fs::write(dir.join("apps/tv/update.json"), r#"{"app":"tv","versionCode":7,"versionName":"0.7","size":11,"sha256":"ab"}"#).unwrap();
        let live = Live::new(dir);

        for key in [&hub, &phone] {
            let (code, text) = live.ask("GET", "/v1/apps", key, "");
            assert!(code == 200 && text.contains("\"versionCode\":7"), "{text}");
            assert_eq!(live.ask("GET", "/v1/apps/tv/update", key, "").0, 200);
            assert!(live.ask("GET", "/v1/apps/tv/apk", key, "").1.ends_with("APK-CONTENT"));
        }
        // Everything else says no, whatever the method or spelling.
        for (method, path) in [
            ("GET", "/v1/sync?since=0"),
            ("POST", "/v1/sync"),
            ("GET", "/v1/me"),
            ("GET", "/v1/export"),
            ("PUT", "/v1/gadgetbridge/db"),
            ("GET", "/v1/admin/profiles"),
            ("GET", "/v1/admin/gadgetbridge"),
            ("GET", "/v1/admin/export?profile=mn"),
            ("POST", "/v1/admin/device/add"),
            ("POST", "/v1/admin/update-key/add"),
            ("POST", "/v1/admin/update-key/remove"),
            ("POST", "/v1/admin/apps/fetch"),
            ("POST", "/v1/apps/tv/update"),
            ("DELETE", "/v1/apps/tv/apk"),
            ("GET", "/v1/appsx"),
            ("GET", "/v1/nothing"),
        ] {
            assert_eq!(live.ask(method, path, &hub, "{}").0, 403, "{method} {path}");
        }
        // Nothing beside the apps' folder comes out by a crafted path.
        for path in ["/v1/apps/../devices.json", "/v1/apps/../../devices.json", "/v1/apps/%2e%2e/devices.json", "/v1/apps/tv/../../devices.json", "/v1/apps/tv/app.apk", "/v1/apps//update"] {
            let (code, text) = live.ask("GET", path, &hub, "");
            assert!(code == 404 && !text.contains("key_sha256"), "{path}: {text}");
        }
        assert_eq!(live.ask("GET", "/v1/apps", "wrong", "").0, 401);
        assert_eq!(live.ask("GET", "/v1/me", &phone, "").0, 200, "a device's key works as before");

        // The home check answers for it too.
        let nonce = "0123456789abcdef0123456789abcdef";
        assert!(live.ask("GET", &format!("/v1/hello?n={nonce}"), "", "").1.contains(&hello_proof(&key_hash(&hub), nonce)));

        // Made and taken away on the admin page, by an admin only.
        assert_eq!(live.ask("POST", "/v1/admin/update-key/add", &phone, r#"{"name":"X"}"#).0, 403);
        let (code, text) = live.ask("POST", "/v1/admin/update-key/add", &admin, r#"{"name":"Second","url":"http://unraid:8765"}"#);
        assert!(code == 200 && text.contains("gcupdates://add?url=http%3A%2F%2Funraid%3A8765&key="), "{text}");
        assert!(live.ask("GET", "/v1/admin/profiles", &admin, "").1.contains("Second"));
        assert_eq!(live.ask("POST", "/v1/admin/update-key/remove", &admin, r#"{"name":"Hub"}"#).0, 200);
        assert_eq!(live.ask("GET", "/v1/apps", &hub, "").0, 401, "a removed key is out at once");
    }

    #[test]
    fn a_sealed_database_comes_in_only_with_permission_and_proof() {
        let dir = std::env::temp_dir().join(format!("gc-tv-sync-sealed-{}", std::process::id()));
        let _ = fs::remove_dir_all(&dir);
        let mut d = Devices::default();
        let admin = d.add_device("mn", "pc", true, 1).unwrap();
        let hub = d.add_update_key("Hub", 1).unwrap();
        save_devices(&dir, &d).unwrap();
        let live = Live::new(dir.clone());
                let line = seal::line(&seal::own_key(&dir).unwrap());
        assert!(live.ask("GET", "/v1/admin/gadgetbridge", &admin, "").1.contains(&line));
        let db = [b"SQLite format 3\0".to_vec(), vec![5; 3000]].concat();
        let package = seal::seal_for(&line, &db);
        let sha = |b: &[u8]| <sha2::Sha256 as sha2::Digest>::digest(b).iter().map(|x| format!("{x:02x}")).collect::<String>();
        let n = "0123456789abcdef0123456789abcdef";
        let send = |proved: &str, body: &[u8]| {
            let text = live.ask_as("GET", &format!("/v1/hello?n={n}&c=1"), "", "").1;
            let c = serde_json::from_str::<Value>(text.split_once("\r\n\r\n").unwrap().1).unwrap()["challenge"].as_str().unwrap().to_string();
            let p = update_proof(&key_hash(&hub), &c, n, &format!("PUT {SEALED}|{}|{proved}", body.len()));
            (c.clone(), live.put(SEALED, &format!("Proof {c}.{n}.{p}"), &sha(body), body))
        };
        let good = sha(&package);
        assert_eq!(send(&good, &package).1 .0, 403, "not allowed yet");
        assert_eq!(live.ask("POST", "/v1/admin/update-key/health", &admin, r#"{"name":"Hub","profile":"nobody"}"#).0, 400);
        assert_eq!(live.ask("POST", "/v1/admin/update-key/health", &admin, r#"{"name":"Hub","profile":"mn"}"#).0, 200);
        let (c, (code, text)) = send(&good, &package);
        assert_eq!(code, 200, "{text}");
        let body = format!("{{\"kept\":\"{good}\"}}");
        assert!(text.contains(&body) && text.contains(&answer_proof(&key_hash(&hub), &c, n, body.as_bytes())), "{text}");
        let kept = dir.join("gadgetbridge/mn/Hub.db");
        assert_eq!(fs::read(&kept).unwrap(), db, "opened");
        // Another package under the same proof, an unsealed one, the key itself instead of a proof.
        assert_eq!(send(&good, &package[..package.len() - 1]).1 .0, 401);
        assert_eq!(send(&sha(&db), &db).1 .0, 400);
        assert_eq!(live.put(SEALED, &format!("Bearer {hub}"), &good, &package).0, 403);
        assert_eq!(live.put(SEALED, &format!("Bearer {admin}"), &good, &package).0, 403);
        assert_eq!(live.put("/v1/gadgetbridge/db", &format!("Bearer {hub}"), &sha(&db), &db).0, 403);
        assert_eq!(fs::read_dir(kept.parent().unwrap()).unwrap().count(), 1, "nothing else kept");
        // It still reads nothing back.
        assert_eq!(live.ask("GET", "/v1/admin/gadgetbridge", &hub, "").0, 403);
        assert_eq!(live.ask("POST", "/v1/admin/update-key/health", &admin, r#"{"name":"Hub","profile":""}"#).0, 200);
        assert_eq!(send(&good, &package).1 .0, 403, "taken away again");
    }

    #[test]
    fn an_update_key_never_has_to_be_sent() {
        let dir = std::env::temp_dir().join(format!("gc-tv-sync-proof-{}", std::process::id()));
        let _ = fs::remove_dir_all(&dir);
        let mut d = Devices::default();
        let phone = d.add_device("mn", "phone", true, 1).unwrap();
        let hub = d.add_update_key("Hub", 1).unwrap();
        save_devices(&dir, &d).unwrap();
        fs::create_dir_all(dir.join("apps/tv")).unwrap();
        fs::write(dir.join("apps/tv/app.apk"), "APK-CONTENT").unwrap();
        fs::write(dir.join("apps/tv/update.json"), r#"{"app":"tv","versionCode":7,"versionName":"0.7","size":11,"sha256":"ab"}"#).unwrap();
        let live = Live::new(dir);
        let n = "0123456789abcdef0123456789abcdef";
        let challenge = || {
            let text = live.ask_as("GET", &format!("/v1/hello?n={n}&c=1"), "", "").1;
            let v: Value = serde_json::from_str(text.split_once("\r\n\r\n").unwrap().1).unwrap();
            v["challenge"].as_str().unwrap().to_string()
        };
        let proof = |key: &str, c: &str, path: &str| format!("Proof {c}.{n}.{}", update_proof(&key_hash(key), c, n, path));
        assert!(!live.ask_as("GET", &format!("/v1/hello?n={n}"), "", "").1.contains("challenge"), "the other apps' hello stays as it was");

        let c = challenge();
        let (code, text) = live.ask_as("GET", "/v1/apps", &proof(&hub, &c, "/v1/apps"), "");
        let (head, body) = text.split_once("\r\n\r\n").unwrap();
        assert!(code == 200 && body.contains("\"versionCode\":7"), "{text}");
        assert!(head.contains(&answer_proof(&key_hash(&hub), &c, n, body.as_bytes())), "{head}");
        // Read along and sent again: nothing.
        assert_eq!(live.ask_as("GET", "/v1/apps", &proof(&hub, &c, "/v1/apps"), "").0, 401);
        // Good for the path it was made for only, and used up by the try.
        let c = challenge();
        assert_eq!(live.ask_as("GET", "/v1/apps/tv/apk", &proof(&hub, &c, "/v1/apps"), "").0, 401);
        assert_eq!(live.ask_as("GET", "/v1/apps", &proof(&hub, &c, "/v1/apps"), "").0, 401);
        let c = challenge();
        assert!(live.ask_as("GET", "/v1/apps/tv/apk", &proof(&hub, &c, "/v1/apps/tv/apk"), "").1.ends_with("APK-CONTENT"));
        // A challenge of one's own, a wrong key, and a device's key (even an admin's) don't count.
        let own = "ab".repeat(32);
        assert_eq!(live.ask_as("GET", "/v1/apps", &proof(&hub, &own, "/v1/apps"), "").0, 401);
        assert_eq!(live.ask_as("GET", "/v1/apps", &proof("wrong", &challenge(), "/v1/apps"), "").0, 401);
        assert_eq!(live.ask_as("GET", "/v1/me", &proof(&phone, &challenge(), "/v1/me"), "").0, 401);
        // And the update key reaches nothing else this way either.
        for path in ["/v1/me", "/v1/sync", "/v1/admin/profiles"] {
            assert_eq!(live.ask_as("GET", path, &proof(&hub, &challenge(), path), "").0, 403, "{path}");
        }
    }

    #[test]
    fn maps_are_read_with_a_proof_and_nothing_beside_them() {
        let dir = std::env::temp_dir().join(format!("gc-tv-sync-maps-{}", std::process::id()));
        let _ = fs::remove_dir_all(&dir);
        let mut d = Devices::default();
        let hub = d.add_update_key("Hub", 1).unwrap();
        let admin = d.add_device("mn", "pc", true, 1).unwrap();
        save_devices(&dir, &d).unwrap();
        let maps = dir.join("karten");
        // Only this test reads the variable.
        std::env::set_var("GC_TV_SYNC_MAPS", &maps);
        let live = Live::new(dir.clone());
        assert_eq!(live.ask("GET", "/v1/maps", &hub, "").0, 404, "no folder, no maps");
        assert!(live.ask("GET", "/v1/admin/apps", &admin, "").1.contains("\"maps\":null"));
        fs::create_dir_all(maps.join("koeln/map.pmtiles.d")).unwrap();
        let list = "{\"schema\": 1,\n \"regions\": {\"koeln\": {\"name\": \"K\u{f6}ln\"}}}";
        fs::write(maps.join("manifest.json"), list).unwrap();
        fs::write(maps.join("koeln/map.pmtiles"), "0123456789").unwrap();
        fs::write(maps.join("koeln/addresses.json"), "{}").unwrap();
        fs::write(maps.join("secret.txt"), "SECRET").unwrap();
        std::os::unix::fs::symlink(maps.join("secret.txt"), maps.join("koeln/routing.tar")).unwrap();

        let n = "0123456789abcdef0123456789abcdef";
        let proof = |path: &str| {
            let text = live.ask_as("GET", &format!("/v1/hello?n={n}&c=1"), "", "").1;
            let v: Value = serde_json::from_str(text.split_once("\r\n\r\n").unwrap().1).unwrap();
            let c = v["challenge"].as_str().unwrap().to_string();
            (format!("Proof {c}.{n}.{}", update_proof(&key_hash(&hub), &c, n, path)), c)
        };
        let (p, c) = proof("/v1/maps");
        let text = live.ask_as("GET", "/v1/maps", &p, "").1;
        let (head, body) = text.split_once("\r\n\r\n").unwrap();
        assert_eq!(body, list, "byte for byte");
        assert!(head.contains(&answer_proof(&key_hash(&hub), &c, n, list.as_bytes())), "{head}");
        assert_eq!(live.ask_as("GET", "/v1/maps", &p, "").0, 401, "once only");

        let file = "/v1/maps/koeln/map.pmtiles";
        assert!(live.ask_as("GET", file, &proof(file).0, "").1.ends_with("\r\n\r\n0123456789"));
        let (code, text) = live.ask_as("GET", file, &format!("{}\r\nRange: bytes=4-", proof(file).0), "");
        assert!(code == 206 && text.contains("Content-Range: bytes 4-9/10") && text.contains("Content-Length: 6") && text.ends_with("\r\n\r\n456789"), "{text}");
        assert_eq!(live.ask_as("GET", file, &proof("/v1/maps").0, "").0, 401, "good for its own path only");
        assert_eq!(live.ask("GET", file, "wrong", "").0, 401);
        assert_eq!(live.ask_as("GET", file, "", "").0, 401, "nothing without a key");
        for path in ["koeln/routing.tar", "koeln/search.sqlite", "koeln/addresses.json", "koeln/", "koeln", "../devices.json", "../devices.json/map.pmtiles", "./map.pmtiles", "koeln/../map.pmtiles", "secret.txt", "manifest.json", "%2e%2e/map.pmtiles", "koeln/map.pmtiles/", "Koeln/map.pmtiles"] {
            let (code, text) = live.ask("GET", &format!("/v1/maps/{path}"), &hub, "");
            assert!(code == 404 && !text.contains("SECRET") && !text.contains("key_sha256"), "{path}: {text}");
        }
        assert_eq!(live.ask("POST", file, &hub, "{}").0, 403);
        assert_eq!(live.ask("DELETE", file, &hub, "").0, 403);
        assert!(live.ask("GET", "/v1/admin/apps", &admin, "").1.contains("\"maps\":1"));
    }

    #[test]
    fn admin_page_files_and_qr() {
        assert!(admin_file("/admin").unwrap().0.contains("/admin.js"));
        assert!(admin_file("/admin.js").is_some() && admin_file("/admin.css").is_some());
        assert!(admin_file("/v1/me").is_none());
        assert!(qr_svg("gctvsync://add?url=x&key=y").starts_with("<?xml"));
    }

    #[test]
    fn query_values() {
        assert_eq!(query_value("/v1/sync?since=42", "since"), Some("42"));
        assert_eq!(query_value("/v1/sync", "since"), None);
    }
}
