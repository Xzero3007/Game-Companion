//! The PoE 2 build planner's engine: Path of Building Community (PoE 2)'s
//! own calculations (Lua, MIT), run headless in a child process with a
//! LuaJIT of its own (mlua; PoB needs a current LuaJIT, it writes `x += 1`).
//! `game-companion --pob-engine` loads PoB from its data folder
//! (`data_dir`: $GC_POB_DATA, the installed /usr/share/game-companion/pob2,
//! else the repository's target/pob2 from tools/pob2/fetch.sh) and the glue
//! in src/pob_engine.lua, then answers JSON lines. It opens no connection
//! and writes no file (the glue takes PoB's io writes, os.execute and curl
//! away).
//!
//! The child ends with the app: PR_SET_PDEATHSIG (set from the Qt thread)
//! and its stdin closing. It is started when the planner (or the crafting
//! helper's "fits build") first asks, and stopped when the planner closes.
//!
//! Lines in: `{"id": n, "fn": "load", "args": {...}}`.
//! Lines out: `{"id": n, "kind": "reply" | "progress" | "error", "value": ...}`.

use std::io::{BufRead, Write};
use std::path::{Path, PathBuf};
use std::process::{Child, ChildStdin, Command, Stdio};
use std::sync::Mutex;

const GLUE: &str = include_str!("pob_engine.lua");

/// PoB's folder (with `src/` and `runtime/lua/`).
pub fn data_dir() -> Option<PathBuf> {
    if let Some(dir) = std::env::var_os("GC_POB_DATA") {
        return Some(PathBuf::from(dir));
    }
    let installed = Path::new("/usr/share/game-companion/pob2");
    if installed.join("src/Launch.lua").is_file() {
        return Some(installed.to_path_buf());
    }
    let repo = Path::new(env!("CARGO_MANIFEST_DIR")).join("target/pob2");
    repo.join("src/Launch.lua").is_file().then_some(repo)
}

/// Where Path of Building (Rusty Path of Building, PoE 2) keeps the builds
/// it saves on this computer: `$GC_POB_BUILDS` (for checks), else the
/// folder its Settings.xml names (`buildPath`), else its own `Builds`.
/// Only read, never written.
pub fn builds_dir() -> Option<PathBuf> {
    #[cfg(test)]
    if let Some(dir) = tests::BUILDS.lock().unwrap().clone() {
        return Some(dir);
    }
    if let Some(dir) = std::env::var_os("GC_POB_BUILDS") {
        return Some(PathBuf::from(dir));
    }
    let data = std::env::var_os("XDG_DATA_HOME")
        .map(PathBuf::from)
        .filter(|p| p.is_absolute())
        .or_else(|| std::env::var_os("HOME").map(|h| PathBuf::from(h).join(".local/share")))?;
    let user = data.join("RustyPathOfBuilding2/userdata/Path of Building (PoE2)");
    if let Ok(text) = std::fs::read_to_string(user.join("Settings.xml")) {
        if let Some(path) = xml_attr(&text, "buildPath").filter(|p| p.starts_with('/')) {
            return Some(PathBuf::from(path));
        }
    }
    Some(user.join("Builds"))
}

/// An attribute's value in a piece of XML (the first of that name).
fn xml_attr(text: &str, name: &str) -> Option<String> {
    let key = format!("{name}=\"");
    let mut from = 0;
    while let Some(at) = text[from..].find(&key) {
        let start = from + at;
        let value = start + key.len();
        // The whole name, not the end of a longer one.
        if text[..start].chars().next_back().is_none_or(char::is_whitespace) {
            let end = text[value..].find('"')?;
            let raw = &text[value..value + end];
            return Some(raw.replace("&quot;", "\"").replace("&apos;", "'").replace("&lt;", "<").replace("&gt;", ">").replace("&amp;", "&"));
        }
        from = value;
    }
    None
}

/// A build file is read up to this size, and a folder up to this many builds.
const BUILD_BYTES: u64 = 8 * 1024 * 1024;
const BUILDS_MOST: usize = 300;

/// The builds saved in `dir` (and its folders), newest first: each with
/// its name, folder, class, level and when it was changed.
pub fn list_builds(dir: &Path) -> serde_json::Value {
    let mut found: Vec<(u64, serde_json::Value)> = Vec::new();
    walk_builds(dir, dir, 0, &mut found);
    found.sort_by(|a, b| b.0.cmp(&a.0).then_with(|| a.1["file"].as_str().cmp(&b.1["file"].as_str())));
    let shown = match std::env::var_os("HOME").map(PathBuf::from) {
        Some(home) => dir.strip_prefix(&home).map(|rest| format!("~/{}", rest.display())).unwrap_or_else(|_| dir.display().to_string()),
        None => dir.display().to_string(),
    };
    serde_json::json!({
        "dir": shown,
        "found": dir.is_dir(),
        "builds": found.into_iter().map(|f| f.1).collect::<Vec<_>>(),
    })
}

fn walk_builds(root: &Path, dir: &Path, depth: usize, found: &mut Vec<(u64, serde_json::Value)>) {
    use std::io::Read;
    let Ok(entries) = std::fs::read_dir(dir) else { return };
    for entry in entries.flatten() {
        if found.len() >= BUILDS_MOST {
            return;
        }
        let path = entry.path();
        let Ok(meta) = std::fs::metadata(&path) else { continue };
        if meta.is_dir() {
            if depth < 4 {
                walk_builds(root, &path, depth + 1, found);
            }
            continue;
        }
        if !meta.is_file() || meta.len() > BUILD_BYTES || path.extension().and_then(|e| e.to_str()) != Some("xml") {
            continue;
        }
        let Ok(rel) = path.with_extension("").strip_prefix(root).map(|r| r.to_string_lossy().into_owned()) else { continue };
        // The file's start says what the build is.
        let mut head = vec![0u8; 4096];
        let Ok(n) = std::fs::File::open(&path).and_then(|mut f| f.read(&mut head)) else { continue };
        let head = String::from_utf8_lossy(&head[..n]).into_owned();
        if !head.contains("<PathOfBuilding") {
            continue;
        }
        let tag = head.find("<Build ").map(|at| &head[at..]).map(|t| &t[..t.find('>').unwrap_or(t.len())]).unwrap_or("");
        let changed = meta.modified().ok().and_then(|t| t.duration_since(std::time::UNIX_EPOCH).ok()).map_or(0, |d| d.as_secs());
        let (folder, name) = match rel.rsplit_once('/') {
            Some((folder, name)) => (folder.to_string(), name.to_string()),
            None => (String::new(), rel.clone()),
        };
        let ascendancy = xml_attr(tag, "ascendClassName").filter(|a| a != "None").unwrap_or_default();
        found.push((
            changed,
            serde_json::json!({
                "file": rel,
                "name": name,
                "folder": folder,
                "class": xml_attr(tag, "className").unwrap_or_default(),
                "ascendancy": ascendancy,
                "level": xml_attr(tag, "level").and_then(|l| l.parse::<u32>().ok()).unwrap_or(0),
                "changed": changed,
            }),
        ));
    }
}

/// A saved build's XML by its name in the list (`folder/name`); nothing
/// outside the builds folder is read.
pub fn read_build(dir: &Path, rel: &str) -> Option<String> {
    if rel.is_empty() || rel.split('/').any(|part| part.is_empty() || part == "." || part == "..") {
        return None;
    }
    let root = dir.canonicalize().ok()?;
    let path = dir.join(format!("{rel}.xml")).canonicalize().ok()?;
    if !path.starts_with(&root) {
        return None;
    }
    let meta = std::fs::metadata(&path).ok()?;
    if !meta.is_file() || meta.len() > BUILD_BYTES {
        return None;
    }
    Some(String::from_utf8_lossy(&std::fs::read(&path).ok()?).into_owned())
}

/// `game-companion --pob-engine`: runs until stdin closes.
pub fn main() -> i32 {
    let stdout = std::io::stdout();
    let out = std::sync::Arc::new(Mutex::new(stdout));
    let send = {
        let out = out.clone();
        move |line: &str| {
            if let Ok(mut o) = out.lock() {
                let _ = writeln!(o, "{line}");
                let _ = o.flush();
            }
        }
    };
    match run(std::io::stdin().lock(), send) {
        Ok(()) => 0,
        Err(e) => {
            eprintln!("game-companion: PoE 2 planner engine: {e}");
            1
        }
    }
}

/// Starts PoB in a new Lua state; `send` gets each line it answers (and
/// its log lines as `{"kind":"log"}`).
fn start_lua(send: impl Fn(&str) + Clone + Send + 'static) -> Result<mlua::Lua, String> {
    let dir = data_dir().ok_or("Path of Building's data is missing (tools/pob2/fetch.sh)")?;
    let src = dir.join("src");
    let lua = mlua::Lua::new();
    let e = |e: mlua::Error| e.to_string();
    let g = lua.globals();
    let runtime = dir.join("runtime/lua");
    let path = format!("{0}/?.lua;{0}/?/init.lua;{1}/?.lua;{1}/?/init.lua", runtime.display(), src.display());
    g.set("gc_root", src.display().to_string()).map_err(e)?;
    let package: mlua::Table = g.get("package").map_err(e)?;
    package.set("path", path).map_err(e)?;
    package.set("cpath", "").map_err(e)?;
    let s = send.clone();
    g.set("gc_send", lua.create_function(move |_, line: String| {
        s(&line);
        Ok(())
    }).map_err(e)?).map_err(e)?;
    let s = send.clone();
    g.set("gc_log", lua.create_function(move |_, text: String| {
        s(&serde_json::json!({ "kind": "log", "value": text }).to_string());
        Ok(())
    }).map_err(e)?).map_err(e)?;
    g.set("gc_inflate", lua.create_function(|lua, data: mlua::LuaString| {
        let out = inflate(&data.as_bytes()).unwrap_or_default();
        lua.create_string(out)
    }).map_err(e)?).map_err(e)?;
    g.set("gc_deflate", lua.create_function(|lua, data: mlua::LuaString| {
        lua.create_string(deflate(&data.as_bytes()))
    }).map_err(e)?).map_err(e)?;
    g.set("gc_builds", lua.create_function(|_, ()| {
        Ok(match builds_dir() {
            Some(dir) => list_builds(&dir).to_string(),
            None => serde_json::json!({ "dir": "", "found": false, "builds": [] }).to_string(),
        })
    }).map_err(e)?).map_err(e)?;
    g.set("gc_read_build", lua.create_function(|lua, rel: String| {
        match builds_dir().and_then(|dir| read_build(&dir, &rel)) {
            Some(text) => Ok(Some(lua.create_string(text)?)),
            None => Ok(None),
        }
    }).map_err(e)?).map_err(e)?;
    lua.load(GLUE).set_name("pob_engine.lua").exec().map_err(e)?;
    Ok(lua)
}

fn run(input: impl BufRead, send: impl Fn(&str) + Clone + Send + 'static) -> Result<(), String> {
    let lua = start_lua(send)?;
    let command: mlua::Function = lua.globals().get("gc_command").map_err(|e| e.to_string())?;
    for line in input.lines() {
        let Ok(line) = line else { break };
        if line.trim().is_empty() {
            continue;
        }
        if let Err(e) = command.call::<()>(line) {
            eprintln!("pob engine: {e}");
        }
    }
    Ok(())
}

/// zlib (or gzip) data unpacked, at most 64 MB.
fn inflate(data: &[u8]) -> Option<Vec<u8>> {
    use std::io::Read;
    let mut out = Vec::new();
    let limit = 64 * 1024 * 1024;
    if data.starts_with(&[0x1f, 0x8b]) {
        flate2::read::GzDecoder::new(data).take(limit).read_to_end(&mut out).ok()?;
    } else {
        flate2::read::ZlibDecoder::new(data).take(limit).read_to_end(&mut out).ok()?;
    }
    Some(out)
}

fn deflate(data: &[u8]) -> Vec<u8> {
    let mut z = flate2::write::ZlibEncoder::new(Vec::new(), flate2::Compression::best());
    let _ = z.write_all(data);
    z.finish().unwrap_or_default()
}

// --- The app's side: one child, started when first needed. -------------

struct Engine {
    child: Child,
    stdin: ChildStdin,
}

static ENGINE: Mutex<Option<Engine>> = Mutex::new(None);
static GENERATION: std::sync::atomic::AtomicU64 = std::sync::atomic::AtomicU64::new(0);

/// Sends one command line to the engine, starting it if needed. `said`
/// gets every line it answers, `gone` is called when it ends. Call from
/// the Qt thread: PR_SET_PDEATHSIG follows the thread that started it.
pub fn send(line: &str, said: impl Fn(String) + Send + 'static, gone: impl FnOnce(String) + Send + 'static) -> Result<(), String> {
    let mut slot = ENGINE.lock().map_err(|_| "engine lock".to_string())?;
    let alive = matches!(slot.as_mut().map(|k| k.child.try_wait()), Some(Ok(None)));
    if !alive {
        if slot.is_some() {
            crate::log::write("poe2", "planner engine ended; started again");
        }
        *slot = Some(start(said, gone)?);
    }
    let k = slot.as_mut().ok_or("no engine")?;
    writeln!(k.stdin, "{line}").and_then(|_| k.stdin.flush()).map_err(|e| format!("engine: {e}"))
}

/// Ends the engine (the planner closed, or the app quits).
pub fn stop() {
    if let Ok(mut slot) = ENGINE.lock() {
        if let Some(mut k) = slot.take() {
            // Its output thread must not report this end as a crash.
            GENERATION.fetch_add(1, std::sync::atomic::Ordering::SeqCst);
            drop(k.stdin);
            let _ = k.child.kill();
            let _ = k.child.wait();
            crate::log::write("poe2", "planner engine stopped");
        }
    }
}

fn start(said: impl Fn(String) + Send + 'static, gone: impl FnOnce(String) + Send + 'static) -> Result<Engine, String> {
    use std::os::unix::process::CommandExt;
    let mut cmd = Command::new("/proc/self/exe");
    cmd.arg("--pob-engine").stdin(Stdio::piped()).stdout(Stdio::piped()).stderr(Stdio::inherit());
    // GC_DEMO=planner: the test character's folder in place of Path of Building's.
    if std::env::var_os("GC_POB_BUILDS").is_none() && std::env::var("GC_DEMO").is_ok_and(|d| d.split(',').any(|p| p.starts_with("planner"))) {
        cmd.env("GC_POB_BUILDS", concat!(env!("CARGO_MANIFEST_DIR"), "/tests/pob2-builds"));
    }
    unsafe {
        cmd.pre_exec(|| {
            libc::prctl(libc::PR_SET_PDEATHSIG, libc::SIGKILL);
            Ok(())
        });
    }
    let mut child = cmd.spawn().map_err(|e| format!("PoE 2 planner engine: {e}"))?;
    let generation = GENERATION.fetch_add(1, std::sync::atomic::Ordering::SeqCst) + 1;
    crate::log::write("poe2", &format!("planner engine started (pid {})", child.id()));
    let stdin = child.stdin.take().ok_or("engine stdin")?;
    let stdout = child.stdout.take().ok_or("engine stdout")?;
    std::thread::Builder::new()
        .name("pob-engine-out".into())
        .spawn(move || {
            for line in std::io::BufReader::new(stdout).lines() {
                let Ok(l) = line else { break };
                if l.starts_with(r#"{"kind":"log""#) {
                    if let Ok(v) = serde_json::from_str::<serde_json::Value>(&l) {
                        crate::log::write("poe2", &format!("pob: {}", v["value"].as_str().unwrap_or("")));
                    }
                } else {
                    said(l);
                }
            }
            if GENERATION.load(std::sync::atomic::Ordering::SeqCst) == generation {
                crate::log::write("poe2", "planner engine ended (its output closed)");
                gone("its process ended".into());
            }
        })
        .map_err(|e| e.to_string())?;
    Ok(Engine { child, stdin })
}

#[cfg(test)]
pub(crate) mod tests {
    use super::*;

    /// Runs the engine in this process on the given command lines and
    /// returns every line it answered.
    pub(crate) fn ask(lines: &[serde_json::Value]) -> Vec<serde_json::Value> {
        let input: String = lines.iter().map(|l| l.to_string() + "\n").collect();
        let said = std::sync::Arc::new(Mutex::new(Vec::<String>::new()));
        let s = said.clone();
        run(std::io::Cursor::new(input), move |l: &str| s.lock().unwrap().push(l.to_string())).expect("engine");
        let out = said.lock().unwrap().iter().filter_map(|l| serde_json::from_str(l).ok()).collect();
        out
    }

    fn reply(out: &[serde_json::Value], id: u64) -> serde_json::Value {
        out.iter()
            .find(|v| v["id"] == id && v["kind"] != "progress")
            .cloned()
            .unwrap_or_else(|| panic!("no answer {id} in {out:?}"))
    }

    /// The builds folder of the checks (tests/pob2-builds), in place of
    /// Path of Building's own.
    pub(crate) static BUILDS: Mutex<Option<PathBuf>> = Mutex::new(None);

    fn test_builds() -> PathBuf {
        Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/pob2-builds")
    }

    /// The test build (tests/pob2-build.txt): a Ranger made by
    /// tests/pob2-build.lua.
    fn code() -> String {
        std::fs::read_to_string(concat!(env!("CARGO_MANIFEST_DIR"), "/tests/pob2-build.txt")).unwrap().trim().to_string()
    }

    #[test]
    fn zlib_both_ways() {
        let text = b"<PathOfBuilding>x</PathOfBuilding>".repeat(50);
        assert_eq!(inflate(&deflate(&text)).unwrap(), text);
        assert!(inflate(b"not zlib").is_none());
    }

    /// PoB's engine runs: a build code is read, its numbers, its tree,
    /// the heatmap, a node's change, a crafted mod's change, the code again.
    #[test]
    fn pob_engine_answers() {
        let out = ask(&[
            serde_json::json!({ "id": 1, "fn": "hello" }),
            serde_json::json!({ "id": 2, "fn": "load", "args": { "code": "not a code" } }),
            serde_json::json!({ "id": 3, "fn": "load", "args": { "code": code() } }),
            serde_json::json!({ "id": 4, "fn": "tree" }),
            serde_json::json!({ "id": 5, "fn": "power", "args": { "stat": "Life", "depth": 12 } }),
            serde_json::json!({ "id": 6, "fn": "fit", "args": { "cls": "Gloves", "item": "Item Class: Gloves\nRarity: Rare\nGrim Grip\nSpiked Bracers\n--------\nItem Level: 82\n", "mods": ["IncreasedLife7", "Strength3", "NoSuchMod"] } }),
            serde_json::json!({ "id": 7, "fn": "code" }),
            serde_json::json!({ "id": 8, "fn": "nothing" }),
        ]);
        assert_eq!(reply(&out, 1)["value"]["ready"], true);
        assert_eq!(reply(&out, 2)["kind"], "error");

        let b = reply(&out, 3);
        assert_eq!(b["kind"], "reply", "{b}");
        assert_eq!(b["value"]["class"], "Ranger", "{b}");
        assert!(b["value"]["points"].as_u64().unwrap() >= 5, "{b}");
        let stats = b["value"]["stats"].as_array().unwrap();
        let life = stats.iter().find(|s| s["key"] == "Life").unwrap()["value"].as_f64().unwrap();
        assert!(life > 50.0, "{b}");

        let t = reply(&out, 4);
        assert!(t["value"]["nodes"].as_array().unwrap().len() > 3000);
        assert!(t["value"]["links"].as_array().unwrap().len() > 3000);

        let p = reply(&out, 5);
        assert_eq!(p["kind"], "reply", "{p}");
        assert_eq!(p["value"]["stat"], "Life");
        assert!(p["value"]["max"].as_f64().unwrap() > 0.0, "{p}");
        assert!(out.iter().any(|v| v["id"] == 5 && v["kind"] == "progress"));

        let f = reply(&out, 6);
        assert_eq!(f["kind"], "reply", "{f}");
        assert_eq!(f["value"]["slot"], "Gloves");
        assert!(f["value"]["mods"]["IncreasedLife7"]["Life"].as_f64().unwrap() > 0.0, "{f}");
        assert!(f["value"]["mods"]["Strength3"]["Str"].as_f64().unwrap() > 0.0, "{f}");
        assert!(f["value"]["mods"].get("NoSuchMod").is_none());

        let c = reply(&out, 7);
        assert!(c["value"]["code"].as_str().unwrap().len() > 100, "{c}");
        assert_eq!(reply(&out, 8)["kind"], "error");
    }

    #[test]
    fn xml_attributes() {
        let tag = r#"<Build level="72" className="Sorceress" ascendClassName="Stormweaver" x="a &amp; b""#;
        assert_eq!(xml_attr(tag, "className").as_deref(), Some("Sorceress"));
        assert_eq!(xml_attr(tag, "ascendClassName").as_deref(), Some("Stormweaver"));
        assert_eq!(xml_attr(tag, "level").as_deref(), Some("72"));
        assert_eq!(xml_attr(tag, "x").as_deref(), Some("a & b"));
        assert_eq!(xml_attr(tag, "Name"), None);
    }

    /// Path of Building's saved builds are listed (folders too, newest
    /// first, other files left out) and read only from inside the folder.
    #[test]
    fn saved_builds_listed_and_read() {
        let dir = std::env::temp_dir().join(format!("gc-pob-builds-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        std::fs::create_dir_all(dir.join("Leveling")).unwrap();
        let xml = std::fs::read_to_string(test_builds().join("Stormweaver test.xml")).unwrap();
        std::fs::write(dir.join("Storm.xml"), &xml).unwrap();
        std::fs::write(dir.join("Leveling/Old one.xml"), xml.replace("level=\"72\"", "level=\"12\"")).unwrap();
        std::fs::write(dir.join("notes.txt"), "not a build").unwrap();
        std::fs::write(dir.join("other.xml"), "<Something/>").unwrap();
        std::fs::write(dir.join("../gc-pob-outside.xml"), &xml).unwrap();
        let old = std::time::SystemTime::now() - std::time::Duration::from_secs(3600);
        std::fs::File::options().write(true).open(dir.join("Leveling/Old one.xml")).unwrap().set_modified(old).unwrap();

        let list = list_builds(&dir);
        assert_eq!(list["found"], true);
        let builds = list["builds"].as_array().unwrap();
        assert_eq!(builds.len(), 2, "{list}");
        assert_eq!(builds[0]["file"], "Storm");
        assert_eq!(builds[0]["class"], "Sorceress");
        assert_eq!(builds[0]["ascendancy"], "Stormweaver");
        assert_eq!(builds[0]["level"], 72);
        assert_eq!(builds[1]["file"], "Leveling/Old one");
        assert_eq!(builds[1]["folder"], "Leveling");
        assert_eq!(builds[1]["name"], "Old one");
        assert_eq!(builds[1]["level"], 12);
        assert!(builds[0]["changed"].as_u64().unwrap() > builds[1]["changed"].as_u64().unwrap());

        assert!(read_build(&dir, "Storm").unwrap().contains("<PathOfBuilding"));
        assert!(read_build(&dir, "Leveling/Old one").is_some());
        assert!(read_build(&dir, "../gc-pob-outside").is_none());
        assert!(read_build(&dir, "Leveling/../../gc-pob-outside").is_none());
        assert!(read_build(&dir, "/etc/passwd").is_none());
        assert!(read_build(&dir, "missing").is_none());
        assert_eq!(list_builds(&dir.join("nowhere"))["found"], false);
        let _ = std::fs::remove_file(dir.join("../gc-pob-outside.xml"));
        let _ = std::fs::remove_dir_all(&dir);
    }

    /// The character as Path of Building saved it: its gear with what
    /// each piece is worth, its skills, another main skill, a copied item
    /// against the worn one.
    #[test]
    fn pob_engine_shows_the_character() {
        *BUILDS.lock().unwrap() = Some(test_builds());
        let ring = "Item Class: Rings\nRarity: Rare\nSkull Turn\nTopaz Ring\n--------\nItem Level: 75\n--------\n+30% to Lightning Resistance (implicit)\n--------\n+88 to maximum Life\n+31% to Fire Resistance\n30% increased Lightning Damage\n";
        let out = ask(&[
            serde_json::json!({ "id": 1, "fn": "builds" }),
            serde_json::json!({ "id": 2, "fn": "load", "args": { "file": "No such build" } }),
            serde_json::json!({ "id": 3, "fn": "load", "args": { "file": "Stormweaver test" } }),
            serde_json::json!({ "id": 4, "fn": "items" }),
            serde_json::json!({ "id": 5, "fn": "skills" }),
            serde_json::json!({ "id": 6, "fn": "compare", "args": { "item": ring } }),
            serde_json::json!({ "id": 7, "fn": "compare", "args": { "item": "not an item" } }),
            serde_json::json!({ "id": 8, "fn": "main", "args": { "group": 3 } }),
            serde_json::json!({ "id": 9, "fn": "main", "args": { "group": 99 } }),
        ]);
        *BUILDS.lock().unwrap() = None;

        let list = reply(&out, 1);
        assert!(list["value"]["builds"].as_array().unwrap().iter().any(|b| b["file"] == "Stormweaver test" && b["ascendancy"] == "Stormweaver"), "{list}");
        assert_eq!(reply(&out, 2)["kind"], "error");

        let b = reply(&out, 3);
        assert_eq!(b["kind"], "reply", "{b}");
        assert_eq!(b["value"]["class"], "Sorceress", "{b}");
        assert_eq!(b["value"]["ascendancy"], "Stormweaver", "{b}");
        assert_eq!(b["value"]["skill"], "Arc", "{b}");
        let arc = b["value"]["dps"].as_f64().unwrap();
        assert!(arc > 100.0, "{b}");

        let items = reply(&out, 4);
        assert_eq!(items["kind"], "reply", "{items}");
        let slots = items["value"]["slots"].as_array().unwrap();
        let slot = |name: &str| slots.iter().find(|s| s["slot"] == name).unwrap_or_else(|| panic!("no slot {name} in {items}"));
        let wand = slot("Weapon 1");
        assert_eq!(wand["label"], "Main hand");
        assert_eq!(wand["item"]["name"], "Storm Call");
        assert_eq!(wand["item"]["base"], "Attuned Wand");
        assert_eq!(wand["item"]["rarity"], "rare");
        assert!(wand["item"]["lines"].as_array().unwrap().iter().any(|l| l["text"] == "98% increased Spell Damage" && l["kind"] == "explicit"), "{wand}");
        assert!(wand["without"]["dps"].as_f64().unwrap() < -100.0, "{wand}");
        assert!(slot("Body Armour")["without"]["EnergyShield"].as_f64().unwrap() < -100.0);
        assert!(slot("Body Armour")["item"]["stats"].as_array().unwrap().iter().any(|s| s[0] == "Energy Shield"));
        assert_eq!(slot("Flask 1")["active"], false);
        assert!(slot("Flask 1").get("without").is_none());
        assert!(slots.iter().any(|s| s["label"].as_str().unwrap().starts_with("Jewel") && s["item"]["name"] == "Storm Shard"), "{items}");

        let skills = reply(&out, 5);
        assert_eq!(skills["kind"], "reply", "{skills}");
        let groups = skills["value"]["groups"].as_array().unwrap();
        assert_eq!(groups.len(), 5, "{skills}");
        assert_eq!(groups[0]["label"], "Arc");
        assert_eq!(groups[0]["main"], true);
        assert!((groups[0]["dps"].as_f64().unwrap() - arc).abs() < 1.0);
        assert_eq!(groups[0]["gems"][0]["support"], false);
        assert_eq!(groups[0]["gems"][1]["name"], "Controlled Destruction");
        assert_eq!(groups[0]["gems"][1]["support"], true);
        let spark = groups[2]["dps"].as_f64().unwrap();
        assert!(spark > 100.0 && (spark - arc).abs() > 1.0, "{skills}");
        // A gem Path of Building does not know is said so, and counts nothing.
        assert_eq!(groups[4]["gems"][0]["known"], false);
        assert_eq!(groups[4]["dps"], 0.0);

        let cmp = reply(&out, 6);
        assert_eq!(cmp["kind"], "reply", "{cmp}");
        assert_eq!(cmp["value"]["item"]["name"], "Skull Turn");
        let places = cmp["value"]["slots"].as_array().unwrap();
        assert_eq!(places.len(), 2, "{cmp}");
        assert_eq!(places[0]["slot"], "Ring 1");
        assert_eq!(places[0]["worn"], "Gale Loop");
        assert!(places[0]["delta"]["FireResist"].as_f64().unwrap() > 30.0, "{cmp}");
        assert_eq!(places[1]["worn"], "Doom Coil");
        assert_eq!(reply(&out, 7)["kind"], "error");

        let main = reply(&out, 8);
        assert_eq!(main["value"]["skill"], "Spark", "{main}");
        assert!((main["value"]["dps"].as_f64().unwrap() - spark).abs() < 1.0, "{main}");
        assert_eq!(reply(&out, 9)["kind"], "error");
    }
}
