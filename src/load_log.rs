//! The test build's load log (MN, 2026-12-29: Path of Exile 2 stops for a
//! moment, the fans spin up, and the sound graph's xrun count rose in just
//! those minutes): while a game runs and 30 seconds after it ended, one thread reads once a second what
//! Linux counts anyway and writes into the sound log, with the time, when
//! something changes sharply, plus one line of state every 30 seconds.
//!
//! Only in the build named "Game Companion Test" (`GC_CHANNEL=test`,
//! `updater::test_build`); the normal app never starts any of this. It only
//! reads: /proc, /sys, the output of one `pw-top` and one `nvidia-smi` kept
//! running while the game runs (no program is started at the moment of a
//! stall), and, a few seconds after an event, the kernel's messages of that
//! time through journalctl. Nothing is sent anywhere, nothing in the game
//! is touched.

use std::collections::BTreeMap;
use std::io::{BufRead, BufReader};
use std::path::{Path, PathBuf};
use std::process::{Child, Stdio};
use std::sync::atomic::{AtomicU8, Ordering};
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

use crate::sound::{is_game, GameAudio};

/// A second between two looks; the counters read are running totals, so a
/// stall between two looks is not lost.
const TICK: Duration = Duration::from_millis(1000);
/// A look this much late means the whole system stood.
const LATE_MS: u128 = 400;
/// At most one event (with its details) in this time.
const EVENT_EVERY: Duration = Duration::from_secs(5);
/// A line of state without any event.
const STATE_EVERY: Duration = Duration::from_secs(30);
/// Share of a second programs waited for the CPU, memory, the disk before
/// it counts as an event (PSI "some").
const CPU_WAIT: f64 = 40.0;
const MEM_WAIT: f64 = 5.0;
const IO_WAIT: f64 = 25.0;
/// Measured on after the game ended (MN, 2026-12-29: the PC also stutters
/// when the game is quit), with a line of state this often.
const AFTER_END: Duration = Duration::from_secs(30);
const STATE_AFTER_END: Duration = Duration::from_secs(5);

/// What the thread is told: go on, the game ended (measure on for
/// `AFTER_END`), stop now (another game started).
const GO: u8 = 0;
const ENDED: u8 = 1;
const STOP: u8 = 2;

static RUNNING: Mutex<Option<Arc<AtomicU8>>> = Mutex::new(None);

/// Starts the load log for this game, or stops it (no game). Does nothing
/// in the normal app.
pub fn set_game(game: &GameAudio) {
    if !crate::updater::test_build() {
        return;
    }
    let mut running = RUNNING.lock().unwrap_or_else(|p| p.into_inner());
    let none = game.processes.is_empty() && game.steam_appid.is_none();
    if let Some(stop) = running.take() {
        stop.store(if none { ENDED } else { STOP }, Ordering::SeqCst);
    }
    if none {
        return;
    }
    let stop = Arc::new(AtomicU8::new(GO));
    *running = Some(stop.clone());
    let game = game.clone();
    let _ = std::thread::Builder::new().name("load-log".into()).spawn(move || run(&game, &stop));
}

fn say(text: &str) {
    crate::log::sound(&format!("load: {text}"));
}

// ------------------------------------------------------------ parsing ----

/// The total a PSI file counts ("some ... total=N", microseconds).
pub fn psi_total(text: &str) -> Option<u64> {
    text.lines().find(|l| l.starts_with("some"))?.split_whitespace().find_map(|f| f.strip_prefix("total="))?.parse().ok()
}

/// Share of the time between two looks, in percent.
pub fn share(before: u64, now: u64, micros: u128) -> f64 {
    if micros == 0 {
        return 0.0;
    }
    now.saturating_sub(before) as f64 * 100.0 / micros as f64
}

/// What /proc/<pid>/stat tells: (name, state, CPU ticks, major faults).
pub fn proc_stat(text: &str) -> Option<(String, char, u64, u64)> {
    let (head, rest) = text.rsplit_once(')')?;
    let name = head.split_once('(')?.1.to_string();
    let f: Vec<&str> = rest.split_whitespace().collect();
    // After the name: state, ppid, ... majflt is the 10th, utime 12th, stime 13th.
    let ticks = f.get(11)?.parse::<u64>().ok()? + f.get(12)?.parse::<u64>().ok()?;
    Some((name, f.first()?.chars().next()?, ticks, f.get(9)?.parse().ok()?))
}

/// One named counter of /proc/vmstat or /proc/meminfo (first number).
pub fn counter(text: &str, name: &str) -> Option<u64> {
    text.lines().find_map(|l| {
        let mut f = l.split_whitespace();
        (f.next()?.trim_end_matches(':') == name).then(|| f.next()?.parse().ok())?
    })
}

/// One line of `pw-top -b`: (node name, its xrun count). The header and
/// lines without a number in the ERR column give nothing.
pub fn top_line(line: &str) -> Option<(String, u64)> {
    let f: Vec<&str> = line.split_whitespace().collect();
    // S ID QUANT RATE WAIT BUSY W/Q B/Q ERR [FORMAT...] NAME; a follower's
    // name has a "+" before it.
    if f.len() < 10 || f[1].parse::<u64>().is_err() {
        return None;
    }
    let err = f[8].parse().ok()?;
    Some((f.last()?.to_string(), err))
}

/// CPU use in percent of one core from two tick counts.
fn percent(before: u64, now: u64, micros: u128, hz: f64) -> f64 {
    if micros == 0 {
        return 0.0;
    }
    now.saturating_sub(before) as f64 / hz * 100.0 / (micros as f64 / 1_000_000.0)
}

// ------------------------------------------------------------ reading ----

fn read(path: impl AsRef<Path>) -> String {
    std::fs::read_to_string(path).unwrap_or_default()
}

fn pids(proc_root: &Path) -> Vec<u32> {
    std::fs::read_dir(proc_root).into_iter().flatten().flatten().filter_map(|e| e.file_name().to_str()?.parse().ok()).collect()
}

/// The game's process that has used the most CPU: its main program (the
/// launcher, wineserver and helpers use next to nothing).
fn game_pid(game: &GameAudio, proc_root: &Path) -> Option<u32> {
    pids(proc_root)
        .into_iter()
        .filter(|p| is_game(*p, game, proc_root))
        .filter_map(|p| Some((proc_stat(&read(proc_root.join(p.to_string()).join("stat")))?.2, p)))
        .max()
        .map(|(_, p)| p)
}

/// Every process' name and CPU ticks, by pid.
type Ticks = BTreeMap<u32, (String, u64)>;

/// CPU ticks of every process.
fn all_ticks(proc_root: &Path) -> Ticks {
    pids(proc_root).into_iter().filter_map(|p| proc_stat(&read(proc_root.join(p.to_string()).join("stat"))).map(|(n, _, t, _)| (p, (n, t)))).collect()
}

/// The three programs that used the most CPU between two lists.
pub fn busiest(before: &Ticks, now: &Ticks, micros: u128, hz: f64) -> String {
    let mut used: Vec<(u64, &str)> = now.iter().filter_map(|(p, (n, t))| Some((t.saturating_sub(before.get(p)?.1), n.as_str()))).filter(|(d, _)| *d > 0).collect();
    used.sort_by(|a, b| b.cmp(a));
    used.iter().take(3).map(|(d, n)| format!("{n} {:.0} %", percent(0, *d, micros, hz))).collect::<Vec<_>>().join(", ")
}

/// The states of the game's threads ("R 3, S 41, D 2") and what the
/// waiting ones wait in (the kernel's name for it, where it tells).
fn threads(pid: u32, proc_root: &Path) -> String {
    let dir = proc_root.join(pid.to_string()).join("task");
    let mut states: BTreeMap<char, u32> = BTreeMap::new();
    let mut waits: BTreeMap<String, u32> = BTreeMap::new();
    for t in std::fs::read_dir(&dir).into_iter().flatten().flatten() {
        if let Some((_, s, _, _)) = proc_stat(&read(t.path().join("stat"))) {
            *states.entry(s).or_default() += 1;
        }
        let w = read(t.path().join("wchan"));
        let w = w.trim();
        if !w.is_empty() && w != "0" {
            *waits.entry(w.to_string()).or_default() += 1;
        }
    }
    let s = states.iter().map(|(k, v)| format!("{k} {v}")).collect::<Vec<_>>().join(", ");
    let mut w: Vec<(u32, String)> = waits.into_iter().map(|(k, v)| (v, k)).collect();
    w.sort_by(|a, b| b.cmp(a));
    let w = w.iter().take(4).map(|(v, k)| format!("{k} {v}")).collect::<Vec<_>>().join(", ");
    if w.is_empty() { s } else { format!("{s}; waiting in: {w}") }
}

/// The CPU's clock (lowest to highest core, GHz) and temperature.
fn cpu_state() -> String {
    let mut khz: Vec<u64> = Vec::new();
    for e in std::fs::read_dir("/sys/devices/system/cpu").into_iter().flatten().flatten() {
        if let Ok(v) = read(e.path().join("cpufreq/scaling_cur_freq")).trim().parse() {
            khz.push(v);
        }
    }
    let clock = match (khz.iter().min(), khz.iter().max()) {
        (Some(a), Some(b)) => format!("{:.1}-{:.1} GHz", *a as f64 / 1e6, *b as f64 / 1e6),
        _ => "clock not told".into(),
    };
    let mut temp = None;
    for e in std::fs::read_dir("/sys/class/hwmon").into_iter().flatten().flatten() {
        let name = read(e.path().join("name"));
        if ["k10temp", "coretemp", "zenpower"].contains(&name.trim()) {
            temp = read(e.path().join("temp1_input")).trim().parse::<f64>().ok().map(|t| t / 1000.0);
        }
    }
    match temp {
        Some(t) => format!("{clock} {t:.0} °C"),
        None => clock,
    }
}

/// A program kept running whose lines another thread reads.
struct Follower {
    child: Child,
}

impl Follower {
    fn start(name: &str, args: &[&str], mut line: impl FnMut(&str) + Send + 'static) -> Option<Self> {
        let mut child = std::process::Command::new(name).args(args).env("LC_ALL", "C").stdin(Stdio::null()).stdout(Stdio::piped()).stderr(Stdio::null()).spawn().ok()?;
        let out = child.stdout.take()?;
        let _ = std::thread::Builder::new().name(format!("load-{name}")).spawn(move || {
            for l in BufReader::new(out).lines().map_while(Result::ok) {
                line(&l);
            }
        });
        Some(Self { child })
    }
}

impl Drop for Follower {
    fn drop(&mut self) {
        let _ = self.child.kill();
        let _ = self.child.wait();
    }
}

/// The kernel's messages of the last seconds, some seconds after an event
/// (on its own short thread: journalctl is a program start).
fn kernel_later() {
    let _ = std::thread::Builder::new().name("load-kernel".into()).spawn(|| {
        std::thread::sleep(Duration::from_secs(4));
        let out = std::process::Command::new("journalctl").args(["-k", "-q", "--no-pager", "-o", "short-precise", "--since", "-20s"]).stdin(Stdio::null()).stderr(Stdio::null()).output();
        let text = out.map(|o| String::from_utf8_lossy(&o.stdout).into_owned()).unwrap_or_default();
        let lines: Vec<&str> = text.lines().filter(|l| !l.trim().is_empty()).collect();
        if lines.is_empty() {
            say("kernel: no message in the 20 s around it");
        } else {
            for l in lines.iter().rev().take(12).rev() {
                say(&format!("kernel: {l}"));
            }
        }
    });
}

// ---------------------------------------------------------------- run ----

fn run(game: &GameAudio, stop: &AtomicU8) {
    // Children end with the app even if this thread is not told to stop.
    unsafe {
        libc::prctl(libc::PR_SET_PDEATHSIG, libc::SIGTERM);
    }
    let proc_root = PathBuf::from("/proc");
    let hz = unsafe { libc::sysconf(libc::_SC_CLK_TCK) }.max(1) as f64;
    // Xruns per node, as pw-top tells them.
    let xruns: Arc<Mutex<BTreeMap<String, u64>>> = Arc::default();
    let x = xruns.clone();
    let top = Follower::start("pw-top", &["-b"], move |l| {
        if let Some((name, err)) = top_line(l) {
            x.lock().unwrap_or_else(|p| p.into_inner()).insert(name, err);
        }
    });
    let gpu: Arc<Mutex<String>> = Arc::default();
    let g = gpu.clone();
    let smi = if std::env::var_os("GC_TEST_NO_GPU").is_some() {
        None
    } else {
        Follower::start("nvidia-smi", &["--query-gpu=utilization.gpu,memory.used,memory.total,temperature.gpu,clocks.gr,power.draw", "--format=csv,noheader,nounits", "-l", "2"], move |l| {
            *g.lock().unwrap_or_else(|p| p.into_inner()) = l.trim().to_string();
        })
    };
    say(&format!(
        "start (test build {}): one look a second while the game runs; pw-top {}, nvidia-smi {}",
        crate::updater::current_build(),
        if top.is_some() { "runs" } else { "missing" },
        if smi.is_some() { "runs" } else if std::env::var_os("GC_TEST_NO_GPU").is_some() { "off (started without it)" } else { "missing" }
    ));

    let psi = |name: &str| psi_total(&read(format!("/proc/pressure/{name}"))).unwrap_or(0);
    let swap = || {
        let v = read("/proc/vmstat");
        counter(&v, "pswpin").unwrap_or(0) + counter(&v, "pswpout").unwrap_or(0)
    };
    let mut pid = game_pid(game, &proc_root);
    let mut pid_looked = Instant::now();
    let game_now = |pid: Option<u32>| pid.and_then(|p| proc_stat(&read(proc_root.join(p.to_string()).join("stat")))).map(|(_, _, t, f)| (t, f));
    let (mut cpu0, mut mem0, mut io0, mut swap0) = (psi("cpu"), psi("memory"), psi("io"), swap());
    let mut game0 = game_now(pid);
    let mut xrun0: Option<u64> = None;
    let mut usual = 0.0_f64; // The game's CPU use, slowly following.
    let mut last = Instant::now();
    let mut last_event: Option<Instant> = None;
    let mut last_state = Instant::now();
    // A list of every process' CPU time taken at an event; the next look
    // tells from it who was busy.
    let mut busy_from: Option<(Instant, Ticks)> = None;

    let mut ended: Option<Instant> = None;
    loop {
        match stop.load(Ordering::SeqCst) {
            STOP => break,
            ENDED if ended.is_none() => {
                ended = Some(Instant::now());
                say(&format!("the game ended; measuring {} s more", AFTER_END.as_secs()));
            }
            _ => {}
        }
        if ended.is_some_and(|t| t.elapsed() >= AFTER_END) {
            break;
        }
        std::thread::sleep(TICK);
        let now = Instant::now();
        let micros = now.duration_since(last).as_micros();
        let late = micros.saturating_sub(TICK.as_micros()) / 1000;
        last = now;
        if pid.is_none() || pid_looked.elapsed() > Duration::from_secs(10) {
            let found = game_pid(game, &proc_root);
            if found != pid {
                pid = found;
                game0 = game_now(pid);
                usual = 0.0;
            }
            pid_looked = now;
        }
        let (cpu1, mem1, io1, swap1) = (psi("cpu"), psi("memory"), psi("io"), swap());
        let (cpu, mem, io) = (share(cpu0, cpu1, micros), share(mem0, mem1, micros), share(io0, io1, micros));
        let swapped = swap1.saturating_sub(swap0);
        let game1 = game_now(pid);
        let (use_now, faults) = match (game0, game1) {
            (Some((t0, f0)), Some((t1, f1))) => (Some(percent(t0, t1, micros, hz)), f1.saturating_sub(f0)),
            _ => (None, 0),
        };
        let xrun1: u64 = xruns.lock().unwrap_or_else(|p| p.into_inner()).values().sum();
        let free = counter(&read("/proc/meminfo"), "MemAvailable").unwrap_or(0) as f64 / 1_048_576.0;

        // What counts as an event.
        let mut why: Vec<String> = Vec::new();
        if late >= LATE_MS {
            why.push(format!("this look came {late} ms late (the whole system stood)"));
        }
        if let Some(before) = xrun0 {
            if xrun1 > before {
                let nodes = xruns.lock().unwrap_or_else(|p| p.into_inner()).iter().filter(|(_, v)| **v > 0).map(|(k, v)| format!("{k} {v}")).collect::<Vec<_>>().join(", ");
                why.push(format!("xruns {before} -> {xrun1} ({nodes})"));
            }
        }
        if cpu >= CPU_WAIT || mem >= MEM_WAIT || io >= IO_WAIT {
            why.push("programs had to wait".into());
        }
        if swapped > 0 {
            why.push(format!("{swapped} pages swapped"));
        }
        if let Some(u) = use_now {
            if usual >= 50.0 && u < usual * 0.15 {
                why.push(format!("the game stands ({u:.0} % CPU, usually {usual:.0} %)"));
            } else if usual >= 50.0 && u > usual * 2.0 && u - usual > 300.0 {
                why.push(format!("the game's CPU use jumped ({usual:.0} % -> {u:.0} %)"));
            }
            usual = if usual == 0.0 { u } else { usual * 0.9 + u * 0.1 };
        }

        let state = || {
            let gpu = gpu.lock().unwrap_or_else(|p| p.into_inner()).clone();
            format!(
                "wait cpu {cpu:.0} % mem {mem:.0} % disk {io:.0} %; game {}; free {free:.1} GB; cpu {}; gpu {}; xruns {xrun1}",
                use_now.map(|u| format!("{u:.0} % CPU, {faults} disk faults")).unwrap_or_else(|| if ended.is_some() { "gone".into() } else { "not found".into() }),
                cpu_state(),
                if gpu.is_empty() { "not told".to_string() } else { format!("[use %, MiB used, MiB all, °C, MHz, W] {gpu}") }
            )
        };
        // Who was busy since the event a look ago.
        if let Some((at, before)) = busy_from.take() {
            let span = now.duration_since(at).as_micros();
            let who = busiest(&before, &all_ticks(&proc_root), span, hz);
            say(&format!("busiest in the second after: {}", if who.is_empty() { "no program above 1 % CPU" } else { &who }));
        }
        if !why.is_empty() && last_event.is_none_or(|t| t.elapsed() >= EVENT_EVERY) {
            last_event = Some(now);
            last_state = now;
            say(&format!("EVENT: {}", why.join("; ")));
            say(&state());
            if let Some(p) = pid {
                say(&format!("game threads: {}", threads(p, &proc_root)));
            }
            busy_from = Some((Instant::now(), all_ticks(&proc_root)));
            kernel_later();
        } else if last_state.elapsed() >= if ended.is_some() { STATE_AFTER_END } else { STATE_EVERY } {
            last_state = now;
            say(&state());
        }
        // pw-top's first lines come a moment after its start.
        let told = !xruns.lock().unwrap_or_else(|p| p.into_inner()).is_empty();
        (cpu0, mem0, io0, swap0, game0, xrun0) = (cpu1, mem1, io1, swap1, game1, told.then_some(xrun1));
    }
    drop(top);
    drop(smi);
    say(if ended.is_some() { "end: nothing is measured any more" } else { "end: another game started" });
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reads_what_linux_counts() {
        let psi = "some avg10=1.20 avg60=0.40 avg300=0.10 total=123456789\nfull avg10=0.00 avg60=0.00 avg300=0.00 total=42\n";
        assert_eq!(psi_total(psi), Some(123_456_789));
        assert_eq!(psi_total(""), None);
        // Half of a second waited.
        assert_eq!(share(1_000_000, 1_500_000, 1_000_000).round(), 50.0);
        assert_eq!(share(5, 3, 1_000_000), 0.0);
        // A name with spaces and brackets, as Wine's programs have.
        let stat = "4242 (PathOfExileStea (x)) S 1 4242 4242 0 -1 4194560 900 0 17 0 6000 2000 0 0 20 0 61 0 100 1 2";
        assert_eq!(proc_stat(stat), Some(("PathOfExileStea (x)".into(), 'S', 8000, 17)));
        assert_eq!(proc_stat("broken"), None);
        assert_eq!(counter("pswpin 12\npswpout 30\n", "pswpout"), Some(30));
        assert_eq!(counter("MemTotal:       32000000 kB\nMemAvailable:   16777216 kB\n", "MemAvailable"), Some(16_777_216));
        // 400 ticks in one second at 100 Hz: four cores.
        assert_eq!(percent(1000, 1400, 1_000_000, 100.0).round(), 400.0);
    }

    #[test]
    fn reads_pw_tops_lines() {
        // PipeWire 1.6, as in the sound log's snapshot.
        assert_eq!(top_line("S   ID  QUANT   RATE    WAIT    BUSY   W/Q   B/Q  ERR FORMAT           NAME "), None);
        assert_eq!(
            top_line("R   63   1024  48000 345.7us   0.3us  0.02  0.00   30    S32LE 2 48000 alsa_input.usb-Yamaha_Corporation_Steinberg_UR22mkII-00.pro-input-0"),
            Some(("alsa_input.usb-Yamaha_Corporation_Steinberg_UR22mkII-00.pro-input-0".into(), 30))
        );
        assert_eq!(top_line("R  181    480  48000   6.5us   3.5us  0.00  0.00    0    F32LE 2 48000  + PathOfExileSteam.exe"), Some(("PathOfExileSteam.exe".into(), 0)));
        assert_eq!(top_line("S   29      0      0    ---     ---   ---   ---     0                  Dummy-Driver"), Some(("Dummy-Driver".into(), 0)));
        assert_eq!(top_line(""), None);
    }

    /// By hand, in a build with GC_CHANNEL=test: follows a busy stand-in
    /// game for some seconds and prints this process' own CPU use.
    #[test]
    #[ignore]
    fn follows_a_stand_in_game() {
        let mut child = std::process::Command::new("yes").stdout(Stdio::null()).spawn().unwrap();
        let own = || proc_stat(&read("/proc/self/stat")).unwrap().2;
        let before = own();
        set_game(&GameAudio { processes: vec!["yes".into()], steam_appid: None });
        std::thread::sleep(Duration::from_secs(14));
        // The game stands for three seconds.
        unsafe { libc::kill(child.id() as i32, libc::SIGSTOP) };
        std::thread::sleep(Duration::from_secs(3));
        unsafe { libc::kill(child.id() as i32, libc::SIGCONT) };
        std::thread::sleep(Duration::from_secs(8));
        // The game ends: measured on, with a line of state every 5 s.
        let _ = child.kill();
        let _ = child.wait();
        set_game(&GameAudio::default());
        std::thread::sleep(Duration::from_secs(7));
        println!("own CPU ticks in 32 s: {}", own() - before);
    }

    #[test]
    fn names_the_busiest() {
        let list = |v: &[(u32, &str, u64)]| v.iter().map(|(p, n, t)| (*p, (n.to_string(), *t))).collect::<BTreeMap<_, _>>();
        let before = list(&[(1, "PathOfExileStea", 1000), (2, "brave", 500), (3, "kwin_wayland", 100), (4, "idle", 7)]);
        let now = list(&[(1, "PathOfExileStea", 2450), (2, "brave", 590), (3, "kwin_wayland", 140), (4, "idle", 7), (5, "new", 3)]);
        assert_eq!(busiest(&before, &now, 1_000_000, 100.0), "PathOfExileStea 1450 %, brave 90 %, kwin_wayland 40 %");
    }
}
