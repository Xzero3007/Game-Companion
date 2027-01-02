import QtQuick
import "guidekit.js" as GK

// The GUIDE window's memory (MN, 2027-01-02): which page shows. The pages
// themselves are in guidekit.js; nothing is loaded while the window is shut.
QtObject {
    id: store
    property bool on: false
    /// GC_DEMO=guide opens the start page, guide=simulacrum a page,
    /// guide=simulacrum+600 that far down.
    property string demo: ""
    readonly property var asked: /(?:^|,)guide(?:=(\w+))?(?:\+(\d+))?(?:,|$)/.exec(demo)
    property bool shown: false
    /// The page's id, "" for the start page.
    property string topic: ""
    /// The pages seen before this one (the back button).
    property var before: []
    property string query: ""

    onOnChanged: if (!on) shown = false
    Component.onCompleted: if (asked) { topic = asked[1] && GK.topic(asked[1]) ? asked[1] : ""; shown = true }

    function go(id) {
        if (id === topic) return
        before = before.concat([topic]).slice(-30)
        topic = id
    }
    function back() {
        if (before.length === 0) return
        topic = before[before.length - 1]
        before = before.slice(0, -1)
    }
    /// Opens the window at a page (another window's "Guide" button).
    function open(id) { query = ""; go(id); shown = true }
}
