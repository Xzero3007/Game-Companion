//! YouTube links from Brave play here (MN, 2026-12-06: instead of
//! LibRedirect and FreeTube).
//!
//! Game Companion's own small Brave extension (browser/brave-extension)
//! turns YouTube links and embedded videos into a video id and hands it on
//! with Chromium's native messaging: Brave starts this program with the
//! extension's origin as its argument, writes one message to its stdin and
//! reads one answer. This program then passes the id to the running copy
//! over its socket (src/instance.rs) and ends at once; when no copy runs it
//! starts one that plays the video. Nothing here leaves the computer.
//!
//! The switch in Settings → Streams → YouTube writes (or removes) the small
//! file that tells Brave where this program is.

use serde_json::{json, Value};
use std::io::{Read, Write};
use std::path::{Path, PathBuf};
use std::sync::Mutex;

/// The name Brave knows the host by.
pub const HOST_NAME: &str = "io.github.xzero3007.game_companion";

/// The extension's id, fixed by the public key in its manifest.json.
pub const EXTENSION_ID: &str = "dnpaojfplahphdfbdhmjbkfjdeajgmld";

/// The largest message taken from Brave (one id is about 30 bytes).
const MAX_MESSAGE: u32 = 4096;

/// A video asked for before QML could take it (a start with `--open`, or a
/// link from Brave while the app was starting).
static PENDING: Mutex<Option<String>> = Mutex::new(None);

/// Keeps a video to play until QML takes it.
pub fn set_pending(id: String) {
    if let Ok(mut slot) = PENDING.lock() {
        *slot = Some(id);
    }
}

/// The video waiting to play, once.
pub fn take_pending() -> Option<String> {
    PENDING.lock().ok().and_then(|mut slot| slot.take())
}

/// Whether Brave started this program as the extension's host.
pub fn is_host_call(args: &[String]) -> bool {
    args.iter().skip(1).any(|a| a == "--browser-host" || a.starts_with("chrome-extension://"))
}

/// A video to play given on the command line: `--open <link or id>` or a
/// YouTube link alone.
pub fn video_from_args(args: &[String]) -> Option<String> {
    let mut rest = args.iter().skip(1);
    while let Some(a) = rest.next() {
        if a == "--open" {
            // An id given here is one: Brave's host passes the id it checked
            // (`video_id_of` alone would take a bare id for a search word
            // unless it looks random, and real ids need not: QA, 0.8.127).
            return rest.next().and_then(|v| {
                let v = v.trim();
                if crate::streams::valid_video_id(v) {
                    Some(v.to_string())
                } else {
                    crate::streams::video_id_of(v)
                }
            });
        }
        if a.starts_with("http") {
            if let Some(id) = crate::streams::video_id_of(a) {
                return Some(id);
            }
        }
    }
    None
}

/// The host: one message in, one answer out.
pub fn host_main() -> i32 {
    let mut input = std::io::stdin().lock();
    let answer = match read_message(&mut input) {
        Ok(message) => answer(&message, &crate::instance::runtime_dir(), start_with_video),
        Err(e) => json!({ "ok": false, "error": e }),
    };
    let mut out = std::io::stdout().lock();
    if write_message(&mut out, &answer).is_err() {
        return 1;
    }
    0
}

/// Reads one native message: its length (4 bytes, this machine's order)
/// and its JSON.
fn read_message(input: &mut impl Read) -> Result<Value, String> {
    let mut len = [0u8; 4];
    input.read_exact(&mut len).map_err(|_| "no message".to_string())?;
    let len = u32::from_ne_bytes(len);
    if len > MAX_MESSAGE {
        return Err("message too long".into());
    }
    let mut body = vec![0u8; len as usize];
    input.read_exact(&mut body).map_err(|_| "message cut short".to_string())?;
    serde_json::from_slice(&body).map_err(|_| "not JSON".to_string())
}

fn write_message(out: &mut impl Write, value: &Value) -> std::io::Result<()> {
    let body = value.to_string();
    out.write_all(&(body.len() as u32).to_ne_bytes())?;
    out.write_all(body.as_bytes())?;
    out.flush()
}

/// What to answer: `{"open": id}` hands the video to the running copy (or
/// starts one with it); `{"ping": true}` only says the host is there.
fn answer(message: &Value, dir: &Path, start: impl Fn(&str) -> Result<(), String>) -> Value {
    if message.get("ping").is_some() {
        return json!({ "ok": true, "version": env!("CARGO_PKG_VERSION") });
    }
    let Some(id) = message.get("open").and_then(Value::as_str) else {
        return json!({ "ok": false, "error": "unknown request" });
    };
    if !crate::streams::valid_video_id(id) {
        return json!({ "ok": false, "error": "not a YouTube video" });
    }
    if crate::instance::ask_to_open(dir, id) {
        return json!({ "ok": true });
    }
    match start(id) {
        Ok(()) => json!({ "ok": true, "started": true }),
        Err(e) => json!({ "ok": false, "error": e }),
    }
}

/// Starts Game Companion with the video, in a process group of its own so
/// that it outlives this host and Brave's handling of it.
fn start_with_video(id: &str) -> Result<(), String> {
    use std::os::unix::process::CommandExt;
    let exe = own_program();
    let mut command = std::process::Command::new(&exe);
    command
        .arg("--open")
        .arg(id)
        .stdin(std::process::Stdio::null())
        .stdout(std::process::Stdio::null())
        .stderr(std::process::Stdio::null())
        .process_group(0);
    if let Some(home) = std::env::var_os("HOME") {
        command.current_dir(home);
    }
    // Not waited for: the app runs on after this host ends (init takes it).
    command.spawn().map(drop).map_err(|e| format!("could not start Game Companion: {e}"))
}

/// This program's path; the installed one while it was replaced by an
/// update (the kernel then names it "… (deleted)").
fn own_program() -> PathBuf {
    // The test build leaves Brave's link pointing at the normal app.
    if crate::updater::test_build() {
        return PathBuf::from("/usr/bin/game-companion");
    }
    let exe = std::env::current_exe().unwrap_or_else(|_| PathBuf::from("/usr/bin/game-companion"));
    match exe.to_str().and_then(|s| s.strip_suffix(" (deleted)")) {
        Some(path) => PathBuf::from(path),
        None => exe,
    }
}

/// Brave's profile folders: every folder in `BraveSoftware` (Brave-Browser,
/// its Beta and Nightly, Brave Origin's own: MN uses Brave Origin, whose
/// profile is not Brave-Browser, 0.8.93), and Brave-Browser always.
fn brave_dirs(config: &Path) -> Vec<PathBuf> {
    let root = config.join("BraveSoftware");
    let mut dirs = vec![root.join("Brave-Browser")];
    if let Ok(entries) = std::fs::read_dir(&root) {
        let mut found: Vec<PathBuf> = entries
            .flatten()
            .filter(|e| e.file_type().is_ok_and(|k| k.is_dir()))
            .map(|e| e.path())
            .filter(|p| !dirs.contains(p))
            .collect();
        found.sort();
        dirs.extend(found);
    }
    dirs
}

fn config_dir() -> Option<PathBuf> {
    std::env::var_os("XDG_CONFIG_HOME")
        .map(PathBuf::from)
        .filter(|p| p.is_absolute())
        .or_else(|| std::env::var_os("HOME").map(|h| PathBuf::from(h).join(".config")))
}

fn host_file(profile: &Path) -> PathBuf {
    profile.join("NativeMessagingHosts").join(format!("{HOST_NAME}.json"))
}

/// The file that tells Brave where the host is.
fn host_manifest(program: &Path) -> String {
    let value = json!({
        "name": HOST_NAME,
        "description": "Game Companion: plays YouTube links from Brave",
        "path": program,
        "type": "stdio",
        "allowed_origins": [format!("chrome-extension://{EXTENSION_ID}/")],
    });
    serde_json::to_string_pretty(&value).unwrap_or_default() + "\n"
}

/// Whether Brave knows the host.
pub fn is_on() -> bool {
    config_dir().is_some_and(|c| is_on_in(&c))
}

fn is_on_in(config: &Path) -> bool {
    brave_dirs(config).iter().any(|profile| host_file(profile).is_file())
}

/// While on, writes the host file again: into a Brave profile made since,
/// and with this program's path (called at start).
pub fn refresh() -> Result<(), String> {
    if is_on() {
        set_on(true)?;
    }
    Ok(())
}

/// Writes (on) or removes (off) the host file in Brave's profile folders.
pub fn set_on(on: bool) -> Result<(), String> {
    let config = config_dir().ok_or("no home folder")?;
    set_on_in(&config, on, &own_program())
}

fn set_on_in(config: &Path, on: bool, program: &Path) -> Result<(), String> {
    for profile in brave_dirs(config) {
        let file = host_file(&profile);
        if on {
            let dir = file.parent().ok_or("no folder")?;
            std::fs::create_dir_all(dir).map_err(|e| format!("{}: {e}", dir.display()))?;
            std::fs::write(&file, host_manifest(program)).map_err(|e| format!("{}: {e}", file.display()))?;
        } else {
            match std::fs::remove_file(&file) {
                Ok(()) => {}
                Err(e) if e.kind() == std::io::ErrorKind::NotFound => {}
                Err(e) => return Err(format!("{}: {e}", file.display())),
            }
        }
    }
    Ok(())
}

/// Where the shipped extension is: installed, else (development) the
/// repository's.
fn shipped_extension_dir() -> Option<PathBuf> {
    let installed = Path::new("/usr/share/game-companion/brave-extension");
    if installed.is_dir() {
        return Some(installed.to_path_buf());
    }
    let repo = Path::new(env!("CARGO_MANIFEST_DIR")).join("browser/brave-extension");
    repo.is_dir().then_some(repo)
}

/// Chromium's own files in an unpacked extension (its rule index).
const CHROMIUM_FILES: &str = "_metadata";

/// The folder Brave loads the extension from: the user's own copy of the
/// shipped one. Brave cannot load it from /usr/share: Chromium writes its
/// rule index (`_metadata`) into an unpacked extension's folder, and fails
/// with "Internal error while parsing rules" where it may not (QA,
/// 2026-12-06, 0.8.92).
fn user_extension_dir() -> Option<PathBuf> {
    std::env::var_os("XDG_DATA_HOME")
        .map(PathBuf::from)
        .filter(|p| p.is_absolute())
        .or_else(|| std::env::var_os("HOME").map(|h| PathBuf::from(h).join(".local/share")))
        .map(|d| d.join("game-companion/brave-extension"))
}

/// Brings the user's copy in step with the shipped extension and gives its
/// folder. Only files that differ are written; files gone from the shipped
/// one go; Chromium's index goes when anything changed (Brave makes it
/// again).
pub fn extension_dir() -> Result<PathBuf, String> {
    let from = shipped_extension_dir().ok_or("the extension is not installed")?;
    let to = user_extension_dir().ok_or("no home folder")?;
    sync_extension(&from, &to)?;
    Ok(to)
}

fn sync_extension(from: &Path, to: &Path) -> Result<(), String> {
    let err = |p: &Path, e: std::io::Error| format!("{}: {e}", p.display());
    let mut changed = false;
    let mut wanted = std::collections::HashSet::new();
    let mut stack = vec![PathBuf::new()];
    while let Some(rel) = stack.pop() {
        let dir = from.join(&rel);
        std::fs::create_dir_all(to.join(&rel)).map_err(|e| err(&to.join(&rel), e))?;
        for entry in std::fs::read_dir(&dir).map_err(|e| err(&dir, e))? {
            let entry = entry.map_err(|e| err(&dir, e))?;
            let name = entry.file_name();
            if name == CHROMIUM_FILES {
                continue;
            }
            let rel = rel.join(&name);
            let kind = entry.file_type().map_err(|e| err(&entry.path(), e))?;
            if kind.is_dir() {
                stack.push(rel.clone());
            } else if kind.is_file() {
                let bytes = std::fs::read(entry.path()).map_err(|e| err(&entry.path(), e))?;
                let target = to.join(&rel);
                if std::fs::read(&target).ok().as_deref() != Some(bytes.as_slice()) {
                    std::fs::write(&target, &bytes).map_err(|e| err(&target, e))?;
                    changed = true;
                }
            }
            wanted.insert(rel);
        }
    }
    // What the shipped extension no longer has.
    let mut stack = vec![PathBuf::new()];
    while let Some(rel) = stack.pop() {
        let Ok(entries) = std::fs::read_dir(to.join(&rel)) else { continue };
        for entry in entries.flatten() {
            let name = entry.file_name();
            if rel.as_os_str().is_empty() && name == CHROMIUM_FILES {
                continue;
            }
            let rel = rel.join(&name);
            if wanted.contains(&rel) {
                if entry.file_type().is_ok_and(|k| k.is_dir()) {
                    stack.push(rel);
                }
                continue;
            }
            let path = entry.path();
            let removed = if entry.file_type().is_ok_and(|k| k.is_dir()) { std::fs::remove_dir_all(&path) } else { std::fs::remove_file(&path) };
            removed.map_err(|e| err(&path, e))?;
            changed = true;
        }
    }
    if changed {
        let _ = std::fs::remove_dir_all(to.join(CHROMIUM_FILES));
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    fn scratch(name: &str) -> PathBuf {
        let dir = std::env::temp_dir().join(format!("gc-browser-{name}-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        std::fs::create_dir_all(&dir).unwrap();
        dir
    }

    fn args(a: &[&str]) -> Vec<String> {
        std::iter::once("game-companion").chain(a.iter().copied()).map(String::from).collect()
    }

    #[test]
    fn brave_starts_the_host() {
        assert!(is_host_call(&args(&["chrome-extension://dnpaojfplahphdfbdhmjbkfjdeajgmld/"])));
        assert!(is_host_call(&args(&["--browser-host"])));
        assert!(!is_host_call(&args(&["--hidden"])));
        assert!(!is_host_call(&args(&[])));
    }

    #[test]
    fn a_video_on_the_command_line() {
        assert_eq!(video_from_args(&args(&["--open", "dQw4w9WgXcQ"])).as_deref(), Some("dQw4w9WgXcQ"));
        // Any valid id, also one a typed search word could look like.
        assert_eq!(video_from_args(&args(&["--open", "bbbbbbbbbbb"])).as_deref(), Some("bbbbbbbbbbb"));
        assert_eq!(video_from_args(&args(&["--open", "abcdefghijk"])).as_deref(), Some("abcdefghijk"));
        assert_eq!(video_from_args(&args(&["--open", "too short"])), None);
        assert_eq!(video_from_args(&args(&["https://youtu.be/dQw4w9WgXcQ?t=3"])).as_deref(), Some("dQw4w9WgXcQ"));
        assert_eq!(video_from_args(&args(&["--open", "https://example.com/watch?v=dQw4w9WgXcQ"])), None);
        assert_eq!(video_from_args(&args(&["--hidden"])), None);
    }

    #[test]
    fn messages_go_both_ways() {
        let mut buf = Vec::new();
        write_message(&mut buf, &json!({ "open": "dQw4w9WgXcQ" })).unwrap();
        assert_eq!(read_message(&mut buf.as_slice()).unwrap(), json!({ "open": "dQw4w9WgXcQ" }));
        // Too long, cut short, not JSON.
        let mut long = (MAX_MESSAGE + 1).to_ne_bytes().to_vec();
        long.extend(vec![b' '; 10]);
        assert!(read_message(&mut long.as_slice()).is_err());
        assert!(read_message(&mut [5u8, 0, 0, 0, b'{'].as_slice()).is_err());
        assert!(read_message(&mut [2u8, 0, 0, 0, b'h', b'i'].as_slice()).is_err());
        assert!(read_message(&mut [].as_slice()).is_err());
    }

    #[test]
    fn the_host_hands_on_or_starts() {
        let dir = scratch("host");
        let started = std::cell::RefCell::new(Vec::new());
        let start = |id: &str| {
            started.borrow_mut().push(id.to_string());
            Ok(())
        };
        assert_eq!(answer(&json!({ "ping": true }), &dir, start)["ok"], true);
        assert_eq!(answer(&json!({ "open": "bad" }), &dir, start)["ok"], false);
        assert_eq!(answer(&json!({ "other": 1 }), &dir, start)["ok"], false);
        assert!(started.borrow().is_empty());
        // Nobody runs: a copy is started with the video.
        let a = answer(&json!({ "open": "dQw4w9WgXcQ" }), &dir, start);
        assert_eq!((a["ok"].clone(), a["started"].clone()), (json!(true), json!(true)));
        assert_eq!(*started.borrow(), ["dQw4w9WgXcQ"]);
        // A copy runs: it gets the video.
        let listener = crate::instance::bind(&dir).unwrap();
        let a = answer(&json!({ "open": "dQw4w9WgXcQ" }), &dir, start);
        assert_eq!(a, json!({ "ok": true }));
        assert_eq!(started.borrow().len(), 1);
        let (mut stream, _) = listener.accept().unwrap();
        let mut got = String::new();
        stream.read_to_string(&mut got).unwrap();
        assert_eq!(got, "open dQw4w9WgXcQ\n");
        // Starting failed: said so.
        drop(listener);
        crate::instance::remove_socket(&dir);
        let a = answer(&json!({ "open": "dQw4w9WgXcQ" }), &dir, |_| Err("no".into()));
        assert_eq!(a["error"], "no");
    }

    #[test]
    fn the_switch_writes_and_removes_the_host_file() {
        let config = scratch("switch");
        std::fs::create_dir_all(config.join("BraveSoftware/Brave-Browser-Beta")).unwrap();
        std::fs::create_dir_all(config.join("BraveSoftware/Brave-Origin")).unwrap();
        assert!(!is_on_in(&config));
        set_on_in(&config, true, Path::new("/usr/bin/game-companion")).unwrap();
        assert!(is_on_in(&config));
        for profile in ["Brave-Browser", "Brave-Browser-Beta", "Brave-Origin"] {
            let file = host_file(&config.join("BraveSoftware").join(profile));
            let v: Value = serde_json::from_str(&std::fs::read_to_string(file).unwrap()).unwrap();
            assert_eq!(v["name"], HOST_NAME);
            assert_eq!(v["path"], "/usr/bin/game-companion");
            assert_eq!(v["allowed_origins"], json!([format!("chrome-extension://{EXTENSION_ID}/")]));
        }
        assert!(!config.join("BraveSoftware/Brave-Browser-Nightly").exists(), "only where it is installed");
        set_on_in(&config, false, Path::new("/x")).unwrap();
        assert!(!is_on_in(&config));
        assert!(!host_file(&config.join("BraveSoftware/Brave-Browser-Beta")).exists());
        assert!(!host_file(&config.join("BraveSoftware/Brave-Origin")).exists());
        // On in Brave Origin's profile alone counts as on.
        set_on_in(&config, true, Path::new("/x")).unwrap();
        std::fs::remove_file(host_file(&config.join("BraveSoftware/Brave-Browser"))).unwrap();
        assert!(is_on_in(&config));
        set_on_in(&config, false, Path::new("/x")).unwrap();
        // Off twice is fine.
        set_on_in(&config, false, Path::new("/x")).unwrap();
    }

    /// Standard base64 (the key's alphabet), for this test only.
    fn base64(text: &str) -> Vec<u8> {
        const ABC: &[u8] = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
        let mut out = Vec::new();
        let (mut acc, mut bits) = (0u32, 0);
        for c in text.bytes().filter(|&c| c != b'=') {
            acc = (acc << 6) | ABC.iter().position(|&a| a == c).unwrap() as u32;
            bits += 6;
            if bits >= 8 {
                bits -= 8;
                out.push((acc >> bits) as u8);
            }
        }
        out
    }

    #[test]
    fn the_extension_is_copied_where_brave_may_write() {
        use std::os::unix::fs::PermissionsExt;
        let root = scratch("copy");
        let (from, to) = (root.join("shipped"), root.join("user/brave-extension"));
        std::fs::create_dir_all(from.join("icons")).unwrap();
        std::fs::write(from.join("manifest.json"), "{}").unwrap();
        std::fs::write(from.join("icons/16.png"), "png").unwrap();
        // Read only, as under /usr/share.
        for p in [from.join("manifest.json"), from.join("icons/16.png")] {
            std::fs::set_permissions(&p, std::fs::Permissions::from_mode(0o444)).unwrap();
        }
        sync_extension(&from, &to).unwrap();
        assert_eq!(std::fs::read_to_string(to.join("icons/16.png")).unwrap(), "png");
        // Brave's index and the copy stay while nothing changed.
        std::fs::create_dir_all(to.join("_metadata/generated_indexed_rulesets")).unwrap();
        sync_extension(&from, &to).unwrap();
        assert!(to.join("_metadata").is_dir());
        assert!(std::fs::metadata(to.join("manifest.json")).unwrap().permissions().mode() & 0o200 != 0, "writable copy");
        // A new version: changed and gone files follow, the index goes.
        std::fs::set_permissions(from.join("manifest.json"), std::fs::Permissions::from_mode(0o644)).unwrap();
        std::fs::write(from.join("manifest.json"), "{\"v\":2}").unwrap();
        std::fs::remove_file(from.join("icons/16.png")).unwrap();
        std::fs::write(to.join("old.js"), "x").unwrap();
        sync_extension(&from, &to).unwrap();
        assert_eq!(std::fs::read_to_string(to.join("manifest.json")).unwrap(), "{\"v\":2}");
        assert!(!to.join("icons/16.png").exists());
        assert!(!to.join("old.js").exists());
        assert!(!to.join("_metadata").exists());
        // Chromium's index in the shipped folder is never copied.
        std::fs::create_dir_all(from.join("_metadata")).unwrap();
        std::fs::write(from.join("_metadata/x"), "x").unwrap();
        sync_extension(&from, &to).unwrap();
        assert!(!to.join("_metadata").exists());
    }

    #[test]
    fn the_extension_carries_the_id_named_here() {
        let dir = Path::new(env!("CARGO_MANIFEST_DIR")).join("browser/brave-extension");
        let manifest: Value = serde_json::from_str(&std::fs::read_to_string(dir.join("manifest.json")).unwrap()).unwrap();
        let key = manifest["key"].as_str().unwrap();
        let der = base64(key);
        use sha2::Digest;
        let hash = sha2::Sha256::digest(der);
        let id: String = hash[..16].iter().flat_map(|b| [b >> 4, b & 15]).map(|n| (b'a' + n) as char).collect();
        assert_eq!(id, EXTENSION_ID);
        // The same id and host name in the extension's code.
        let rules = std::fs::read_to_string(dir.join("rules.json")).unwrap();
        assert!(rules.contains(EXTENSION_ID));
        // Chromium refuses a rule whose pattern needs more than 2 KB, and
        // `[-\w]{11}` (case blind) already does: the pages check the id.
        let rules: Value = serde_json::from_str(&rules).unwrap();
        for rule in rules.as_array().unwrap() {
            let filter = rule["condition"]["regexFilter"].as_str().unwrap();
            assert!(!filter.contains('{'), "{filter}");
        }
        let worker = std::fs::read_to_string(dir.join("common.js")).unwrap();
        assert!(worker.contains(HOST_NAME));
    }
}
