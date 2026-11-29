//! `gc-tv-sync`: the server that keeps Game Companion's TV lists for every
//! device (see the crate's documentation and `docs/tv-sync.md`).
//!
//! It answers plain HTTP: run it in the home network or reach it through
//! Tailscale/WireGuard, or put a reverse proxy with TLS in front. It never
//! connects anywhere itself.
//!
//! ```text
//! gc-tv-sync serve                       answer requests (GC_TV_SYNC_ADDR, default 0.0.0.0:8765)
//! gc-tv-sync add-device <profile> <name> [--url <address>]
//!                                        make a key for a device (printed once; with the
//!                                        address, or GC_TV_SYNC_PUBLIC_URL, also a QR code)
//! gc-tv-sync remove-device <profile> <name>
//! gc-tv-sync devices                     list profiles and devices
//! gc-tv-sync export <profile>            print a profile's records (a backup)
//! ```
//!
//! Everything lives in `GC_TV_SYNC_DATA` (default `./data`): `devices.json`
//! (device names and their keys' SHA-256) and `profiles/<profile>.json`.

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
use tv_sync::{device_ok, key_hash, profile_ok, same, Push, Store, PROTOCOL};

/// A push body at most this big.
const MAX_BODY: u64 = 16 * 1024 * 1024;
/// Threads answering requests.
const WORKERS: usize = 4;

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
struct Device {
    profile: String,
    name: String,
    key_sha256: String,
    /// Unix seconds.
    added: u64,
}

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
struct Devices {
    devices: Vec<Device>,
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

/// The device a request's key belongs to.
fn who(req: &Request, dir: &Path) -> Option<Device> {
    let auth = req.headers().iter().find(|h| h.field.equiv("Authorization"))?.value.as_str().to_string();
    let key = auth.strip_prefix("Bearer ")?.trim();
    if key.is_empty() || key.len() > 200 {
        return None;
    }
    let hash = key_hash(key);
    read_devices(dir).devices.into_iter().find(|d| same(&d.key_sha256, &hash))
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
    if !path.starts_with("/v1/") {
        return error(req, 404, "not found", cors);
    }
    let Some(device) = who(&req, dir) else {
        // A wrong key waits a little: guessing keys takes for ever.
        std::thread::sleep(Duration::from_millis(400));
        return error(req, 401, "unknown device key", cors);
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
            let mut st = state.lock().unwrap_or_else(|e| e.into_inner());
            let s = st.store(&device.profile);
            let (records, tombstones) = s.counts();
            answer(req, 200, &json!({ "profile": device.profile, "device": device.name, "rev": s.rev, "records": records, "tombstones": tombstones }), cors);
        }
        (Method::Get, "/v1/export") => {
            let mut st = state.lock().unwrap_or_else(|e| e.into_inner());
            let s = st.store(&device.profile);
            answer(req, 200, &serde_json::to_value(s.pull(0)).unwrap_or(Value::Null), cors);
        }
        _ => error(req, 404, "not found", cors),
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
            let url = match rest {
                [] => std::env::var("GC_TV_SYNC_PUBLIC_URL").ok().filter(|u| !u.is_empty()),
                ["--url", u] => Some(u.to_string()),
                _ => return Err("usage: gc-tv-sync add-device <profile> <name> [--url <the server's address as devices reach it>]".into()),
            };
            if !profile_ok(profile) {
                return Err("a profile is 1 to 40 of a-z 0-9 _ -".into());
            }
            if !device_ok(name) {
                return Err("a device name is 1 to 64 letters, digits, . - _ or spaces".into());
            }
            let mut d = read_devices(&dir);
            if d.devices.iter().any(|x| x.profile == *profile && x.name == *name) {
                return Err(format!("{profile} already has a device {name:?}: remove it first"));
            }
            let key = new_key().map_err(|e| e.to_string())?;
            d.devices.push(Device { profile: profile.to_string(), name: name.to_string(), key_sha256: key_hash(&key), added: (now_ms() / 1000) as u64 });
            save_devices(&dir, &d).map_err(|e| e.to_string())?;
            println!("Device {name:?} in profile {profile:?}. Its key (shown only now):\n\n{key}\n");
            if let Some(url) = url {
                let link = pairing_link(&url, &key);
                println!("For the phone, scan this or copy the line:\n\n{}\n{link}\n", qr(&link));
            }
            Ok(())
        }
        ["remove-device", profile, name] => {
            let mut d = read_devices(&dir);
            let before = d.devices.len();
            d.devices.retain(|x| !(x.profile == *profile && x.name == *name));
            if d.devices.len() == before {
                return Err("no such device".into());
            }
            save_devices(&dir, &d).map_err(|e| e.to_string())?;
            println!("removed");
            Ok(())
        }
        ["devices"] => {
            for x in read_devices(&dir).devices {
                println!("{}\t{}", x.profile, x.name);
            }
            Ok(())
        }
        ["export", profile] if profile_ok(profile) => {
            println!("{}", serde_json::to_string_pretty(&load_store(&dir, profile).pull(0)).unwrap_or_default());
            Ok(())
        }
        _ => Err("usage: gc-tv-sync [serve | add-device <profile> <name> [--url <address>] | remove-device <profile> <name> | devices | export <profile>]".into()),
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
    fn query_values() {
        assert_eq!(query_value("/v1/sync?since=42", "since"), Some("42"));
        assert_eq!(query_value("/v1/sync", "since"), None);
    }
}
