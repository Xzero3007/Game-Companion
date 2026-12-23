import QtQuick
import GameCompanion

// The class look (MN, 2026-12-23): while Path of Exile 2 runs, the overlay
// takes on the colour of your ascendancy, and the price check its picture
// (Path of Building's own, fetched once and kept). The ascendancy is the
// followed build's, else the planner's. Off under Settings → Plugins
// ("Class look"): everything stays gold.
QtObject {
    id: look
    property bool on: false
    property string demo: ""
    property var follow: null
    readonly property var prefs: { try { return JSON.parse(Poe2.prefs) } catch (e) { return {} } }
    readonly property bool wanted: prefs.classLook !== false
    /// GC_DEMO=…,look=Stormweaver.
    readonly property string demoName: { const m = /(?:^|,)look=([^,]+)/.exec(demo); return m ? m[1] : "" }
    readonly property string ascendancy: demoName || (follow && follow.ascendancy) || (prefs.plannerBrief ? prefs.plannerBrief.ascendancy || "" : "")
    readonly property bool active: (demoName !== "" || on) && wanted && ascendancy !== ""

    property var looks: null
    /// { file, x, y, w, h, accent, light } or null.
    readonly property var now: active && looks && looks[ascendancy] ? looks[ascendancy] : null
    /// The class's picture as a file URL ("" until it is there).
    property string picture: ""
    readonly property string file: now ? now.file : ""

    onActiveChanged: load()
    function load() {
        if (!active || looks) return
        try { looks = JSON.parse(Poe2.dataFile("looks.json")).looks } catch (e) { looks = ({}) }
    }
    onNowChanged: Companion.setClassColours(now ? now.accent : "", now ? now.light : "")
    onFileChanged: picture = file ? Poe2Files.art(file) : ""
    property Connections art: Connections {
        target: Poe2Files
        function onArtReady(who, url) { if (who === look.file) look.picture = url }
    }
    function set(on) { Poe2.setPref("classLook", JSON.stringify(on)) }
    Component.onCompleted: load()
}
