import QtQuick
import GameCompanion
import "theme.js" as Theme

// The radio: search, country and genre, favourites / all / recent, the
// stations, and what plays with its volume. Closing it leaves the sound on.
Panel {
    id: panel
    panelId: "radio"
    title: "Radio"
    icon: "radio"
    width: 480
    stretchy: true
    minWidth: 400

    readonly property var cat: JSON.parse(Radio.catalog())
    readonly property var favs: JSON.parse(Radio.favourites)
    readonly property var recents: JSON.parse(Radio.recent)
    // Stations that played on none of their addresses here last time:
    // greyed and listed last, or left out with the switch (MN, 2026-11-14).
    readonly property var deadIds: JSON.parse(Radio.dead)
    // Stations added from the search (radio-browser.info, MN, 2026-12-08).
    readonly property var ownList: JSON.parse(Radio.own)
    readonly property var ownIds: ownList.map((s) => s.id)
    readonly property var allStations: cat.stations.concat(ownList)
    readonly property bool finding: Radio.tab === "find"
    readonly property var found: JSON.parse(Radio.results)
    property bool byGenre: false
    property string query: ""
    badge: allStations.length + " STATIONS"
    // A station's stream link copied (right-click on it).
    CopiedNote {
        id: copied
        parent: panel
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 16
    }

    readonly property var countryOptions: [{ id: "", name: "All" }].concat(cat.countries)
    readonly property var genreOptions: {
        const here = []
        for (const s of allStations) {
            if (Radio.country.length > 0 && s.country !== Radio.country) continue
            for (const g of s.genres) if (here.indexOf(g) < 0) here.push(g)
        }
        return [{ id: "", name: "All" }].concat(cat.genres.filter((g) => here.indexOf(g.id) >= 0))
    }

    function fold(s) {
        return String(s || "").toLocaleLowerCase().normalize("NFD").replace(/[̀-ͯ]/g, "").replace(/ı/g, "i")
    }
    function byId(id) {
        for (const s of allStations) if (s.id === id) return s
        return null
    }
    function countryName(id) {
        for (const c of cat.countries) if (c.id === id) return c.name
        return id
    }
    function genreName(id) {
        for (const g of cat.genres) if (g.id === id) return g.name
        return id
    }
    // The stations the tab, filters and search show.
    readonly property var shown: {
        if (finding) return found
        let list
        if (Radio.tab === "favourites") list = favs.map(byId).filter((s) => s)
        else if (Radio.tab === "recent") list = recents.map(byId).filter((s) => s)
        else list = allStations
        const q = fold(query).trim()
        const dead = deadIds
        const live = [], gone = []
        for (const s of list) {
            if (Radio.country.length > 0 && s.country !== Radio.country) continue
            if (Radio.genre.length > 0 && s.genres.indexOf(Radio.genre) < 0) continue
            if (q.length > 0 && fold(s.name + " " + s.info + " " + s.genres.map(genreName).join(" ")).indexOf(q) < 0) continue
            if (dead.indexOf(s.id) < 0) live.push(s)
            // The chosen station stays in view, so its state can be read.
            else if (!Radio.hideDead || s.id === Radio.station) gone.push(s)
        }
        return live.concat(gone)
    }
    function view(tab, country, genre) { Radio.setView(tab, country, genre) }

    Column {
        width: parent.width
        spacing: 8

        // Search
        Rectangle {
            width: parent.width
            height: 36
            color: "#1b1a20"
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: search.activeFocus ? Theme.accent() : Theme.edge }
            HudIcon {
                id: searchIcon
                anchors.left: parent.left
                anchors.leftMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                name: "search"
                size: 15
                lineWidth: 2
                color: Theme.dim()
            }
            TextInput {
                id: search
                anchors.left: searchIcon.right
                anchors.leftMargin: 8
                anchors.right: parent.right
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                color: Theme.text()
                selectionColor: Theme.accent()
                selectedTextColor: "#0c0c0f"
                font.family: Theme.body
                font.pixelSize: 13
                clip: true
                onTextChanged: panel.query = text
                onAccepted: if (panel.finding) Radio.search(text, panel.byGenre)
                Text { style: Theme.textStyle(); styleColor: Theme.shadow;
                    visible: search.text.length === 0
                    text: panel.finding ? (panel.byGenre ? "Genre, e.g. jazz" : "Station name") : "Search stations"
                    color: Theme.dim()
                    font: search.font
                }
                Accessible.name: "Search stations"
            }
        }

        // Online search: by name or genre, and the button
        Item {
            visible: panel.finding
            width: parent.width
            height: 30
            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 16
                Choice { label: "By name"; on: !panel.byGenre; onPicked: panel.byGenre = false }
                Choice { label: "By genre"; on: panel.byGenre; onPicked: panel.byGenre = true }
            }
            TextButton {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                label: Radio.searching ? "Searching" : "Search"
                enabled: panel.query.trim().length > 0 && !Radio.searching
                framed: true
                onClicked: Radio.search(panel.query, panel.byGenre)
            }
        }

        // Country and genre
        Row {
            visible: !panel.finding
            width: parent.width
            spacing: 8
            z: 10
            Dropdown {
                width: (parent.width - 8) / 2
                label: "Country"
                options: panel.countryOptions
                current: Radio.country
                onChosen: (id) => panel.view(Radio.tab, id, "")
            }
            Dropdown {
                width: (parent.width - 8) / 2
                label: "Genre"
                options: panel.genreOptions
                current: Radio.genre
                onChosen: (id) => panel.view(Radio.tab, Radio.country, id)
            }
        }

        // Favourites / all / recent
        Item {
            width: parent.width
            height: 36
            Row {
                spacing: 18
                height: parent.height
                Tab { name: "favourites"; label: "Favorites · " + panel.favs.length }
                Tab { name: "all"; label: "All stations" }
                Tab { name: "recent"; label: "Recent" }
                Tab { name: "find"; label: "Find new" }
            }
            Row {
                id: hideDead
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8
                visible: !panel.finding && (panel.deadIds.length > 0 || Radio.hideDead)
                Text { style: Theme.textStyle(); styleColor: Theme.shadow;
                    anchors.verticalCenter: parent.verticalCenter
                    // Short when the panel is narrow, so it stays clear of the tabs.
                    text: (panel.width < 440 ? "HIDE · " : "HIDE NOT PLAYING · ") + panel.deadIds.length
                    color: hideMouse.containsMouse ? Theme.text() : Theme.muted()
                    font.family: Theme.display
                    font.pixelSize: 11
                    font.weight: Font.Bold
                    font.letterSpacing: 1.2
                }
                Rectangle {
                    id: hideSwitch
                    anchors.verticalCenter: parent.verticalCenter
                    width: 28
                    height: 15
                    color: Radio.hideDead ? Theme.accent() : "transparent"
                    border.color: Radio.hideDead ? Theme.accent() : Theme.track
                    Rectangle {
                        width: 9
                        height: 9
                        y: 3
                        x: Radio.hideDead ? hideSwitch.width - width - 3 : 3
                        color: Radio.hideDead ? "#121116" : Theme.muted()
                    }
                }
                Accessible.role: Accessible.CheckBox
                Accessible.name: "Hide stations that don't play"
                Accessible.checked: Radio.hideDead
            }
            PressArea {
                id: hideMouse
                target: hideDead
                visible: hideDead.visible
                anchors.fill: hideDead
                anchors.margins: -6
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: Radio.setHideDeadTo(!Radio.hideDead)
            }
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Qt.rgba(1, 1, 1, 0.07) }
        }

        // The stations
        Item {
            x: -14
            width: parent.width + 28
            height: 46 * 6 + panel.grow
            clip: true
            ListView {
                id: stations
                anchors.fill: parent
                clip: true
                model: panel.shown
                boundsBehavior: Flickable.StopAtBounds
                delegate: StationRow {}
            }
            WheelScroll { flick: stations; step: 46 * 3 }
            Text { style: Theme.textStyle(); styleColor: Theme.shadow;
                anchors.centerIn: parent
                visible: panel.shown.length === 0
                width: parent.width - 40
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: panel.finding
                    ? (Radio.searching ? "Searching …" : Radio.searchNote.length > 0 ? Radio.searchNote
                        : "Worldwide search: radio-browser.info. Asked only when you press Search.")
                    : Radio.tab === "favourites" && panel.favs.length === 0
                    ? "No favorites yet: the star beside a station adds it."
                    : Radio.tab === "recent" && panel.recents.length === 0 ? "Nothing played yet." : "No station here."
                color: Theme.dim()
                font.family: Theme.body
                font.pixelSize: 12
            }
        }

        // Now playing
        Item {
            width: parent.width
            height: 48
            Rectangle {
                x: -14
                width: parent.width + 28
                height: parent.height
                color: Theme.headerTint()
                Rectangle { width: parent.width; height: 1; color: Qt.rgba(1, 1, 1, 0.07) }
            }
            IconButton {
                id: playButton
                anchors.verticalCenter: parent.verticalCenter
                width: 34
                height: 34
                framed: true
                icon: panel.playingNow ? "pause" : "play"
                filled: !panel.playingNow
                color: Theme.accent()
                tip: panel.playingNow ? "Pause" : "Play"
                onClicked: Radio.togglePause()
            }
            Column {
                anchors.left: playButton.right
                anchors.leftMargin: 12
                anchors.right: volume.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                Text { style: Theme.textStyle(); styleColor: Theme.shadow;
                    text: Radio.status === "failed" ? "DOESN'T PLAY" : Radio.status === "connecting" ? "CONNECTING" : Radio.status === "buffering" ? "BUFFERING" : Radio.status === "paused" ? "PAUSED" : "NOW PLAYING"
                    color: Radio.status === "failed" ? Theme.red : Theme.dim()
                    font.family: Theme.display
                    font.pixelSize: 11
                    font.weight: Font.Bold
                    font.letterSpacing: 1.5
                }
                Text { style: Theme.textStyle(); styleColor: Theme.shadow;
                    width: parent.width
                    elide: Text.ElideRight
                    text: Radio.status === "failed" ? Radio.name + " · " + Radio.why : (Radio.name.length > 0 ? Radio.name : "Pick a station")
                    color: Theme.text()
                    font.family: Theme.body
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                }
            }
            VolumeBar {
                id: volume
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                value: Radio.volume
                onStepped: (d) => Radio.stepVolume(d)
                onPicked: (v) => Radio.setVolumeTo(v)
            }
        }
    }

    readonly property bool playingNow: ["connecting", "playing", "buffering"].indexOf(Radio.status) >= 0

    component Tab: Item {
        property string name
        property string label
        width: tabText.implicitWidth
        height: parent.height
        readonly property bool current: Radio.tab === name
        Text { style: Theme.textStyle(); styleColor: Theme.shadow;
            id: tabText
            anchors.verticalCenter: parent.verticalCenter
            text: parent.label.toUpperCase()
            color: parent.current ? Theme.accent() : (tabMouse.containsMouse ? Theme.text() : Theme.muted())
            font.family: Theme.display
            font.pixelSize: 13
            font.weight: Font.Bold
            font.letterSpacing: 1.5
        }
        Rectangle {
            visible: parent.current
            anchors.bottom: parent.bottom
            width: parent.width
            height: 2
            color: Theme.accent()
        }
        PressArea {
            id: tabMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: panel.view(parent.name, Radio.country, Radio.genre)
        }
        Accessible.role: Accessible.PageTab
        Accessible.name: label
    }

    // A small square choice, like the mock's BY NAME / BY GENRE.
    component Choice: Item {
        property string label
        property bool on
        signal picked()
        width: choiceRow.implicitWidth
        height: 22
        Row {
            id: choiceRow
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 9
                height: 9
                color: parent.parent.on ? Theme.accent() : "transparent"
                border.color: parent.parent.on ? Theme.accent() : Theme.track
            }
            Text { style: Theme.textStyle(); styleColor: Theme.shadow;
                text: parent.parent.label.toUpperCase()
                color: parent.parent.on ? Theme.accent() : (choiceMouse.containsMouse ? Theme.text() : Theme.muted())
                font.family: Theme.display
                font.pixelSize: 11
                font.weight: Font.Bold
                font.letterSpacing: 1.2
            }
        }
        PressArea {
            id: choiceMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: parent.picked()
        }
        Accessible.role: Accessible.RadioButton
        Accessible.name: label
        Accessible.checked: on
    }

    // A capitals text button in the accent (SEARCH, + ADD).
    component TextButton: Item {
        id: tb
        property string label
        property bool framed: false
        signal clicked()
        width: tbText.implicitWidth + (framed ? 24 : 4)
        height: framed ? 28 : 24
        opacity: enabled ? 1 : 0.6
        Rectangle {
            visible: tb.framed
            anchors.fill: parent
            color: tbMouse.containsMouse && tb.enabled ? Theme.tint(0.12) : "transparent"
            border.color: tb.enabled ? Theme.accent() : Theme.track
        }
        Text { style: Theme.textStyle(); styleColor: Theme.shadow;
            id: tbText
            anchors.centerIn: parent
            text: tb.label.toUpperCase()
            color: tb.enabled ? Theme.accent() : Theme.muted()
            font.family: Theme.display
            font.pixelSize: 12
            font.weight: Font.Bold
            font.letterSpacing: 1.2
        }
        PressArea {
            id: tbMouse
            anchors.fill: parent
            enabled: tb.enabled
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tb.clicked()
        }
        Accessible.role: Accessible.Button
        Accessible.name: label
    }

    component StationRow: Item {
        id: row
        required property var modelData
        required property int index
        width: ListView.view.width
        height: 46
        readonly property bool current: modelData.id === Radio.station && Radio.status !== "idle"
        readonly property bool fav: panel.favs.indexOf(modelData.id) >= 0
        readonly property bool dead: panel.deadIds.indexOf(modelData.id) >= 0
        readonly property bool own: panel.ownIds.indexOf(modelData.id) >= 0

        Rectangle {
            anchors.fill: parent
            color: row.current ? Theme.tint(0.10) : (rowMouse.containsMouse ? Theme.card() : "transparent")
        }
        Rectangle { visible: row.current; width: 2; height: parent.height; color: Theme.accent() }
        Rectangle { visible: !row.current; anchors.bottom: parent.bottom; x: 14; width: parent.width - 28; height: 1; color: Theme.rowLine }

        PressArea {
            id: rowMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            // Right: the station's stream address on the clipboard, for
            // another player (MN, 2026-12-30). Nothing is sent.
            onClicked: (m) => {
                if (m.button === Qt.RightButton) copied.copy(Radio.streamLink(row.modelData.id), "STREAM LINK")
                else if (row.current) Radio.togglePause()
                else Radio.play(row.modelData.id)
            }
        }

        Rectangle {
            id: square
            opacity: row.dead && !row.current ? 0.45 : 1
            x: 14
            anchors.verticalCenter: parent.verticalCenter
            width: 30
            height: 30
            color: "#2a2830"
            HudIcon {
                anchors.centerIn: parent
                size: 12
                lineWidth: 2.6
                name: row.current && panel.playingNow ? "pause" : "play"
                filled: !(row.current && panel.playingNow)
                color: row.current ? Theme.accent() : Theme.textSoft()
            }
        }
        Column {
            opacity: row.dead && !row.current ? 0.45 : 1
            anchors.left: square.right
            anchors.leftMargin: 10
            anchors.right: remove.visible ? remove.left : add.visible ? add.left : star.left
            anchors.verticalCenter: parent.verticalCenter
            Text { style: Theme.textStyle(); styleColor: Theme.shadow;
                width: parent.width
                elide: Text.ElideRight
                text: row.modelData.name
                color: row.current ? Theme.accent() : Theme.text()
                font.family: Theme.body
                font.pixelSize: 13
                font.weight: Font.DemiBold
            }
            Text { style: Theme.textStyle(); styleColor: Theme.shadow;
                width: parent.width
                elide: Text.ElideRight
                text: {
                    const parts = []
                    if (row.current) parts.push(Radio.status === "playing" ? "Playing" : Radio.status === "failed" ? "Doesn't play" : Radio.status === "paused" ? "Paused" : "Connecting")
                    else if (row.dead) parts.push("Didn't play last time")
                    if (panel.finding) {
                        if (row.modelData.genres.length > 0) parts.push(row.modelData.genres.join(", "))
                    } else if (row.modelData.genres.length > 0) parts.push(panel.genreName(row.modelData.genres[0]))
                    parts.push(row.modelData.country)
                    if (row.modelData.info.length > 0) parts.push(row.modelData.info)
                    return parts.join(" · ")
                }
                color: row.current && Radio.status === "failed" ? Theme.red : Theme.muted()
                font.family: Theme.body
                font.pixelSize: 11
            }
        }
        TextButton {
            id: add
            visible: panel.finding
            anchors.right: parent.right
            anchors.rightMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            label: row.own ? "✓ Added" : "+ Add"
            enabled: !row.own
            onClicked: Radio.addOwn(row.modelData.id)
        }
        IconButton {
            id: remove
            visible: row.own && !panel.finding
            anchors.right: star.left
            anchors.verticalCenter: parent.verticalCenter
            width: 30
            height: 34
            icon: "close"
            iconSize: 12
            color: Theme.dim()
            tip: "Remove this station"
            onClicked: Radio.removeOwn(row.modelData.id)
        }
        IconButton {
            id: star
            visible: !panel.finding
            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            width: 34
            height: 34
            icon: "star"
            iconSize: 16
            filled: row.fav
            color: row.fav ? Theme.accent() : Theme.dim()
            tip: row.fav ? "Remove from favorites" : "Add to favorites"
            onClicked: Radio.toggleFavourite(row.modelData.id)
        }
    }
}
