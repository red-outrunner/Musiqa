import QtQuick
import QtQuick.Controls

Rectangle {
    id: root
    required property var controller
    required property var track
    readonly property real duration: track ? track.duration || 0 : 0
    readonly property real position: {
        if (!track || !track.fileUrl || duration < 600000 || !controller) return 0;
        const player = controller.playbackBackend;
        if (!player.tools.resumeLongTracks) return 0;
        if (controller.currentUrl === track.fileUrl && controller.uiActive)
            return player.position >= 5000 && player.position < duration - 10000 ? player.position : 0;
        return player.tools.resumePosition(track.fileUrl, duration);
    }
    visible: position > 0
    anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
    height: Theme.dp(6)
    color: "#cd111820"
    Rectangle {
        height: parent.height
        width: parent.width * (root.duration ? root.position / root.duration : 0)
        color: Theme.accent
    }
    Accessible.role: Accessible.ProgressBar
    Accessible.name: visible ? Math.floor(position / duration * 100) + "% played · " + controller.formatTime(position) + " of " + controller.formatTime(duration) : ""
    HoverHandler { id: hover; parent: root.parent; enabled: root.visible }
    ToolTip.visible: hover.hovered && visible
    ToolTip.text: Accessible.name
}
