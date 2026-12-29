import QtQuick

Item {
    id: root
    property var tools
    property var track
    readonly property url source: track && track.fileUrl ? track.fileUrl : ""
    property string description: ""
    readonly property string label: description || (track && track.format ? track.format.toUpperCase() : "")
    readonly property bool active: Theme.uiActive && visible
    onActiveChanged: if (active && !description) delay.restart()
    onSourceChanged: { description = ""; if (active) delay.restart(); }
    onToolsChanged: delay.restart()
    // Rapid skips should not trigger file reads for every intermediate song.
    Timer {
        id: delay
        interval: 180
        onTriggered: if (root.active && root.tools && root.source.toString()) root.tools.requestQuality(root.source)
    }
    Connections {
        target: root.tools || null
        function onQualityReady(url, description) {
            if (url.toString() === root.source.toString()) root.description = description;
        }
    }
}
