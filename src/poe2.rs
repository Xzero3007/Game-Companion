//! Path of Exile 2's price check (the person's choice, 2026-11-15: Exiled
//! Exchange 2 rebuilt so it works reliably on KDE Wayland). Exiled Exchange
//! 2's own parser and trade requests run in QML (`qml/poe2/ee2kit.js`, made
//! by `tools/poe2-ee2/build.mjs`); this side does what QML must not:
//!
//! - the trade site's requests (www.pathofexile.com/api/trade2/ only,
//!   curl in the background, its rate limits kept: a 429 stops every
//!   request until its wait is over),
//! - EE2's item and stat data (data/poe2, read only),
//! - the clipboard: the game copies an item's text itself when the person
//!   presses Ctrl+C over it. PoE 2 through Proton runs in XWayland (an X
//!   client is told of every change, XFixes) or, with
//!   `PROTON_ENABLE_WAYLAND=1`, as a Wayland window (`clip_wayland`). Only
//!   texts that look like an item go to QML; nothing is ever sent to the
//!   game.

use std::io::Write;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::sync::Mutex;
use std::time::{Duration, Instant};

/// The only host asked, and the only part of it.
pub const TRADE_API: &str = "https://www.pathofexile.com/api/trade2/";

/// Whether an address may be asked: the trade site's API, a plain path and
/// query (no `..`, no fragment, no other host or port).
/// poe.ninja's PoE 2 economy (MN, 2026-11-15: prices, on by default and
/// switchable): read only, GET, no cookies.
pub const NINJA_API: &str = "https://poe.ninja/poe2/api/economy/";

/// Only poe.ninja's PoE 2 economy answers (leagues, the exchange's and the
/// stash overviews).
pub fn ninja_allowed(url: &str) -> bool {
    let Some(rest) = url.strip_prefix(NINJA_API) else { return false };
    let path = rest.split('?').next().unwrap_or("");
    let first = path.split('/').next().unwrap_or("");
    ["leagues", "exchange", "stash"].contains(&first) && plain(rest)
}

fn plain(rest: &str) -> bool {
    !rest.contains("..") && !rest.contains('#') && !rest.contains('\\') && !rest.chars().any(|c| c.is_control() || c == ' ')
}

pub fn allowed(url: &str) -> bool {
    let Some(rest) = url.strip_prefix(TRADE_API) else { return false };
    let path = rest.split('?').next().unwrap_or("");
    let first = path.split('/').next().unwrap_or("");
    ["search", "fetch", "exchange", "data"].contains(&first) && plain(rest)
}

/// The game's item pictures (the addresses EE2's item data and the trade
/// site's listings carry), kept on disk once fetched (MN, 2026-12-20).
pub const ICONS: &str = "https://web.poecdn.com/gen/image/";

/// The file name an item picture is kept under, if its address is one of
/// the game's: `<ICONS><base64url>/<hex>/<Name>.png` gives `<hex>-<Name>.png`.
pub fn icon_name(url: &str) -> Option<String> {
    let rest = url.strip_prefix(ICONS)?;
    if url.len() > 600 {
        return None;
    }
    let mut parts = rest.split('/');
    let (params, hash, file) = (parts.next()?, parts.next()?, parts.next()?);
    if parts.next().is_some() {
        return None;
    }
    // A space in a name comes as %20 ("The%20Auspex.png"); nothing else is encoded.
    let stem = file.strip_suffix(".png")?.replace("%20", "_");
    let stem = stem.as_str();
    let word = |s: &str, extra: &str| !s.is_empty() && s.chars().all(|c| c.is_ascii_alphanumeric() || extra.contains(c));
    (word(params, "_-") && word(hash, "") && hash.len() <= 32 && word(stem, "_-") && stem.len() <= 96).then(|| format!("{hash}-{stem}.png"))
}

/// Where the pictures are kept: ~/.cache/game-companion/poe2/icons.
pub fn icon_dir() -> Option<PathBuf> {
    let base = std::env::var_os("XDG_CACHE_HOME")
        .map(PathBuf::from)
        .filter(|p| p.is_absolute())
        .or_else(|| std::env::var_os("HOME").map(|h| PathBuf::from(h).join(".cache")))?;
    Some(base.join("game-companion").join("poe2").join("icons"))
}

/// The kept picture's file, if it is there.
pub fn icon_file(url: &str) -> Option<PathBuf> {
    let path = icon_dir()?.join(icon_name(url)?);
    path.is_file().then_some(path)
}

/// Downloads a picture once and keeps it: a PNG of at most 1 MB, no
/// redirect followed, nothing sent but the request.
pub fn fetch_icon(url: &str) -> Result<PathBuf, String> {
    let name = icon_name(url).ok_or("not an item picture")?;
    let dir = icon_dir().ok_or("no cache folder")?;
    let config = format!(
        "fail\nsilent\nshow-error\nproto = \"=https\"\nmax-time = 20\nconnect-timeout = 10\nmax-filesize = 1048576\nurl = {}\n",
        crate::streams::curl_quote(url)
    );
    let bytes = crate::streams::curl_with(&["-q"], &config, std::time::Duration::from_secs(25))?;
    if !crate::market::is_png(&bytes) {
        return Err("not a picture".into());
    }
    std::fs::create_dir_all(&dir).map_err(|e| e.to_string())?;
    let path = dir.join(&name);
    let tmp = dir.join(format!("{name}.tmp"));
    std::fs::write(&tmp, &bytes).map_err(|e| e.to_string())?;
    std::fs::rename(&tmp, &path).map_err(|e| e.to_string())?;
    Ok(path)
}

/// How many pictures are kept and their size in bytes.
pub fn icons_kept() -> (u64, u64) {
    let Some(Ok(dir)) = icon_dir().map(std::fs::read_dir) else { return (0, 0) };
    dir.flatten()
        .filter(|e| e.file_name().to_string_lossy().ends_with(".png"))
        .filter_map(|e| e.metadata().ok())
        .fold((0, 0), |(n, size), m| (n + 1, size + m.len()))
}

/// Removes the kept pictures (they are fetched again when next shown).
pub fn icons_clear() {
    let Some(Ok(dir)) = icon_dir().map(std::fs::read_dir) else { return };
    for entry in dir.flatten() {
        let name = entry.file_name().to_string_lossy().to_string();
        if name.ends_with(".png") || name.ends_with(".png.tmp") {
            let _ = std::fs::remove_file(entry.path());
        }
    }
}

/// The folder with EE2's data: $GC_POE2_DATA, the installed one, else (a
/// build run from the repository) the repository's.
pub fn data_dir() -> Option<PathBuf> {
    if let Some(dir) = std::env::var_os("GC_POE2_DATA") {
        return Some(PathBuf::from(dir));
    }
    let installed = Path::new("/usr/share/game-companion/poe2");
    if installed.is_dir() {
        return Some(installed.to_path_buf());
    }
    let repo = Path::new(env!("CARGO_MANIFEST_DIR")).join("data/poe2");
    repo.is_dir().then_some(repo)
}

/// A data file's text ("" if it is not there). `name` is a relative path
/// of plain parts (`en/items.ndjson`).
pub fn data_file(name: &str) -> String {
    if !data_name_ok(name) {
        return String::new();
    }
    data_dir().and_then(|d| std::fs::read_to_string(d.join(name)).ok()).unwrap_or_default()
}

fn data_name_ok(name: &str) -> bool {
    !name.is_empty()
        && name.len() < 100
        && !name.starts_with('/')
        && name.split('/').all(|p| !p.is_empty() && p != "." && p != "..")
        && name.chars().all(|c| c.is_ascii_alphanumeric() || "/._-".contains(c))
}

/// Whether a copied text is an item from the game (its first lines name
/// the item class or the rarity, in a language EE2's data covers), so that
/// nothing else copied ever reaches QML.
pub fn looks_like_item(text: &str) -> bool {
    const STARTS: [&str; 4] = ["Item Class: ", "Rarity: ", "Gegenstandsklasse: ", "Seltenheit: "];
    text.len() < 64 * 1024
        && text.contains("--------")
        && text.lines().take(2).any(|l| STARTS.iter().any(|s| l.starts_with(s)))
}

/// The trade site's answer: status, headers (names in lower case) and body.
pub struct Answer {
    pub status: u16,
    pub headers: serde_json::Map<String, serde_json::Value>,
    pub body: String,
}

/// When the trade site said to wait (429), the moment that wait ends.
static BLOCKED: Mutex<Option<Instant>> = Mutex::new(None);
/// One request at a time.
static TURN: Mutex<()> = Mutex::new(());

const SPLIT: &str = "\n\u{1}gc-poe2-split\u{1}";

/// Percent-encodes what a browser would before asking: spaces and other
/// bytes not allowed in an address (a league's name such as "Runes of Aldur"
/// comes from EE2 unencoded; Electron's fetch encoded it, curl does not).
pub fn encode_address(url: &str) -> String {
    let mut out = String::with_capacity(url.len());
    for b in url.bytes() {
        if b <= b' ' || b >= 0x7f || b"\"<>\\^`{|}".contains(&b) {
            out.push_str(&format!("%{b:02X}"));
        } else {
            out.push(b as char);
        }
    }
    out
}

/// Asks the trade site (GET, or POST with a JSON body).
pub fn request(method: &str, url: &str, body: &str) -> Result<Answer, String> {
    let url = &encode_address(url);
    if ninja_allowed(url) {
        if method != "GET" {
            return Err("only GET".into());
        }
        return fetch(&curl_config_with(method, url, body, false));
    }
    if !allowed(url) {
        return Err("not the trade site's API".into());
    }
    if method != "GET" && method != "POST" {
        return Err("only GET and POST".into());
    }
    let _turn = TURN.lock().unwrap_or_else(|p| p.into_inner());
    if let Some(until) = *BLOCKED.lock().unwrap_or_else(|p| p.into_inner()) {
        let now = Instant::now();
        if now < until {
            let secs = until.duration_since(now).as_secs() + 1;
            return Ok(Answer {
                status: 429,
                headers: serde_json::Map::new(),
                body: serde_json::json!({ "error": { "code": 3, "message": format!("Rate limit: wait {secs} s") } }).to_string(),
            });
        }
    }
    let answer = fetch(&curl_config(method, url, body))?;
    if answer.status == 429 {
        let wait = answer.headers.get("retry-after").and_then(|v| v.as_str()).and_then(|v| v.trim().parse::<u64>().ok()).unwrap_or(60);
        *BLOCKED.lock().unwrap_or_else(|p| p.into_inner()) = Some(Instant::now() + Duration::from_secs(wait.clamp(1, 3600)));
    }
    Ok(answer)
}

/// Runs curl with `config` on stdin.
fn fetch(config: &str) -> Result<Answer, String> {
    let mut child = crate::ending::spawn(Command::new("curl").args(["-q", "--config", "-"]).stdin(Stdio::piped()).stdout(Stdio::piped()).stderr(Stdio::piped()))
        .map_err(|e| format!("curl did not start: {e}"))?;
    if let Some(mut stdin) = child.stdin.take() {
        stdin.write_all(config.as_bytes()).map_err(|e| e.to_string())?;
    }
    let out = child.wait_with_output().map_err(|e| e.to_string())?;
    if !out.status.success() {
        let err = String::from_utf8_lossy(&out.stderr);
        let line = err.lines().rev().find(|l| !l.trim().is_empty()).unwrap_or("no answer").trim().to_string();
        return Err(line.trim_start_matches("curl: ").chars().take(200).collect());
    }
    parse_output(&String::from_utf8_lossy(&out.stdout))
}

fn curl_config(method: &str, url: &str, body: &str) -> String {
    curl_config_with(method, url, body, true)
}

/// curl's settings; `cookies` only for the trade site (its Cloudflare
/// cookies), never for poe.ninja.
fn curl_config_with(method: &str, url: &str, body: &str, cookies: bool) -> String {
    use crate::streams::curl_quote;
    let mut c = String::from("silent\nshow-error\nproto = \"=https\"\nmax-time = 20\nmax-filesize = 16777216\ncompressed\n");
    c.push_str(&format!("user-agent = {}\n", curl_quote(&format!("GameCompanion/{} (Linux; PoE 2 price check)", env!("CARGO_PKG_VERSION")))));
    c.push_str("header = \"Accept: application/json\"\n");
    if let Some(jar) = cookie_jar().filter(|_| cookies) {
        // The site's own cookies (Cloudflare's), kept for this session only.
        let jar = curl_quote(&jar.to_string_lossy());
        c.push_str(&format!("cookie = {jar}\ncookie-jar = {jar}\n"));
    }
    if method == "POST" {
        c.push_str("header = \"Content-Type: application/json\"\n");
        c.push_str(&format!("data-binary = {}\n", curl_quote(body)));
    }
    c.push_str(&format!("write-out = {}\n", curl_quote(&format!("{SPLIT}%{{http_code}} %{{header_json}}"))));
    // No [] or {} ranges: the address is taken as it is.
    c.push_str("globoff\n");
    c.push_str(&format!("url = {}\n", curl_quote(url)));
    c
}

/// $XDG_RUNTIME_DIR/game-companion-poe2.cookies: gone with the session.
fn cookie_jar() -> Option<PathBuf> {
    let dir = std::env::var_os("XDG_RUNTIME_DIR")?;
    Some(PathBuf::from(dir).join("game-companion-poe2.cookies"))
}

/// The trade site's own pages for a search (opened in the person's browser
/// when they press "Open on the trade site"; MN, 2026-11-15).
pub fn trade_page_ok(url: &str) -> bool {
    const PAGES: [&str; 2] = ["https://www.pathofexile.com/trade2/search/poe2/", "https://www.pathofexile.com/trade2/exchange/poe2/"];
    PAGES.iter().any(|p| url.starts_with(p))
        && url.len() < 16 * 1024
        && url.bytes().all(|b| b.is_ascii_graphic())
        && !url.contains("..")
}

/// Opens a trade page in the desktop's browser (xdg-open, not waited for).
pub fn open_trade_page(url: &str) -> Result<(), String> {
    if !trade_page_ok(url) {
        return Err("not a trade site page".into());
    }
    let mut child = std::process::Command::new("xdg-open")
        .arg(url)
        .stdin(std::process::Stdio::null())
        .stdout(std::process::Stdio::null())
        .stderr(std::process::Stdio::null())
        .spawn()
        .map_err(|e| format!("xdg-open: {e}"))?;
    std::thread::spawn(move || {
        let _ = child.wait();
    });
    Ok(())
}

/// curl's output: the body, then our marker, the status and the headers
/// as JSON (each name with a list of values).
fn parse_output(out: &str) -> Result<Answer, String> {
    let at = out.rfind(SPLIT).ok_or("no answer")?;
    let (body, tail) = out.split_at(at);
    let tail = &tail[SPLIT.len()..];
    let (code, json) = tail.split_once(' ').unwrap_or((tail, "{}"));
    let status: u16 = code.trim().parse().map_err(|_| "no status")?;
    let mut headers = serde_json::Map::new();
    if let Ok(serde_json::Value::Object(map)) = serde_json::from_str::<serde_json::Value>(json.trim()) {
        for (k, v) in map {
            let v = match v {
                serde_json::Value::Array(list) => list.last().and_then(|x| x.as_str()).unwrap_or("").to_string(),
                serde_json::Value::String(s) => s,
                _ => continue,
            };
            headers.insert(k.to_lowercase(), serde_json::Value::String(v));
        }
    }
    Ok(Answer { status, headers, body: body.to_string() })
}

/// One XWayland connection that hears who owns the clipboard (XFixes).
struct ClipboardLink {
    conn: x11rb::rust_connection::RustConnection,
    win: u32,
    clipboard: u32,
    utf8: u32,
    prop: u32,
    root: u32,
    wm_check: u32,
    id_mask: u32,
}

/// Whether two X resource ids belong to the same client connection (the
/// server gives each client its own id base; `mask` is the setup's
/// resource_id_mask).
fn same_client(a: u32, b: u32, mask: u32) -> bool {
    a != 0 && b != 0 && (a & !mask) == (b & !mask)
}

/// The window manager's check window (`_NET_SUPPORTING_WM_CHECK` on the
/// root), read fresh because KWin may have started again; 0 when none.
fn wm_window(link: &ClipboardLink) -> u32 {
    use x11rb::protocol::xproto::{AtomEnum, ConnectionExt as _};
    link.conn
        .get_property(false, link.root, link.wm_check, AtomEnum::WINDOW, 0, 1)
        .ok()
        .and_then(|r| r.reply().ok())
        .and_then(|r| r.value32().and_then(|mut v| v.next()))
        .unwrap_or(0)
}

fn open_clipboard() -> Result<ClipboardLink, String> {
    use x11rb::connection::Connection;
    use x11rb::protocol::xfixes::{ConnectionExt as _, SelectionEventMask};
    use x11rb::protocol::xproto::{ConnectionExt as _, CreateWindowAux, EventMask, WindowClass};

    if std::env::var_os("DISPLAY").is_none() {
        return Err("no XWayland display (DISPLAY is not set)".into());
    }
    let (conn, screen) = x11rb::connect(None).map_err(|e| format!("XWayland: {e}"))?;
    let root = conn.setup().roots[screen].root;
    let win = conn.generate_id().map_err(|e| e.to_string())?;
    conn.create_window(0, win, root, -1, -1, 1, 1, 0, WindowClass::INPUT_ONLY, 0, &CreateWindowAux::new().event_mask(EventMask::PROPERTY_CHANGE))
        .map_err(|e| e.to_string())?;
    let atom = |name: &str| -> Result<u32, String> {
        Ok(conn.intern_atom(false, name.as_bytes()).map_err(|e| e.to_string())?.reply().map_err(|e| e.to_string())?.atom)
    };
    let clipboard = atom("CLIPBOARD")?;
    let utf8 = atom("UTF8_STRING")?;
    let prop = atom("GC_POE2_CLIP")?;
    let wm_check = atom("_NET_SUPPORTING_WM_CHECK")?;
    let id_mask = conn.setup().resource_id_mask;
    conn.xfixes_query_version(5, 0).map_err(|e| e.to_string())?.reply().map_err(|e| format!("XFixes: {e}"))?;
    conn.xfixes_select_selection_input(win, clipboard, SelectionEventMask::SET_SELECTION_OWNER).map_err(|e| e.to_string())?;
    conn.flush().map_err(|e| e.to_string())?;
    Ok(ClipboardLink { conn, win, clipboard, utf8, prop, root, wm_check, id_mask })
}

/// Hears copies until the connection ends; returns why it ended.
fn hear_clipboard(link: &ClipboardLink, on: &impl Fn() -> bool, copied: &impl Fn(String)) -> String {
    use x11rb::connection::Connection;
    use x11rb::protocol::xproto::{AtomEnum, ConnectionExt as _};
    use x11rb::protocol::Event;
    let c = &link.conn;
    loop {
        let event = match c.wait_for_event() {
            Ok(e) => e,
            Err(e) => return format!("XWayland connection ended: {e}"),
        };
        match event {
            Event::XfixesSelectionNotify(e) if e.selection == link.clipboard => {
                // KWin hands the desktop's clipboard over to XWayland each
                // time an X window (the game) gets focus: its own window
                // then owns the clipboard, with the text copied last. That
                // is no new copy in the game (MN 2026-12-17: the price check
                // opened on every Alt+Tab into the game), so only a copy
                // made by an X client other than the window manager counts.
                if on() && same_client(e.owner, wm_window(link), link.id_mask) {
                    crate::log::write("poe2", "clipboard handed over by the window manager (focus change), ignored");
                    continue;
                }
                if on() {
                    let _ = c.convert_selection(link.win, link.clipboard, link.utf8, link.prop, e.selection_timestamp);
                    let _ = c.flush();
                }
            }
            Event::SelectionNotify(e) if e.requestor == link.win => {
                if e.property != link.prop {
                    // The owner gave no text (x11rb::NONE): nothing to read.
                    continue;
                }
                let reply = c.get_property(true, link.win, link.prop, AtomEnum::ANY, 0, 64 * 1024 / 4).ok().and_then(|r| r.reply().ok());
                let _ = c.flush();
                if let Some(r) = reply {
                    if r.type_ == link.utf8 || r.type_ == u32::from(AtomEnum::STRING) {
                        let text = String::from_utf8_lossy(&r.value).replace("\r\n", "\n");
                        if on() {
                            let item = looks_like_item(&text);
                            // Never the text itself: only whether it was an item.
                            crate::log::write("poe2", &format!("copy seen: {} ({} bytes)", if item { "item, checking" } else { "not an item, ignored" }, text.len()));
                            if item && first_heard(&text, false) {
                                copied(text);
                            }
                        }
                    }
                }
            }
            _ => {}
        }
    }
}

/// The last item heard, by which of the two watchers, and when. The desktop
/// bridges a copy between XWayland and Wayland, so both can hear one.
static HEARD: Mutex<Option<(String, bool, Instant)>> = Mutex::new(None);

/// Whether this copy is new: not the one the other watcher has just heard.
fn first_heard(text: &str, wayland: bool) -> bool {
    let mut last = HEARD.lock().unwrap_or_else(|e| e.into_inner());
    if last.as_ref().is_some_and(|(t, w, at)| *w != wayland && t == text && at.elapsed() < Duration::from_secs(2)) {
        return false;
    }
    *last = Some((text.to_string(), wayland, Instant::now()));
    true
}

/// Whether a window is the game's: its title, but not Steam's own window
/// about the game (class "steam"; the game's is "steam_app_…").
fn is_game_window(title: &str, class: &str) -> bool {
    let class = class.to_lowercase();
    title.trim() == "Path of Exile 2" && !class.split('\0').any(|c| c == "steam" || c == "steamwebhelper")
}

/// Whether the game shows an X window (it runs in XWayland): then its copies
/// are heard there, and a change of the Wayland clipboard is none of its.
fn game_in_xwayland() -> bool {
    use x11rb::connection::Connection;
    use x11rb::protocol::xproto::{AtomEnum, ConnectionExt as _};
    if std::env::var_os("DISPLAY").is_none() {
        return false;
    }
    let look = || -> Option<bool> {
        let (c, screen) = x11rb::connect(None).ok()?;
        let root = c.setup().roots[screen].root;
        let atom = |n: &str| Some(c.intern_atom(false, n.as_bytes()).ok()?.reply().ok()?.atom);
        let (list, name) = (atom("_NET_CLIENT_LIST")?, atom("_NET_WM_NAME")?);
        let windows: Vec<u32> = c.get_property(false, root, list, AtomEnum::WINDOW, 0, 4096).ok()?.reply().ok()?.value32()?.collect();
        let text = |w: u32, prop: u32| -> String {
            let got = c.get_property(false, w, prop, AtomEnum::ANY, 0, 256).ok().and_then(|r| r.reply().ok());
            got.map(|r| String::from_utf8_lossy(&r.value).into_owned()).unwrap_or_default()
        };
        Some(windows.into_iter().any(|w| {
            let title = Some(text(w, name)).filter(|t| !t.is_empty()).unwrap_or_else(|| text(w, AtomEnum::WM_NAME.into()));
            is_game_window(&title, &text(w, AtomEnum::WM_CLASS.into()))
        }))
    };
    look().unwrap_or(false)
}

/// Watches the Wayland clipboard for the game's copies when it runs as a
/// native Wayland window (`PROTON_ENABLE_WAYLAND=1`; MN 2026-12-26). Started
/// once; it ends by itself where the desktop offers no data control.
pub fn watch_wayland(on: impl Fn() -> bool + Send + 'static, copied: impl Fn(String) + Send + 'static) {
    static STARTED: std::sync::Once = std::sync::Once::new();
    STARTED.call_once(move || {
        let run = move || loop {
            let end = crate::clip_wayland::hear(
                |by| crate::log::write("poe2", &format!("Wayland clipboard watcher started ({by} data control)")),
                // An X game's copies are not even read here.
                || on() && !game_in_xwayland(),
                |text| {
                    let item = looks_like_item(&text);
                    crate::log::write("poe2", &format!("copy seen (Wayland): {} ({} bytes)", if item { "item, checking" } else { "not an item, ignored" }, text.len()));
                    if item && first_heard(&text, true) {
                        copied(text);
                    }
                },
            );
            match end {
                crate::clip_wayland::End::Never(why) => {
                    crate::log::write("poe2", &format!("no Wayland clipboard watcher: {why}"));
                    return;
                }
                crate::clip_wayland::End::Broken(why) => {
                    crate::log::write("poe2", &format!("Wayland clipboard watcher: {why}; connecting again in 5 s"));
                    std::thread::sleep(Duration::from_secs(5));
                }
            }
        };
        if let Err(e) = std::thread::Builder::new().name("poe2-wl-clip".into()).spawn(run) {
            crate::log::write("poe2", &format!("no Wayland clipboard watcher: {e}"));
        }
    });
}

/// Watches the clipboard on XWayland for the person's own Ctrl+C in the
/// game (nothing is sent to the game). The first connection is made here
/// (its failure is returned); when it ends later (XWayland restarted), the
/// watcher thread connects again by itself, every 5 s while it is wanted,
/// and tells `status` (None = listening, Some(why) = not).
pub fn watch_clipboard(
    on: impl Fn() -> bool + Send + 'static,
    copied: impl Fn(String) + Send + 'static,
    status: impl Fn(Option<String>) + Send + 'static,
) -> Result<(), String> {
    let first = open_clipboard()?;
    std::thread::Builder::new()
        .name("poe2-clipboard".into())
        .spawn(move || {
            let mut link = first;
            loop {
                let why = hear_clipboard(&link, &on, &copied);
                eprintln!("game-companion: PoE 2 clipboard: {why}");
                crate::log::write("poe2", &format!("clipboard watcher: {why}; connecting again every 5 s"));
                status(Some(why));
                link = loop {
                    std::thread::sleep(Duration::from_secs(5));
                    if !on() {
                        continue;
                    }
                    match open_clipboard() {
                        Ok(l) => break l,
                        Err(e) => status(Some(e)),
                    }
                };
                crate::log::write("poe2", "clipboard watcher: connected again");
                status(None);
            }
        })
        .map_err(|e| e.to_string())?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_the_games_pictures() {
        let url = "https://web.poecdn.com/gen/image/WzI1LDE0LHsiZiI6IjJESXRlbXMiLCJ3IjoyfV0/85db93f065/DemonStitcher.png";
        assert_eq!(icon_name(url).as_deref(), Some("85db93f065-DemonStitcher.png"));
        assert!(icon_name("https://web.poecdn.com/gen/image/a_b-c/0f/Some_Name-2.png").is_some());
        assert_eq!(icon_name("https://web.poecdn.com/gen/image/a/98c2/The%20Auspex.png").as_deref(), Some("98c2-The_Auspex.png"));
        for bad in [
            "http://web.poecdn.com/gen/image/a/0f/x.png",
            "https://web.poecdn.com/image/a/0f/x.png",
            "https://web.poecdn.com/gen/image/a/0f/x.jpg",
            "https://web.poecdn.com/gen/image/a/0f/../x.png",
            "https://web.poecdn.com/gen/image/a/0f/b/x.png",
            "https://web.poecdn.com/gen/image/a/0f/x.png?q=1",
            "https://web.poecdn.com/gen/image/a/0%2f/x.png",
            "https://web.poecdn.com/gen/image//0f/x.png",
            "https://web.poecdn.com.evil.example/gen/image/a/0f/x.png",
            "https://evil.example/gen/image/a/0f/x.png",
        ] {
            assert!(icon_name(bad).is_none(), "{bad}");
        }
    }

    #[test]
    fn only_the_trade_api() {
        assert!(allowed("https://www.pathofexile.com/api/trade2/search/Standard"));
        assert!(allowed("https://www.pathofexile.com/api/trade2/search/Rise%20of%20the%20Abyssal"));
        assert!(allowed("https://www.pathofexile.com/api/trade2/fetch/a,b?query=q1"));
        assert!(allowed("https://www.pathofexile.com/api/trade2/data/leagues"));
        assert!(allowed("https://www.pathofexile.com/api/trade2/exchange/Standard"));
        assert!(!allowed("https://www.pathofexile.com/api/trade2/../account"));
        assert!(!allowed("https://www.pathofexile.com/api/trade2/whisper"));
        assert!(!allowed("https://www.pathofexile.com/api/profile"));
        assert!(!allowed("https://www.pathofexile.com.evil.example/api/trade2/search/x"));
        assert!(!allowed("https://www.pathofexile.com:8443/api/trade2/search/x"));
        assert!(!allowed("http://www.pathofexile.com/api/trade2/search/x"));
        assert!(!allowed("https://poe.ninja/api/trade2/search/x"));
        assert!(!allowed("https://www.pathofexile.com/api/trade2/search/x#y"));
        assert!(!allowed("https://www.pathofexile.com/api/trade2/search/a b"));
        // A league with spaces, as EE2 writes it, is encoded first (MN, 0.8.42:
        // "Runes of Aldur" was refused).
        let league = encode_address("https://www.pathofexile.com/api/trade2/search/poe2/Runes of Aldur");
        assert_eq!(league, "https://www.pathofexile.com/api/trade2/search/poe2/Runes%20of%20Aldur");
        assert!(allowed(&league));
        assert_eq!(encode_address("a\"b{c}ä"), "a%22b%7Bc%7D%C3%A4");
        assert!(!allowed(&encode_address("https://www.pathofexile.com/api/trade2/search/../x")));
    }

    #[test]
    fn only_poe_ninjas_poe2_economy() {
        assert!(ninja_allowed("https://poe.ninja/poe2/api/economy/leagues"));
        assert!(ninja_allowed(&encode_address("https://poe.ninja/poe2/api/economy/exchange/current/overview?league=Runes of Aldur&type=Currency")));
        assert!(ninja_allowed("https://poe.ninja/poe2/api/economy/stash/current/item/overview?league=X&type=UniqueArmour"));
        assert!(!ninja_allowed("https://poe.ninja/api/data/currencyoverview"));
        assert!(!ninja_allowed("https://poe.ninja/poe2/api/economy/../../account"));
        assert!(!ninja_allowed("https://poe.ninja/poe2/api/economy/builds"));
        assert!(!ninja_allowed("https://poe.ninja.evil.example/poe2/api/economy/leagues"));
        assert!(!ninja_allowed("http://poe.ninja/poe2/api/economy/leagues"));
        assert!(!allowed("https://poe.ninja/poe2/api/economy/leagues"));
        assert!(!curl_config_with("GET", "https://poe.ninja/poe2/api/economy/leagues", "", false).contains("cookie"));
    }

    #[test]
    fn trade_pages() {
        assert!(trade_page_ok("https://www.pathofexile.com/trade2/search/poe2/Standard?q=%7B%22query%22%3A%7B%7D%7D"));
        assert!(trade_page_ok("https://www.pathofexile.com/trade2/exchange/poe2/Runes%20of%20Aldur/abc123"));
        assert!(!trade_page_ok("https://www.pathofexile.com/account/view-profile"));
        assert!(!trade_page_ok("https://www.pathofexile.com.evil.example/trade2/search/poe2/x"));
        assert!(!trade_page_ok("http://www.pathofexile.com/trade2/search/poe2/x"));
        assert!(!trade_page_ok("https://www.pathofexile.com/trade2/search/poe2/x y"));
        assert!(!trade_page_ok("https://www.pathofexile.com/trade2/search/poe2/../../x"));
    }

    #[test]
    fn data_names() {
        assert!(data_name_ok("en/items.ndjson"));
        assert!(data_name_ok("item-drop.json"));
        assert!(!data_name_ok("../settings.json"));
        assert!(!data_name_ok("/etc/passwd"));
        assert!(!data_name_ok("en//x"));
        assert!(!data_name_ok("en/./x"));
    }

    #[test]
    fn data_is_there() {
        assert!(data_file("en/stats.ndjson").len() > 1000);
        assert!(data_file("de/items.ndjson").len() > 1000);
    }

    #[test]
    fn items_and_other_texts() {
        assert!(looks_like_item("Item Class: Bows\nRarity: Rare\nDire Nock\nRider Bow\n--------\nQuality: +20%"));
        assert!(looks_like_item("Gegenstandsklasse: Bögen\nSeltenheit: Selten\nX\n--------\n"));
        assert!(looks_like_item("Rarity: Gem\nMeta\n--------\n"));
        assert!(!looks_like_item("hello"));
        assert!(!looks_like_item("Item Class: in a chat line without sections"));
        assert!(!looks_like_item("some text\n--------\nItem Class: Bows"));
    }

    #[test]
    fn curl_output() {
        let a = parse_output(&format!("{{\"id\":\"q\"}}{SPLIT}200 {{\"X-Rate-Limit-Ip\":[\"8:10:60\"],\"retry-after\":[\"5\"]}}")).unwrap();
        assert_eq!(a.status, 200);
        assert_eq!(a.body, "{\"id\":\"q\"}");
        assert_eq!(a.headers["x-rate-limit-ip"], "8:10:60");
        assert_eq!(a.headers["retry-after"], "5");
        // A body that holds the marker's start is cut at the last marker.
        let b = parse_output(&format!("a\nb{SPLIT}404 {{}}")).unwrap();
        assert_eq!((b.status, b.body.as_str()), (404, "a\nb"));
        assert!(parse_output("no marker").is_err());
    }

    #[test]
    fn curl_settings() {
        let c = curl_config("POST", "https://www.pathofexile.com/api/trade2/search/Standard", "{\"query\":{}}");
        assert!(c.contains("proto = \"=https\""));
        assert!(c.contains("data-binary = \"{\\\"query\\\":{}}\""));
        assert!(c.contains("Content-Type: application/json"));
        assert!(!c.contains("location"), "never follows a redirect to another host");
    }

    /// Under an X server with xclip: `xvfb-run cargo test --no-default-features
    /// copied_items_are_seen -- --ignored`.
    #[test]
    #[ignore]
    fn copied_items_are_seen() {
        use std::io::Write;
        use std::sync::mpsc;
        let (tx, rx) = mpsc::channel();
        watch_clipboard(|| true, move |t| tx.send(t).unwrap(), |_| {}).expect("watcher");
        std::thread::sleep(std::time::Duration::from_millis(200));
        let copy = |text: &str| {
            let mut c = std::process::Command::new("xclip")
                .args(["-selection", "clipboard", "-loops", "1"])
                .stdin(std::process::Stdio::piped())
                .spawn()
                .expect("xclip");
            c.stdin.take().unwrap().write_all(text.as_bytes()).unwrap();
            c
        };
        let mut chat = copy("just a chat line");
        std::thread::sleep(std::time::Duration::from_millis(500));
        let _ = chat.kill();
        let _ = chat.wait();
        let item = "Item Class: Bows\r\nRarity: Rare\r\nDire Nock\r\nRider Bow\r\n--------\r\nItem Level: 80\r\n";
        let mut item_copy = copy(item);
        let seen = rx.recv_timeout(std::time::Duration::from_secs(5)).expect("the item was not seen");
        assert!(seen.starts_with("Item Class: Bows\nRarity: Rare\n"), "{seen:?}");
        let _ = item_copy.kill();
        let _ = item_copy.wait();
        assert!(rx.try_recv().is_err(), "the chat line was taken for an item");
    }

    #[test]
    fn the_window_managers_ids() {
        let mask = 0x001f_ffff;
        assert!(same_client(0x0060_0004, 0x0060_0a01, mask), "the same client");
        assert!(!same_client(0x0060_0004, 0x0080_0004, mask), "another client");
        assert!(!same_client(0x0060_0004, 0, mask), "no window manager");
    }

    #[test]
    fn one_copy_is_heard_once() {
        assert!(first_heard("a", false), "the game's copy in XWayland");
        assert!(!first_heard("a", true), "the same, bridged to Wayland");
        assert!(first_heard("a", false), "the same item copied again");
        assert!(first_heard("b", true), "another item");
        assert!(first_heard("b", true), "copied again");
    }

    #[test]
    fn the_games_own_window() {
        assert!(is_game_window("Path of Exile 2", "steam_app_2694490\0steam_app_2694490\0"));
        assert!(is_game_window("Path of Exile 2", "pathofexilesteam.exe\0pathofexilesteam.exe\0"), "Proton without Steam's class");
        assert!(!is_game_window("Path of Exile 2", "steamwebhelper\0steam\0"), "Steam's page about the game");
        assert!(!is_game_window("Path of Exile 2 Wiki - Brave", "brave\0Brave\0"));
    }

    /// Owns the clipboard from its own X connection and serves `text`
    /// until dropped; with `wm` it also stands as the window manager
    /// (`_NET_SUPPORTING_WM_CHECK`), like KWin's clipboard bridge.
    fn own_clipboard(text: &'static str, wm: bool) -> std::sync::mpsc::Sender<()> {
        use x11rb::connection::Connection;
        use x11rb::protocol::xproto::*;
        use x11rb::protocol::Event;
        use x11rb::wrapper::ConnectionExt as _;
        let (stop, stopped) = std::sync::mpsc::channel::<()>();
        let (ready, is_ready) = std::sync::mpsc::channel::<()>();
        std::thread::spawn(move || {
            let (c, screen) = x11rb::connect(None).expect("X");
            let root = c.setup().roots[screen].root;
            let win = c.generate_id().unwrap();
            c.create_window(0, win, root, 0, 0, 1, 1, 0, WindowClass::INPUT_ONLY, 0, &CreateWindowAux::new()).unwrap();
            let atom = |n: &str| c.intern_atom(false, n.as_bytes()).unwrap().reply().unwrap().atom;
            let (clipboard, utf8, targets) = (atom("CLIPBOARD"), atom("UTF8_STRING"), atom("TARGETS"));
            if wm {
                let check = atom("_NET_SUPPORTING_WM_CHECK");
                c.change_property32(PropMode::REPLACE, root, check, AtomEnum::WINDOW, &[win]).unwrap();
            }
            // Its own window is not the check window: KWin's bridge has one of its own.
            let owner = c.generate_id().unwrap();
            c.create_window(0, owner, root, 0, 0, 1, 1, 0, WindowClass::INPUT_ONLY, 0, &CreateWindowAux::new()).unwrap();
            c.set_selection_owner(owner, clipboard, x11rb::CURRENT_TIME).unwrap();
            c.flush().unwrap();
            ready.send(()).unwrap();
            while stopped.try_recv().is_err() {
                let Ok(Some(ev)) = c.poll_for_event() else {
                    std::thread::sleep(std::time::Duration::from_millis(10));
                    continue;
                };
                if let Event::SelectionRequest(r) = ev {
                    let property = if r.target == utf8 {
                        c.change_property8(PropMode::REPLACE, r.requestor, r.property, utf8, text.as_bytes()).unwrap();
                        r.property
                    } else if r.target == targets {
                        c.change_property32(PropMode::REPLACE, r.requestor, r.property, AtomEnum::ATOM, &[utf8]).unwrap();
                        r.property
                    } else {
                        x11rb::NONE
                    };
                    let note = SelectionNotifyEvent { response_type: SELECTION_NOTIFY_EVENT, sequence: 0, time: r.time, requestor: r.requestor, selection: r.selection, target: r.target, property };
                    c.send_event(false, r.requestor, EventMask::NO_EVENT, note).unwrap();
                    c.flush().unwrap();
                }
            }
        });
        is_ready.recv().unwrap();
        stop
    }

    /// The clipboard KWin hands to XWayland when the game gets focus is no
    /// copy (MN 2026-12-17). `xvfb-run cargo test --no-default-features
    /// focus_is_no_copy -- --ignored`.
    #[test]
    #[ignore]
    fn focus_is_no_copy() {
        use std::sync::mpsc;
        use std::time::Duration;
        let (tx, rx) = mpsc::channel();
        watch_clipboard(|| true, move |t| tx.send(t).unwrap(), |_| {}).expect("watcher");
        std::thread::sleep(Duration::from_millis(200));
        let item = "Item Class: Bows\nRarity: Rare\nDire Nock\nRider Bow\n--------\nItem Level: 80\n";
        let kwin = own_clipboard(item, true);
        assert!(rx.recv_timeout(Duration::from_secs(2)).is_err(), "the window manager's hand-over was taken for a copy");
        let game = own_clipboard(item, false);
        let seen = rx.recv_timeout(Duration::from_secs(5)).expect("the game's copy was not seen");
        assert!(seen.starts_with("Item Class: Bows\n"), "{seen:?}");
        let _ = (kwin.send(()), game.send(()));
    }

    /// Copies of a Wayland window are heard, and none of them while the game
    /// shows an X window (MN 2026-12-26, `PROTON_ENABLE_WAYLAND=1`). Inside a
    /// Wayland desktop with XWayland and wl-clipboard, e.g. `kwin_wayland
    /// --virtual --xwayland "<test binary> wayland_copies --ignored"`.
    #[test]
    #[ignore]
    fn wayland_copies_are_seen() {
        use std::sync::mpsc;
        use x11rb::connection::Connection;
        use x11rb::protocol::xproto::*;
        use x11rb::wrapper::ConnectionExt as _;
        let copy = |t: &str| assert!(Command::new("wl-copy").arg(t).status().expect("wl-copy").success());
        let item = |n: &str| format!("Item Class: Bows\nRarity: Rare\n{n}\nRider Bow\n--------\nItem Level: 80\n");
        let (tx, rx) = mpsc::channel();
        copy(&item("Before"));
        std::thread::sleep(Duration::from_millis(500));
        watch_wayland(|| true, move |t| tx.send(t).unwrap());
        assert!(rx.recv_timeout(Duration::from_secs(2)).is_err(), "the clipboard's old text is no copy");
        for n in ["One", "Two", "Two"] {
            copy(&item(n));
            let seen = rx.recv_timeout(Duration::from_secs(5)).unwrap_or_else(|_| panic!("{n} was not seen"));
            assert!(seen.contains(n), "{seen:?}");
        }
        copy("only words");
        assert!(rx.recv_timeout(Duration::from_secs(1)).is_err(), "no item");
        // The game as an X window: its copies are the X watcher's.
        let (c, screen) = x11rb::connect(None).expect("X");
        let root = c.setup().roots[screen].root;
        let win = c.generate_id().unwrap();
        c.create_window(0, win, root, 0, 0, 200, 200, 0, WindowClass::INPUT_OUTPUT, 0, &CreateWindowAux::new().background_pixel(c.setup().roots[screen].white_pixel)).unwrap();
        c.change_property8(PropMode::REPLACE, win, AtomEnum::WM_NAME, AtomEnum::STRING, b"Path of Exile 2").unwrap();
        c.change_property8(PropMode::REPLACE, win, AtomEnum::WM_CLASS, AtomEnum::STRING, b"steam_app_2694490\0steam_app_2694490\0").unwrap();
        c.map_window(win).unwrap();
        c.flush().unwrap();
        std::thread::sleep(Duration::from_secs(1));
        assert!(game_in_xwayland(), "the game's X window");
        copy(&item("Three"));
        assert!(rx.recv_timeout(Duration::from_secs(2)).is_err(), "heard although the game is an X window");
    }

    /// The crafting helper's data (tools/poe2-craft/build.py): readable,
    /// credited, with bases and their mods (the rules are tested by
    /// `node tools/poe2-craft-test.js`).
    #[test]
    fn the_crafting_data_is_there() {
        let text = data_file("craft.json");
        let data: serde_json::Value = serde_json::from_str(&text).expect("craft.json");
        assert!(data["source"].as_str().unwrap_or("").contains("Path of Building"));
        assert_eq!(data["bases"]["Spiked Bracers"][0], "Gloves");
        let mods = data["mods"].as_array().expect("mods");
        assert!(mods.len() > 1000);
        assert!(mods.iter().all(|m| m["t"] == "p" || m["t"] == "s"));
        assert!(mods.iter().any(|m| m["g"] == "IncreasedLife"));
    }

    /// The waystone checker's data (tools/poe2-waystones/build.py): readable,
    /// credited, with prefixes and suffixes (the rules are tested by
    /// `node tools/poe2-waystones-test.js`).
    #[test]
    fn the_waystone_data_is_there() {
        // The repo's own file: an installed package's (data_dir prefers it) may be older.
        let text = std::fs::read_to_string(Path::new(env!("CARGO_MANIFEST_DIR")).join("data/poe2/waystones.json")).expect("waystones.json");
        let data: serde_json::Value = serde_json::from_str(&text).expect("waystones.json");
        assert!(data["source"].as_str().unwrap_or("").contains("poe2db.tw"));
        let mods = data["mods"].as_array().expect("mods");
        assert!(mods.len() > 40);
        assert!(mods.iter().all(|m| m["side"] == "prefix" || m["side"] == "suffix"));
        assert!(mods.iter().any(|m| m["lines"][0] == "Players are periodically Cursed with Temporal Chains"));
    }
}
