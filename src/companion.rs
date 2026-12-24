//! The overlay's state, for QML: the lock, shown or hidden, how solid the
//! panels are, where they were left, and the global shortcuts.

use std::pin::Pin;

use cxx_qt::{CxxQtType, Threading};
use cxx_qt_lib::QString;

use crate::settings::{self, Place};
use crate::shortcuts;
use crate::tray;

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
        /// Locked: every click goes to the game. Unlocked: panels move and
        /// their buttons work.
        #[qproperty(bool, locked)]
        /// Whether the hub shows (the bar, the player row, the panels).
        /// Hidden, only what is pinned stays on screen.
        #[qproperty(bool, shown)]
        /// How the companion starts with the desktop (KDE's autostart
        /// folder holds its entry): "off", "hidden" (only the tray icon
        /// until a game starts) or "visible" (the hub at once).
        #[qproperty(QString, autostart_mode)]
        /// Whether the hub shows when a game starts.
        #[qproperty(bool, show_on_game)]
        /// A game's layout ends: the arrangement from before it comes back
        /// (settings `layout_back`).
        #[qproperty(bool, layout_back)]
        /// The layout for the desktop, without a game ("" = none).
        #[qproperty(QString, desktop_layout)]
        /// Whether the icon shows in the desktop's tray.
        #[qproperty(bool, tray)]
        /// How solid the panels are, 0.05 to 1. QML may set it while a
        /// slider moves; `save_alpha` keeps it.
        #[qproperty(f64, alpha)]
        /// How bright the bar's and the player row's white and grey text
        /// is, 0.4 to 1.
        #[qproperty(f64, text_level)]
        #[qproperty(QString, tone)]
        /// How bright the bar's and the player row's gold is, 0.4 to 1.
        #[qproperty(f64, accent_level)]
        /// The class look's colours while PoE 2 runs ("" = gold): the
        /// accent and its lighter partner.
        #[qproperty(QString, class_accent)]
        #[qproperty(QString, class_accent_light)]
        /// How far a wheel notch scrolls, in percent (50 to 500).
        #[qproperty(i32, wheel_speed)]
        /// The gold brightness presets P1 to P3, as a JSON list.
        #[qproperty(QString, accent_presets)]
        /// The opacity presets P1 to P3, as a JSON list of three numbers.
        #[qproperty(QString, alpha_presets)]
        /// The text brightness presets P1 to P3, as a JSON list.
        #[qproperty(QString, text_presets)]
        /// The bar's distance from the screen's centre, in pixels.
        #[qproperty(f64, bar_offset)]
        /// The bar's size (with the player row), 0.6 to 1.
        #[qproperty(f64, bar_scale)]
        /// Whether the welcome panel shows.
        #[qproperty(bool, welcome)]
        /// The shortcuts and what the desktop said about them, as JSON:
        /// `[{"id","description","key","state"}]`.
        #[qproperty(QString, shortcuts)]
        /// What stays while the hub is hidden, as a JSON list of ids.
        #[qproperty(QString, pins)]
        /// The plugin choices as JSON: {"plugins": {id: {on, place}},
        /// "packages": {id: load}}.
        #[qproperty(QString, plugins)]
        /// What the game keys do in each game, as JSON
        /// (`settings.game_keys`).
        #[qproperty(QString, game_keys)]
        /// The saved layouts' names, as a JSON list.
        #[qproperty(QString, layouts)]
        /// Goes up when a layout is loaded: panels then take their places again.
        #[qproperty(i32, layout_revision)]
        type Companion = super::CompanionRust;

        /// Pins or unpins something (a panel, the player row) by its id.
        #[qinvokable]
        fn toggle_pin(self: Pin<&mut Companion>, id: &QString);

        /// One line into the app's log (src/log.rs): `area` names the part.
        #[qinvokable]
        fn log(self: &Companion, area: &QString, text: &QString);

        /// Opens the log's folder in the file manager.
        #[qinvokable]
        fn open_log_folder(self: &Companion);

        /// The log's last lines (for "Copy log").
        #[qinvokable]
        fn log_tail(self: &Companion, lines: i32) -> QString;

        /// Where the log is, with the home folder as `~`.
        #[qinvokable]
        fn log_path(self: &Companion) -> QString;

        #[qinvokable]
        fn toggle_locked(self: Pin<&mut Companion>);

        /// Switches a plugin on or off and sets where its button sits
        /// ("bar" or "hidden").
        #[qinvokable]
        fn set_plugin(self: Pin<&mut Companion>, id: &QString, on: bool, place: &QString);

        /// Sets what a game key (a shortcut's id) does in a game, or which
        /// parts its ring has ("ring-inside", "ring-outside": ids, commas).
        #[qinvokable]
        fn set_game_key(self: Pin<&mut Companion>, game: &QString, key: &QString, action: &QString);

        /// Whether a game's package loads with the game.
        #[qinvokable]
        fn set_package(self: Pin<&mut Companion>, id: &QString, load: bool);

        #[qinvokable]
        fn toggle_shown(self: Pin<&mut Companion>);

        /// Starts with the desktop or not: "off", "hidden" or "visible"
        /// (writes, rewrites or removes the entry).
        #[qinvokable]
        fn set_autostart_to(self: Pin<&mut Companion>, mode: &QString);

        /// Shows the hub when a game starts, or not.
        #[qinvokable]
        fn set_show_on_game_on(self: Pin<&mut Companion>, on: bool);

        /// Shows the tray icon or takes it away.
        #[qinvokable]
        fn set_tray_on(self: Pin<&mut Companion>, on: bool);

        /// The tray's "Games": QML starts this game, as the Games tab does.
        #[qsignal]
        fn game_requested(self: Pin<&mut Companion>, id: QString);

        /// The tray's "Open Games tab" (the hub is shown already).
        #[qsignal]
        fn games_requested(self: Pin<&mut Companion>);

        /// The tray's "Settings": QML opens the settings panel.
        #[qsignal]
        fn settings_requested(self: Pin<&mut Companion>);

        /// A YouTube video came from Brave or a second start: QML takes it
        /// with `take_video` and plays it.
        #[qsignal]
        fn video_requested(self: Pin<&mut Companion>);

        /// The video waiting to play (once), "" for none.
        #[qinvokable]
        fn take_video(self: &Companion) -> QString;

        /// Whether Brave hands YouTube links here (its host file is there).
        #[qinvokable]
        fn brave_links(self: &Companion) -> bool;

        /// Writes or removes Brave's host file: "" or why it failed.
        #[qinvokable]
        fn set_brave_links(self: &Companion, on: bool) -> QString;

        /// The folder Brave loads the extension from (the user's copy,
        /// brought up to date), "" if it could not be made.
        #[qinvokable]
        fn brave_extension_dir(self: &Companion) -> QString;

        /// A PoE 2 build came from Brave's extension: the planner takes it
        /// with `take_build`.
        #[qsignal]
        fn build_arrived(self: Pin<&mut Companion>);

        /// The build from Brave waiting (once, JSON: page, name, code or
        /// file, ask), "" for none.
        #[qinvokable]
        fn take_build(self: &Companion) -> QString;

        /// Makes sure Brave's extension can hand builds over (its host
        /// file written, its copy up to date): "" or why not.
        #[qinvokable]
        fn brave_builds_ready(self: &Companion) -> QString;

        /// Notes the token of the update the planner asks Brave for ("":
        /// none waits any more).
        #[qinvokable]
        fn set_build_ask(self: &Companion, token: &QString);

        /// The tray's "Check for updates": QML asks Updates and opens
        /// Settings → General, where the answer shows.
        #[qsignal]
        fn updates_requested(self: Pin<&mut Companion>);

        /// A shortcut other than lock and toggle was pressed (`map-overlay`).
        #[qsignal]
        fn shortcut_pressed(self: Pin<&mut Companion>, id: QString);

        /// Keeps the screen the user picked ("" = KDE's primary screen).
        #[qinvokable]
        fn save_screen(self: Pin<&mut Companion>, name: &QString);

        /// The screen the user picked, "" for KDE's primary screen.
        #[qinvokable]
        fn chosen_screen(self: &Companion) -> QString;

        /// Sets and keeps how solid the panels are.
        #[qinvokable]
        fn save_alpha(self: Pin<&mut Companion>, alpha: f64);

        /// Sets and keeps how far a wheel notch scrolls.
        #[qinvokable]
        fn save_wheel_speed(self: Pin<&mut Companion>, percent: i32);

        /// Sets and keeps the windows' look (settings.rs `TONES`).
        #[qinvokable]
        fn save_tone(self: Pin<&mut Companion>, tone: &QString);

        /// Sets and keeps how bright the white and grey text is.
        #[qinvokable]
        fn save_text_level(self: Pin<&mut Companion>, level: f64);

        /// Sets and keeps how bright the bar's gold is.
        /// The class look (qml/poe2/ClassLook.qml); "" for gold.
        #[qinvokable]
        fn set_class_colours(self: Pin<&mut Companion>, accent: &QString, light: &QString);

        #[qinvokable]
        fn save_accent_level(self: Pin<&mut Companion>, level: f64);

        /// Keeps a value on a preset button: `kind` "alpha", "text" or "accent",
        /// `index` 0 to 2.
        #[qinvokable]
        fn save_preset(self: Pin<&mut Companion>, kind: &QString, index: i32, value: f64);

        /// Sets and keeps where the bar is (pixels from the centre).
        #[qinvokable]
        fn save_bar_offset(self: Pin<&mut Companion>, offset: f64);

        /// Sets and keeps the bar's size.
        #[qinvokable]
        fn save_bar_scale(self: Pin<&mut Companion>, scale: f64);

        /// Closes the welcome panel for good.
        #[qinvokable]
        fn close_welcome(self: Pin<&mut Companion>);

        /// The panels open when the app last ran, as JSON
        /// `{"open": [ids], "dpsClosed": bool}`, or "" if never kept.
        #[qinvokable]
        fn open_panels(self: &Companion) -> QString;

        /// Keeps which panels are open (`open`: their ids as a JSON list)
        /// and whether the DPS panel was closed by hand.
        #[qinvokable]
        fn save_open_panels(self: Pin<&mut Companion>, open: &QString, dps_closed: bool);

        /// Where a panel was left and its size, as JSON
        /// `{"x","y","w","grow"}`, or "" if never moved.
        #[qinvokable]
        fn place_of(self: &Companion, id: &QString) -> QString;

        /// Keeps where a panel was left and its size (0: its own).
        #[qinvokable]
        fn save_place(self: Pin<&mut Companion>, id: &QString, x: f64, y: f64, w: f64, grow: f64);

        /// Saves the arrangement as it is under a name (replacing one of
        /// that name); `open` is the open panels' ids as a JSON list.
        #[qinvokable]
        fn save_layout(self: Pin<&mut Companion>, name: &QString, open: &QString) -> bool;

        /// Takes a layout's places, sizes, pins, opacity, text brightness
        /// and bar; returns the
        /// panels to open as a JSON list ("" if there is no such layout).
        #[qinvokable]
        fn load_layout(self: Pin<&mut Companion>, name: &QString) -> QString;

        #[qinvokable]
        fn rename_layout(self: Pin<&mut Companion>, name: &QString, new_name: &QString) -> bool;

        #[qinvokable]
        fn delete_layout(self: Pin<&mut Companion>, name: &QString);

        /// A game's layout is about to load: keeps the arrangement as it is
        /// now (with the open panels, a JSON list), unless one is kept
        /// already for this game (the app started again while it ran).
        #[qinvokable]
        fn keep_before_game(self: Pin<&mut Companion>, game: &QString, open: &QString);

        /// The game ended: brings back the arrangement kept before it (if
        /// "back" is on) and forgets it; returns the panels to open as a
        /// JSON list ("" if nothing comes back).
        #[qinvokable]
        fn back_from_game(self: Pin<&mut Companion>) -> QString;

        #[qinvokable]
        fn set_layout_back_on(self: Pin<&mut Companion>, on: bool);

        /// Makes a layout the desktop's ("" = none).
        #[qinvokable]
        fn set_desktop(self: Pin<&mut Companion>, name: &QString);

        /// Loads the desktop's layout if there is one; returns the panels
        /// to open as a JSON list ("" if nothing was loaded).
        #[qinvokable]
        fn load_desktop(self: Pin<&mut Companion>) -> QString;

        /// Opens KDE's shortcut settings, to change the keys.
        #[qinvokable]
        fn open_shortcut_settings(self: &Companion) -> bool;

        /// The version, as Settings and the title's tooltip show it.
        #[qinvokable]
        fn version(self: &Companion) -> QString;
    }

    impl cxx_qt::Threading for Companion {}
    impl cxx_qt::Initialize for Companion {}
}

pub struct CompanionRust {
    locked: bool,
    shown: bool,
    autostart_mode: QString,
    show_on_game: bool,
    layout_back: bool,
    desktop_layout: QString,
    tray: bool,
    alpha: f64,
    text_level: f64,
    tone: QString,
    accent_level: f64,
    class_accent: QString,
    class_accent_light: QString,
    wheel_speed: i32,
    accent_presets: QString,
    alpha_presets: QString,
    text_presets: QString,
    bar_offset: f64,
    bar_scale: f64,
    welcome: bool,
    shortcuts: QString,
    pins: QString,
    plugins: QString,
    game_keys: QString,
    layouts: QString,
    layout_revision: i32,
    shortcut_state: Vec<(&'static str, shortcuts::Status)>,
    /// The tray icon while it shows.
    tray_handle: Option<tray::Worker>,
    /// Goes up whenever the tray is switched on or off: a tray that
    /// finishes starting after it was switched off again goes away.
    tray_generation: u64,
}

impl Default for CompanionRust {
    fn default() -> Self {
        let (alpha, welcome, pins, layouts) =
            settings::read(|s| (s.alpha, s.welcome, pins_json(&s.pins), layouts_json(&s.layouts)));
        let (text_level, alpha_presets, text_presets, bar) = settings::read(|s| {
            (s.text_level, numbers_json(&s.alpha_presets), numbers_json(&s.text_presets), s.bar)
        });
        let (accent_level, accent_presets) = settings::read(|s| (s.accent_level, numbers_json(&s.accent_presets)));
        let (show_on_game, tray, layout_back, desktop_layout) =
            settings::read(|s| (s.show_on_game, s.tray, s.layout_back, QString::from(&s.desktop_layout)));
        let wheel_speed = settings::read(|s| settings::clamp_wheel_speed(s.wheel_speed as i32)) as i32;
        let shortcut_state: Vec<_> = shortcuts::ALL.iter().map(|s| (s.id, shortcuts::Status::Bound(None))).collect();
        Self {
            // Always start locked: the game gets every click until the user
            // unlocks the overlay.
            locked: true,
            // Started with the desktop (--hidden): out of sight until a game
            // starts or the user shows it.
            shown: !std::env::args().any(|a| a == "--hidden"),
            autostart_mode: QString::from(autostart_mode()),
            show_on_game,
            layout_back,
            desktop_layout,
            tray,
            alpha,
            text_level,
            tone: QString::from(&settings::read(|s| s.tone.clone())),
            accent_level,
            class_accent: QString::default(),
            class_accent_light: QString::default(),
            wheel_speed,
            accent_presets: QString::from(&accent_presets),
            alpha_presets: QString::from(&alpha_presets),
            text_presets: QString::from(&text_presets),
            bar_offset: bar.offset,
            bar_scale: bar.scale,
            welcome,
            shortcuts: QString::from(&shortcuts_json(&shortcut_state)),
            pins: QString::from(&pins),
            plugins: QString::from(&settings::read(plugins_json)),
            game_keys: QString::from(&settings::read(game_keys_json)),
            layouts: QString::from(&layouts),
            layout_revision: 0,
            shortcut_state,
            tray_handle: None,
            tray_generation: 0,
        }
    }
}

fn layouts_json(layouts: &std::collections::BTreeMap<String, settings::Layout>) -> String {
    serde_json::to_string(&layouts.keys().collect::<Vec<_>>()).unwrap_or_else(|_| "[]".into())
}

fn numbers_json(values: &[f64]) -> String {
    serde_json::to_string(values).unwrap_or_else(|_| "[]".into())
}

fn game_keys_json(s: &settings::Settings) -> String {
    serde_json::to_string(&s.game_keys).unwrap_or_else(|_| "{}".into())
}

fn plugins_json(s: &settings::Settings) -> String {
    serde_json::json!({ "plugins": s.plugins, "packages": s.packages }).to_string()
}

fn pins_json(pins: &std::collections::BTreeSet<String>) -> String {
    serde_json::to_string(pins).unwrap_or_else(|_| "[]".into())
}

/// The desktop's autostart entry: hidden (only the tray icon until a game
/// starts) or with the hub shown.
fn autostart_entry(hidden: bool) -> String {
    let (comment, exec) = if hidden {
        ("Starts hidden in the tray; shows when a game starts", "game-companion --hidden")
    } else {
        ("Starts with the hub shown", "game-companion")
    };
    format!(
        "[Desktop Entry]
Type=Application
Name=Game Companion
Comment={comment}
Exec={exec}
Icon=input-gaming
Terminal=false
X-KDE-autostart-phase=2
"
    )
}

/// The start mode an autostart entry stands for: "hidden" when its Exec
/// line passes `--hidden` (every entry before 0.6.0 did), else "visible".
fn mode_of_entry(text: &str) -> &'static str {
    let hidden = text
        .lines()
        .filter_map(|l| l.trim().strip_prefix("Exec="))
        .any(|exec| exec.split_whitespace().any(|a| a == "--hidden"));
    if hidden {
        "hidden"
    } else {
        "visible"
    }
}

/// How the companion starts with the desktop now: "off", "hidden" or
/// "visible".
fn autostart_mode() -> &'static str {
    match autostart_file().map(std::fs::read_to_string) {
        Some(Ok(text)) => mode_of_entry(&text),
        // There but unreadable: it still starts the companion.
        Some(Err(e)) if e.kind() != std::io::ErrorKind::NotFound => "hidden",
        _ => "off",
    }
}

/// `$XDG_CONFIG_HOME/autostart/io.github.xzero3007.GameCompanion.desktop`.
fn autostart_file() -> Option<std::path::PathBuf> {
    let base = std::env::var_os("XDG_CONFIG_HOME")
        .map(std::path::PathBuf::from)
        .filter(|p| p.is_absolute())
        .or_else(|| std::env::var_os("HOME").map(|h| std::path::PathBuf::from(h).join(".config")))?;
    Some(base.join("autostart").join("io.github.xzero3007.GameCompanion.desktop"))
}

/// "0.1.0", or "0.1.0 (build 12)" for a release built on GitHub, "0.1.0
/// beta (build 12)" for a beta build.
pub fn version_text() -> String {
    let version = if crate::updater::running_beta() {
        format!("{} beta", env!("CARGO_PKG_VERSION"))
    } else {
        env!("CARGO_PKG_VERSION").to_string()
    };
    match option_env!("GC_BUILD") {
        Some(build) if !build.is_empty() => format!("{version} (build {build})"),
        _ => version.to_string(),
    }
}

/// The shortcuts for QML, each with the key the desktop gave it, or the
/// suggested key while the desktop has not answered.
fn shortcuts_json(state: &[(&'static str, shortcuts::Status)]) -> String {
    let list: Vec<serde_json::Value> = shortcuts::ALL
        .iter()
        .map(|s| {
            let status = state.iter().find(|(id, _)| *id == s.id).map(|(_, st)| st.clone());
            let (key, state) = match status {
                Some(shortcuts::Status::Bound(Some(key))) => (key, "bound".to_string()),
                Some(shortcuts::Status::Bound(None)) | None => (shortcuts::readable(s.trigger), "suggested".to_string()),
                Some(shortcuts::Status::NoKey) => (String::new(), "nokey".to_string()),
                Some(shortcuts::Status::Unavailable(why)) => (shortcuts::readable(s.trigger), format!("unavailable: {why}")),
            };
            serde_json::json!({ "id": s.id, "description": s.description, "key": key, "state": state })
        })
        .collect();
    serde_json::Value::Array(list).to_string()
}

impl cxx_qt::Initialize for qobject::Companion {
    fn initialize(mut self: Pin<&mut Self>) {
        // A second start asks for the hub, Brave for a video.
        let show_thread = self.qt_thread();
        crate::instance::serve(move |request| {
            let _ = match request {
                crate::instance::Request::Show => show_thread.queue(|obj: Pin<&mut qobject::Companion>| {
                    if !*obj.shown() {
                        obj.set_shown(true);
                    }
                }),
                crate::instance::Request::Open(id) => {
                    crate::browser_link::set_pending(id);
                    show_thread.queue(|obj: Pin<&mut qobject::Companion>| obj.video_requested())
                }
                crate::instance::Request::Build => show_thread.queue(|obj: Pin<&mut qobject::Companion>| obj.build_arrived()),
            };
        });
        // Brave's copy of the extension follows an update of the app.
        if crate::browser_link::is_on() {
            let _ = std::thread::Builder::new().name("brave-extension".into()).spawn(|| {
                if let Err(e) = crate::browser_link::extension_dir() {
                    crate::log::write("brave", &format!("extension copy: {e}"));
                }
                if let Err(e) = crate::browser_link::refresh() {
                    crate::log::write("brave", &format!("host file: {e}"));
                }
            });
        }
        // The tray's menu follows the hub and the lock.
        self.as_mut().on_shown_changed(|obj| obj.sync_tray()).release();
        self.as_mut().on_locked_changed(|obj| obj.sync_tray()).release();
        if *self.tray() && std::env::var_os("GC_NO_TRAY").is_none() {
            self.as_mut().start_tray();
        }

        if std::env::var_os("GC_NO_SHORTCUTS").is_some() {
            return;
        }
        let fire_thread = self.qt_thread();
        let status_thread = self.qt_thread();
        std::thread::Builder::new()
            .name("shortcuts".into())
            .spawn(move || {
                shortcuts::listen(
                    move |id, status| {
                        let id = shortcuts::ALL.iter().find(|s| s.id == id).map(|s| s.id);
                        let Some(id) = id else { return };
                        let _ = status_thread.queue(move |mut obj: Pin<&mut qobject::Companion>| {
                            let mut rust = obj.as_mut().rust_mut();
                            match rust.shortcut_state.iter_mut().find(|(i, _)| *i == id) {
                                Some(slot) => slot.1 = status,
                                None => rust.shortcut_state.push((id, status)),
                            }
                            let json = shortcuts_json(&rust.shortcut_state);
                            obj.set_shortcuts(QString::from(&json));
                        });
                    },
                    move |id| {
                        let id = id.to_string();
                        crate::log::write("shortcut", &format!("pressed: {id}"));
                        let _ = fire_thread.queue(move |obj: Pin<&mut qobject::Companion>| match id.as_str() {
                            "lock" => obj.toggle_locked(),
                            "toggle" => obj.toggle_shown(),
                            other => obj.shortcut_pressed(QString::from(other)),
                        });
                    },
                )
            })
            .ok();
    }
}

impl qobject::Companion {
    fn toggle_locked(self: Pin<&mut Self>) {
        let locked = !*self.locked();
        self.set_locked(locked);
    }

    fn save_screen(self: Pin<&mut Self>, name: &QString) {
        let name: String = name.to_string().chars().filter(|c| !c.is_control()).take(64).collect();
        settings::change(|s| s.screen = name);
    }

    fn chosen_screen(&self) -> QString {
        QString::from(&settings::read(|s| s.screen.clone()))
    }

    fn set_autostart_to(mut self: Pin<&mut Self>, mode: &QString) {
        let mode = mode.to_string();
        let Some(file) = autostart_file() else { return };
        let done = match mode.as_str() {
            "hidden" | "visible" => file
                .parent()
                .map(std::fs::create_dir_all)
                .transpose()
                .and_then(|_| std::fs::write(&file, autostart_entry(mode == "hidden"))),
            "off" => match std::fs::remove_file(&file) {
                Err(e) if e.kind() != std::io::ErrorKind::NotFound => Err(e),
                _ => Ok(()),
            },
            _ => return,
        };
        if done.is_ok() {
            self.as_mut().set_autostart_mode(QString::from(&mode));
        }
    }

    fn set_show_on_game_on(self: Pin<&mut Self>, on: bool) {
        settings::change(|s| s.show_on_game = on);
        self.set_show_on_game(on);
    }

    fn set_tray_on(mut self: Pin<&mut Self>, on: bool) {
        settings::change(|s| s.tray = on);
        self.as_mut().set_tray(on);
        if on {
            self.as_mut().start_tray();
        } else {
            let mut rust = self.as_mut().rust_mut();
            rust.tray_generation += 1;
            if let Some(worker) = rust.tray_handle.take() {
                // Ends on the tray's worker; nothing to wait for here.
                worker.shutdown();
            }
        }
    }

    /// Puts the icon into the panel, on a thread of its own (it talks to
    /// the session bus first).
    fn start_tray(mut self: Pin<&mut Self>) {
        if self.rust().tray_handle.is_some() {
            return;
        }
        let generation = {
            let mut rust = self.as_mut().rust_mut();
            rust.tray_generation += 1;
            rust.tray_generation
        };
        let icons = crate::native::tray_icons();
        let (shown, locked) = (*self.shown(), *self.locked());
        let act_thread = std::sync::Mutex::new(self.qt_thread());
        let done_thread = self.qt_thread();
        let _ = std::thread::Builder::new().name("tray".into()).spawn(move || {
            let tray = tray::GcTray::new(shown, locked, icons, move |action| {
                if let Ok(thread) = act_thread.lock() {
                    let _ = thread.queue(move |obj: Pin<&mut qobject::Companion>| obj.tray_action(action));
                }
            });
            let started = tray::spawn(tray);
            let _ = done_thread.queue(move |mut obj: Pin<&mut qobject::Companion>| match started {
                Ok(handle) if obj.rust().tray_generation == generation && *obj.tray() => {
                    obj.as_mut().rust_mut().tray_handle = Some(tray::Worker::new(handle));
                    // The hub or the lock may have changed meanwhile.
                    obj.sync_tray();
                }
                Ok(handle) => drop(handle.shutdown()),
                Err(e) => eprintln!("game-companion: no tray icon: {e}"),
            });
        });
    }

    /// Brings the tray's menu and tooltip up to the hub and the lock.
    fn sync_tray(&self) {
        // Off the Qt thread: ksni's update waits for its own thread.
        let Some(worker) = self.rust().tray_handle.as_ref() else { return };
        worker.set(*self.shown(), *self.locked());
    }

    fn tray_action(mut self: Pin<&mut Self>, action: tray::Action) {
        match action {
            tray::Action::Launch(id) => {
                crate::log::write("games", &format!("start from the tray: {id}"));
                self.game_requested(QString::from(&id));
            }
            tray::Action::GamesTab => {
                self.as_mut().set_shown(true);
                self.games_requested();
            }
            tray::Action::ToggleShown => self.toggle_shown(),
            tray::Action::ToggleLocked => self.toggle_locked(),
            tray::Action::Settings => {
                self.as_mut().set_shown(true);
                self.settings_requested();
            }
            tray::Action::CheckUpdates => {
                self.as_mut().set_shown(true);
                self.updates_requested();
            }
            // As Settings' "Turn off": mpv and the capture helper end with
            // the app.
            tray::Action::OpenLog => crate::log::open_folder(),
            tray::Action::Quit => {
                crate::log::write("app", "quit: tray menu");
                crate::native::quit()
            }
        }
    }

    fn log(&self, area: &QString, text: &QString) {
        crate::log::write(&area.to_string(), &text.to_string());
    }

    fn open_log_folder(&self) {
        crate::log::open_folder();
    }

    fn log_tail(&self, lines: i32) -> QString {
        QString::from(&crate::log::tail(lines.clamp(1, 5000) as usize))
    }

    fn log_path(&self) -> QString {
        QString::from(&crate::log::clean(&crate::log::path().to_string_lossy()))
    }

    fn take_video(&self) -> QString {
        QString::from(&crate::browser_link::take_pending().unwrap_or_default())
    }

    fn brave_links(&self) -> bool {
        crate::browser_link::is_on()
    }

    fn set_brave_links(&self, on: bool) -> QString {
        let result = crate::browser_link::set_on(on);
        crate::log::write("brave", &format!("YouTube links from Brave {}: {result:?}", if on { "on" } else { "off" }));
        QString::from(&result.err().unwrap_or_default())
    }

    fn take_build(&self) -> QString {
        QString::from(&crate::browser_link::take_build())
    }

    fn brave_builds_ready(&self) -> QString {
        let result = crate::browser_link::extension_dir().and_then(|_| if crate::browser_link::is_on() { Ok(()) } else { crate::browser_link::set_on(true) });
        if let Err(e) = &result {
            crate::log::write("brave", &format!("builds from Brave: {e}"));
        }
        QString::from(&result.err().unwrap_or_default())
    }

    fn set_build_ask(&self, token: &QString) {
        if let Err(e) = crate::browser_link::set_build_ask(&token.to_string()) {
            crate::log::write("brave", &format!("update token: {e}"));
        }
    }

    fn brave_extension_dir(&self) -> QString {
        match crate::browser_link::extension_dir() {
            Ok(dir) => QString::from(&dir.to_string_lossy().into_owned()),
            Err(e) => {
                crate::log::write("brave", &format!("extension copy: {e}"));
                QString::default()
            }
        }
    }

    fn toggle_shown(self: Pin<&mut Self>) {
        // The lock stays as it is: hidden, the pinned things keep it.
        let shown = !*self.shown();
        self.set_shown(shown);
    }

    fn set_plugin(self: Pin<&mut Self>, id: &QString, on: bool, place: &QString) {
        let id = id.to_string();
        let place = place.to_string();
        if id.is_empty() || id.len() > 64 || !matches!(place.as_str(), "bar" | "hidden") {
            return;
        }
        let json = settings::change(|s| {
            s.plugins.insert(id, settings::PluginChoice { on, place });
            plugins_json(s)
        });
        self.set_plugins(QString::from(&json));
    }

    fn set_game_key(self: Pin<&mut Self>, game: &QString, key: &QString, action: &QString) {
        let (game, key, action) = (game.to_string(), key.to_string(), action.to_string());
        let known = shortcuts::ALL.iter().any(|s| s.id == key) || matches!(key.as_str(), "ring-inside" | "ring-outside");
        if !known || game.is_empty() || game.len() > 200 || action.is_empty() || action.len() > 400 {
            return;
        }
        let json = settings::change(|s| {
            s.game_keys.entry(game).or_default().insert(key, action);
            game_keys_json(s)
        });
        self.set_game_keys(QString::from(&json));
    }

    fn set_package(self: Pin<&mut Self>, id: &QString, load: bool) {
        let id = id.to_string();
        if id.is_empty() || id.len() > 64 {
            return;
        }
        let json = settings::change(|s| {
            s.packages.insert(id, load);
            plugins_json(s)
        });
        self.set_plugins(QString::from(&json));
    }

    fn toggle_pin(self: Pin<&mut Self>, id: &QString) {
        let id = id.to_string();
        if id.is_empty() {
            return;
        }
        let json = settings::change(|s| {
            if !s.pins.remove(&id) {
                s.pins.insert(id);
            }
            pins_json(&s.pins)
        });
        self.set_pins(QString::from(&json));
    }

    fn save_alpha(self: Pin<&mut Self>, alpha: f64) {
        let alpha = settings::clamp_alpha(alpha);
        settings::change(|s| s.alpha = alpha);
        self.set_alpha(alpha);
    }

    fn save_wheel_speed(self: Pin<&mut Self>, percent: i32) {
        let percent = settings::clamp_wheel_speed(percent);
        settings::change(|s| s.wheel_speed = percent);
        self.set_wheel_speed(percent as i32);
    }

    fn save_tone(self: Pin<&mut Self>, tone: &QString) {
        let tone = settings::known_tone(&tone.to_string());
        settings::change(|s| s.tone = tone.into());
        self.set_tone(QString::from(tone));
    }

    fn save_text_level(self: Pin<&mut Self>, level: f64) {
        let level = settings::clamp_text_level(level);
        settings::change(|s| s.text_level = level);
        self.set_text_level(level);
    }

    fn set_class_colours(mut self: Pin<&mut Self>, accent: &QString, light: &QString) {
        self.as_mut().set_class_accent(accent.clone());
        self.set_class_accent_light(light.clone());
    }

    fn save_accent_level(self: Pin<&mut Self>, level: f64) {
        let level = settings::clamp_text_level(level);
        settings::change(|s| s.accent_level = level);
        self.set_accent_level(level);
    }

    fn save_preset(self: Pin<&mut Self>, kind: &QString, index: i32, value: f64) {
        let Ok(index) = usize::try_from(index) else { return };
        if index > 2 {
            return;
        }
        match kind.to_string().as_str() {
            "alpha" => {
                let value = (settings::clamp_alpha(value) * 100.0).round() / 100.0;
                let json = settings::change(|s| {
                    s.alpha_presets[index] = value;
                    numbers_json(&s.alpha_presets)
                });
                self.set_alpha_presets(QString::from(&json));
            }
            "text" => {
                let value = (settings::clamp_text_level(value) * 100.0).round() / 100.0;
                let json = settings::change(|s| {
                    s.text_presets[index] = value;
                    numbers_json(&s.text_presets)
                });
                self.set_text_presets(QString::from(&json));
            }
            "accent" => {
                let value = (settings::clamp_text_level(value) * 100.0).round() / 100.0;
                let json = settings::change(|s| {
                    s.accent_presets[index] = value;
                    numbers_json(&s.accent_presets)
                });
                self.set_accent_presets(QString::from(&json));
            }
            _ => {}
        }
    }

    fn save_bar_offset(self: Pin<&mut Self>, offset: f64) {
        let bar = settings::change(|s| {
            s.bar = settings::BarSettings { offset, ..s.bar }.tidy();
            s.bar
        });
        self.set_bar_offset(bar.offset);
    }

    fn save_bar_scale(self: Pin<&mut Self>, scale: f64) {
        let bar = settings::change(|s| {
            s.bar = settings::BarSettings { scale, ..s.bar }.tidy();
            s.bar
        });
        self.set_bar_scale(bar.scale);
    }

    fn close_welcome(self: Pin<&mut Self>) {
        settings::change(|s| s.welcome = false);
        self.set_welcome(false);
    }

    fn open_panels(&self) -> QString {
        match settings::read(|s| s.open_panels.clone().map(|open| (open, s.dps_closed))) {
            Some((open, dps_closed)) => {
                QString::from(&serde_json::json!({ "open": open, "dpsClosed": dps_closed }).to_string())
            }
            None => QString::default(),
        }
    }

    fn save_open_panels(self: Pin<&mut Self>, open: &QString, dps_closed: bool) {
        let Ok(open) = serde_json::from_str::<Vec<String>>(&open.to_string()) else { return };
        let open: Vec<String> = open.into_iter().filter(|id| id.len() <= 40).take(40).collect();
        if settings::read(|s| s.open_panels.as_ref() == Some(&open) && s.dps_closed == dps_closed) {
            return;
        }
        settings::change(|s| {
            s.open_panels = Some(open);
            s.dps_closed = dps_closed;
        });
    }

    fn place_of(&self, id: &QString) -> QString {
        match settings::read(|s| s.places.get(&id.to_string()).copied()) {
            Some(p) => QString::from(&serde_json::json!({ "x": p.x, "y": p.y, "w": p.w, "grow": p.grow }).to_string()),
            None => QString::default(),
        }
    }

    fn save_place(self: Pin<&mut Self>, id: &QString, x: f64, y: f64, w: f64, grow: f64) {
        if ![x, y, w, grow].iter().all(|v| v.is_finite()) {
            return;
        }
        let place = Place { x: x.round(), y: y.round(), w: w.max(0.0).round(), grow: grow.max(0.0).round() };
        let id = id.to_string();
        if settings::read(|s| s.places.get(&id) == Some(&place)) {
            return;
        }
        settings::change(|s| {
            s.places.insert(id, place);
        });
    }

    fn save_layout(self: Pin<&mut Self>, name: &QString, open: &QString) -> bool {
        let Some(name) = settings::layout_name(&name.to_string()) else { return false };
        let open: Vec<String> = serde_json::from_str(&open.to_string()).unwrap_or_default();
        let json = settings::change(|s| {
            let layout = current_layout(s, open);
            s.layouts.insert(name, layout);
            layouts_json(&s.layouts)
        });
        self.set_layouts(QString::from(&json));
        true
    }

    fn load_layout(self: Pin<&mut Self>, name: &QString) -> QString {
        let name = name.to_string();
        let loaded = settings::change(|s| {
            let layout = s.layouts.get(&name)?.clone();
            Some(apply_layout(s, layout))
        });
        self.show_layout(loaded)
    }

    fn rename_layout(mut self: Pin<&mut Self>, name: &QString, new_name: &QString) -> bool {
        let name = name.to_string();
        let Some(new_name) = settings::layout_name(&new_name.to_string()) else { return false };
        let json = settings::change(|s| {
            if name == new_name || s.layouts.contains_key(&new_name) {
                return None;
            }
            let layout = s.layouts.remove(&name)?;
            // Games that load it keep loading it under its new name.
            for game_layout in s.games.layouts.values_mut() {
                if *game_layout == name {
                    *game_layout = new_name.clone();
                }
            }
            if s.desktop_layout == name {
                s.desktop_layout = new_name.clone();
            }
            s.layouts.insert(new_name, layout);
            Some((layouts_json(&s.layouts), s.desktop_layout.clone()))
        });
        match json {
            Some((json, desktop)) => {
                self.as_mut().set_layouts(QString::from(&json));
                self.set_desktop_layout(QString::from(&desktop));
                true
            }
            None => false,
        }
    }

    fn delete_layout(mut self: Pin<&mut Self>, name: &QString) {
        let name = name.to_string();
        let (json, desktop) = settings::change(|s| {
            s.layouts.remove(&name);
            s.games.layouts.retain(|_, l| *l != name);
            if s.desktop_layout == name {
                s.desktop_layout.clear();
            }
            (layouts_json(&s.layouts), s.desktop_layout.clone())
        });
        self.as_mut().set_layouts(QString::from(&json));
        self.set_desktop_layout(QString::from(&desktop));
    }

    fn keep_before_game(self: Pin<&mut Self>, game: &QString, open: &QString) {
        let game = game.to_string();
        let open: Vec<String> = serde_json::from_str(&open.to_string()).unwrap_or_default();
        settings::change(|s| {
            if s.before_game.is_none() || s.before_game_for != game {
                s.before_game = Some(current_layout(s, open));
                s.before_game_for = game;
            }
        });
    }

    fn back_from_game(self: Pin<&mut Self>) -> QString {
        let loaded = settings::change(|s| {
            s.before_game_for.clear();
            let before = s.before_game.take();
            // The desktop's layout wins over the arrangement from before.
            if let Some(desktop) = s.layouts.get(&s.desktop_layout).cloned() {
                return Some(apply_layout(s, desktop));
            }
            let layout = before?;
            s.layout_back.then(|| apply_layout(s, layout))
        });
        self.show_layout(loaded)
    }

    fn set_desktop(self: Pin<&mut Self>, name: &QString) {
        let name = name.to_string();
        let desktop = settings::change(|s| {
            s.desktop_layout = if s.layouts.contains_key(&name) { name } else { String::new() };
            s.desktop_layout.clone()
        });
        self.set_desktop_layout(QString::from(&desktop));
    }

    fn load_desktop(self: Pin<&mut Self>) -> QString {
        let loaded = settings::change(|s| {
            let desktop = s.layouts.get(&s.desktop_layout).cloned()?;
            Some(apply_layout(s, desktop))
        });
        self.show_layout(loaded)
    }

    fn set_layout_back_on(self: Pin<&mut Self>, on: bool) {
        settings::change(|s| s.layout_back = on);
        self.set_layout_back(on);
    }

    fn open_shortcut_settings(&self) -> bool {
        shortcuts::open_desktop_settings()
    }

    fn version(&self) -> QString {
        QString::from(&version_text())
    }
}

/// What a layout keeps, taken from the settings as they are now.
fn current_layout(s: &settings::Settings, open: Vec<String>) -> settings::Layout {
    settings::Layout {
        open,
        places: s.places.clone(),
        pins: s.pins.clone(),
        alpha: s.alpha,
        text_level: Some(s.text_level),
        accent_level: Some(s.accent_level),
        bar: Some(s.bar),
        opacities: Some(s.streams.video_opacity.clone()),
    }
}

/// What a loaded layout changed, for the properties.
struct Applied {
    open: Vec<String>,
    alpha: f64,
    text_level: f64,
    accent_level: f64,
    bar: settings::BarSettings,
    pins: String,
}

/// Takes a layout into the settings.
fn apply_layout(s: &mut settings::Settings, layout: settings::Layout) -> Applied {
    s.places = layout.places;
    s.pins = layout.pins;
    s.alpha = settings::clamp_alpha(layout.alpha);
    if let Some(level) = layout.text_level {
        s.text_level = settings::clamp_text_level(level);
    }
    if let Some(level) = layout.accent_level {
        s.accent_level = settings::clamp_text_level(level);
    }
    if let Some(bar) = layout.bar {
        s.bar = bar.tidy();
    }
    if let Some(opacities) = layout.opacities {
        s.streams.video_opacity.extend(opacities);
    }
    Applied {
        open: layout.open,
        alpha: s.alpha,
        text_level: s.text_level,
        accent_level: s.accent_level,
        bar: s.bar,
        pins: pins_json(&s.pins),
    }
}

impl qobject::Companion {
    /// Shows a loaded layout: properties, every panel placed again; the
    /// panels to open as a JSON list ("" when nothing was loaded).
    fn show_layout(mut self: Pin<&mut Self>, loaded: Option<Applied>) -> QString {
        let Some(a) = loaded else { return QString::default() };
        self.as_mut().set_alpha(a.alpha);
        self.as_mut().set_text_level(a.text_level);
        self.as_mut().set_accent_level(a.accent_level);
        self.as_mut().set_bar_offset(a.bar.offset);
        self.as_mut().set_bar_scale(a.bar.scale);
        self.as_mut().set_pins(QString::from(&a.pins));
        let revision = self.layout_revision().wrapping_add(1);
        self.as_mut().set_layout_revision(revision);
        QString::from(&serde_json::to_string(&a.open).unwrap_or_else(|_| "[]".into()))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn layouts_keep_video_opacities_and_old_ones_leave_them() {
        let mut s = settings::Settings::default();
        s.streams.video_opacity.insert("jellyfin".into(), 60);
        let kept = current_layout(&s, vec![]);
        s.streams.video_opacity.insert("jellyfin".into(), 100);
        s.streams.video_opacity.insert("chat".into(), 40);
        apply_layout(&mut s, kept);
        assert_eq!(s.streams.video_opacity.get("jellyfin"), Some(&60));
        assert_eq!(s.streams.video_opacity.get("chat"), Some(&40));
        let old: settings::Layout = serde_json::from_str(r#"{"alpha":0.5}"#).unwrap();
        apply_layout(&mut s, old);
        assert_eq!(s.streams.video_opacity.get("jellyfin"), Some(&60));
    }

    #[test]
    fn shortcuts_json_shows_suggested_keys_first() {
        let state = vec![("lock", shortcuts::Status::Bound(None)), ("toggle", shortcuts::Status::NoKey)];
        let v: serde_json::Value = serde_json::from_str(&shortcuts_json(&state)).unwrap();
        assert_eq!(v[0]["key"], "Alt+Q");
        assert_eq!(v[0]["state"], "suggested");
        assert_eq!(v[1]["key"], "");
        assert_eq!(v[1]["state"], "nokey");
    }

    #[test]
    fn autostart_entries_say_how_to_start() {
        assert_eq!(mode_of_entry(&autostart_entry(true)), "hidden");
        assert_eq!(mode_of_entry(&autostart_entry(false)), "visible");
        // The entry written before 0.6.0 starts hidden.
        let old = "[Desktop Entry]\nType=Application\nName=Game Companion\nComment=Starts hidden; shows when a game starts\nExec=game-companion --hidden\n";
        assert_eq!(mode_of_entry(old), "hidden");
        assert_eq!(mode_of_entry("[Desktop Entry]\nComment=--hidden\nExec=/usr/bin/game-companion\n"), "visible");
    }

    #[test]
    fn version_has_the_package_version() {
        assert!(version_text().starts_with(env!("CARGO_PKG_VERSION")));
    }
}
