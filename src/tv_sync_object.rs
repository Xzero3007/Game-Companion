//! The TV sync for QML (`TvSync` singleton): connecting to the person's own
//! sync server, syncing now or by itself, and what the last sync did. The
//! work runs on its own threads (`tv_sync`); nothing redraws while idle.

use std::pin::Pin;
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use std::time::Duration;

use cxx_qt::Threading;
use cxx_qt_lib::QString;
use serde_json::json;

use crate::tv_sync;

#[cxx_qt::bridge]
pub mod qobject {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;
    }

    #[auto_cxx_name]
    extern "RustQt" {
        #[qobject]
        #[qml_element]
        #[qml_singleton]
        /// The connection: JSON `{"server","profile","device","auto","follows"}`, or "".
        #[qproperty(QString, account)]
        /// "" (nothing going on), "busy", or why the last try failed.
        #[qproperty(QString, state)]
        /// What the last good sync did: JSON `{"at","sent","received","refused"}`, or "".
        #[qproperty(QString, last)]
        type TvSync = super::TvSyncRust;

        /// Checks the server and key, keeps them, and syncs.
        #[qinvokable]
        fn connect_to(self: Pin<&mut TvSync>, server: &QString, key: &QString);

        /// Forgets the server (the lists here stay).
        #[qinvokable]
        fn disconnect(self: Pin<&mut TvSync>);

        /// Syncs now (also reads Twitch's follows again).
        #[qinvokable]
        fn sync_now(self: Pin<&mut TvSync>);

        /// Something changed here or a list opened: syncs in a little
        /// while when syncing by itself is on (several calls make one sync).
        #[qinvokable]
        fn sync_soon(self: Pin<&mut TvSync>);

        #[qinvokable]
        fn set_auto(self: Pin<&mut TvSync>, on: bool);

        #[qinvokable]
        fn set_follows(self: Pin<&mut TvSync>, on: bool);

        /// Starts syncing by itself (Main, once at the start).
        #[qinvokable]
        fn begin(self: Pin<&mut TvSync>);

        /// A sync brought changes: the Streams lists (`streams`) or the
        /// library (`library`) should be read again.
        #[qsignal]
        fn synced(self: Pin<&mut TvSync>, streams: bool, library: bool);
    }

    impl cxx_qt::Threading for TvSync {}
}

pub struct TvSyncRust {
    account: QString,
    state: QString,
    last: QString,
}

fn q(s: &str) -> QString {
    QString::from(s)
}

fn last_json() -> String {
    let s = tv_sync::load_state();
    if s.last == 0 {
        return String::new();
    }
    json!({ "at": s.last, "sent": 0, "received": 0, "refused": 0 }).to_string()
}

impl Default for TvSyncRust {
    fn default() -> Self {
        let demo = std::env::var("GC_DEMO").is_ok_and(|d| d.contains("tvsync"));
        let account = if demo {
            json!({ "server": "http://unraid.local:8765", "profile": "mn", "device": "pc", "auto": true, "follows": true }).to_string()
        } else {
            tv_sync::load_account().map(|a| a.public().to_string()).unwrap_or_default()
        };
        let last = if demo { json!({ "at": crate::library::now() - 120, "sent": 3, "received": 5, "refused": 0 }).to_string() } else { last_json() };
        Self { account: q(&account), state: QString::default(), last: q(&last) }
    }
}

/// A sync asked for by `sync_soon` waits this long for more changes.
const SOON: Duration = Duration::from_secs(20);
/// Syncing by itself: this often while the app runs.
const EVERY: Duration = Duration::from_secs(5 * 60);

/// Raised by every `sync_soon`; the waiting thread syncs only if it is
/// still the latest when its wait ends.
static SOON_TICKET: AtomicU64 = AtomicU64::new(0);
static LOOP_RUNNING: AtomicBool = AtomicBool::new(false);

fn demo() -> bool {
    std::env::var("GC_DEMO").is_ok_and(|d| d.contains("tvsync"))
}

impl qobject::TvSync {
    fn run(self: Pin<&mut Self>, force_follows: bool) {
        if demo() || tv_sync::load_account().is_none() {
            return;
        }
        let thread = self.qt_thread();
        std::thread::spawn(move || run_on(thread, force_follows));
    }

    fn connect_to(mut self: Pin<&mut Self>, server: &QString, key: &QString) {
        let (server, key) = (server.to_string(), key.to_string());
        if demo() {
            return;
        }
        if let Err(e) = tv_sync::parse_server(&server) {
            self.set_state(q(&e));
            return;
        }
        self.as_mut().set_state(q("busy"));
        let thread = self.qt_thread();
        std::thread::spawn(move || {
            let result = tv_sync::check(&server, &key).and_then(|a| {
                // Another server: start from nothing (the lists here are sent as they are).
                if tv_sync::load_account().is_none_or(|old| old.server != a.server || old.profile != a.profile) {
                    tv_sync::forget();
                }
                tv_sync::store_account(&a).map(|_| a)
            });
            let _ = thread.queue(move |mut obj: Pin<&mut qobject::TvSync>| match result {
                Ok(a) => {
                    obj.as_mut().set_account(q(&a.public().to_string()));
                    obj.as_mut().set_state(QString::default());
                    obj.as_mut().begin();
                    obj.run(true);
                }
                Err(e) => obj.set_state(q(&e)),
            });
        });
    }

    fn disconnect(mut self: Pin<&mut Self>) {
        tv_sync::forget();
        self.as_mut().set_account(QString::default());
        self.as_mut().set_last(QString::default());
        self.set_state(QString::default());
    }

    fn sync_now(mut self: Pin<&mut Self>) {
        self.as_mut().set_state(q("busy"));
        self.run(true);
    }

    fn sync_soon(self: Pin<&mut Self>) {
        if demo() || !tv_sync::load_account().is_some_and(|a| a.auto) {
            return;
        }
        let ticket = SOON_TICKET.fetch_add(1, Ordering::SeqCst) + 1;
        let thread = self.qt_thread();
        std::thread::spawn(move || {
            std::thread::sleep(SOON);
            if SOON_TICKET.load(Ordering::SeqCst) == ticket {
                run_on(thread, false);
            }
        });
    }

    fn change(self: Pin<&mut Self>, f: impl FnOnce(&mut tv_sync::Account)) {
        let Some(mut a) = tv_sync::load_account() else { return };
        f(&mut a);
        match tv_sync::store_account(&a) {
            Ok(()) => self.set_account(q(&a.public().to_string())),
            Err(e) => self.set_state(q(&e)),
        }
    }

    fn set_auto(mut self: Pin<&mut Self>, on: bool) {
        self.as_mut().change(|a| a.auto = on);
        if on {
            self.begin();
        }
    }

    fn set_follows(self: Pin<&mut Self>, on: bool) {
        self.change(|a| a.follows = on);
    }

    fn begin(self: Pin<&mut Self>) {
        if demo() || !tv_sync::load_account().is_some_and(|a| a.auto) || LOOP_RUNNING.swap(true, Ordering::SeqCst) {
            return;
        }
        let thread = self.qt_thread();
        // A sleeping thread: no timer in the UI, nothing redrawn. It ends
        // when syncing by itself is switched off or the server forgotten.
        std::thread::spawn(move || {
            loop {
                if !tv_sync::load_account().is_some_and(|a| a.auto) {
                    break;
                }
                run_on(thread.clone(), false);
                std::thread::sleep(EVERY);
            }
            LOOP_RUNNING.store(false, Ordering::SeqCst);
        });
    }
}

/// Syncs on this (worker) thread and tells QML what came of it.
fn run_on(thread: cxx_qt::CxxQtThread<qobject::TvSync>, force_follows: bool) {
    let result = tv_sync::sync_now(force_follows);
    let _ = thread.queue(move |mut obj: Pin<&mut qobject::TvSync>| match result {
        Ok(o) => {
            obj.as_mut().set_state(QString::default());
            obj.as_mut().set_last(q(&json!({ "at": crate::library::now(), "sent": o.sent, "received": o.received, "refused": o.refused }).to_string()));
            if o.streams_changed || o.library_changed {
                obj.synced(o.streams_changed, o.library_changed);
            }
        }
        Err(e) => {
            crate::log::write("tv-sync", &format!("failed: {e}"));
            obj.set_state(q(&e));
        }
    });
}
