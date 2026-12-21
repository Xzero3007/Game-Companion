import QtQuick
import "../theme.js" as Theme

// An amount of a currency with the game's picture of it (MN, 2026-12-21:
// "überall auch die Bilder nutzen"): "15 [chaos orb]". Until the picture
// is kept on disk, or for a currency without one, its short name stands
// there. Nothing here animates.
Row {
    id: money
    /// The price store (`coin`, `iconUrl`).
    property var store: null
    property string amount: ""
    /// The trade site's currency id ("chaos", "exalted", "divine" …).
    property string currency: ""
    property string before: ""
    /// The short name also beside the picture.
    property bool named: true
    property color color: Theme.text()
    property int size: 14
    property bool bold: true
    property string family: Theme.display
    readonly property var shortNames: ({ exalted: "ex", divine: "div", chaos: "chaos" })
    spacing: 3
    Text {
        anchors.verticalCenter: parent.verticalCenter
        text: money.before + money.amount
        color: money.color
        font.family: money.family
        font.pixelSize: money.size
        font.weight: money.bold ? Font.Bold : Font.Normal
        style: Theme.textStyle(); styleColor: Theme.shadow
    }
    ItemPicture {
        id: coin
        anchors.verticalCenter: parent.verticalCenter
        store: money.store
        url: money.store ? money.store.coin(money.currency) : ""
        box: money.size + 6
    }
    Text {
        anchors.verticalCenter: parent.verticalCenter
        // Beside the picture too, unless there is no room (`named`).
        visible: !coin.ready || money.named
        text: money.shortNames[money.currency] || money.currency
        color: money.color
        font.family: money.family
        font.pixelSize: money.size
        font.weight: money.bold ? Font.Bold : Font.Normal
        style: Theme.textStyle(); styleColor: Theme.shadow
    }
}
