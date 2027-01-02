import QtQuick

// A picture in the GUIDE: an item's (by its English name, through the price
// check's kit) or one shipped with the app ("@id"). Takes no room without one.
Item {
    id: picture
    property string name: ""
    property int box: 40
    /// The price store and the items' picture addresses (GuideWindow).
    property var store: null
    property var icons: ({})
    readonly property bool shipped: name.charAt(0) === "@"
    /// Has one, perhaps still on its way: room is kept for it.
    readonly property bool has: shipped || (name !== "" && !!icons[name])
    width: has ? box : 0
    height: has ? box : 0
    visible: has
    Image {
        anchors.fill: parent
        visible: picture.shipped
        source: picture.shipped ? "qrc:/qt/qml/GameCompanion/assets/poe2/guide/" + picture.name.slice(1) + ".png" : ""
        fillMode: Image.PreserveAspectFit
        smooth: true
        mipmap: true
    }
    ItemPicture {
        anchors.centerIn: parent
        box: picture.box
        store: picture.store
        url: !picture.shipped && picture.icons[picture.name] ? picture.icons[picture.name] : ""
    }
}
