//! The PoE 2 price check's kit (Exiled Exchange 2's parser, filters and
//! trade code, qml/poe2/ee2kit.js) in its own process with QuickJS.
//!
//! Qt's JavaScript crashed in the kit on Arch's Qt 6.12: first its JIT
//! (QA, 2026-11-15), then its interpreter in `newArrayIteratorObject` on
//! real searches (MN, 0.8.43 and 0.8.44: Game Companion died on a price
//! check). So the kit no longer runs in Qt: `game-companion --poe2-kit`
//! runs it in QuickJS and talks JSON lines over stdin/stdout; if it dies,
//! only the price check starts again (MN: "das darf nicht passieren").
//!
//! The child ends with the app: PR_SET_PDEATHSIG (set from the Qt thread,
//! which lives as long as the app), its stdin closing, and a parent check.
//!
//! Lines in (from the app): `{"id": n, "fn": "check", "args": [...]}`.
//! Lines out: `{"id": n, "kind": "reply" | "progress" | "error", "value": ...}`.

use std::cell::RefCell;
use std::collections::BTreeMap;
use std::io::{BufRead, Write};
use std::process::{Child, ChildStdin, Command, Stdio};
use std::rc::Rc;
use std::sync::mpsc;
use std::sync::Mutex;
use std::time::{Duration, Instant};

const KIT: &str = include_str!("../qml/poe2/ee2kit.js");

/// What Qt's JavaScript has and QuickJS lacks: `console` (to stderr).
const PRELUDE: &str = r#"
var console = (function () {
    var say = function () { __gcSend(JSON.stringify({ kind: "log", value: Array.prototype.join.call(arguments, " ") })); };
    return { log: say, info: say, warn: say, error: say, debug: say, trace: say };
})();
"#;

/// The glue between the kit and this process: the host the kit asks for
/// (requests, timers, data files) and the commands from the app.
const GLUE: &str = r#"
var __gcPending = {}, __gcTimers = {}, __gcNext = 1;
function __gcOut(o) { __gcSend(JSON.stringify(o)); }
var __gcHost = {
    request: function (url, method, body) {
        return new Promise(function (resolve, reject) {
            var id = __gcNext++;
            __gcPending[id] = { resolve: resolve, reject: reject };
            __gcOut({ kind: "request", rid: id, url: url, method: method || "GET", body: body || "" });
        });
    },
    timer: function (ms, cb) {
        var id = __gcNext++;
        __gcTimers[id] = cb;
        __gcOut({ kind: "timer", tid: id, ms: Math.max(0, Number(ms) || 0) });
        return id;
    },
    cancel: function (id) {
        if (__gcTimers[id]) { delete __gcTimers[id]; __gcOut({ kind: "cancel", tid: id }); }
    },
    readData: function (path) { return __gcRead(String(path)); },
    log: function (t) { __gcOut({ kind: "log", value: String(t) }); }
};
function __gcAnswer(id, status, headers, body) {
    var p = __gcPending[id];
    if (!p) return;
    delete __gcPending[id];
    if (status === 0) { p.reject(new Error(body)); return; }
    var h = {};
    try { h = JSON.parse(headers); } catch (e) { }
    p.resolve({ status: status, headers: h, body: body });
}
function __gcFire(id) {
    var cb = __gcTimers[id];
    if (!cb) return;
    delete __gcTimers[id];
    cb();
}
function __gcCommand(line) {
    var m;
    try { m = JSON.parse(line); } catch (e) { return; }
    var reply = function (kind, value) { __gcOut({ id: m.id, kind: kind, value: value === undefined ? null : value }); };
    var fn = EE2[m.fn];
    if (typeof fn !== "function") { reply("error", "no such call: " + m.fn); return; }
    var args = m.args || [];
    if (m.fn === "search") args = [function (r) { reply("progress", r); }];
    try {
        Promise.resolve(fn.apply(null, args)).then(function (v) { reply("reply", v); },
            function (e) { reply("error", String(e && e.message ? e.message : e)); });
    } catch (e) {
        reply("error", String(e && e.message ? e.message : e));
    }
}
EE2.setup(__gcHost);
"#;

/// GC_DEMO=price: made-up trade answers instead of the network.
const DEMO: &str = r#"
__gcHost.request = function (url) {
    var listing = function (i, amount, currency, account, hours, online) {
        return { id: "r" + i, listing: { indexed: new Date(Date.now() - hours * 3600000).toISOString(), price: { type: "~price", amount: amount, currency: currency }, account: { name: account, lastCharacterName: account, online: online ? { league: "Standard" } : null } }, item: { ilvl: 79 + (i % 3), rarity: "Rare", frameType: 2, name: ["Grim Bane", "Storm Song", "Dread Thirst"][i % 3], typeLine: "Rider Bow", identified: true, corrupted: i === 3 ? true : undefined, sanctified: i === 4 ? true : undefined,
            properties: [{ name: "Physical Damage", values: [["36-61", 0]], displayMode: 0, type: 9 }, { name: "Critical Hit Chance", values: [["5.00%", 0]], displayMode: 0, type: 12 }, { name: "Attacks per Second", values: [["1.20", 0]], displayMode: 0, type: 13 }],
            requirements: [{ name: "Level", values: [["51", 0]], displayMode: 0 }, { name: "Dex", values: [["103", 0]], displayMode: 1 }],
            extended: { dps: 58.2, pdps: 58.2, edps: 0, mods: {}, hashes: {} },
            implicitMods: [{ description: "+" + (50 + i) + " to Accuracy Rating", hash: "i1", mods: [] }],
            explicitMods: [
                { description: (60 + i * 3) + "% increased Physical Damage", hash: "e1", mods: [{ tier: "P" + (2 + i % 3) }] },
                { description: "Adds 5 to 9 Fire Damage", hash: "e2", mods: [{ tier: "P5" }] },
                { description: "+" + (2 + i % 2) + " to Level of all Projectile Skills", hash: "e3", mods: [{ tier: "S1" }] },
                { description: (14 + i) + "% increased Attack Speed", hash: "e4", mods: i === 1 ? [{ tier: "S3", name: "of Blood", level: 65, fractured: true }] : [{ tier: "S3" }] }] } };
    };
    var body = "{}";
    var kind = (/&type=([A-Za-z]+)/.exec(url) || [])[1] || "";
    var made = { Delirium: ["Diluted Liquid Ire", "Diluted Liquid Guilt", "Diluted Liquid Greed", "Liquid Paranoia", "Liquid Envy", "Liquid Disgust", "Liquid Despair", "Concentrated Liquid Fear", "Concentrated Liquid Suffering", "Concentrated Liquid Isolation", "Potent Liquid Melancholy", "Potent Liquid Ferocity", "Potent Liquid Contempt"],
        Runes: ["Rune of Foundations", "Greater Vision Rune", "Countess Seske's Rune of Archery"],
        UncutGems: ["Uncut Skill Gem (Level 16)", "Uncut Skill Gem (Level 18)", "Uncut Skill Gem (Level 19)", "Uncut Spirit Gem (Level 18)"] }[kind];
    if (url.indexOf("https://poe.ninja/poe2/api/economy/exchange/") === 0 && made) body = JSON.stringify({ core: { items: [], rates: { exalted: 537.3, chaos: 6.93 }, primary: "divine", secondary: "chaos" },
        lines: made.map(function (n, i) { var up = i % 3 !== 1; return { id: "m" + i, primaryValue: 0.002 * (i + 1) * (i + 1), volumePrimaryValue: [900, 60, 4][i % 3], sparkline: { totalChange: up ? 6 * i + 5 : -4 * i, data: [0, 1, 2, 3, 4, 5, 6].map(function (d) { return (up ? 6 * i + 5 : -4 * i) * d / 6; }) } }; }),
        items: made.map(function (n, i) { return { id: "m" + i, name: n }; }) });
    else if (url.indexOf("https://poe.ninja/poe2/api/economy/exchange/") === 0) body = JSON.stringify({ core: { items: [], rates: { exalted: 537.3, chaos: 6.93 }, primary: "divine", secondary: "chaos" },
        lines: [{ id: "divine", primaryValue: 1 }, { id: "exalted", primaryValue: 0.001861, sparkline: { totalChange: 5.5, data: [] } }, { id: "chaos", primaryValue: 0.1443, volumePrimaryValue: 2200, sparkline: { totalChange: 30.6, data: [0, 6, 9, 15, 22, 26, 30.6] } }, { id: "annul", primaryValue: 0.4267, volumePrimaryValue: 90, sparkline: { totalChange: -9.6, data: [0, -2, -1, -5, -6, -8, -9.6] } }],
        items: [{ id: "divine", name: "Divine Orb" }, { id: "exalted", name: "Exalted Orb" }, { id: "chaos", name: "Chaos Orb" }, { id: "annul", name: "Orb of Annulment" }] });
    else if (url.indexOf("/data/leagues") >= 0) body = JSON.stringify({ result: [{ id: "Standard", text: "Standard" }, { id: "Hardcore", text: "Hardcore" }, { id: "Rise of the Abyssal", text: "Rise of the Abyssal" }, { id: "HC Rise of the Abyssal", text: "Hardcore Rise of the Abyssal" }] });
    else if (url.indexOf("/data/") >= 0) body = JSON.stringify({ result: [] });
    else if (url.indexOf("/search/") >= 0) body = JSON.stringify({ id: "demo", total: 143, result: ["r0", "r1", "r2", "r3", "r4", "r5", "r6", "r7", "r8", "r9"] });
    else if (url.indexOf("/exchange/") >= 0) body = JSON.stringify({ id: "x1", total: 1, result: { r1: { id: "r1", listing: { indexed: new Date().toISOString(), account: { name: "Bulk1", lastCharacterName: "B", online: { league: "Standard" } }, offers: [{ exchange: { currency: "exalted", amount: 3 }, item: { currency: "x", amount: 1, stock: 20 } }] } } } });
    else if (url.indexOf("/fetch/") >= 0) body = JSON.stringify({ result: [
        listing(0, 1, "exalted", "Kestrel_Arrow", 0.2, true), listing(1, 38, "exalted", "VaalTrader", 4, true), listing(2, 38, "exalted", "VaalTrader", 4, true),
        listing(3, 40, "exalted", "Mireth", 26, false), listing(4, 42, "exalted", "Oriathan", 6, true), listing(5, 50, "exalted", "Doryani_Fan", 90, true),
        listing(6, 1, "chaos", "Sekhema", 20, false), listing(7, 90, "exalted", "Azmeri", 26, true), listing(8, 1, "divine", "Ezomyte", 50, false),
        listing(9, 2, "divine", "Karui_King", 72, true)] });
    // The trade site's usual limits, so several searches in a row work.
    var limits = url.indexOf("/search/") >= 0 ? { "x-rate-limit-rules": "Ip", "x-rate-limit-ip": "8:10:60,15:60:120", "x-rate-limit-ip-state": "1:10:0,1:60:0" } : {};
    return Promise.resolve({ status: 200, headers: limits, body: body });
};
EE2.setup(__gcHost);
"#;

/// GC_DEMO=planner-offers: made-up listings for the build planner's
/// "Find offers" (helmets of the test character's kind), on top of DEMO.
const DEMO_OFFERS: &str = r#"
(function () {
    var plain = __gcHost.request;
    var mod = function (text) { return { description: text, hash: "h", mods: [] }; };
    var listing = function (i, name, amount, currency, shield, lines) {
        return { id: "o" + i, listing: { indexed: new Date(Date.now() - (i + 1) * 3600000).toISOString(), price: { type: "~b/o", amount: amount, currency: currency },
                account: { name: "Seller" + i, lastCharacterName: "Seller" + i, online: i % 2 === 0 ? { league: "Standard" } : null } },
            item: { ilvl: 80, rarity: "Rare", frameType: 2, name: name, typeLine: "Sorcerous Tiara", baseType: "Sorcerous Tiara", identified: true,
                properties: [{ name: "Energy Shield", values: [[String(shield), 1]], displayMode: 0, type: 18 }],
                requirements: [{ name: "Level", values: [["65", 0]], displayMode: 0 }],
                implicitMods: [], explicitMods: lines.map(mod) } };
    };
    __gcHost.request = function (url, method, body) {
        if (url.indexOf("/search/") >= 0) return Promise.resolve({ status: 200, headers: {}, body: JSON.stringify({ id: "demoOffers", total: 87, result: ["o0", "o1", "o2", "o3", "o4"] }) });
        if (url.indexOf("/fetch/") >= 0) return Promise.resolve({ status: 200, headers: {}, body: JSON.stringify({ result: [
            listing(0, "Storm Halo", 2, "divine", 168, ["+142 to maximum Mana", "+71 to maximum Energy Shield", "+38% to Lightning Resistance", "+27 to Intelligence"]),
            listing(1, "Rune Visor", 40, "exalted", 121, ["+96 to maximum Mana", "+32% to Cold Resistance", "+19 to Intelligence"]),
            listing(2, "Doom Crown", 15, "exalted", 96, ["+61 to maximum Mana", "+24% to Fire Resistance"]),
            listing(3, "Gale Veil", 8, "chaos", 143, ["+58 to maximum Energy Shield", "+41% to Chaos Resistance", "+33 to maximum Life"]),
            listing(4, "Dusk Peak", 1, "exalted", 88, ["+15 to Intelligence", "12% increased Rarity of Items found"])] }) });
        return plain(url, method, body);
    };
    EE2.setup(__gcHost);
})();
"#;

/// GC_DEMO=price,...,least / nohits: nobody sells all of an item's lines;
/// only a search with two at most finds sellers ("least"), on top of DEMO.
const DEMO_FEW: &str = r#"
(function () {
    var plain = __gcHost.request;
    __gcHost.request = function (url, method, body) {
        if (url.indexOf("/search/") >= 0) {
            var q = JSON.parse(body).query, n = 0;
            q.stats.forEach(function (g) { if (!g.disabled) g.filters.forEach(function (f) { if (!f.disabled) n++; }); });
            var e = q.filters && q.filters.equipment_filters;
            if (e) n += Object.keys(e.filters).length;
            if (n > 2 || GC_NOHITS) return Promise.resolve({ status: 200, headers: {}, body: JSON.stringify({ id: "none", total: 0, result: [] }) });
        }
        return plain(url, method, body);
    };
    EE2.setup(__gcHost);
})();
"#;

enum Event {
    Line(String),
    Answer(u64, Result<crate::poe2::Answer, String>),
    Closed,
}

/// `game-companion --poe2-kit`: runs until stdin closes or the parent goes.
pub fn main() -> i32 {
    match run(std::io::BufReader::new(std::io::stdin()), &mut std::io::stdout(), Some(unsafe { libc::getppid() })) {
        Ok(()) => 0,
        Err(e) => {
            eprintln!("game-companion: PoE 2 kit: {e}");
            1
        }
    }
}

type Requester = dyn Fn(&str, &str, &str) -> Result<crate::poe2::Answer, String> + Send + Sync;

fn run(input: impl BufRead + Send + 'static, out: &mut impl Write, parent: Option<i32>) -> Result<(), String> {
    run_with(input, out, parent, std::sync::Arc::new(|m: &str, u: &str, b: &str| crate::poe2::request(m, u, b)), "")
}

fn run_with(
    input: impl BufRead + Send + 'static,
    out: &mut impl Write,
    parent: Option<i32>,
    requester: std::sync::Arc<Requester>,
    extra: &str,
) -> Result<(), String> {
    use rquickjs::{Context, Function, Runtime};

    let rt = Runtime::new().map_err(|e| e.to_string())?;
    rt.set_memory_limit(768 * 1024 * 1024);
    rt.set_max_stack_size(8 * 1024 * 1024);
    let ctx = Context::full(&rt).map_err(|e| e.to_string())?;
    let said: Rc<RefCell<Vec<String>>> = Rc::new(RefCell::new(Vec::new()));
    let kit = KIT.strip_prefix(".pragma library").unwrap_or(KIT);
    ctx.with(|ctx| -> Result<(), String> {
        let g = ctx.globals();
        let s = said.clone();
        let send = Function::new(ctx.clone(), move |t: String| s.borrow_mut().push(t)).map_err(|e| e.to_string())?;
        g.set("__gcSend", send).map_err(|e| e.to_string())?;
        let read = Function::new(ctx.clone(), |p: String| crate::poe2::data_file(&p)).map_err(|e| e.to_string())?;
        g.set("__gcRead", read).map_err(|e| e.to_string())?;
        eval(&ctx, PRELUDE)?;
        eval(&ctx, kit)?;
        eval(&ctx, GLUE)?;
        let demo = std::env::var("GC_DEMO").unwrap_or_default();
        if ["price", "planner-offers", "reference", "gear"].iter().any(|d| demo.contains(d)) {
            eval(&ctx, DEMO)?;
        }
        if demo.contains("planner-offers") {
            eval(&ctx, DEMO_OFFERS)?;
        }
        if demo.contains("least") || demo.contains("nohits") {
            eval(&ctx, &format!("var GC_NOHITS = {};{DEMO_FEW}", demo.contains("nohits")))?;
        }
        if !extra.is_empty() {
            eval(&ctx, extra)?;
        }
        Ok(())
    })?;

    let (tx, rx) = mpsc::channel::<Event>();
    {
        let tx = tx.clone();
        std::thread::Builder::new()
            .name("poe2-kit-in".into())
            .spawn(move || {
                for line in input.lines() {
                    match line {
                        Ok(l) => {
                            if tx.send(Event::Line(l)).is_err() {
                                return;
                            }
                        }
                        Err(_) => break,
                    }
                }
                let _ = tx.send(Event::Closed);
            })
            .map_err(|e| e.to_string())?;
    }

    // Log lines go to the app (which writes the crash log), never the texts.
    let log = |out: &mut dyn Write, text: String| {
        let _ = writeln!(out, "{}", serde_json::json!({ "kind": "log", "value": text }));
        let _ = out.flush();
    };
    let mut timers: BTreeMap<(Instant, u64), ()> = BTreeMap::new();
    let mut ids: BTreeMap<u64, Instant> = BTreeMap::new();
    loop {
        // Promise jobs, then what the kit said.
        loop {
            match rt.execute_pending_job() {
                Ok(true) => continue,
                Ok(false) => break,
                Err(_) => continue,
            }
        }
        let lines: Vec<String> = said.borrow_mut().drain(..).collect();
        for line in lines {
            let Ok(v) = serde_json::from_str::<serde_json::Value>(&line) else { continue };
            match v["kind"].as_str() {
                Some("request") => {
                    let rid = v["rid"].as_u64().unwrap_or(0);
                    let (url, method, body) = (str_of(&v["url"]), str_of(&v["method"]), str_of(&v["body"]));
                    log(out, format!("request {rid}: {method} {}", crate::poe2_object::endpoint(&url)));
                    let tx = tx.clone();
                    let requester = requester.clone();
                    std::thread::spawn(move || {
                        let _ = tx.send(Event::Answer(rid, requester(&method, &url, &body)));
                    });
                }
                Some("timer") => {
                    let tid = v["tid"].as_u64().unwrap_or(0);
                    let at = Instant::now() + Duration::from_millis(v["ms"].as_f64().unwrap_or(0.0).clamp(0.0, 3.6e6) as u64);
                    timers.insert((at, tid), ());
                    ids.insert(tid, at);
                }
                Some("cancel") => {
                    let tid = v["tid"].as_u64().unwrap_or(0);
                    if let Some(at) = ids.remove(&tid) {
                        timers.remove(&(at, tid));
                    }
                }
                Some("log") => log(out, format!("kit: {}", str_of(&v["value"]))),
                _ => {
                    if v["kind"] != "progress" {
                        log(out, format!("{} {}", str_of(&v["kind"]), v["id"]));
                    }
                    let _ = writeln!(out, "{line}");
                    let _ = out.flush();
                }
            }
        }
        if !said.borrow().is_empty() {
            continue;
        }

        // The next timer, an answer, a command, or a look at the parent.
        let now = Instant::now();
        if let Some((&(at, tid), _)) = timers.iter().next() {
            if at <= now {
                timers.remove(&(at, tid));
                ids.remove(&tid);
                log(out, format!("timer {tid} fired"));
                ctx.with(|ctx| call(&ctx, "__gcFire", (tid as f64,)));
                continue;
            }
        }
        let wait = timers.keys().next().map(|(at, _)| at.saturating_duration_since(now)).unwrap_or(Duration::from_secs(5)).min(Duration::from_secs(5));
        match rx.recv_timeout(wait) {
            Ok(Event::Line(l)) => {
                let what = serde_json::from_str::<serde_json::Value>(&l).ok().map(|v| format!("{} {}", str_of(&v["fn"]), v["id"])).unwrap_or_default();
                log(out, format!("call {what}"));
                ctx.with(|ctx| call(&ctx, "__gcCommand", (l,)))
            }
            Ok(Event::Answer(rid, answer)) => {
                let (status, headers, body) = match answer {
                    Ok(a) => (f64::from(a.status), serde_json::Value::Object(a.headers).to_string(), a.body),
                    Err(e) => (0.0, "{}".to_string(), e),
                };
                if status == 0.0 {
                    log(out, format!("request {rid}: no answer: {body}"));
                } else {
                    log(out, format!("request {rid}: HTTP {status}, {} bytes; answer into the kit", body.len()));
                }
                ctx.with(|ctx| call(&ctx, "__gcAnswer", (rid as f64, status, headers, body)));
            }
            Ok(Event::Closed) | Err(mpsc::RecvTimeoutError::Disconnected) => return Ok(()),
            Err(mpsc::RecvTimeoutError::Timeout) => {
                if let Some(p) = parent {
                    if unsafe { libc::getppid() } != p {
                        return Ok(());
                    }
                }
            }
        }
    }
}

fn str_of(v: &serde_json::Value) -> String {
    v.as_str().unwrap_or("").to_string()
}

fn eval(ctx: &rquickjs::Ctx<'_>, code: &str) -> Result<(), String> {
    use rquickjs::CatchResultExt;
    ctx.eval::<(), _>(code).catch(ctx).map_err(|e| e.to_string())
}

fn call<A: for<'js> rquickjs::function::IntoArgs<'js>>(ctx: &rquickjs::Ctx<'_>, name: &str, args: A) {
    use rquickjs::CatchResultExt;
    let f: rquickjs::Result<rquickjs::Function> = ctx.globals().get(name);
    if let Ok(f) = f {
        if let Err(e) = f.call::<_, ()>(args).catch(ctx) {
            eprintln!("poe2 kit: {name}: {e}");
        }
    }
}

// --- The app's side: one child, started when first needed. -------------

struct Kit {
    child: Child,
    stdin: ChildStdin,
}

static KIT_PROCESS: Mutex<Option<Kit>> = Mutex::new(None);
/// Which child is the current one: an old child's end, told late, must
/// not cancel the calls of the one started after it.
static GENERATION: std::sync::atomic::AtomicU64 = std::sync::atomic::AtomicU64::new(0);

/// Sends one command line to the kit, starting it if needed. `said` gets
/// every line it writes back, `gone` is called when it ends (crashed or
/// stopped). Call from the Qt thread: PR_SET_PDEATHSIG follows the thread
/// that started the child.
pub fn send(line: &str, said: impl Fn(String) + Send + 'static, gone: impl FnOnce(String) + Send + 'static) -> Result<(), String> {
    let mut slot = KIT_PROCESS.lock().map_err(|_| "kit lock".to_string())?;
    let (alive, ended) = match slot.as_mut() {
        Some(k) => match k.child.try_wait() {
            Ok(None) => (true, None),
            Ok(Some(status)) => (false, Some(status.to_string())),
            Err(e) => (false, Some(e.to_string())),
        },
        None => (false, None),
    };
    if !alive {
        if let Some(how) = ended {
            crate::log::write("poe2", &format!("kit ended ({how}); kit restarted"));
        }
        *slot = Some(start(said, gone)?);
    }
    let k = slot.as_mut().ok_or("no kit")?;
    writeln!(k.stdin, "{line}").and_then(|_| k.stdin.flush()).map_err(|e| format!("kit: {e}"))
}

/// Ends the kit (on quit; it would end with the app anyway).
pub fn stop() {
    if let Ok(mut slot) = KIT_PROCESS.lock() {
        if let Some(mut k) = slot.take() {
            drop(k.stdin);
            let _ = k.child.kill();
            let _ = k.child.wait();
        }
    }
}

fn start(said: impl Fn(String) + Send + 'static, gone: impl FnOnce(String) + Send + 'static) -> Result<Kit, String> {
    use std::os::unix::process::CommandExt;
    let mut cmd = Command::new("/proc/self/exe");
    cmd.arg("--poe2-kit").stdin(Stdio::piped()).stdout(Stdio::piped()).stderr(Stdio::inherit());
    unsafe {
        cmd.pre_exec(|| {
            libc::prctl(libc::PR_SET_PDEATHSIG, libc::SIGKILL);
            Ok(())
        });
    }
    let mut child = cmd.spawn().map_err(|e| format!("PoE 2 kit: {e}"))?;
    let generation = GENERATION.fetch_add(1, std::sync::atomic::Ordering::SeqCst) + 1;
    crate::log::write("poe2", &format!("kit started (pid {})", child.id()));
    let stdin = child.stdin.take().ok_or("kit stdin")?;
    let stdout = child.stdout.take().ok_or("kit stdout")?;
    std::thread::Builder::new()
        .name("poe2-kit-out".into())
        .spawn(move || {
            for line in std::io::BufReader::new(stdout).lines() {
                match line {
                    Ok(l) => {
                        // The kit's log lines go to the crash log, the rest to QML.
                        if l.starts_with(r#"{"kind":"log""#) {
                            if let Ok(v) = serde_json::from_str::<serde_json::Value>(&l) {
                                crate::log::write("poe2", v["value"].as_str().unwrap_or(""));
                            }
                        } else {
                            said(l);
                        }
                    }
                    Err(_) => break,
                }
            }
            crate::log::write("poe2", &format!("kit ended (its output closed, generation {generation})"));
            if GENERATION.load(std::sync::atomic::Ordering::SeqCst) == generation {
                gone("its process ended".into());
            }
        })
        .map_err(|e| e.to_string())?;
    Ok(Kit { child, stdin })
}

#[cfg(test)]
mod tests {
    use super::*;

    /// The kit runs in QuickJS: an item is read, a search runs against
    /// made-up trade answers (as tools/poe2-ee2/test/run.js under Node).
    /// The kit's output for a test: kept whole, and each line's id sent on
    /// when it is a reply or an error.
    struct Lines {
        seen: std::sync::mpsc::Sender<u64>,
        text: String,
        part: String,
    }

    impl Write for Lines {
        fn write(&mut self, b: &[u8]) -> std::io::Result<usize> {
            self.part.push_str(&String::from_utf8_lossy(b));
            while let Some(end) = self.part.find('\n') {
                let line: String = self.part.drain(..=end).collect();
                if let Ok(v) = serde_json::from_str::<serde_json::Value>(&line) {
                    if v["kind"] == "reply" || v["kind"] == "error" {
                        if let Some(id) = v["id"].as_u64() {
                            let _ = self.seen.send(id);
                        }
                    }
                }
                self.text.push_str(&line);
            }
            Ok(b.len())
        }
        fn flush(&mut self) -> std::io::Result<()> {
            Ok(())
        }
    }

    /// Waits up to 60 s for the answer to call `id` (the assertions then
    /// say what is missing).
    fn wait_for(answers: &std::sync::mpsc::Receiver<u64>, id: u64) {
        let until = std::time::Instant::now() + Duration::from_secs(60);
        while let Some(left) = until.checked_duration_since(std::time::Instant::now()) {
            match answers.recv_timeout(left) {
                Ok(n) if n == id => return,
                Ok(_) => {}
                Err(_) => return,
            }
        }
    }

    #[test]
    fn kit_runs_in_quickjs() {
        let item = "Item Class: Bows\nRarity: Rare\nOblivion Strike\nRider Bow\n--------\nPhysical Damage: 36-61\nCritical Hit Chance: 5.00%\nAttacks per Second: 1.20\n--------\nRequires: Level 51, 103 (augmented) Dex\n--------\nItem Level: 80\n--------\n+57 to Accuracy Rating\n15% increased Light Radius\n";
        let cmds = [
            serde_json::json!({ "id": 1, "fn": "leagues", "args": ["Runes of Aldur"] }),
            serde_json::json!({ "id": 2, "fn": "check", "args": [item, "Runes of Aldur"] }),
            serde_json::json!({ "id": 3, "fn": "search", "args": [] }),
        ];
        let lines: Vec<String> = cmds.iter().map(|c| c.to_string() + "\n").collect();
        let requester = std::sync::Arc::new(|_m: &str, url: &str, _b: &str| {
            let body = if url.contains("/data/leagues") {
                // The real order: the saved league is not the third (QA, 0.8.45).
                r#"{"result":[{"id":"Runes of Aldur","text":"Runes of Aldur"},{"id":"HC Runes of Aldur","text":"HC Runes of Aldur"},{"id":"Standard","text":"Standard"},{"id":"Hardcore","text":"Hardcore"}]}"#.to_string()
            } else if url.contains("/data/") {
                r#"{"result":[]}"#.to_string()
            } else if url.contains("/search/") {
                r#"{"id":"q1","total":1,"result":["a"]}"#.to_string()
            } else if url.contains("/fetch/") {
                r#"{"result":[{"id":"a","listing":{"indexed":"2026-11-15T10:00:00Z","price":{"type":"~price","amount":3,"currency":"exalted"},"account":{"name":"S","lastCharacterName":"C","online":{"league":"Standard"}}},"item":{"ilvl":80,"properties":[]}}]}"#.to_string()
            } else {
                "{}".to_string()
            };
            Ok(crate::poe2::Answer { status: 200, headers: serde_json::Map::new(), body })
        });
        // Each line goes in once the one before answered; stdin closes after
        // the search's answer (fixed sleeps were too short under a full,
        // parallel `cargo test`: QA, 0.8.48).
        let (mut w, r) = std::os::unix::net::UnixStream::pair().unwrap();
        let (seen, answers) = std::sync::mpsc::channel();
        let feeder = std::thread::spawn(move || {
            for (n, l) in lines.into_iter().enumerate() {
                std::io::Write::write_all(&mut w, l.as_bytes()).unwrap();
                wait_for(&answers, n as u64 + 1);
            }
            drop(w);
        });
        let mut out = Lines { seen, text: String::new(), part: String::new() };
        run_with(std::io::BufReader::new(r), &mut out, None, requester, "").unwrap();
        feeder.join().unwrap();
        let out = out.text.into_bytes();
        let text = String::from_utf8(out).unwrap();
        let replies: Vec<serde_json::Value> = text.lines().filter_map(|l| serde_json::from_str(l).ok()).collect();
        let reply = |id: u64| replies.iter().rev().find(|v| v["id"] == id && v["kind"] == "reply").cloned();
        let leagues = reply(1).unwrap_or_else(|| panic!("no leagues reply in {text}"));
        assert_eq!(leagues["value"]["selected"], "Runes of Aldur", "{leagues}");
        let check = reply(2).unwrap_or_else(|| panic!("no check reply in {text}"));
        assert_eq!(check["value"]["name"], "Rider Bow");
        let search = reply(3).unwrap_or_else(|| panic!("no search reply in {text}"));
        assert_eq!(search["value"]["total"], 1, "{search}");
    }

    /// The build planner's search for a slot: sent as PoB made it; when
    /// nothing reaches the asked sum it is asked once more without it; the
    /// listings come back as the trade site sent them, with their prices
    /// in divine orbs and the search's page.
    #[test]
    fn planner_offers_in_quickjs() {
        let query = r#"{"query":{"status":{"option":"securable"},"stats":[{"type":"weight","value":{"min":50},"filters":[{"id":"explicit.stat_1050105434","value":{"weight":0.4}}]}]},"sort":{"statgroup.0":"desc"}}"#;
        let line = serde_json::json!({ "id": 1, "fn": "plannerOffers", "args": [query, "Standard", 20] }).to_string() + "\n";
        let calls = std::sync::Arc::new(std::sync::Mutex::new(Vec::<(String, String, String)>::new()));
        let noted = calls.clone();
        let requester = std::sync::Arc::new(move |m: &str, url: &str, b: &str| {
            noted.lock().unwrap().push((m.to_string(), url.to_string(), b.to_string()));
            let body = if url.contains("/search/") {
                if b.contains("\"min\":50") { r#"{"id":"q0","total":0,"result":[]}"# } else { r#"{"id":"q1","total":2,"result":["a","b"]}"# }
            } else if url.contains("/fetch/") {
                r#"{"result":[{"id":"a","listing":{"indexed":"2026-12-12T10:00:00Z","price":{"type":"~b/o","amount":2,"currency":"divine"},"account":{"name":"S","online":null}},"item":{"rarity":"Rare"}},{"id":"b","listing":{"indexed":"2026-12-12T11:00:00Z","price":{"type":"~b/o","amount":10,"currency":"exalted"},"account":{"name":"T","online":{"league":"Standard"}}},"item":{"rarity":"Rare"}}]}"#
            } else if url.contains("poe.ninja") {
                r#"{"core":{"items":[],"rates":{"exalted":500,"chaos":7},"primary":"divine","secondary":"chaos"},"lines":[{"id":"divine","primaryValue":1},{"id":"exalted","primaryValue":0.002}],"items":[{"id":"divine","name":"Divine Orb"},{"id":"exalted","name":"Exalted Orb"}]}"#
            } else {
                "{}"
            };
            Ok(crate::poe2::Answer { status: 200, headers: serde_json::Map::new(), body: body.to_string() })
        });
        let (mut w, r) = std::os::unix::net::UnixStream::pair().unwrap();
        let (seen, answers) = std::sync::mpsc::channel();
        let feeder = std::thread::spawn(move || {
            std::io::Write::write_all(&mut w, line.as_bytes()).unwrap();
            wait_for(&answers, 1);
            drop(w);
        });
        let mut out = Lines { seen, text: String::new(), part: String::new() };
        run_with(std::io::BufReader::new(r), &mut out, None, requester, "").unwrap();
        feeder.join().unwrap();
        let text = out.text;
        let reply = text.lines().filter_map(|l| serde_json::from_str::<serde_json::Value>(l).ok()).find(|v| v["id"] == 1 && v["kind"] == "reply").unwrap_or_else(|| panic!("no reply in {text}"));
        let v = &reply["value"];
        assert_eq!(v["error"], "", "{v}");
        assert_eq!(v["id"], "q1");
        assert_eq!(v["total"], 2);
        assert_eq!(v["bodies"].as_array().map(|b| b.len()), Some(1), "{v}");
        assert!(v["bodies"][0].as_str().is_some_and(|b| b.contains("\"id\":\"b\"")), "{v}");
        assert_eq!(v["prices"][0]["div"], 2.0, "{v}");
        assert!((v["prices"][1]["div"].as_f64().unwrap() - 0.02).abs() < 1e-9, "{v}");
        assert_eq!(v["prices"][1]["online"], true);
        let link = v["link"].as_str().unwrap();
        assert_eq!(link, "https://www.pathofexile.com/trade2/search/poe2/Standard/q1");
        assert!(crate::poe2::trade_page_ok(link));
        let calls = calls.lock().unwrap();
        let trade: Vec<_> = calls.iter().filter(|c| c.1.contains("/api/trade2/")).collect();
        assert_eq!(trade.len(), 3, "{calls:?}");
        assert!(trade[0].0 == "POST" && trade[0].1.ends_with("/api/trade2/search/Standard") && trade[0].2.contains("\"min\":50"));
        assert!(trade[1].0 == "POST" && !trade[1].2.contains("\"min\""), "{:?}", trade[1]);
        assert!(trade[2].0 == "GET" && trade[2].1.ends_with("/api/trade2/fetch/a,b?query=q1"), "{:?}", trade[2]);
        // Every address asked is one the app allows.
        for c in calls.iter() {
            assert!(crate::poe2::allowed(&c.1) || crate::poe2::ninja_allowed(&c.1), "{}", c.1);
        }
    }

    /// tools/poe2-ee2/test/run.js in QuickJS: EE2's 27 sample items, two
    /// searches with the trade site's real limit headers, a currency.
    #[test]
    fn sample_items_in_quickjs() {
        let dir = concat!(env!("CARGO_MANIFEST_DIR"), "/tools/poe2-ee2/test/");
        let script = std::fs::read_to_string(format!("{dir}run.js")).unwrap();
        let items = std::fs::read_to_string(format!("{dir}items.json")).unwrap();
        let extra = format!(
            "{script}\nrun(EE2, __gcHost, {items}, function (t) {{ __gcOut({{ id: 0, kind: \"log\", value: String(t) }}); }}, function (ok) {{ __gcOut({{ id: 0, kind: \"reply\", value: ok }}); }});"
        );
        let (w, r) = std::os::unix::net::UnixStream::pair().unwrap();
        let (seen, answers) = std::sync::mpsc::channel();
        let closer = std::thread::spawn(move || {
            wait_for(&answers, 0);
            drop(w);
        });
        let mut out = Lines { seen, text: String::new(), part: String::new() };
        let none = std::sync::Arc::new(|_m: &str, _u: &str, _b: &str| Err::<crate::poe2::Answer, String>("run.js answers".into()));
        run_with(std::io::BufReader::new(r), &mut out, None, none, &extra).unwrap();
        closer.join().unwrap();
        let text = out.text;
        assert!(text.contains(r#"{"id":0,"kind":"reply","value":true}"#), "{text}");
    }
}
