//! Rules the QML must keep (tests only), checked on its source: each one broke once
//! in MN's use and is cheap to guard here (MN, 2026-11-25: "wieso geht
//! hier ständig was kaputt").

use std::fs;

fn qml(path: &str) -> String {
    fs::read_to_string(format!("{}/qml/{path}", env!("CARGO_MANIFEST_DIR"))).expect(path)
}

/// The text of each `GameButton { … }` block in the game row.
fn game_buttons(src: &str) -> Vec<String> {
    let mut out = Vec::new();
    let mut rest = src;
    while let Some(at) = rest.find("GameButton {") {
        let body = &rest[at..];
        let mut depth = 0;
        let mut end = body.len();
        for (i, c) in body.char_indices() {
            match c {
                '{' => depth += 1,
                '}' => {
                    depth -= 1;
                    if depth == 0 {
                        end = i + 1;
                        break;
                    }
                }
                _ => {}
            }
        }
        out.push(body[..end].to_string());
        rest = &body[end..];
    }
    out
}

/// A game button whose right-click switches something on shows that it is
/// on (a gold dot, `marked`). Loot's farm window had none (2026-11-25).
#[test]
fn right_click_toggles_show_their_state() {
    let buttons = game_buttons(&qml("GameRow.qml"));
    assert!(buttons.len() >= 8, "game buttons not found");
    for b in buttons.iter().filter(|b| b.contains("onRightClicked")) {
        assert!(b.contains("marked:"), "a GameButton with a right-click has no `marked`:\n{b}");
    }
    let main = qml("Main.qml");
    for bound in ["farmOn:", "sessionWindowOn:", "overlayOn:"] {
        assert!(main.contains(bound), "Main.qml doesn't bind {bound}");
    }
}

/// A see-through video is drawn by Qt, not on the HDR surface: the
/// surface's alpha modifier left it solid on MN's KWin (0.8.75 to 0.8.85).
#[test]
fn see_through_video_is_not_on_the_hdr_surface() {
    let src = qml("VideoWindow.qml");
    let line = src
        .lines()
        .find(|l| l.trim_start().starts_with("hdr:"))
        .expect("MpvVideo's hdr binding");
    assert!(line.contains("win.videoOpacity >= 0.995"), "HDR must need full opacity: {line}");
}

/// Every QML file whose root is a `Panel`, by its name under `qml/`.
fn panels() -> Vec<String> {
    let root = format!("{}/qml", env!("CARGO_MANIFEST_DIR"));
    let mut out = Vec::new();
    let mut dirs = vec![String::new()];
    while let Some(dir) = dirs.pop() {
        for entry in fs::read_dir(format!("{root}/{dir}")).expect("qml folder").flatten() {
            let path = format!("{dir}{}", entry.file_name().to_string_lossy());
            if entry.path().is_dir() {
                dirs.push(format!("{path}/"));
            } else if path.ends_with(".qml") && qml(&path).lines().any(|l| l == "Panel {") {
                out.push(path);
            }
        }
    }
    out
}

/// Whether this line of a panel's file works out a size from the panel's
/// own place: `y` in one of the root's own properties, or its id's `y`.
fn size_from_place(line: &str, id: &str) -> bool {
    let code = line.split("//").next().unwrap_or("");
    let Some((name, value)) = code.split_once(':') else { return false };
    let name = name.split_whitespace().last().unwrap_or("").to_lowercase();
    if !["height", "room", "grow", "base"].iter().any(|w| name.ends_with(w)) {
        return false;
    }
    let of_root = code.starts_with("    ") && !code.starts_with("     ");
    value
        .split(|c: char| !(c.is_alphanumeric() || c == '_' || c == '.'))
        .any(|word| word == format!("{id}.y") || (of_root && word == "y"))
}

/// A window's height never follows its place on the screen: worked out from
/// the room below it, its bottom edge is nailed to the screen's, moving it up
/// only stretches it and moving it down only shrinks it from the top. Broke
/// in Settings (MN, 2026-11-18) and, mended only there, again in Games
/// (2026-12-26). `Panel.bodyRoom` is the way to do it.
#[test]
fn a_windows_height_does_not_follow_its_place() {
    // Both lines as they were when they broke.
    assert!(size_from_place("    readonly property real room: (parent ? parent.height : 900) - Math.max(0, y) - 68 - 12", "panel"));
    assert!(size_from_place("    readonly property real room: Math.max(200, (parent ? parent.height : 900) - y - 68 - tabRow.height)", "settings"));

    let panels = panels();
    assert!(panels.len() >= 10, "panels not found: {panels:?}");
    for path in panels.iter().map(String::as_str).chain(["Panel.qml"]) {
        let src = qml(path);
        let id = src.lines().find_map(|l| l.strip_prefix("    id: ")).unwrap_or("panel").trim();
        for line in src.lines() {
            assert!(!size_from_place(line, id), "{path}: the window's height follows its place:\n{line}");
        }
    }
    for path in ["GamesPanel.qml", "SettingsPanel.qml"] {
        assert!(qml(path).contains("bodyRoom"), "{path} doesn't use Panel.bodyRoom");
    }
}

/// Everything that is clicked shows that it was pressed (MN, 2026-12-30):
/// a `PressArea`, not a bare `MouseArea`, unless it is none of a button.
#[test]
fn what_is_clicked_shows_the_press() {
    // Closing by a click beside a list, the ring (it closes at once), a
    // card's right click, the video's picture (it says PAUSED, PLAY or how
    // far it jumped instead).
    let allowed = [("VideoWindow.qml", "tapTimer.restart()"), ("ChoiceList.qml", "host.close()"), ("StreamsPanel.qml", "menu.open = false"), ("HudRing.qml", ""), ("GamesPanel.qml", "Qt.RightButton"), ("poe2/NodeTip.qml", "tip.full")];
    let root = format!("{}/qml", env!("CARGO_MANIFEST_DIR"));
    let mut found = 0;
    for dir in ["", "aion2/", "poe2/"] {
        for entry in fs::read_dir(format!("{root}/{dir}")).expect("qml folder").flatten() {
            let name = format!("{dir}{}", entry.file_name().to_string_lossy());
            if !name.ends_with(".qml") || name == "PressArea.qml" {
                continue;
            }
            let src = qml(&name);
            found += src.matches("PressArea {").count();
            for (at, _) in src.match_indices("MouseArea {") {
                let mut depth = 0;
                let len = src[at..]
                    .char_indices()
                    .find_map(|(i, c)| {
                        depth += match c {
                            '{' => 1,
                            '}' => -1,
                            _ => 0,
                        };
                        (c == '}' && depth == 0).then_some(i)
                    })
                    .unwrap_or(0);
                let block = &src[at..at + len];
                let fine = !block.contains("onClicked") || allowed.iter().any(|(f, word)| *f == name && block.contains(word));
                assert!(fine, "{name}: a clicked MouseArea shows no press, use PressArea:\n{block}");
            }
        }
    }
    assert!(found > 150, "only {found} PressAreas");
}

/// A list closed by a click is closed only after the choice is taken: a list
/// built only while open (PLAYLIST in the video window) loses the clicked
/// row on closing, and its choice with it (MN, 2026-12-30: "wieso kann ich
/// ... ein video nicht der playliste hinzufügen"; Up Next lost it in 0.8.51).
#[test]
fn a_list_takes_the_choice_before_it_closes() {
    let picker = qml("Picker.qml");
    let take = picker.find("const id = modelData.id").expect("Picker takes the id first");
    let close = picker[take..].find(".open = false").expect("Picker closes after taking it");
    assert!(picker[take + close..].contains(".chosen(id)"), "Picker must say the id it took");
    let root = format!("{}/qml", env!("CARGO_MANIFEST_DIR"));
    for dir in ["", "aion2/", "poe2/"] {
        for entry in fs::read_dir(format!("{root}/{dir}")).expect("qml folder").flatten() {
            let name = format!("{dir}{}", entry.file_name().to_string_lossy());
            if !name.ends_with(".qml") {
                continue;
            }
            let src = qml(&name);
            let lines: Vec<&str> = src.lines().collect();
            for (i, line) in lines.iter().enumerate() {
                if !line.contains("open = false") {
                    continue;
                }
                // The rest of this handler: up to three lines or its end.
                let rest: Vec<&str> = std::iter::once(&line[line.find("open = false").unwrap_or(0)..])
                    .chain(lines.iter().skip(i + 1).take(3).copied().take_while(|l| !l.trim_start().starts_with('}')))
                    .collect();
                assert!(
                    !rest.iter().any(|l| l.contains("modelData")),
                    "{name}:{}: modelData read after the list closed; take it first:\n{}",
                    i + 1,
                    rest.join("\n")
                );
            }
        }
    }
}

/// The video's picture: a click pauses only once no second click follows
/// (a double click jumps and must not stop the picture for a moment), and
/// the seek bar is hit on 28 px (MN, 2026-12-30, sketch "Videofenster:
/// Bedienung").
#[test]
fn the_video_picture_pauses_on_a_click_and_jumps_on_a_double_click() {
    let src = qml("VideoWindow.qml");
    let at = src.find("id: picture").expect("the picture's MouseArea");
    let block = &src[at..at + src[at..].find("// How far a run of double clicks").expect("end of the picture")];
    assert!(block.contains("interval: Qt.styleHints.mouseDoubleClickInterval"), "the pause waits for the double click time");
    assert!(block.contains("onDoubleClicked") && block.contains("tapTimer.stop()"), "a double click cancels the pause");
    assert!(block.contains("win.toggleFullScreen()") && block.contains("jump(side)"), "middle: full screen, sides: jump");
    assert!(block.contains("enabled: !Companion.locked"), "locked, clicks go through");
    assert!(block.contains("readonly property int step: 10"), "a double click jumps 10 s, as the bar's buttons");
    assert!(block.contains("if (closedMenu) return"), "a click that closes a menu does not pause");
    assert!(src.contains("anchors.topMargin: win.compact ? 0 : -12"), "the seek bar's hit area is 28 px");
    assert!(src.contains("height: timeLine.hot ? 14 : 10"), "the seek bar is 10 px, 14 under the pointer");
}

/// A new playlist gets the name the person types, never a made-up
/// "Playlist 17" (MN, 2027-01-01: "+new playlist gibt mir diese generischen
/// listen"); a playlist's card can be deleted from its right-click menu.
#[test]
fn a_new_playlist_is_named_by_the_person() {
    for file in ["VideoWindow.qml", "StreamsPanel.qml"] {
        let src = qml(file);
        assert!(!src.contains("Library.create(\"Playlist "), "{file} makes a generic playlist");
    }
    assert!(qml("VideoWindow.qml").contains("newListBox.start(json)"), "the video window asks for the name");
    assert!(qml("StreamsPanel.qml").contains("listFor = w; newListFor.text = \"\""), "a video's menu asks for the name");
    assert!(qml("StreamsPanel.qml").contains("if (kind === \"card\")"), "a playlist's card has a menu with Delete");
}

/// A closed text field lets the keys go. Qt leaves the keyboard focus with
/// an item that is only hidden, so the video window's keys were dead once
/// its name box had been open (MN, 2027-01-01: "kann keine short cuts
/// mehr"), and Enter could make a list a second time.
#[test]
fn a_closed_text_field_lets_the_keys_go() {
    let video = qml("VideoWindow.qml");
    let at = video.find("id: newListBox").expect("the name box");
    let field = at + video[at..].find("TextInput {").expect("its field");
    assert!(video[at..field].contains("enabled: visible"), "the name box keeps the keys when closed");
    assert_eq!(video.matches("TextInput {").count(), 1, "a new field in the video window: guard it here too");
    assert!(qml("VideoDescription.qml").contains("enabled: visible"), "the description keeps the keys when closed");
    let streams = qml("StreamsPanel.qml");
    for row in ["panel.groupFor !== null", "panel.listFor !== null", "panel.naming", "panel.renaming"] {
        let line = format!("visible: {row}\n");
        let after = streams.find(&line).expect(row) + line.len();
        assert_eq!(streams[after..].lines().next().map(str::trim), Some("enabled: visible"), "{row}");
    }
}
