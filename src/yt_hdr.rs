//! Which YouTube videos have HDR (MN, 2026-11-19: badges on the lists'
//! pictures). Only a video's own formats say so, and asking YouTube for
//! them is its player request, where its bot check comes. Since 2026-12-06
//! (MN: "Nur beim Abspielen") no list is looked at any more: a video the
//! player showed in HDR is noted, kept for good in
//! ~/.cache/game-companion/youtube-hdr.json (newest 5000, earlier looks'
//! answers included), and its badge shows from then on.

use serde_json::{Map, Value};
use std::collections::{HashMap, VecDeque};
use std::path::PathBuf;
use std::sync::{Mutex, OnceLock};

/// How many answers are kept (the newest).
const KEEP: usize = 5000;

#[derive(Default)]
struct State {
    loaded: bool,
    /// id → "hdr" or "sdr", with the order they came in (for trimming).
    known: HashMap<String, String>,
    order: VecDeque<String>,
    unsaved: usize,
    /// Called on each new answer.
    on_change: Option<std::sync::Arc<dyn Fn() + Send + Sync>>,
}

fn state() -> &'static (Mutex<State>, ()) {
    static S: OnceLock<(Mutex<State>, ())> = OnceLock::new();
    S.get_or_init(|| (Mutex::new(State::default()), ()))
}

fn path() -> PathBuf {
    crate::updater::cache_dir().join("youtube-hdr.json")
}

fn load(st: &mut State) {
    if st.loaded {
        return;
    }
    st.loaded = true;
    let map = std::fs::read_to_string(path())
        .ok()
        .and_then(|t| serde_json::from_str::<Value>(&t).ok())
        .and_then(|v| match v {
            Value::Object(m) => Some(m),
            _ => None,
        })
        .unwrap_or_default();
    for (id, v) in map {
        if let Some(kind) = v.as_str().filter(|k| *k == "hdr" || *k == "sdr") {
            st.order.push_back(id.clone());
            st.known.insert(id, kind.to_string());
        }
    }
}

fn save(st: &mut State) {
    st.unsaved = 0;
    let map: Map<String, Value> = st.order.iter().filter_map(|id| Some((id.clone(), Value::from(st.known.get(id)?.clone())))).collect();
    let path = path();
    if let Some(dir) = path.parent() {
        let _ = std::fs::create_dir_all(dir);
    }
    let tmp = path.with_extension("json.tmp");
    if std::fs::write(&tmp, Value::Object(map).to_string()).is_ok() {
        let _ = std::fs::rename(&tmp, &path);
    }
}

fn remember(st: &mut State, id: &str, hdr: bool) -> bool {
    let kind = if hdr { "hdr" } else { "sdr" };
    if st.known.get(id).map(String::as_str) == Some(kind) {
        return false;
    }
    if st.known.insert(id.to_string(), kind.to_string()).is_none() {
        st.order.push_back(id.to_string());
    }
    while st.order.len() > KEEP {
        if let Some(old) = st.order.pop_front() {
            st.known.remove(&old);
        }
    }
    st.unsaved += 1;
    true
}

/// "hdr", "sdr" or "" (not known yet).
pub fn kind_of(id: &str) -> String {
    let (lock, _) = state();
    let mut st = lock.lock().unwrap_or_else(|e| e.into_inner());
    load(&mut st);
    st.known.get(id).cloned().unwrap_or_default()
}

/// What to call on each new answer (once, from the Qt side).
pub fn on_change(f: impl Fn() + Send + Sync + 'static) {
    let (lock, _) = state();
    lock.lock().unwrap_or_else(|e| e.into_inner()).on_change = Some(std::sync::Arc::new(f));
}

/// The player showed this video in HDR (only HDR is noted: a video can
/// play in an SDR format of its own).
pub fn note_hdr(id: &str) {
    if !crate::streams::valid_video_id(id) {
        return;
    }
    let (lock, _) = state();
    let mut st = lock.lock().unwrap_or_else(|e| e.into_inner());
    load(&mut st);
    if remember(&mut st, id, true) {
        save(&mut st);
        if let Some(f) = st.on_change.clone() {
            drop(st);
            f();
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn trimmed() {
        let mut st = State { loaded: true, ..Default::default() };
        for i in 0..KEEP + 5 {
            remember(&mut st, &format!("v{i}"), i % 2 == 0);
        }
        assert_eq!(st.known.len(), KEEP);
        assert!(!st.known.contains_key("v0"));
        assert_eq!(st.known.get(&format!("v{}", KEEP + 4)).map(String::as_str), Some("hdr"));
        assert!(!remember(&mut st, &format!("v{}", KEEP + 4), true));
    }
}
