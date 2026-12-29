import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: root
    required property var controller
    readonly property var track: controller.currentTrack
    readonly property var player: controller.playbackBackend
    readonly property bool reveal: hideTimer.running || controls.activeFocus || leave.visualFocus
    color: Theme.background
    focus: true
    function wake() { hideTimer.restart(); }
    function leaveMode() { controller.focusListening = false; }
    Timer { id: hideTimer; interval: 3000; running: Theme.uiActive }
    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.AllButtons
        onPositionChanged: root.wake()
        onClicked: root.wake()
        onWheel: event => { event.accepted = true; }
    }
    ColumnLayout {
        id: stack
        anchors.centerIn: parent
        width: Math.min(parent.width * 0.88, Theme.dp(760))
        spacing: Theme.gap(10)
        CoverArt {
            objectName: "focusArtwork"
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: Math.max(48, Math.min(root.height - info.implicitHeight - Theme.gap(190), stack.width * 0.88, Theme.dp(630)))
            Layout.preferredHeight: Layout.preferredWidth
            radius: Theme.dp(16)
            artwork: root.track ? root.track.artwork : ""
            albumName: Theme.coverName(root.track)
            TapHandler { onDoubleTapped: root.controller.toggleFullscreenNowPlaying() }
        }
        ColumnLayout {
            id: info
            Layout.fillWidth: true
            spacing: Theme.gap(4)
            Text {
                text: root.track ? root.track.title : "Nothing playing"
                Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                color: Theme.text; font.family: Theme.preferences.fontFamily
                font.pointSize: Theme.textSize(root.height < Theme.dp(580) ? 16 : 23); font.weight: Font.DemiBold
            }
            Text {
                text: root.track ? root.track.artist : ""
                Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                color: Theme.secondary; font: Theme.controlFont
            }
        }
        Rectangle {
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: stack.width * 0.65; Layout.preferredHeight: Theme.dp(3)
            color: Theme.border; radius: height / 2
            Rectangle {
                height: parent.height; radius: height / 2; color: Theme.accent
                width: root.player.duration && root.controller.uiActive ? parent.width * Math.min(1, root.player.position / root.player.duration) : 0
            }
        }
    }
    IconButton {
        id: leave
        objectName: "leaveFocusMode"
        anchors { top: parent.top; right: parent.right; margins: Theme.gap(14) }
        symbol: "close"; label: "Exit distraction-free mode (Esc)"
        onClicked: root.leaveMode()
        opacity: root.reveal || hovered ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: !Theme.uiActive || Theme.preferences.reduceEffects ? 0 : 180 } }
    }
    RowLayout {
        id: controls
        anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter; bottomMargin: Theme.gap(14) }
        opacity: root.reveal || hover.hovered || previous.visualFocus || play.visualFocus || next.visualFocus ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: !Theme.uiActive || Theme.preferences.reduceEffects ? 0 : 180 } }
        HoverHandler { id: hover; onHoveredChanged: root.wake() }
        spacing: Theme.gap(16)
        IconButton { id: previous; symbol: "previous"; label: "Previous track"; onClicked: root.controller.previousTrack() }
        IconButton {
            id: play
            symbol: root.controller.isPlaying ? "pause" : "play"
            label: root.controller.isPlaying ? "Pause" : "Play"
            surfaceColor: Theme.accent; glyphColor: Theme.onAccent
            onClicked: root.controller.togglePlayback()
        }
        IconButton { id: next; symbol: "next"; label: "Next track"; onClicked: root.controller.nextTrack(false) }
    }
}
