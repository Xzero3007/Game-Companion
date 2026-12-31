//! The PoE 2 build planner's engine: Path of Building Community (PoE 2)'s
//! own calculations (Lua, MIT), run headless in a child process with a
//! LuaJIT of its own (mlua; PoB needs a current LuaJIT, it writes `x += 1`).
//! `game-companion --pob-engine` loads PoB from its data folder
//! (`data_dir`: $GC_POB_DATA, the installed /usr/share/game-companion/pob2,
//! else the repository's target/pob2 from tools/pob2/fetch.sh) and the glue
//! in src/pob_engine.lua, then answers JSON lines. It opens no connection;
//! PoB itself writes no file (the glue takes its io writes, os.execute and
//! curl away). The planner's own builds are kept in Game Companion's own
//! folder (`builds_dir`), read and written here; no other program's
//! folder is touched.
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
/// The judgement of the open build (MY BUILD, whether a point works, the
/// advice under CONFIG), loaded after the glue.
const JUDGE: &str = include_str!("pob_judge.lua");
/// GEAR MATH: mod tags, Affinities, other counts, catalysts.
const GEAR: &str = include_str!("pob_gear.lua");

/// PoB's folder (with `src/` and `runtime/lua/`).
pub fn data_dir() -> Option<PathBuf> {
    if let Some(dir) = std::env::var_os("GC_POB_DATA") {
        return Some(PathBuf::from(dir));
    }
    // Tests go by the data this code was written for, also beside an older
    // installed package.
    #[cfg(test)]
    if let Some(dir) = Some(Path::new(env!("CARGO_MANIFEST_DIR")).join("target/pob2")).filter(|d| d.join("src/Launch.lua").is_file()) {
        return Some(dir);
    }
    let installed = Path::new("/usr/share/game-companion/pob2");
    if installed.join("src/Launch.lua").is_file() {
        return Some(installed.to_path_buf());
    }
    let repo = Path::new(env!("CARGO_MANIFEST_DIR")).join("target/pob2");
    repo.join("src/Launch.lua").is_file().then_some(repo)
}

/// Where the planner keeps its builds: Game Companion's own folder
/// (`~/.local/share/game-companion/poe2/builds`; `$GC_POB_BUILDS` for
/// checks). No other program's folder is read (MN, 2026-12-12).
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
    Some(data.join("game-companion/poe2/builds"))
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

/// A build's name as a file name: no folders, no dots in front, nothing
/// a file system minds, 80 characters at most ("" if nothing is left).
fn build_name(name: &str) -> String {
    let clean: String = name
        .chars()
        .map(|c| if c.is_control() || matches!(c, '/' | '\\' | ':' | '*' | '?' | '"' | '<' | '>' | '|') { ' ' } else { c })
        .collect();
    let clean = clean.split_whitespace().collect::<Vec<_>>().join(" ");
    clean.trim_start_matches(['.', ' ']).chars().take(80).collect::<String>().trim().to_string()
}

/// Keeps a build's XML in the planner's folder under `name` and gives the
/// name it got. `replace`: over the build of that name; else a free name
/// ("Name (2)") is taken. Written beside and moved in place, so a build is
/// never half written.
pub fn save_build(dir: &Path, name: &str, xml: &str, replace: bool) -> Result<String, String> {
    // A build the person moved into a folder of its own is saved back there.
    let (folder, name) = match name.rsplit_once('/') {
        Some((folder, name)) if replace && folder_inside(dir, folder) => (Some(folder), name),
        _ => (None, name),
    };
    let dir = &folder.map_or_else(|| dir.to_path_buf(), |f| dir.join(f));
    let name = build_name(name);
    if name.is_empty() {
        return Err("The build needs a name.".into());
    }
    if xml.len() as u64 > BUILD_BYTES || !xml.contains("<PathOfBuilding") {
        return Err("That is not a build.".into());
    }
    std::fs::create_dir_all(dir).map_err(|e| format!("The planner's folder cannot be made: {e}"))?;
    let mut free = name.clone();
    if !replace {
        let mut n = 2;
        while dir.join(format!("{free}.xml")).exists() {
            free = format!("{name} ({n})");
            n += 1;
            if n > 500 {
                return Err("Too many builds of that name.".into());
            }
        }
    }
    let part = dir.join(format!(".{free}.part"));
    std::fs::write(&part, xml).and_then(|_| std::fs::rename(&part, dir.join(format!("{free}.xml")))).map_err(|e| {
        let _ = std::fs::remove_file(&part);
        format!("The build could not be saved: {e}")
    })?;
    Ok(folder.map_or(free.clone(), |f| format!("{f}/{free}")))
}

/// Whether `folder` (as in a build's listed name) is a folder inside `dir`.
fn folder_inside(dir: &Path, folder: &str) -> bool {
    if folder.split('/').any(|part| part.is_empty() || part == "." || part == "..") {
        return false;
    }
    matches!((dir.canonicalize(), dir.join(folder).canonicalize()), (Ok(root), Ok(path)) if path.starts_with(&root) && path.is_dir())
}

/// Gives a build of the planner's folder another name, in the folder it is
/// in, and tells its name in the list then. Never over another build.
pub fn rename_build(dir: &Path, rel: &str, name: &str) -> Result<String, String> {
    if rel.is_empty() || rel.split('/').any(|part| part.is_empty() || part == "." || part == "..") {
        return Err("That build is not in the planner's folder.".into());
    }
    let name = build_name(name);
    if name.is_empty() {
        return Err("The build needs a name.".into());
    }
    let (folder, old) = rel.rsplit_once('/').map_or((None, rel), |(f, n)| (Some(f), n));
    if old == name {
        return Ok(rel.to_string());
    }
    let from = dir.join(format!("{rel}.xml"));
    let inside = matches!((dir.canonicalize(), from.canonicalize()), (Ok(root), Ok(path)) if path.starts_with(&root) && path.is_file());
    if !inside {
        return Err("That build is not in the planner's folder any more.".into());
    }
    let to = from.with_file_name(format!("{name}.xml"));
    if to.exists() {
        return Err(format!("There is already a build called {name}."));
    }
    std::fs::rename(&from, &to).map_err(|e| format!("The build could not be renamed: {e}"))?;
    Ok(folder.map_or(name.clone(), |f| format!("{f}/{name}")))
}

/// Removes a build from the planner's folder (its name in the list).
pub fn delete_build(dir: &Path, rel: &str) -> bool {
    if rel.is_empty() || rel.split('/').any(|part| part.is_empty() || part == "." || part == "..") {
        return false;
    }
    let (Ok(root), Ok(path)) = (dir.canonicalize(), dir.join(format!("{rel}.xml")).canonicalize()) else { return false };
    path.starts_with(&root) && path.is_file() && std::fs::remove_file(&path).is_ok()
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
    g.set("gc_save_build", lua.create_function(|_, (name, xml, replace): (String, mlua::LuaString, bool)| {
        let Some(dir) = builds_dir() else { return Ok((None, Some("The planner's folder is not known.".to_string()))) };
        Ok(match save_build(&dir, &name, &xml.to_string_lossy(), replace) {
            Ok(file) => (Some(file), None),
            Err(why) => (None, Some(why)),
        })
    }).map_err(e)?).map_err(e)?;
    g.set("gc_rename_build", lua.create_function(|_, (rel, name): (String, String)| {
        let Some(dir) = builds_dir() else { return Ok((None, Some("The planner's folder is not known.".to_string()))) };
        Ok(match rename_build(&dir, &rel, &name) {
            Ok(file) => (Some(file), None),
            Err(why) => (None, Some(why)),
        })
    }).map_err(e)?).map_err(e)?;
    g.set("gc_delete_build", lua.create_function(|_, rel: String| {
        Ok(builds_dir().is_some_and(|dir| delete_build(&dir, &rel)))
    }).map_err(e)?).map_err(e)?;
    for (name, text) in [("pob_engine.lua", GLUE), ("pob_judge.lua", JUDGE), ("pob_gear.lua", GEAR)] {
        // A debug build can try these files without being built again.
        #[cfg(debug_assertions)]
        if let Some(text) = std::env::var_os("GC_LUA_DIR").and_then(|d| std::fs::read_to_string(PathBuf::from(d).join(name)).ok()) {
            lua.load(text).set_name(name).exec().map_err(e)?;
            continue;
        }
        lua.load(text).set_name(name).exec().map_err(e)?;
    }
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
            // It also works while a game runs (the price check's verdict): the game goes first.
            libc::setpriority(libc::PRIO_PROCESS, 0, 10);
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

    /// The builds folder of the checks, in place of the planner's own.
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

    /// The Reference window's and the price check's questions: a mod's lines
    /// on the worn piece, a notable on the amulet, an uncut gem's gain.
    #[test]
    fn pob_engine_answers_the_reference() {
        let text = std::fs::read_to_string(test_builds().join("Stormweaver test.xml")).unwrap();
        let _one = ONE_FOLDER.lock().unwrap_or_else(|e| e.into_inner());
        let dir = std::env::temp_dir().join(format!("gc-pob-reference-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        std::fs::create_dir_all(&dir).unwrap();
        std::fs::write(dir.join("Stormweaver test.xml"), text).unwrap();
        *BUILDS.lock().unwrap() = Some(dir.clone());
        let data: serde_json::Value = serde_json::from_str(include_str!("../data/poe2/reference.json")).unwrap();
        let names: Vec<&str> = data["notables"].as_array().unwrap().iter().map(|n| n["n"].as_str().unwrap()).collect();
        let out = ask(&[
            serde_json::json!({ "id": 1, "fn": "load", "args": { "file": "Stormweaver test" } }),
            serde_json::json!({ "id": 2, "fn": "items" }),
            serde_json::json!({ "id": 3, "fn": "lines", "args": { "cls": "Rings", "lines": [{ "id": "a", "x": ["(20-30)% increased Lightning Damage"] }, { "id": "b", "x": ["+(15-25) to maximum Life"] }] } }),
            serde_json::json!({ "id": 4, "fn": "anoint", "args": { "names": names } }),
            serde_json::json!({ "id": 5, "fn": "uncut", "args": { "kind": "skill", "level": 20 } }),
            serde_json::json!({ "id": 6, "fn": "uncut", "args": { "kind": "skill", "level": 1 } }),
            serde_json::json!({ "id": 7, "fn": "summary" }),
            serde_json::json!({ "id": 8, "fn": "lines", "args": { "cls": "Jewels", "lines": [] } }),
        ]);
        *BUILDS.lock().unwrap() = None;
        let _ = std::fs::remove_dir_all(&dir);

        let l = reply(&out, 3);
        assert_eq!(l["kind"], "reply", "{l}");
        if l["value"]["slot"] != false {
            assert!(l["value"]["gains"]["a"]["dps"].as_f64().unwrap() > 0.0, "{l}");
            assert!(l["value"]["gains"]["b"]["Life"].as_f64().unwrap() > 0.0, "{l}");
        }
        let n = reply(&out, 4);
        let list = n["value"]["list"].as_array().unwrap_or_else(|| panic!("{n}"));
        assert!(list.len() > 100, "{} notables change something", list.len());
        assert!(list.iter().any(|x| x["delta"]["dps"].as_f64().unwrap() > 0.0));
        let u = reply(&out, 5);
        let gems = u["value"]["gems"].as_array().unwrap();
        let arc = gems.iter().find(|g| g["name"] == "Arc").unwrap_or_else(|| panic!("{u}"));
        assert!(arc["own"]["after"].as_f64().unwrap() > arc["own"]["before"].as_f64().unwrap(), "{arc}");
        assert!(arc["needs"].as_u64().unwrap() > 60, "{arc}");
        assert!(reply(&out, 6)["value"]["gems"].as_array().unwrap().iter().all(|g| g.get("delta").is_none()));
        // Trying changes nothing.
        assert_eq!(reply(&out, 7)["value"]["dps"], reply(&out, 1)["value"]["dps"]);
        assert_eq!(reply(&out, 8)["value"]["slot"], false);
    }

    /// Somebody's build is looked at without opening it, followed from a
    /// character of the same class, and read from the game's build file.
    #[test]
    fn pob_engine_follows_a_build() {
        let text = std::fs::read_to_string(test_builds().join("Stormweaver test.xml")).unwrap();
        let _one = ONE_FOLDER.lock().unwrap_or_else(|e| e.into_inner());
        let dir = std::env::temp_dir().join(format!("gc-pob-follow-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        std::fs::create_dir_all(&dir).unwrap();
        *BUILDS.lock().unwrap() = Some(dir.clone());
        let first = ask(&[
            serde_json::json!({ "id": 1, "fn": "look", "args": { "text": text } }),
            serde_json::json!({ "id": 2, "fn": "summary" }),
        ]);
        let look = reply(&first, 1).clone();
        assert_eq!(look["kind"], "reply", "{look}");
        let plan = &look["value"]["plan"];
        assert!(plan["nodes"].as_array().unwrap().len() > 60, "{plan}");
        assert!(plan["skills"][0]["main"] == true && !plan["gear"].as_array().unwrap().is_empty(), "{plan}");
        assert_eq!(reply(&first, 2)["kind"], "error", "nothing is open after a look");
        // The game's own file: the same points and gems by the game's names.
        let guide = serde_json::json!({ "name": "Mine", "ascendancy": "Sorceress1", "passives": [], "skills": [{ "id": "Metadata/Items/Gems/SkillGemIceNova", "support_skills": [] }],
            "inventory_slots": [{ "inventory_id": "Ring1", "additional_text": "<rare>{Doom Loop}\nRuby Ring" }] });
        let nodes = plan["nodes"].as_array().unwrap()[..6].to_vec();
        let out = ask(&[
            serde_json::json!({ "id": 1, "fn": "new", "args": { "class": plan["class"], "ascendancy": plan["ascendancy"], "level": 12 } }),
            serde_json::json!({ "id": 2, "fn": "ahead", "args": { "plan": plan } }),
            serde_json::json!({ "id": 3, "fn": "takeall", "args": { "nodes": nodes, "attribute": "Intelligence" } }),
            serde_json::json!({ "id": 4, "fn": "ahead", "args": { "plan": plan } }),
            serde_json::json!({ "id": 5, "fn": "look", "args": { "text": look["value"]["code"] } }),
            serde_json::json!({ "id": 6, "fn": "summary" }),
            serde_json::json!({ "id": 7, "fn": "look", "args": { "text": guide.to_string() } }),
            serde_json::json!({ "id": 8, "fn": "keep", "args": { "code": look["value"]["code"], "name": "Kept" } }),
            serde_json::json!({ "id": 9, "fn": "look", "args": { "text": "{\"a\":1}" } }),
        ]);
        *BUILDS.lock().unwrap() = None;
        let kept = dir.join("Kept.xml").is_file();
        let _ = std::fs::remove_dir_all(&dir);
        let one = &reply(&out, 2)["value"];
        assert_eq!((one["done"].as_u64(), one["other"].as_bool()), (Some(0), Some(false)), "{one}");
        assert!(one["free"].as_u64().unwrap() >= 11 && one["next"].as_array().unwrap().len() >= 11, "{one}");
        assert!(!one["skills"].as_array().unwrap().is_empty() && one["gear"][0]["same"] == false, "{one}");
        assert_eq!(reply(&out, 3)["kind"], "reply", "{}", reply(&out, 3));
        let taken = reply(&out, 3)["value"]["points"].as_u64().unwrap();
        assert!(taken >= 1, "{taken}");
        assert!(reply(&out, 4)["value"]["done"].as_u64().unwrap() >= taken);
        assert_eq!(reply(&out, 5)["value"]["points"], look["value"]["points"]);
        assert_eq!(reply(&out, 6)["value"]["points"].as_u64(), Some(taken), "the open build is back");
        let g = reply(&out, 7);
        assert_eq!(g["value"]["plan"]["skills"][0]["name"], "Ice Nova", "{g}");
        assert_eq!((g["value"]["name"].as_str(), g["value"]["plan"]["gear"][0]["name"].as_str()), (Some("Mine"), Some("Doom Loop")), "{g}");
        assert!(kept, "{}", reply(&out, 8));
        assert_eq!(reply(&out, 9)["kind"], "error");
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

    /// The planner's builds are listed (folders too, newest first, other
    /// files left out), read, saved and removed only inside its folder.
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

        // Saved under a free name, or over itself; names stay file names.
        assert_eq!(save_build(&dir, "Storm", &xml, false).unwrap(), "Storm (2)");
        assert_eq!(save_build(&dir, "Storm", &xml, true).unwrap(), "Storm");
        assert_eq!(save_build(&dir, " ../../etc/pass:wd\n ", &xml, false).unwrap(), "etc pass wd");
        assert!(dir.join("etc pass wd.xml").is_file());
        assert_eq!(build_name("  .hidden  name  "), "hidden name");
        // Another name: never over another build, never out of the folder.
        let small = "<PathOfBuilding2><Build level=\"1\"/></PathOfBuilding2>";
        let a = save_build(&dir, "To rename", small, false).unwrap();
        let b = save_build(&dir, "In the way", small, false).unwrap();
        assert!(rename_build(&dir, &a, &b).is_err());
        assert!(rename_build(&dir, &a, " / ").is_err());
        assert!(rename_build(&dir, "../x", "y").is_err());
        assert_eq!(rename_build(&dir, &a, "../Sevi: 2").unwrap(), "Sevi 2");
        assert!(read_build(&dir, "Sevi 2").is_some() && read_build(&dir, &a).is_none());
        assert!(delete_build(&dir, "Sevi 2") && delete_build(&dir, &b));
        assert!(save_build(&dir, " / ", &xml, false).is_err());
        assert!(save_build(&dir, "Not a build", "hello", false).is_err());
        let fresh = dir.join("made/when/needed");
        assert_eq!(save_build(&fresh, "First", &xml, false).unwrap(), "First");
        assert_eq!(list_builds(&dir)["builds"].as_array().unwrap().len(), 5);
        // A build in a folder is saved back there; no way out of the folder.
        assert_eq!(save_build(&dir, "made/when/needed/First", &xml, true).unwrap(), "made/when/needed/First");
        assert_eq!(save_build(&dir, "../gc-pob-outside", &xml, true).unwrap(), "gc-pob-outside");
        assert!(dir.join("gc-pob-outside.xml").is_file());
        assert_eq!(list_builds(&dir)["builds"].as_array().unwrap().len(), 6);
        assert!(delete_build(&dir, "gc-pob-outside"));
        // No half-written file is left behind.
        assert!(std::fs::read_dir(&dir).unwrap().flatten().all(|e| !e.file_name().to_string_lossy().ends_with(".part")));

        assert!(delete_build(&dir, "Storm (2)"));
        assert!(!delete_build(&dir, "Storm (2)"));
        assert!(!delete_build(&dir, "../gc-pob-outside"));
        assert!(dir.join("../gc-pob-outside.xml").is_file());
        assert!(read_build(&dir, "Storm (2)").is_none());
        let _ = std::fs::remove_file(dir.join("../gc-pob-outside.xml"));
        let _ = std::fs::remove_dir_all(&dir);
    }

    /// The tests that point the planner's folder elsewhere (`BUILDS`) run
    /// one after the other: the folder is one for the whole process.
    static ONE_FOLDER: Mutex<()> = Mutex::new(());

    /// The character from the planner's folder: its gear with what each
    /// piece is worth, its skills, another main skill, a copied item
    /// against the worn one, then worn, saved and read again.
    #[test]
    fn pob_engine_shows_the_character() {
        let _one = ONE_FOLDER.lock().unwrap_or_else(|e| e.into_inner());
        let dir = std::env::temp_dir().join(format!("gc-pob-character-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        std::fs::create_dir_all(&dir).unwrap();
        std::fs::copy(test_builds().join("Stormweaver test.xml"), dir.join("Stormweaver test.xml")).unwrap();
        *BUILDS.lock().unwrap() = Some(dir.clone());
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
            serde_json::json!({ "id": 10, "fn": "wear", "args": { "slot": "Helmet", "item": ring } }),
            serde_json::json!({ "id": 11, "fn": "wear", "args": { "slot": "Ring 2", "item": ring } }),
            serde_json::json!({ "id": 12, "fn": "save", "args": { "name": "Stormweaver test", "replace": true } }),
            serde_json::json!({ "id": 13, "fn": "save", "args": { "name": "Stormweaver test" } }),
            serde_json::json!({ "id": 14, "fn": "load", "args": { "file": "Stormweaver test" } }),
            serde_json::json!({ "id": 15, "fn": "items" }),
            serde_json::json!({ "id": 16, "fn": "delete", "args": { "file": "Stormweaver test (2)" } }),
            serde_json::json!({ "id": 17, "fn": "builds" }),
        ]);
        *BUILDS.lock().unwrap() = None;
        let _ = std::fs::remove_dir_all(&dir);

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

        // A ring is no helmet; in the second ring slot it is worn, kept
        // through a save and there again when the build is read anew.
        assert_eq!(reply(&out, 10)["kind"], "error");
        let worn = reply(&out, 11);
        assert_eq!(worn["kind"], "reply", "{worn}");
        let fire = |v: &serde_json::Value| v["value"]["stats"].as_array().unwrap().iter().find(|s| s["key"] == "FireResist").unwrap()["value"].as_f64().unwrap();
        assert!(fire(&worn) > fire(&b) + 30.0, "{worn}");
        assert_eq!(reply(&out, 12)["value"]["file"], "Stormweaver test");
        assert_eq!(reply(&out, 13)["value"]["file"], "Stormweaver test (2)");
        assert_eq!(reply(&out, 14)["kind"], "reply");
        let again = reply(&out, 15);
        let rings: Vec<&serde_json::Value> = again["value"]["slots"].as_array().unwrap().iter().filter(|s| s["slot"] == "Ring 2").collect();
        assert_eq!(rings[0]["item"]["name"], "Skull Turn", "{again}");
        assert_eq!(reply(&out, 16)["value"]["gone"], true);
        let left = reply(&out, 17);
        let names: Vec<&str> = left["value"]["builds"].as_array().unwrap().iter().filter_map(|x| x["file"].as_str()).collect();
        assert_eq!(names, vec!["Stormweaver test"], "{left}");
    }

    /// Getting stronger: the mods that bring most in a slot with PoB's
    /// weighted trade search, the trade site's listings tried in the
    /// build, a better tree worked out and taken, the best support for
    /// each skill.
    #[test]
    fn pob_engine_gets_stronger() {
        let _one = ONE_FOLDER.lock().unwrap_or_else(|e| e.into_inner());
        *BUILDS.lock().unwrap() = Some(test_builds());
        // The trade site's fetch answer (its 1.0 shape): a helmet and a ring.
        let fetched = serde_json::json!({ "result": [
            { "id": "a", "listing": { "indexed": "2026-12-12T10:00:00Z", "whisper": "", "account": { "name": "Seller" }, "price": { "type": "~b/o", "amount": 2, "currency": "divine" } },
              "item": { "rarity": "Rare", "name": "Storm Halo", "typeLine": "Sorcerous Tiara", "ilvl": 80,
                "properties": [{ "name": "[EnergyShield|Energy Shield]", "values": [["168", 1]] }],
                "requirements": [{ "name": "Level", "values": [["65", 0]] }],
                "explicitMods": [{ "description": "+142 to maximum Mana", "hash": "h1" }, { "description": "+38% to [Resistances|Lightning Resistance]", "hash": "h2" }] } },
            { "id": "b", "listing": { "indexed": "2026-12-12T11:00:00Z", "whisper": "", "account": { "name": "Other" }, "price": { "type": "~b/o", "amount": 5, "currency": "exalted" } },
              "item": { "rarity": "Rare", "name": "Doom Coil", "typeLine": "Topaz Ring", "ilvl": 75,
                "explicitMods": [{ "description": "+60 to maximum Life", "hash": "h3" }] } },
        ] })
        .to_string();
        let casting = "Metadata/Items/Gems/SkillGemConsideredCastingSupport";
        let out = ask(&[
            serde_json::json!({ "id": 1, "fn": "load", "args": { "file": "Stormweaver test" } }),
            serde_json::json!({ "id": 2, "fn": "slotmods", "args": { "slot": "Weapon 1", "goal": "damage", "maxPrice": 50, "currency": "exalted" } }),
            serde_json::json!({ "id": 3, "fn": "slotmods", "args": { "slot": "Ring 1", "goal": "defence" } }),
            serde_json::json!({ "id": 4, "fn": "slotmods", "args": { "slot": "No such slot" } }),
            serde_json::json!({ "id": 5, "fn": "offers", "args": { "slot": "Helmet", "goal": "both", "bodies": [fetched, "not json"] } }),
            serde_json::json!({ "id": 6, "fn": "wear", "args": { "slot": "Helmet", "item": "Rarity: Rare\nStorm Halo\nSorcerous Tiara\nItem Level: 80\nImplicits: 0\n+142 to maximum Mana" } }),
            serde_json::json!({ "id": 7, "fn": "undo", "args": {} }),
            serde_json::json!({ "id": 8, "fn": "retree", "args": { "goal": "both", "points": 2, "attribute": "Intelligence" } }),
            serde_json::json!({ "id": 9, "fn": "summary" }),
            serde_json::json!({ "id": 10, "fn": "applytree" }),
            serde_json::json!({ "id": 11, "fn": "applytree" }),
            serde_json::json!({ "id": 12, "fn": "undo", "args": {} }),
            serde_json::json!({ "id": 13, "fn": "resupport" }),
            serde_json::json!({ "id": 14, "fn": "swapgem", "args": { "group": 1, "gem": casting, "index": 0 } }),
            serde_json::json!({ "id": 15, "fn": "skills" }),
            serde_json::json!({ "id": 16, "fn": "swapgem", "args": { "group": 1, "gem": "no such gem" } }),
        ]);
        *BUILDS.lock().unwrap() = None;
        let value = |id: u64| {
            let r = reply(&out, id);
            assert_eq!(r["kind"], "reply", "{id}: {r}");
            r["value"].clone()
        };
        let stat = |v: &serde_json::Value, key: &str| v["stats"].as_array().unwrap().iter().find(|s| s["key"] == key).map_or(0.0, |s| s["value"].as_f64().unwrap());
        let before = value(1);

        // A wand for damage: the mods by what they bring, each with its
        // value filled in, a piece made of the best four, and the search as
        // the trade site takes it.
        let wand = value(2);
        let mods = wand["mods"].as_array().unwrap();
        assert!(mods.len() >= 5, "{wand}");
        assert!(mods.windows(2).all(|w| w[0]["worth"].as_f64() >= w[1]["worth"].as_f64()), "{wand}");
        assert!(mods.iter().all(|m| !m["text"].as_str().unwrap().contains('#') && m["worth"].as_f64().unwrap() > 0.0), "{wand}");
        assert_eq!(wand["ideal"]["lines"].as_array().map(|l| l.len()), Some(4), "{wand}");
        let query: serde_json::Value = serde_json::from_str(wand["query"].as_str().unwrap()).unwrap();
        assert_eq!(query["query"]["filters"]["type_filters"]["filters"]["category"]["option"], "weapon.wand", "{query}");
        assert_eq!(query["query"]["filters"]["trade_filters"]["filters"]["price"], serde_json::json!({ "max": 50, "option": "exalted" }), "{query}");
        assert_eq!(query["query"]["status"]["option"], "securable");
        assert_eq!(query["query"]["stats"][0]["type"], "weight");
        assert_eq!(query["query"]["stats"][0]["filters"][0]["id"], mods[0]["id"]);
        assert_eq!(query["sort"]["statgroup.0"], "desc");
        // A ring for toughness is about other mods than a wand for damage.
        let ring = value(3);
        assert_ne!(ring["mods"][0]["id"], mods[0]["id"], "{ring}");
        assert!(ring["mods"].as_array().unwrap().iter().any(|m| m["text"].as_str().unwrap().contains("Resistance")), "{ring}");
        assert_eq!(reply(&out, 4)["kind"], "error");

        // The listings: the helmet is tried in its slot (the ring does not
        // go there), with its price and the text to put it on.
        let offers = value(5);
        assert_eq!(offers["read"], 2, "{offers}");
        let list = offers["offers"].as_array().unwrap();
        assert_eq!(list.len(), 1, "{offers}");
        assert_eq!((list[0]["id"].as_str(), list[0]["amount"].as_f64(), list[0]["currency"].as_str()), (Some("a"), Some(2.0), Some("divine")), "{offers}");
        assert_eq!(list[0]["item"]["name"], "Storm Halo");
        assert!(list[0]["item"]["lines"].as_array().unwrap().iter().any(|l| l["text"] == "+38% to Lightning Resistance"), "{offers}");
        assert!(list[0]["delta"]["Mana"].as_f64().is_some(), "{offers}");
        assert!(list[0]["text"].as_str().unwrap().contains("Sorcerous Tiara"));
        // Tried on and taken off again.
        assert!(stat(&value(6), "Mana") != stat(&before, "Mana"));
        assert_eq!(stat(&value(7), "Mana"), stat(&before, "Mana"));

        // A better tree: worked out without touching the build, then taken
        // as one step, which undo takes back.
        let tree = value(8);
        let steps = tree["steps"].as_array().unwrap();
        assert!(!steps.is_empty() && tree["worth"].as_f64().unwrap() > 0.0, "{tree}");
        assert!(tree["moved"].as_u64().unwrap() <= 2, "{tree}");
        assert!(steps.iter().all(|s| !s["into"].as_array().unwrap().is_empty() && s["worth"].as_f64().unwrap() > 0.0), "{tree}");
        let same = value(9);
        assert_eq!((same["points"].as_u64(), same["dps"].as_f64()), (before["points"].as_u64(), before["dps"].as_f64()), "{same}");
        let taken = value(10);
        assert!(taken["points"].as_u64() > before["points"].as_u64() && taken["points"].as_u64() <= taken["allowed"].as_u64(), "{taken}");
        assert!(taken["dps"].as_f64() > before["dps"].as_f64() && taken["undo"] == true, "{taken}");
        assert_eq!(tree["alloc"].as_array().map(|a| a.len()), taken["alloc"].as_array().map(|a| a.len()));
        let twice = reply(&out, 11);
        assert_eq!(twice["kind"], "error", "{twice}");
        assert!(twice["value"].as_str().unwrap().contains("work it out again"), "{twice}");
        let back = value(12);
        assert_eq!((back["points"].as_u64(), back["dps"].as_f64()), (before["points"].as_u64(), before["dps"].as_f64()), "{back}");

        // The supports: the main skill first, one proposal a skill, no
        // support proposed twice.
        let supports = value(13);
        let groups = supports["groups"].as_array().unwrap();
        assert!(groups.len() >= 2 && groups[0]["main"] == true, "{supports}");
        let ideas: Vec<&str> = groups.iter().filter_map(|g| g["idea"]["name"].as_str()).collect();
        assert!(!ideas.is_empty(), "{supports}");
        let mut once = ideas.clone();
        once.sort_unstable();
        once.dedup();
        assert_eq!(once.len(), ideas.len(), "{supports}");
        assert!(groups[0]["idea"]["pct"].as_f64().unwrap() > 1.0 && groups[0]["idea"]["gem"].as_str().is_some(), "{supports}");
        assert!(value(14)["undo"] == true);
        let skills = value(15);
        assert!(skills["groups"][0]["gems"].as_array().unwrap().iter().any(|g| g["name"] == "Considered Casting"), "{skills}");
        assert_eq!(reply(&out, 16)["kind"], "error");
    }

    /// The adviser: the mechanics by name with what of the character touches
    /// each, a mechanic's map (what makes it, uses it, makes it stronger,
    /// with the real limits of each skill), a skill tried in the build, put
    /// in and taken out again, and the text to talk it through elsewhere.
    #[test]
    fn pob_engine_advises() {
        let _one = ONE_FOLDER.lock().unwrap_or_else(|e| e.into_inner());
        *BUILDS.lock().unwrap() = Some(test_builds());
        let snap = "Metadata/Items/Gems/SkillGemSnap";
        let step = "Metadata/Items/Gems/SkillGemShadowstepReservation";
        let trap = "Metadata/Items/Gems/SkillGemElectrocutionTrap";
        let out = ask(&[
            serde_json::json!({ "id": 1, "fn": "load", "args": { "file": "Stormweaver test" } }),
            serde_json::json!({ "id": 2, "fn": "mechanics" }),
            serde_json::json!({ "id": 3, "fn": "idea", "args": { "id": "shade" } }),
            serde_json::json!({ "id": 4, "fn": "idea", "args": { "id": "shade", "others": true, "price": false } }),
            serde_json::json!({ "id": 5, "fn": "idea", "args": { "word": "remnants" } }),
            serde_json::json!({ "id": 6, "fn": "idea", "args": { "word": "wither" } }),
            serde_json::json!({ "id": 7, "fn": "idea", "args": { "word": "st" } }),
            serde_json::json!({ "id": 8, "fn": "tryskill", "args": { "gem": snap, "id": "infusion" } }),
            serde_json::json!({ "id": 9, "fn": "tryskill", "args": { "gem": step, "id": "shade" } }),
            serde_json::json!({ "id": 10, "fn": "tryskill", "args": { "gem": trap, "id": "trap" } }),
            serde_json::json!({ "id": 11, "fn": "summary" }),
            serde_json::json!({ "id": 12, "fn": "addskill", "args": { "gem": snap, "level": 8, "supports": ["Metadata/Items/Gems/SkillGemConsideredCastingSupport", "no such gem"] } }),
            serde_json::json!({ "id": 13, "fn": "skills" }),
            serde_json::json!({ "id": 14, "fn": "undo", "args": {} }),
            serde_json::json!({ "id": 15, "fn": "brief", "args": { "id": "shade" } }),
            serde_json::json!({ "id": 16, "fn": "tryskill", "args": { "gem": "no such gem" } }),
            serde_json::json!({ "id": 17, "fn": "idea", "args": { "id": "stealth", "price": false } }),
        ]);
        *BUILDS.lock().unwrap() = None;
        let value = |id: u64| {
            let r = reply(&out, id);
            assert_eq!(r["kind"], "reply", "{id}: {r}");
            r["value"].clone()
        };
        let named = |list: &serde_json::Value, name: &str| list.as_array().unwrap().iter().find(|e| e["name"] == name).cloned().unwrap_or(serde_json::Value::Null);
        let before = value(1);

        // The list: Shades first, and what the character already does with
        // Infusions (Orb of Storms makes them, Arc uses them up).
        let all = value(2);
        let list = all["mechanics"].as_array().unwrap();
        assert_eq!(list[0]["id"], "shade", "{all}");
        assert!(list.iter().all(|m| m["skills"].as_u64().unwrap() + m["nodes"].as_u64().unwrap() > 0), "{all}");
        let infusion = list.iter().find(|m| m["id"] == "infusion").unwrap();
        assert!(infusion["yours"] == true && infusion["makes"][0] == "Orb of Storms" && infusion["uses"].as_array().unwrap().contains(&"Arc".into()), "{infusion}");
        assert!(list.iter().find(|m| m["id"] == "shade").unwrap()["yours"] == false);

        // Shades: Shadowstep makes them and a caster can use it; Shroud
        // makes them too but asks for a dagger; the supports and passives
        // for them, the passives with their way from the tree; Stealth
        // goes with it.
        let shade = value(3);
        let shadowstep = named(&shade["skills"], "Shadowstep");
        assert!(shadowstep["role"] == "makes" && shadowstep["blocked"] == false && shadowstep["lines"][0].as_str().unwrap().contains("Shade"), "{shadowstep}");
        // Since PoB 0.27 it is a unique's skill, not a gem: said so.
        assert!(shadowstep["limits"].as_array().unwrap().iter().any(|l| l["kind"] == "item" && l["text"].as_str().unwrap().contains("Nightwalker")), "{shadowstep}");
        let shroud = named(&shade["skills"], "Shroud");
        assert!(shroud["role"] == "makes" && shroud["blocked"] == true, "{shroud}");
        assert!(shroud["limits"].as_array().unwrap().iter().any(|l| l["kind"] == "weapon" && l["text"].as_str().unwrap().contains("Dagger")), "{shroud}");
        // Usable before blocked within a part.
        let skills = shade["skills"].as_array().unwrap();
        let place = |name: &str| skills.iter().position(|e| e["name"] == name).unwrap();
        assert!(place("Shadowstep") < place("Shroud"), "{shade}");
        assert_eq!(named(&shade["supports"], "Volatile Shades")["role"], "scales", "{shade}");
        let damage = named(&shade["nodes"], "Shade Damage");
        assert!(damage["role"] == "scales" && damage["count"].as_u64().unwrap() > 1 && damage["dist"].as_u64().unwrap() < 1000, "{damage}");
        assert!(shade["links"].as_array().unwrap().iter().any(|l| l["id"] == "stealth"), "{shade}");
        // Another ascendancy's passives only when asked for.
        assert!(shade["others"].as_u64().unwrap() > 0 && shade["nodes"].as_array().unwrap().iter().all(|n| n["foreign"] == false), "{shade}");
        let wide = value(4);
        assert!(wide["nodes"].as_array().unwrap().iter().any(|n| n["foreign"] == true), "{wide}");
        assert!(wide["skills"].as_array().unwrap().iter().all(|e| e["dps"].is_null()), "{wide}");

        // A typed word: a listed mechanic by its name, or any other word.
        let remnants = value(5);
        assert_eq!(remnants["id"], "remnant", "{remnants}");
        let orb = named(&remnants["skills"], "Orb of Storms");
        assert!(orb["yours"] == "Orb of Storms" && orb["role"] == "makes" && orb["dps"].as_f64().unwrap() > 0.0, "{orb}");
        assert!(named(&remnants["supports"], "Abundant Remnants I")["fits"].as_array().unwrap().contains(&"Orb of Storms".into()), "{remnants}");
        let wither = value(6);
        assert!(wither["typed"] == true && wither["name"] == "Wither" && !wither["nodes"].as_array().unwrap().is_empty(), "{wither}");
        assert_eq!(reply(&out, 7)["kind"], "error");

        // A spell tried: supports found, its damage against the main
        // skill's, what of the gear carries over.
        let tried = value(8);
        assert!(tried["computed"] == true && tried["dps"].as_f64() > tried["bare"].as_f64() && tried["bare"].as_f64().unwrap() > 0.0, "{tried}");
        let found = tried["supports"].as_array().unwrap();
        assert!(!found.is_empty() && found.len() <= 5 && found.iter().all(|s| s["gain"].as_f64().unwrap() >= 1.0), "{tried}");
        assert!(tried["main"]["name"] == "Arc" && tried["main"]["dps"].as_f64() == before["dps"].as_f64(), "{tried}");
        let carried = tried["carry"]["items"].as_array().unwrap();
        assert!(carried[0]["label"] == "Main hand" && carried[0]["this"].as_f64().unwrap() > 10.0 && carried[0]["main"].as_f64().unwrap() > 10.0, "{tried}");
        assert!(tried["carry"]["tree"]["this"].as_f64().unwrap() > 0.0 && !tried["helps"].as_array().unwrap().is_empty(), "{tried}");
        // Shadowstep: no damage to compute, said so.
        let stepped = value(9);
        assert!(stepped["computed"] == false && stepped["carry"].is_null() && stepped["supports"].as_array().unwrap().is_empty(), "{stepped}");
        assert!(stepped["why"].as_array().unwrap().iter().any(|w| w.as_str().unwrap().contains("computes no damage")), "{stepped}");
        // A trap is an attack: a wand brings it nothing, and the
        // attributes carry only a low level of it.
        let trapped = value(10);
        let why: Vec<&str> = trapped["why"].as_array().unwrap().iter().filter_map(|w| w.as_str()).collect();
        assert!(why.iter().any(|w| w.contains("bare hands")) && why.iter().any(|w| w.contains("Arc is a spell")), "{trapped}");
        assert!(why.iter().any(|w| w.contains("Dexterity")) && trapped["level"].as_u64() < trapped["top"].as_u64(), "{trapped}");
        assert!(trapped["full"]["dps"].as_f64() > trapped["dps"].as_f64(), "{trapped}");
        // Trying changed nothing.
        let same = value(11);
        assert_eq!((same["dps"].as_f64(), same["undo"].as_bool()), (before["dps"].as_f64(), Some(false)), "{same}");

        // Put in with its support (one step), and taken out again.
        assert!(value(12)["undo"] == true);
        let groups = value(13)["groups"].as_array().unwrap().clone();
        let last = groups.last().unwrap();
        assert_eq!(last["gems"].as_array().map(|g| g.len()), Some(2), "{last}");
        assert!(last["gems"][0]["name"] == "Snap" && last["gems"][0]["level"] == 8 && last["gems"][1]["name"] == "Considered Casting", "{last}");
        assert_eq!(value(14)["undo"], false);

        // The text: the character, then the idea's map.
        let brief = value(15)["text"].as_str().unwrap().to_string();
        assert!(brief.contains("Sorceress / Stormweaver, level 72") && brief.contains("Main skill: Arc"), "{brief}");
        assert!(brief.contains("- Main hand: Storm Call (Attuned Wand)") && brief.contains("Idea looked at: Shades") && brief.contains("  - Shadowstep"), "{brief}");
        assert_eq!(reply(&out, 16)["kind"], "error");

        // Synergies: a Stealth passive that collects Remnants ties in with
        // the Remnants the character's Orb of Storms makes.
        let stealth = value(17);
        let oath = named(&stealth["nodes"], "Oath of the Brotherhood");
        assert!(oath["role"] == "uses" && oath["ties"][0]["id"] == "remnant" && oath["ties"][0]["with"].as_str().unwrap().contains("Orb of Storms"), "{oath}");
        assert!(named(&stealth["skills"], "Shadowstep")["ties"].as_array().unwrap().is_empty(), "{stealth}");
    }

    /// Another saved build read without opening it, what each setting is
    /// worth, the campaign's rewards, Chaos Inoculation, and the free points
    /// a better tree spends.
    #[test]
    fn pob_engine_compares_and_explains() {
        let _one = ONE_FOLDER.lock().unwrap_or_else(|e| e.into_inner());
        *BUILDS.lock().unwrap() = Some(test_builds());
        let out = ask(&[
            serde_json::json!({ "id": 1, "fn": "load", "args": { "file": "Stormweaver test" } }),
            serde_json::json!({ "id": 2, "fn": "peek", "args": { "file": "Stormweaver test" } }),
            serde_json::json!({ "id": 3, "fn": "summary" }),
            serde_json::json!({ "id": 4, "fn": "config" }),
            serde_json::json!({ "id": 5, "fn": "configworth", "args": { "section": "When In Combat" } }),
            serde_json::json!({ "id": 6, "fn": "tree" }),
            serde_json::json!({ "id": 7, "fn": "peek", "args": { "file": "no such build" } }),
            serde_json::json!({ "id": 8, "fn": "summary" }),
        ]);
        let value = |id: u64| {
            let r = reply(&out, id);
            assert_eq!(r["kind"], "reply", "{id}: {r}");
            r["value"].clone()
        };
        let (open, seen) = (value(1), value(2));
        assert!(seen["ascendancy"] == "Stormweaver" && seen["level"] == 72, "{seen}");
        let ids: std::collections::HashSet<u64> = seen["nodes"].as_array().unwrap().iter().filter_map(|n| n["id"].as_u64()).collect();
        let taken: std::collections::HashSet<u64> = open["alloc"].as_array().unwrap().iter().filter_map(|n| n.as_u64()).collect();
        assert!(ids.len() > 60 && ids.is_subset(&taken), "{ids:?} {taken:?}");
        let arc = seen["skills"].as_array().unwrap().iter().find(|s| s["name"] == "Arc").unwrap();
        assert!(arc["main"] == true && arc["supports"].as_array().unwrap().iter().any(|g| g["name"] == "Controlled Destruction"), "{arc}");
        assert!(seen["gear"].as_array().unwrap().iter().any(|g| g["item"]["title"] == "Storm Call" && g["text"].as_str().unwrap().contains("Attuned Wand")), "{seen}");
        assert_eq!(reply(&out, 7)["kind"], "error");
        // Looking changed nothing.
        assert_eq!(value(3)["stats"], value(8)["stats"]);

        // Each setting: what it asks, and what it would bring.
        let config = value(4).to_string();
        assert!(config.contains("Quest Rewards") && config.contains("buffOnslaught"), "{config}");
        let worth = value(5);
        assert!(worth["worth"]["buffOnslaught"]["dps"].as_f64().unwrap() > 0.0, "{worth}");

        // The tree's pictures, bends and emotions.
        let tree = value(6);
        let nodes = tree["nodes"].as_array().unwrap();
        assert!(tree["links"].as_array().unwrap().iter().any(|l| l.as_array().unwrap().len() == 5));
        assert!(nodes.iter().any(|n| n["recipe"].as_array().is_some_and(|r| r.len() == 3)) && nodes.iter().filter(|n| n["at"].is_array()).count() > 1000);
        let inoculation = nodes.iter().find(|n| n["name"] == "Chaos Inoculation").unwrap()["id"].clone();
        let stat = |v: &serde_json::Value, key: &str| v["stats"].as_array().unwrap().iter().find(|s| s["key"] == key).and_then(|s| s["value"].as_f64());

        let out = ask(&[
            serde_json::json!({ "id": 1, "fn": "load", "args": { "file": "Stormweaver test" } }),
            serde_json::json!({ "id": 2, "fn": "level", "args": { "level": 100 } }),
            serde_json::json!({ "id": 3, "fn": "take", "args": { "id": inoculation, "attribute": "Intelligence" } }),
        ]);
        *BUILDS.lock().unwrap() = None;
        let immune = reply(&out, 3)["value"].clone();
        assert!(immune["inoculated"] == true && stat(&immune, "ChaosResist") == Some(100.0), "{immune}");
    }

    /// The build judged (src/pob_judge.lua; MN, 2026-12-23): points for a
    /// mana flask do nothing beside Lavianga's Spirits, the settings are
    /// advised from the build and from what the person said, another build
    /// is measured without touching the open one, and a better tree keeps
    /// what must stay.
    #[test]
    fn pob_engine_judges_the_build() {
        let _one = ONE_FOLDER.lock().unwrap_or_else(|e| e.into_inner());
        *BUILDS.lock().unwrap() = Some(test_builds());
        let spirits = "Rarity: UNIQUE\nLavianga's Spirits\nGargantuan Mana Flask\nThis Flask cannot be Used but applies its Effect constantly\n75% reduced Amount Recovered";
        let out = ask(&[
            serde_json::json!({ "id": 1, "fn": "load", "args": { "file": "Stormweaver test" } }),
            serde_json::json!({ "id": 2, "fn": "node", "args": { "id": 46972 } }),
            serde_json::json!({ "id": 3, "fn": "wear", "args": { "slot": "Flask 2", "item": spirits, "replace": true } }),
            serde_json::json!({ "id": 4, "fn": "node", "args": { "id": 46972 } }),
            serde_json::json!({ "id": 5, "fn": "config" }),
            serde_json::json!({ "id": 6, "fn": "summary" }),
            serde_json::json!({ "id": 7, "fn": "measure", "args": { "file": "Stormweaver test" } }),
            serde_json::json!({ "id": 8, "fn": "summary" }),
            serde_json::json!({ "id": 9, "fn": "asif", "args": { "take": [{ "id": 61338, "set": 0 }], "give": [41905] } }),
            serde_json::json!({ "id": 10, "fn": "summary" }),
            serde_json::json!({ "id": 11, "fn": "profile", "args": { "profile": { "crit": "yes" } } }),
            serde_json::json!({ "id": 12, "fn": "config" }),
            serde_json::json!({ "id": 13, "fn": "setconfig", "args": { "on": ["conditionEnemyChilled"] } }),
            serde_json::json!({ "id": 14, "fn": "undo", "args": {} }),
            serde_json::json!({ "id": 15, "fn": "retree", "args": { "goal": "damage", "points": 1, "attribute": "Intelligence", "notables": true, "resists": true, "keep": [41905] } }),
        ]);
        *BUILDS.lock().unwrap() = None;
        let value = |id: u64| {
            let r = reply(&out, id);
            assert_eq!(r["kind"], "reply", "{id}: {r}");
            r["value"].clone()
        };
        // The same point: it works with a flask one uses, not with this one.
        assert_eq!(value(2)["judged"]["says"], "yes", "{}", value(2));
        assert!(value(2)["own"].is_object(), "what the point itself is worth");
        let judged = value(4)["judged"].clone();
        assert!(judged["says"] == "no" && judged["why"].as_str().unwrap().contains("Lavianga's Spirits"), "{judged}");
        assert!(value(4)["now"]["Mana"].as_f64().unwrap() > 0.0);

        let advice = |config: &serde_json::Value, var: &str| {
            let sections = config["sections"].as_array().unwrap();
            let options = sections.iter().flat_map(|s| s["options"].as_array().unwrap());
            options.clone().find(|o| o["var"] == var).unwrap()["advice"].clone()
        };
        let crit = advice(&value(5), "conditionCritRecently");
        assert!(crit["says"] == "off" && crit["why"].as_str().unwrap().contains("Controlled Destruction"), "{crit}");
        assert_eq!(advice(&value(12), "conditionCritRecently")["says"], "on");

        // Another build measured, other points tried: the open one stays.
        assert!(value(7)["dps"].as_f64().unwrap() > 0.0 && value(7)["about"]["skill"] == "Arc", "{}", value(7));
        assert_eq!(value(6), value(8));
        assert!(value(9)["delta"]["dps"].as_f64().unwrap() > 0.0);
        assert_eq!(value(6), value(10));
        // Several settings at once are one step back.
        assert!(value(13)["undo"] == true);
        assert_eq!(value(14)["stats"], value(10)["stats"]);
        // Gravedigger does nothing here, and is kept all the same.
        for step in value(15)["steps"].as_array().unwrap() {
            assert!(step["out"].as_array().unwrap().iter().all(|p| p["id"] != 41905), "{step}");
        }
    }

    /// A build that lives on freezing and on what its skills do together
    /// (MN, 2026-12-24): the advice looks at all of it, and a newer copy of
    /// a kept build leaves the person's settings as they are.
    /// A point that gives a buff, and one an amulet gives (MN, 2026-12-24:
    /// Archon of the Storm was called useless beside "Allocates Dominion").
    #[test]
    fn pob_engine_counts_points_from_items() {
        let _one = ONE_FOLDER.lock().unwrap_or_else(|e| e.into_inner());
        let dir = std::env::temp_dir().join(format!("gc-anoint-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        std::fs::create_dir_all(&dir).unwrap();
        std::fs::copy(test_builds().join("Stormweaver test.xml"), dir.join("Stormweaver test.xml")).unwrap();
        *BUILDS.lock().unwrap() = Some(dir.clone());
        let amulet = "Rarity: RARE\nDread Medallion\nGold Amulet\nImplicits: 1\n{enchant}Allocates Dominion\n+31 to Intelligence";
        let out = ask(&[
            serde_json::json!({ "id": 1, "fn": "load", "args": { "file": "Stormweaver test" } }),
            serde_json::json!({ "id": 2, "fn": "take", "args": { "id": 27434 } }),
            serde_json::json!({ "id": 3, "fn": "node", "args": { "id": 27434 } }),
            serde_json::json!({ "id": 4, "fn": "wear", "args": { "slot": "Amulet", "item": amulet } }),
            serde_json::json!({ "id": 5, "fn": "about" }),
            serde_json::json!({ "id": 6, "fn": "node", "args": { "id": 27434 } }),
            serde_json::json!({ "id": 7, "fn": "node", "args": { "id": 26214 } }),
            serde_json::json!({ "id": 8, "fn": "retree", "args": { "goal": "damage", "points": 1 } }),
        ]);
        let value = |id: u64| {
            let r = reply(&out, id);
            assert_eq!(r["kind"], "reply", "{id}: {r}");
            r["value"].clone()
        };
        // The point gives the buff itself, with or without the amulet.
        assert_eq!(value(3)["judged"]["says"], "yes", "{}", value(3)["judged"]);
        assert!(value(5)["bad"].as_array().unwrap().iter().all(|b| b["id"] != 27434), "{}", value(5)["bad"]);
        assert!(value(6)["judged"]["why"].as_str().unwrap().contains("Dominion"), "{}", value(6)["judged"]);
        assert_eq!(value(7)["from"], "Dread Medallion", "{}", value(7));
        // PoB has no number for it: never offered to give back.
        let tree = value(8);
        assert!(tree["kept"].as_array().unwrap().iter().any(|n| n == "Archon of the Storm"), "{tree}");
        assert!(tree["steps"].as_array().unwrap().iter().all(|s| s["out"].as_array().unwrap().iter().all(|o| o["id"] != 27434)), "{tree}");
        *BUILDS.lock().unwrap() = None;
        let _ = std::fs::remove_dir_all(&dir);
    }

    #[test]
    fn pob_engine_sees_the_whole_build() {
        let _one = ONE_FOLDER.lock().unwrap_or_else(|e| e.into_inner());
        // A folder of its own: builds are saved and renamed here.
        let dir = std::env::temp_dir().join(format!("gc-whole-build-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        std::fs::create_dir_all(&dir).unwrap();
        std::fs::copy(test_builds().join("Stormweaver test.xml"), dir.join("Stormweaver test.xml")).unwrap();
        *BUILDS.lock().unwrap() = Some(dir.clone());
        let gem = |id: u64, name: &str, group: u64| serde_json::json!({ "id": id, "fn": "addgem", "args": { "gem": format!("Metadata/Items/Gems/SkillGem{name}"), "group": group } });
        let out = ask(&[
            serde_json::json!({ "id": 1, "fn": "load", "args": { "file": "Stormweaver test" } }),
            gem(2, "FrostWall", 0),
            serde_json::json!({ "id": 3, "fn": "skills" }),
            gem(4, "SpellCascadeSupport", 6),
            gem(5, "Snap", 0),
            gem(6, "Comet", 0),
            gem(7, "IceNova", 0),
            gem(8, "ElementalWeakness", 0),
            serde_json::json!({ "id": 9, "fn": "about" }),
            serde_json::json!({ "id": 10, "fn": "config" }),
            serde_json::json!({ "id": 11, "fn": "node", "args": { "id": 8867 } }),
            serde_json::json!({ "id": 12, "fn": "take", "args": { "id": 8867 } }),
            serde_json::json!({ "id": 13, "fn": "node", "args": { "id": 39204 } }),
            serde_json::json!({ "id": 14, "fn": "node", "args": { "id": 59214 } }),
            serde_json::json!({ "id": 15, "fn": "resupport" }),
            serde_json::json!({ "id": 16, "fn": "items" }),
            serde_json::json!({ "id": 17, "fn": "setconfig", "args": { "var": "conditionEnemyFrozen", "value": true } }),
            serde_json::json!({ "id": 18, "fn": "save", "args": { "name": "Mine", "replace": true } }),
            serde_json::json!({ "id": 19, "fn": "load", "args": { "file": "Stormweaver test" } }),
            serde_json::json!({ "id": 20, "fn": "code" }),
        ]);
        let value = |id: u64| {
            let r = reply(&out, id);
            assert_eq!(r["kind"], "reply", "{id}: {r}");
            r["value"].clone()
        };
        let frozen = |config: &serde_json::Value| {
            let sections = config["sections"].as_array().unwrap();
            sections.iter().flat_map(|s| s["options"].as_array().unwrap()).find(|o| o["var"] == "conditionEnemyFrozen").unwrap().clone()
        };
        assert_eq!(value(3)["groups"].as_array().unwrap().len(), 6);
        let about = value(9);
        assert!(about["freeze"] == true && about["freezeBy"] == "Frost Wall", "{about}");
        let wall = about["skills"].as_array().unwrap().iter().find(|s| s["name"] == "Frost Wall").unwrap().clone();
        assert!(wall["counts"] == true && wall["beyond"].is_string(), "{wall}");
        assert_eq!(frozen(&value(10))["advice"]["says"], "on", "{}", frozen(&value(10)));
        // "You have Arcane Surge" gives it; lines about cursed enemies are
        // not about the character's own life.
        for id in [11, 13, 14] {
            assert_eq!(value(id)["judged"]["says"], "yes", "{id}: {}", value(id)["judged"]);
        }
        // What the point does for the other skills is told too.
        assert!(value(11)["others"].as_array().is_some_and(|l| !l.is_empty()), "{}", value(11));
        // Spell Cascade cannot be computed in full: never called weak.
        let groups = value(15)["groups"].as_array().unwrap().clone();
        let wall = groups.iter().find(|g| g["label"] == "Frost Wall").unwrap();
        assert!(wall["supports"].as_array().unwrap().iter().any(|s| s["name"] == "Spell Cascade" && s["unseen"] == true), "{wall}");
        assert!(groups.iter().all(|g| g["idea"]["swap"]["out"] != "Spell Cascade"), "{wall}");
        // The base values of the gear.
        let slots = value(16)["slots"].as_array().unwrap().clone();
        let body = slots.iter().find(|s| s["slot"] == "Body Armour").unwrap();
        assert!(body["item"]["stats"].as_array().unwrap().iter().any(|v| v[0] == "Energy Shield" && v[1].as_f64().unwrap() > 100.0), "{body}");

        let out = ask(&[
            serde_json::json!({ "id": 1, "fn": "load", "args": { "code": value(20)["code"], "keep": "Mine" } }),
            serde_json::json!({ "id": 2, "fn": "config" }),
            serde_json::json!({ "id": 3, "fn": "load", "args": { "code": value(20)["code"] } }),
            serde_json::json!({ "id": 4, "fn": "config" }),
            serde_json::json!({ "id": 5, "fn": "rename", "args": { "file": "Mine", "name": "Sevi" } }),
            serde_json::json!({ "id": 6, "fn": "load", "args": { "file": "Sevi" } }),
            serde_json::json!({ "id": 7, "fn": "level", "args": { "level": 80 } }),
            serde_json::json!({ "id": 8, "fn": "save", "args": { "name": "Sevi", "replace": true, "before": true } }),
        ]);
        *BUILDS.lock().unwrap() = None;
        let _ = std::fs::remove_dir_all(&dir);
        assert_eq!(frozen(&reply(&out, 2)["value"])["value"], true, "the settings stay");
        assert_ne!(frozen(&reply(&out, 4)["value"])["value"], true);
        assert_eq!(reply(&out, 5)["value"]["file"], "Sevi");
        assert_eq!(reply(&out, 6)["kind"], "reply");
        // What an update replaced can come back.
        assert_eq!(reply(&out, 7)["value"]["level"], 80);
        let before = ask(&[serde_json::json!({ "id": 1, "fn": "load", "args": { "code": reply(&out, 8)["value"]["before"] } })]);
        assert_eq!(reply(&before, 1)["value"]["level"], reply(&out, 6)["value"]["level"]);
    }

    /// Only what surely does nothing is called so: with Chaos Inoculation
    /// neither the keystone nor "5% of Maximum Life Converted to Energy
    /// Shield" is, a plain life line is, and a line about the enemy's
    /// accuracy says nothing about the build's own attacks. The point's
    /// answer has each skill's damage before and after.
    #[test]
    fn pob_engine_calls_only_the_certain_useless() {
        let _one = ONE_FOLDER.lock().unwrap_or_else(|e| e.into_inner());
        *BUILDS.lock().unwrap() = Some(test_builds());
        let take = |id: u64, node: u64| serde_json::json!({ "id": id, "fn": "take", "args": { "id": node } });
        let node = |id: u64, node: u64| serde_json::json!({ "id": id, "fn": "node", "args": { "id": node } });
        let out = ask(&[
            serde_json::json!({ "id": 1, "fn": "load", "args": { "file": "Stormweaver test" } }),
            take(2, 56349),
            take(3, 44299),
            serde_json::json!({ "id": 4, "fn": "about" }),
            node(5, 56349),
            node(6, 44299),
            node(7, 59541),
            serde_json::json!({ "id": 8, "fn": "tree" }),
        ]);
        let value = |id: u64| {
            let r = reply(&out, id);
            assert_eq!(r["kind"], "reply", "{id}: {r}");
            r["value"].clone()
        };
        let about = value(4);
        let bad = about["bad"].as_array().unwrap();
        assert!(about["inoculated"] == true && bad.iter().all(|b| b["says"] == "no"), "{about}");
        assert!(bad.iter().all(|b| b["id"] != 56349 && b["id"] != 44299), "{bad:?}");
        assert!(bad.iter().any(|b| b["name"] == "Minion Life"), "{bad:?}");
        for id in [5, 6] {
            let judged = value(id)["judged"].clone();
            assert!(judged["says"] == "yes" && judged["lines"].as_array().unwrap().iter().all(|l| l["ok"] != false), "{id}: {judged}");
        }
        // A point of two lines that both speak of minions.
        assert!(value(7)["judged"]["says"] == "no", "{}", value(7)["judged"]);
        let point = value(6);
        assert!(point["delta"]["EnergyShield"].as_f64().unwrap() < 0.0 && point["now"]["EnergyShieldRecharge"].as_f64().unwrap() > 0.0, "{point}");
        assert!(point["skills"].as_array().unwrap().iter().any(|s| s["now"].as_f64().unwrap() > 0.0 && s["after"].is_number()), "{point}");
        // The same with lines of the whole tree.
        let nodes = value(8)["nodes"].as_array().unwrap().clone();
        let with = |line: &str| nodes.iter().find(|n| n["sd"].as_array().is_some_and(|sd| sd.iter().any(|l| l == line))).unwrap()["id"].as_u64().unwrap();
        let (life, accuracy, breaks) = (with("2% increased maximum Life"), with("Enemies have an Accuracy Penalty against you based on Distance"), with("Break 25% increased Armour"));
        let out = ask(&[
            serde_json::json!({ "id": 1, "fn": "load", "args": { "file": "Stormweaver test" } }),
            take(2, 56349),
            node(3, life),
            node(4, accuracy),
            node(5, breaks),
        ]);
        *BUILDS.lock().unwrap() = None;
        assert_eq!(reply(&out, 3)["value"]["judged"]["lines"][0]["ok"], false, "{}", reply(&out, 3));
        for (id, line) in [(4, "Enemies have an Accuracy Penalty against you based on Distance"), (5, "Break 25% increased Armour")] {
            let r = reply(&out, id);
            let at = nodes.iter().find(|n| n["id"] == r["value"]["id"]).unwrap()["sd"].as_array().unwrap().iter().position(|l| l == line).unwrap();
            assert_ne!(r["value"]["judged"]["lines"][at]["ok"], false, "{r}");
        }
    }

    /// The build changed in the planner: points taken and given back, undo,
    /// an attribute point turned, level, class, gems priced and put in and
    /// out, an item taken off, a new character.
    #[test]
    fn pob_engine_edits_the_build() {
        let _one = ONE_FOLDER.lock().unwrap_or_else(|e| e.into_inner());
        *BUILDS.lock().unwrap() = Some(test_builds());
        let nova = "Metadata/Items/Gems/SkillGemIceNova";
        let out = ask(&[
            serde_json::json!({ "id": 1, "fn": "load", "args": { "file": "Stormweaver test" } }),
            serde_json::json!({ "id": 2, "fn": "node", "args": { "id": 8867 } }),
            serde_json::json!({ "id": 3, "fn": "take", "args": { "id": 8867, "attribute": "Intelligence" } }),
            serde_json::json!({ "id": 4, "fn": "take", "args": { "id": 8867 } }),
            serde_json::json!({ "id": 5, "fn": "undo", "args": {} }),
            serde_json::json!({ "id": 6, "fn": "undo", "args": {} }),
            serde_json::json!({ "id": 7, "fn": "undo", "args": {} }),
            serde_json::json!({ "id": 8, "fn": "undo", "args": { "redo": true } }),
            serde_json::json!({ "id": 9, "fn": "attribute", "args": { "id": 11672, "attribute": "Intelligence" } }),
            serde_json::json!({ "id": 10, "fn": "level", "args": { "level": 90 } }),
            serde_json::json!({ "id": 11, "fn": "classes" }),
            serde_json::json!({ "id": 12, "fn": "class", "args": { "class": "Sorceress", "ascendancy": "Chronomancer" } }),
            serde_json::json!({ "id": 13, "fn": "gems", "args": { "text": "", "support": true, "group": 1, "price": true, "most": 5 } }),
            serde_json::json!({ "id": 14, "fn": "gems", "args": { "text": "arc", "support": false } }),
            serde_json::json!({ "id": 15, "fn": "addgem", "args": { "gem": nova } }),
            serde_json::json!({ "id": 16, "fn": "addgem", "args": { "group": 6, "gem": "Metadata/Items/Gems/SkillGemConsideredCastingSupport" } }),
            serde_json::json!({ "id": 17, "fn": "setgem", "args": { "group": 6, "index": 1, "level": 5 } }),
            serde_json::json!({ "id": 18, "fn": "skills" }),
            serde_json::json!({ "id": 19, "fn": "dropgem", "args": { "group": 6, "index": 2 } }),
            serde_json::json!({ "id": 20, "fn": "dropgem", "args": { "group": 6, "index": 1 } }),
            serde_json::json!({ "id": 21, "fn": "dropgroup", "args": { "group": 1 } }),
            serde_json::json!({ "id": 22, "fn": "skills" }),
            serde_json::json!({ "id": 23, "fn": "unwear", "args": { "slot": "Helmet" } }),
            serde_json::json!({ "id": 24, "fn": "unwear", "args": { "slot": "Helmet" } }),
            serde_json::json!({ "id": 25, "fn": "new", "args": { "class": "Shadow", "ascendancy": "Assassin", "level": 20 } }),
            serde_json::json!({ "id": 26, "fn": "take", "args": { "id": 8867 } }),
            serde_json::json!({ "id": 27, "fn": "skills" }),
            serde_json::json!({ "id": 28, "fn": "addgem", "args": { "gem": nova } }),
            serde_json::json!({ "id": 29, "fn": "new", "args": { "class": "No such class" } }),
        ]);
        *BUILDS.lock().unwrap() = None;
        let value = |id: u64| {
            let r = reply(&out, id);
            assert_eq!(r["kind"], "reply", "{id}: {r}");
            r["value"].clone()
        };
        let stat = |v: &serde_json::Value, key: &str| v["stats"].as_array().unwrap().iter().find(|s| s["key"] == key).map_or(0.0, |s| s["value"].as_f64().unwrap());

        // The points by kind, what the level allows, nothing to undo yet.
        let b = value(1);
        assert_eq!((b["points"].as_u64(), b["ascPoints"].as_u64(), b["allowed"].as_u64()), (Some(64), Some(4), Some(95)), "{b}");
        assert_eq!((b["undo"].as_bool(), b["redo"].as_bool()), (Some(false), Some(false)));
        assert_eq!(b["attrs"]["11672"], "Strength", "{b}");

        // A point two steps away: the way to it is told, a click takes
        // both, the next click gives the one back.
        let node = value(2);
        assert_eq!(node["path"].as_array().unwrap().len(), 2, "{node}");
        assert_eq!((node["alloc"].as_bool(), node["reach"].as_bool()), (Some(false), Some(true)));
        let taken = value(3);
        assert_eq!(taken["ascPoints"], 6, "{taken}");
        assert!(taken["dps"].as_f64().unwrap() > b["dps"].as_f64().unwrap() + 100.0, "{taken}");
        assert!(taken["alloc"].as_array().unwrap().iter().any(|n| n == 8867));
        assert_eq!(taken["undo"], true);
        assert_eq!(value(4)["ascPoints"], 5);
        // Back step by step, and forward again.
        assert_eq!((value(5)["ascPoints"].as_u64(), value(5)["redo"].as_bool()), (Some(6), Some(true)));
        assert_eq!((value(6)["ascPoints"].as_u64(), value(6)["undo"].as_bool()), (Some(4), Some(false)));
        assert_eq!(reply(&out, 7)["kind"], "error");
        assert_eq!(value(8)["ascPoints"], 6);

        // An attribute point turned: five strength become intelligence.
        let turned = value(9);
        assert_eq!(turned["attrs"]["11672"], "Intelligence", "{turned}");
        assert_eq!(stat(&turned, "Int") - stat(&b, "Int"), 5.0);
        assert_eq!(stat(&turned, "Str") - stat(&b, "Str"), -5.0);

        let ninety = value(10);
        assert_eq!((ninety["level"].as_u64(), ninety["allowed"].as_u64()), (Some(90), Some(113)), "{ninety}");
        let classes = value(11);
        let class = |name: &str| classes["classes"].as_array().unwrap().iter().find(|c| c["name"] == name).unwrap_or_else(|| panic!("no {name} in {classes}")).clone();
        assert!(class("Shadow")["ascendancies"].as_array().unwrap().iter().any(|a| a == "Assassin"));
        assert_eq!(class("Sorceress")["connected"], true);
        assert_eq!(class("Warrior")["connected"], false);
        // Another ascendancy: its points go back, the tree's stay.
        let chrono = value(12);
        assert_eq!((chrono["ascendancy"].as_str(), chrono["ascPoints"].as_u64(), chrono["points"].as_u64()), (Some("Chronomancer"), Some(0), Some(64)), "{chrono}");

        // Supports for Arc, the best first, with where one is used already.
        let supports = value(13);
        let gems = supports["gems"].as_array().unwrap();
        assert_eq!((supports["priced"].as_bool(), gems.len()), (Some(true), 5), "{supports}");
        assert!(supports["total"].as_u64().unwrap() > 50, "{supports}");
        assert!(gems[0]["gain"].as_f64().unwrap() > 100.0, "{supports}");
        assert!(gems.windows(2).all(|w| w[0]["gain"].as_f64().unwrap() >= w[1]["gain"].as_f64().unwrap()), "{supports}");
        assert!(value(14)["gems"].as_array().unwrap().iter().any(|g| g["name"] == "Arc" && g["id"] == "Metadata/Items/Gems/SkillGemArc"));

        // A new skill with a support, its level set; then out again.
        let skills = value(18);
        let groups = skills["groups"].as_array().unwrap();
        assert_eq!(groups.len(), 6, "{skills}");
        assert_eq!(groups[5]["label"], "Ice Nova");
        assert!(groups[5]["dps"].as_f64().unwrap() > 0.0, "{skills}");
        assert_eq!(groups[5]["gems"][0]["level"], 5);
        assert_eq!(groups[5]["gems"][1]["name"], "Considered Casting");
        for id in [19, 20, 21] {
            value(id);
        }
        let fewer = value(22);
        let groups = fewer["groups"].as_array().unwrap();
        assert_eq!(groups.len(), 4, "{fewer}");
        assert_eq!(groups[0]["label"], "Orb of Storms");
        assert_eq!(groups[0]["main"], true);

        // The helmet off: its energy shield is gone; nothing to take off twice.
        assert!(stat(&value(23), "EnergyShield") < stat(&chrono, "EnergyShield") - 100.0);
        assert_eq!(reply(&out, 24)["kind"], "error");

        // A new character: no points, no skills; a point of another
        // ascendancy cannot be reached and changes nothing.
        let shadow = value(25);
        assert_eq!((shadow["class"].as_str(), shadow["ascendancy"].as_str(), shadow["level"].as_u64()), (Some("Shadow"), Some("Assassin"), Some(20)), "{shadow}");
        assert_eq!((shadow["points"].as_u64(), shadow["ascPoints"].as_u64(), shadow["undo"].as_bool()), (Some(0), Some(0), Some(false)), "{shadow}");
        assert_eq!(reply(&out, 26)["kind"], "error");
        assert_eq!(value(27)["groups"].as_array().unwrap().len(), 0);
        assert_eq!(value(28)["skill"], "Ice Nova");
        assert_eq!(reply(&out, 29)["kind"], "error");
    }

    /// The last things the planner needed Path of Building for: the
    /// settings of the fight (kept with the build), points and skills of
    /// one weapon set, the held weapon set, an item's text changed and worn,
    /// a gem's quality, and a passive with a choice.
    #[test]
    fn pob_engine_settings_and_weapon_sets() {
        let _one = ONE_FOLDER.lock().unwrap_or_else(|e| e.into_inner());
        *BUILDS.lock().unwrap() = Some(test_builds());
        let wand = "Rarity: RARE\nStorm Call\nAttuned Wand\nItem Level: 78\nQuality: 0\nLevelReq: 0\nImplicits: 0\n+4 to Level of all Lightning Spell Skills\n150% increased Spell Damage\n31% increased Lightning Damage\n+62 to maximum Mana\n21% increased Cast Speed";
        let out = ask(&[
            serde_json::json!({ "id": 1, "fn": "load", "args": { "file": "Stormweaver test" } }),
            serde_json::json!({ "id": 2, "fn": "config" }),
            serde_json::json!({ "id": 3, "fn": "setconfig", "args": { "var": "conditionEnemyShocked", "value": true } }),
            serde_json::json!({ "id": 4, "fn": "setconfig", "args": { "var": "usePowerCharges", "value": true } }),
            serde_json::json!({ "id": 5, "fn": "setconfig", "args": { "var": "enemyIsBoss", "value": 1 } }),
            serde_json::json!({ "id": 6, "fn": "setconfig", "args": { "var": "enemyLightningResist", "value": 20 } }),
            serde_json::json!({ "id": 7, "fn": "undo", "args": {} }),
            serde_json::json!({ "id": 8, "fn": "code" }),
            serde_json::json!({ "id": 9, "fn": "setconfig", "args": { "reset": true, "section": "For Effective DPS" } }),
            serde_json::json!({ "id": 10, "fn": "setconfig", "args": { "var": "no such setting", "value": 1 } }),
            serde_json::json!({ "id": 11, "fn": "setconfig", "args": { "var": "enemyLightningResist" } }),
            serde_json::json!({ "id": 12, "fn": "load", "args": { "file": "Stormweaver test" } }),
            serde_json::json!({ "id": 13, "fn": "node", "args": { "id": 60230 } }),
            serde_json::json!({ "id": 14, "fn": "node", "args": { "id": 60230, "set": 2 } }),
            serde_json::json!({ "id": 15, "fn": "take", "args": { "id": 60230, "set": 2 } }),
            serde_json::json!({ "id": 16, "fn": "take", "args": { "id": 11230, "set": 1 } }),
            serde_json::json!({ "id": 17, "fn": "node", "args": { "id": 11230, "set": 1 } }),
            serde_json::json!({ "id": 18, "fn": "take", "args": { "id": 60230 } }),
            serde_json::json!({ "id": 19, "fn": "take", "args": { "id": 60230, "set": 3 } }),
            serde_json::json!({ "id": 20, "fn": "setgroup", "args": { "group": 5, "set": 2 } }),
            serde_json::json!({ "id": 21, "fn": "skills" }),
            serde_json::json!({ "id": 22, "fn": "weaponset", "args": { "set": 2 } }),
            serde_json::json!({ "id": 23, "fn": "items" }),
            serde_json::json!({ "id": 24, "fn": "undo", "args": {} }),
            serde_json::json!({ "id": 25, "fn": "itemtext", "args": { "slot": "Weapon 1" } }),
            serde_json::json!({ "id": 26, "fn": "wear", "args": { "slot": "Weapon 1", "item": wand, "replace": true } }),
            serde_json::json!({ "id": 27, "fn": "items" }),
            serde_json::json!({ "id": 28, "fn": "undo", "args": {} }),
            serde_json::json!({ "id": 29, "fn": "wear", "args": { "slot": "Weapon 1", "item": "not an item", "replace": true } }),
            serde_json::json!({ "id": 30, "fn": "setgem", "args": { "group": 1, "index": 1, "quality": 0 } }),
            serde_json::json!({ "id": 31, "fn": "skills" }),
            serde_json::json!({ "id": 32, "fn": "new", "args": { "class": "Mercenary", "ascendancy": "Gemling Legionnaire", "level": 90 } }),
            serde_json::json!({ "id": 33, "fn": "take", "args": { "id": 60287 } }),
            serde_json::json!({ "id": 34, "fn": "variant", "args": { "id": 60287, "option": 3 } }),
            serde_json::json!({ "id": 35, "fn": "variant", "args": { "id": 60287, "option": 9 } }),
            serde_json::json!({ "id": 36, "fn": "undo", "args": {} }),
        ]);
        *BUILDS.lock().unwrap() = None;
        let value = |id: u64| {
            let r = reply(&out, id);
            assert_eq!(r["kind"], "reply", "{id}: {r}");
            r["value"].clone()
        };
        let dps = |v: &serde_json::Value| v["dps"].as_f64().unwrap();
        let setting = |config: &serde_json::Value, name: &str| {
            config["sections"].as_array().unwrap().iter().flat_map(|s| s["options"].as_array().unwrap().iter()).find(|o| o["var"] == name).cloned().unwrap_or(serde_json::Value::Null)
        };
        let before = value(1);

        // The settings: only what the build can use (Arc's own switch, no
        // other skill's), by section, nothing changed yet; a quest reward
        // says who gives it and what.
        let config = value(2);
        let names: Vec<&str> = config["sections"].as_array().unwrap().iter().map(|s| s["name"].as_str().unwrap()).collect();
        assert_eq!(names, ["General", "Skill Options", "When In Combat", "For Effective DPS", "Enemy Stats", "Quest Rewards"], "{config}");
        assert_eq!(config["changed"], 0);
        let infused = setting(&config, "arcLightningInfused");
        assert!(infused["kind"] == "check" && infused["group"] == "Arc" && infused["value"] == false, "{infused}");
        assert!(setting(&config, "arcaneCloakUsedRecentlyCheck").is_null(), "{config}");
        let boss = setting(&config, "enemyIsBoss");
        assert!(boss["kind"] == "list" && boss["choices"][0] == "No" && boss["value"] == 3 && !boss["tip"].as_str().unwrap().contains('^'), "{boss}");
        let level = setting(&config, "enemyLevel");
        assert!(level["kind"] == "number" && level["usual"] == 82 && level["value"].is_null(), "{level}");
        let quest = setting(&config, "questAct 1ClearfellBeira");
        assert!(quest["label"] == "Act 1: Clearfell · Beira" && quest["note"] == "+10% to Cold Resistance" && quest["value"] == true, "{quest}");
        assert!(setting(&config, "overridePowerCharges").is_null());

        // A shocked enemy takes more; power charges bring their own
        // setting; no boss takes more again; its lightning resistance
        // less; undo takes that back.
        let shocked = value(3);
        assert!(dps(&shocked) > dps(&before) * 1.1 && shocked["undo"] == true, "{shocked}");
        assert_eq!(shocked["config"]["changed"], 1);
        assert_eq!(setting(&shocked["config"], "conditionEnemyShocked")["changed"], true);
        assert_eq!(setting(&value(4)["config"], "overridePowerCharges")["kind"], "number");
        let plain = value(5);
        assert!(dps(&plain) > dps(&shocked) * 1.2, "{plain}");
        assert!(dps(&value(6)) < dps(&plain));
        assert_eq!(dps(&value(7)), dps(&plain));

        // The settings are kept with the build.
        let code = value(8)["code"].as_str().unwrap().replace('-', "+").replace('_', "/");
        let xml = String::from_utf8(inflate(&crate::voice_overlay::base64_decode(&code).unwrap()).unwrap()).unwrap();
        assert!(xml.contains(r#"<Input name="enemyIsBoss" string="None"/>"#) && xml.contains(r#"name="conditionEnemyShocked""#), "{xml}");

        // A section back to its defaults; an unknown setting; nothing new
        // is no step for undo.
        let reset = value(9);
        assert!(dps(&reset) < dps(&plain) && setting(&reset["config"], "conditionEnemyShocked")["value"] == false, "{reset}");
        assert_eq!(reply(&out, 10)["kind"], "error");
        assert_eq!(dps(&value(11)), dps(&reset));

        // A point of weapon set II: priced as such (the main skill is
        // used with set I, so nothing), taken, counted for its set and as
        // one passive point; a keystone counts for both and says so; given
        // back; there is no set III here.
        let again = value(12);
        assert_eq!(dps(&again), dps(&before));
        assert_eq!((again["sets"]["count"].as_u64(), again["sets"]["active"].as_u64(), again["sets"]["allowed"].as_u64()), (Some(2), Some(1), Some(24)), "{again}");
        assert!(value(13)["delta"]["dps"].as_f64().unwrap() > 1.0);
        let priced = value(14);
        assert!(priced["set"] == 2 && priced["delta"]["dps"].as_f64().unwrap().abs() < 0.5, "{priced}");
        let taken = value(15);
        assert_eq!(taken["sets"]["nodes"]["60230"], 2, "{taken}");
        assert_eq!(taken["sets"]["used"], serde_json::json!([0, 1, 0]));
        assert_eq!(taken["points"].as_u64(), again["points"].as_u64().map(|p| p + 1));
        assert_eq!(dps(&taken), dps(&before));
        assert!(reply(&out, 16)["value"].as_str().unwrap().contains("whole character"), "{}", reply(&out, 16));
        let keystone = value(17);
        assert!(keystone["reach"] == false && keystone["whole"] == true, "{keystone}");
        let back = value(18);
        assert_eq!((back["points"].as_u64(), back["setPoints"].as_u64()), (again["points"].as_u64(), Some(0)), "{back}");
        assert_eq!(reply(&out, 19)["kind"], "error");

        // A skill for weapon set II only; set II held: its empty weapon
        // slots show, set I's wand does not count, undo holds set I again.
        value(20);
        let skills = value(21);
        assert_eq!((skills["groups"][4]["set"].as_u64(), skills["groups"][0]["set"].as_u64()), (Some(2), Some(0)), "{skills}");
        let held = value(22);
        assert!(held["sets"]["active"] == 2 && dps(&held) < dps(&before) * 0.7, "{held}");
        let gear = value(23);
        let slot = |gear: &serde_json::Value, name: &str| gear["slots"].as_array().unwrap().iter().find(|s| s["slot"] == name).cloned().unwrap_or(serde_json::Value::Null);
        assert!(slot(&gear, "Weapon 1 Swap")["label"] == "Main hand · set 2" && slot(&gear, "Weapon 1 Swap")["item"].is_null(), "{gear}");
        assert_eq!(slot(&gear, "Weapon 1")["other"], true, "{gear}");
        assert_eq!(value(24)["sets"]["active"], 1);

        // The wand's text as Path of Building writes it; a line changed
        // and worn in its place counts, and nothing piles up; undo brings
        // the wand back; what is no item is refused.
        let text = value(25)["text"].as_str().unwrap().to_string();
        assert!(text.starts_with("Rarity: RARE\nStorm Call\nAttuned Wand") && text.contains("98% increased Spell Damage") && !text.contains('^'), "{text}");
        let worn = value(26);
        assert!(dps(&worn) > dps(&before) * 1.05, "{worn}");
        let gear = value(27);
        assert!(slot(&gear, "Weapon 1")["item"]["lines"].as_array().unwrap().iter().any(|l| l["text"] == "150% increased Spell Damage"), "{gear}");
        assert_eq!(dps(&value(28)), dps(&before));
        assert_eq!(reply(&out, 29)["kind"], "error");

        // Arc without its quality.
        value(30);
        assert_eq!(value(31)["groups"][0]["gems"][0]["quality"], 0);

        // A passive with a choice: taken with its first, another chosen,
        // a choice that is not there refused, undo.
        value(32);
        let implants = value(33);
        let choice = &implants["variants"][0];
        assert!(choice["name"] == "Implanted Gems" && choice["chosen"] == 1 && choice["options"].as_array().unwrap().len() == 3, "{implants}");
        let other = value(34);
        assert_eq!(other["variants"][0]["chosen"], 3, "{other}");
        assert!(other["variants"][0]["options"][2]["sd"][0].as_str().unwrap().contains("Intelligence"), "{other}");
        assert_eq!(reply(&out, 35)["kind"], "error");
        assert_eq!(value(36)["variants"][0]["chosen"], 1);
    }

    /// GEAR MATH (MN, 2026-12-27): MN's own gear (tests/pob2-gear, from his
    /// pictures) on the test character with his jewel of three Affinities.
    /// Seven pieces carry a Cold mod (the staff by Freeze Buildup, the boots
    /// by "Cannot be Frozen", a Blood mod), so all seven Glacial steps are on;
    /// the Gold Ring's Attack quality raises nothing; Tul's raises its 39%
    /// Cold Damage to 46%; the Sapphire Ring's 48% is 40% with Cold quality.
    /// Saved and read back the values stay (PoB would raise a line a second
    /// time if the filled tags were written into the build).
    /// MN's real gear of 2026-12-30 (rebuilt by QA from his pictures), counted
    /// as the game counted it piece by piece: 7 Cold pieces with the old
    /// amulet, 6 with the new one; the staff (an Alloy's lines, a socketed
    /// "Extra Cold Damage") and the body armour count for nothing.
    #[test]
    fn pob_engine_counts_affinity_pieces_as_the_game() {
        let _one = ONE_FOLDER.lock().unwrap_or_else(|e| e.into_inner());
        let dir = std::env::temp_dir().join(format!("gc-pob-mn-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        std::fs::create_dir_all(&dir).unwrap();
        for f in ["MN gear before.xml", "MN gear now.xml", "MN gear spare.xml"] {
            std::fs::copy(test_builds().join(f), dir.join(f)).unwrap();
        }
        *BUILDS.lock().unwrap() = Some(dir.clone());
        // Boots whose "increased Energy Shield" fits the plain mod (tags) and
        // the mod with Stun Threshold (none): not certain, not counted.
        let boots = "Item Class: Boots\nRarity: Rare\nTest Hoof\nSandsworn Sandals\n--------\nEnergy Shield: 80\n--------\nItem Level: 82\n--------\n30% increased Energy Shield\n+60 to Stun Threshold\n30% increased Movement Speed\n";
        // The game's own copy with Alt names each mod's tags: taken as written.
        let copy = "Item Class: Amulets\nRarity: Rare\nWrath Rosary\nGold Amulet\n--------\nQuality (Caster Modifiers): +35% (augmented)\n--------\nItem Level: 80\n--------\n{ Implicit Modifier }\n12(12-20)% increased Rarity of Items found (implicit)\n--------\n{ Prefix Modifier \"Breach Lord's\" (Tier: 1) }\n+20% to Maximum Quality \u{2014} Unscalable Value\n{ Suffix Modifier \"of the Sorcerer\" (Tier: 1) \u{2014} Caster, Gem \u{2014} 35% Increased }\n+3 to Level of all Spell Skills\n{ Suffix Modifier \"of Legerdemain\" (Tier: 1) \u{2014} Caster, Speed \u{2014} 35% Increased }\n24(21-24)% increased Cast Speed\n";
        let out = ask(&[
            serde_json::json!({ "id": 1, "fn": "load", "args": { "file": "MN gear before" } }),
            serde_json::json!({ "id": 2, "fn": "gearmath", "args": { "item": boots } }),
            serde_json::json!({ "id": 3, "fn": "gearmath", "args": { "item": copy } }),
            serde_json::json!({ "id": 8, "fn": "compare", "args": { "item": copy } }),
            serde_json::json!({ "id": 9, "fn": "skills" }),
            serde_json::json!({ "id": 4, "fn": "wear", "args": { "slot": "Amulet", "item": copy } }),
            serde_json::json!({ "id": 5, "fn": "save", "args": { "name": "Kept", "replace": true } }),
            serde_json::json!({ "id": 6, "fn": "load", "args": { "file": "Kept" } }),
            serde_json::json!({ "id": 7, "fn": "gearmath", "args": {} }),
            serde_json::json!({ "id": 10, "fn": "load", "args": { "file": "MN gear now" } }),
            serde_json::json!({ "id": 11, "fn": "gearmath", "args": {} }),
            serde_json::json!({ "id": 20, "fn": "load", "args": { "file": "MN gear spare" } }),
            serde_json::json!({ "id": 21, "fn": "gearmath", "args": {} }),
        ]);
        *BUILDS.lock().unwrap() = None;
        let _ = std::fs::remove_dir_all(&dir);
        let glacial = |id: u64| {
            let g = reply(&out, id)["value"].clone();
            g["affinities"].as_array().unwrap().iter().find(|a| a["name"] == "Greater Glacial Affinity").cloned().unwrap_or_else(|| panic!("glacial in {}", reply(&out, id)))
        };
        let slots = |a: &serde_json::Value, key: &str| -> Vec<String> { a[key].as_array().unwrap().iter().map(|b| b["slot"].as_str().unwrap().to_string()).collect() };
        let before = glacial(2);
        assert_eq!(before["count"], 7, "{before}");
        assert_eq!(before["spare"], 0, "{before}");
        assert_eq!(slots(&before, "by"), ["Helmet", "Gloves", "Boots", "Amulet", "Ring 1", "Ring 2", "Belt"], "{before}");
        assert_eq!(slots(&before, "without"), ["Weapon 1", "Body Armour"], "{before}");
        assert_eq!(before["unsure"], serde_json::json!([]), "{before}");
        assert_eq!(before["unknown"], serde_json::json!([]), "{before}");
        let g = reply(&out, 2)["value"].clone();
        let line = |v: &serde_json::Value, slot: &str, text: &str| {
            v["pieces"].as_array().unwrap().iter().find(|p| p["slot"] == slot).unwrap()["lines"].as_array().unwrap().iter().find(|l| l["text"] == text).cloned().unwrap_or_else(|| panic!("{text} on {slot}"))
        };
        // The Alloy's lines carry no tags. The staff is sanctified (57% Cast
        // Speed where the Alloy gives 39 to 47): the numbers say nothing
        // there, the reason stands at the line and no tag is in question.
        let l = line(&g, "Weapon 1", "Gain 13% of Elemental Damage as Extra Cold Damage");
        assert_eq!((l["tags"].clone(), l["note"].clone()), (serde_json::json!([]), serde_json::json!("from an Alloy")), "{l}");
        assert!(l.get("maybe").is_none(), "{l}");
        let l = line(&g, "Weapon 1", "57% increased Cast Speed");
        assert_eq!((l["tags"].clone(), l["note"].clone()), (serde_json::json!([]), serde_json::json!("sanctified")), "{l}");
        assert!(l.get("maybe").is_none(), "{l}");
        let l = line(&g, "Weapon 1", "Gain 66% of Damage as Extra Lightning Damage");
        assert_eq!(l["note"], "sanctified", "{l}");
        // No tier is read from a sanctified value (the game: T1 lowered, the number says T2).
        let l = line(&g, "Weapon 1", "Gain 33 Mana per enemy killed");
        assert_eq!((l["noTier"].clone(), l["note"].clone()), (serde_json::json!(true), serde_json::json!("sanctified")), "{l}");
        assert!(l.get("tier").is_none() && l.get("range").is_none(), "{l}");
        let l = line(&g, "Helmet", "+71 to maximum Energy Shield");
        assert_eq!(l["tier"], 1, "{l}");
        // Spirit has no tags in the game's data: none borrowed from another mod.
        let spirit = line(&g, "Body Armour", "+53 to Spirit");
        assert_eq!(spirit["tags"], serde_json::json!([]), "{spirit}");
        // The copied boots: Energy Shield in question, so the piece is neither counted nor free.
        let c = &g["copied"];
        let es = c["lines"].as_array().unwrap().iter().find(|l| l["text"] == "30% increased Energy Shield").cloned().unwrap();
        assert_eq!(es["tags"], serde_json::json!([]), "{es}");
        assert_eq!(es["maybe"], serde_json::json!(["Defences", "Energy Shield"]), "{es}");
        // The game's copy: its header's tags, without "35% Increased"; a mod
        // the header gives no tags has none, also after saving and loading.
        let c = &reply(&out, 3)["value"]["copied"];
        let lv = c["lines"].as_array().unwrap().iter().find(|l| l["text"] == "+4 to Level of all Spell Skills").cloned().unwrap_or_else(|| panic!("{c}"));
        assert_eq!(lv["tags"], serde_json::json!(["Caster", "Gem"]), "{lv}");
        let q = c["lines"].as_array().unwrap().iter().find(|l| l["text"] == "+20% to Maximum Quality").cloned().unwrap();
        assert_eq!((q["tags"].clone(), q["from"].clone()), (serde_json::json!([]), serde_json::json!("item")), "{q}");
        let kept = reply(&out, 7)["value"].clone();
        let q = line(&kept, "Amulet", "+20% to Maximum Quality");
        assert_eq!((q["tags"].clone(), q["from"].clone()), (serde_json::json!([]), serde_json::json!("item")), "{q}");
        let cast = line(&kept, "Amulet", "32% increased Cast Speed");
        assert_eq!(cast["tags"], serde_json::json!(["Caster", "Speed"]), "{cast}");
        assert_eq!(glacial(7)["count"], 6, "{}", glacial(7));
        // The price check's comparison of that amulet names the lost step and
        // every skill's damage (id 8, asked on the old gear below).
        let slot = reply(&out, 8)["value"]["slots"][0].clone();
        assert_eq!(slot["slot"], "Amulet", "{slot}");
        assert_eq!(slot["affinities"], serde_json::json!([{ "name": "Greater Glacial Affinity", "tag": "Cold", "before": 7, "after": 6, "need": 7, "steps": -1 }]), "{slot}");
        let skills = slot["skills"].as_array().unwrap();
        assert!(skills.iter().filter(|s| s["before"].as_f64().unwrap() > 0.0).count() >= 3, "{slot}");
        assert!(skills.iter().any(|s| s["main"] == true), "{slot}");
        assert!(skills.iter().any(|s| s["after"].as_f64().unwrap() < s["before"].as_f64().unwrap()), "{slot}");
        // Each skill's "before" is what the skills' list shows, and the list stands as it was.
        for g in reply(&out, 9)["value"]["groups"].as_array().unwrap() {
            if let Some(s) = skills.iter().find(|s| s["name"] == g["label"]) {
                assert!((s["before"].as_f64().unwrap() - g["dps"].as_f64().unwrap()).abs() < 0.5, "{s} {g}");
            }
        }
        // The new amulet (no Cold): 6 of 7, a step is lost.
        let now = glacial(11);
        assert_eq!(now["count"], 6, "{now}");
        assert_eq!(slots(&now, "without"), ["Weapon 1", "Body Armour", "Amulet"], "{now}");
        // Cold on the body armour too: 8, one to spare.
        let spare = glacial(21);
        assert_eq!((spare["count"].clone(), spare["spare"].clone()), (serde_json::json!(8), serde_json::json!(1)), "{spare}");
    }

    #[test]
    fn pob_engine_does_gear_math() {
        let _one = ONE_FOLDER.lock().unwrap_or_else(|e| e.into_inner());
        let dir = std::env::temp_dir().join(format!("gc-pob-gear-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        std::fs::create_dir_all(&dir).unwrap();
        std::fs::copy(test_builds().join("Stormweaver test.xml"), dir.join("Stormweaver test.xml")).unwrap();
        *BUILDS.lock().unwrap() = Some(dir.clone());
        let gear = |f: &str| std::fs::read_to_string(Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/pob2-gear").join(f)).unwrap();
        let mut lines = vec![serde_json::json!({ "id": 1, "fn": "load", "args": { "file": "Stormweaver test" } })];
        let worn = [("Weapon 1", "staff.txt"), ("Helmet", "helmet.txt"), ("Body Armour", "body.txt"), ("Gloves", "gloves.txt"),
            ("Boots", "boots.txt"), ("Amulet", "amulet.txt"), ("Ring 1", "gold-ring.txt"), ("Ring 2", "sapphire-ring.txt"),
            ("Belt", "belt.txt"), ("Jewel 28544", "jewel.txt")];
        for (i, (slot, file)) in worn.iter().enumerate() {
            lines.push(serde_json::json!({ "id": 10 + i, "fn": "wear", "args": { "slot": slot, "item": gear(file) } }));
        }
        lines.push(serde_json::json!({ "id": 30, "fn": "gearmath", "args": { "item": gear("gold-ring.txt") } }));
        // An amulet whose copy lacks "+20% to Maximum Quality" (a build from a
        // code): the catalyst on it is still compared at its own 34%.
        let bare: String = gear("amulet.txt").lines().filter(|l| !l.contains("Maximum Quality")).collect::<Vec<_>>().join("\n");
        lines.push(serde_json::json!({ "id": 36, "fn": "gearmath", "args": { "item": bare } }));
        lines.push(serde_json::json!({ "id": 37, "fn": "items" }));
        lines.push(serde_json::json!({ "id": 31, "fn": "save", "args": { "name": "Gear", "replace": true } }));
        lines.push(serde_json::json!({ "id": 32, "fn": "load", "args": { "file": "Gear" } }));
        lines.push(serde_json::json!({ "id": 33, "fn": "gearmath", "args": {} }));
        lines.push(serde_json::json!({ "id": 34, "fn": "catalysts" }));
        lines.push(serde_json::json!({ "id": 35, "fn": "gearmath", "args": { "item": "not an item" } }));
        let out = ask(&lines);
        let saved = std::fs::read_to_string(dir.join("Gear.xml")).unwrap_or_default();
        *BUILDS.lock().unwrap() = None;
        let _ = std::fs::remove_dir_all(&dir);
        for i in 0..worn.len() as u64 {
            assert_eq!(reply(&out, 10 + i)["kind"], "reply", "{}", reply(&out, 10 + i));
        }
        let g = reply(&out, 30)["value"].clone();
        let glacial = g["affinities"].as_array().unwrap().iter().find(|a| a["name"] == "Greater Glacial Affinity").cloned().expect("glacial");
        assert_eq!(glacial["tag"], "Cold", "{glacial}");
        assert_eq!(glacial["count"], 7, "{glacial}");
        assert_eq!(glacial["spare"], 0, "{glacial}");
        assert!(glacial["steps"].as_array().unwrap().iter().all(|s| s["active"] == true), "{glacial}");
        let by: Vec<&str> = glacial["by"].as_array().unwrap().iter().map(|b| b["slot"].as_str().unwrap()).collect();
        for slot in ["Weapon 1", "Gloves", "Boots", "Amulet", "Ring 1", "Ring 2", "Belt"] {
            assert!(by.contains(&slot), "{slot} in {glacial}");
        }
        assert!(glacial["by"].as_array().unwrap().iter().any(|b| b["slot"] == "Boots" && b["line"] == "Cannot be Frozen"), "{glacial}");
        let not: Vec<&str> = glacial["without"].as_array().unwrap().iter().map(|b| b["slot"].as_str().unwrap()).collect();
        assert!(not.contains(&"Helmet") && not.contains(&"Body Armour"), "{glacial}");
        // Steps PoB has no rule for are named.
        let lancing = g["affinities"].as_array().unwrap().iter().find(|a| a["name"] == "Moderate Lancing Affinity").cloned().expect("lancing");
        assert_eq!(lancing["count"], 0, "{lancing}");
        assert!(lancing["steps"].as_array().unwrap().iter().any(|s| s["counted"] == false), "{lancing}");
        // Tags at each line.
        let piece = |v: &serde_json::Value, slot: &str| v["pieces"].as_array().unwrap().iter().find(|p| p["slot"] == slot).cloned().unwrap();
        let ring = piece(&g, "Ring 1");
        let cold = ring["lines"].as_array().unwrap().iter().find(|l| l["text"] == "39% increased Cold Damage").cloned().unwrap();
        assert_eq!(cold["tags"], serde_json::json!(["Elemental Damage", "Damage", "Elemental", "Cold"]), "{cold}");
        // An Alloy's line has no tags in the game's data: it must not borrow
        // a unique's Cold (MN, 2026-12-30: "8 of 7" was 7).
        let staff = piece(&g, "Weapon 1");
        let alloy = staff["lines"].as_array().unwrap().iter().find(|l| l["text"] == "Gain 15% of Elemental Damage as Extra Cold Damage").cloned().unwrap();
        assert_eq!(alloy["tags"], serde_json::json!([]), "{alloy}");
        // The Gold Ring: Attack quality raises nothing; Tul's raises Cold Damage and the resistances.
        let cat = &ring["catalysts"];
        assert_eq!(cat["current"], "Reaver Catalyst", "{cat}");
        assert_eq!(cat["raised"], serde_json::json!([]), "{cat}");
        let tuls = cat["options"].as_array().unwrap().iter().find(|o| o["name"] == "Tul's Catalyst").cloned().unwrap();
        let ch: Vec<(String, String)> = tuls["changes"].as_array().unwrap().iter().map(|c| (c["from"].as_str().unwrap().into(), c["to"].as_str().unwrap().into())).collect();
        assert!(ch.contains(&("39% increased Cold Damage".into(), "46% increased Cold Damage".into())), "{tuls}");
        assert!(ch.contains(&("+15% to all Elemental Resistances".into(), "+18% to all Elemental Resistances".into())), "{tuls}");
        assert!(tuls["delta"]["dps"].as_f64().unwrap() > 0.0, "{tuls}");
        // The Sapphire Ring: Cold quality raised 40% to 48%; another catalyst gives that back.
        let sapphire = piece(&g, "Ring 2");
        assert_eq!(sapphire["catalysts"]["raised"].as_array().unwrap().len(), 3, "{sapphire}");
        let sib = sapphire["catalysts"]["options"].as_array().unwrap().iter().find(|o| o["name"] == "Sibilant Catalyst").cloned().unwrap();
        assert!(sib["changes"].as_array().unwrap().iter().any(|c| c["from"] == "48% increased Cold Damage" && c["to"] == "40% increased Cold Damage"), "{sib}");
        assert!(sib["changes"].as_array().unwrap().iter().any(|c| c["from"] == "+31% to Cold Resistance" && c["to"] == "+26% to Cold Resistance"), "{sib}");
        // The amulet's maximum quality is 40 (+20% to Maximum Quality); Caster quality raises its spell levels.
        let amulet = piece(&g, "Amulet");
        assert_eq!(amulet["catalysts"]["max"], 40, "{amulet}");
        assert_eq!(amulet["catalysts"]["raised"], serde_json::json!(["+4 to Level of all Spell Skills"]), "{amulet}");
        // The catalyst on it now changes nothing (MN's "ON IT NOW: -13% DPS").
        let on = amulet["catalysts"]["options"].as_array().unwrap().iter().find(|o| o["current"] == true).cloned().unwrap();
        assert_eq!(on["changes"], serde_json::json!([]), "{on}");
        assert!(on["delta"]["dps"].as_f64().unwrap_or(0.0).abs() < 1e-6, "{on}");
        let bare = &reply(&out, 36)["value"]["copied"]["catalysts"];
        assert!(bare["max"].as_f64().unwrap() >= 34.0, "{bare}");
        let on = bare["options"].as_array().unwrap().iter().find(|o| o["current"] == true).cloned().unwrap();
        assert_eq!(on["changes"], serde_json::json!([]), "{on}");
        // Each counted piece names every line with the tag; the tag table has
        // the Affinity's tag first.
        let r2 = glacial["by"].as_array().unwrap().iter().find(|b| b["slot"] == "Ring 2").cloned().unwrap();
        assert!(r2["lines"].as_array().unwrap().iter().any(|l| l == "48% increased Cold Damage"), "{r2}");
        let first = &g["tagTable"]["tags"][0];
        assert_eq!(first["tag"], "Cold", "{first}");
        assert_eq!(first["count"], 7, "{first}");
        assert_eq!(first["affinity"], "Greater Glacial Affinity", "{first}");
        // Tiers and ranges, in GEAR MATH and on the item cards.
        assert_eq!(cold["tier"], 1, "{cold}");
        assert_eq!(cold["range"], "35\u{2013}40", "{cold}");
        let boots = piece(&g, "Boots");
        let light = boots["lines"].as_array().unwrap().iter().find(|l| l["text"] == "+42% to Lightning Resistance").cloned().unwrap();
        assert_eq!((light["tier"].as_u64(), light["range"].as_str()), (Some(1), Some("41\u{2013}45")), "{light}");
        // Every explicit line has a tier or says why not.
        for p in g["pieces"].as_array().unwrap() {
            for l in p["lines"].as_array().unwrap().iter().filter(|l| l["kind"] == "explicit") {
                assert!(l["tier"].is_u64() || l["noTier"] == true, "{} {l}", p["slot"]);
            }
        }
        let helmet = piece(&g, "Helmet");
        // The helmet's hybrid (MN, 2026-12-27): "Sacred" T4 on both lines,
        // not a mod that cannot roll on the base.
        for text in ["25% increased Energy Shield", "+17 to maximum Mana"] {
            let l = helmet["lines"].as_array().unwrap().iter().find(|l| l["text"] == text).cloned().unwrap();
            assert_eq!((l["tier"].as_u64(), l["modName"].as_str(), l["mod"].is_u64()), (Some(4), Some("Sacred"), true), "{l}");
        }
        let body = piece(&g, "Body Armour");
        let es = body["lines"].as_array().unwrap().iter().find(|l| l["text"] == "148% increased Energy Shield").cloned().unwrap();
        assert_eq!(es["note"], "above T1 (2 mods?)", "{es}");
        let frozen = boots["lines"].as_array().unwrap().iter().find(|l| l["text"] == "Cannot be Frozen").cloned().unwrap();
        assert_eq!(frozen["note"], "Bloodmark", "{frozen}");
        let cards = reply(&out, 37)["value"].to_string();
        assert!(cards.contains("\"range\":\"35\u{2013}40\""), "no ranges on the item cards");
        // The copied ring: its catalysts, and where it fits nothing changes in the counts.
        let copied = &g["copied"];
        assert_eq!(copied["catalysts"]["current"], "Reaver Catalyst", "{copied}");
        assert!(copied["fits"].as_array().unwrap().iter().any(|f| f["slot"] == "Ring 2"), "{copied}");
        // Saved without the filled tags, and read back with the same values.
        assert!(!saved.is_empty() && !saved.contains("{tags:"), "filled tags were written");
        let again = reply(&out, 33)["value"].clone();
        let sapphire = piece(&again, "Ring 2");
        assert!(sapphire["lines"].as_array().unwrap().iter().any(|l| l["text"] == "48% increased Cold Damage"), "{sapphire}");
        assert_eq!(again["affinities"].as_array().unwrap().iter().find(|a| a["name"] == "Greater Glacial Affinity").unwrap()["count"], 7);
        assert_eq!(reply(&out, 34)["value"]["catalysts"].as_array().unwrap().len(), 13);
        assert_eq!(reply(&out, 35)["kind"], "error");
    }
}
