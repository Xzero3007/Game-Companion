import QtQuick
import GameCompanion
import ".."
import "../theme.js" as Theme
import "guide.js" as Guide

// The crafting helper's GUIDE (MN, 2026-12-20: explanations to read in the
// window, in plain words, with pictures): the topics on the left, the
// chosen one on the right as text, rows of item pictures ("A + B gives C")
// and items with what they do. The pictures are the game's, kept on disk
// (PriceStore.iconUrl); an item whose picture is not known shows its name
// only. Still: nothing here animates.
Item {
    id: guide
    /// The price store: its kit knows the items' pictures.
    property var pictures: null
    property string topic: Guide.TOPICS[0].id
    /// Item name -> the game's picture address.
    property var icons: ({})
    property bool asked: false
    readonly property var current: {
        for (let i = 0; i < Guide.TOPICS.length; i++) if (Guide.TOPICS[i].id === topic) return Guide.TOPICS[i]
        return Guide.TOPICS[0]
    }
    onVisibleChanged: load()
    Component.onCompleted: load()
    function load() {
        if (!visible || asked || !pictures) return
        asked = true
        pictures.kit("icons", [Guide.names()]).then(function (m) { if (m) guide.icons = m }, function () { })
    }

    // The topics.
    Column {
        id: topics
        width: 210
        Repeater {
            model: Guide.TOPICS
            delegate: Item {
                id: entry
                required property var modelData
                readonly property bool on: guide.topic === modelData.id
                width: topics.width
                height: 32
                Rectangle { anchors.fill: parent; color: entry.on ? Qt.rgba(224 / 255, 165 / 255, 38 / 255, 0.1) : entryMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.04) : "transparent" }
                Rectangle { width: 2; height: parent.height; color: Theme.accent; visible: entry.on }
                Text {
                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: entry.modelData.title.toUpperCase()
                    color: entry.on ? Theme.accent : Theme.textSoft()
                    font.family: Theme.display
                    font.pixelSize: 12
                    font.weight: Font.Bold
                    font.letterSpacing: 1.3
                }
                MouseArea {
                    id: entryMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { guide.topic = entry.modelData.id; page.contentY = 0 }
                }
            }
        }
    }
    Rectangle { x: topics.width; width: 1; height: parent.height; color: Theme.divider }

    // The chosen topic.
    WheelScroll { anchors.fill: page; flick: page; step: 80 }
    Flickable {
        id: page
        x: topics.width + 20
        width: parent.width - x
        height: parent.height
        contentHeight: content.implicitHeight + 16
        clip: true
        interactive: false
        boundsBehavior: Flickable.StopAtBounds
        Column {
            id: content
            width: Math.min(page.width - 12, 860)
            spacing: 10
            Text {
                topPadding: 10
                text: guide.current.title.toUpperCase()
                color: Theme.text()
                font.family: Theme.display
                font.pixelSize: 20
                font.weight: Font.Bold
                font.letterSpacing: 1.5
            }
            Text {
                width: parent.width
                visible: text.length > 0
                wrapMode: Text.WordWrap
                text: guide.current.lead
                color: Theme.text()
                font.family: Theme.body
                font.pixelSize: 14
            }
            Repeater {
                model: guide.current.blocks
                delegate: Loader {
                    id: block
                    required property var modelData
                    width: content.width
                    sourceComponent: modelData.recipe ? recipe : modelData.rows ? rows : words
                    Component {
                        id: words
                        Text {
                            width: block.width
                            wrapMode: Text.WordWrap
                            topPadding: block.modelData.h ? 8 : 0
                            text: block.modelData.h ? block.modelData.h.toUpperCase() : block.modelData.p || block.modelData.note || ""
                            color: block.modelData.h ? Theme.accent : block.modelData.note ? Theme.dim() : Theme.textSoft()
                            font.family: block.modelData.h ? Theme.display : Theme.body
                            font.pixelSize: block.modelData.h ? 13 : block.modelData.note ? 12 : 13
                            font.weight: block.modelData.h ? Font.Bold : Font.Normal
                            font.letterSpacing: block.modelData.h ? 1.3 : 0
                        }
                    }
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
                                    model: block.modelData.recipe
                                    delegate: Item {
                                        id: part
                                        required property var modelData
                                        readonly property bool sign: modelData === "+" || modelData === ">" || modelData === "|"
                                        readonly property bool state: String(modelData).charAt(0) === "#"
                                        width: sign ? 22 : state ? Math.min(150, stateText.implicitWidth + 20) : 92
                                        height: 78
                                        Text {
                                            visible: part.sign
                                            anchors.centerIn: parent
                                            text: part.modelData === ">" ? "\u2192" : part.modelData === "|" ? "or" : "+"
                                            color: Theme.accent
                                            font.family: Theme.display
                                            font.pixelSize: part.modelData === "|" ? 14 : 22
                                            font.weight: Font.Bold
                                        }
                                        Rectangle {
                                            visible: !part.sign
                                            anchors.fill: parent
                                            color: "#0f0f13"
                                            border.color: part.state ? "#5b5862" : Theme.divider
                                        }
                                        Text {
                                            id: stateText
                                            visible: part.state
                                            anchors.centerIn: parent
                                            width: Math.min(implicitWidth, 130)
                                            horizontalAlignment: Text.AlignHCenter
                                            wrapMode: Text.WordWrap
                                            text: part.state ? String(part.modelData).slice(1) : ""
                                            color: Theme.text()
                                            font.family: Theme.body
                                            font.pixelSize: 11
                                        }
                                        ItemPicture {
                                            id: picture
                                            visible: !part.sign && !part.state && ready
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            y: 6
                                            box: 40
                                            store: guide.pictures
                                            url: !part.sign && !part.state && guide.icons[part.modelData] ? guide.icons[part.modelData] : ""
                                        }
                                        Text {
                                            visible: !part.sign && !part.state
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            y: picture.ready ? 48 : Math.max(6, (parent.height - implicitHeight) / 2)
                                            width: parent.width - 8
                                            horizontalAlignment: Text.AlignHCenter
                                            wrapMode: Text.WordWrap
                                            maximumLineCount: picture.ready ? 2 : 4
                                            elide: Text.ElideRight
                                            text: part.sign || part.state ? "" : part.modelData
                                            color: Theme.textSoft()
                                            font.family: Theme.body
                                            font.pixelSize: 10
                                        }
                                    }
                                }
                            }
                        }
                    }
                    // An item's picture with what it does.
                    Component {
                        id: rows
                        Column {
                            width: block.width
                            spacing: 3
                            Repeater {
                                model: block.modelData.rows
                                delegate: Rectangle {
                                    id: line
                                    required property var modelData
                                    width: block.width
                                    height: Math.max(38, lineText.implicitHeight + 14)
                                    color: Qt.rgba(1, 1, 1, 0.04)
                                    Rectangle { width: 2; height: parent.height; color: "#3a3842" }
                                    ItemPicture {
                                        x: 10
                                        anchors.verticalCenter: parent.verticalCenter
                                        box: 30
                                        store: guide.pictures
                                        url: line.modelData[0] && guide.icons[line.modelData[0]] ? guide.icons[line.modelData[0]] : ""
                                    }
                                    Text {
                                        id: lineText
                                        x: line.modelData[0] ? 50 : 12
                                        width: parent.width - x - 10
                                        anchors.verticalCenter: parent.verticalCenter
                                        wrapMode: Text.WordWrap
                                        text: line.modelData[1]
                                        color: Theme.text()
                                        font.family: Theme.body
                                        font.pixelSize: 13
                                    }
                                }
                            }
                        }
                    }
                }
            }
            Text {
                width: parent.width
                topPadding: 6
                wrapMode: Text.WordWrap
                text: "Item texts and recipes: poe2db.tw and the Fextralife wiki. Mod pools: Path of Building Community (MIT). Pictures: Grinding Gear Games."
                color: Theme.dim()
                font.family: Theme.body
                font.pixelSize: 11
            }
        }
    }
}
