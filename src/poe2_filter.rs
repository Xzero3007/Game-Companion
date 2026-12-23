//! PoE 2's loot filter helper (MN, 2026-12-23): why an item is shown or
//! hidden by the person's filter, and a rule of their own on top of it. The
//! filter file is the only thing of the game ever written: a copy is kept
//! first, only the part between Game Companion's two marks is changed, and
//! the last change can be undone. Read as the game reads it: from the top,
//! the first block that fits wins (`Continue` goes on).

use std::path::{Path, PathBuf};
use std::time::UNIX_EPOCH;

use serde::{Deserialize, Serialize};
use serde_json::Value;

const BEGIN: &str = "#=== Game Companion: your own rules (changed by Game Companion) ===";
const END: &str = "#=== Game Companion: end ===";
/// How many copies of a filter are kept (besides the very first one).
const KEEP: usize = 30;

/// What is known of a copied item, as the filter sees it on the ground.
#[derive(Debug, Clone, Default, Deserialize)]
#[serde(default)]
pub struct Item {
    pub class: String,
    pub base: String,
    pub rarity: String,
    pub level: i64,
    pub quality: i64,
    pub sockets: i64,
    pub stack: i64,
    pub tier: i64,
    pub gem: i64,
    pub corrupted: bool,
}

/// How an item lies on the ground.
#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Look {
    pub show: bool,
    pub size: i64,
    /// "#rrggbb" or "#rrggbbaa" (alpha last), "" for the game's own.
    pub text: String,
    pub ground: String,
    pub border: String,
    /// The game's alert sound, 1 to 16 (0: none), or a file's name.
    pub sound: i64,
    pub file: String,
    pub icon: String,
    pub beam: String,
}

/// What the filter does with an item.
#[derive(Debug, Clone, Default, Serialize)]
pub struct Verdict {
    pub look: Look,
    /// The line the deciding block starts on (0: none fits).
    pub line: usize,
    /// The comment beside or over that block, else its conditions.
    pub why: String,
    /// The rule is one of Game Companion's.
    pub own: bool,
    /// Something an earlier block asks that a copied item does not say.
    pub unsure: String,
}

/// A rule made here.
#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Rule {
    /// Exactly this base, or "" for every item of the class.
    pub base: String,
    pub class: String,
    pub rarity: String,
    pub look: Look,
}

struct Block<'a> {
    line: usize,
    kind: &'a str,
    note: String,
    lines: Vec<&'a str>,
}

/// The blocks of a filter, in order.
fn blocks(text: &str) -> Vec<Block<'_>> {
    let mut out: Vec<Block> = Vec::new();
    let mut last_comment = String::new();
    for (i, raw) in text.lines().enumerate() {
        let line = raw.trim().trim_start_matches('\u{feff}');
        let (code, comment) = split_comment(line);
        let code = code.trim();
        if code.is_empty() {
            let c = comment.trim_matches(|c: char| c == '#' || c == '-' || c == '=' || c.is_whitespace());
            if c.chars().any(char::is_alphabetic) {
                last_comment = c.to_string();
            }
            continue;
        }
        let word = code.split_whitespace().next().unwrap_or("");
        if matches!(word, "Show" | "Hide" | "Minimal") {
            let c = comment.trim_matches(|c: char| c == '#' || c.is_whitespace());
            out.push(Block { line: i + 1, kind: word, note: if c.is_empty() { last_comment.clone() } else { c.to_string() }, lines: Vec::new() });
        } else if let Some(b) = out.last_mut() {
            b.lines.push(code);
        }
    }
    out
}

/// The code and the comment of a line (a # inside quotes is no comment).
fn split_comment(line: &str) -> (&str, &str) {
    let mut quoted = false;
    for (i, c) in line.char_indices() {
        match c {
            '"' => quoted = !quoted,
            '#' if !quoted => return (&line[..i], &line[i..]),
            _ => {}
        }
    }
    (line, "")
}

/// The words of a line, quoted ones whole.
fn words(line: &str) -> Vec<String> {
    let mut out = Vec::new();
    let mut now = String::new();
    let mut quoted = false;
    for c in line.chars() {
        match c {
            '"' => {
                if quoted {
                    out.push(std::mem::take(&mut now));
                }
                quoted = !quoted;
            }
            c if c.is_whitespace() && !quoted => {
                if !now.is_empty() {
                    out.push(std::mem::take(&mut now));
                }
            }
            c => now.push(c),
        }
    }
    if !now.is_empty() {
        out.push(now);
    }
    out
}

fn rarity_rank(r: &str) -> Option<i64> {
    ["normal", "magic", "rare", "unique"].iter().position(|x| r.eq_ignore_ascii_case(x)).map(|i| i as i64)
}

/// Whether one condition line fits: Some(yes or no), or None when a copied
/// item does not say. Lines that are no condition are not asked.
fn fits(name: &str, args: &[String], item: &Item) -> Option<bool> {
    let (op, values) = match args.first().map(String::as_str) {
        Some(op @ ("=" | "==" | "!" | "!=" | "<" | "<=" | ">" | ">=")) => (op, &args[1..]),
        _ => ("", args),
    };
    let compare = |have: i64| {
        Some(values.iter().filter_map(|v| v.parse::<i64>().ok()).any(|want| match op {
            "<" => have < want,
            "<=" => have <= want,
            ">" => have > want,
            ">=" => have >= want,
            "!" | "!=" => have != want,
            _ => have == want,
        }))
    };
    let text = |have: &str| {
        let have = have.to_lowercase();
        let any = values.iter().any(|v| {
            let v = v.to_lowercase();
            if op == "==" { have == v } else { !v.is_empty() && have.contains(&v) }
        });
        Some(if op.starts_with('!') { !any } else { any })
    };
    let flag = |have: bool| Some(values.first().is_none_or(|v| v.eq_ignore_ascii_case("true")) == have);
    match name {
        "Class" => text(&item.class),
        "BaseType" => text(&item.base),
        "Rarity" => match rarity_rank(&item.rarity) {
            // Several rarities named: any of them.
            Some(have) => Some(values.iter().filter_map(|v| rarity_rank(v)).any(|want| match op {
                "<" => have < want,
                "<=" => have <= want,
                ">" => have > want,
                ">=" => have >= want,
                "!" | "!=" => have != want,
                _ => have == want,
            })),
            // Currency, gems: they have no rarity; the game takes them as normal.
            None => Some(values.iter().any(|v| v.eq_ignore_ascii_case("normal"))),
        },
        "ItemLevel" => compare(item.level),
        // Close enough: an item's level is its area's, one or two more for
        // magic and rare monsters.
        "AreaLevel" => compare(item.level),
        "Quality" => compare(item.quality),
        "Sockets" => compare(item.sockets),
        "StackSize" => compare(item.stack.max(1)),
        "WaystoneTier" => compare(item.tier),
        "GemLevel" => compare(item.gem),
        "Corrupted" => flag(item.corrupted),
        // On the ground: not looked at yet.
        "Identified" => flag(rarity_rank(&item.rarity).unwrap_or(0) == 0),
        "Mirrored" | "TwiceCorrupted" | "AnyEnchantment" | "Replica" => flag(false),
        "HasExplicitMod" | "HasEnchantment" => Some(op.starts_with('!')),
        _ => None,
    }
}

fn is_action(name: &str) -> bool {
    name.starts_with("Set") || name.starts_with("PlayAlert") || name.starts_with("CustomAlert") || matches!(name, "PlayEffect" | "MinimapIcon" | "DisableDropSound" | "EnableDropSound" | "Continue")
}

fn colour(args: &[String]) -> String {
    let n: Vec<u8> = args.iter().filter_map(|a| a.parse().ok()).collect();
    match n.as_slice() {
        [r, g, b] | [r, g, b, 255] => format!("#{r:02x}{g:02x}{b:02x}"),
        [r, g, b, a, ..] => format!("#{r:02x}{g:02x}{b:02x}{a:02x}"),
        _ => String::new(),
    }
}

fn act(look: &mut Look, name: &str, args: &[String]) {
    let number = || args.first().and_then(|a| a.parse::<i64>().ok()).unwrap_or(0);
    match name {
        "SetFontSize" => look.size = number(),
        "SetTextColor" => look.text = colour(args),
        "SetBackgroundColor" => look.ground = colour(args),
        "SetBorderColor" => look.border = colour(args),
        "PlayAlertSound" | "PlayAlertSoundPositional" => {
            look.sound = number();
            look.file.clear();
        }
        "CustomAlertSound" | "CustomAlertSoundOptional" => {
            look.file = args.first().cloned().unwrap_or_default();
            look.sound = 0;
        }
        "MinimapIcon" => look.icon = args.join(" "),
        "PlayEffect" => look.beam = args.join(" "),
        _ => {}
    }
}

/// What a filter does with an item.
pub fn explain(text: &str, item: &Item) -> Verdict {
    let own_from = text.lines().position(|l| l.trim() == BEGIN).map_or(usize::MAX, |i| i + 1);
    let own_to = text.lines().position(|l| l.trim() == END).map_or(0, |i| i + 1);
    let mut out = Verdict { look: Look { show: true, size: 32, ..Look::default() }, ..Verdict::default() };
    for b in blocks(text) {
        let mut unsure = "";
        let mut no = false;
        let mut goes_on = false;
        for line in &b.lines {
            let w = words(line);
            let Some(name) = w.first().map(String::as_str) else { continue };
            if name == "Continue" {
                goes_on = true;
            }
            if is_action(name) {
                continue;
            }
            match fits(name, &w[1..], item) {
                Some(true) => {}
                Some(false) => no = true,
                None => unsure = line,
            }
        }
        if no {
            continue;
        }
        if !unsure.is_empty() {
            if out.unsure.is_empty() {
                out.unsure = format!("Line {}: {}", b.line, unsure);
            }
            continue;
        }
        out.look.show = b.kind != "Hide";
        for line in &b.lines {
            let w = words(line);
            if let Some(name) = w.first() {
                act(&mut out.look, name, &w[1..]);
            }
        }
        out.line = b.line;
        out.own = b.line > own_from && b.line < own_to;
        out.why = if b.note.is_empty() || out.own {
            b.lines.iter().filter(|l| !is_action(l.split_whitespace().next().unwrap_or(""))).take(3).copied().collect::<Vec<_>>().join(", ")
        } else {
            b.note.chars().take(140).collect()
        };
        if !goes_on {
            break;
        }
    }
    out
}

// ---------- the own rules ----------

/// A text put between quotes (the game knows no escapes: quotes go).
fn quoted(s: &str) -> String {
    format!("\"{}\"", s.chars().filter(|c| *c != '"' && !c.is_control()).take(120).collect::<String>())
}

fn colour_line(name: &str, hex: &str) -> Option<String> {
    let h = hex.strip_prefix('#')?;
    if !(h.len() == 6 || h.len() == 8) {
        return None;
    }
    let part = |i: usize| h.get(i..i + 2).and_then(|p| u8::from_str_radix(p, 16).ok());
    let (r, g, b) = (part(0)?, part(2)?, part(4)?);
    let a = if h.len() == 8 { part(6)? } else { 255 };
    Some(format!("\t{name} {r} {g} {b} {a}"))
}

fn plain_words(s: &str) -> bool {
    !s.is_empty() && s.len() < 60 && s.bytes().all(|b| b.is_ascii_alphanumeric() || b == b' ')
}

/// A rule as the filter's own lines.
fn rule_lines(rule: &Rule) -> Vec<String> {
    let mut out = vec![format!("# gc {}", serde_json::to_string(rule).unwrap_or_default())];
    let l = &rule.look;
    out.push(if l.show { "Show" } else { "Hide" }.into());
    if !rule.class.is_empty() {
        out.push(format!("\tClass == {}", quoted(&rule.class)));
    }
    if !rule.base.is_empty() {
        out.push(format!("\tBaseType == {}", quoted(&rule.base)));
    }
    if rarity_rank(&rule.rarity).is_some() {
        out.push(format!("\tRarity {}", rule.rarity));
    }
    if l.show {
        out.push(format!("\tSetFontSize {}", l.size.clamp(18, 45)));
        out.extend(colour_line("SetTextColor", &l.text));
        out.extend(colour_line("SetBackgroundColor", &l.ground));
        out.extend(colour_line("SetBorderColor", &l.border));
        if (1..=16).contains(&l.sound) {
            out.push(format!("\tPlayAlertSound {} 300", l.sound));
        }
        if plain_words(&l.icon) {
            out.push(format!("\tMinimapIcon {}", l.icon));
        }
        if plain_words(&l.beam) {
            out.push(format!("\tPlayEffect {}", l.beam));
        }
    }
    out
}

/// The rules made here, newest first.
pub fn own_rules(text: &str) -> Vec<Rule> {
    text.lines().filter_map(|l| serde_json::from_str(l.trim().strip_prefix("# gc ")?).ok()).collect()
}

fn same(a: &Rule, b: &Rule) -> bool {
    a.base == b.base && a.class == b.class && a.rarity == b.rarity
}

/// The filter's text with a rule put on top (in place of one for the same
/// items), or taken away.
pub fn with_rule(text: &str, rule: &Rule, remove: bool) -> String {
    let mut rules: Vec<Rule> = own_rules(text).into_iter().filter(|r| !same(r, rule)).collect();
    if !remove {
        rules.insert(0, rule.clone());
        // One base before a whole class: the first block that fits wins.
        rules.sort_by_key(|r| r.base.is_empty());
    }
    let (bom, body) = text.strip_prefix('\u{feff}').map_or(("", text), |b| ("\u{feff}", b));
    let nl = if body.contains("\r\n") { "\r\n" } else { "\n" };
    let rest = match (body.find(BEGIN), body.find(END)) {
        (Some(a), Some(b)) if a < b => {
            let after = body[b + END.len()..].trim_start_matches(['\r', '\n']);
            format!("{}{after}", &body[..a])
        }
        _ => body.to_string(),
    };
    if rules.is_empty() {
        return format!("{bom}{rest}");
    }
    let mut lines = vec![BEGIN.to_string()];
    for r in &rules {
        lines.extend(rule_lines(r));
        lines.push(String::new());
    }
    lines.push(END.into());
    lines.push(String::new());
    lines.push(String::new());
    format!("{bom}{}{rest}", lines.join(nl))
}

// ---------- the files ----------

/// The folders where the game keeps its filters: each Steam library's
/// Proton prefix, and the Wine prefixes in ~/Games.
fn folders() -> Vec<PathBuf> {
    if let Some(p) = std::env::var_os("GC_POE2_FILTERS").map(PathBuf::from) {
        return vec![p];
    }
    let Some(home) = std::env::var_os("HOME").map(PathBuf::from) else { return Vec::new() };
    let mut drives = Vec::new();
    for root in crate::games::steam_roots(&home) {
        for lib in crate::games::steam_libraries(&root) {
            drives.push(lib.join("steamapps/compatdata/2694490/pfx/drive_c"));
        }
    }
    if let Ok(dirs) = std::fs::read_dir(home.join("Games")) {
        drives.extend(dirs.flatten().map(|d| d.path().join("drive_c")));
    }
    let mut out: Vec<PathBuf> = Vec::new();
    for users in drives.iter().filter_map(|d| std::fs::read_dir(d.join("users")).ok()) {
        for user in users.flatten() {
            for docs in ["Documents", "My Documents"] {
                let dir = user.path().join(docs).join("My Games/Path of Exile 2");
                if let Ok(real) = dir.canonicalize() {
                    if !out.contains(&real) {
                        out.push(real);
                    }
                }
            }
        }
    }
    out
}

/// The filter named in the game's settings (`item_filter=`), "" for none.
fn active_name(dir: &Path) -> String {
    std::fs::read(dir.join("poe2_production_Config.ini"))
        .map(|b| String::from_utf8_lossy(&b).lines().find_map(|l| l.trim().strip_prefix("item_filter=").map(|v| v.trim().to_string())).unwrap_or_default())
        .unwrap_or_default()
}

#[derive(Debug, Clone, Serialize)]
pub struct File {
    pub path: String,
    pub name: String,
    /// Followed on the website: the game writes it anew.
    pub online: bool,
    /// The one switched on in the game's settings.
    pub active: bool,
    changed: u64,
}

fn is_online(path: &Path) -> bool {
    path.parent().and_then(Path::file_name).is_some_and(|d| d == "OnlineFilters")
}

/// The name a followed filter gives itself ("#name:…" in its first lines).
fn online_name(path: &Path) -> String {
    let text = std::fs::read(path).map(|b| String::from_utf8_lossy(&b[..b.len().min(4096)]).to_string()).unwrap_or_default();
    text.lines()
        .take(20)
        .find_map(|l| l.trim_start_matches(['#', ' ']).strip_prefix("name:").map(|n| n.trim().to_string()))
        .filter(|n| !n.is_empty())
        .unwrap_or_else(|| path.file_stem().map(|n| n.to_string_lossy().to_string()).unwrap_or_default())
}

/// The filters there are: the active one first, then the newest.
pub fn files() -> Vec<File> {
    let mut out = Vec::new();
    for dir in folders() {
        let active = active_name(&dir);
        for (folder, online) in [(dir.clone(), false), (dir.join("OnlineFilters"), true)] {
            let Ok(entries) = std::fs::read_dir(&folder) else { continue };
            for e in entries.flatten() {
                let path = e.path();
                let file = e.file_name().to_string_lossy().to_string();
                if !path.is_file() || (!online && !file.ends_with(".filter")) {
                    continue;
                }
                let stem = file.trim_end_matches(".filter").to_string();
                let on = !active.is_empty() && (active == file || active == stem || active.ends_with(&format!("/{file}")) || active.ends_with(&format!("\\{file}")));
                let changed = e.metadata().and_then(|m| m.modified()).ok().and_then(|t| t.duration_since(UNIX_EPOCH).ok()).map_or(0, |d| d.as_secs());
                out.push(File { name: if online { online_name(&path) } else { stem }, path: path.to_string_lossy().to_string(), online, active: on, changed });
            }
        }
    }
    out.sort_by_key(|f| (!f.active, std::cmp::Reverse(f.changed)));
    out
}

/// Reads a filter: at most 16 MB of UTF-8.
pub fn read(path: &Path) -> Result<String, String> {
    let bytes = crate::poe2_files::read("filter", path)?;
    String::from_utf8(bytes).map_err(|_| "This filter is not plain text (UTF-8): left alone.".into())
}

fn data_home() -> Option<PathBuf> {
    Some(crate::poe2_files::sheets_dir()?.parent()?.join("filters"))
}

/// Where a filter's copies are kept.
fn copies_dir(path: &Path) -> Option<PathBuf> {
    use sha2::{Digest, Sha256};
    let hash = Sha256::digest(path.to_string_lossy().as_bytes());
    let short: String = hash.iter().take(6).map(|b| format!("{b:02x}")).collect();
    let name: String = path.file_stem()?.to_string_lossy().chars().filter(|c| c.is_ascii_alphanumeric()).take(40).collect();
    Some(data_home()?.join(format!("{name}-{short}")))
}

/// The kept copies, oldest first.
fn copies(dir: &Path) -> Vec<PathBuf> {
    let mut all: Vec<PathBuf> = std::fs::read_dir(dir).map(|d| d.flatten().map(|e| e.path()).filter(|p| p.extension().is_some_and(|e| e == "filter")).collect()).unwrap_or_default();
    all.sort();
    all
}

/// Writes a changed filter; the text before goes into the copies first, the
/// text after beside it (so that an undo knows whether anything else
/// changed the file since).
fn write(path: &Path, before: &str, after: &str) -> Result<(), String> {
    let dir = copies_dir(path).ok_or("no data folder")?;
    let stamp = std::time::SystemTime::now().duration_since(UNIX_EPOCH).map_or(0, |d| d.as_millis());
    let copy = dir.join(format!("{stamp:015}.filter"));
    crate::poe2_files::write_whole(&copy, before.as_bytes()).map_err(|e| format!("No copy of the filter could be kept ({e}): nothing was changed."))?;
    crate::poe2_files::write_whole(&copy.with_extension("after"), after.as_bytes())?;
    crate::poe2_files::write_whole(path, after.as_bytes()).map_err(|e| format!("The filter could not be written ({e})."))?;
    let all = copies(&dir);
    // The first copy is the filter as it was before any change: it stays.
    for old in all.iter().skip(1).take(all.len().saturating_sub(KEEP + 1)) {
        let _ = std::fs::remove_file(old);
        let _ = std::fs::remove_file(old.with_extension("after"));
    }
    Ok(())
}

/// Puts a rule into a filter (or takes it out). A filter followed on the
/// website would be written anew by the game: a copy of it is made beside
/// the own ones, and that one gets the rule. Gives the file changed.
pub fn change(path: &Path, rule: &Rule, remove: bool) -> Result<PathBuf, String> {
    if rule.base.is_empty() && rule.class.is_empty() {
        return Err("The rule names no item.".into());
    }
    let text = read(path)?;
    let mut target = path.to_path_buf();
    if is_online(path) {
        let name: String = online_name(path).chars().filter(|c| c.is_alphanumeric() || " ._-+".contains(*c)).take(60).collect();
        let dir = path.parent().and_then(Path::parent).ok_or("no folder")?;
        target = dir.join(format!("{} (Game Companion).filter", name.trim()));
        if !target.exists() {
            crate::poe2_files::write_whole(&target, text.as_bytes())?;
        }
    }
    let before = if target == path { text } else { read(&target)? };
    let after = with_rule(&before, rule, remove);
    if after != before {
        write(&target, &before, &after)?;
    }
    Ok(target)
}

/// Whether the last change of a filter can be undone.
pub fn can_undo(path: &Path) -> bool {
    copies_dir(path).is_some_and(|d| copies(&d).last().is_some_and(|c| c.with_extension("after").is_file()))
}

/// Undoes the last change: the kept copy goes back, unless something else
/// changed the file since.
pub fn undo(path: &Path) -> Result<(), String> {
    let dir = copies_dir(path).ok_or("no data folder")?;
    let last = copies(&dir).pop().ok_or("There is no change to undo.")?;
    let mark = last.with_extension("after");
    let after = std::fs::read(&mark).map_err(|_| "There is no change to undo.")?;
    if std::fs::read(path).map_err(|_| "The filter could not be read.")? != after {
        return Err(format!("Something else changed the filter since. Your copy is kept in {}.", dir.display()));
    }
    let before = std::fs::read(&last).map_err(|_| "The kept copy could not be read.")?;
    crate::poe2_files::write_whole(path, &before)?;
    // The very first copy stays (without its mark there is nothing to undo).
    let _ = std::fs::remove_file(&mark);
    if copies(&dir).len() > 1 {
        let _ = std::fs::remove_file(&last);
    }
    Ok(())
}

/// Everything the window shows for a filter and an item, as JSON.
pub fn view(path: &Path, item: &Value, rule: &Value) -> Value {
    let text = match read(path) {
        Ok(t) => t,
        Err(e) => return serde_json::json!({ "error": e }),
    };
    let item: Option<Item> = serde_json::from_value(item.clone()).ok();
    let rule: Option<Rule> = serde_json::from_value(rule.clone()).ok();
    let now = item.as_ref().map(|i| explain(&text, i));
    let after = item.as_ref().zip(rule).map(|(i, r)| explain(&with_rule(&text, &r, false), i));
    serde_json::json!({ "path": path.to_string_lossy(), "now": now, "after": after, "own": own_rules(&text), "undo": can_undo(path), "online": is_online(path) })
}

#[cfg(test)]
mod tests {
    use super::*;

    const FILTER: &str = "#name:Test\r\n#--- Rings ---\r\nShow # good rings\r\n\tClass \"Rings\"\r\n\tRarity >= Rare\r\n\tSetFontSize 45\r\n\tSetTextColor 255 0 0 255\r\n\tContinue\r\n\r\nShow\r\n\tHasInfluence Shaper\r\n\tSetFontSize 20\r\n\r\n#--- Low gear ---\r\nHide\r\n\tClass == \"Gloves\" \"Boots\"\r\n\tRarity <= Rare\r\n\tItemLevel < 80\r\nShow\r\n\tBaseType \"Bracers\" \"Ring # x\"\r\n\tSetBackgroundColor 10 20 30 128\r\n\tPlayAlertSound 3 200\r\n\tMinimapIcon 1 Red Star\r\n";

    fn gloves(level: i64) -> Item {
        Item { class: "Gloves".into(), base: "Spiked Bracers".into(), rarity: "Rare".into(), level, ..Item::default() }
    }

    #[test]
    fn the_first_block_that_fits_decides() {
        let v = explain(FILTER, &gloves(70));
        assert!(!v.look.show);
        assert_eq!((v.line, v.why.as_str()), (15, "Low gear"));
        assert_eq!(v.unsure, "Line 10: HasInfluence Shaper");
        let v = explain(FILTER, &gloves(82));
        assert!(v.look.show && v.look.sound == 3 && v.look.icon == "1 Red Star");
        assert_eq!(v.look.ground, "#0a141e80");
        // Continue: its look stays, the search goes on; nothing else fits.
        let ring = Item { class: "Rings".into(), base: "Ruby Ring".into(), rarity: "Unique".into(), level: 1, ..Item::default() };
        let v = explain(FILTER, &ring);
        assert_eq!((v.look.size, v.look.text.as_str(), v.why.as_str()), (45, "#ff0000", "good rings"));
        // Nothing fits: the game shows it plain.
        let v = explain("", &ring);
        assert!(v.look.show && v.line == 0);
    }

    #[test]
    fn own_rules_go_on_top_and_leave_the_rest_alone() {
        let rule = Rule { base: "Spiked Bracers".into(), class: "Gloves".into(), rarity: "Rare".into(), look: Look { show: true, size: 99, text: "#111111".into(), ground: "#f5e663".into(), sound: 3, icon: "0 Yellow Star".into(), ..Look::default() } };
        let one = with_rule(FILTER, &rule, false);
        assert!(one.ends_with(FILTER) && one.starts_with(BEGIN));
        assert!(!one.replace("\r\n", "").contains('\n'), "line ends kept");
        let v = explain(&one, &gloves(70));
        assert!(v.own && v.look.show);
        assert_eq!((v.look.size, v.look.ground.as_str()), (45, "#f5e663"));
        // The same items again: replaced, not doubled; a whole class after it.
        let hide = Rule { look: Look::default(), ..rule.clone() };
        let class = Rule { base: String::new(), ..hide.clone() };
        let two = with_rule(&with_rule(&one, &hide, false), &class, false);
        assert_eq!(own_rules(&two), vec![hide.clone(), class.clone()]);
        assert!(two.ends_with(FILTER));
        assert_eq!(with_rule(&with_rule(&two, &hide, true), &class, true), FILTER);
        // Quotes in a name cannot end the line's text.
        let bad = Rule { base: "a\" \nHide".into(), ..rule };
        assert!(rule_lines(&bad)[2..].iter().all(|l| !l.contains("\nHide") && l.matches('"').count() % 2 == 0));
    }

    #[test]
    fn a_change_keeps_a_copy_and_can_be_undone() {
        let dir = std::env::temp_dir().join(format!("gc-filter-{}", std::process::id()));
        let online = dir.join("game/OnlineFilters");
        std::fs::create_dir_all(&online).unwrap();
        let file = dir.join("game/Mine.filter");
        std::fs::write(&file, FILTER).unwrap();
        std::fs::write(online.join("abc"), FILTER).unwrap();
        // Its own data folder for the copies.
        let rule = Rule { class: "Gloves".into(), rarity: "Rare".into(), look: Look { show: true, size: 40, ..Look::default() }, ..Rule::default() };
        let copy_dir = copies_dir(&file).unwrap();
        assert_eq!(change(&file, &rule, false).unwrap(), file);
        assert!(can_undo(&file) && std::fs::read_to_string(&file).unwrap() != FILTER);
        undo(&file).unwrap();
        assert_eq!(std::fs::read_to_string(&file).unwrap(), FILTER);
        assert!(!can_undo(&file) && undo(&file).is_err());
        assert_eq!(copies(&copy_dir).len(), 1, "the first copy stays");
        // Changed by something else since: left alone.
        change(&file, &rule, false).unwrap();
        std::fs::write(&file, "Show\n").unwrap();
        assert!(undo(&file).unwrap_err().contains("Something else"));
        // A followed filter is not touched: its copy gets the rule.
        let made = change(&online.join("abc"), &rule, false).unwrap();
        assert_eq!(made.file_name().unwrap().to_string_lossy(), "Test (Game Companion).filter");
        assert_eq!(std::fs::read_to_string(online.join("abc")).unwrap(), FILTER);
        let _ = std::fs::remove_dir_all(copies_dir(&made).unwrap());
        let _ = std::fs::remove_dir_all(copy_dir);
        let _ = std::fs::remove_dir_all(dir);
    }
}
