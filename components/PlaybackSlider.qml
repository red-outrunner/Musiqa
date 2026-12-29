import QtQuick
import QtQuick.Controls
import MusicPlayer 1.0
import "TimeFormat.js" as TimeFormat

Slider {
    id: control
    property bool volumeControl: false
    property bool muted: false
    property var waveform: null
    property var loopTools: null
    readonly property var samples: Theme.uiActive && visible && waveform ? waveform.levels : []
    // The two images only repaint as samples arrive. A clip follows playback.
    component Envelope: Canvas {
        required property color tint
        required property var levels
        onTintChanged: requestPaint()
        onLevelsChanged: requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);
            if (!levels.length || width < 1) return;
            const count = Math.max(1, Math.floor(width / Theme.dp(3)));
            const pitch = width / count;
            ctx.fillStyle = tint;
            for (let i = 0; i < count; ++i) {
                const start = Math.floor(i * levels.length / count);
                const end = Math.ceil((i + 1) * levels.length / count);
                let amplitude = 0;
                for (let j = start; j < end; ++j) amplitude = Math.max(amplitude, levels[j]);
                if (!amplitude) continue;
                const h = Math.max(2, Math.min(height, height * amplitude / 180));
                ctx.fillRect(Math.round(i * pitch), (height - h) / 2, Math.max(1, Math.floor(pitch - 1)), h);
            }
        }
    }
    signal valueRequested(real target)
    onMoved: valueRequested(value)
    Keys.onPressed: event => {
        if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) return;
        const step = volumeControl ? stepSize : Theme.preferences.seekSeconds * 1000;
        const page = volumeControl ? 0.1 : step * 5;
        let target = value;
        switch (event.key) {
        case Qt.Key_Home: target = from; break;
        case Qt.Key_End: target = to; break;
        case Qt.Key_PageUp: target += page; break;
        case Qt.Key_PageDown: target -= page; break;
        case Qt.Key_Left: target += mirrored ? step : -step; break;
        case Qt.Key_Right: target += mirrored ? -step : step; break;
        case Qt.Key_Up: target += step; break;
        case Qt.Key_Down: target -= step; break;
        default: return;
        }
        event.accepted = true;
        valueRequested(Math.max(from, Math.min(volumeControl ? to : to - 1, target)));
    }
    readonly property bool highlighted: hovered || pressed || visualFocus
    readonly property real travel: Math.max(1, availableWidth - handle.width)
    readonly property real hoverPosition: Math.min(1, Math.max(0,
        (pointer.point.position.x - leftPadding - handle.width / 2) / travel))
    readonly property real previewPosition: hovered && !pressed && !visualFocus && !volumeControl ? hoverPosition : visualPosition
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

    background: Item {
        id: rail
        x: control.leftPadding
        y: (control.height - height) / 2
        width: control.availableWidth
        height: control.availableHeight
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            height: control.samples.length ? Theme.dp(2) : Theme.dp(control.highlighted ? 5 : 4)
            radius: height / 2; color: Theme.border
            Rectangle {
                x: control.mirrored ? parent.width - width : 0
                width: parent.width * control.position
                height: parent.height; radius: parent.radius
                color: control.muted ? Theme.muted : Theme.accent
            }
        }
        Loader {
            anchors.fill: parent
            active: control.samples.length > 0
            sourceComponent: Item {
                transform: Scale { origin.x: rail.width / 2; xScale: control.mirrored ? -1 : 1 }
                Envelope { anchors.fill: parent; tint: Theme.muted; levels: control.samples; opacity: 0.75 }
                Item {
                    clip: true
                    height: parent.height; width: parent.width * control.position
                    Envelope { width: rail.width; height: parent.height; tint: Theme.accent; levels: control.samples }
                }
            }
        }
        Item {
            visible: !!control.loopTools && control.loopTools.loopA >= 0
            x: control.handle.width / 2
            width: control.travel
            height: parent.height
            function at(position) {
                const fraction = Math.min(1, Math.max(0, position / Math.max(1, control.to)));
                return width * (control.mirrored ? 1 - fraction : fraction);
            }
            readonly property real start: visible ? at(control.loopTools.loopA) : 0
            readonly property real end: visible && control.loopTools.loopB >= 0 ? at(control.loopTools.loopB) : start
            Rectangle {
                x: Math.min(parent.start, parent.end)
                width: Math.abs(parent.end - parent.start)
                height: parent.height
                color: Theme.accent; opacity: 0.18
            }
            Rectangle { x: parent.start - 1; width: 2; height: parent.height; color: Theme.accent }
            Rectangle { x: parent.end - 1; width: 2; height: parent.height; color: Theme.accent }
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
