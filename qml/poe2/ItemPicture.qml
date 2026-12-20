import QtQuick

// An item's picture from the game (the kit's `icon` address): shown once
// it is kept on disk (PriceStore.iconUrl fetches it once, then never
// again), taking no room before that. Still: nothing here animates.
Item {
    id: pic
    /// The price store (its `iconUrl`).
    property var store: null
    /// The game's picture address ("" for none).
    property string url: ""
    /// The room it may take.
    property int box: 40
    readonly property bool ready: image.status === Image.Ready
    width: ready ? box : 0
    height: ready ? box : 0
    visible: ready
    Image {
        id: image
        anchors.fill: parent
        source: pic.store && pic.url ? pic.store.iconUrl(pic.url) : ""
        fillMode: Image.PreserveAspectFit
        asynchronous: true
        cache: true
        smooth: true
    }
}
