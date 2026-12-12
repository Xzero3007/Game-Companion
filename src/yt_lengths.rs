//! YouTube video lengths, kept for good (plan "YouTube am PC leichter und
//! ohne Bot-Prüfung", MN 2026-12-06). YouTube's feeds have no lengths; a
//! look at a channel's videos tab (yt-dlp, one page of 30) has them. So:
//!
//! - Every length the app sees (the tabs, a search, Trending, the channel
//!   view, a played video) goes into ~/.cache/game-companion/
//!   youtube-lengths.json (video id → seconds, the newest 50,000) and is
//!   never asked for again.
//! - Only the tiles on screen (and one screen height below) are asked for
//!   (`want`, from the Streams panel); the rest when scrolled to, another
//!   list when it opens. Each channel's page is one look, one look at a
//!   time with 5 to 8 s between; no background run over all subscriptions.
//! - A stream to come or live gets no length. Its state is looked at in the
//!   channel's streams tab only while it shows: one to come once its start
//!   has passed (else every 6 h when the start isn't known), one live at
//!   most every 2 h. Its length comes once it ended. States are kept in
//!   youtube-streams.json.
//!
//! The lengths stay on this computer (the TV sync doesn't carry them). The
//! looks run on one thread of its own; each yt-dlp starts through
//! `ending::spawn` and ends with the app.

use serde_json::{json, Map, Value};
use std::collections::{HashMap, HashSet, VecDeque};
use std::path::PathBuf;
use std::sync::{Arc, Condvar, Mutex, OnceLock};
use std::time::{Duration, Instant};

/// How many lengths are kept (the newest learnt).
pub const KEEP: usize = 50_000;
/// How many streams' states are kept.
const KEEP_STREAMS: usize = 2000;
/// A live stream's state is looked at again after this long (seconds).
pub const LIVE_AGAIN: u64 = 2 * 3600;
/// A stream to come whose start isn't known: looked at again after this long.
pub const UPCOMING_AGAIN: u64 = 6 * 3600;
/// The pause between two looks: 5 to 8 s.
const GAP_SHORTEST: u64 = 5000;
const GAP_SPREAD: u64 = 3000;

/// A stream's state as the last look found it.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Stream {
    /// Live now (else still to come).
    pub live: bool,
    /// When it starts (seconds since 1970, 0 unknown).
    pub starts: u64,
    /// When this was looked at (seconds since 1970, 0 never).
    pub looked: u64,
}

/// A look at one channel's tab for some of the shown videos.
#[derive(Clone, Debug, PartialEq)]
pub struct Job {
    pub channel: String,
    /// "videos" or "streams".
    pub tab: &'static str,
    pub ids: Vec<String>,
}

/// A shown video whose length is wanted.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Wanted {
    pub id: String,
    pub channel: String,
    pub live: bool,
    pub upcoming: bool,
}

#[derive(Default)]
struct State {
    loaded: bool,
    known: HashMap<String, u32>,
    order: VecDeque<String>,
    streams: Map<String, Value>,
    unsaved: bool,
    streams_unsaved: bool,
    /// Not on the channel's videos tab (this session): its streams tab next.
    not_in_videos: HashSet<String>,
    /// Not found on either tab, or the look failed (this session): not
    /// asked again.
    given_up: HashSet<String>,
    queue: VecDeque<Job>,
    /// What the shown list wants (planned again after each look).
    wanted: Vec<Wanted>,
    started: bool,
    /// When the next look may start.
    next: Option<Instant>,
    on_change: Option<Arc<dyn Fn() + Send + Sync>>,
}

fn state() -> &'static (Mutex<State>, Condvar) {
    static S: OnceLock<(Mutex<State>, Condvar)> = OnceLock::new();
    S.get_or_init(|| (Mutex::new(State::default()), Condvar::new()))
}

fn lock() -> std::sync::MutexGuard<'static, State> {
    state().0.lock().unwrap_or_else(|e| e.into_inner())
}

fn path() -> PathBuf {
    crate::updater::cache_dir().join("youtube-lengths.json")
}

fn streams_path() -> PathBuf {
    crate::updater::cache_dir().join("youtube-streams.json")
}

fn read_object(path: &PathBuf) -> Map<String, Value> {
    std::fs::read_to_string(path)
        .ok()
        .and_then(|t| serde_json::from_str::<Value>(&t).ok())
        .and_then(|v| match v {
            Value::Object(m) => Some(m),
            _ => None,
        })
        .unwrap_or_default()
}

fn write_object(path: &PathBuf, map: Map<String, Value>) {
    if let Some(dir) = path.parent() {
        let _ = std::fs::create_dir_all(dir);
    }
    let tmp = path.with_extension("json.part");
    if std::fs::write(&tmp, Value::Object(map).to_string()).is_ok() {
        let _ = std::fs::rename(&tmp, path);
    }
}

fn now_secs() -> u64 {
    std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map(|d| d.as_secs()).unwrap_or(0)
}

fn load(st: &mut State) {
    if st.loaded {
        return;
    }
    st.loaded = true;
    // Written in the order they were learnt (serde_json keeps it).
    for (id, v) in read_object(&path()) {
        if let Some(s) = v.as_u64().filter(|s| *s > 0 && *s < 1_000_000) {
            if st.known.insert(id.clone(), s as u32).is_none() {
                st.order.push_back(id);
            }
        }
    }
    st.streams = read_object(&streams_path());
}

fn save(st: &mut State) {
    if st.unsaved {
        st.unsaved = false;
        let map: Map<String, Value> = st.order.iter().filter_map(|id| Some((id.clone(), json!(st.known.get(id)?)))).collect();
        write_object(&path(), map);
    }
    if st.streams_unsaved {
        st.streams_unsaved = false;
        while st.streams.len() > KEEP_STREAMS {
            let Some(first) = st.streams.keys().next().cloned() else { break };
            st.streams.shift_remove(&first);
        }
        write_object(&streams_path(), st.streams.clone());
    }
}

/// Puts a length in; says whether it was new.
fn put(st: &mut State, id: &str, seconds: f64) -> bool {
    if !crate::streams::valid_video_id(id) || !(1.0..1e6).contains(&seconds) || st.known.contains_key(id) {
        return false;
    }
    st.known.insert(id.to_string(), seconds.round() as u32);
    st.order.push_back(id.to_string());
    while st.order.len() > KEEP {
        if let Some(old) = st.order.pop_front() {
            st.known.remove(&old);
        }
    }
    // An ended stream: its state goes.
    if st.streams.shift_remove(id).is_some() {
        st.streams_unsaved = true;
    }
    st.unsaved = true;
    true
}

fn stream_of(st: &State, id: &str) -> Option<Stream> {
    let s = st.streams.get(id)?;
    Some(Stream { live: s["live"].as_bool() == Some(true), starts: s["starts"].as_u64().unwrap_or(0), looked: s["at"].as_u64().unwrap_or(0) })
}

fn put_stream(st: &mut State, id: &str, s: Stream) {
    st.streams.shift_remove(id);
    st.streams.insert(id.to_string(), json!({ "live": s.live, "starts": s.starts, "at": s.looked }));
    st.streams_unsaved = true;
}

/// Whether a list entry is a real length (not a stream live or to come).
fn length_of(v: &Value) -> Option<f64> {
    let streaming = v["live"].as_bool() == Some(true) || v["upcoming"].as_bool() == Some(true);
    v["duration"].as_f64().filter(|d| *d >= 1.0 && !streaming)
}

/// What a fresh answer from YouTube (a search, a channel's tab) says: its
/// lengths, and the state of its streams live or to come, as of now.
pub fn learn(list: &[Value]) {
    let now = now_secs();
    let mut st = lock();
    load(&mut st);
    for v in list {
        let Some(id) = v["id"].as_str() else { continue };
        if let Some(d) = length_of(v) {
            put(&mut st, id, d);
        } else if v["live"].as_bool() == Some(true) || v["upcoming"].as_bool() == Some(true) {
            let starts = v["starts"].as_u64().unwrap_or(0);
            put_stream(&mut st, id, Stream { live: v["live"].as_bool() == Some(true), starts, looked: now });
        }
    }
    save(&mut st);
}

/// A played video's length (the player knows it).
pub fn learn_one(id: &str, seconds: f64) {
    let mut st = lock();
    load(&mut st);
    if put(&mut st, id, seconds) {
        save(&mut st);
        notify(st);
    }
}

/// Puts the known lengths and streams' states into a shown list, and keeps
/// the lengths it already has (older stored lists). Says whether it changed.
pub fn fill(list: &mut [Value]) -> bool {
    let mut st = lock();
    load(&mut st);
    let mut changed = false;
    for v in list.iter_mut() {
        let Some(id) = v["id"].as_str().map(str::to_string) else { continue };
        if let Some(d) = length_of(v) {
            put(&mut st, &id, d);
            continue;
        }
        if let Some(&s) = st.known.get(&id) {
            v["duration"] = json!(f64::from(s));
            for mark in ["live", "upcoming"] {
                if v[mark].as_bool() == Some(true) {
                    v[mark] = json!(false);
                }
            }
            changed = true;
        } else if let Some(s) = stream_of(&st, &id) {
            let (live, upcoming) = (s.live, !s.live);
            if v["live"].as_bool() != Some(live) || v["upcoming"].as_bool() != Some(upcoming) {
                v["live"] = json!(live);
                v["upcoming"] = json!(upcoming);
                changed = true;
            }
        }
    }
    // Written off the calling (Qt) thread.
    if st.unsaved {
        std::thread::spawn(|| save(&mut lock()));
    }
    changed
}

/// Reads the stored lengths in the background (the panel's first list
/// then doesn't wait for the file).
pub fn preload() {
    std::thread::spawn(|| load(&mut lock()));
}

/// Whether a stream's state wants a look now: one to come once its start
/// has passed (then as a live one), else every `UPCOMING_AGAIN`; one live
/// every `LIVE_AGAIN`.
pub fn status_due(s: Stream, now: u64) -> bool {
    let since = now.saturating_sub(s.looked);
    if s.live {
        return since >= LIVE_AGAIN;
    }
    if s.starts > 0 {
        return now >= s.starts && (s.looked < s.starts || since >= LIVE_AGAIN);
    }
    since >= UPCOMING_AGAIN
}

/// The looks the shown videos want, top first: one per channel and tab.
fn plan(st: &State, wanted: &[Wanted], now: u64) -> Vec<Job> {
    let mut jobs: Vec<Job> = Vec::new();
    for w in wanted {
        if !crate::streams::valid_video_id(&w.id) || !crate::streams::valid_channel_id(&w.channel) {
            continue;
        }
        if st.known.contains_key(&w.id) || st.given_up.contains(&w.id) {
            continue;
        }
        let stream = stream_of(st, &w.id).or_else(|| (w.live || w.upcoming).then_some(Stream { live: w.live, starts: 0, looked: 0 }));
        let tab = match stream {
            Some(s) if !status_due(s, now) => continue,
            Some(_) => "streams",
            None if st.not_in_videos.contains(&w.id) => "streams",
            None => "videos",
        };
        match jobs.iter_mut().find(|j| j.channel == w.channel && j.tab == tab) {
            Some(j) => j.ids.push(w.id.clone()),
            None => jobs.push(Job { channel: w.channel.clone(), tab, ids: vec![w.id.clone()] }),
        }
    }
    jobs
}

/// What to call when lengths or states came (once, from the Qt side).
pub fn on_change(f: impl Fn() + Send + Sync + 'static) {
    lock().on_change = Some(Arc::new(f));
}

fn notify(st: std::sync::MutexGuard<'static, State>) {
    let f = st.on_change.clone();
    drop(st);
    if let Some(f) = f {
        f();
    }
}

/// The shown videos that lack a length (the tiles on screen and one screen
/// height below): what an earlier list still waited for is dropped.
pub fn want(wanted: &[Wanted]) {
    let (_, wake) = state();
    let mut st = lock();
    load(&mut st);
    let jobs = plan(&st, wanted, now_secs());
    st.queue = jobs.into();
    st.wanted = wanted.to_vec();
    if !st.queue.is_empty() && !st.started {
        st.started = true;
        std::thread::spawn(work);
    }
    wake.notify_all();
}

fn gap() -> Duration {
    let nanos = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map(|d| d.subsec_nanos()).unwrap_or(0);
    Duration::from_millis(GAP_SHORTEST + u64::from(nanos) % (GAP_SPREAD + 1))
}

fn work() {
    let (lock_, wake) = state();
    loop {
        let job = {
            let mut st = lock_.lock().unwrap_or_else(|e| e.into_inner());
            loop {
                if crate::ending::closing() {
                    return;
                }
                let wait = st.next.map(|n| n.saturating_duration_since(Instant::now())).unwrap_or_default();
                if !st.queue.is_empty() && wait.is_zero() && !crate::streams::youtube_paused() {
                    if let Some(job) = st.queue.pop_front() {
                        break job;
                    }
                }
                // Woken by a new list; else when the pause is over, or once
                // a minute to see whether the bot check's rest is over.
                let sleep = if st.queue.is_empty() || wait.is_zero() { Duration::from_secs(60) } else { wait };
                st = wake.wait_timeout(st, sleep).unwrap_or_else(|e| e.into_inner()).0;
            }
        };
        let count = if job.tab == "videos" { 30 } else { 15 };
        let answer = crate::streams::youtube_channel_tab(&job.channel, job.tab, 1, count);
        let mut st = lock_.lock().unwrap_or_else(|e| e.into_inner());
        st.next = Some(Instant::now() + gap());
        match answer {
            // `youtube_channel_tab` learnt what it brought.
            Ok(list) => {
                let now = now_secs();
                for id in &job.ids {
                    if st.known.contains_key(id) {
                        continue;
                    }
                    let found = list.iter().any(|v| v["id"].as_str() == Some(id));
                    if job.tab == "videos" && !found {
                        st.not_in_videos.insert(id.clone());
                    } else if job.tab == "streams" && !found {
                        // Too far back, or no stream: not asked again now;
                        // a stream's state counts as looked at.
                        match stream_of(&st, id) {
                            Some(mut s) => {
                                s.looked = now;
                                put_stream(&mut st, id, s);
                            }
                            None => {
                                st.given_up.insert(id.clone());
                            }
                        }
                    }
                }
                save(&mut st);
                // Planned again for what shows now: a video not on the
                // videos tab gets its channel's streams tab next.
                let wanted = std::mem::take(&mut st.wanted);
                st.queue = plan(&st, &wanted, now).into();
                st.wanted = wanted;
                notify(st);
            }
            // Under the bot check: asked again once the rest is over.
            Err(_) if crate::streams::youtube_paused() => st.queue.push_front(job),
            Err(_) => {
                for id in job.ids {
                    st.given_up.insert(id);
                }
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const CH: &str = "UCaaaaaaaaaaaaaaaaaaaaaa";
    const CH2: &str = "UCbbbbbbbbbbbbbbbbbbbbbb";

    fn w(id: &str, channel: &str, live: bool, upcoming: bool) -> Wanted {
        Wanted { id: id.into(), channel: channel.into(), live, upcoming }
    }

    #[test]
    fn streams_are_looked_at_by_their_state() {
        let now = 1_000_000;
        // Live: every 2 h.
        assert!(!status_due(Stream { live: true, starts: 0, looked: now - 3600 }, now));
        assert!(status_due(Stream { live: true, starts: 0, looked: now - LIVE_AGAIN }, now));
        // To come with a start: not before it.
        assert!(!status_due(Stream { live: false, starts: now + 60, looked: 0 }, now));
        assert!(status_due(Stream { live: false, starts: now - 60, looked: now - 120 }, now));
        assert!(!status_due(Stream { live: false, starts: now - 60, looked: now - 30 }, now));
        // To come without one: every 6 h.
        assert!(!status_due(Stream { live: false, starts: 0, looked: now - 3600 }, now));
        assert!(status_due(Stream { live: false, starts: 0, looked: now - UPCOMING_AGAIN }, now));
        // Never looked at: now.
        assert!(status_due(Stream { live: true, starts: 0, looked: 0 }, now));
    }

    #[test]
    fn one_look_per_channel_page() {
        let mut st = State::default();
        st.known.insert("known000001".into(), 61);
        st.given_up.insert("gone0000001".into());
        st.not_in_videos.insert("stream00001".into());
        let wanted = vec![
            w("video000001", CH, false, false),
            w("known000001", CH, false, false),
            w("video000002", CH, false, false),
            w("video000003", CH2, false, false),
            w("stream00001", CH, false, false),
            w("live0000001", CH2, true, false),
            w("gone0000001", CH, false, false),
            w("video000004", "nonsense", false, false),
        ];
        let jobs = plan(&st, &wanted, 1_000_000);
        assert_eq!(jobs.len(), 4);
        assert_eq!(jobs[0], Job { channel: CH.into(), tab: "videos", ids: vec!["video000001".into(), "video000002".into()] });
        assert_eq!(jobs[1], Job { channel: CH2.into(), tab: "videos", ids: vec!["video000003".into()] });
        assert_eq!(jobs[2].channel, CH);
        assert_eq!(jobs[2].tab, "streams");
        // Live, never looked at: its streams tab now.
        assert_eq!(jobs[3], Job { channel: CH2.into(), tab: "streams", ids: vec!["live0000001".into()] });
        // The live one, looked at an hour ago: not yet.
        put_stream(&mut st, "live0000001", Stream { live: true, starts: 0, looked: 1_000_000 - 3600 });
        assert!(plan(&st, &wanted, 1_000_000).iter().all(|j| !j.ids.contains(&"live0000001".to_string())));
        let jobs = plan(&st, &wanted, 1_000_000 + LIVE_AGAIN);
        assert!(jobs.iter().any(|j| j.tab == "streams" && j.channel == CH2 && j.ids == ["live0000001"]));
    }

    #[test]
    fn lengths_kept_and_filled() {
        let mut st = State { loaded: true, ..Default::default() };
        assert!(put(&mut st, "video000001", 61.4));
        assert!(!put(&mut st, "video000001", 70.0));
        assert!(!put(&mut st, "bad", 70.0));
        assert!(!put(&mut st, "video000002", 0.0));
        assert_eq!(st.known["video000001"], 61);
        // Trimmed to the newest.
        for i in 0..(KEEP + 3) {
            put(&mut st, &format!("v{i:010}"), 10.0);
        }
        assert_eq!(st.known.len(), KEEP);
        assert!(!st.known.contains_key("video000001"));
        // An ended stream's state goes with its length.
        put_stream(&mut st, "stream00001", Stream { live: true, starts: 0, looked: 5 });
        assert!(stream_of(&st, "stream00001").is_some());
        put(&mut st, "stream00001", 3600.0);
        assert!(stream_of(&st, "stream00001").is_none());
        // Live or to come is no length.
        assert_eq!(length_of(&json!({ "duration": 30.0, "live": true })), None);
        assert_eq!(length_of(&json!({ "duration": 30.0 })), Some(30.0));
    }
}
