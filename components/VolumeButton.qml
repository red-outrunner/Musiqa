import QtQuick

IconButton {
    id: root
    required property real volume
    required property bool muted
    signal adjusted(real level)
    symbol: muted || volume === 0 ? "mute" : "volume"
    label: (muted ? "Unmute" : "Mute") + " · " + Math.round(volume * 100) + "% · Scroll to adjust"
    WheelHandler {
        target: null
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => {
            const delta = event.angleDelta.y ? event.angleDelta.y / 120 : event.pixelDelta.y / 40;
            if (delta) root.adjusted(Math.max(0, Math.min(1, root.volume + 0.05 * delta)));
            event.accepted = true;
        }
    }
}
