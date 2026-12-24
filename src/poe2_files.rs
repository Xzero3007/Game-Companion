//! PoE 2's files and pages beside the trade site (MN, 2026-12-23): a file
//! picked in the desktop's own dialog (a build file, a picture for the cheat
//! sheets), the pictures kept for the sheets, the class pictures of Path of
//! Building, and builds taken over from a link the person copied. Nothing is
//! asked by itself: a link is loaded once when it is taken over, a class
//! picture once when it is first shown.

use std::collections::HashMap;
use std::io::Read;
use std::path::{Path, PathBuf};
use std::time::Duration;

use zbus::blocking::{Connection, Proxy};
use zbus::zvariant::{OwnedValue, Value};

// ---------- builds from the sites ----------

/// The pages "Open ↗" opens in the person's browser: builds to look
/// through, on the sites themselves.
const SITES: [&str; 3] = ["https://poe.ninja/poe2/builds", "https://mobalytics.gg/poe-2/builds", "https://maxroll.gg/poe2/build-guides"];

/// Whether an address is one of those sites' build pages.
pub fn site_ok(url: &str) -> bool {
    SITES.iter().any(|s| url == *s || url.strip_prefix(s).is_some_and(|r| r.starts_with('/') || r.starts_with('?')))
        && url.len() < 500
        && url.bytes().all(|b| b.is_ascii_graphic() && !b"\"'`\\<>".contains(&b))
        && !url.contains("..")
}

/// Opens a build page in the desktop's browser (only on a click).
pub fn open_site(url: &str) -> Result<(), String> {
    if !site_ok(url) {
        return Err("not a build page".into());
    }
    let mut child = std::process::Command::new("xdg-open").arg(url).spawn().map_err(|e| e.to_string())?;
    let _ = std::thread::Builder::new().name("poe2-site".into()).spawn(move || child.wait());
    Ok(())
}

/// One build's own page on a site (MN, 2026-12-24: the page a build was
/// taken from is kept with it, "Open page" opens it, "Update" has Game
/// Companion's Brave extension read it again): a Mobalytics guide or
/// profile build, or a character or build on poe.ninja. Without a query or
/// a fragment: those are the app's own (`update_address`).
pub fn build_page_ok(url: &str) -> bool {
    if url.len() >= 400 || !url.bytes().all(|b| b.is_ascii_graphic() && !b"\"'`\\<>?#%".contains(&b)) || url.contains("..") {
        return false;
    }
    let part = |p: &str| !p.is_empty() && p.chars().all(|c| c.is_ascii_alphanumeric() || "-_.~()!*+,;=:@".contains(c));
    let path = |rest: &str, shapes: &[&[&str]]| {
        let parts: Vec<&str> = rest.trim_end_matches('/').split('/').collect();
        shapes.iter().any(|shape| shape.len() == parts.len() && shape.iter().zip(&parts).all(|(want, got)| if *want == "*" { part(got) } else { want == got }))
    };
    if let Some(rest) = url.strip_prefix("https://mobalytics.gg/").or_else(|| url.strip_prefix("https://www.mobalytics.gg/")) {
        return path(rest, &[&["poe-2", "builds", "*"], &["poe-2", "profile", "*", "builds", "*"]]);
    }
    if let Some(rest) = url.strip_prefix("https://poe.ninja/") {
        // A character's page: its exact shape is not known from here (the
        // site refuses the sandbox), so any page of poe2's builds or
        // profiles with a "character" part and a name after it.
        let parts: Vec<&str> = rest.trim_end_matches('/').split('/').collect();
        let at = parts.iter().position(|p| *p == "character");
        return parts.len() <= 7
            && parts.len() >= 4
            && parts[0] == "poe2"
            && (parts[1] == "builds" || parts[1] == "profile")
            && at.is_some_and(|i| i >= 2 && i + 1 < parts.len())
            && parts.iter().all(|p| part(p));
    }
    false
}

/// The address "Update" opens: the build's page with the request's token
/// after `#gc-update=`, which the extension answers (16 to 32 hex digits).
pub fn update_address(page: &str, token: &str) -> Option<String> {
    let token_ok = (16..=32).contains(&token.len()) && token.bytes().all(|b| b.is_ascii_hexdigit());
    (build_page_ok(page) && token_ok).then(|| format!("{page}#gc-update={token}"))
}

/// Opens a build's own page in the browser (only on a click), with an
/// update's token when one is given.
pub fn open_build_page(page: &str, token: &str) -> Result<(), String> {
    let url = if token.is_empty() { build_page_ok(page).then(|| page.to_string()) } else { update_address(page, token) };
    let url = url.ok_or("not a build's page")?;
    let mut child = std::process::Command::new("xdg-open").arg(url).spawn().map_err(|e| e.to_string())?;
    let _ = std::thread::Builder::new().name("poe2-site".into()).spawn(move || child.wait());
    Ok(())
}

/// The address with the plain Path of Building code behind a copied link,
/// or None: Path of Building's own list of sites, cut to the three agreed.
pub fn code_address(link: &str) -> Option<String> {
    let link = link.trim().strip_prefix("https://")?;
    let link = link.split(['?', '#']).next()?.trim_end_matches('/');
    let id = |rest: &str, extra: &str| {
        let ok = (1..=64).contains(&rest.len()) && rest.chars().all(|c| c.is_ascii_alphanumeric() || extra.contains(c));
        ok.then(|| rest.to_string())
    };
    if let Some(rest) = link.strip_prefix("maxroll.gg/poe2/pob/") {
        return Some(format!("https://maxroll.gg/poe2/api/pob/{}", id(rest, "_-")?));
    }
    if let Some(rest) = link.strip_prefix("pobb.in/") {
        return Some(format!("https://pobb.in/pob/{}", id(rest, "_-")?));
    }
    let rest = link.strip_prefix("poe.ninja/poe2/pob/").or_else(|| link.strip_prefix("poe2.ninja/pob/"))?;
    let rest = rest.strip_prefix("raw/").unwrap_or(rest);
    Some(format!("https://poe.ninja/poe2/pob/raw/{}", id(rest, "_-")?))
}

/// Whether a text is a Path of Building code (base64 with - and _, a zlib
/// stream inside: it starts with "eN").
pub fn is_code(text: &str) -> bool {
    let t = text.trim();
    t.len() > 200 && t.len() < 2 << 20 && t.starts_with("eN") && t.bytes().all(|b| b.is_ascii_alphanumeric() || b"-_+/=".contains(&b))
}

/// Loads the code behind a copied link: one GET, nothing sent along.
pub fn load_link(link: &str) -> Result<String, String> {
    let url = code_address(link).ok_or("This link is not from poe.ninja, Maxroll or pobb.in.")?;
    let config = format!(
        "fail\nsilent\nshow-error\ncompressed\nproto = \"=https\"\nmax-time = 20\nconnect-timeout = 10\nmax-filesize = 2097152\nuser-agent = \"GameCompanion/{} (Linux; PoE 2 planner)\"\nurl = {}\n",
        env!("CARGO_PKG_VERSION"),
        crate::streams::curl_quote(&url)
    );
    let bytes = crate::streams::curl_with(&["-q"], &config, Duration::from_secs(25))
        .map_err(|_| "The site did not give the build. Copy its Path of Building code there instead.".to_string())?;
    let text = String::from_utf8_lossy(&bytes).trim().to_string();
    if is_code(&text) {
        Ok(text)
    } else {
        Err("The site answered without a build. Copy its Path of Building code there instead.".into())
    }
}

/// What a copied text is to the planner: "code", "link" or "".
pub fn kind_of(text: &str) -> &'static str {
    if is_code(text) {
        "code"
    } else if text.len() < 300 && code_address(text).is_some() {
        "link"
    } else {
        ""
    }
}

// ---------- the desktop's file dialog ----------

/// A picked kind of file: the dialog's title, the filter's name, its
/// patterns and the largest size read.
fn kind(kind: &str) -> Option<(&'static str, &'static str, &'static [&'static str], u64)> {
    match kind {
        "build" => Some(("Choose a build file", "Build files", &["*.build", "*.json", "*.txt", "*.xml"], 4 << 20)),
        "picture" => Some(("Choose a picture", "Pictures", &["*.png", "*.jpg", "*.jpeg", "*.webp"], 32 << 20)),
        "filter" => Some(("Choose your loot filter", "Loot filters", &["*.filter"], 16 << 20)),
        _ => None,
    }
}

/// Shows the desktop's file dialog (XDG portal) and waits for the choice;
/// None when it was closed.
pub fn pick(what: &str) -> Result<Option<PathBuf>, String> {
    let (title, name, patterns, _) = kind(what).ok_or("unknown kind of file")?;
    ask_portal(title, name, patterns).map_err(|e| format!("The desktop's file dialog did not open ({e})."))
}

fn ask_portal(title: &str, name: &str, patterns: &[&str]) -> zbus::Result<Option<PathBuf>> {
    let connection = Connection::session()?;
    let token = format!("gc_pick_{}", std::process::id());
    let sender = connection.unique_name().map(|n| n.trim_start_matches(':').replace('.', "_")).unwrap_or_default();
    let path = format!("/org/freedesktop/portal/desktop/request/{sender}/{token}");
    // Listening before asking, so a quick answer is not missed.
    let request = Proxy::new(&connection, "org.freedesktop.portal.Desktop", path.as_str(), "org.freedesktop.portal.Request")?;
    let mut answers = request.receive_signal("Response")?;
    let chooser = Proxy::new(&connection, "org.freedesktop.portal.Desktop", "/org/freedesktop/portal/desktop", "org.freedesktop.portal.FileChooser")?;
    let globs: Vec<(u32, String)> = patterns.iter().map(|p| (0u32, p.to_string())).collect();
    let mut options: HashMap<&str, Value> = HashMap::new();
    options.insert("handle_token", Value::from(token.as_str()));
    options.insert("filters", Value::from(vec![(name.to_string(), globs)]));
    let _handle: zbus::zvariant::OwnedObjectPath = chooser.call("OpenFile", &("", title, options))?;
    let message = answers.next().ok_or_else(|| zbus::Error::Failure("no answer".into()))?;
    let (code, results): (u32, HashMap<String, OwnedValue>) = message.body().deserialize()?;
    if code != 0 {
        return Ok(None);
    }
    let uris: Vec<String> = results.get("uris").and_then(|v| v.try_clone().ok()).and_then(|v| v.try_into().ok()).unwrap_or_default();
    Ok(uris.first().and_then(|u| file_of(u)))
}

/// The path of a file:// address.
fn file_of(uri: &str) -> Option<PathBuf> {
    let raw = uri.strip_prefix("file://")?;
    let mut bytes = Vec::with_capacity(raw.len());
    let mut it = raw.bytes();
    while let Some(b) = it.next() {
        if b == b'%' {
            let hex = [it.next()?, it.next()?];
            bytes.push(u8::from_str_radix(std::str::from_utf8(&hex).ok()?, 16).ok()?);
        } else {
            bytes.push(b);
        }
    }
    let path = PathBuf::from(<std::ffi::OsString as std::os::unix::ffi::OsStringExt>::from_vec(bytes));
    path.is_absolute().then_some(path)
}

/// Reads a picked file of a kind, at most as large as that kind may be.
pub fn read(what: &str, path: &Path) -> Result<Vec<u8>, String> {
    let (_, _, _, most) = kind(what).ok_or("unknown kind of file")?;
    let file = std::fs::File::open(path).map_err(|_| "The file could not be read.".to_string())?;
    let mut bytes = Vec::new();
    file.take(most + 1).read_to_end(&mut bytes).map_err(|_| "The file could not be read.".to_string())?;
    if bytes.len() as u64 > most {
        return Err("The file is too large.".into());
    }
    Ok(bytes)
}

// ---------- the cheat sheets' pictures ----------

fn data_home() -> Option<PathBuf> {
    std::env::var_os("XDG_DATA_HOME")
        .map(PathBuf::from)
        .filter(|p| p.is_absolute())
        .or_else(|| std::env::var_os("HOME").map(|h| PathBuf::from(h).join(".local/share")))
}

/// ~/.local/share/game-companion/poe2/sheets: pictures the person put on
/// the cheat sheets.
pub fn sheets_dir() -> Option<PathBuf> {
    Some(data_home()?.join("game-companion/poe2/sheets"))
}

/// A sheet picture's name: digits and its kind, nothing else.
fn sheet_name_ok(name: &str) -> bool {
    name.split_once('.').is_some_and(|(n, ext)| {
        (1..=20).contains(&n.len()) && n.bytes().all(|b| b.is_ascii_digit()) && ["png", "jpg", "webp"].contains(&ext)
    })
}

/// The kept picture's path ("" when it is gone or the name is not one).
pub fn sheet_file(name: &str) -> Option<PathBuf> {
    let path = sheets_dir()?.join(name);
    (sheet_name_ok(name) && path.is_file()).then_some(path)
}

/// Copies a picked picture into the sheets' folder; gives its new name.
pub fn keep_sheet(from: &Path) -> Result<String, String> {
    let bytes = read("picture", from)?;
    let ext = crate::covers::image_kind(&bytes).ok_or("This file is not a PNG, JPG or WebP picture.")?;
    let name = format!("{}.{ext}", std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map_or(0, |d| d.as_millis()));
    let dir = sheets_dir().ok_or("no data folder")?;
    write_whole(&dir.join(&name), &bytes)?;
    Ok(name)
}

/// A name for a picture about to be written there (the clipboard's).
pub fn new_sheet() -> Option<(String, PathBuf)> {
    let dir = sheets_dir()?;
    std::fs::create_dir_all(&dir).ok()?;
    let name = format!("{}.png", std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).ok()?.as_millis());
    let path = dir.join(&name);
    Some((name, path))
}

pub fn drop_sheet(name: &str) {
    if let Some(path) = sheet_file(name) {
        let _ = std::fs::remove_file(path);
    }
}

/// Writes a file whole or not at all.
pub fn write_whole(path: &Path, bytes: &[u8]) -> Result<(), String> {
    let dir = path.parent().ok_or("no folder")?;
    std::fs::create_dir_all(dir).map_err(|e| e.to_string())?;
    let tmp = path.with_extension("gc-tmp");
    std::fs::write(&tmp, bytes).and_then(|()| std::fs::rename(&tmp, path)).map_err(|e| {
        let _ = std::fs::remove_file(&tmp);
        e.to_string()
    })
}

// ---------- Path of Building's class pictures ----------

/// Path of Building's version the pictures come from (data/poe2/looks.json
/// was made from the same).
const ART: &str = "https://raw.githubusercontent.com/PathOfBuildingCommunity/PathOfBuilding-PoE2/868135ae474ee4014a32e3bd6a4a1d7a6e1ad4e9/src/TreeData/1_0/background-";
const CLASSES: [&str; 10] = ["witch", "ranger", "duelist", "shadow", "sorceress", "monk", "warrior", "mercenary", "huntress", "druid"];

fn art_path(class: &str) -> Option<PathBuf> {
    if !CLASSES.contains(&class) {
        return None;
    }
    Some(crate::poe2::icon_dir()?.parent()?.join("classes").join(format!("{class}.webp")))
}

/// A class's kept picture.
pub fn art_file(class: &str) -> Option<PathBuf> {
    art_path(class).filter(|p| p.is_file())
}

/// Downloads a class's picture once and keeps it (300 to 600 KB).
pub fn fetch_art(class: &str) -> Result<PathBuf, String> {
    let path = art_path(class).ok_or("not a class")?;
    let config = format!(
        "fail\nsilent\nshow-error\nproto = \"=https\"\nmax-time = 40\nconnect-timeout = 10\nmax-filesize = 4194304\nurl = {}\n",
        crate::streams::curl_quote(&format!("{ART}{class}.webp"))
    );
    let bytes = crate::streams::curl_with(&["-q"], &config, Duration::from_secs(45))?;
    if crate::covers::image_kind(&bytes) != Some("webp") {
        return Err("not a picture".into());
    }
    write_whole(&path, &bytes)?;
    Ok(path)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn links_become_the_sites_own_code_addresses() {
        assert_eq!(code_address("https://pobb.in/aB3_-x").as_deref(), Some("https://pobb.in/pob/aB3_-x"));
        assert_eq!(code_address(" https://maxroll.gg/poe2/pob/k1l2m3?x=1\n").as_deref(), Some("https://maxroll.gg/poe2/api/pob/k1l2m3"));
        assert_eq!(code_address("https://poe.ninja/poe2/pob/1a2b3c").as_deref(), Some("https://poe.ninja/poe2/pob/raw/1a2b3c"));
        assert_eq!(code_address("https://poe.ninja/poe2/pob/raw/1a2b3c").as_deref(), Some("https://poe.ninja/poe2/pob/raw/1a2b3c"));
        for bad in ["https://pobb.in/", "https://pobb.in/a/../b", "https://pobb.in.evil.example/x", "http://pobb.in/x", "https://pastebin.com/abc", "https://poe.ninja/poe2/builds/x", "text"] {
            assert_eq!(code_address(bad), None, "{bad}");
        }
    }

    #[test]
    fn only_the_build_sites_open() {
        for ok in ["https://poe.ninja/poe2/builds", "https://poe.ninja/poe2/builds/standard?class=Stormweaver", "https://mobalytics.gg/poe-2/builds", "https://maxroll.gg/poe2/build-guides"] {
            assert!(site_ok(ok), "{ok}");
        }
        for bad in ["https://poe.ninja/poe2/buildsx", "https://poe.ninja.evil/poe2/builds", "https://mobalytics.gg/account", "http://poe.ninja/poe2/builds", "https://poe.ninja/poe2/builds/../x", "https://poe.ninja/poe2/builds?a=`x`"] {
            assert!(!site_ok(bad), "{bad}");
        }
    }

    #[test]
    fn a_builds_own_page() {
        for ok in [
            "https://mobalytics.gg/poe-2/builds/stormweaver-ice-nova",
            "https://www.mobalytics.gg/poe-2/builds/stormweaver-ice-nova/",
            "https://mobalytics.gg/poe-2/profile/someone/builds/1f0c2a6e-1b2c-4d5e-8f90-123456789abc",
            "https://poe.ninja/poe2/builds/vaal/character/Account-1234/Sevilayyy",
            "https://poe.ninja/poe2/builds/character/Account-1234/Sevilayyy",
            "https://poe.ninja/poe2/profile/Account-1234/character/Sevilayyy",
        ] {
            assert!(build_page_ok(ok), "{ok}");
        }
        for bad in [
            "https://mobalytics.gg/poe-2/builds",
            "https://mobalytics.gg/poe-2/builds/a/b",
            "https://mobalytics.gg/poe-2/builds/x?y=1",
            "https://mobalytics.gg/poe-2/builds/x#gc-update=00",
            "http://mobalytics.gg/poe-2/builds/x",
            "https://mobalytics.gg.evil/poe-2/builds/x",
            "https://poe.ninja/poe2/builds/vaal",
            "https://poe.ninja/poe2/builds/vaal/character",
            "https://poe.ninja/poe2/economy/x/character/a",
            "https://poe.ninja/poe2/builds/vaal/character/../x",
            "https://poe.ninja/poe2/api/builds/x/character/a/b",
            "https://poe.ninja/poe2/builds/vaal/character/a%2F/b",
            "https://maxroll.gg/poe2/build-guides/x",
        ] {
            assert!(!build_page_ok(bad), "{bad}");
        }
        let page = "https://mobalytics.gg/poe-2/builds/x";
        assert_eq!(update_address(page, "0123456789abcdef").as_deref(), Some("https://mobalytics.gg/poe-2/builds/x#gc-update=0123456789abcdef"));
        assert_eq!(update_address(page, "short"), None);
        assert_eq!(update_address(page, "0123456789abcdeg"), None);
        assert_eq!(update_address("https://mobalytics.gg/account", "0123456789abcdef"), None);
    }

    #[test]
    fn codes_and_links_are_told_apart() {
        assert_eq!(kind_of(&format!("eN{}", "aZ09-_".repeat(60))), "code");
        assert_eq!(kind_of("https://pobb.in/abc"), "link");
        assert_eq!(kind_of("Item Class: Gloves"), "");
    }

    #[test]
    fn file_addresses_and_names() {
        assert_eq!(file_of("file:///home/a%20b/x.build"), Some(PathBuf::from("/home/a b/x.build")));
        assert_eq!(file_of("https://x/y"), None);
        assert!(sheet_name_ok("1766490000000.png"));
        assert!(!sheet_name_ok("../a.png") && !sheet_name_ok("1.svg") && !sheet_name_ok("a.png"));
        assert_eq!(art_path("../x"), None);
    }
}
