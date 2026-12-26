//! The PoE 2 price check for QML (the `Poe2` singleton): the trade site's
//! requests in the background, EE2's data files, the clipboard watcher and
//! the price check's choices (`poe2`).

use std::pin::Pin;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex};

use cxx_qt::{CxxQtType, Threading};
use cxx_qt_lib::QString;
use serde_json::Value;

use crate::settings;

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
        /// The price check's choices as JSON (QML fills in the defaults).
        #[qproperty(QString, prefs)]
        /// Whether copied items are looked at now (PoE 2 runs, price check on).
        #[qproperty(bool, watching)]
        /// Why the clipboard cannot be watched, or "".
        #[qproperty(QString, watch_error)]
        type Poe2 = super::Poe2Rust;

        /// Asks the trade site (www.pathofexile.com/api/trade2/ only) in
        /// the background; the answer comes as `answered(id, …)`.
        #[qinvokable]
        fn request(self: Pin<&mut Poe2>, id: i32, method: &QString, url: &QString, body: &QString);

        /// A file of EE2's data (`en/items.ndjson`), "" if missing.
        #[qinvokable]
        fn data_file(self: &Poe2, name: &QString) -> QString;

        /// Keeps one choice (`value` is JSON).
        #[qinvokable]
        fn set_pref(self: Pin<&mut Poe2>, key: &QString, value: &QString);

        /// Sends one command line to the price check's kit, which runs in
        /// its own process (`--poe2-kit`, QuickJS); started when needed.
        /// Its lines come back as `kit_said`, its end as `kit_gone`.
        #[qinvokable]
        fn kit_call(self: Pin<&mut Poe2>, line: &QString) -> bool;

        /// A line from the kit (JSON: id, kind, value).
        #[qsignal]
        fn kit_said(self: Pin<&mut Poe2>, line: QString);

        /// The kit's process ended (crashed or stopped); the next call starts it again.
        #[qsignal]
        fn kit_gone(self: Pin<&mut Poe2>, why: QString);

        /// Sends one command line to the build planner's engine (Path of
        /// Building's own, `--pob-engine`); started when needed. Its lines
        /// come back as `engine_said`, its end as `engine_gone`.
        #[qinvokable]
        fn engine_call(self: Pin<&mut Poe2>, line: &QString) -> bool;

        /// Ends the planner's engine (nothing needs it now).
        #[qinvokable]
        fn engine_stop(self: &Poe2);

        /// GC_DEMO=planner: the test build's code (tests/pob2-build.txt).
        #[qinvokable]
        fn engine_demo_code(self: &Poe2) -> QString;

        /// A line from the engine (JSON: id, kind, value).
        #[qsignal]
        fn engine_said(self: Pin<&mut Poe2>, line: QString);

        /// The engine's process ended; the next call starts it again.
        #[qsignal]
        fn engine_gone(self: Pin<&mut Poe2>, why: QString);

        /// Opens a trade site page in the desktop's browser (only
        /// www.pathofexile.com/trade2 search or exchange pages); false if refused.
        #[qinvokable]
        fn open_trade(self: &Poe2, url: &QString) -> bool;

        /// Looks at copied items or stops (the watcher starts on first use).
        #[qinvokable]
        fn watch(self: Pin<&mut Poe2>, on: bool);

        /// The answer of `request`: status (0 = no answer, then `body`
        /// says why), the headers as JSON, the body.
        #[qsignal]
        fn answered(self: Pin<&mut Poe2>, id: i32, status: i32, headers: QString, body: QString);

        /// An item's picture as a file URL when it is kept, else "" and it
        /// is downloaded once (`icon_ready` then). `url` is the game's own
        /// picture address (`poe2::icon_name`).
        #[qinvokable]
        fn icon(self: Pin<&mut Poe2>, url: &QString) -> QString;

        /// A picture is kept now.
        #[qsignal]
        fn icon_ready(self: Pin<&mut Poe2>, url: QString);

        /// The kept pictures: `{"count": n, "bytes": n}`.
        #[qinvokable]
        fn icons_kept(self: &Poe2) -> QString;

        /// Removes the kept pictures.
        #[qinvokable]
        fn icons_clear(self: &Poe2);

        /// An item's text, copied in the game (Ctrl+C over it).
        #[qsignal]
        fn copied(self: Pin<&mut Poe2>, text: QString);
    }

    impl cxx_qt::Threading for Poe2 {}
}

pub struct Poe2Rust {
    prefs: QString,
    watching: bool,
    watch_error: QString,
    on: Arc<AtomicBool>,
    started: bool,
    /// When each picture was last asked for: one that did not come is
    /// asked again only after `ICON_RETRY`.
    icons_asked: Arc<Mutex<std::collections::HashMap<String, std::time::Instant>>>,
}

impl Default for Poe2Rust {
    fn default() -> Self {
        let prefs = Value::Object(settings::read(|s| s.poe2.clone())).to_string();
        Self { prefs: QString::from(&prefs), watching: false, watch_error: QString::default(), on: Arc::new(AtomicBool::new(false)), started: false, icons_asked: Arc::default() }
    }
}

impl qobject::Poe2 {
    fn request(self: Pin<&mut Self>, id: i32, method: &QString, url: &QString, body: &QString) {
        let (method, url, body) = (method.to_string(), url.to_string(), body.to_string());
        let thread = self.qt_thread();
        let what = endpoint(&url);
        crate::log::write("poe2", &format!("request {id}: {method} {what}"));
        let _ = std::thread::Builder::new().name("poe2-trade".into()).spawn(move || {
            let (status, headers, body) = match crate::poe2::request(&method, &url, &body) {
                Ok(a) => (i32::from(a.status), Value::Object(a.headers).to_string(), a.body),
                Err(why) => (0, "{}".to_string(), why),
            };
            if status == 0 {
                crate::log::write("poe2", &format!("request {id}: no answer: {body}"));
            } else {
                crate::log::write("poe2", &format!("request {id}: HTTP {status}, {} bytes", body.len()));
            }
            let _ = thread.queue(move |obj: Pin<&mut qobject::Poe2>| obj.answered(id, status, QString::from(&headers), QString::from(&body)));
        });
    }

    fn kit_call(self: Pin<&mut Self>, line: &QString) -> bool {
        let said = self.qt_thread();
        let gone = self.qt_thread();
        let result = crate::poe2_kit::send(
            &line.to_string(),
            move |l| {
                let _ = said.queue(move |obj: Pin<&mut qobject::Poe2>| obj.kit_said(QString::from(&l)));
            },
            move |why| {
                let _ = gone.queue(move |obj: Pin<&mut qobject::Poe2>| obj.kit_gone(QString::from(&why)));
            },
        );
        if let Err(e) = &result {
            eprintln!("game-companion: {e}");
        }
        result.is_ok()
    }

    fn engine_call(self: Pin<&mut Self>, line: &QString) -> bool {
        let said = self.qt_thread();
        let gone = self.qt_thread();
        let result = crate::pob_engine::send(
            &line.to_string(),
            move |l| {
                let _ = said.queue(move |obj: Pin<&mut qobject::Poe2>| obj.engine_said(QString::from(&l)));
            },
            move |why| {
                let _ = gone.queue(move |obj: Pin<&mut qobject::Poe2>| obj.engine_gone(QString::from(&why)));
            },
        );
        if let Err(e) = &result {
            crate::log::write("poe2", &format!("planner engine: {e}"));
        }
        result.is_ok()
    }

    fn engine_stop(&self) {
        crate::pob_engine::stop();
    }

    fn engine_demo_code(&self) -> QString {
        if std::env::var("GC_DEMO").is_ok_and(|d| d.split(',').any(|p| p.starts_with("planner"))) {
            let text = std::fs::read_to_string(concat!(env!("CARGO_MANIFEST_DIR"), "/tests/pob2-build.txt")).unwrap_or_default();
            return QString::from(text.trim());
        }
        QString::default()
    }

    fn icon(self: Pin<&mut Self>, url: &QString) -> QString {
        let url = url.to_string();
        if let Some(path) = crate::poe2::icon_file(&url) {
            return QString::from(&format!("file://{}", path.display()));
        }
        if crate::poe2::icon_name(&url).is_none() || std::env::var("GC_NO_ICON_DOWNLOADS").is_ok_and(|v| !v.is_empty() && v != "0") {
            return QString::default();
        }
        {
            let mut map = self.icons_asked.lock().unwrap_or_else(|p| p.into_inner());
            let now = std::time::Instant::now();
            if map.get(&url).is_some_and(|at| now.saturating_duration_since(*at) < ICON_RETRY) {
                return QString::default();
            }
            map.insert(url.clone(), now);
        }
        let thread = self.qt_thread();
        let _ = std::thread::Builder::new().name("poe2-icon".into()).spawn(move || {
            // One at a time: the picture server is asked gently.
            static TURN: Mutex<()> = Mutex::new(());
            let _turn = TURN.lock().unwrap_or_else(|p| p.into_inner());
            // Another window may have fetched it while this one waited.
            if crate::poe2::icon_file(&url).is_some() || crate::poe2::fetch_icon(&url).is_ok() {
                let _ = thread.queue(move |obj: Pin<&mut qobject::Poe2>| obj.icon_ready(QString::from(&url)));
            }
        });
        QString::default()
    }

    fn icons_kept(&self) -> QString {
        let (count, bytes) = crate::poe2::icons_kept();
        QString::from(&serde_json::json!({ "count": count, "bytes": bytes }).to_string())
    }

    fn icons_clear(&self) {
        crate::poe2::icons_clear();
        self.icons_asked.lock().unwrap_or_else(|p| p.into_inner()).clear();
    }

    fn data_file(&self, name: &QString) -> QString {
        QString::from(&crate::poe2::data_file(&name.to_string()))
    }

    fn set_pref(mut self: Pin<&mut Self>, key: &QString, value: &QString) {
        let key = key.to_string();
        let Ok(value) = serde_json::from_str::<Value>(&value.to_string()) else { return };
        let all = settings::change(|s| {
            s.poe2.insert(key, value);
            s.poe2.clone()
        });
        self.as_mut().set_prefs(QString::from(&Value::Object(all).to_string()));
    }

    fn open_trade(&self, url: &QString) -> bool {
        crate::poe2::open_trade_page(&url.to_string()).is_ok()
    }

    fn watch(mut self: Pin<&mut Self>, on: bool) {
        self.rust().on.store(on, Ordering::Relaxed);
        if on && !self.rust().started {
            self.as_mut().rust_mut().started = true;
            let flag = self.rust().on.clone();
            let thread = self.qt_thread();
            let told = self.qt_thread();
            let (way_flag, way_thread) = (flag.clone(), self.qt_thread());
            crate::poe2::watch_wayland(
                move || way_flag.load(Ordering::Relaxed),
                move |text| {
                    let _ = way_thread.queue(move |obj: Pin<&mut qobject::Poe2>| obj.copied(QString::from(&text)));
                },
            );
            let result = crate::poe2::watch_clipboard(
                move || flag.load(Ordering::Relaxed),
                move |text| {
                    let _ = thread.queue(move |obj: Pin<&mut qobject::Poe2>| obj.copied(QString::from(&text)));
                },
                move |why| {
                    let why = why.unwrap_or_default();
                    let _ = told.queue(move |obj: Pin<&mut qobject::Poe2>| obj.set_watch_error(QString::from(&why)));
                },
            );
            if let Err(why) = result {
                crate::log::write("poe2", &format!("clipboard watcher cannot start: {why}"));
                self.as_mut().rust_mut().started = false;
                self.as_mut().set_watch_error(QString::from(&why));
            } else {
                crate::log::write("poe2", "clipboard watcher started");
                self.as_mut().set_watch_error(QString::default());
            }
        }
        if *self.watching() != on {
            crate::log::write("poe2", if on { "price check: watching copies" } else { "price check: not watching copies" });
        }
        self.as_mut().set_watching(on);
    }
}

/// The trade site's endpoint for the log, without leagues, ids or queries:
/// `/api/trade2/fetch/…` → `fetch`.
/// A picture that did not come is asked again after this.
const ICON_RETRY: std::time::Duration = std::time::Duration::from_secs(600);

pub(crate) fn endpoint(url: &str) -> String {
    let path = url.split(['?', '#']).next().unwrap_or("");
    if let Some(rest) = path.strip_prefix(crate::poe2::NINJA_API) {
        let part: String = rest.split('/').next().unwrap_or("").chars().filter(|c| c.is_ascii_alphanumeric()).take(20).collect();
        return format!("ninja {part}");
    }
    let after = path.split("/api/trade2/").nth(1).unwrap_or("");
    let part = after.split('/').next().unwrap_or("");
    if part.is_empty() { "other".into() } else { part.chars().filter(|c| c.is_ascii_alphanumeric()).take(20).collect() }
}

#[cfg(test)]
mod log_tests {
    #[test]
    fn endpoint_names_only_the_kind() {
        assert_eq!(super::endpoint("https://www.pathofexile.com/api/trade2/fetch/abc,def?query=x"), "fetch");
        assert_eq!(super::endpoint("https://www.pathofexile.com/api/trade2/search/Rise%20of"), "search");
        assert_eq!(super::endpoint("https://example.com/"), "other");
        assert_eq!(super::endpoint("https://poe.ninja/poe2/api/economy/exchange/current/overview?league=X"), "ninja exchange");
    }
}
