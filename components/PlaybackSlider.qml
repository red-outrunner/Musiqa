import QtQuick
import QtQuick.Controls
import MusicPlayer 1.0
import "TimeFormat.js" as TimeFormat

Slider {
    id: control
    property bool volumeControl: false
    property bool muted: false
    readonly property bool highlighted: hovered || pressed || visualFocus
    readonly property real travel: Math.max(1, availableWidth - handle.width)
    readonly property real hoverPosition: Math.min(1, Math.max(0,
        (pointer.point.position.x - leftPadding - handle.width / 2) / travel))
    readonly property real previewPosition: hovered && !pressed && !volumeControl ? hoverPosition : visualPosition
    readonly property string readout: volumeControl ? Math.round(value * 100) + "%" + (muted ? " · Muted" : "")
        : TimeFormat.duration(valueAt(mirrored ? 1 - previewPosition : previewPosition))

    from: 0
    focusPolicy: Qt.StrongFocus
    hoverEnabled: true
    implicitHeight: Math.max(Theme.dp(26), Theme.preferences.largeControls ? Theme.dp(36) : 0)
    horizontalPadding: Theme.dp(2)
    stepSize: volumeControl ? 0.02 : 0
    Accessible.name: volumeControl ? "Volume" : "Playback position"
    Accessible.description: volumeControl ? readout : TimeFormat.duration(value) + " of " + TimeFormat.duration(to)
    HoverHandler { id: pointer; cursorShape: Qt.PointingHandCursor }

    background: Rectangle {
        x: control.leftPadding
        y: (control.height - height) / 2
        width: control.availableWidth
        height: Theme.dp(control.highlighted ? 5 : 4)
        radius: height / 2
        color: Theme.border
        Rectangle {
            x: control.mirrored ? parent.width - width : 0
            width: parent.width * control.position
            height: parent.height
            radius: parent.radius
            color: control.muted ? Theme.muted : Theme.accent
        }
    }
    handle: Rectangle {
        x: control.leftPadding + control.visualPosition * control.travel
        y: (control.height - height) / 2
        width: Theme.dp(12)
        height: width
        radius: width / 2
        visible: control.enabled
        color: control.muted ? Theme.muted : Theme.accent
        border.color: Theme.surface
        border.width: 1
        Rectangle {
            visible: control.visualFocus
            anchors.fill: parent
            anchors.margins: -Theme.dp(3)
            radius: width / 2
            color: "transparent"
            border.color: Theme.accent
            border.width: 2
        }
    }
    ToolTip {
        visible: control.enabled && control.visible && control.highlighted
        x: control.leftPadding + control.handle.width / 2 + control.previewPosition * control.travel - width / 2
        y: -height - Theme.gap(2)
        text: control.readout
        font: Theme.controlFont
        contentItem: Text { text: control.readout; color: Theme.text; font: Theme.controlFont }
        background: Rectangle { color: Theme.raised; radius: Theme.dp(6); border.color: Theme.border }
    }
}
