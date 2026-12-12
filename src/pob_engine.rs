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
}
