//! Copies made by a Wayland window, for the PoE 2 price check. A game that
//! runs as a native Wayland window (`PROTON_ENABLE_WAYLAND=1`) never owns
//! XWayland's clipboard, so `poe2::hear_clipboard` does not hear it (MN
//! 2026-12-26: Ctrl+C did nothing). The compositor's data-control protocol
//! (KWin and wlroots; ext or wlr) says when the clipboard changes; the text
//! is only read, nothing is sent to the game. Idle, the thread sleeps in the
//! connection's read.

use std::io::Read;
use std::os::fd::{AsFd, AsRawFd, OwnedFd};
use std::time::{Duration, Instant};

use wayland_client::globals::{registry_queue_init, GlobalListContents};
use wayland_client::protocol::{wl_registry, wl_seat};
use wayland_client::{Connection, Dispatch, Proxy, QueueHandle};
use wayland_protocols::ext::data_control::v1::client as ext;
use wayland_protocols_wlr::data_control::v1::client as wlr;

/// An item's text is far shorter; more than this is no item.
const MOST: usize = 64 * 1024;
/// The mark KDE's clipboard (Klipper, "Prevent empty clipboard", on by
/// default) puts on the text it gives back when the clipboard became empty,
/// e.g. because the window that copied it closed (plasma-workspace
/// klipper/systemclipboard.cpp; KWin's seat.cpp knows it too). That is no
/// new copy: MN 2026-12-29, the price check (once another window) opened
/// when PoE 2 was quit, with the item copied last.
const REFILL: &str = "application/x-kde-onlyReplaceEmpty";
/// The kinds of text looked for, best first.
const KINDS: [&str; 4] = ["text/plain;charset=utf-8", "UTF8_STRING", "text/plain", "STRING"];

/// What a clipboard change offered: its best kind of text and how to ask for it.
type Ask = Box<dyn FnOnce(&OwnedFd)>;

struct Hears {
    /// The clipboard as it was when listening began: no copy.
    first: bool,
    /// The change to look at once the queue is read.
    offered: Option<Ask>,
    /// The last change was the clipboard manager giving back the old text.
    refilled: bool,
}

impl Dispatch<wl_registry::WlRegistry, GlobalListContents> for Hears {
    fn event(_: &mut Self, _: &wl_registry::WlRegistry, _: wl_registry::Event, _: &GlobalListContents, _: &Connection, _: &QueueHandle<Self>) {}
}
impl Dispatch<wl_seat::WlSeat, ()> for Hears {
    fn event(_: &mut Self, _: &wl_seat::WlSeat, _: wl_seat::Event, _: &(), _: &Connection, _: &QueueHandle<Self>) {}
}

/// The best of the offered kinds of text (its place in `KINDS`).
fn best(kinds: &[String]) -> Option<&'static str> {
    KINDS.into_iter().find(|k| kinds.iter().any(|o| o == k))
}

/// Whether a change only gives back old text (see `REFILL`).
fn is_refill(kinds: &[String]) -> bool {
    kinds.iter().any(|k| k == REFILL)
}

/// ext and wlr data control are the same protocol under two names.
macro_rules! data_control {
    ($manager:path, $device:path, $offer:path, $device_event:path, $offer_event:path, $opcode:path) => {
        impl Dispatch<$manager, ()> for Hears {
            fn event(_: &mut Self, _: &$manager, _: <$manager as Proxy>::Event, _: &(), _: &Connection, _: &QueueHandle<Self>) {}
        }
        impl Dispatch<$offer, std::sync::Mutex<Vec<String>>> for Hears {
            fn event(_: &mut Self, _: &$offer, event: <$offer as Proxy>::Event, kinds: &std::sync::Mutex<Vec<String>>, _: &Connection, _: &QueueHandle<Self>) {
                use $offer_event as Event;
                if let Event::Offer { mime_type } = event {
                    kinds.lock().unwrap().push(mime_type);
                }
            }
        }
        impl Dispatch<$device, ()> for Hears {
            fn event(state: &mut Self, _: &$device, event: <$device as Proxy>::Event, _: &(), _: &Connection, _: &QueueHandle<Self>) {
                use $device_event as Event;
                match event {
                    Event::Selection { id } => {
                        let first = std::mem::replace(&mut state.first, false);
                        state.offered = None;
                        state.refilled = false;
                        let Some(offer) = id else { return };
                        let (kind, refill) = offer
                            .data::<std::sync::Mutex<Vec<String>>>()
                            .map(|k| {
                                let k = k.lock().unwrap();
                                (best(&k), is_refill(&k))
                            })
                            .unwrap_or((None, false));
                        state.refilled = refill && !first;
                        match kind {
                            Some(kind) if !first && !refill => {
                                state.offered = Some(Box::new(move |fd| {
                                    offer.receive(kind.to_string(), fd.as_fd());
                                    offer.destroy();
                                }));
                            }
                            _ => offer.destroy(),
                        }
                    }
                    // The middle-click selection: never read.
                    Event::PrimarySelection { id: Some(offer) } => offer.destroy(),
                    _ => {}
                }
            }
            wayland_client::event_created_child!(Hears, $device, [
                $opcode => ($offer, std::sync::Mutex::new(Vec::new())),
            ]);
        }
    };
}
data_control!(
    ext::ext_data_control_manager_v1::ExtDataControlManagerV1,
    ext::ext_data_control_device_v1::ExtDataControlDeviceV1,
    ext::ext_data_control_offer_v1::ExtDataControlOfferV1,
    ext::ext_data_control_device_v1::Event,
    ext::ext_data_control_offer_v1::Event,
    ext::ext_data_control_device_v1::EVT_DATA_OFFER_OPCODE
);
data_control!(
    wlr::zwlr_data_control_manager_v1::ZwlrDataControlManagerV1,
    wlr::zwlr_data_control_device_v1::ZwlrDataControlDeviceV1,
    wlr::zwlr_data_control_offer_v1::ZwlrDataControlOfferV1,
    wlr::zwlr_data_control_device_v1::Event,
    wlr::zwlr_data_control_offer_v1::Event,
    wlr::zwlr_data_control_device_v1::EVT_DATA_OFFER_OPCODE
);

/// Reads the offered text: at most `MOST` bytes and two seconds.
fn read_text(pipe: OwnedFd) -> Option<String> {
    let until = Instant::now() + Duration::from_secs(2);
    let mut file = std::fs::File::from(pipe);
    let mut out = Vec::new();
    let mut part = [0u8; 4096];
    loop {
        let left = until.saturating_duration_since(Instant::now()).as_millis() as i32;
        let mut p = libc::pollfd { fd: file.as_raw_fd(), events: libc::POLLIN, revents: 0 };
        // SAFETY: one valid pollfd that lives through the call.
        if left == 0 || unsafe { libc::poll(&mut p, 1, left) } <= 0 {
            return None;
        }
        match file.read(&mut part) {
            Ok(0) => break,
            Ok(n) => out.extend_from_slice(&part[..n]),
            Err(_) => return None,
        }
        if out.len() > MOST {
            return None;
        }
    }
    Some(String::from_utf8_lossy(&out).trim_end_matches('\0').replace("\r\n", "\n"))
}

/// Why listening ended.
pub enum End {
    /// This desktop has no data control (or no Wayland): not tried again.
    Never(String),
    /// The connection broke: may be tried again.
    Broken(String),
}

/// Hears clipboard changes until the connection ends. A change is read only
/// while `wanted` says so; `copied` gets its text.
pub fn hear(ready: impl FnOnce(&str), wanted: impl Fn() -> bool, copied: impl Fn(String)) -> End {
    let conn = match Connection::connect_to_env() {
        Ok(c) => c,
        Err(e) => return End::Never(format!("no Wayland connection: {e}")),
    };
    let (globals, mut queue) = match registry_queue_init::<Hears>(&conn) {
        Ok(v) => v,
        Err(e) => return End::Broken(e.to_string()),
    };
    let qh = queue.handle();
    let seat: wl_seat::WlSeat = match globals.bind(&qh, 1..=1, ()) {
        Ok(s) => s,
        Err(e) => return End::Never(format!("no seat: {e}")),
    };
    if let Ok(m) = globals.bind::<ext::ext_data_control_manager_v1::ExtDataControlManagerV1, _, _>(&qh, 1..=1, ()) {
        m.get_data_device(&seat, &qh, ());
        ready("ext");
    } else if let Ok(m) = globals.bind::<wlr::zwlr_data_control_manager_v1::ZwlrDataControlManagerV1, _, _>(&qh, 1..=2, ()) {
        m.get_data_device(&seat, &qh, ());
        ready("wlr");
    } else {
        return End::Never("the desktop offers no data control".into());
    }
    let mut state = Hears { first: true, offered: None, refilled: false };
    loop {
        if let Err(e) = queue.blocking_dispatch(&mut state) {
            return End::Broken(e.to_string());
        }
        if std::mem::take(&mut state.refilled) && wanted() {
            crate::log::write("poe2", "clipboard given back by the clipboard manager (the copying window closed), ignored");
        }
        let Some(ask) = state.offered.take() else { continue };
        if !wanted() {
            continue;
        }
        let mut fds = [0i32; 2];
        // SAFETY: pipe2 fills the two descriptors, owned from here on.
        let (from, to) = unsafe {
            use std::os::fd::FromRawFd;
            if libc::pipe2(fds.as_mut_ptr(), libc::O_CLOEXEC) != 0 {
                continue;
            }
            (OwnedFd::from_raw_fd(fds[0]), OwnedFd::from_raw_fd(fds[1]))
        };
        ask(&to);
        if conn.flush().is_err() {
            return End::Broken("the connection ended".into());
        }
        // Our own end closed, or the read would never end.
        drop(to);
        if let Some(text) = read_text(from) {
            copied(text);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_best_text_is_taken() {
        let k = |l: &[&str]| l.iter().map(|s| s.to_string()).collect::<Vec<_>>();
        assert_eq!(best(&k(&["STRING", "text/plain", "text/plain;charset=utf-8"])), Some("text/plain;charset=utf-8"));
        assert_eq!(best(&k(&["image/png", "UTF8_STRING"])), Some("UTF8_STRING"));
        assert_eq!(best(&k(&["image/png"])), None);
    }

    /// Klipper's text after the game closed is no copy (MN 2026-12-29).
    #[test]
    fn the_clipboard_managers_refill_is_no_copy() {
        let k = |l: &[&str]| l.iter().map(|s| s.to_string()).collect::<Vec<_>>();
        assert!(is_refill(&k(&["text/plain;charset=utf-8", "application/x-kde-onlyReplaceEmpty"])));
        assert!(!is_refill(&k(&["text/plain;charset=utf-8", "UTF8_STRING", "TEXT"])));
        assert!(!is_refill(&k(&[])));
    }

    /// Gives `text` to the clipboard as KDE's clipboard manager does after
    /// the copying window closed (with `REFILL`), or as a plain copy, and
    /// serves it until `stop` says so (wlr data control).
    fn own(text: &'static str, refill: bool, stop: std::sync::mpsc::Receiver<()>) {
        use std::io::Write;
        use wlr::zwlr_data_control_source_v1::{Event, ZwlrDataControlSourceV1};
        struct Own(&'static str);
        impl Dispatch<wl_registry::WlRegistry, GlobalListContents> for Own {
            fn event(_: &mut Self, _: &wl_registry::WlRegistry, _: wl_registry::Event, _: &GlobalListContents, _: &Connection, _: &QueueHandle<Self>) {}
        }
        impl Dispatch<wl_seat::WlSeat, ()> for Own {
            fn event(_: &mut Self, _: &wl_seat::WlSeat, _: wl_seat::Event, _: &(), _: &Connection, _: &QueueHandle<Self>) {}
        }
        impl Dispatch<wlr::zwlr_data_control_manager_v1::ZwlrDataControlManagerV1, ()> for Own {
            fn event(_: &mut Self, _: &wlr::zwlr_data_control_manager_v1::ZwlrDataControlManagerV1, _: wlr::zwlr_data_control_manager_v1::Event, _: &(), _: &Connection, _: &QueueHandle<Self>) {}
        }
        impl Dispatch<wlr::zwlr_data_control_device_v1::ZwlrDataControlDeviceV1, ()> for Own {
            fn event(_: &mut Self, _: &wlr::zwlr_data_control_device_v1::ZwlrDataControlDeviceV1, event: wlr::zwlr_data_control_device_v1::Event, _: &(), _: &Connection, _: &QueueHandle<Self>) {
                if let wlr::zwlr_data_control_device_v1::Event::Selection { id: Some(o) } = event {
                    o.destroy();
                }
            }
            wayland_client::event_created_child!(Own, wlr::zwlr_data_control_device_v1::ZwlrDataControlDeviceV1, [
                wlr::zwlr_data_control_device_v1::EVT_DATA_OFFER_OPCODE => (wlr::zwlr_data_control_offer_v1::ZwlrDataControlOfferV1, ()),
            ]);
        }
        impl Dispatch<wlr::zwlr_data_control_offer_v1::ZwlrDataControlOfferV1, ()> for Own {
            fn event(_: &mut Self, _: &wlr::zwlr_data_control_offer_v1::ZwlrDataControlOfferV1, _: wlr::zwlr_data_control_offer_v1::Event, _: &(), _: &Connection, _: &QueueHandle<Self>) {}
        }
        impl Dispatch<ZwlrDataControlSourceV1, ()> for Own {
            fn event(state: &mut Self, _: &ZwlrDataControlSourceV1, event: Event, _: &(), _: &Connection, _: &QueueHandle<Self>) {
                if let Event::Send { fd, .. } = event {
                    let _ = std::fs::File::from(fd).write_all(state.0.as_bytes());
                }
            }
        }
        let conn = Connection::connect_to_env().expect("Wayland");
        let (globals, mut queue) = registry_queue_init::<Own>(&conn).expect("registry");
        let qh = queue.handle();
        let seat: wl_seat::WlSeat = globals.bind(&qh, 1..=1, ()).expect("seat");
        let manager: wlr::zwlr_data_control_manager_v1::ZwlrDataControlManagerV1 = globals.bind(&qh, 1..=2, ()).expect("wlr data control");
        let device = manager.get_data_device(&seat, &qh, ());
        let source = manager.create_data_source(&qh, ());
        source.offer("text/plain;charset=utf-8".into());
        if refill {
            source.offer(REFILL.into());
        }
        device.set_selection(Some(&source));
        let mut state = Own(text);
        while stop.try_recv().is_err() {
            queue.roundtrip(&mut state).expect("roundtrip");
            std::thread::sleep(Duration::from_millis(20));
        }
    }

    /// The clipboard manager's refill is not heard, a real copy is. Inside a
    /// Wayland desktop with wlr data control, e.g. `sway` running
    /// `<test binary> refill_is_not_heard --ignored`.
    #[test]
    #[ignore]
    fn refill_is_not_heard() {
        use std::sync::mpsc;
        let (tx, rx) = mpsc::channel();
        std::thread::spawn(move || hear(|_| {}, || true, move |t| tx.send(t).unwrap()));
        std::thread::sleep(Duration::from_millis(500));
        for (text, refill) in [("given back", true), ("a real copy", false), ("given back again", true)] {
            let (stop, wait) = mpsc::channel();
            let owner = std::thread::spawn(move || own(text, refill, wait));
            let heard = rx.recv_timeout(Duration::from_secs(2));
            if refill {
                assert!(heard.is_err(), "{text}: {heard:?}");
            } else {
                assert_eq!(heard.as_deref(), Ok(text));
            }
            stop.send(()).unwrap();
            owner.join().unwrap();
        }
    }
}
