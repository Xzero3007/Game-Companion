use cxx_qt_build::{CxxQtBuilder, QmlFile, QmlModule};

fn main() {
    let qml = QmlModule::new("GameCompanion").qml_files([
        QmlFile::from("qml/Main.qml"),
        QmlFile::from("qml/HudBar.qml"),
        QmlFile::from("qml/HudButton.qml"),
        QmlFile::from("qml/HudIcon.qml"),
        QmlFile::from("qml/Panel.qml"),
        QmlFile::from("qml/WelcomePanel.qml"),
        QmlFile::from("qml/SettingsPanel.qml"),
        QmlFile::from("qml/TextButton.qml"),
        QmlFile::from("qml/PressArea.qml"),
        QmlFile::from("qml/StartNote.qml"),
        QmlFile::from("qml/HudSlider.qml"),
        QmlFile::from("qml/IconButton.qml"),
        QmlFile::from("qml/VolumeBar.qml"),
        QmlFile::from("qml/Dropdown.qml"),
        QmlFile::from("qml/GamesPanel.qml"),
        QmlFile::from("qml/DpsPanel.qml"),
        QmlFile::from("qml/RadioPanel.qml"),
        QmlFile::from("qml/PlayerRow.qml"),
        QmlFile::from("qml/HdrTestWindow.qml"),
        QmlFile::from("qml/GameRow.qml"),
        QmlFile::from("qml/GameKeysSettings.qml"),
        QmlFile::from("qml/HubHint.qml"),
        QmlFile::from("qml/StreamsPanel.qml"),
        QmlFile::from("qml/VideoWindow.qml"),
        QmlFile::from("qml/Picker.qml"),
        QmlFile::from("qml/CopiedNote.qml"),
        QmlFile::from("qml/Chip.qml"),
        QmlFile::from("qml/ChatPanel.qml"),
        QmlFile::from("qml/WheelScroll.qml"),
        QmlFile::from("qml/VideoByline.qml"),
        QmlFile::from("qml/VideoDescription.qml"),
        QmlFile::from("qml/JellyfinSignIn.qml"),
        QmlFile::from("qml/Surface.qml"),
        QmlFile::from("qml/MoveArea.qml"),
        QmlFile::from("qml/Overlay.qml"),
        QmlFile::from("qml/LaunchTab.qml"),
        QmlFile::from("qml/ShaderCacheSection.qml"),
        QmlFile::from("qml/StartWithTab.qml"),
        QmlFile::from("qml/LaunchSuggestions.qml"),
        QmlFile::from("qml/ProtonOverview.qml"),
        QmlFile::from("qml/ProtonDownloads.qml"),
        QmlFile::from("qml/ChoiceList.qml"),
        QmlFile::from("qml/StatusMark.qml"),
        QmlFile::from("qml/Requests.qml"),
        QmlFile::from("qml/SelectBox.qml"),
        QmlFile::from("qml/VoiceOverlay.qml"),
        QmlFile::from("qml/SoundPanel.qml"),
        QmlFile::from("qml/SoundRow.qml"),
        QmlFile::from("qml/Tag.qml"),
        QmlFile::from("qml/aion2/MapView.qml"),
        QmlFile::from("qml/aion2/MapOverlay.qml"),
        QmlFile::from("qml/aion2/PetsTab.qml"),
        QmlFile::from("qml/aion2/MapPanel.qml"),
        QmlFile::from("qml/aion2/MarketPanel.qml"),
        QmlFile::from("qml/aion2/CharacterStore.qml"),
        QmlFile::from("qml/aion2/CharactersPanel.qml"),
        QmlFile::from("qml/aion2/TimerStore.qml"),
        QmlFile::from("qml/aion2/SchedulePanel.qml"),
        QmlFile::from("qml/aion2/AlertBanner.qml"),
        QmlFile::from("qml/aion2/BossBrain.qml"),
        QmlFile::from("qml/aion2/BossPanel.qml"),
        QmlFile::from("qml/aion2/BossOverlay.qml"),
        QmlFile::from("qml/aion2/BossCall.qml"),
        QmlFile::from("qml/aion2/PriceBook.qml"),
        QmlFile::from("qml/aion2/LootStore.qml"),
        QmlFile::from("qml/aion2/LootPanel.qml"),
        QmlFile::from("qml/aion2/ClosetWindow.qml"),
        QmlFile::from("qml/aion2/AUi.qml"),
        QmlFile::from("qml/aion2/ArmoryStore.qml"),
        QmlFile::from("qml/aion2/ArmoryPanel.qml"),
        QmlFile::from("qml/aion2/ArmoryOverview.qml"),
        QmlFile::from("qml/aion2/ArmoryGear.qml"),
        QmlFile::from("qml/aion2/ArmorySoul.qml"),
        QmlFile::from("qml/aion2/ArmorySkills.qml"),
        QmlFile::from("qml/aion2/ArmoryDaevanion.qml"),
        QmlFile::from("qml/aion2/ArmoryStats.qml"),
        QmlFile::from("qml/aion2/ArmoryGoals.qml"),
        QmlFile::from("qml/aion2/ArmoryBuilds.qml"),
        QmlFile::from("qml/aion2/ArmoryHistory.qml"),
        QmlFile::from("qml/aion2/ArmorySkillRow.qml"),
        QmlFile::from("qml/aion2/ArmoryGearDetails.qml"),
        QmlFile::from("qml/aion2/FarmWindow.qml"),
        QmlFile::from("qml/poe2/PriceStore.qml"),
        QmlFile::from("qml/poe2/PriceWindow.qml"),
        QmlFile::from("qml/poe2/PriceSettings.qml"),
        QmlFile::from("qml/poe2/PriceChoices.qml"),
        QmlFile::from("qml/poe2/PriceWorth.qml"),
        QmlFile::from("qml/poe2/GemWorth.qml"),
        QmlFile::from("qml/poe2/GearReader.qml"),
        QmlFile::from("qml/poe2/ItemPicture.qml"),
        QmlFile::from("qml/poe2/BaseValues.qml"),
        QmlFile::from("qml/poe2/NodeTip.qml"),
        QmlFile::from("qml/poe2/PointTip.qml"),
        QmlFile::from("qml/poe2/TreeLook.qml"),
        QmlFile::from("qml/poe2/StepPane.qml"),
        QmlFile::from("qml/poe2/GemRow.qml"),
        QmlFile::from("qml/poe2/CompareStore.qml"),
        QmlFile::from("qml/poe2/BuildTabs.qml"),
        QmlFile::from("qml/poe2/CompareNumbers.qml"),
        QmlFile::from("qml/poe2/PlannerMine.qml"),
        QmlFile::from("qml/poe2/PlannerCompare.qml"),
        QmlFile::from("qml/poe2/HeadText.qml"),
        QmlFile::from("qml/poe2/NoteText.qml"),
        QmlFile::from("qml/poe2/NumberText.qml"),
        QmlFile::from("qml/poe2/WindowTabs.qml"),
        QmlFile::from("qml/HudRing.qml"),
        QmlFile::from("qml/poe2/SheetsStore.qml"),
        QmlFile::from("qml/poe2/SheetsWindow.qml"),
        QmlFile::from("qml/poe2/FilterStore.qml"),
        QmlFile::from("qml/poe2/FilterWindow.qml"),
        QmlFile::from("qml/poe2/FollowStore.qml"),
        QmlFile::from("qml/poe2/PlannerBuilds.qml"),
        QmlFile::from("qml/poe2/ClassLook.qml"),
        QmlFile::from("qml/poe2/LookHeader.qml"),
        QmlFile::from("qml/poe2/FindField.qml"),
        QmlFile::from("qml/poe2/ReferenceStore.qml"),
        QmlFile::from("qml/poe2/ReferenceWindow.qml"),
        QmlFile::from("qml/poe2/RoadStore.qml"),
        QmlFile::from("qml/poe2/RoadWindow.qml"),
        QmlFile::from("qml/poe2/RoadStrip.qml"),
        QmlFile::from("qml/poe2/ModPicker.qml"),
        QmlFile::from("qml/poe2/BasePicker.qml"),
        QmlFile::from("qml/poe2/RatesView.qml"),
        QmlFile::from("qml/poe2/HoldingView.qml"),
        QmlFile::from("qml/poe2/Money.qml"),
        QmlFile::from("qml/poe2/RangeField.qml"),
        QmlFile::from("qml/poe2/ListedItem.qml"),
        QmlFile::from("qml/poe2/SessionStore.qml"),
        QmlFile::from("qml/poe2/SessionPanel.qml"),
        QmlFile::from("qml/poe2/SessionWindow.qml"),
        QmlFile::from("qml/poe2/CraftStore.qml"),
        QmlFile::from("qml/poe2/CraftWindow.qml"),
        QmlFile::from("qml/poe2/CraftRow.qml"),
        QmlFile::from("qml/poe2/GuideStore.qml"),
        QmlFile::from("qml/poe2/GuideWindow.qml"),
        QmlFile::from("qml/poe2/GuideBlock.qml"),
        QmlFile::from("qml/poe2/GuideRows.qml"),
        QmlFile::from("qml/poe2/GuideCards.qml"),
        QmlFile::from("qml/poe2/GuideSteps.qml"),
        QmlFile::from("qml/poe2/GuidePick.qml"),
        QmlFile::from("qml/poe2/GuideWaves.qml"),
        QmlFile::from("qml/poe2/GuidePicture.qml"),
        QmlFile::from("qml/poe2/CraftSlot.qml"),
        QmlFile::from("qml/poe2/CraftCard.qml"),
        QmlFile::from("qml/poe2/CraftWays.qml"),
        QmlFile::from("qml/poe2/CraftCards.qml"),
        QmlFile::from("qml/poe2/CraftChange.qml"),
        QmlFile::from("qml/poe2/WaystoneStore.qml"),
        QmlFile::from("qml/poe2/WaystoneWindow.qml"),
        QmlFile::from("qml/poe2/PlannerStore.qml"),
        QmlFile::from("qml/poe2/PlannerWindow.qml"),
        QmlFile::from("qml/poe2/PassiveTree.qml"),
        QmlFile::from("qml/poe2/PlannerStronger.qml"),
        QmlFile::from("qml/poe2/PlannerAdviser.qml"),
        QmlFile::from("qml/poe2/PlannerConfig.qml"),
        QmlFile::from("qml/poe2/PlannerGearMath.qml"),
        QmlFile::from("qml/poe2/ModTag.qml"),
        QmlFile::from("qml/poe2/ModLines.qml"),
    ]);

    let layer_shell = std::env::var_os("CARGO_FEATURE_LAYER_SHELL").is_some();
    // The HDR test talks Wayland itself (a subsurface with a colour
    // description) and asks Qt for its window's surface (Qt's private
    // QPlatformNativeInterface header, under QtGui/<version>).
    println!("cargo::rustc-link-lib=wayland-client");
    println!("cargo::rustc-link-lib=EGL");
    let qt_private = qt_gui_private_include();
    if layer_shell {
        println!("cargo::rustc-link-lib=LayerShellQtInterface");
    }

    let builder = CxxQtBuilder::new_qml_module(qml)
        .qt_module("Gui")
        .qt_module("Quick")
        .qt_module("OpenGL")
        .qt_module("Network")
        .qt_module("Svg")
        .files(["src/companion.rs", "src/radio_object.rs", "src/updates_object.rs", "src/streams_object.rs", "src/library_object.rs", "src/tv_sync_object.rs", "src/jellyfin_object.rs", "src/games_object.rs", "src/aion2_object.rs", "src/apps_object.rs", "src/voice_object.rs", "src/poe2_object.rs", "src/poe2_log_object.rs", "src/poe2_files_object.rs", "src/sound_object.rs", "src/proton_object.rs", "src/native.rs"])
        .cpp_file("cpp/native.h")
        .cpp_file("cpp/native.cpp")
        .cpp_file("cpp/mpvvideo.h")
        .cpp_file("cpp/mpvvideo.cpp")
        .cpp_file("cpp/icons.h")
        .cpp_file("cpp/icons.cpp")
        .cpp_file("cpp/twitchchat.h")
        .cpp_file("cpp/twitchchat.cpp")
        .cpp_file("cpp/jellyfinpictures.h")
        .cpp_file("cpp/jellyfinpictures.cpp")
        .cpp_file("cpp/wlcolor.h")
        .cpp_file("cpp/wlcolor.cpp")
        .cpp_file("cpp/hdrtest.h")
        .cpp_file("cpp/hdrtest.cpp")
        .cpp_file("cpp/hdrvideo.h")
        .cpp_file("cpp/hdrvideo.cpp")
        .cpp_file("cpp/hdrbuffers.h")
        .cpp_file("cpp/hdrbuffers.cpp")
        .qrc_resources([
            "assets/fonts/Rajdhani-Bold.ttf",
            "assets/fonts/Rajdhani-SemiBold.ttf",
            "assets/fonts/Inter.ttf",
            "assets/aion2/classes/assassin.png",
            "assets/aion2/classes/brawler.png",
            "assets/aion2/classes/chanter.png",
            "assets/aion2/classes/cleric.png",
            "assets/aion2/classes/gladiator.png",
            "assets/aion2/classes/ranger.png",
            "assets/aion2/classes/sorcerer.png",
            "assets/aion2/classes/spiritmaster.png",
            "assets/aion2/classes/templar.png",
            "assets/aion2/odyle.png",
            "qml/theme.js",
            "qml/drag.js",
            "qml/playerkeys.js",
            "qml/launch.js",
            "qml/plugins.js", "qml/gamekeys.js",
            "qml/aion2/mapkit.js",
            "qml/aion2/marketkit.js",
            "qml/aion2/charkit.js",
            "qml/aion2/chartickets.js",
            "qml/aion2/schedule.js",
            "qml/aion2/timekit.js",
            "qml/aion2/bossdata.js",
            "qml/aion2/bossnotes.js",
            "qml/aion2/callouts.js",
            "qml/aion2/bossstarters.js",
            "qml/aion2/lootkit.js",
            "qml/aion2/armorykit.js",
            "qml/aion2/buildkit.js",
            "qml/poe2/sessionkit.js",
            "qml/poe2/craftkit.js",
            "qml/poe2/verdict.js",
            "qml/poe2/waykit.js",
            "qml/poe2/referencekit.js",
            "qml/poe2/roadkit.js", "qml/poe2/filterkit.js",
            "qml/poe2/waystonekit.js",
            "qml/poe2/guide.js", "qml/poe2/guidekit.js", "qml/poe2/guide-castles.js", "qml/poe2/guide-atlas.js",
            "qml/poe2/guide-leagues.js", "qml/poe2/guide-trials.js", "qml/poe2/guide-character.js", "qml/poe2/guide-town.js",
            "qml/poe2/tags.js",
        ])
        .qrc_resources(guide_pictures());
    // SAFETY: only adds include paths and a define to the C++ build.
    let builder = unsafe {
        builder.cc_builder(move |cc| {
            cc.include("cpp");
            for dir in &qt_private {
                cc.include(dir);
            }
            if layer_shell {
                cc.define("GC_LAYER_SHELL", "1");
            }
        })
    };
    builder.build();
}

/// The pictures of PoE 2's GUIDE (assets/poe2/guide), all of them.
fn guide_pictures() -> Vec<String> {
    let dir = "assets/poe2/guide";
    println!("cargo::rerun-if-changed={dir}");
    let mut all: Vec<String> = std::fs::read_dir(dir).expect(dir).flatten().map(|f| format!("{dir}/{}", f.file_name().to_string_lossy())).collect();
    all.sort();
    all
}

/// QtGui's private headers (`<headers>/QtGui/<version>` and its `QtGui`),
/// found with qmake as cxx-qt finds Qt.
fn qt_gui_private_include() -> Vec<std::path::PathBuf> {
    let candidates = std::env::var("QMAKE").ok().into_iter().chain(["qmake6".to_string(), "qmake".to_string()]);
    for qmake in candidates {
        let query = |key: &str| {
            std::process::Command::new(&qmake)
                .args(["-query", key])
                .output()
                .ok()
                .filter(|o| o.status.success())
                .map(|o| String::from_utf8_lossy(&o.stdout).trim().to_string())
        };
        if let (Some(headers), Some(version)) = (query("QT_INSTALL_HEADERS"), query("QT_VERSION")) {
            let base = std::path::Path::new(&headers).join("QtGui").join(&version);
            return vec![base.clone(), base.join("QtGui")];
        }
    }
    Vec::new()
}
