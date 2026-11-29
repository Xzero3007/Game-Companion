//! The TV lists shared with the person's own sync server (`gc-tv-sync`,
//! `crates/tv-sync`), so the phone app and Game Companion see the same
//! YouTube channels and groups, playlists, watched videos and where they
//! stopped, words and channels left out, Twitch favourites and follows.
//!
//! Only the person's server is asked, and only one in the home network or
//! on Tailscale (100.64.0.0/10, fd7a:115c:a1e0::/48, `*.ts.net`): curl with
//! the checked address pinned, no proxy, no redirects, the device key on
//! stdin. The server never asks YouTube or Twitch; Game Companion stays the
//! one that does, as before. Off until a server and key are given.
//!
//! How a sync goes (protocol in `crates/tv-sync`, `docs/notes/tv-sync.md`):
//! the lists are turned into records; each one that differs from the
//! **shadow** (the last version the server told us) is a change, each one
//! in the shadow but gone here a tombstone; one POST sends the changes and
//! brings back everything changed since our last `rev`; what others
//! changed is put into the settings and the library.

use std::collections::{BTreeMap, BTreeSet};
use std::net::IpAddr;
use std::path::PathBuf;
use std::sync::Mutex;
use std::time::Duration;

use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use tv_sync::{kinds, record_id, Answer, Push, Record, PROTOCOL};

use crate::jellyfin::{self, Host, Server};
use crate::library::{self, Library, Playlist, Video, Watched};
use crate::settings::StreamsSettings;
use crate::streams::{self, curl_quote, curl_with, Channel};

/// Twitch's follows are read again at most this often (seconds).
const FOLLOWS_EVERY: u64 = 6 * 3600;

/// Whether an address is Tailscale's (CGNAT range or its IPv6 prefix).
pub fn tailnet_ip(ip: IpAddr) -> bool {
    match ip {
        IpAddr::V4(v) => {
            let o = v.octets();
            o[0] == 100 && (64..128).contains(&o[1])
        }
        IpAddr::V6(v) => {
            let s = v.segments();
            (s[0], s[1], s[2]) == (0xfd7a, 0x115c, 0xa1e0) || v.to_ipv4_mapped().is_some_and(|m| tailnet_ip(IpAddr::V4(m)))
        }
    }
}

/// An address the sync may reach: the home network's or Tailscale's.
pub fn ip_ok(ip: IpAddr) -> bool {
    jellyfin::local_ip(ip) || tailnet_ip(ip)
}

/// A name the sync may reach: a home network's, or a Tailscale name.
pub fn name_ok(name: &str) -> bool {
    let n = name.trim_end_matches('.').to_ascii_lowercase();
    jellyfin::local_name(&n) || (n.ends_with(".ts.net") && jellyfin::local_name(&n.replace(".ts.net", ".local")))
}

const REFUSED: &str = "Only your own server in the home network or on Tailscale works here (192.168.x.x, 10.x.x.x, 100.64-127.x.x, unraid.local, name.tailnet.ts.net).";

/// The sync server's address as typed, checked.
pub fn parse_server(input: &str) -> Result<Server, String> {
    jellyfin::parse_server_in(input, ip_ok, name_ok, REFUSED)
}

fn reach(server: &Server) -> Result<IpAddr, String> {
    match &server.host {
        Host::Ip(ip) if ip_ok(*ip) => Ok(*ip),
        Host::Ip(_) => Err(REFUSED.into()),
        Host::Name(name) => jellyfin::addresses_in(name, server.port_or_default(), ip_ok, name_ok)?
            .into_iter()
            .next()
            .ok_or_else(|| "the server's name has no address in your network".into()),
    }
}

/// The connection to the server: its address and this device's key.
#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Account {
    pub server: String,
    pub key: String,
    /// What the server calls us (from `/v1/me`).
    pub profile: String,
    pub device: String,
    /// Sync by itself: at the start, a while after a change, every few
    /// minutes while the app runs.
    pub auto: bool,
    /// Share the twitch.tv account's follows (read from Twitch).
    pub follows: bool,
}

impl Account {
    /// What QML sees: no key.
    pub fn public(&self) -> Value {
        json!({ "server": self.server, "profile": self.profile, "device": self.device, "auto": self.auto, "follows": self.follows })
    }
}

/// What the last syncs left: the server's counter, the shadow, when.
#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct State {
    pub rev: u64,
    pub shadow: BTreeMap<String, Record>,
    /// Unix seconds of the last good sync, and of the last Twitch follows read.
    pub last: u64,
    pub follows_at: u64,
}

fn config_file(name: &str) -> Option<PathBuf> {
    Some(crate::settings::Settings::path()?.with_file_name(name))
}

fn write_private(path: &PathBuf, text: &str) -> Result<(), String> {
    use std::io::Write;
    use std::os::unix::fs::OpenOptionsExt;
    if let Some(dir) = path.parent() {
        std::fs::create_dir_all(dir).map_err(|e| e.to_string())?;
    }
    let tmp = path.with_extension("json.tmp");
    let _ = std::fs::remove_file(&tmp);
    let mut f = std::fs::OpenOptions::new().write(true).create_new(true).mode(0o600).open(&tmp).map_err(|e| e.to_string())?;
    f.write_all(text.as_bytes()).map_err(|e| e.to_string())?;
    drop(f);
    std::fs::rename(&tmp, path).map_err(|e| e.to_string())
}

/// The kept connection (`tv-sync.json` beside the settings, the user's alone).
pub fn load_account() -> Option<Account> {
    let a: Account = serde_json::from_str(&std::fs::read_to_string(config_file("tv-sync.json")?).ok()?).ok()?;
    (parse_server(&a.server).is_ok() && !a.key.is_empty()).then_some(a)
}

pub fn store_account(a: &Account) -> Result<(), String> {
    write_private(&config_file("tv-sync.json").ok_or("no home folder")?, &serde_json::to_string_pretty(a).map_err(|e| e.to_string())?)
}

/// Forgets the server: the connection and the shadow (the lists stay).
pub fn forget() {
    for name in ["tv-sync.json", "tv-sync-state.json"] {
        if let Some(p) = config_file(name) {
            let _ = std::fs::remove_file(p);
        }
    }
}

pub fn load_state() -> State {
    config_file("tv-sync-state.json").and_then(|p| std::fs::read_to_string(p).ok()).and_then(|t| serde_json::from_str(&t).ok()).unwrap_or_default()
}

fn store_state(s: &State) -> Result<(), String> {
    write_private(&config_file("tv-sync-state.json").ok_or("no home folder")?, &serde_json::to_string(s).map_err(|e| e.to_string())?)
}

/// A device key as typed: 16 to 200 characters of letters, digits, `-_.`.
pub fn key_ok(key: &str) -> bool {
    (16..=200).contains(&key.len()) && key.chars().all(|c| c.is_ascii_alphanumeric() || matches!(c, '-' | '_' | '.'))
}

/// curl's settings for one request: the checked address pinned, no proxy,
/// no redirects, the key in a header.
fn curl_config(server: &Server, ip: IpAddr, key: &str, method: &str, path: &str, body: Option<&str>) -> String {
    let mut c = String::from("fail-with-body\nsilent\nshow-error\nproto = \"=http,https\"\nnoproxy = \"*\"\nconnect-timeout = 5\nmax-time = 60\nmax-filesize = 67108864\n");
    if let Host::Name(name) = &server.host {
        let addr = match ip {
            IpAddr::V6(v) => format!("[{v}]"),
            v4 => v4.to_string(),
        };
        c.push_str(&format!("resolve = {}\n", curl_quote(&format!("{name}:{}:{addr}", server.port_or_default()))));
    }
    c.push_str(&format!("header = {}\n", curl_quote(&format!("Authorization: Bearer {key}"))));
    c.push_str("header = \"Accept: application/json\"\n");
    if method != "GET" {
        c.push_str(&format!("request = {}\n", curl_quote(method)));
    }
    if let Some(b) = body {
        c.push_str("header = \"Content-Type: application/json\"\n");
        c.push_str(&format!("data-binary = {}\n", curl_quote(b)));
    }
    c.push_str(&format!("url = {}\n", curl_quote(&format!("{}{path}", server.base()))));
    c
}

fn call(server_text: &str, key: &str, method: &str, path: &str, body: Option<&str>) -> Result<Value, String> {
    let server = parse_server(server_text)?;
    let ip = reach(&server)?;
    let config = curl_config(&server, ip, key, method, path, body);
    let bytes = curl_with(&["-q"], &config, Duration::from_secs(62)).map_err(|e| friendly(&e))?;
    serde_json::from_slice(&bytes).map_err(|_| "the server's answer is not the TV sync's".to_string())
}

fn friendly(e: &str) -> String {
    if e.contains("error: 401") {
        "The server doesn't know this key (removed? typed wrong?).".into()
    } else if e.contains("error: 409") {
        "The server speaks another sync version: update it.".into()
    } else if e.contains("Couldn't connect") || e.contains("Failed to connect") || e.contains("timed out") || e.contains("Timeout") {
        "The sync server doesn't answer. Is it on, and this PC at home or on Tailscale?".into()
    } else if let Some(code) = e.split("error: ").nth(1) {
        format!("the server answered {}", code.trim())
    } else {
        e.to_string()
    }
}

/// Checks a server and key (`/v1/me`): the account with its names.
pub fn check(server: &str, key: &str) -> Result<Account, String> {
    parse_server(server)?;
    if !key_ok(key.trim()) {
        return Err("That doesn't look like a device key (gc-tv-sync add-device prints it).".into());
    }
    let me = call(server.trim(), key.trim(), "GET", "/v1/me", None)?;
    let name = |k: &str| me.get(k).and_then(Value::as_str).unwrap_or("").to_string();
    if name("profile").is_empty() {
        return Err("That is not a Game Companion TV sync server.".into());
    }
    Ok(Account { server: server.trim().to_string(), key: key.trim().to_string(), profile: name("profile"), device: name("device"), auto: true, follows: true })
}

// ---- the lists as records ----

fn video_data(v: &Video) -> Value {
    serde_json::to_value(v).unwrap_or(Value::Null)
}

/// The record kinds this app keeps itself (a tombstone goes out when one
/// is gone here); others (the phone's own, Twitch's follows) only pass.
const OWN_KINDS: [&str; 8] = [kinds::YT_CHANNEL, kinds::YT_PLAYLIST, kinds::YT_ITEM, kinds::YT_WATCHED, kinds::YT_HIDDEN_CHANNEL, kinds::YT_HIDDEN_WORD, kinds::TW_FAVOURITE, kinds::PREF];
/// The settings this app shares as `pref` records (MN, 2026-11-29: "alles
/// soll synchronisiert werden"). What only fits one device (quality,
/// volume, player, windows) stays on it.
const PREFS: [&str; 9] = ["yt.quick", "yt.hide-shorts", "yt.hide-watched", "yt.hide-indian", "yt.sponsorblock", "yt.languages", "yt.trend-searches", "tw.languages", "tw.hide-reruns"];

/// The Streams settings shared as `pref` records, by name.
fn stream_prefs(s: &StreamsSettings) -> [(&'static str, Value); 8] {
    [
        ("yt.hide-shorts", json!(s.hide_shorts)),
        ("yt.hide-watched", json!(s.hide_watched)),
        ("yt.hide-indian", json!(s.hide_indian)),
        ("yt.sponsorblock", serde_json::to_value(&s.sponsorblock).unwrap_or(Value::Null)),
        ("yt.languages", json!(s.video_languages)),
        ("yt.trend-searches", serde_json::to_value(&s.trend_custom).unwrap_or(Value::Null)),
        ("tw.languages", json!(s.languages)),
        ("tw.hide-reruns", json!(s.hide_reruns)),
    ]
}

/// Everything to share, as records. `updated` is the thing's own time
/// where it has one (0 where not: the sync puts the time of the change).
/// `follows` are Twitch's follows when they were just read.
pub fn local_records(s: &StreamsSettings, freetube: &[Channel], lib: &Library, follows: Option<&[(String, String)]>, shadow: &BTreeMap<String, Record>) -> BTreeMap<String, Record> {
    let mut out = BTreeMap::new();
    let mut put = |kind: &str, key: &str, data: Value, updated: i64| {
        out.insert(record_id(kind, key), Record::new(kind, key, data, updated, ""));
    };
    let mut seen = BTreeSet::new();
    for c in s.channels.iter().chain(if s.freetube_live { freetube } else { &[] }) {
        if streams::valid_channel_id(&c.id) && seen.insert(c.id.clone()) {
            put(kinds::YT_CHANNEL, &c.id, json!({ "name": c.name, "groups": c.groups }), 0);
        }
    }
    for login in &s.favourites {
        put(kinds::TW_FAVOURITE, login, json!({ "name": "" }), 0);
    }
    for c in &s.hidden_channels {
        put(kinds::YT_HIDDEN_CHANNEL, &c.id, json!({ "name": c.name }), 0);
    }
    for w in &s.hidden_words {
        let key = w.trim().to_lowercase();
        if tv_sync::key_ok(&key) {
            put(kinds::YT_HIDDEN_WORD, &key, json!({ "word": w }), 0);
        }
    }
    for p in &lib.playlists {
        let at = p.updated as i64 * 1000;
        put(kinds::YT_PLAYLIST, &p.id, json!({ "name": p.name, "created": p.created, "played": p.played }), at);
        let orders = item_orders(&p.id, &p.videos, shadow);
        for (v, order) in p.videos.iter().zip(orders) {
            put(kinds::YT_ITEM, &format!("{}/{}", p.id, v.id), json!({ "video": video_data(v), "order": order_value(order) }), at);
        }
    }
    if !lib.quick.is_empty() {
        put(kinds::PREF, "yt.quick", json!({ "value": lib.quick }), 0);
    }
    for (name, value) in stream_prefs(s) {
        put(kinds::PREF, name, json!({ "value": value }), 0);
    }
    for w in &lib.history {
        put(kinds::YT_WATCHED, &w.video.id, json!({ "video": video_data(&w.video), "at": w.at, "position": w.position, "length": w.length, "done": w.done }), w.at as i64 * 1000);
    }
    for (login, name) in follows.unwrap_or_default() {
        put(kinds::TW_FOLLOW, login, json!({ "name": name }), 0);
    }
    out
}

/// Each video's `order` in a playlist: the one the server knows where it
/// still fits the list's order here (the most of them that can stay, a
/// longest increasing run), the others between their neighbours, so a
/// moved or added video changes only its own record (the phone sorts by
/// dragging). Numbered afresh when the gaps get too small.
pub fn item_orders(pid: &str, videos: &[Video], shadow: &BTreeMap<String, Record>) -> Vec<f64> {
    let known: Vec<Option<f64>> = videos
        .iter()
        .map(|v| shadow.get(&record_id(kinds::YT_ITEM, &format!("{pid}/{}", v.id))).filter(|r| !r.deleted).and_then(|r| r.data.get("order")?.as_f64()).filter(|o| o.is_finite()))
        .collect();
    // Longest strictly increasing run of known orders (patience sorting).
    let mut tails: Vec<usize> = Vec::new();
    let mut before: Vec<Option<usize>> = vec![None; videos.len()];
    for (i, o) in known.iter().enumerate() {
        let Some(o) = o else { continue };
        let at = tails.partition_point(|&t| known[t].unwrap_or(f64::NAN) < *o);
        before[i] = at.checked_sub(1).map(|a| tails[a]);
        if at == tails.len() {
            tails.push(i);
        } else {
            tails[at] = i;
        }
    }
    let mut keep = vec![false; videos.len()];
    let mut next = tails.last().copied();
    while let Some(i) = next {
        keep[i] = true;
        next = before[i];
    }
    let mut out: Vec<f64> = vec![0.0; videos.len()];
    let mut i = 0;
    let mut prev: Option<f64> = None;
    while i < videos.len() {
        if keep[i] {
            out[i] = known[i].unwrap_or(0.0);
            prev = Some(out[i]);
            i += 1;
            continue;
        }
        // A run of videos to place, up to the next kept one.
        let end = (i..videos.len()).find(|&j| keep[j]).unwrap_or(videos.len());
        let upper = (end < videos.len()).then(|| known[end].unwrap_or(0.0));
        let n = (end - i) as f64;
        let (lo, step) = match (prev, upper) {
            (Some(a), Some(b)) => (a, (b - a) / (n + 1.0)),
            (Some(a), None) => (a, 1.0),
            (None, Some(b)) => (b - n - 1.0, 1.0),
            (None, None) => (-1.0, 1.0),
        };
        for (k, slot) in out[i..end].iter_mut().enumerate() {
            *slot = lo + step * (k as f64 + 1.0);
        }
        prev = Some(out[end - 1]);
        i = end;
    }
    if out.windows(2).any(|w| w[1] - w[0] < 1e-9) {
        return (0..videos.len()).map(|i| i as f64).collect();
    }
    out
}

/// An order as JSON: a whole number without ".0", so the same order
/// written by another device (as 3 or 3.0) gives the same record.
fn order_value(o: f64) -> Value {
    if o.fract() == 0.0 && o.abs() < 9.0e15 {
        json!(o as i64)
    } else {
        json!(o)
    }
}

/// Whether a kind is one this app keeps (so a missing one was deleted here).
fn kept_here(r: &Record, follows_read: bool) -> bool {
    match r.kind.as_str() {
        kinds::PREF => PREFS.contains(&r.key.as_str()),
        kinds::TW_FOLLOW => follows_read,
        k => OWN_KINDS.contains(&k),
    }
}

/// The changes to send: records that differ from the shadow, tombstones for
/// those gone here. A watched video that only fell off the end of a full
/// history is not a deletion.
pub fn changes(local: &BTreeMap<String, Record>, shadow: &BTreeMap<String, Record>, lib: &Library, follows_read: bool, now: i64) -> Vec<Record> {
    let mut out = Vec::new();
    for (id, r) in local {
        let known = shadow.get(id).filter(|o| !o.deleted);
        if known.is_some_and(|o| o.fingerprint() == r.fingerprint()) {
            continue;
        }
        let mut c = r.clone();
        let floor = shadow.get(id).map(|o| o.updated).unwrap_or(0);
        if c.updated <= floor {
            c.updated = now.max(floor + 1);
        }
        out.push(c);
    }
    let full = lib.history.len() >= library::MAX_HISTORY;
    let oldest = lib.history.iter().map(|w| w.at).min().unwrap_or(0) as i64 * 1000;
    for (id, o) in shadow {
        if o.deleted || local.contains_key(id) || !kept_here(o, follows_read) {
            continue;
        }
        if o.kind == kinds::YT_WATCHED && full && o.data.get("at").and_then(Value::as_i64).unwrap_or(0) * 1000 <= oldest {
            continue;
        }
        out.push(Record::gone(&o.kind, &o.key, now.max(o.updated + 1), ""));
    }
    out
}

fn text(d: &Value, k: &str, max: usize) -> String {
    d.get(k).and_then(Value::as_str).unwrap_or("").chars().filter(|c| !c.is_control()).take(max).collect()
}

/// Puts a record others changed into the Streams settings; true if it was one of theirs.
pub fn apply_streams(s: &mut StreamsSettings, r: &Record) -> bool {
    let d = &r.data;
    match r.kind.as_str() {
        kinds::YT_CHANNEL if streams::valid_channel_id(&r.key) => {
            if r.deleted {
                s.channels.retain(|c| c.id != r.key);
            } else {
                let groups: Vec<String> = d.get("groups").and_then(Value::as_array).into_iter().flatten().filter_map(Value::as_str).map(|g| g.chars().take(60).collect()).collect();
                let name = text(d, "name", 100);
                match s.channels.iter_mut().find(|c| c.id == r.key) {
                    Some(c) => {
                        c.name = name;
                        c.groups = groups;
                    }
                    None => s.channels.push(Channel { id: r.key.clone(), name, groups }),
                }
            }
        }
        kinds::TW_FAVOURITE if streams::valid_login(&r.key) => {
            s.favourites.retain(|l| *l != r.key);
            if !r.deleted {
                s.favourites.push(r.key.clone());
            }
        }
        kinds::YT_HIDDEN_CHANNEL if streams::valid_channel_id(&r.key) => {
            s.hidden_channels.retain(|c| c.id != r.key);
            if !r.deleted {
                s.hidden_channels.push(Channel { id: r.key.clone(), name: text(d, "name", 100), groups: Vec::new() });
            }
        }
        kinds::YT_HIDDEN_WORD => {
            s.hidden_words.retain(|w| w.trim().to_lowercase() != r.key);
            if !r.deleted {
                let w = text(d, "word", 100);
                s.hidden_words.push(if w.is_empty() { r.key.clone() } else { w });
            }
        }
        kinds::PREF => return apply_stream_pref(s, &r.key, if r.deleted { None } else { d.get("value") }),
        _ => return false,
    }
    true
}

/// Strings from a JSON list: each cleaned by `f` (None leaves it out), at most `max`.
fn strings(v: &Value, max: usize, f: impl Fn(&str) -> Option<String>) -> Vec<String> {
    let mut out: Vec<String> = Vec::new();
    for x in v.as_array().into_iter().flatten().filter_map(Value::as_str).filter_map(f) {
        if !out.contains(&x) {
            out.push(x);
        }
    }
    out.truncate(max);
    out
}

fn line(t: &str, max: usize) -> String {
    t.trim().chars().filter(|c| !c.is_control()).take(max).collect::<String>().trim().to_string()
}

/// Puts a shared setting into the Streams settings (`None`: deleted, back
/// to the default); true if it is one of the Streams settings. A value of
/// the wrong form changes nothing.
pub fn apply_stream_pref(s: &mut StreamsSettings, name: &str, value: Option<&Value>) -> bool {
    let default = StreamsSettings::default();
    let flag = |v: Option<&Value>, d: bool| v.map_or(Some(d), Value::as_bool);
    match name {
        "yt.hide-shorts" => s.hide_shorts = flag(value, default.hide_shorts).unwrap_or(s.hide_shorts),
        "yt.hide-watched" => s.hide_watched = flag(value, default.hide_watched).unwrap_or(s.hide_watched),
        "yt.hide-indian" => s.hide_indian = flag(value, default.hide_indian).unwrap_or(s.hide_indian),
        "tw.hide-reruns" => s.hide_reruns = flag(value, default.hide_reruns).unwrap_or(s.hide_reruns),
        "yt.sponsorblock" => {
            let Some(v) = value else {
                s.sponsorblock = default.sponsorblock;
                return true;
            };
            let Some(enabled) = v.get("enabled").and_then(Value::as_bool) else { return true };
            let mut taken = default.sponsorblock;
            taken.enabled = enabled;
            for (c, m) in v.get("categories").and_then(Value::as_object).into_iter().flatten() {
                if let Some(m) = m.as_str().filter(|m| matches!(*m, "skip" | "show" | "off")) {
                    if crate::sponsorblock::CATEGORIES.contains(&c.as_str()) {
                        taken.categories.insert(c.clone(), m.to_string());
                    }
                }
            }
            s.sponsorblock = taken;
        }
        "yt.languages" => {
            s.video_languages = match value {
                None => default.video_languages,
                Some(v) if v.is_array() => strings(v, 20, |l| streams::valid_language(l).then(|| l.to_string())),
                Some(_) => return true,
            }
        }
        "tw.languages" => {
            s.languages = match value {
                None => Vec::new(),
                Some(v) if v.is_array() => strings(v, 20, |l| {
                    let l = l.trim().to_ascii_lowercase();
                    ((2..=3).contains(&l.len()) && l.chars().all(|c| c.is_ascii_alphabetic())).then_some(l)
                }),
                Some(_) => return true,
            }
        }
        "yt.trend-searches" => {
            let list = match value {
                None => &Vec::new(),
                Some(v) => match v.as_array() {
                    Some(l) => l,
                    None => return true,
                },
            };
            let mut out: Vec<crate::settings::TrendSearch> = Vec::new();
            for t in list {
                let id = text(t, "id", 12);
                let name = line(&text(t, "name", 100), 40);
                let id_ok = id.strip_prefix("my").is_some_and(|n| !n.is_empty() && n.chars().all(|c| c.is_ascii_digit()));
                if !id_ok || name.is_empty() || out.iter().any(|o| o.id == id) {
                    continue;
                }
                let mut words = strings(t.get("words").unwrap_or(&Value::Null), 6, |w| Some(line(w, 100)).filter(|w| !w.is_empty()));
                if words.is_empty() {
                    words.push(name.clone());
                }
                out.push(crate::settings::TrendSearch { id, name, words });
            }
            out.truncate(50);
            s.trend_custom = out;
        }
        _ => return false,
    }
    if !s.trend_custom.iter().any(|c| c.id == s.trend_section) && s.trend_section.starts_with("my") {
        s.trend_section = "gaming".into();
    }
    true
}

fn video_of(d: &Value) -> Option<Video> {
    Video::from_json(d.get("video")?)
}

/// Puts a record others changed into the library; true if it was one of
/// theirs. A playlist whose videos changed is named in `touched` and built
/// again from the shadow afterwards (`rebuild_playlists`).
pub fn apply_library(lib: &mut Library, r: &Record, touched: &mut BTreeSet<String>) -> bool {
    let d = &r.data;
    match r.kind.as_str() {
        kinds::YT_PLAYLIST => {
            if r.deleted {
                lib.playlists.retain(|p| p.id != r.key);
                if lib.quick == r.key {
                    lib.quick.clear();
                }
                return true;
            }
            let name: String = text(d, "name", 80);
            let n = |k: &str| d.get(k).and_then(Value::as_u64).unwrap_or(0);
            let updated = (r.updated / 1000).max(0) as u64;
            let room = lib.playlists.len() < library::MAX_PLAYLISTS;
            match lib.playlists.iter_mut().find(|p| p.id == r.key) {
                Some(p) => {
                    if !name.is_empty() {
                        p.name = name;
                    }
                    p.created = n("created");
                    p.played = n("played");
                    p.updated = p.updated.max(updated);
                }
                None if room => {
                    lib.playlists.push(Playlist { id: r.key.clone(), name: if name.is_empty() { "Playlist".into() } else { name }, created: n("created"), updated, played: n("played"), videos: Vec::new() });
                    touched.insert(r.key.clone());
                }
                None => {}
            }
        }
        kinds::YT_ITEM => {
            if let Some((pid, _)) = r.key.split_once('/') {
                touched.insert(pid.to_string());
            }
        }
        kinds::YT_WATCHED => {
            lib.history.retain(|w| w.video.id != r.key);
            if !r.deleted {
                let Some(video) = video_of(d).filter(|v| v.id == r.key) else { return true };
                let f = |k: &str| d.get(k).and_then(Value::as_f64).filter(|x| x.is_finite() && *x >= 0.0).unwrap_or(0.0);
                let at = d.get("at").and_then(Value::as_u64).unwrap_or((r.updated / 1000).max(0) as u64);
                let w = Watched { video, at, position: f("position"), length: f("length"), done: d.get("done").and_then(Value::as_bool).unwrap_or(false) };
                let i = lib.history.iter().position(|x| x.at < at).unwrap_or(lib.history.len());
                lib.history.insert(i, w);
                lib.history.truncate(library::MAX_HISTORY);
            }
        }
        kinds::PREF if r.key == "yt.quick" => {
            lib.quick = if r.deleted { String::new() } else { text(d, "value", 40) };
        }
        _ => return false,
    }
    true
}

/// Builds the named playlists' videos again from the shadow's items, in
/// their order.
pub fn rebuild_playlists(lib: &mut Library, touched: &BTreeSet<String>, shadow: &BTreeMap<String, Record>) {
    for pid in touched {
        let Some(p) = lib.playlists.iter_mut().find(|p| p.id == *pid) else { continue };
        let prefix = record_id(kinds::YT_ITEM, &format!("{pid}/"));
        let mut items: Vec<(f64, &str, Video)> = shadow
            .range(prefix.clone()..)
            .take_while(|(k, _)| k.starts_with(&prefix))
            .filter(|(_, r)| !r.deleted)
            .filter_map(|(_, r)| Some((r.data.get("order").and_then(Value::as_f64).unwrap_or(0.0), r.key.as_str(), video_of(&r.data)?)))
            .collect();
        items.sort_by(|a, b| a.0.total_cmp(&b.0).then(a.1.cmp(b.1)));
        p.videos = items.into_iter().map(|(_, _, v)| v).take(library::MAX_IN_PLAYLIST).collect();
    }
}

/// What a sync did.
#[derive(Debug, Clone, Default, PartialEq)]
pub struct Outcome {
    pub sent: usize,
    pub received: usize,
    pub streams_changed: bool,
    pub library_changed: bool,
    pub refused: usize,
}

/// Takes the server's answer into the shadow and returns the records to
/// put into the lists (not the ones just sent and kept as sent).
pub fn take_answer(state: &mut State, sent: &[Record], answer: &Answer) -> Vec<Record> {
    if answer.reset {
        state.shadow.clear();
    }
    let sent: BTreeMap<String, String> = sent.iter().map(|r| (r.id(), r.fingerprint())).collect();
    let mut apply = Vec::new();
    for r in &answer.changes {
        let id = r.id();
        let ours = sent.get(&id).is_some_and(|fp| *fp == r.fingerprint());
        state.shadow.insert(id, r.clone());
        if !ours {
            apply.push(r.clone());
        }
    }
    state.rev = answer.rev;
    apply
}

/// One sync at a time.
static RUNNING: Mutex<()> = Mutex::new(());

/// Twitch's follows as (login, name), if they are to be read now.
fn read_follows(account: &Account, state: &State, now: u64, force: bool) -> Option<Vec<(String, String)>> {
    if !account.follows || (!force && now.saturating_sub(state.follows_at) < FOLLOWS_EVERY) {
        return None;
    }
    let token = streams::twitch_token()?;
    let cards = streams::twitch_followed(&token).ok()?;
    let list: Vec<(String, String)> = cards
        .iter()
        .filter_map(|c| Some((c.get("login")?.as_str()?.to_ascii_lowercase(), c.get("name").and_then(Value::as_str).unwrap_or("").to_string())))
        .filter(|(l, _)| streams::valid_login(l))
        .collect();
    (!list.is_empty()).then_some(list)
}

/// Syncs once: sends what changed here, takes what changed elsewhere.
pub fn sync_now(force_follows: bool) -> Result<Outcome, String> {
    let _one = RUNNING.lock().unwrap_or_else(|e| e.into_inner());
    let account = load_account().ok_or("No sync server set up.")?;
    let mut state = load_state();
    let now_s = library::now();
    let now = now_s as i64 * 1000;
    let follows = read_follows(&account, &state, now_s, force_follows);
    let freetube = if crate::settings::read(|s| s.streams.freetube_live) { streams::freetube().unwrap_or_default() } else { Vec::new() };
    let streams_now = crate::settings::read(|s| s.streams.clone());
    let sent = library::read(|lib| {
        let local = local_records(&streams_now, &freetube, lib, follows.as_deref(), &state.shadow);
        changes(&local, &state.shadow, lib, follows.is_some(), now)
    });
    let body = serde_json::to_string(&Push { protocol: PROTOCOL, since: state.rev, changes: sent.clone() }).map_err(|e| e.to_string())?;
    let answer: Answer = serde_json::from_value(call(&account.server, &account.key, "POST", "/v1/sync", Some(&body))?).map_err(|_| "the server's answer is not the TV sync's".to_string())?;
    let apply = take_answer(&mut state, &sent, &answer);
    let mut out = Outcome { sent: sent.len(), received: apply.len(), refused: answer.refused.len(), ..Default::default() };
    let for_streams: Vec<&Record> = apply.iter().filter(|r| matches!(r.kind.as_str(), kinds::YT_CHANNEL | kinds::TW_FAVOURITE | kinds::YT_HIDDEN_CHANNEL | kinds::YT_HIDDEN_WORD | kinds::PREF)).collect();
    if !for_streams.is_empty() {
        crate::settings::change(|s| {
            for r in &for_streams {
                out.streams_changed |= apply_streams(&mut s.streams, r);
            }
        });
    }
    let for_library: Vec<&Record> = apply.iter().filter(|r| matches!(r.kind.as_str(), kinds::YT_PLAYLIST | kinds::YT_ITEM | kinds::YT_WATCHED | kinds::PREF)).collect();
    if !for_library.is_empty() {
        library::change(|lib| {
            let mut touched = BTreeSet::new();
            for r in &for_library {
                out.library_changed |= apply_library(lib, r, &mut touched);
            }
            rebuild_playlists(lib, &touched, &state.shadow);
        });
    }
    state.last = now_s;
    if follows.is_some() {
        state.follows_at = now_s;
    }
    store_state(&state)?;
    crate::log::write("tv-sync", &format!("sent {}, got {}, refused {}, rev {}", out.sent, out.received, out.refused, state.rev));
    Ok(out)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn video(id: &str) -> Video {
        Video { id: id.into(), title: format!("T {id}"), channel: "C".into(), channel_id: "UCaaaaaaaaaaaaaaaaaaaaaa".into(), duration: 60.0, published: String::new() }
    }

    fn lib_with(videos: &[&str]) -> Library {
        let mut l = Library::default();
        let id = l.create("Watch later");
        for v in videos {
            l.add(&id, video(v));
        }
        l.quick = id;
        l
    }

    #[test]
    fn addresses_home_and_tailscale_only() {
        assert!(parse_server("192.168.1.5:8765").is_ok());
        assert!(parse_server("http://100.101.102.103:8765").is_ok());
        assert!(parse_server("http://unraid.tail1234.ts.net:8765").is_ok());
        assert!(parse_server("http://[fd7a:115c:a1e0::1]:8765").is_ok());
        assert!(parse_server("http://100.128.0.1:8765").is_err());
        assert!(parse_server("https://example.com").is_err());
        assert!(parse_server("8.8.8.8").is_err());
    }

    #[test]
    fn the_key_never_shows_on_the_command_line_and_goes_where_checked() {
        let s = parse_server("http://unraid.local:8765").unwrap();
        let c = curl_config(&s, "192.168.1.5".parse().unwrap(), "k".repeat(64).as_str(), "POST", "/v1/sync", Some("{}"));
        assert!(c.contains("resolve = \"unraid.local:8765:192.168.1.5\""));
        assert!(c.contains("noproxy = \"*\""));
        assert!(!c.contains("location"));
        assert!(c.contains("Authorization: Bearer kkkk"));
    }

    #[test]
    fn first_sync_sends_everything_then_nothing() {
        let s = StreamsSettings { favourites: vec!["someone".into()], channels: vec![Channel { id: "UCaaaaaaaaaaaaaaaaaaaaaa".into(), name: "A".into(), groups: vec!["G".into()] }], freetube_live: false, ..Default::default() };
        let lib = lib_with(&["aaaaaaaaaaa", "bbbbbbbbbbb"]);
        let local = local_records(&s, &[], &lib, None, &BTreeMap::new());
        let c = changes(&local, &BTreeMap::new(), &lib, false, 5000);
        // channel, favourite, playlist, two items, quick pref, 8 Streams prefs
        assert_eq!(c.len(), 14);
        assert!(c.iter().all(|r| r.updated > 0));
        let mut store = tv_sync::Store::default();
        let answer = store.push(&Push { protocol: 1, since: 0, changes: c.clone() }, "pc", 10_000_000_000_000);
        let mut state = State::default();
        let apply = take_answer(&mut state, &c, &answer);
        assert!(apply.is_empty(), "our own changes are not put back");
        assert_eq!(state.rev, 14);
        assert!(changes(&local, &state.shadow, &lib, false, 6000).is_empty());
    }

    #[test]
    fn shared_settings_go_out_and_come_in() {
        let mut s = StreamsSettings { hide_shorts: true, video_languages: vec!["de".into()], ..Default::default() };
        let local = local_records(&s, &[], &Library::default(), None, &BTreeMap::new());
        let get = |k: &str| local.get(&record_id(kinds::PREF, k)).map(|r| r.data["value"].clone());
        assert_eq!(get("yt.hide-shorts"), Some(json!(true)));
        assert_eq!(get("yt.languages"), Some(json!(["de"])));
        assert_eq!(get("yt.sponsorblock").unwrap()["enabled"], json!(false));
        assert!(get("yt.quick").is_none(), "no playlist, no quick pref");

        // What the phone changed.
        let phone = |k: &str, v: Value| Record::new(kinds::PREF, k, json!({ "value": v }), 1, "phone");
        assert!(apply_streams(&mut s, &phone("yt.hide-shorts", json!(false))));
        assert!(!s.hide_shorts);
        apply_streams(&mut s, &phone("yt.sponsorblock", json!({ "enabled": true, "categories": { "intro": "skip", "made-up": "skip", "outro": "loud" } })));
        assert!(s.sponsorblock.enabled);
        assert_eq!(s.sponsorblock.mode("intro"), "skip");
        assert_eq!(s.sponsorblock.mode("sponsor"), "skip", "missing ones keep the default");
        assert_eq!(s.sponsorblock.mode("outro"), "off");
        assert!(!s.sponsorblock.categories.contains_key("made-up"));
        apply_streams(&mut s, &phone("tw.languages", json!(["DE", "en", "en", "toolong", 5])));
        assert_eq!(s.languages, ["de", "en"]);
        apply_streams(&mut s, &phone("yt.languages", json!(["tr", "xx"])));
        assert_eq!(s.video_languages, ["tr"]);
        apply_streams(&mut s, &phone("yt.trend-searches", json!([{ "id": "my1", "name": " Speedruns ", "words": [] }, { "id": "evil", "name": "x" }, { "id": "my2", "name": "Lo-fi", "words": ["lofi", " chill "] }])));
        assert_eq!(s.trend_custom.len(), 2);
        assert_eq!(s.trend_custom[0].name, "Speedruns");
        assert_eq!(s.trend_custom[0].words, ["Speedruns"]);
        assert_eq!(s.trend_custom[1].words, ["lofi", "chill"]);
        // A wrong form changes nothing; one removed there goes back to the default.
        apply_streams(&mut s, &phone("tw.hide-reruns", json!("yes")));
        assert!(!s.hide_reruns);
        s.trend_section = "my2".into();
        apply_streams(&mut s, &Record::gone(kinds::PREF, "yt.trend-searches", 2, "phone"));
        assert!(s.trend_custom.is_empty());
        assert_eq!(s.trend_section, "gaming", "the shown search is gone");
        // The phone's own settings are left alone.
        assert!(!apply_streams(&mut s, &phone("yt.group-order", json!(["A"]))));
        assert!(!apply_streams(&mut s, &phone("yt.quick", json!("p1"))));
    }

    #[test]
    fn removed_here_goes_out_as_a_tombstone_but_trimmed_history_does_not() {
        let mut lib = lib_with(&["aaaaaaaaaaa"]);
        let s = StreamsSettings { freetube_live: false, ..Default::default() };
        lib.record(video("ccccccccccc"), 10.0, 60.0);
        let mut state = State::default();
        let local = local_records(&s, &[], &lib, None, &state.shadow);
        let c = changes(&local, &state.shadow, &lib, false, 1000);
        let mut store = tv_sync::Store::default();
        take_answer(&mut state, &c, &store.push(&Push { protocol: 1, since: 0, changes: c.clone() }, "pc", i64::MAX / 2));
        // The video leaves the playlist: a tombstone for its item.
        let pid = lib.quick.clone();
        lib.remove(&pid, "aaaaaaaaaaa");
        let local = local_records(&s, &[], &lib, None, &state.shadow);
        let c = changes(&local, &state.shadow, &lib, false, i64::MAX / 4);
        let gone: Vec<_> = c.iter().filter(|r| r.deleted).collect();
        assert_eq!(gone.len(), 1);
        assert_eq!(gone[0].key, format!("{pid}/aaaaaaaaaaa"));
        // A full history whose oldest fell off sends no tombstone for it.
        let mut full = lib.clone();
        full.history.clear();
        for i in 0..library::MAX_HISTORY {
            full.history.push(Watched { video: video(&format!("v{i:0>10}")), at: 9_000_000_000 - i as u64, ..Default::default() });
        }
        let local = local_records(&s, &[], &full, None, &state.shadow);
        let c = changes(&local, &state.shadow, &full, false, i64::MAX / 4);
        assert!(!c.iter().any(|r| r.deleted && r.kind == kinds::YT_WATCHED));
    }

    #[test]
    fn what_the_phone_changed_lands_in_the_lists() {
        let mut lib = lib_with(&["aaaaaaaaaaa"]);
        let pid = lib.quick.clone();
        let mut state = State::default();
        let phone = vec![
            Record::new(kinds::YT_ITEM, &format!("{pid}/bbbbbbbbbbb"), json!({ "video": video_data(&video("bbbbbbbbbbb")), "order": -1 }), 1, "phone"),
            Record::new(kinds::YT_ITEM, &format!("{pid}/aaaaaaaaaaa"), json!({ "video": video_data(&video("aaaaaaaaaaa")), "order": 0 }), 1, "phone"),
            Record::new(kinds::YT_WATCHED, "ddddddddddd", json!({ "video": video_data(&video("ddddddddddd")), "at": 100, "position": 42.0, "length": 600.0, "done": false }), 100_000, "phone"),
            Record::new(kinds::YT_CHANNEL, "UCbbbbbbbbbbbbbbbbbbbbbb", json!({ "name": "B", "groups": ["Music"] }), 1, "phone"),
            Record::new(kinds::TW_FAVOURITE, "streamer", json!({ "name": "Streamer" }), 1, "phone"),
            Record::new("phone.own", "x", json!({ "a": 1 }), 1, "phone"),
        ];
        let mut store = tv_sync::Store::default();
        let answer = store.push(&Push { protocol: 1, since: 0, changes: phone }, "phone", 1_000_000);
        let apply = take_answer(&mut state, &[], &answer);
        let mut s = StreamsSettings::default();
        for r in &apply {
            apply_streams(&mut s, r);
        }
        let mut touched = BTreeSet::new();
        for r in &apply {
            apply_library(&mut lib, r, &mut touched);
        }
        rebuild_playlists(&mut lib, &touched, &state.shadow);
        let ids: Vec<&str> = lib.playlist(&pid).unwrap().videos.iter().map(|v| v.id.as_str()).collect();
        assert_eq!(ids, ["bbbbbbbbbbb", "aaaaaaaaaaa"]);
        assert_eq!(lib.resume_at("ddddddddddd"), 42.0);
        assert_eq!(s.channels[0].groups, ["Music"]);
        assert_eq!(s.favourites, ["streamer"]);
        // The phone's own kind stays in the shadow and never comes back as ours.
        let local = local_records(&StreamsSettings { freetube_live: false, ..s }, &[], &lib, None, &state.shadow);
        let c = changes(&local, &state.shadow, &lib, false, 2_000_000);
        assert!(!c.iter().any(|r| r.kind == "phone.own"));
        assert!(!c.iter().any(|r| r.kind == kinds::YT_ITEM), "the phone's orders stay as they are");
    }

    #[test]
    fn a_moved_video_changes_only_its_own_order() {
        let mut shadow = BTreeMap::new();
        let vids: Vec<Video> = ["aaaaaaaaaaa", "bbbbbbbbbbb", "ccccccccccc", "ddddddddddd"].iter().map(|v| video(v)).collect();
        for (i, v) in vids.iter().enumerate() {
            let r = Record::new(kinds::YT_ITEM, &format!("p1/{}", v.id), json!({ "order": i as f64 * 10.0 }), 1, "x");
            shadow.insert(r.id(), r);
        }
        // d moved to the front, a new video e at the end.
        let moved = vec![vids[3].clone(), vids[0].clone(), vids[1].clone(), vids[2].clone(), video("eeeeeeeeeee")];
        let o = item_orders("p1", &moved, &shadow);
        assert_eq!(o, [-1.0, 0.0, 10.0, 20.0, 21.0]);
        // Put between two: the midpoint.
        let between = vec![vids[0].clone(), vids[3].clone(), vids[1].clone(), vids[2].clone()];
        assert_eq!(item_orders("p1", &between, &shadow), [0.0, 5.0, 10.0, 20.0]);
        // Nothing known: 0, 1, 2 …
        assert_eq!(item_orders("p2", &vids, &shadow), [0.0, 1.0, 2.0, 3.0]);
    }

    #[test]
    fn follows_are_replaced_only_when_read() {
        let lib = Library::default();
        let s = StreamsSettings { freetube_live: false, ..Default::default() };
        let mut shadow = BTreeMap::new();
        let old = Record::new(kinds::TW_FOLLOW, "gone", json!({ "name": "Gone" }), 1, "pc");
        shadow.insert(old.id(), old);
        let follows_only = |c: Vec<Record>| c.into_iter().filter(|r| r.kind == kinds::TW_FOLLOW).collect::<Vec<_>>();
        let local = local_records(&s, &[], &lib, None, &BTreeMap::new());
        assert!(follows_only(changes(&local, &shadow, &lib, false, 10)).is_empty());
        let follows = vec![("new".to_string(), "New".to_string())];
        let local = local_records(&s, &[], &lib, Some(&follows), &shadow);
        let c = follows_only(changes(&local, &shadow, &lib, true, 10));
        assert_eq!(c.len(), 2);
        assert!(c.iter().any(|r| r.key == "gone" && r.deleted));
    }

    /// Against a running `gc-tv-sync`: `GC_TV_SYNC_TEST=<server> <pc key>
    /// <phone key>` with `XDG_CONFIG_HOME` a scratch folder (see
    /// docs/notes/tv-sync.md).
    #[test]
    #[ignore]
    fn made_up_round_trip() {
        let v = std::env::var("GC_TV_SYNC_TEST").expect("GC_TV_SYNC_TEST=<server> <pc key> <phone key>");
        let parts: Vec<&str> = v.split_whitespace().collect();
        let (server, pc, phone) = (parts[0], parts[1], parts[2]);
        let mut a = check(server, pc).expect("the server takes the PC's key");
        a.follows = false;
        store_account(&a).unwrap();
        crate::settings::change(|s| {
            s.streams.freetube_live = false;
            s.streams.channels = vec![Channel { id: "UCaaaaaaaaaaaaaaaaaaaaaa".into(), name: "A".into(), groups: vec!["Gaming".into()] }];
        });
        let pid = library::change(|l| {
            let id = l.quick_id();
            l.add(&id, video("aaaaaaaaaaa"));
            id
        });
        let first = sync_now(false).expect("first sync");
        assert!(first.sent >= 4, "{first:?}");
        // The phone puts a video in front and a channel into another group.
        let push = json!({ "protocol": 1, "since": 0, "changes": [
            { "kind": "yt.item", "key": format!("{pid}/bbbbbbbbbbb"), "data": { "order": -1, "video": video_data(&video("bbbbbbbbbbb")) }, "updated": 4_000_000_000_000_i64 },
            { "kind": "yt.channel", "key": "UCaaaaaaaaaaaaaaaaaaaaaa", "data": { "groups": ["Music"], "name": "A" }, "updated": 4_000_000_000_000_i64 }
        ]});
        let answer = call(server, phone, "POST", "/v1/sync", Some(&push.to_string())).expect("phone push");
        assert!(answer["changes"].as_array().unwrap().len() >= 4, "the phone's first sync gets the PC's lists: {answer}");
        let second = sync_now(false).expect("second sync");
        assert_eq!(second.received, 2, "{second:?}");
        assert_eq!(second.sent, 0, "nothing sent back: {second:?}");
        let ids: Vec<String> = library::read(|l| l.playlist(&pid).unwrap().videos.iter().map(|v| v.id.clone()).collect());
        assert_eq!(ids, ["bbbbbbbbbbb", "aaaaaaaaaaa"]);
        assert_eq!(crate::settings::read(|s| s.streams.channels[0].groups.clone()), ["Music"]);
        let third = sync_now(false).expect("third sync");
        assert_eq!((third.sent, third.received), (0, 0), "{third:?}");
    }
}

