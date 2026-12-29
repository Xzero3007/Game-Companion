//! The tray icon in KDE's panel while the app runs: a StatusNotifierItem
//! with a dbusmenu (ksni, over the same zbus the shortcuts use), so the
//! app needs no QtWidgets. Left click shows or hides the hub; the menu
//! starts a game (the "Games" submenu: favorites, the five played last,
//! every installed game), shows or hides the hub, locks or unlocks, opens
//! Settings, checks for updates and quits.
//!
//! ksni answers the panel on its own threads, which sleep on the D-Bus
//! socket while nothing happens. A click there only queues the action onto
//! the Qt thread (`act`). Everything is local D-Bus: nothing leaves the
//! computer.

use std::sync::{Arc, Mutex};

use ksni::blocking::TrayMethods;
use ksni::menu::{StandardItem, SubMenu};
use ksni::{Icon, MenuItem, ToolTip};

/// What a click in the tray asks for.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Action {
    /// Start this game (its id), as the Games tab does.
    Launch(String),
    /// Show the hub with the Games tab open.
    GamesTab,
    ToggleShown,
    ToggleLocked,
    Settings,
    CheckUpdates,
    OpenLog,
    Quit,
}

/// One line of the menu: a label and its action, or a separator (None).
pub type Entry = Option<(&'static str, Action)>;

/// The menu as it reads for the hub's state.
pub fn entries(shown: bool, locked: bool) -> Vec<Entry> {
    vec![
        Some((if shown { "Hide hub" } else { "Show hub" }, Action::ToggleShown)),
        Some((if locked { "Unlock" } else { "Lock" }, Action::ToggleLocked)),
        None,
        Some(("Settings", Action::Settings)),
        Some(("Check for updates", Action::CheckUpdates)),
        Some(("Open log folder", Action::OpenLog)),
        None,
        Some(("Quit", Action::Quit)),
    ]
}

/// One game in the "Games" submenu.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct GameLine {
    pub id: String,
    pub name: String,
    /// It runs now: shown, but not to be started again.
    pub running: bool,
}

/// The "Games" submenu's content: installed games that are not hidden.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct GamesMenu {
    /// By name.
    pub favorites: Vec<GameLine>,
    /// The others played last, newest first (at most `RECENT`).
    pub recent: Vec<GameLine>,
    /// Every one, by name.
    pub all: Vec<GameLine>,
}

/// How many games "Recently played" holds.
pub const RECENT: usize = 5;

/// The games as the Games object last told them, and the running worker's
/// channel: the Games object and the tray's owner are different objects.
static GAMES: Mutex<(GamesMenu, Option<std::sync::mpsc::Sender<Note>>)> = Mutex::new((GamesMenu { favorites: Vec::new(), recent: Vec::new(), all: Vec::new() }, None));

/// The games the menu shows now.
pub fn games() -> GamesMenu {
    GAMES.lock().unwrap_or_else(|p| p.into_inner()).0.clone()
}

/// New content for the "Games" submenu (from the Qt thread; returns at
/// once). The panel hears of it only when something changed.
pub fn set_games(menu: GamesMenu) {
    let mut held = GAMES.lock().unwrap_or_else(|p| p.into_inner());
    if held.0 == menu {
        return;
    }
    held.0 = menu;
    if let Some(notes) = &held.1 {
        let _ = notes.send(Note::Games);
    }
}

/// A label as dbusmenu wants it: a single "_" would mark an access key.
fn label(text: &str) -> String {
    text.replace('_', "__")
}

fn header<T>(text: &str) -> MenuItem<T> {
    StandardItem { label: text.into(), enabled: false, ..Default::default() }.into()
}

fn game_item(game: &GameLine, favorite: bool) -> MenuItem<GcTray> {
    let id = game.id.clone();
    StandardItem {
        label: if game.running { format!("{} (running)", label(&game.name)) } else { label(&game.name) },
        enabled: !game.running,
        icon_name: if favorite { "favorite".into() } else { String::new() },
        activate: Box::new(move |tray: &mut GcTray| (tray.act)(Action::Launch(id.clone()))),
        ..Default::default()
    }
    .into()
}

/// The "Games" submenu: favorites, the ones played last, all, the tab.
fn games_items(games: &GamesMenu) -> Vec<MenuItem<GcTray>> {
    let mut items = Vec::new();
    if !games.favorites.is_empty() {
        items.push(header("Favorites"));
        items.extend(games.favorites.iter().map(|g| game_item(g, true)));
        items.push(MenuItem::Separator);
    }
    if !games.recent.is_empty() {
        items.push(header("Recently played"));
        items.extend(games.recent.iter().map(|g| game_item(g, false)));
        items.push(MenuItem::Separator);
    }
    if !games.all.is_empty() {
        items.push(SubMenu { label: "All games".into(), submenu: games.all.iter().map(|g| game_item(g, false)).collect(), ..Default::default() }.into());
        items.push(MenuItem::Separator);
    }
    items.push(StandardItem { label: "Open Games tab".into(), activate: Box::new(|tray: &mut GcTray| (tray.act)(Action::GamesTab)), ..Default::default() }.into());
    items
}

/// The tooltip's second line.
pub fn state_text(shown: bool, locked: bool) -> String {
    format!(
        "{} · {}",
        if shown { "Hub shown" } else { "Hub hidden" },
        if locked { "locked (clicks go to the game)" } else { "unlocked" }
    )
}

/// The pictures in the sizes a panel asks for, from the icon set.
pub const SIZES: [i32; 6] = [16, 22, 24, 32, 48, 64];

pub struct GcTray {
    pub shown: bool,
    pub locked: bool,
    pub games: GamesMenu,
    icons: Vec<Icon>,
    act: Arc<dyn Fn(Action) + Send + Sync>,
}

impl GcTray {
    /// `icons`: (size, ARGB32 in network byte order) per size.
    pub fn new(shown: bool, locked: bool, icons: Vec<(i32, Vec<u8>)>, act: impl Fn(Action) + Send + Sync + 'static) -> Self {
        let icons = icons
            .into_iter()
            .filter(|(size, data)| *size > 0 && data.len() == (*size as usize).pow(2) * 4)
            .map(|(size, data)| Icon { width: size, height: size, data })
            .collect();
        Self { shown, locked, games: games(), icons, act: Arc::new(act) }
    }
}

/// The name the tray shows: the test build says what it is.
fn own_name() -> &'static str {
    if crate::updater::test_build() { "Game Companion Test" } else { "Game Companion" }
}

impl ksni::Tray for GcTray {
    fn id(&self) -> String {
        "game-companion".into()
    }

    fn title(&self) -> String {
        own_name().into()
    }

    fn icon_pixmap(&self) -> Vec<Icon> {
        self.icons.clone()
    }

    fn tool_tip(&self) -> ToolTip {
        ToolTip {
            title: own_name().into(),
            description: state_text(self.shown, self.locked),
            icon_name: String::new(),
            icon_pixmap: Vec::new(),
        }
    }

    fn activate(&mut self, _x: i32, _y: i32) {
        (self.act)(Action::ToggleShown);
    }

    fn menu(&self) -> Vec<MenuItem<Self>> {
        let games = SubMenu { label: "Games".into(), submenu: games_items(&self.games), ..Default::default() };
        let rest = entries(self.shown, self.locked).into_iter().map(|entry| match entry {
            Some((label, action)) => StandardItem {
                label: label.into(),
                activate: Box::new(move |tray: &mut GcTray| (tray.act)(action.clone())),
                ..Default::default()
            }
            .into(),
            None => MenuItem::Separator,
        });
        [games.into(), MenuItem::Separator].into_iter().chain(rest).collect()
    }

    /// The panel's tray went away (Plasma restarting): wait for it to come
    /// back rather than end.
    fn watcher_offline(&self, _reason: ksni::OfflineReason) -> bool {
        true
    }
}

pub type Handle = ksni::blocking::Handle<GcTray>;

/// Puts the icon into the panel. Blocks while it talks to the session bus:
/// call it off the Qt thread. With no tray in the panel yet (the app
/// started with the desktop before Plasma's panel), it waits for one.
pub fn spawn(tray: GcTray) -> Result<Handle, String> {
    tray.assume_sni_available(true).spawn().map_err(|e| e.to_string())
}

/// What the Qt thread tells the tray's worker.
enum Note {
    State { shown: bool, locked: bool },
    /// `GAMES` changed.
    Games,
    Shutdown,
}

/// What the worker hands to ksni: the newest state (None: as it was) and
/// whether the games changed.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Change {
    pub state: Option<(bool, bool)>,
    pub games: bool,
}

/// The tray as the Qt thread holds it: changes go to a worker thread that
/// owns ksni's handle, since `Handle::update` blocks until ksni's own
/// thread has taken the change (it must never hold up the Qt thread). The
/// worker sleeps on its channel; only the newest state waiting is sent.
pub struct Worker {
    notes: std::sync::mpsc::Sender<Note>,
    /// The Games object's news go to this one.
    hears_games: bool,
}

impl Worker {
    pub fn new(handle: Handle) -> Worker {
        let mut worker = Worker::with(move |change| match change {
            Some(change) => {
                let games = change.games.then(games);
                handle.update(|t| {
                    if let Some((shown, locked)) = change.state {
                        t.shown = shown;
                        t.locked = locked;
                    }
                    if let Some(games) = games {
                        t.games = games;
                    }
                });
            }
            None => drop(handle.shutdown()),
        });
        // From now on the Games object's news reach this worker; the games
        // may have changed since the tray was made.
        GAMES.lock().unwrap_or_else(|p| p.into_inner()).1 = Some(worker.notes.clone());
        worker.hears_games = true;
        let _ = worker.notes.send(Note::Games);
        worker
    }

    /// `apply` gets what changed, and None once to shut down.
    fn with(apply: impl Fn(Option<Change>) + Send + 'static) -> Worker {
        let (notes, rx) = std::sync::mpsc::channel::<Note>();
        let _ = std::thread::Builder::new().name("tray-update".into()).spawn(move || {
            while let Ok(first) = rx.recv() {
                // Everything waiting becomes one change; a shutdown wins.
                let mut change = Change { state: None, games: false };
                let mut next = Some(first);
                while let Some(note) = next {
                    match note {
                        Note::State { shown, locked } => change.state = Some((shown, locked)),
                        Note::Games => change.games = true,
                        Note::Shutdown => {
                            apply(None);
                            return;
                        }
                    }
                    next = rx.try_recv().ok();
                }
                apply(Some(change));
            }
        });
        Worker { notes, hears_games: false }
    }

    /// Hands the hub's and the lock's state on; returns at once.
    pub fn set(&self, shown: bool, locked: bool) {
        let _ = self.notes.send(Note::State { shown, locked });
    }

    /// Takes the icon out of the panel (on the worker); returns at once.
    pub fn shutdown(self) {
        if self.hears_games {
            GAMES.lock().unwrap_or_else(|p| p.into_inner()).1 = None;
        }
        let _ = self.notes.send(Note::Shutdown);
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use ksni::Tray;
    use std::sync::Mutex;

    fn labels(shown: bool, locked: bool) -> Vec<&'static str> {
        entries(shown, locked).into_iter().map(|e| e.map_or("-", |(l, _)| l)).collect()
    }

    #[test]
    fn the_worker_sends_the_newest_state_off_the_caller() {
        use std::sync::mpsc;
        use std::time::Duration;
        let (tx, rx) = mpsc::channel();
        let slow = Mutex::new(tx);
        let worker = Worker::with(move |note| {
            // As slow as a busy ksni thread: the caller must not wait.
            std::thread::sleep(Duration::from_millis(100));
            let _ = slow.lock().unwrap().send(note);
        });
        let start = std::time::Instant::now();
        worker.set(true, true);
        worker.set(false, true);
        worker.set(false, false);
        assert!(start.elapsed() < Duration::from_millis(50));
        // Waiting ones become one: the newest arrives, at most one before.
        let mut got = Vec::new();
        let newest = Some(Change { state: Some((false, false)), games: false });
        while got.last() != Some(&newest) {
            got.push(rx.recv_timeout(Duration::from_secs(2)).unwrap());
        }
        assert!(got.len() <= 2, "{got:?}");
        // News of the games ride along with a state, which stays as it was.
        let _ = worker.notes.send(Note::Games);
        assert_eq!(rx.recv_timeout(Duration::from_secs(2)).unwrap(), Some(Change { state: None, games: true }));
        worker.shutdown();
        assert_eq!(rx.recv_timeout(Duration::from_secs(2)).unwrap(), None);
    }

    #[test]
    fn menu_follows_the_state() {
        assert_eq!(labels(true, true), ["Hide hub", "Unlock", "-", "Settings", "Check for updates", "Open log folder", "-", "Quit"]);
        assert_eq!(labels(false, false), ["Show hub", "Lock", "-", "Settings", "Check for updates", "Open log folder", "-", "Quit"]);
        assert!(state_text(false, true).starts_with("Hub hidden"));
    }

    #[test]
    fn clicks_ask_for_their_action() {
        let seen = Arc::new(Mutex::new(Vec::new()));
        let log = seen.clone();
        let mut tray = GcTray::new(true, true, vec![(2, vec![0; 16]), (3, vec![0; 5])], move |a| log.lock().unwrap().push(a));
        assert_eq!(tray.icon_pixmap().len(), 1, "a picture of the wrong length is left out");
        tray.activate(0, 0);
        tray.games = GamesMenu::default();
        let menu = tray.menu();
        assert_eq!(menu.len(), 10, "Games and a separator come first");
        for item in &menu {
            if let MenuItem::Standard(item) = item {
                (item.activate)(&mut tray);
            }
        }
        assert_eq!(
            *seen.lock().unwrap(),
            [Action::ToggleShown, Action::ToggleShown, Action::ToggleLocked, Action::Settings, Action::CheckUpdates, Action::OpenLog, Action::Quit]
        );
    }

    fn line(id: &str, name: &str, running: bool) -> GameLine {
        GameLine { id: id.into(), name: name.into(), running }
    }

    /// The submenu as text: "[x]" disabled, "*" with the star, ">" a submenu.
    fn shape(items: &[MenuItem<GcTray>]) -> Vec<String> {
        items
            .iter()
            .map(|item| match item {
                MenuItem::Standard(i) => format!("{}{}{}", if i.enabled { "" } else { "[x]" }, if i.icon_name.is_empty() { "" } else { "*" }, i.label),
                MenuItem::SubMenu(m) => format!(">{} {}", m.label, m.submenu.len()),
                MenuItem::Separator => "-".into(),
                _ => "?".into(),
            })
            .collect()
    }

    #[test]
    fn the_games_submenu_lists_favorites_first_and_starts_a_game() {
        let seen = Arc::new(Mutex::new(Vec::new()));
        let log = seen.clone();
        let mut tray = GcTray::new(true, true, Vec::new(), move |a| log.lock().unwrap().push(a));
        tray.games = GamesMenu {
            favorites: vec![line("own:1", "AION 2", false), line("steam:2", "Path_of Exile 2", true)],
            recent: vec![line("steam:3", "Elden Ring", false)],
            all: vec![line("own:1", "AION 2", false), line("steam:3", "Elden Ring", false), line("steam:2", "Path_of Exile 2", true)],
        };
        let menu = tray.menu();
        let MenuItem::SubMenu(games) = &menu[0] else { panic!("Games comes first") };
        assert_eq!(games.label, "Games");
        assert_eq!(
            shape(&games.submenu),
            ["[x]Favorites", "*AION 2", "[x]*Path__of Exile 2 (running)", "-", "[x]Recently played", "Elden Ring", "-", ">All games 3", "-", "Open Games tab"]
        );
        for at in [1, 5, 9] {
            let MenuItem::Standard(item) = &games.submenu[at] else { panic!() };
            (item.activate)(&mut tray);
        }
        assert_eq!(*seen.lock().unwrap(), [Action::Launch("own:1".into()), Action::Launch("steam:3".into()), Action::GamesTab]);
        // No games yet: only the way to the tab.
        tray.games = GamesMenu::default();
        let MenuItem::SubMenu(games) = &tray.menu()[0] else { panic!() };
        assert_eq!(shape(&games.submenu), ["Open Games tab"]);
    }
}
