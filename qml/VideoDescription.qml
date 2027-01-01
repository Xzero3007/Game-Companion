import QtQuick
import GameCompanion
import "theme.js" as Theme

// A YouTube video's description ("info text"), asked only when it is opened
// (Streams.loadDescription, kept here for the session). Links open in the
// person's browser on a click; a link to a YouTube video is handed to
// `playVideo`, a time mark to `seekTo`. The text can be selected and copied.
Rectangle {
    id: box
    /// The video shown: { id, title, channel }; null = closed.
    property var video: null
    /// Whether time marks do something here (the player).
    property bool times: false
    signal playVideo(string id)
    signal seekTo(real seconds)
    signal closed()

    /// Descriptions read in this session, by video id.
    property var known: ({})
    property string html: ""
    property string state: ""
    property string why: ""

    function show(v) {
        video = v
        why = ""
        if (known[v.id] !== undefined) { html = known[v.id]; state = "ready"; return }
        html = ""
        state = "loading"
        Streams.loadDescription(v.id)
    }
    function close() { video = null; closed() }
    function follow(link) {
        if (link.indexOf("time:") === 0) { box.seekTo(Number(link.slice(5))); return }
        const id = Streams.videoId(link)
        if (id) box.playVideo(id)
        else Streams.openLink(link)
    }

    visible: !!video
    // Closed, its text lets the keys go (see newListBox in VideoWindow).
    enabled: visible
    color: Theme.menu()
    border.color: Theme.divider

    Connections {
        target: Streams
        function onDescriptionLoaded(id, html, error) {
            if (!error) { const k = box.known; k[id] = html; box.known = k }
            if (!box.video || box.video.id !== id) return
            box.html = html
            box.why = error
            box.state = error ? "failed" : "ready"
        }
    }

    // Clicks and the wheel stay here.
    MouseArea { anchors.fill: parent; hoverEnabled: true; onWheel: (w) => w.accepted = true }

    Rectangle {
        id: head
        width: parent.width
        height: 36
        color: Theme.headerTint()
        Text {
            anchors.left: parent.left
            anchors.leftMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            text: "DESCRIPTION"
            color: Theme.text()
            font.family: Theme.display
            font.pixelSize: 14
            font.weight: Font.Bold
            font.letterSpacing: 2
        }
        Row {
            anchors.right: parent.right
            anchors.rightMargin: 4
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            TextButton {
                height: 26
                visible: box.state === "ready" && box.html !== ""
                text: copied.running ? "Copied" : "Copy"
                onClicked: { body.selectAll(); body.copy(); body.deselect(); copied.restart() }
                Timer { id: copied; interval: 1500 }
            }
            IconButton { icon: "close"; iconSize: 12; color: Theme.muted(); tip: "Close the description"; onClicked: box.close() }
        }
    }
    Text {
        id: title
        anchors.top: head.bottom
        anchors.topMargin: 10
        x: 12
        width: parent.width - 24
        text: box.video ? (box.video.title || "") : ""
        visible: text !== ""
        color: Theme.text()
        font.family: Theme.body
        font.pixelSize: 13
        font.weight: Font.DemiBold
        wrapMode: Text.WordWrap
        maximumLineCount: 2
        elide: Text.ElideRight
    }
    Rectangle { id: line; anchors.top: title.bottom; anchors.topMargin: 8; width: parent.width; height: 1; color: Theme.divider }

    Flickable {
        id: flick
        anchors.top: line.bottom
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: 12
        clip: true
        contentHeight: body.height
        boundsBehavior: Flickable.StopAtBounds
        // Dragging selects text; the wheel scrolls.
        interactive: false
        TextEdit {
            id: body
            width: flick.width
            readOnly: true
            selectByMouse: true
            textFormat: TextEdit.RichText
            wrapMode: TextEdit.Wrap
            color: Theme.textSoft()
            selectionColor: Theme.accent()
            selectedTextColor: "#131217"
            font.family: Theme.body
            font.pixelSize: 13
            text: box.state === "ready" && box.html !== ""
                ? "<style>a{color:" + Theme.accent() + ";text-decoration:none}</style>" + box.html : ""
            onLinkActivated: (link) => box.follow(link)
            HoverHandler { cursorShape: body.hoveredLink ? Qt.PointingHandCursor : Qt.IBeamCursor }
        }
    }
    WheelScroll { flick: flick; step: 120 }
    Text {
        anchors.centerIn: flick
        width: flick.width
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        visible: text !== ""
        text: box.state === "loading" ? "Reading the description…"
            : box.state === "failed" ? "The description could not be read.\n" + box.why
            : box.state === "ready" && box.html === "" ? "This video has no description." : ""
        color: Theme.dim()
        font.family: Theme.body
        font.pixelSize: 12
    }
}
