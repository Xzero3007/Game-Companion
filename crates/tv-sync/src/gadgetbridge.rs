//! Health data from MN's own Gadgetbridge (Android-Handy-APP-Hub
//! `docs/gadgetbridge-handover.md`): the phone sends its whole database
//! (SQLite) with `PUT /v1/gadgetbridge/db`; the server keeps it as
//! `gadgetbridge/<profile>/<device>.db` and the 6 states before it as
//! `<device>-<UTC time>.db`, so 7 in all. Nothing here reads the data: the
//! analysis on Unraid comes later and reads this folder.

use std::fs;
use std::io::{Read, Write};
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::Mutex;
use std::time::UNIX_EPOCH;

use serde_json::{json, Value};
use sha2::{Digest, Sha256};

/// A database at most this big (1 GB).
pub const MAX_DB: u64 = 1024 * 1024 * 1024;
/// States kept per device: the newest and the ones before it.
pub const KEEP: usize = 7;
/// Every SQLite file starts so.
const SQLITE_MAGIC: &[u8; 16] = b"SQLite format 3\0";

/// One rotation at a time (two uploads of one device could cross).
static ROTATE: Mutex<()> = Mutex::new(());
static PART: AtomicU64 = AtomicU64::new(0);

pub fn folder(dir: &Path, profile: &str) -> PathBuf {
    dir.join("gadgetbridge").join(profile)
}

/// Whether a header value is a SHA-256 in hex.
pub fn sha_ok(s: &str) -> bool {
    s.len() == 64 && s.bytes().all(|b| b.is_ascii_hexdigit())
}

/// Unix seconds as `YYYY-MM-DD-HHMMSS` (UTC).
pub fn stamp(secs: u64) -> String {
    let days = (secs / 86400) as i64;
    let rest = secs % 86400;
    // Howard Hinnant's civil_from_days.
    let z = days + 719_468;
    let era = z.div_euclid(146_097);
    let doe = z - era * 146_097;
    let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146_096) / 365;
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    let mp = (5 * doy + 2) / 153;
    let d = doy - (153 * mp + 2) / 5 + 1;
    let m = if mp < 10 { mp + 3 } else { mp - 9 };
    let y = yoe + era * 400 + i64::from(m <= 2);
    format!("{y:04}-{m:02}-{d:02}-{:02}{:02}{:02}", rest / 3600, rest % 3600 / 60, rest % 60)
}

/// Whether `name` is one of `device`'s older states (`<device>-<stamp>.db`).
fn older_of(name: &str, device: &str) -> bool {
    let Some(s) = name.strip_prefix(device).and_then(|r| r.strip_prefix('-')).and_then(|r| r.strip_suffix(".db")) else { return false };
    s.len() == 17 && s.bytes().enumerate().all(|(i, b)| if matches!(i, 4 | 7 | 10) { b == b'-' } else { b.is_ascii_digit() })
}

fn modified(path: &Path) -> u64 {
    fs::metadata(path).and_then(|m| m.modified()).ok().and_then(|t| t.duration_since(UNIX_EPOCH).ok()).map(|d| d.as_secs()).unwrap_or(0)
}

/// Passes bytes on and keeps count of their hash.
struct Hashing<'a> {
    from: &'a mut dyn Read,
    hash: Sha256,
}

impl Read for Hashing<'_> {
    fn read(&mut self, buf: &mut [u8]) -> std::io::Result<usize> {
        let n = self.from.read(buf)?;
        self.hash.update(&buf[..n]);
        Ok(n)
    }
}

fn hash_fits(hash: Sha256, sha256: &str) -> Result<(), (u16, String)> {
    let got: String = hash.finalize().iter().map(|b| format!("{b:02x}")).collect();
    if got.eq_ignore_ascii_case(sha256) {
        Ok(())
    } else {
        Err((400, "the SHA-256 does not match (upload broken?)".into()))
    }
}

/// Takes one upload: reads at most `MAX_DB` bytes, checks the hash and that
/// it is SQLite, then puts it in place and moves the one before aside.
/// An error is (HTTP status, why).
pub fn receive(dir: &Path, profile: &str, device: &str, body: &mut dyn Read, sha256: &str, now: u64) -> Result<u64, (u16, String)> {
    if !sha_ok(sha256) {
        return Err((400, "X-Content-SHA256 (hex) is missing".into()));
    }
    let mut body = Hashing { from: body, hash: Sha256::new() };
    keep(dir, profile, device, now, &mut body, |b| hash_fits(std::mem::take(&mut b.hash), sha256))
}

/// The same for a sealed package (seal.rs): `sha256` is the package's, and it
/// is kept only when all of it opened with this server's key.
pub fn receive_sealed(dir: &Path, profile: &str, device: &str, body: &mut dyn Read, sha256: &str, now: u64) -> Result<u64, (u16, String)> {
    if !sha_ok(sha256) {
        return Err((400, "X-Content-SHA256 (hex) is missing".into()));
    }
    let key = crate::seal::own_key(dir).map_err(|e| (500, format!("no key to open it with: {e}")))?;
    let mut open = crate::seal::Opener::new(&key, Hashing { from: body, hash: Sha256::new() }).map_err(|e| (400, e.to_string()))?;
    // When the opener is at its end, it has read the package to its end.
    keep(dir, profile, device, now, &mut open, |o| hash_fits(std::mem::take(&mut o.from.hash), sha256))
}

/// Writes what `body` gives beside the kept states, asks `check`, then puts it in place.
fn keep<R: Read>(dir: &Path, profile: &str, device: &str, now: u64, body: &mut R, check: impl FnOnce(&mut R) -> Result<(), (u16, String)>) -> Result<u64, (u16, String)> {
    use std::os::unix::fs::OpenOptionsExt;
    let folder = folder(dir, profile);
    fs::create_dir_all(&folder).map_err(|e| (500, format!("could not make the folder: {e}")))?;
    let part = folder.join(format!(".upload-{}-{}.part", std::process::id(), PART.fetch_add(1, Ordering::SeqCst)));
    let result = (|| {
        let mut f = fs::OpenOptions::new().write(true).create_new(true).mode(0o600).open(&part).map_err(|e| (500, format!("could not write: {e}")))?;
        let mut buf = vec![0u8; 256 * 1024];
        let mut size = 0u64;
        let mut head = Vec::with_capacity(16);
        loop {
            let n = body.read(&mut buf).map_err(|e| (400, format!("the upload broke off: {e}")))?;
            if n == 0 {
                break;
            }
            size += n as u64;
            if size > MAX_DB {
                return Err((413, "the database is over 1 GB".into()));
            }
            if head.len() < 16 {
                head.extend_from_slice(&buf[..n.min(16 - head.len())]);
            }
            f.write_all(&buf[..n]).map_err(|e| (500, format!("could not write: {e}")))?;
        }
        if size == 0 {
            return Err((400, "the upload is empty".into()));
        }
        check(body)?;
        if head.as_slice() != SQLITE_MAGIC {
            return Err((400, "this is not an SQLite database".into()));
        }
        f.sync_all().map_err(|e| (500, format!("could not write: {e}")))?;
        Ok(size)
    })();
    let size = match result {
        Ok(s) => s,
        Err(e) => {
            let _ = fs::remove_file(&part);
            return Err(e);
        }
    };
    let _lock = ROTATE.lock().unwrap_or_else(|e| e.into_inner());
    let current = folder.join(format!("{device}.db"));
    if current.is_file() {
        let mut older = folder.join(format!("{device}-{}.db", stamp(modified(&current))));
        if older.exists() {
            older = folder.join(format!("{device}-{}.db", stamp(now)));
        }
        if !older.exists() {
            let _ = fs::rename(&current, &older);
        }
    }
    if let Err(e) = fs::rename(&part, &current) {
        let _ = fs::remove_file(&part);
        return Err((500, format!("could not keep the database: {e}")));
    }
    prune(&folder, device);
    Ok(size)
}

/// Deletes all but the newest `KEEP - 1` older states of a device.
fn prune(folder: &Path, device: &str) {
    let mut older: Vec<String> = fs::read_dir(folder)
        .into_iter()
        .flatten()
        .flatten()
        .filter_map(|e| e.file_name().into_string().ok())
        .filter(|n| older_of(n, device))
        .collect();
    // The stamp sorts by time.
    older.sort();
    let extra = older.len().saturating_sub(KEEP - 1);
    for n in &older[..extra] {
        let _ = fs::remove_file(folder.join(n));
    }
}

/// The admin page's view: per profile and device the newest state's time
/// and size, and how many states are kept.
pub fn overview(dir: &Path) -> Value {
    let mut list = Vec::new();
    let root = dir.join("gadgetbridge");
    let mut profiles: Vec<String> = fs::read_dir(&root).into_iter().flatten().flatten().filter(|e| e.path().is_dir()).filter_map(|e| e.file_name().into_string().ok()).collect();
    profiles.sort();
    for p in profiles {
        let folder = root.join(&p);
        let names: Vec<String> = fs::read_dir(&folder).into_iter().flatten().flatten().filter_map(|e| e.file_name().into_string().ok()).collect();
        let mut devices: Vec<&String> = names.iter().filter(|n| n.ends_with(".db") && !names.iter().any(|m| m != *n && m.ends_with(".db") && older_of(n, m.trim_end_matches(".db")))).collect();
        devices.sort();
        for n in devices {
            let device = n.trim_end_matches(".db");
            let path = folder.join(n);
            let size = fs::metadata(&path).map(|m| m.len()).unwrap_or(0);
            let kept = 1 + names.iter().filter(|m| older_of(m, device)).count();
            list.push(json!({ "profile": p, "device": device, "time": modified(&path), "size": size, "kept": kept }));
        }
    }
    json!({ "devices": list })
}

#[cfg(test)]
mod tests {
    use super::*;

    fn db(n: u8) -> Vec<u8> {
        let mut b = SQLITE_MAGIC.to_vec();
        b.extend(std::iter::repeat_n(n, 100));
        b
    }

    fn hex(b: &[u8]) -> String {
        Sha256::digest(b).iter().map(|x| format!("{x:02x}")).collect()
    }

    #[test]
    fn stamps() {
        assert_eq!(stamp(0), "1970-01-01-000000");
        assert_eq!(stamp(1_796_734_861), "2026-12-08-130101");
        assert_eq!(stamp(951_782_400), "2000-02-29-000000");
        assert!(older_of("Pixel 8-2026-12-08-150101.db", "Pixel 8"));
        assert!(!older_of("Pixel 8.db", "Pixel 8"));
        assert!(!older_of("Pixel 8-2026-12-08.db", "Pixel 8"));
        assert!(!older_of("Pixel-2026-12-08-150101.db", "Pixel 8"));
    }

    #[test]
    fn keeps_seven_states_and_checks_uploads() {
        let dir = std::env::temp_dir().join(format!("gc-tv-sync-gb-{}", std::process::id()));
        let _ = fs::remove_dir_all(&dir);
        let f = folder(&dir, "mn");
        // Wrong hash, not SQLite, empty, no hash: nothing kept.
        assert_eq!(receive(&dir, "mn", "Pixel", &mut &db(1)[..], &hex(b"other"), 1).unwrap_err().0, 400);
        assert_eq!(receive(&dir, "mn", "Pixel", &mut &b"hello"[..], &hex(b"hello"), 1).unwrap_err().0, 400);
        assert_eq!(receive(&dir, "mn", "Pixel", &mut &b""[..], &hex(b""), 1).unwrap_err().0, 400);
        assert_eq!(receive(&dir, "mn", "Pixel", &mut &db(1)[..], "", 1).unwrap_err().0, 400);
        assert_eq!(fs::read_dir(&f).unwrap().count(), 0, "no leftovers");
        for i in 0..10u8 {
            let b = db(i);
            assert_eq!(receive(&dir, "mn", "Pixel", &mut &b[..], &hex(&b).to_uppercase(), 1000 + u64::from(i)).unwrap(), b.len() as u64);
        }
        assert_eq!(fs::read(f.join("Pixel.db")).unwrap(), db(9), "the newest is <device>.db");
        let older: Vec<_> = fs::read_dir(&f).unwrap().flatten().filter(|e| older_of(&e.file_name().to_string_lossy(), "Pixel")).collect();
        assert_eq!(older.len(), KEEP - 1);
        let b = db(7);
        receive(&dir, "mn", "Tablet", &mut &b[..], &hex(&b), 5).unwrap();
        let o = overview(&dir);
        let list = o["devices"].as_array().unwrap();
        assert_eq!(list.len(), 2);
        assert_eq!((list[0]["device"].as_str(), list[0]["kept"].as_u64(), list[0]["size"].as_u64()), (Some("Pixel"), Some(KEEP as u64), Some(116)));
        assert_eq!((list[1]["device"].as_str(), list[1]["kept"].as_u64()), (Some("Tablet"), Some(1)));
        let _ = fs::remove_dir_all(&dir);
    }

    #[test]
    fn too_big_is_refused() {
        let dir = std::env::temp_dir().join(format!("gc-tv-sync-gb-big-{}", std::process::id()));
        let _ = fs::remove_dir_all(&dir);
        let mut endless = SQLITE_MAGIC.chain(std::io::repeat(0));
        assert_eq!(receive(&dir, "mn", "Pixel", &mut endless, &"0".repeat(64), 1).unwrap_err().0, 413);
        assert_eq!(fs::read_dir(folder(&dir, "mn")).unwrap().count(), 0);
        let _ = fs::remove_dir_all(&dir);
    }
}
