//! App updates for the phone apps (Android-Handy-APP-Hub#26): that repo is
//! private, so the server fetches its apps' latest releases with the
//! person's read-only token and hands them to the devices. "Wo bin ich?"
//! (MN, 2027-01-01) has a public repo of its own: asked without the token.
//!
//! Off until `GC_TV_SYNC_GITHUB_TOKEN` (or `GC_TV_SYNC_GITHUB_TOKEN_FILE`)
//! is set. Talks to `api.github.com` for those two repos only; the release
//! files come through GitHub's redirect to its download hosts, which get no
//! token. curl does the HTTPS (the image carries it); the token goes to it
//! on stdin, never on its command line, and never into a log or an answer.

use std::collections::HashMap;
use std::fs;
use std::io::{Read, Write};
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::Mutex;
use std::time::Duration;

use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use sha2::{Digest, Sha256};

/// The apps the server knows: (name, release tag, APK file).
pub const APPS: [(&str, &str, &str); 9] = [
    ("tv", "tv-latest", "tv.apk"),
    ("micik", "micik-latest", "micik.apk"),
    ("kartal", "kartal-latest", "kartal.apk"),
    // MN's own Gadgetbridge, built by the hub from his fork (MN, 2026-12-08).
    ("gadgetbridge", "gadgetbridge-latest", "gadgetbridge.apk"),
    // Signed on MN's PC; the app itself has no network, the hub fetches it.
    ("aufgaben", "aufgaben-latest", "aufgaben.apk"),
    // Planned with MN (2026-12-31): no release yet, so they show "no release" until there is one.
    ("hub", "hub-latest", "hub.apk"),
    ("ki", "ki-latest", "ki.apk"),
    ("uebersetzer", "uebersetzer-latest", "uebersetzer.apk"),
    // From its own repo's newest release, v0.1.N with wo-bin-ich-0.1.N.apk (see `numbered`).
    (WO_BIN_ICH, "", ""),
];
const WO_BIN_ICH: &str = "wobinich";
const WO_BIN_ICH_REPO: &str = "Xzero3007/wo-bin-ich-";
/// The repo the apps come from.
const REPO: &str = "Xzero3007/Android-Handy-APP-Hub";
/// An APK at most this big.
pub const MAX_APK: u64 = 200 * 1024 * 1024;
/// update.json at most this big.
const MAX_INFO: u64 = 64 * 1024;
/// How often the server looks.
pub const EVERY: Duration = Duration::from_secs(30 * 60);
/// The hosts GitHub's asset download may redirect to.
const DOWNLOAD_HOSTS: [&str; 2] = ["objects.githubusercontent.com", "release-assets.githubusercontent.com"];

/// Where the requests go: GitHub, or a local stand-in in the tests.
#[derive(Clone)]
pub struct Net {
    pub api: String,
    pub https_only: bool,
}

impl Net {
    pub fn github() -> Self {
        Net { api: "https://api.github.com".into(), https_only: true }
    }

    fn release_url(&self, app: &str, tag: &str) -> String {
        if app == WO_BIN_ICH {
            return format!("{}/repos/{WO_BIN_ICH_REPO}/releases/latest", self.api);
        }
        format!("{}/repos/{REPO}/releases/tags/{tag}", self.api)
    }

    fn asset_prefix(&self, repo: &str) -> String {
        format!("{}/repos/{repo}/releases/assets/", self.api)
    }
}

/// What the server holds of an app: its update.json and the APK's size and hash.
#[derive(Debug, Clone, Default, Serialize, Deserialize, PartialEq)]
#[serde(default)]
pub struct Stored {
    pub app: String,
    #[serde(rename = "versionCode")]
    pub version_code: u64,
    #[serde(rename = "versionName")]
    pub version_name: String,
    pub notes: String,
    pub size: u64,
    pub sha256: String,
    /// Unix seconds.
    pub fetched: u64,
}

impl Stored {
    /// What a device is told (`GET /v1/apps/<app>/update`).
    pub fn answer(&self) -> Value {
        json!({ "app": self.app, "versionCode": self.version_code, "versionName": self.version_name, "notes": self.notes, "size": self.size, "sha256": self.sha256 })
    }
}

/// How the last look went, by app (shown on the admin page).
#[derive(Debug, Clone, Default, Serialize)]
pub struct Status {
    /// Unix seconds of the last look, and the last error ("" none).
    pub tried: u64,
    pub error: String,
}

pub static STATUS: Mutex<Option<HashMap<String, Status>>> = Mutex::new(None);
static RUNNING: AtomicBool = AtomicBool::new(false);

pub fn known(app: &str) -> Option<(&'static str, &'static str, &'static str)> {
    APPS.iter().copied().find(|(a, _, _)| *a == app)
}

/// The token: from the environment or the file it names. Only the
/// characters GitHub's tokens have, so it can't break the header.
pub fn token() -> Option<String> {
    let t = match std::env::var("GC_TV_SYNC_GITHUB_TOKEN").ok().filter(|t| !t.trim().is_empty()) {
        Some(t) => t,
        None => fs::read_to_string(std::env::var_os("GC_TV_SYNC_GITHUB_TOKEN_FILE")?).ok()?,
    };
    let t = t.trim().to_string();
    token_ok(&t).then_some(t)
}

pub fn token_ok(t: &str) -> bool {
    (20..=255).contains(&t.len()) && t.bytes().all(|b| b.is_ascii_alphanumeric() || b == b'_')
}

fn app_dir(dir: &Path, app: &str) -> PathBuf {
    dir.join("apps").join(app)
}

pub fn stored(dir: &Path, app: &str) -> Option<Stored> {
    let s: Stored = serde_json::from_slice(&fs::read(app_dir(dir, app).join("update.json")).ok()?).ok()?;
    app_dir(dir, app).join("app.apk").is_file().then_some(s)
}

pub fn apk_path(dir: &Path, app: &str) -> PathBuf {
    app_dir(dir, app).join("app.apk")
}

/// Whether a redirect goes to one of GitHub's download hosts, over HTTPS.
pub fn download_ok(url: &str) -> bool {
    let Some(rest) = url.strip_prefix("https://") else { return false };
    let host = rest.split(['/', '?', '#']).next().unwrap_or("");
    DOWNLOAD_HOSTS.contains(&host)
}

/// Runs curl with a config on stdin (the token never shows in `ps`);
/// the body goes to `out`. Answers the HTTP code and the redirect.
fn curl(net: &Net, url: &str, token: Option<&str>, accept: &str, out: &Path, max: u64) -> Result<(u16, String), String> {
    let mut config = String::new();
    let q = |s: &str| s.replace('\\', "\\\\").replace('"', "\\\"");
    config.push_str(&format!("url = \"{}\"\n", q(url)));
    config.push_str(&format!("header = \"Accept: {}\"\n", q(accept)));
    config.push_str("header = \"User-Agent: gc-tv-sync\"\n");
    config.push_str("header = \"X-GitHub-Api-Version: 2022-11-28\"\n");
    if let Some(t) = token {
        config.push_str(&format!("header = \"Authorization: Bearer {t}\"\n"));
    }
    config.push_str(&format!("output = \"{}\"\n", q(&out.to_string_lossy())));
    let mut cmd = Command::new("curl");
    cmd.args(["--config", "-", "--silent", "--show-error", "--max-time", "600", "--connect-timeout", "20", "--max-filesize"])
        .arg(max.to_string())
        .args(["--write-out", "%{http_code} %{redirect_url}"]);
    if net.https_only {
        cmd.args(["--proto", "=https"]);
    }
    let mut child = cmd.stdin(Stdio::piped()).stdout(Stdio::piped()).stderr(Stdio::piped()).spawn().map_err(|e| format!("curl: {e}"))?;
    child.stdin.take().ok_or("curl: no stdin")?.write_all(config.as_bytes()).map_err(|e| format!("curl: {e}"))?;
    let o = child.wait_with_output().map_err(|e| format!("curl: {e}"))?;
    let what = String::from_utf8_lossy(&o.stdout).to_string();
    if !o.status.success() {
        let err = String::from_utf8_lossy(&o.stderr).trim().to_string();
        return Err(hide(&format!("download failed: {}", if err.is_empty() { "curl failed".into() } else { err }), token));
    }
    let (code, redirect) = what.split_once(' ').unwrap_or((&what, ""));
    Ok((code.trim().parse().unwrap_or(0), redirect.trim().to_string()))
}

/// Takes the token out of a message, should it be in one.
fn hide(msg: &str, token: Option<&str>) -> String {
    match token {
        Some(t) if !t.is_empty() => msg.replace(t, "…"),
        _ => msg.to_string(),
    }
}

/// Fetches a release asset to `out`: the API answers with a redirect to a
/// download host (asked without the token) or with the file itself.
fn asset(net: &Net, repo: &str, url: &str, token: Option<&str>, out: &Path, max: u64) -> Result<(), String> {
    if !url.starts_with(&net.asset_prefix(repo)) {
        return Err("the release names a file outside the repo".into());
    }
    let (code, redirect) = curl(net, url, token, "application/octet-stream", out, max)?;
    match code {
        200 => Ok(()),
        301 | 302 | 303 | 307 | 308 => {
            if !download_ok(&redirect) && net.https_only {
                return Err("GitHub sent the download somewhere unexpected".into());
            }
            let (code, _) = curl(net, &redirect, None, "application/octet-stream", out, max)?;
            if code == 200 {
                Ok(())
            } else {
                Err(format!("the download answered {code}"))
            }
        }
        401 | 403 => Err("GitHub refused the token (Contents: Read for the repo?)".into()),
        404 => Err("GitHub knows no such file (or the token can't see the repo)".into()),
        c => Err(format!("GitHub answered {c}")),
    }
}

/// The release's assets: name → (API url, size).
pub fn assets(release: &Value) -> HashMap<String, (String, u64)> {
    release
        .get("assets")
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
        .filter_map(|a| Some((a.get("name")?.as_str()?.to_string(), (a.get("url")?.as_str()?.to_string(), a.get("size").and_then(Value::as_u64).unwrap_or(0)))))
        .collect()
}

/// The newest release of a repo whose releases carry only a number: `v0.1.N`, its APK, and N as the version code.
fn numbered(release: &Value) -> Option<(u64, String, String)> {
    let version = release.get("tag_name")?.as_str()?.strip_prefix('v')?;
    let n = version.strip_prefix("0.1.")?;
    if n.is_empty() || n.len() > 9 || !n.bytes().all(|b| b.is_ascii_digit()) || n.starts_with('0') {
        return None;
    }
    Some((n.parse().ok()?, version.to_string(), format!("wo-bin-ich-{version}.apk")))
}

fn sha256_of(path: &Path) -> std::io::Result<(u64, String)> {
    let mut f = fs::File::open(path)?;
    let mut h = Sha256::new();
    let mut buf = vec![0u8; 64 * 1024];
    let mut size = 0u64;
    loop {
        let n = f.read(&mut buf)?;
        if n == 0 {
            break;
        }
        size += n as u64;
        h.update(&buf[..n]);
    }
    Ok((size, h.finalize().iter().map(|b| format!("{b:02x}")).collect()))
}

/// Looks for one app's newer release and keeps it; true if a new APK came.
pub fn fetch_app(net: &Net, dir: &Path, token: &str, app: &str, now: u64) -> Result<bool, String> {
    let (_, tag, apk_name) = known(app).ok_or("unknown app")?;
    let own = app == WO_BIN_ICH;
    // The public repo never gets the token.
    let (repo, token) = if own { (WO_BIN_ICH_REPO, None) } else { (REPO, Some(token)) };
    let folder = app_dir(dir, app);
    fs::create_dir_all(&folder).map_err(|e| e.to_string())?;
    let tmp = folder.join("release.tmp");
    let (code, _) = curl(net, &net.release_url(app, tag), token, "application/vnd.github+json", &tmp, 4 * 1024 * 1024)?;
    let body = fs::read(&tmp).unwrap_or_default();
    let _ = fs::remove_file(&tmp);
    match code {
        200 => {}
        401 | 403 if own => return Err("GitHub refused to answer (asked too often?)".into()),
        404 if own => return Err("no release yet".into()),
        401 | 403 => return Err("GitHub refused the token (Contents: Read for the repo?)".into()),
        404 => return Err(format!("no release {tag} (or the token can't see the repo)")),
        c => return Err(format!("GitHub answered {c}")),
    }
    let release: Value = serde_json::from_slice(&body).map_err(|_| "GitHub's answer is not a release".to_string())?;
    let files = assets(&release);
    let text = |v: &Value, k: &str, max: usize| v.get(k).and_then(Value::as_str).unwrap_or("").chars().filter(|c| *c == '\n' || !c.is_control()).take(max).collect::<String>();
    let (code, version, notes, apk_name) = if own {
        let (code, version, apk) = numbered(&release).ok_or("the newest release is not v0.1.N")?;
        (code, version, text(&release, "body", 4000), apk)
    } else {
        let (info_url, _) = files.get("update.json").ok_or("the release has no update.json")?;
        let info_tmp = folder.join("update.tmp");
        asset(net, repo, info_url, token, &info_tmp, MAX_INFO)?;
        let info: Value = serde_json::from_slice(&fs::read(&info_tmp).unwrap_or_default()).map_err(|_| "update.json is not JSON".to_string())?;
        let _ = fs::remove_file(&info_tmp);
        let code = info.get("versionCode").and_then(Value::as_u64).ok_or("update.json has no versionCode")?;
        (code, text(&info, "versionName", 40), text(&info, "notes", 4000), apk_name.to_string())
    };
    let (apk_url, apk_size) = files.get(&apk_name).ok_or_else(|| format!("the release has no {apk_name}"))?;
    if *apk_size > MAX_APK {
        return Err("the APK is over 200 MB".into());
    }
    let old = stored(dir, app);
    if old.as_ref().is_some_and(|o| o.version_code >= code) {
        return Ok(false);
    }
    let part = folder.join("app.apk.part");
    if let Err(e) = asset(net, repo, apk_url, token, &part, MAX_APK) {
        let _ = fs::remove_file(&part);
        return Err(e);
    }
    let (size, sha256) = sha256_of(&part).map_err(|e| e.to_string())?;
    if size == 0 || size > MAX_APK {
        let _ = fs::remove_file(&part);
        return Err("the APK came empty or too big".into());
    }
    fs::rename(&part, apk_path(dir, app)).map_err(|e| e.to_string())?;
    let s = Stored { app: app.into(), version_code: code, version_name: version, notes, size, sha256, fetched: now };
    crate::write_atomic(&folder.join("update.json"), serde_json::to_string_pretty(&s).unwrap_or_default().as_bytes()).map_err(|e| e.to_string())?;
    Ok(true)
}

/// Looks for every app once (one look at a time); notes how it went.
pub fn fetch_all(net: &Net, dir: &Path, now: u64) {
    let Some(token) = token() else { return };
    if RUNNING.swap(true, Ordering::SeqCst) {
        return;
    }
    for (app, _, _) in APPS {
        let result = fetch_app(net, dir, &token, app, now);
        let error = match &result {
            Ok(true) => {
                let s = stored(dir, app).unwrap_or_default();
                println!("app {app}: version {} ({}) kept", s.version_name, s.version_code);
                String::new()
            }
            Ok(false) => String::new(),
            Err(e) => {
                println!("app {app}: {e}");
                e.clone()
            }
        };
        let mut st = STATUS.lock().unwrap_or_else(|e| e.into_inner());
        st.get_or_insert_with(HashMap::new).insert(app.to_string(), Status { tried: now, error });
    }
    RUNNING.store(false, Ordering::SeqCst);
}

/// The admin page's view: each app's version, last look and last error.
pub fn overview(dir: &Path) -> Value {
    let st = STATUS.lock().unwrap_or_else(|e| e.into_inner()).clone().unwrap_or_default();
    let apps: Vec<Value> = APPS
        .iter()
        .map(|(app, _, _)| {
            let s = stored(dir, app);
            let status = st.get(*app).cloned().unwrap_or_default();
            json!({ "app": app, "versionCode": s.as_ref().map(|s| s.version_code), "versionName": s.as_ref().map(|s| s.version_name.clone()), "fetched": s.as_ref().map(|s| s.fetched), "tried": status.tried, "error": status.error })
        })
        .collect();
    json!({ "configured": token().is_some(), "running": RUNNING.load(Ordering::SeqCst), "apps": apps })
}

/// A `Range: bytes=…` header for a file of `len` bytes: (start, end inclusive).
pub fn range(header: &str, len: u64) -> Option<(u64, u64)> {
    let spec = header.trim().strip_prefix("bytes=")?;
    if spec.contains(',') || len == 0 {
        return None;
    }
    let (a, b) = spec.split_once('-')?;
    let (start, end) = match (a.trim(), b.trim()) {
        ("", n) => {
            let n: u64 = n.parse().ok()?;
            (len.saturating_sub(n), len - 1)
        }
        (s, "") => (s.parse().ok()?, len - 1),
        (s, e) => (s.parse().ok()?, e.parse::<u64>().ok()?.min(len - 1)),
    };
    (start <= end && start < len).then_some((start, end))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_githubs_download_hosts() {
        assert!(download_ok("https://objects.githubusercontent.com/github-production-release-asset/x?sig=1"));
        assert!(download_ok("https://release-assets.githubusercontent.com/a/b"));
        assert!(!download_ok("http://objects.githubusercontent.com/x"));
        assert!(!download_ok("https://objects.githubusercontent.com.evil.example/x"));
        assert!(!download_ok("https://evil.example/objects.githubusercontent.com"));
    }

    #[test]
    fn tokens_are_checked() {
        assert!(token_ok("github_pat_11ABCDEFG0123456789_abcdefghijklmnopqrstuvwxyz"));
        assert!(!token_ok("short"));
        assert!(!token_ok("github_pat_1234567890abcdefghij\r\nX-Evil: 1"));
        assert_eq!(hide("bad github_pat_x123 here", Some("github_pat_x123")), "bad … here");
    }

    #[test]
    fn only_plain_numbers_are_versions() {
        let v = |t: &str| numbered(&json!({ "tag_name": t })).map(|(n, _, apk)| (n, apk));
        assert_eq!(v("v0.1.67"), Some((67, "wo-bin-ich-0.1.67.apk".into())));
        for t in ["unsigniert-v0.1.68", "v0.1.", "v0.1.07", "v0.1.6/../x", "v0.2.1", "v0.1.9999999999", "0.1.67"] {
            assert_eq!(v(t), None, "{t}");
        }
    }

    #[test]
    fn ranges() {
        assert_eq!(range("bytes=0-99", 1000), Some((0, 99)));
        assert_eq!(range("bytes=500-", 1000), Some((500, 999)));
        assert_eq!(range("bytes=-100", 1000), Some((900, 999)));
        assert_eq!(range("bytes=900-5000", 1000), Some((900, 999)));
        assert_eq!(range("bytes=1000-", 1000), None);
        assert_eq!(range("bytes=0-1,5-6", 1000), None);
        assert_eq!(range("items=0-1", 1000), None);
    }

    #[test]
    fn release_assets_are_read() {
        let r = json!({ "assets": [{ "name": "tv.apk", "url": "https://api.github.com/repos/Xzero3007/Android-Handy-APP-Hub/releases/assets/1", "size": 5 }, { "name": "update.json", "url": "u", "size": 1 }] });
        let a = assets(&r);
        assert_eq!(a["tv.apk"].1, 5);
        assert_eq!(a.len(), 2);
        assert!(known("tv").is_some() && known("other").is_none());
        assert_eq!(known("kartal"), Some(("kartal", "kartal-latest", "kartal.apk")));
        assert_eq!(known("gadgetbridge"), Some(("gadgetbridge", "gadgetbridge-latest", "gadgetbridge.apk")));
    }

    /// The whole look against a stand-in GitHub: release, redirect, update.json, APK.
    #[test]
    fn fetches_a_newer_release_once() {
        let server = tiny_http::Server::http("127.0.0.1:0").unwrap();
        let port = server.server_addr().to_ip().unwrap().port();
        let base = format!("http://127.0.0.1:{port}");
        let info = std::sync::Arc::new(Mutex::new(r#"{"app":"tv","versionCode":7,"versionName":"0.7","apkUrl":"x","notes":"New"}"#.to_string()));
        let (b, i) = (base.clone(), info.clone());
        std::thread::spawn(move || {
            for req in server.incoming_requests() {
                let url = req.url().to_string();
                let auth = req.headers().iter().any(|h| h.field.equiv("Authorization"));
                let r = match url.as_str() {
                    "/repos/Xzero3007/Android-Handy-APP-Hub/releases/tags/tv-latest" if auth => tiny_http::Response::from_string(
                        json!({ "assets": [
                            { "name": "tv.apk", "url": format!("{b}/repos/Xzero3007/Android-Handy-APP-Hub/releases/assets/1"), "size": 11 },
                            { "name": "update.json", "url": format!("{b}/repos/Xzero3007/Android-Handy-APP-Hub/releases/assets/2"), "size": 50 }
                        ] })
                        .to_string(),
                    ),
                    "/repos/Xzero3007/Android-Handy-APP-Hub/releases/assets/1" if auth => tiny_http::Response::from_string("").with_status_code(302).with_header(tiny_http::Header::from_bytes("Location", format!("{b}/dl/apk")).unwrap()),
                    "/repos/Xzero3007/Android-Handy-APP-Hub/releases/assets/2" if auth => tiny_http::Response::from_string(i.lock().unwrap().clone()),
                    // The download host gets no token.
                    "/repos/Xzero3007/wo-bin-ich-/releases/latest" if !auth => tiny_http::Response::from_string(
                        json!({ "tag_name": "v0.1.67", "body": "Signed", "assets": [{ "name": "wo-bin-ich-0.1.67.apk", "url": format!("{b}/repos/Xzero3007/wo-bin-ich-/releases/assets/9"), "size": 11 }] }).to_string(),
                    ),
                    "/repos/Xzero3007/wo-bin-ich-/releases/assets/9" if !auth => tiny_http::Response::from_string("").with_status_code(302).with_header(tiny_http::Header::from_bytes("Location", format!("{b}/dl/apk")).unwrap()),
                    "/dl/apk" if !auth => tiny_http::Response::from_string("APK-CONTENT"),
                    _ => tiny_http::Response::from_string("no").with_status_code(404),
                };
                let _ = req.respond(r);
            }
        });
        let dir = std::env::temp_dir().join(format!("gc-tv-sync-apps-{}", std::process::id()));
        let _ = fs::remove_dir_all(&dir);
        let net = Net { api: base, https_only: false };
        let token = "github_pat_0123456789abcdefghij";
        assert!(fetch_app(&net, &dir, token, "tv", 100).unwrap());
        let s = stored(&dir, "tv").unwrap();
        assert_eq!((s.version_code, s.version_name.as_str(), s.notes.as_str(), s.size), (7, "0.7", "New", 11));
        assert_eq!(s.sha256, sha256_of(&apk_path(&dir, "tv")).unwrap().1);
        assert_eq!(fs::read_to_string(apk_path(&dir, "tv")).unwrap(), "APK-CONTENT");
        assert!(!fetch_app(&net, &dir, token, "tv", 200).unwrap(), "the same version is not fetched again");
        *info.lock().unwrap() = r#"{"versionCode":8,"versionName":"0.8"}"#.into();
        assert!(fetch_app(&net, &dir, token, "tv", 300).unwrap());
        assert_eq!(stored(&dir, "tv").unwrap().version_code, 8);
        assert!(fetch_app(&net, &dir, token, "micik", 300).unwrap_err().contains("no release"));
        // "Wo bin ich?": its own public repo, no update.json, and the token stays here.
        assert!(fetch_app(&net, &dir, token, "wobinich", 400).unwrap());
        let s = stored(&dir, "wobinich").unwrap();
        assert_eq!((s.version_code, s.version_name.as_str(), s.notes.as_str(), s.size), (67, "0.1.67", "Signed", 11));
        assert!(!fetch_app(&net, &dir, token, "wobinich", 500).unwrap());
        let _ = fs::remove_dir_all(&dir);
    }
}
