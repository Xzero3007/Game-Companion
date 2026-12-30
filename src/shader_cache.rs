//! A Steam game's shader caches, measured and emptied on the person's
//! click (Games → a game → LAUNCH → SHADER CACHE; MN, 2026-12-30).
//!
//! Only shader caches, never settings or saves: Steam's per-game
//! `steamapps/shadercache/<appid>` (Fossilize, the driver's and Proton's
//! caches when Steam keeps them there), vkd3d-proton's and DXVK's cache
//! files in the game's folder, and for Path of Exile 1 and 2 the game's
//! own shader stores in its Proton prefix (`AppData/Local` and
//! `AppData/Roaming` → "Path of Exile 2": `Shaders`, `Pipelines`,
//! `ShaderCache*`, and their `.tmp` leftovers). NVIDIA's cache in the home
//! folder is shared by every game and stays.
//!
//! Every path is built from fixed parts below a Steam library; links are
//! never followed (a link is removed as a link, its target stays).
//! Nothing is emptied while the game, its Proton prefix or Steam's shader
//! processing for it runs.

use std::path::{Path, PathBuf};

use crate::games::{self, parse_vdf};

/// Path of Exile 2 and Path of Exile: their own shader stores' folder
/// name under the prefix's AppData.
const OWN_STORES: [(u32, &str); 2] = [(2_694_490, "Path of Exile 2"), (238_960, "Path of Exile")];

/// NVIDIA's shared shader cache, used by every game that has no cache of
/// its own (`$XDG_CACHE_HOME/nvidia/GLCache`, else `~/.cache/...`).
pub fn shared_nvidia(home: &Path, xdg_cache: Option<&str>) -> PathBuf {
    let base = xdg_cache.filter(|p| p.starts_with('/')).map(PathBuf::from).unwrap_or_else(|| home.join(".cache"));
    base.join("nvidia/GLCache")
}

/// What NVIDIA's shared cache takes (0 when there is none).
pub fn shared_nvidia_bytes(path: &Path) -> u64 {
    size_of(path)
}

/// Whether the driver already keeps this game's shaders apart, in Steam's
/// `shadercache/<appid>/nvidiav1` (Steam's pre-caching, or
/// PROTON_LOCAL_SHADER_CACHE=1 having run once).
pub fn has_own_driver_cache(install: &Install, appid: u32) -> bool {
    let dir = install.library.join("steamapps/shadercache").join(appid.to_string()).join("nvidiav1");
    std::fs::read_dir(dir).is_ok_and(|mut d| d.next().is_some())
}

/// Whether the game keeps a shader store of its own that this knows.
pub fn has_own_store(appid: u32) -> bool {
    OWN_STORES.iter().any(|(id, _)| *id == appid)
}

/// One place a cache is kept.
#[derive(Debug, Clone, PartialEq)]
pub struct Item {
    pub path: PathBuf,
    /// "steam", "game" (the game's own store) or "translation"
    /// (vkd3d-proton, DXVK).
    pub kind: &'static str,
    pub bytes: u64,
}

/// Where a Steam game is: its library and the name of its folder.
#[derive(Debug, Clone, PartialEq)]
pub struct Install {
    pub library: PathBuf,
    pub installdir: String,
    /// The manifest's `LastUpdated` (unix seconds; 0 when unknown).
    pub updated: u64,
}

/// Finds the game's library from its `appmanifest_<appid>.acf`.
pub fn install(home: &Path, appid: u32) -> Option<Install> {
    let mut seen = Vec::new();
    for root in games::steam_roots(home) {
        for library in games::steam_libraries(&root) {
            let library = library.canonicalize().unwrap_or(library);
            if seen.contains(&library) {
                continue;
            }
            seen.push(library.clone());
            let file = library.join(format!("steamapps/appmanifest_{appid}.acf"));
            let Ok(text) = std::fs::read_to_string(&file) else { continue };
            let acf = parse_vdf(&text);
            let Some(state) = acf.get("AppState") else { continue };
            let installdir = state.str("installdir").unwrap_or("").trim().to_string();
            let updated = state.str("LastUpdated").and_then(|t| t.trim().parse().ok()).unwrap_or(0);
            return Some(Install { library, installdir, updated });
        }
    }
    None
}

/// A name that is one plain folder name (no separators, not "." or "..").
fn plain_name(name: &str) -> bool {
    !name.is_empty() && name != "." && name != ".." && !name.contains(['/', '\\', '\0'])
}

/// The game's own shader stores: these names directly in its AppData
/// folder (with or without ".tmp").
fn own_store_name(name: &str) -> bool {
    let base = name.strip_suffix(".tmp").unwrap_or(name);
    base == "Shaders" || base == "Pipelines" || (base.starts_with("ShaderCache") && plain_name(base))
}

/// vkd3d-proton's and DXVK's cache files in the game's folder.
fn translation_cache_name(name: &str) -> bool {
    name.starts_with("vkd3d-proton.cache") || name.ends_with(".dxvk-cache")
}

/// What a path takes on disk, without following links (a link counts as
/// nothing).
fn size_of(path: &Path) -> u64 {
    let Ok(meta) = std::fs::symlink_metadata(path) else { return 0 };
    if meta.file_type().is_symlink() {
        return 0;
    }
    if !meta.is_dir() {
        return meta.len();
    }
    let mut total = 0;
    let mut stack = vec![path.to_path_buf()];
    while let Some(dir) = stack.pop() {
        let Ok(entries) = std::fs::read_dir(&dir) else { continue };
        for entry in entries.flatten() {
            let Ok(kind) = entry.file_type() else { continue };
            if kind.is_symlink() {
                continue;
            }
            if kind.is_dir() {
                stack.push(entry.path());
            } else if let Ok(m) = entry.metadata() {
                total += m.len();
            }
        }
    }
    total
}

/// Entries directly in `dir` whose names pass `keep` (only folders, or
/// links, when `folders`).
fn entries_in(dir: &Path, keep: fn(&str) -> bool, folders: bool) -> Vec<PathBuf> {
    let mut found: Vec<PathBuf> = std::fs::read_dir(dir)
        .into_iter()
        .flat_map(|d| d.flatten())
        .filter(|e| e.file_name().to_str().is_some_and(keep))
        .filter(|e| !folders || e.file_type().is_ok_and(|t| t.is_dir() || t.is_symlink()))
        .map(|e| e.path())
        .collect();
    found.sort();
    found
}

/// Every cache the game has now, with its size.
pub fn items(install: &Install, appid: u32) -> Vec<Item> {
    let mut out = Vec::new();
    let mut add = |path: PathBuf, kind: &'static str| {
        if std::fs::symlink_metadata(&path).is_ok() {
            let bytes = size_of(&path);
            out.push(Item { path, kind, bytes });
        }
    };
    let steamapps = install.library.join("steamapps");
    add(steamapps.join("shadercache").join(appid.to_string()), "steam");
    if plain_name(&install.installdir) {
        for path in entries_in(&steamapps.join("common").join(&install.installdir), translation_cache_name, false) {
            add(path, "translation");
        }
    }
    if let Some((_, folder)) = OWN_STORES.iter().find(|(id, _)| *id == appid) {
        let appdata = steamapps.join("compatdata").join(appid.to_string()).join("pfx/drive_c/users/steamuser/AppData");
        for side in ["Local", "Roaming"] {
            for path in entries_in(&appdata.join(side).join(folder), own_store_name, true) {
                add(path, "game");
            }
        }
    }
    out
}

/// Why the caches can't be emptied now ("" = they can): the game, its
/// prefix (wineserver, Proton) or Steam's shader processing for it runs.
pub fn busy(proc_root: &Path, install: &Install, appid: u32) -> String {
    let own_pid = std::process::id().to_string();
    let game_dir = plain_name(&install.installdir).then(|| format!("/steamapps/common/{}/", install.installdir));
    let marks_game = [format!("AppId={appid}"), format!("/compatdata/{appid}/")];
    let marks_steam = format!("/shadercache/{appid}");
    let prefix_env = format!("/compatdata/{appid}");
    let mut steam_processing = false;
    for entry in std::fs::read_dir(proc_root).into_iter().flat_map(|d| d.flatten()) {
        let name = entry.file_name();
        let Some(pid) = name.to_str() else { continue };
        if pid.is_empty() || !pid.bytes().all(|b| b.is_ascii_digit()) || pid == own_pid {
            continue;
        }
        let dir = entry.path();
        let cmdline = std::fs::read(dir.join("cmdline")).map(|b| String::from_utf8_lossy(&b).replace('\0', " ")).unwrap_or_default();
        if cmdline.contains(&marks_steam) {
            steam_processing = true;
            continue;
        }
        let game = marks_game.iter().any(|m| cmdline.contains(m.as_str()))
            || game_dir.as_deref().is_some_and(|d| cmdline.contains(d))
            || std::fs::read(dir.join("environ")).is_ok_and(|env| {
                env.split(|b| *b == 0).any(|var| {
                    let var = String::from_utf8_lossy(var);
                    ["STEAM_COMPAT_DATA_PATH=", "WINEPREFIX="].iter().any(|k| {
                        var.strip_prefix(k).is_some_and(|v| {
                            let v = v.trim_end_matches('/');
                            v.ends_with(&prefix_env) || v.ends_with(&format!("{prefix_env}/pfx"))
                        })
                    })
                })
            });
        if game {
            return "Close the game first".into();
        }
    }
    if steam_processing {
        return "Steam is processing this game's shaders: try again when it is done".into();
    }
    String::new()
}

/// Removes one cache: a folder with all in it (file by file, so the
/// bytes done can be told; links removed as links), a file, or a link.
/// `done` gets the bytes removed so far within this cache.
fn remove(item: &Item, done: &mut dyn FnMut(u64)) -> std::io::Result<u64> {
    let meta = std::fs::symlink_metadata(&item.path)?;
    if !meta.is_dir() {
        std::fs::remove_file(&item.path)?;
        let n = if meta.file_type().is_symlink() { 0 } else { meta.len() };
        done(n);
        return Ok(n);
    }
    let mut removed = 0;
    let mut dirs = vec![item.path.clone()];
    let mut stack = vec![item.path.clone()];
    while let Some(dir) = stack.pop() {
        for entry in std::fs::read_dir(&dir)?.flatten() {
            let kind = entry.file_type()?;
            if kind.is_dir() {
                dirs.push(entry.path());
                stack.push(entry.path());
                continue;
            }
            let n = if kind.is_symlink() { 0 } else { entry.metadata().map(|m| m.len()).unwrap_or(0) };
            std::fs::remove_file(entry.path())?;
            removed += n;
            done(removed);
        }
    }
    // Deepest first; anything left (made meanwhile) goes with the folder.
    for dir in dirs.iter().rev() {
        if std::fs::remove_dir(dir).is_err() {
            std::fs::remove_dir_all(dir)?;
        }
    }
    Ok(removed)
}

/// Empties every cache in `items`. `progress` gets the bytes removed so
/// far of all. Returns the bytes freed and the paths that could not be
/// removed (with why).
pub fn clear(items: &[Item], progress: &mut dyn FnMut(u64)) -> (u64, Vec<String>) {
    let mut freed = 0;
    let mut failed = Vec::new();
    for item in items {
        let before = freed;
        match remove(item, &mut |n| progress(before + n)) {
            Ok(n) => freed += n,
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => {}
            Err(e) => failed.push(format!("{}: {e}", item.path.display())),
        }
    }
    (freed, failed)
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::fs;

    fn temp(name: &str) -> PathBuf {
        let dir = std::env::temp_dir().join(format!("gc-shader-{}-{name}", std::process::id()));
        let _ = fs::remove_dir_all(&dir);
        fs::create_dir_all(&dir).unwrap();
        dir
    }

    fn write(path: &Path, bytes: usize) {
        fs::create_dir_all(path.parent().unwrap()).unwrap();
        fs::write(path, vec![b'x'; bytes]).unwrap();
    }

    /// A Steam folder with PoE 2 installed and its caches.
    fn steam(home: &Path) -> PathBuf {
        let root = home.join(".local/share/Steam");
        let apps = root.join("steamapps");
        fs::create_dir_all(&apps).unwrap();
        fs::write(
            apps.join("appmanifest_2694490.acf"),
            "\"AppState\"\n{\n\t\"appid\"\t\t\"2694490\"\n\t\"name\"\t\t\"Path of Exile 2\"\n\t\"installdir\"\t\t\"Path of Exile 2\"\n\t\"LastUpdated\"\t\t\"1767000000\"\n}\n",
        )
        .unwrap();
        write(&apps.join("shadercache/2694490/nvidiav1/GLCache/a/b.bin"), 100);
        write(&apps.join("shadercache/2694490/fozpipelinesv6/steam_pipeline_cache.foz"), 50);
        write(&apps.join("shadercache/999/other.foz"), 7);
        let game = apps.join("common/Path of Exile 2");
        write(&game.join("vkd3d-proton.cache"), 30);
        write(&game.join("vkd3d-proton.cache.write"), 3);
        write(&game.join("PathOfExileSteam.exe"), 9);
        write(&game.join("Bundles2/_.index.bin"), 9);
        let appdata = apps.join("compatdata/2694490/pfx/drive_c/users/steamuser/AppData");
        let local = appdata.join("Local/Path of Exile 2");
        write(&local.join("Shaders/data.mdb"), 10);
        write(&local.join("Pipelines/data.mdb"), 10);
        write(&local.join("Shaders.tmp/data.mdb"), 4);
        let roaming = appdata.join("Roaming/Path of Exile 2");
        write(&roaming.join("ShaderCacheD3D12/0001.bin"), 20);
        write(&roaming.join("ShaderCacheVulkan.tmp/0001.bin"), 2);
        write(&roaming.join("production_Config.ini"), 5);
        write(&roaming.join("ShaderCacheNotes.txt"), 1);
        write(&roaming.join("loot.filter"), 5);
        root
    }

    #[test]
    fn finds_and_measures_only_shader_caches() {
        let home = temp("home1");
        steam(&home);
        let install = install(&home, 2_694_490).unwrap();
        assert_eq!(install.installdir, "Path of Exile 2");
        assert_eq!(install.updated, 1_767_000_000);
        let list = items(&install, 2_694_490);
        let names: Vec<String> = list
            .iter()
            .map(|i| i.path.strip_prefix(&install.library).unwrap().to_string_lossy().replace("steamapps/compatdata/2694490/pfx/drive_c/users/steamuser/AppData/", ""))
            .collect();
        assert_eq!(
            names,
            [
                "steamapps/shadercache/2694490",
                "steamapps/common/Path of Exile 2/vkd3d-proton.cache",
                "steamapps/common/Path of Exile 2/vkd3d-proton.cache.write",
                "Local/Path of Exile 2/Pipelines",
                "Local/Path of Exile 2/Shaders",
                "Local/Path of Exile 2/Shaders.tmp",
                "Roaming/Path of Exile 2/ShaderCacheD3D12",
                "Roaming/Path of Exile 2/ShaderCacheVulkan.tmp",
            ]
        );
        assert_eq!(list[0].bytes, 150);
        assert_eq!(list.iter().map(|i| i.bytes).sum::<u64>(), 150 + 33 + 24 + 22);
    }

    #[test]
    fn clearing_keeps_settings_saves_and_other_games() {
        let home = temp("home2");
        let root = steam(&home);
        let install = install(&home, 2_694_490).unwrap();
        let mut seen = Vec::new();
        let (freed, failed) = clear(&items(&install, 2_694_490), &mut |n| seen.push(n));
        assert!(failed.is_empty(), "{failed:?}");
        assert_eq!(freed, 229);
        assert!(seen.windows(2).all(|w| w[0] <= w[1]), "{seen:?}");
        assert_eq!(seen.last(), Some(&229));
        assert!(items(&install, 2_694_490).is_empty());
        let apps = root.join("steamapps");
        let roaming = apps.join("compatdata/2694490/pfx/drive_c/users/steamuser/AppData/Roaming/Path of Exile 2");
        assert!(roaming.join("production_Config.ini").is_file());
        assert!(roaming.join("loot.filter").is_file());
        assert!(roaming.join("ShaderCacheNotes.txt").is_file());
        assert!(apps.join("shadercache/999/other.foz").is_file());
        assert!(apps.join("common/Path of Exile 2/PathOfExileSteam.exe").is_file());
        assert!(apps.join("common/Path of Exile 2/Bundles2/_.index.bin").is_file());
    }

    #[test]
    fn links_are_removed_as_links_never_followed() {
        let home = temp("home3");
        let root = steam(&home);
        let outside = home.join("keep");
        write(&outside.join("precious.txt"), 11);
        let cache = root.join("steamapps/shadercache/2694490");
        fs::remove_dir_all(&cache).unwrap();
        std::os::unix::fs::symlink(&outside, &cache).unwrap();
        let local = root.join("steamapps/compatdata/2694490/pfx/drive_c/users/steamuser/AppData/Local/Path of Exile 2/Shaders");
        std::os::unix::fs::symlink(&outside, local.join("inner")).unwrap();
        let install = install(&home, 2_694_490).unwrap();
        let list = items(&install, 2_694_490);
        assert_eq!(list[0].bytes, 0);
        let (_, failed) = clear(&list, &mut |_| {});
        assert!(failed.is_empty(), "{failed:?}");
        assert!(fs::symlink_metadata(&cache).is_err());
        assert!(outside.join("precious.txt").is_file());
    }

    #[test]
    fn other_games_have_no_own_stores_and_odd_folders_are_refused() {
        let home = temp("home4");
        let root = steam(&home);
        let apps = root.join("steamapps");
        write(&apps.join("compatdata/10/pfx/drive_c/users/steamuser/AppData/Local/Path of Exile 2/Shaders/x"), 1);
        fs::write(apps.join("appmanifest_10.acf"), "\"AppState\" { \"appid\" \"10\" \"installdir\" \"..\" }").unwrap();
        let install = install(&home, 10).unwrap();
        assert!(items(&install, 10).is_empty());
        assert!(super::install(&home, 11).is_none());
    }

    #[test]
    fn finds_nvidias_shared_cache_and_the_games_own() {
        let home = temp("nv");
        steam(&home);
        assert_eq!(shared_nvidia(&home, None), home.join(".cache/nvidia/GLCache"));
        assert_eq!(shared_nvidia(&home, Some("/x/cache")), PathBuf::from("/x/cache/nvidia/GLCache"));
        assert_eq!(shared_nvidia(&home, Some("rel")), home.join(".cache/nvidia/GLCache"));
        assert_eq!(shared_nvidia_bytes(&shared_nvidia(&home, None)), 0);
        write(&home.join(".cache/nvidia/GLCache/a1/b2/x.bin"), 40);
        write(&home.join(".cache/nvidia/GLCache/c3/d4/y.toc"), 2);
        assert_eq!(shared_nvidia_bytes(&shared_nvidia(&home, None)), 42);
        let install = install(&home, 2_694_490).unwrap();
        // The test library's shadercache has nvidiav1/GLCache with a file.
        assert!(has_own_driver_cache(&install, 2_694_490));
        fs::remove_dir_all(install.library.join("steamapps/shadercache/2694490/nvidiav1")).unwrap();
        assert!(!has_own_driver_cache(&install, 2_694_490));
    }

    fn process(proc_root: &Path, pid: u32, cmdline: &str, environ: &str) {
        let dir = proc_root.join(pid.to_string());
        fs::create_dir_all(&dir).unwrap();
        fs::write(dir.join("cmdline"), cmdline.replace(' ', "\0")).unwrap();
        fs::write(dir.join("environ"), environ.replace(' ', "\0")).unwrap();
    }

    #[test]
    fn refuses_while_the_game_or_steams_processing_runs() {
        let home = temp("home5");
        steam(&home);
        let install = install(&home, 2_694_490).unwrap();
        let proc_root = temp("proc_root6");
        process(&proc_root, 100, "/usr/bin/bash", "HOME=/home/mn");
        process(&proc_root, 101, "steam -silent", "HOME=/home/mn");
        process(&proc_root, 102, "reaper SteamLaunch AppId=10 -- game", "");
        assert_eq!(busy(&proc_root, &install, 2_694_490), "");

        process(&proc_root, 200, "fossilize_replay /x/steamapps/shadercache/2694490/fozpipelinesv6/a.foz", "");
        assert!(busy(&proc_root, &install, 2_694_490).starts_with("Steam is processing"));

        process(&proc_root, 300, "wineserver", "WINEPREFIX=/x/steamapps/compatdata/2694490/pfx/");
        assert_eq!(busy(&proc_root, &install, 2_694_490), "Close the game first");
        fs::remove_dir_all(proc_root.join("300")).unwrap();
        process(&proc_root, 301, "Z:\\x\\steamapps\\common\\Path of Exile 2\\PathOfExileSteam.exe /x/steamapps/common/Path of Exile 2/", "");
        assert_eq!(busy(&proc_root, &install, 2_694_490), "Close the game first");
        fs::remove_dir_all(proc_root.join("301")).unwrap();
        process(&proc_root, 302, "reaper SteamLaunch AppId=2694490 -- x", "");
        assert_eq!(busy(&proc_root, &install, 2_694_490), "Close the game first");
    }
}
