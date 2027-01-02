//! The sealed package with Gadgetbridge's database (MN, 2027-01-02: the phone's
//! hub only passes it on and must not be able to read it). Gadgetbridge seals it
//! to this server's public key; the private one is made here, stays in
//! `gadgetbridge.key` (0600) and never leaves the server. The public line is
//! copied by hand from the admin page into Gadgetbridge, so nobody in between
//! can put their own key there.
//!
//! The sealing itself is HPKE, RFC 9180 (base mode, DHKEM(P-256, HKDF-SHA256),
//! HKDF-SHA256, AES-256-GCM), here from the `hpke` crate: every package has its
//! own one-time key. Around it: "GCSEAL1\n", HPKE's `enc` (the one-time point, 65
//! bytes), then the database in pieces of 1 MiB (the last one shorter or equal),
//! each one HPKE message in a row. A message's `aad` is one byte, 1 only for the
//! last piece, so a cut, longer or rearranged package does not open.

use std::io::{self, Read};
use std::path::Path;

use hpke::aead::{AeadCtxR, AesGcm256};
use hpke::kdf::HkdfSha256;
use hpke::kem::DhP256HkdfSha256;
use hpke::{Deserializable, Kem, OpModeR, Serializable};

type Kex = DhP256HkdfSha256;
pub type Secret = <Kex as Kem>::PrivateKey;
type Once = <Kex as Kem>::EncappedKey;

const MAGIC: &[u8; 8] = b"GCSEAL1\n";
const INFO: &[u8] = b"gc-tv-sync gadgetbridge 1";
const POINT: usize = 65;
pub const PIECE: usize = 1024 * 1024;
const TAG: usize = 16;

fn bad(why: &str) -> io::Error {
    io::Error::new(io::ErrorKind::InvalidData, why.to_string())
}

fn hex(b: &[u8]) -> String {
    b.iter().map(|x| format!("{x:02x}")).collect()
}

fn unhex(s: &str) -> Option<Vec<u8>> {
    if !s.is_ascii() || !s.len().is_multiple_of(2) {
        return None;
    }
    (0..s.len()).step_by(2).map(|i| u8::from_str_radix(&s[i..i + 2], 16).ok()).collect()
}

/// The server's key, made on the first use. A file that cannot be read is an
/// error, never a reason for a new key: the phone would seal to the old one.
pub fn own_key(dir: &Path) -> io::Result<Secret> {
    use std::io::Write;
    use std::os::unix::fs::OpenOptionsExt;
    static MAKE: std::sync::Mutex<()> = std::sync::Mutex::new(());
    let _one = MAKE.lock().unwrap_or_else(|e| e.into_inner());
    let path = dir.join("gadgetbridge.key");
    match std::fs::read_to_string(&path) {
        Ok(t) => unhex(t.trim()).and_then(|b| Secret::from_bytes(&b).ok()).ok_or_else(|| bad("gadgetbridge.key is damaged")),
        Err(e) if e.kind() == io::ErrorKind::NotFound => {
            let key = Kex::gen_keypair().0;
            let part = dir.join(".gadgetbridge.key.part");
            let _ = std::fs::remove_file(&part);
            let mut f = std::fs::OpenOptions::new().write(true).create_new(true).mode(0o600).open(&part)?;
            f.write_all(hex(&key.to_bytes()).as_bytes())?;
            f.sync_all()?;
            std::fs::rename(&part, &path)?;
            Ok(key)
        }
        Err(e) => Err(e),
    }
}

fn point(key: &Secret) -> Vec<u8> {
    Kex::sk_to_pk(key).to_bytes().to_vec()
}

/// The line for Gadgetbridge. Not secret: with it one can only seal.
pub fn line(key: &Secret) -> String {
    format!("gcseal://key?p={}", hex(&point(key)))
}

/// Reads until `n` bytes are there or the source ends.
fn piece<R: Read>(from: &mut R, n: usize) -> io::Result<Vec<u8>> {
    let mut b = Vec::new();
    from.take(n as u64).read_to_end(&mut b)?;
    Ok(b)
}

/// The opened package as a stream. Every piece is checked before any of it comes out.
pub struct Opener<R: Read> {
    pub from: R,
    open: AeadCtxR<AesGcm256, HkdfSha256, Kex>,
    next: Vec<u8>,
    clear: Vec<u8>,
    at: usize,
    done: bool,
}

impl<R: Read> Opener<R> {
    pub fn new(key: &Secret, mut from: R) -> io::Result<Self> {
        let head = piece(&mut from, MAGIC.len() + POINT)?;
        if head.len() != MAGIC.len() + POINT || !head.starts_with(MAGIC) {
            return Err(bad("not a sealed package"));
        }
        let once = Once::from_bytes(&head[MAGIC.len()..]).map_err(|_| bad("not a sealed package"))?;
        let open = hpke::setup_receiver(&OpModeR::Base, key, &once, INFO).map_err(|_| bad("not a sealed package"))?;
        let next = piece(&mut from, PIECE + TAG)?;
        Ok(Self { from, open, next, clear: Vec::new(), at: 0, done: false })
    }
}

impl<R: Read> Read for Opener<R> {
    fn read(&mut self, buf: &mut [u8]) -> io::Result<usize> {
        while self.at == self.clear.len() {
            if self.done {
                return Ok(0);
            }
            let now = std::mem::take(&mut self.next);
            self.next = if now.len() == PIECE + TAG { piece(&mut self.from, PIECE + TAG)? } else { Vec::new() };
            let last = self.next.is_empty();
            self.clear = self.open.open(&now, &[u8::from(last)]).map_err(|_| bad("the package does not open (sealed for another server, or damaged)"))?;
            self.at = 0;
            self.done = last;
        }
        let n = buf.len().min(self.clear.len() - self.at);
        buf[..n].copy_from_slice(&self.clear[self.at..self.at + n]);
        self.at += n;
        Ok(n)
    }
}

/// Seals to an admin page's line as the phone does (for the tests).
#[cfg(test)]
pub fn seal_for(line: &str, clear: &[u8]) -> Vec<u8> {
    let theirs = <Kex as Kem>::PublicKey::from_bytes(&unhex(line.strip_prefix("gcseal://key?p=").unwrap()).unwrap()).unwrap();
    let (once, mut to) = hpke::setup_sender::<AesGcm256, HkdfSha256, Kex>(&hpke::OpModeS::Base, &theirs, INFO).unwrap();
    let mut out = [&MAGIC[..], &once.to_bytes()].concat();
    let pieces: Vec<&[u8]> = clear.chunks(PIECE).collect();
    for (i, p) in pieces.iter().enumerate() {
        out.extend(to.seal(p, &[u8::from(i + 1 == pieces.len())]).unwrap());
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    fn key(n: u8) -> Secret {
        Secret::from_bytes(&[n; 32]).unwrap()
    }

    fn open(k: &Secret, sealed: &[u8]) -> io::Result<Vec<u8>> {
        let mut out = Vec::new();
        Opener::new(k, sealed)?.read_to_end(&mut out)?;
        Ok(out)
    }

    #[test]
    fn opens_what_was_sealed_for_it_and_nothing_else() {
        let server = key(7);
        for n in [1, 100, PIECE - 1, PIECE, PIECE + 1, 2 * PIECE] {
            let clear: Vec<u8> = (0..n).map(|i| (i * 31 % 251) as u8).collect();
            let sealed = seal_for(&line(&server), &clear);
            assert_eq!(open(&server, &sealed).unwrap(), clear, "{n}");
            assert!(open(&key(8), &sealed).is_err(), "another server");
            assert!(open(&server, &sealed[..sealed.len() - 1]).is_err(), "cut");
            if n > PIECE {
                assert!(open(&server, &sealed[..MAGIC.len() + POINT + PIECE + TAG]).is_err(), "cut between two pieces");
            }
            let mut longer = sealed.clone();
            longer.push(0);
            assert!(open(&server, &longer).is_err(), "something behind it");
            let mut changed = sealed;
            let at = changed.len() / 2;
            changed[at] ^= 1;
            assert!(open(&server, &changed).is_err(), "changed");
        }
        assert_ne!(seal_for(&line(&server), b"a")[8..73], seal_for(&line(&server), b"a")[8..73], "every package has its own one-time key");
        assert!(open(&server, b"").is_err());
        assert!(open(&server, &[0u8; 200]).is_err());
    }

    #[test]
    fn the_phone_seals_the_same_way() {
        // Made by Gadgetbridge's own code (its test SealTest holds the same values).
        let sealed = unhex(include_str!("seal_test.hex").trim()).unwrap();
        assert_eq!(open(&key(7), &sealed).unwrap(), b"SQLite format 3\0 hallo");
    }

    #[test]
    fn the_key_is_made_once() {
        let dir = std::env::temp_dir().join(format!("gc-seal-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        let a = own_key(&dir).unwrap();
        assert_eq!(line(&a), line(&own_key(&dir).unwrap()));
        assert_eq!(line(&a).len(), "gcseal://key?p=".len() + 2 * POINT);
        use std::os::unix::fs::PermissionsExt;
        assert_eq!(std::fs::metadata(dir.join("gadgetbridge.key")).unwrap().permissions().mode() & 0o777, 0o600);
        std::fs::write(dir.join("gadgetbridge.key"), "broken").unwrap();
        assert!(own_key(&dir).is_err(), "a damaged key is not replaced in silence");
        let _ = std::fs::remove_dir_all(&dir);
    }
}
