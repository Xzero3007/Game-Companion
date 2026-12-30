//! Steam games with an update, read from Steam's own files on this PC
//! (`appmanifest_<appid>.acf`; nothing is asked online, nothing written):
//! one Steam still has to load, one it is loading, or one that came since
//! the game was last played (MN, 2026-12-30). Heroic and Lutris keep no
//! such times. Steam writes a waiting update there once it knows of it, so
//! an update Steam has not heard of yet can't be seen.

use std::collections::BTreeMap;
use std::path::Path;

use serde_json::{json, Map, Value};

use crate::games::{self, parse_vdf, GamesSettings, Vdf};
use crate::shader_cache;

/// The manifest's StateFlags bits this needs.
const UPDATE_REQUIRED: u64 = 2;
const FULLY_INSTALLED: u64 = 4;
const UPDATE_RUNNING: u64 = 256;
const UPDATE_PAUSED: u64 = 512;
const UPDATE_STARTED: u64 = 1024;
const DOWNLOADING: u64 = 1_048_576;
const STAGING: u64 = 2_097_152;
const COMMITTING: u64 = 4_194_304;

#[derive(Debug, Clone, Default, PartialEq)]
pub struct State {
    /// An installed game's update is not in place yet.
    pub pending: bool,
    /// Steam works on it now.
    pub loading: bool,
    /// Bytes to load and loaded, as the manifest says (0 = not said).
    pub total: u64,
    pub done: u64,
    /// The last update (unix seconds; 0 = unknown).
    pub updated: u64,
    /// When Steam itself last started it (0 = never or not said): counts
    /// for games never started while the companion ran.
    pub played: u64,
}

/// By the game's id ("steam:<appid>").
pub type States = BTreeMap<String, State>;

fn state(app: &Vdf) -> State {
    let number = |key: &str| app.str(key).and_then(|t| t.trim().parse::<u64>().ok()).unwrap_or(0);
    let flags = number("StateFlags");
    let updated = number("LastUpdated");
    let working = flags & (UPDATE_RUNNING | DOWNLOADING | STAGING | COMMITTING) != 0;
    // A first install is no update.
    let installed = flags & FULLY_INSTALLED != 0 || updated > 0;
    let pending = installed && (working || flags & (UPDATE_REQUIRED | UPDATE_PAUSED | UPDATE_STARTED) != 0);
    State {
        pending,
        loading: pending && working && flags & UPDATE_PAUSED == 0,
        total: number("BytesToDownload"),
        done: number("BytesDownloaded"),
        updated,
        played: number("LastPlayed"),
    }
}

/// Every Steam game's state on this PC.
pub fn read(home: &Path) -> States {
    let mut states = States::new();
    for root in games::steam_roots(home) {
        for library in games::steam_libraries(&root) {
            let Ok(entries) = std::fs::read_dir(library.join("steamapps")) else { continue };
            for entry in entries.flatten() {
                let name = entry.file_name();
                let Some(appid) = name
                    .to_str()
                    .and_then(|n| n.strip_prefix("appmanifest_"))
                    .and_then(|n| n.strip_suffix(".acf"))
                    .and_then(|n| n.parse::<u32>().ok())
                else {
                    continue;
                };
                let id = format!("steam:{appid}");
                if states.contains_key(&id) {
                    continue;
                }
                let Ok(text) = std::fs::read_to_string(entry.path()) else { continue };
                if let Some(app) = parse_vdf(&text).get("AppState") {
                    states.insert(id, state(app));
                }
            }
        }
    }
    states
}

/// What the Games tab shows, by id; games without news are left out:
/// `pending`, `loading`, `bytes` still to load (0 = unknown), `percent`
/// (-1 = unknown), `updated`, `fresh` (updated since it was last played;
/// never for a game not played yet) and `shaders` (CLEAR SHADERS: the game
/// was updated since its shaders were last cleared, and has been played;
/// it stays until a clear, also after playing, for the games `shader_hint`
/// is on for).
pub fn json(states: &States, settings: &GamesSettings) -> String {
    let mut out = Map::new();
    for (id, s) in states {
        let played = settings.last_played.get(id).copied().unwrap_or(0).max(s.played);
        let fresh = !s.pending && played > 0 && s.updated > played;
        let own_store = id.strip_prefix("steam:").and_then(|a| a.parse().ok()).is_some_and(shader_cache::has_own_store);
        let cleared = settings.shader_cleared.get(id).copied().unwrap_or(0);
        let shaders = !s.pending && played > 0 && s.updated > cleared && shader_hint(settings, id);
        if !s.pending && !fresh && !shaders {
            continue;
        }
        let percent = if s.loading && s.total > 0 && s.done > 0 { (s.done.min(s.total) * 100 / s.total) as i64 } else { -1 };
        out.insert(
            id.clone(),
            json!({
                "pending": s.pending,
                "loading": s.loading,
                "bytes": s.total.saturating_sub(s.done),
                "percent": percent,
                "updated": s.updated,
                "fresh": fresh,
                "ownStore": own_store,
                "shaders": shaders,
            }),
        );
    }
    Value::Object(out).to_string()
}

/// Whether CLEAR SHADERS stays after an update until the shaders are
/// cleared: as the person set it, else on for games with a store of their
/// own (Path of Exile 1 and 2).
pub fn shader_hint(settings: &GamesSettings, id: &str) -> bool {
    settings.shader_hint.get(id).copied().unwrap_or_else(|| {
        id.strip_prefix("steam:").and_then(|a| a.parse().ok()).is_some_and(shader_cache::has_own_store)
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    fn of(flags: u64, updated: u64, total: u64, done: u64) -> State {
        let text = format!(
            "\"AppState\" {{ \"StateFlags\" \"{flags}\" \"LastUpdated\" \"{updated}\" \"BytesToDownload\" \"{total}\" \"BytesDownloaded\" \"{done}\" }}"
        );
        state(parse_vdf(&text).get("AppState").unwrap())
    }

    #[test]
    fn tells_a_waiting_a_loading_and_a_finished_update() {
        // Up to date, bytes left standing from the last update.
        assert!(!of(4, 100, 50, 50).pending);
        let waiting = of(6, 100, 50, 0);
        assert!(waiting.pending && !waiting.loading);
        let loading = of(1_048_576 + 1024 + 6, 100, 50, 20);
        assert!(loading.pending && loading.loading);
        let paused = of(512 + 6, 100, 50, 20);
        assert!(paused.pending && !paused.loading);
        // Started before, not running now.
        assert!(of(1026, 100, 50, 0).pending);
        // The first install, and a running game.
        assert!(!of(1026, 0, 50, 0).pending);
        assert!(!of(4 + 64, 100, 0, 0).pending);
    }

    #[test]
    fn the_shader_hint_stays_until_a_clear() {
        let id = "steam:2694490".to_string();
        let mut states = States::from([(id.clone(), of(4, 1000, 0, 0)), ("steam:10".into(), of(4, 1000, 0, 0))]);
        let mut settings = GamesSettings::default();
        let read = |states: &States, settings: &GamesSettings| serde_json::from_str::<Value>(&json(states, settings)).unwrap();
        assert_eq!(read(&states, &settings), json!({}), "never played: no news");
        settings.last_played.insert(id.clone(), 500);
        settings.last_played.insert("steam:10".into(), 500);
        let now = read(&states, &settings);
        assert_eq!(now[&id]["shaders"], true);
        assert_eq!(now["steam:10"]["fresh"], true);
        assert_eq!(now["steam:10"]["shaders"], false, "no store of its own, not switched on");
        settings.shader_cleared.insert(id.clone(), 1100);
        let now = read(&states, &settings);
        assert_eq!(now[&id]["shaders"], false);
        assert_eq!(now[&id]["fresh"], true);
        // Played after the update: no longer fresh, CLEAR SHADERS stays
        // until a clear (MN, 2026-12-30).
        settings.shader_cleared.remove(&id);
        settings.last_played.insert(id.clone(), 1200);
        let now = read(&states, &settings);
        assert_eq!(now[&id]["fresh"], false);
        assert_eq!(now[&id]["shaders"], true);
        settings.shader_cleared.insert(id.clone(), 1300);
        assert!(read(&states, &settings).get(&id).is_none());
        // Switched off for PoE 2, on for another game.
        settings.shader_cleared.remove(&id);
        settings.shader_hint.insert(id.clone(), false);
        assert!(read(&states, &settings).get(&id).is_none());
        settings.shader_hint.insert("steam:10".into(), true);
        settings.last_played.insert("steam:10".into(), 1200);
        assert_eq!(read(&states, &settings)["steam:10"]["shaders"], true);
        settings.shader_hint.clear();
        settings.last_played.insert(id.clone(), 1200);
        // Played, but never while the companion ran: Steam's own time counts.
        let steams = States::from([(id.clone(), State { played: 500, ..of(4, 1000, 0, 0) })]);
        assert_eq!(read(&steams, &GamesSettings::default())[&id]["shaders"], true);
        states.insert(id.clone(), of(1_048_576 + 6, 1000, 200, 50));
        let now = read(&states, &settings);
        assert_eq!(now[&id]["percent"], 25);
        assert_eq!(now[&id]["bytes"], 150);
    }

    #[test]
    fn reads_every_library() {
        let home = std::env::temp_dir().join(format!("gc-updates-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&home);
        let apps = home.join(".local/share/Steam/steamapps");
        std::fs::create_dir_all(&apps).unwrap();
        std::fs::write(apps.join("appmanifest_10.acf"), "\"AppState\" { \"StateFlags\" \"6\" \"LastUpdated\" \"9\" }").unwrap();
        std::fs::write(apps.join("appmanifest_x.acf"), "nonsense").unwrap();
        let states = read(&home);
        assert_eq!(states.len(), 1);
        assert!(states["steam:10"].pending);
        std::fs::remove_dir_all(&home).unwrap();
    }
}
