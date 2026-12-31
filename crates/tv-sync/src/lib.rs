//! Game Companion's TV sync, protocol 1.
//!
//! The TV plugin's lists (YouTube channels and their groups, playlists and
//! their videos, what was watched and where it stopped, words and channels
//! left out, Twitch favourites and follows) as a flat set of small
//! **records**, one per thing. Every device (Game Companion on the PC, the
//! phone app, later a TV) keeps its own copy and swaps changes with one
//! server that keeps them for all of them. The server never asks YouTube or
//! Twitch anything: it only keeps what the devices hand it.
//!
//! A record is `{kind, key, data, updated, device, deleted, rev}`. The pair
//! `kind` + `key` names it. `updated` (milliseconds since 1970, set by the
//! device that changed it) decides between two changes of the same record:
//! the later one wins, the device name breaks a tie. A removed thing stays
//! as a record with `deleted: true` and no data (a "tombstone"), so other
//! devices learn that it went. `rev` is the server's counter: every
//! accepted change gets the next number, and a device asks for "everything
//! after the number I saw last".
//!
//! The kinds the PC writes are in [`kinds`]; any other kind made of
//! `a-z0-9._-` is kept as it is, so a phone can bring its own.

use std::collections::BTreeMap;

use serde::{Deserialize, Serialize};
use serde_json::Value;
use sha2::{Digest, Sha256};

/// The protocol's number: a device that speaks another one is told so.
pub const PROTOCOL: u32 = 1;

/// A record's data at most this big (bytes of JSON).
pub const MAX_DATA: usize = 32 * 1024;
/// At most this many changes in one push.
pub const MAX_CHANGES: usize = 20_000;
/// At most this many records in one profile.
pub const MAX_RECORDS: usize = 200_000;
/// Tombstones are kept this long, then dropped (a device that has not
/// synced for longer gets the whole set again, `reset`).
pub const TOMBSTONE_DAYS: i64 = 180;

/// The record kinds Game Companion writes (protocol 1).
pub mod kinds {
    /// A YouTube channel subscribed to. Key: its id (`UC…`, 24 characters).
    /// Data: `{"name": "…", "groups": ["Gaming", …]}`.
    pub const YT_CHANNEL: &str = "yt.channel";
    /// A playlist. Key: its id (`p…`). Data: `{"name", "created", "played"}`
    /// (Unix seconds).
    pub const YT_PLAYLIST: &str = "yt.playlist";
    /// A video in a playlist. Key: `<playlist id>/<video id>`. Data:
    /// `{"video": Video, "order": number}`; the list is sorted by `order`.
    pub const YT_ITEM: &str = "yt.item";
    /// A watched video. Key: the video's id. Data: `{"video": Video, "at",
    /// "position", "length", "done"}` (`at` Unix seconds, the others seconds).
    pub const YT_WATCHED: &str = "yt.watched";
    /// A channel whose videos never show. Key: its id. Data: `{"name"}`.
    pub const YT_HIDDEN_CHANNEL: &str = "yt.hidden-channel";
    /// A word whose videos never show. Key: the word in lower case. Data:
    /// `{"word"}` as typed.
    pub const YT_HIDDEN_WORD: &str = "yt.hidden-word";
    /// A Twitch channel kept with the star. Key: its login (lower case).
    /// Data: `{"name"}` (display name, may be empty).
    pub const TW_FAVOURITE: &str = "tw.favourite";
    /// A Twitch channel the twitch.tv account follows, as read from Twitch
    /// by a signed-in device (only read there; the list is replaced as a
    /// whole by that device). Key: login. Data: `{"name"}`.
    pub const TW_FOLLOW: &str = "tw.follow";
    /// A small setting shared by all devices. Key: its name. Data:
    /// `{"value": …}`. Known: `yt.quick` (the playlist the bookmark fills).
    pub const PREF: &str = "pref";
}

/// One thing in the lists.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Record {
    pub kind: String,
    pub key: String,
    /// The thing itself; `null` when deleted.
    #[serde(default)]
    pub data: Value,
    /// When it was changed, milliseconds since 1970 (the changing device's
    /// clock, set back to the server's time if it lies ahead of it).
    pub updated: i64,
    /// The device that changed it last.
    #[serde(default)]
    pub device: String,
    #[serde(default)]
    pub deleted: bool,
    /// The server's number for this version (0 in a push: the server sets it).
    #[serde(default)]
    pub rev: u64,
}

impl Record {
    /// The record's name: `kind` and `key`.
    pub fn id(&self) -> String {
        record_id(&self.kind, &self.key)
    }

    /// A record of a thing that is there.
    pub fn new(kind: &str, key: &str, data: Value, updated: i64, device: &str) -> Record {
        Record { kind: kind.into(), key: key.into(), data, updated, device: device.into(), deleted: false, rev: 0 }
    }

    /// A tombstone: the thing went.
    pub fn gone(kind: &str, key: &str, updated: i64, device: &str) -> Record {
        Record { kind: kind.into(), key: key.into(), data: Value::Null, updated, device: device.into(), deleted: true, rev: 0 }
    }

    /// Whether this change beats `other` (the same record): later wins,
    /// then the device name, then a tombstone over data, then the content's
    /// text, so every device and the server agree on one winner.
    pub fn beats(&self, other: &Record) -> bool {
        (self.updated, &self.device, self.deleted, self.fingerprint())
            > (other.updated, &other.device, other.deleted, other.fingerprint())
    }

    /// A short fingerprint of what the record holds (not when or by whom):
    /// a device compares it to see whether its own copy changed.
    pub fn fingerprint(&self) -> String {
        content_fingerprint(self.deleted, &self.data)
    }
}

/// A record's name from its kind and key.
pub fn record_id(kind: &str, key: &str) -> String {
    format!("{kind}\u{1f}{key}")
}

/// A fingerprint of a record's content.
pub fn content_fingerprint(deleted: bool, data: &Value) -> String {
    let mut h = Sha256::new();
    h.update(if deleted { b"-" } else { b"+" });
    let mut text = String::new();
    canonical(data, &mut text);
    h.update(text.as_bytes());
    h.finalize().iter().take(12).map(|b| format!("{b:02x}")).collect()
}

/// JSON written one way whatever wrote it: object keys sorted, whole
/// numbers without ".0" (3 and 3.0 are the same), so two devices'
/// copies of the same content give the same fingerprint.
fn canonical(v: &Value, out: &mut String) {
    match v {
        Value::Object(m) => {
            let mut keys: Vec<&String> = m.keys().collect();
            keys.sort();
            out.push('{');
            for (i, k) in keys.into_iter().enumerate() {
                if i > 0 {
                    out.push(',');
                }
                out.push_str(&Value::String(k.clone()).to_string());
                out.push(':');
                canonical(&m[k], out);
            }
            out.push('}');
        }
        Value::Array(a) => {
            out.push('[');
            for (i, x) in a.iter().enumerate() {
                if i > 0 {
                    out.push(',');
                }
                canonical(x, out);
            }
            out.push(']');
        }
        Value::Number(n) => match n.as_f64() {
            Some(f) if n.is_f64() && f.fract() == 0.0 && f.abs() < 9.0e15 => out.push_str(&(f as i64).to_string()),
            _ => out.push_str(&n.to_string()),
        },
        other => out.push_str(&other.to_string()),
    }
}

/// Whether a kind is well formed: 1 to 40 of `a-z 0-9 . _ -`.
pub fn kind_ok(kind: &str) -> bool {
    (1..=40).contains(&kind.len()) && kind.bytes().all(|b| b.is_ascii_lowercase() || b.is_ascii_digit() || matches!(b, b'.' | b'_' | b'-'))
}

/// Whether a key is well formed: 1 to 300 bytes, no control characters.
pub fn key_ok(key: &str) -> bool {
    (1..=300).contains(&key.len()) && !key.chars().any(char::is_control)
}

/// Whether a device name is well formed: 1 to 64 of letters, digits, `.-_ `.
pub fn device_ok(name: &str) -> bool {
    (1..=64).contains(&name.len()) && name.chars().all(|c| c.is_alphanumeric() || matches!(c, '.' | '-' | '_' | ' '))
}

/// Whether a profile name is well formed: 1 to 40 of `a-z 0-9 _ -`.
pub fn profile_ok(name: &str) -> bool {
    (1..=40).contains(&name.len()) && name.bytes().all(|b| b.is_ascii_lowercase() || b.is_ascii_digit() || matches!(b, b'_' | b'-'))
}

/// A push from a device: the changes it made since it last synced, and
/// the last `rev` it saw.
#[derive(Debug, Clone, Default, Serialize, Deserialize)]
pub struct Push {
    #[serde(default)]
    pub protocol: u32,
    #[serde(default)]
    pub since: u64,
    #[serde(default)]
    pub changes: Vec<Record>,
}

/// The server's answer to a push or a pull.
#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
pub struct Answer {
    pub protocol: u32,
    /// The server's counter now: ask with it next time.
    pub rev: u64,
    /// Every record changed after `since` (the device's own accepted
    /// changes too, with their new `rev`), oldest first.
    pub changes: Vec<Record>,
    /// `since` was older than what the server still knows (tombstones were
    /// dropped): `changes` is the whole set, and records the device has
    /// but the set lacks are not on the server.
    #[serde(default)]
    pub reset: bool,
    /// Pushed changes that lost against a later version on the server
    /// (`kind`, `key`); the winner is in `changes`.
    #[serde(default)]
    pub refused: Vec<[String; 2]>,
    /// Pushed changes that were not taken at all, with why.
    #[serde(default)]
    pub rejected: Vec<Rejected>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Rejected {
    pub kind: String,
    pub key: String,
    pub why: String,
}

/// One profile's records on the server.
#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
pub struct Store {
    /// The last number given out.
    pub rev: u64,
    /// The highest `rev` of a record dropped (tombstones past their time):
    /// a device that asks with less missed it and gets the whole set.
    #[serde(default)]
    pub floor: u64,
    /// By [`record_id`].
    pub records: BTreeMap<String, Record>,
}

impl Store {
    /// Takes a device's push: each change that beats the server's version
    /// is kept with the next `rev`. `device` is the name the server knows
    /// the sender by (it replaces whatever the change says). `now` is the
    /// server's time in milliseconds.
    pub fn push(&mut self, push: &Push, device: &str, now: i64) -> Answer {
        let mut refused = Vec::new();
        let mut rejected = Vec::new();
        for change in push.changes.iter().take(MAX_CHANGES) {
            if let Err(why) = check(change) {
                rejected.push(Rejected { kind: change.kind.clone(), key: change.key.clone(), why });
                continue;
            }
            let mut c = change.clone();
            c.device = device.to_string();
            c.updated = c.updated.clamp(0, now);
            if c.deleted {
                c.data = Value::Null;
            }
            let id = c.id();
            match self.records.get(&id) {
                Some(old) if !c.beats(old) => {
                    if old.fingerprint() != c.fingerprint() {
                        refused.push([c.kind.clone(), c.key.clone()]);
                    }
                    continue;
                }
                None if self.records.len() >= MAX_RECORDS => {
                    rejected.push(Rejected { kind: c.kind.clone(), key: c.key.clone(), why: "the profile is full".into() });
                    continue;
                }
                _ => {}
            }
            self.rev += 1;
            c.rev = self.rev;
            self.records.insert(id, c);
        }
        for over in push.changes.iter().skip(MAX_CHANGES) {
            rejected.push(Rejected { kind: over.kind.clone(), key: over.key.clone(), why: "too many changes at once".into() });
        }
        let mut answer = self.pull(push.since);
        answer.refused = refused;
        answer.rejected = rejected;
        answer
    }

    /// Everything changed after `since`, oldest first. `since` 0 (a first
    /// sync) gets the whole set without tombstones; so does a `since` under
    /// the floor or past the counter, with `reset`.
    pub fn pull(&self, since: u64) -> Answer {
        let reset = since > 0 && (since < self.floor || since > self.rev);
        let from = if reset { 0 } else { since };
        let mut changes: Vec<Record> = self.records.values().filter(|r| r.rev > from).cloned().collect();
        // A first sync (0) or a reset gets the whole set, without tombstones.
        if from == 0 {
            changes.retain(|r| !r.deleted);
        }
        changes.sort_by_key(|r| r.rev);
        Answer { protocol: PROTOCOL, rev: self.rev, changes, reset, refused: Vec::new(), rejected: Vec::new() }
    }

    /// Drops tombstones older than [`TOMBSTONE_DAYS`]; the floor rises to
    /// the highest `rev` dropped. Says how many went.
    pub fn purge(&mut self, now: i64) -> usize {
        let limit = now - TOMBSTONE_DAYS * 24 * 3600 * 1000;
        let old: Vec<(String, u64)> = self.records.iter().filter(|(_, r)| r.deleted && r.updated < limit).map(|(k, r)| (k.clone(), r.rev)).collect();
        for (k, rev) in &old {
            self.records.remove(k);
            self.floor = self.floor.max(*rev);
        }
        old.len()
    }

    /// How many records there are, and how many of them are tombstones.
    pub fn counts(&self) -> (usize, usize) {
        (self.records.len(), self.records.values().filter(|r| r.deleted).count())
    }
}

/// Whether a pushed change can be kept.
pub fn check(r: &Record) -> Result<(), String> {
    if !kind_ok(&r.kind) {
        return Err("kind: 1 to 40 of a-z 0-9 . _ -".into());
    }
    if !key_ok(&r.key) {
        return Err("key: 1 to 300 bytes, no control characters".into());
    }
    if !r.deleted && !r.data.is_object() {
        return Err("data must be an object".into());
    }
    if r.data.to_string().len() > MAX_DATA {
        return Err(format!("data over {MAX_DATA} bytes"));
    }
    Ok(())
}

/// A device's key as the server keeps it: its SHA-256, hex.
pub fn key_hash(token: &str) -> String {
    Sha256::digest(token.as_bytes()).iter().map(|b| format!("{b:02x}")).collect()
}

/// HMAC-SHA256 (RFC 2104), hex.
fn hmac_sha256(key: &[u8], msg: &[u8]) -> String {
    let mut k = [0u8; 64];
    if key.len() > 64 {
        k[..32].copy_from_slice(&Sha256::digest(key));
    } else {
        k[..key.len()].copy_from_slice(key);
    }
    let pad = |x: u8| k.iter().map(|b| b ^ x).collect::<Vec<u8>>();
    let inner = Sha256::new().chain_update(pad(0x36)).chain_update(msg).finalize();
    let outer = Sha256::new().chain_update(pad(0x5c)).chain_update(inner).finalize();
    outer.iter().map(|b| format!("{b:02x}")).collect()
}

/// A hello's nonce: 32 to 128 lowercase hex characters (fresh on the phone each time).
pub fn nonce_ok(n: &str) -> bool {
    (32..=128).contains(&n.len()) && n.bytes().all(|b| b.is_ascii_digit() || (b'a'..=b'f').contains(&b))
}

/**
 * The home check's proof (`GET /v1/hello?n=<nonce>`): HMAC-SHA256 keyed with the device key's
 * SHA-256 (hex, as the server keeps it) over "gc-tv-sync hello 1|<nonce>". Only this server and
 * the device holding the key can make it; the nonce is new each time, so an answer can't be
 * kept and played back. The phone sends nothing else: no key, no name.
 */
pub fn hello_proof(key_sha256: &str, nonce: &str) -> String {
    hmac_sha256(key_sha256.as_bytes(), format!("gc-tv-sync hello 1|{nonce}").as_bytes())
}

/**
 * An update key's proof for one request (0.3.1): HMAC-SHA256 keyed like `hello_proof` over
 * "gc-tv-sync update 1|<challenge>|<nonce>|<path>". The challenge is the server's, good once,
 * the nonce the phone's, so its answer can't be an old one either. What someone reads along in the Wi-Fi is of no use to them, and the key itself is never sent.
 */
pub fn update_proof(key_sha256: &str, challenge: &str, nonce: &str, path: &str) -> String {
    hmac_sha256(key_sha256.as_bytes(), format!("gc-tv-sync update 1|{challenge}|{nonce}|{path}").as_bytes())
}

/// The server's proof for its list of updates, so nobody in between can change it: over
/// "gc-tv-sync answer 1|<challenge>|<nonce>|<SHA-256 of the body, hex>".
pub fn answer_proof(key_sha256: &str, challenge: &str, nonce: &str, body: &[u8]) -> String {
    let sha: String = Sha256::digest(body).iter().map(|b| format!("{b:02x}")).collect();
    hmac_sha256(key_sha256.as_bytes(), format!("gc-tv-sync answer 1|{challenge}|{nonce}|{sha}").as_bytes())
}

/// Two strings compared in time that does not depend on where they differ.
pub fn same(a: &str, b: &str) -> bool {
    let (a, b) = (a.as_bytes(), b.as_bytes());
    if a.len() != b.len() {
        return false;
    }
    a.iter().zip(b).fold(0u8, |acc, (x, y)| acc | (x ^ y)) == 0
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn hmac_matches_rfc4231() {
        // RFC 4231, test case 2.
        assert_eq!(
            hmac_sha256(b"Jefe", b"what do ya want for nothing?"),
            "5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843"
        );
    }

    #[test]
    fn update_proofs_match_the_phone() {
        // The same values stand in the hub's own test (TuerTest).
        let (k, c, n) = (key_hash("k"), "ab".repeat(32), "cd".repeat(16));
        assert_eq!(update_proof(&k, &c, &n, "/v1/apps"), "fc776a42ecc6daa54d3a0dfa408898b8d08fa132dc265b9d9db27b85ec13cbef");
        assert_eq!(answer_proof(&k, &c, &n, b"{}"), "7bfb322e6dcbf3a3fe251bf1d7f92b9fb7c3595b0a546e8f9618ee33e98f73c0");
        assert_ne!(update_proof(&k, &c, &n, "/v1/apps"), hello_proof(&k, &c));
    }

    #[test]
    fn hello_proof_is_fixed_for_a_key_and_nonce() {
        let n = "00112233445566778899aabbccddeeff";
        assert!(nonce_ok(n));
        assert!(!nonce_ok("short"));
        assert!(!nonce_ok(&"G".repeat(40)));
        let p = hello_proof(&key_hash("k"), n);
        assert_eq!(p, hello_proof(&key_hash("k"), n));
        assert_ne!(p, hello_proof(&key_hash("other"), n));
        assert_ne!(p, hello_proof(&key_hash("k"), &"0".repeat(32)));
        // The phone app's HomeCheckTest expects the same value.
        assert_eq!(p, "1647b753ed65bf5d51c681a752fac6c118bff3e71f9b6e54da5bdbd506b405c1");
    }

    fn push(changes: Vec<Record>, since: u64) -> Push {
        Push { protocol: PROTOCOL, since, changes }
    }

    #[test]
    fn later_change_wins_and_rev_counts_up() {
        let mut s = Store::default();
        let a = s.push(&push(vec![Record::new(kinds::YT_CHANNEL, "UCaaaaaaaaaaaaaaaaaaaaaa", json!({"name": "A", "groups": []}), 1000, "x")], 0), "pc", 5000);
        assert_eq!(a.rev, 1);
        assert_eq!(a.changes.len(), 1);
        assert_eq!(a.changes[0].device, "pc");
        // An older change from the phone loses.
        let b = s.push(&push(vec![Record::new(kinds::YT_CHANNEL, "UCaaaaaaaaaaaaaaaaaaaaaa", json!({"name": "A", "groups": ["Old"]}), 900, "x")], 1), "phone", 5000);
        assert_eq!(b.rev, 1);
        assert!(b.changes.is_empty());
        assert_eq!(b.refused, vec![[kinds::YT_CHANNEL.to_string(), "UCaaaaaaaaaaaaaaaaaaaaaa".to_string()]]);
        // A later one wins.
        let c = s.push(&push(vec![Record::new(kinds::YT_CHANNEL, "UCaaaaaaaaaaaaaaaaaaaaaa", json!({"name": "A", "groups": ["New"]}), 2000, "x")], 1), "phone", 5000);
        assert_eq!(c.rev, 2);
        assert_eq!(c.changes[0].data["groups"][0], "New");
        // The PC asks with its last rev and gets the phone's change.
        let d = s.pull(1);
        assert_eq!(d.changes.len(), 1);
        assert_eq!(d.changes[0].device, "phone");
    }

    #[test]
    fn fingerprints_ignore_key_order_and_number_form() {
        let a: Value = serde_json::from_str(r#"{"b": 3, "a": {"y": 1.0, "x": [2.5, 4]}}"#).unwrap();
        let b: Value = serde_json::from_str(r#"{"a": {"x": [2.5, 4.0], "y": 1}, "b": 3.0}"#).unwrap();
        assert_eq!(content_fingerprint(false, &a), content_fingerprint(false, &b));
        assert_ne!(content_fingerprint(false, &a), content_fingerprint(true, &a));
    }

    #[test]
    fn ties_are_decided_the_same_everywhere() {
        let a = Record::new("pref", "k", json!({"value": 1}), 10, "a");
        let b = Record::new("pref", "k", json!({"value": 2}), 10, "b");
        assert!(b.beats(&a));
        assert!(!a.beats(&b));
        assert!(!a.beats(&a));
    }

    #[test]
    fn times_from_the_future_are_set_back() {
        let mut s = Store::default();
        let a = s.push(&push(vec![Record::new("pref", "k", json!({"value": 1}), 10_000_000, "x")], 0), "pc", 1000);
        assert_eq!(a.changes[0].updated, 1000);
    }

    #[test]
    fn tombstones_go_out_and_are_purged_with_a_floor() {
        let day = 24 * 3600 * 1000;
        let mut s = Store::default();
        s.push(&push(vec![Record::new("pref", "a", json!({"value": 1}), day, "x"), Record::new("pref", "b", json!({"value": 1}), day, "x")], 0), "pc", day);
        let gone = s.push(&push(vec![Record::gone("pref", "a", 2 * day, "x")], 2), "pc", 2 * day);
        assert!(gone.changes[0].deleted);
        assert_eq!(gone.changes[0].data, Value::Null);
        assert_eq!(s.purge(3 * day), 0);
        assert_eq!(s.purge((3 + TOMBSTONE_DAYS) * day), 1);
        assert_eq!(s.floor, 3);
        // A device that saw rev 1 must start again.
        let p = s.pull(1);
        assert!(p.reset);
        assert_eq!(p.changes.len(), 1);
        assert_eq!(p.changes[0].key, "b");
        assert!(!s.pull(3).reset);
    }

    #[test]
    fn bad_changes_are_rejected_with_why() {
        let mut s = Store::default();
        let mut big = serde_json::Map::new();
        big.insert("x".into(), json!("y".repeat(MAX_DATA)));
        let a = s.push(
            &push(
                vec![
                    Record::new("Bad Kind", "k", json!({}), 1, "x"),
                    Record::new("pref", "", json!({}), 1, "x"),
                    Record::new("pref", "k", json!([1]), 1, "x"),
                    Record::new("pref", "big", Value::Object(big), 1, "x"),
                    Record::new("phone.own-kind", "k", json!({"a": 1}), 1, "x"),
                ],
                0,
            ),
            "pc",
            10,
        );
        assert_eq!(a.rejected.len(), 4);
        assert_eq!(a.changes.len(), 1, "an unknown but well formed kind is kept");
    }

    #[test]
    fn a_first_sync_gets_everything_without_tombstones() {
        let mut s = Store::default();
        s.push(&push(vec![Record::new("pref", "a", json!({"value": 1}), 1, "x"), Record::new("pref", "b", json!({"value": 1}), 1, "x")], 0), "pc", 10);
        s.push(&push(vec![Record::gone("pref", "a", 5, "x")], 2), "pc", 10);
        let p = s.pull(0);
        assert!(!p.reset);
        assert_eq!(p.changes.len(), 1);
        assert_eq!(p.changes[0].key, "b");
        // A first push with changes is taken, then the whole set comes back.
        let q = s.push(&push(vec![Record::new("pref", "c", json!({"value": 1}), 6, "x")], 0), "phone", 10);
        assert_eq!(q.changes.iter().map(|r| r.key.as_str()).collect::<Vec<_>>(), ["b", "c"]);
    }

    #[test]
    fn a_device_ahead_of_the_server_starts_again() {
        let s = Store::default();
        assert!(s.pull(7).reset);
    }

    #[test]
    fn names_are_checked() {
        assert!(profile_ok("mn"));
        assert!(!profile_ok("../x"));
        assert!(device_ok("Pixel 8"));
        assert!(!device_ok("a/b"));
        assert!(same(&key_hash("t"), &key_hash("t")));
        assert!(!same("ab", "abc"));
    }
}
