import QtQuick
import ".."
import "../theme.js" as Theme
import "guidekit.js" as GK

// One block of a GUIDE page (the kinds: guidekit.js).
Loader {
    id: block
    property var data_: ({})
    property var store: null
    property var icons: ({})
    /// Windows that are switched off (their ids).
    property var off: []
    /// A page's id or "win:poe2.planner".
    signal go(string where)
    signal play(string id, string title, string channel, int start)
    sourceComponent: data_.recipe ? recipe : data_.rows ? rows : data_.cards ? cards : data_.steps ? steps : data_.pick ? pick : data_.grid ? grid
        : data_.compass ? compass : data_.shot ? shot : data_.waves ? waves : data_.video ? video : data_.go ? go_ : data_.unsure ? unsure : words
    Component {
        id: words
        NoteText {
            width: block.width
            topPadding: block.data_.h ? 10 : 0
            text: block.data_.h ? block.data_.h.toUpperCase() : block.data_.p || block.data_.note || ""
            color: block.data_.h ? Theme.accent() : block.data_.note ? Theme.muted() : Theme.textSoft()
            font.family: block.data_.h ? Theme.display : Theme.body
            font.pixelSize: block.data_.h ? 15 : block.data_.note ? 12 : 14
            font.weight: block.data_.h ? Font.Bold : Font.Normal
            font.letterSpacing: block.data_.h ? 1.3 : 0
        }
    }
    Component { id: rows; GuideRows { width: block.width; rows: block.data_.rows; store: block.store; icons: block.icons } }
    Component { id: cards; GuideCards { width: block.width; cards: block.data_.cards; store: block.store; icons: block.icons } }
    Component { id: steps; GuideSteps { width: block.width; steps: block.data_.steps; scene: block.data_.scene || null; store: block.store; icons: block.icons } }
    Component { id: pick; GuidePick { width: block.width; choices: block.data_.pick; store: block.store; icons: block.icons } }
    Component { id: waves; GuideWaves { width: block.width; count: block.data_.waves; store: block.store; icons: block.icons } }
    // "A + B gives C": pictures with their names, signs between them.
    Component {
        id: recipe
        Rectangle {
            width: block.width
            height: flow.implicitHeight + 20
            color: Qt.rgba(1, 1, 1, 0.04)
            border.color: Theme.divider
            Flow {
                id: flow
                x: 10; y: 10
                width: parent.width - 20
                spacing: 8
                Repeater {
                    model: block.data_.recipe
                    delegate: Item {
                        id: part
                        required property string modelData
                        readonly property bool sign: modelData === "+" || modelData === ">" || modelData === "|"
                        readonly property bool state: modelData.charAt(0) === "#"
                        readonly property bool shipped: modelData.charAt(0) === "@"
                        width: sign ? 22 : state ? Math.min(150, stateText.implicitWidth + 20) : 92
                        height: 78
                        Text {
                            visible: part.sign
                            anchors.centerIn: parent
                            text: part.modelData === ">" ? "\u2192" : part.modelData === "|" ? "or" : "+"
                            color: Theme.accent()
                            font.family: Theme.display
                            font.pixelSize: part.modelData === "|" ? 14 : 22
                            font.weight: Font.Bold
                        }
                        Rectangle { visible: !part.sign; anchors.fill: parent; color: "#0f0f13"; border.color: part.state ? "#5b5862" : Theme.divider }
                        NoteText {
                            id: stateText
                            visible: part.state
                            anchors.centerIn: parent
                            width: Math.min(implicitWidth, 130)
                            horizontalAlignment: Text.AlignHCenter
                            color: Theme.text()
                            text: part.state ? part.modelData.slice(1) : ""
                        }
                        GuidePicture {
                            id: picture
                            visible: !part.sign && !part.state && has
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: part.shipped ? 11 : 6
                            box: part.shipped ? 56 : 40
                            name: part.sign || part.state ? "" : part.modelData
                            store: block.store
                            icons: block.icons
                        }
                        NoteText {
                            visible: !part.sign && !part.state && !part.shipped
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: picture.has ? 48 : Math.max(6, (parent.height - implicitHeight) / 2)
                            width: parent.width - 8
                            horizontalAlignment: Text.AlignHCenter
                            maximumLineCount: picture.has ? 2 : 4
                            elide: Text.ElideRight
                            font.pixelSize: 10
                            text: part.modelData
                        }
                    }
                }
            }
        }
    }
    // Troops in their lines.
    Component {
        id: grid
        Rectangle {
            width: block.width
            height: lineUp.height + 24
            color: "#0f0f13"
            border.color: Theme.divider
            Column {
                id: lineUp
                x: 14; y: 12
                spacing: 8
                NoteText { x: 74; color: Theme.red; text: "↑ the enemy" }
                Repeater {
                    model: block.data_.grid
                    delegate: Row {
                        id: troops
                        required property var modelData
                        spacing: 8
                        HeadText { width: 66; anchors.verticalCenter: parent.verticalCenter; text: troops.modelData[0] }
                        Repeater {
                            model: troops.modelData.slice(1)
                            delegate: Rectangle {
                                required property string modelData
                                width: 62; height: 62
                                color: "#17171c"
                                border.color: Theme.edge
                                GuidePicture { anchors.centerIn: parent; box: 56; name: parent.modelData; store: block.store; icons: block.icons }
                            }
                        }
                    }
                }
            }
        }
    }
    // What lies where around the start of the Atlas.
    Component {
        id: compass
        Grid {
            id: rose
            columns: 3
            spacing: 6
            Repeater {
                model: ["NW", "N", "NE", "W", "", "E", "SW", "S", "SE"]
                delegate: Rectangle {
                    id: place
                    required property string modelData
                    readonly property var it: modelData === "" ? ["", "@ziggurat", "You start here"] : (block.data_.compass.filter((c) => c[0] === modelData)[0] || null)
                    width: (block.width - 12) / 3
                    height: 96
                    color: modelData === "" ? Theme.tint(0.1) : Qt.rgba(1, 1, 1, it ? 0.04 : 0.015)
                    border.color: modelData === "" ? Theme.accent() : Theme.divider
                    HeadText { x: 8; y: 6; color: Theme.dim(); text: place.modelData }
                    GuidePicture { anchors.horizontalCenter: parent.horizontalCenter; y: 8; box: 44; name: place.it ? place.it[1] : ""; store: block.store; icons: block.icons }
                    NoteText { visible: !!place.it; anchors.horizontalCenter: parent.horizontalCenter; y: 56; width: parent.width - 16; horizontalAlignment: Text.AlignHCenter; maximumLineCount: 2; elide: Text.ElideRight; color: Theme.text(); text: place.it ? place.it[2] : "" }
                }
            }
        }
    }
    // A picture from the game.
    Component {
        id: shot
        Column {
            width: block.width
            spacing: 4
            Image {
                width: Math.min(block.width, implicitWidth, 620)
                height: implicitWidth > 0 ? width * implicitHeight / implicitWidth : 0
                source: "qrc:/qt/qml/GameCompanion/assets/poe2/guide/" + block.data_.shot + ".jpg"
                smooth: true
                mipmap: true
            }
            NoteText { width: parent.width; color: Theme.muted(); font.pixelSize: 13; text: block.data_.note || "" }
        }
    }
    // Videos: they play in Game Companion's own YouTube window.
    Component {
        id: video
        Column {
            width: block.width
            spacing: 4
            HeadText { topPadding: 10; bottomPadding: 2; color: Theme.accent(); font.pixelSize: 15; text: "WATCH IT" }
            Repeater {
                model: block.data_.video
                delegate: Rectangle {
                    id: film
                    required property var modelData
                    width: block.width
                    height: about.implicitHeight + 18
                    color: filmMouse.containsMouse ? Theme.tint(0.1) : Qt.rgba(1, 1, 1, 0.04)
                    border.color: filmMouse.containsMouse ? Theme.accent() : Theme.divider
                    Rectangle {
                        x: 10
                        anchors.verticalCenter: parent.verticalCenter
                        width: 40; height: 28
                        color: Theme.tint(0.16)
                        HudIcon { anchors.centerIn: parent; name: "play"; size: 16; color: Theme.accent() }
                    }
                    Column {
                        id: about
                        x: 62
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - x - 12
                        spacing: 1
                        NoteText { width: parent.width; color: Theme.text(); font.pixelSize: 14; text: film.modelData[1] }
                        NoteText { width: parent.width; color: Theme.muted(); text: GK.videoLine(film.modelData) }
                    }
                    PressArea { id: filmMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: block.play(film.modelData[0], film.modelData[1], film.modelData[2], film.modelData[6] || 0) }
                    Accessible.role: Accessible.Button
                    Accessible.name: "Play " + modelData[1]
                }
            }
        }
    }
    // On to another page or window.
    Component {
        id: go_
        Flow {
            width: block.width
            topPadding: 4
            spacing: 8
            Repeater {
                model: block.data_.go.filter((g) => block.off.indexOf(g[0].slice(4)) < 0)
                delegate: TextButton {
                    required property var modelData
                    height: 32
                    text: modelData[1] + " \u2192"
                    onClicked: block.go(modelData[0])
                }
            }
        }
    }
    Component {
        id: unsure
        Rectangle {
            width: block.width
            height: open.height + 24
            color: "transparent"
            border.color: Theme.edge
            Column {
                id: open
                x: 14; y: 12
                width: parent.width - 28
                spacing: 6
                HeadText { text: "NOT CONFIRMED" }
                Repeater {
                    model: block.data_.unsure
                    delegate: NoteText { required property string modelData; width: open.width; color: Theme.muted(); font.pixelSize: 13; text: "•  " + modelData }
                }
            }
        }
    }
}
