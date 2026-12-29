import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import MusicPlayer 1.0

ColumnLayout {
    id: root
    required property var controller
    property bool monitoring: false
    readonly property var diagnostics: controller ? controller.appDiagnostics : null
    readonly property var environment: controller ? controller.desktopEnvironment : null
    spacing: Theme.gap(12)
    Layout.fillWidth: true
    Label { text: "Laptop and performance"; color: Theme.text; font: Theme.controlFont }
    Label { text: "Desktop controls: " + (root.controller ? root.controller.desktopControlsName : "Unavailable"); color: Theme.secondary; font: Theme.controlFont; wrapMode: Text.WordWrap; Layout.fillWidth: true }
    Label { text: "Battery saver"; color: Theme.text; font: Theme.controlFont }
    ComboBox {
        objectName: "batterySaverModeBox"
        Layout.fillWidth: true
        model: ["Off", "On battery power", "Always"]
        currentIndex: Math.max(0, ["off", "battery", "always"].indexOf(Theme.preferences.batterySaverMode))
        onActivated: function(index) { Theme.preferences.batterySaverMode = ["off", "battery", "always"][index]; }
        font: Theme.controlFont; Accessible.name: "Battery saver mode"
    }
    Label {
        objectName: "batterySaverStatus"
        text: (Theme.preferences.batterySaverActive ? "Battery saver is active." : "Battery saver is inactive.")
            + (root.environment && root.environment.powerMonitoringAvailable ? (Theme.preferences.onBattery ? " Running on battery." : " External power connected.") : " Automatic power detection is unavailable in this session.")
        color: Theme.secondary; font: Theme.controlFont; wrapMode: Text.WordWrap; Layout.fillWidth: true
        Accessible.role: Accessible.StaticText
    }
    Label { text: "Reduces decorative effects and display updates. Audio mixing and scrolling keep their normal timing."; color: Theme.muted; font: Theme.controlFont; wrapMode: Text.WordWrap; Layout.fillWidth: true }
    CheckBox {
        objectName: "pauseOnDisconnectCheckBox"
        text: "Pause when the audio output disconnects"; checked: Theme.preferences.pauseOnDisconnect
        onToggled: Theme.preferences.pauseOnDisconnect = checked
        font: Theme.controlFont; palette.text: Theme.text; Layout.fillWidth: true
        contentItem: Text { text: parent.text; font: parent.font; color: Theme.text; wrapMode: Text.WordWrap; leftPadding: parent.indicator.width + parent.spacing; verticalAlignment: Text.AlignVCenter }
    }
    CheckBox {
        objectName: "resumeAfterSleepCheckBox"
        text: "Resume playback after waking"; checked: Theme.preferences.resumeAfterSleep
        onToggled: Theme.preferences.resumeAfterSleep = checked
        font: Theme.controlFont; palette.text: Theme.text; Layout.fillWidth: true
        contentItem: Text { text: parent.text; font: parent.font; color: Theme.text; wrapMode: Text.WordWrap; leftPadding: parent.indicator.width + parent.spacing; verticalAlignment: Text.AlignVCenter }
    }
    Label { text: "Resumes an already playing song only when its previous output is available. Headphone detection depends on the system audio backend."; color: Theme.muted; font: Theme.controlFont; wrapMode: Text.WordWrap; Layout.fillWidth: true }
    property var audio: ({})
    readonly property var scan: controller ? controller.libraryBackend.lastScan : ({})
    readonly property real ahead: Number(audio.bufferMs || 0)
    readonly property real target: Number(audio.targetMs || 0)
    readonly property bool low: target > 0 && !audio.complete && ahead < 250
    component Detail: Text {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        color: Theme.secondary
        font: Theme.controlFont
        wrapMode: Text.WordWrap
        textFormat: Text.PlainText
        Accessible.name: text
    }
    Rectangle {
        objectName: "audioDiagnosticsDashboard"
        Layout.fillWidth: true
        implicitHeight: panel.implicitHeight + Theme.gap(32)
        radius: Theme.dp(10)
        color: Theme.input
        border.color: Theme.border
        ColumnLayout {
            id: panel
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: Theme.gap(16) }
            spacing: Theme.gap(9)
            Detail { text: "Audio diagnostics"; color: Theme.text; font.bold: true }
            GridLayout {
                Layout.fillWidth: true
                columns: panel.width >= Theme.dp(360) ? 2 : 1
                columnSpacing: Theme.gap(16)
                rowSpacing: Theme.gap(8)
                Repeater {
                    model: [
                        ["Decoder CPU", root.diagnostics ? root.diagnostics.decoderCpuPercent.toFixed(2) + "%" : "—"],
                        ["App memory", root.diagnostics ? root.diagnostics.memoryMiB.toFixed(1) + " MiB" : "—"],
                        ["Audio buffers", ((root.audio.pcmBytes || 0) / 1048576).toFixed(1) + " MiB"],
                        ["Interruptions", String(root.audio.interruptions || 0)]
                    ]
                    delegate: ColumnLayout {
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: Theme.gap(2)
                        Detail { text: parent.modelData[0] }
                        Detail { color: Theme.accent; text: parent.modelData[1]; font.bold: true; font.pointSize: Theme.textSize(15) }
                    }
                }
            }
            Detail {
                objectName: "audioBufferStatus"
                text: root.audio.complete && root.ahead > 0 ? "Buffered to the end · " + (root.ahead / 1000).toFixed(1) + " s ahead"
                    : root.target <= 0 ? "No active buffer"
                    : (root.low ? "Buffer low" : "Playback buffer") + " · " + (root.ahead / 1000).toFixed(2)
                        + " of " + (root.target / 1000).toFixed(2) + " s ahead"
            }
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: Theme.dp(6)
                radius: height / 2
                color: Theme.border
                Rectangle {
                    width: parent.width * (root.target > 0 ? Math.min(1, root.ahead / root.target) : 0)
                    height: parent.height; radius: parent.radius
                    color: root.low ? "#e79a3e" : Theme.accent
                }
            }
            Detail {
                text: (root.audio.underruns || 0) + " buffer underruns · " + (root.audio.outputErrors || 0) + " output errors or disconnects this session"
            }
            Detail {
                objectName: "processMeasurements"
                text: root.diagnostics ? "App CPU " + root.diagnostics.cpuPercent.toFixed(1) + "% · Startup "
                    + (root.diagnostics.startupMs >= 0 ? root.diagnostics.startupMs + " ms" : "measuring…")
                    : "Process measurements are available when running the application."
            }
            Detail {
                visible: root.scan.updated !== undefined
                text: "Last scan · " + (root.scan.updated || 0) + " processed · " + (root.scan.reused || 0)
                    + " reused · " + (root.scan.removed || 0) + " removed"
            }
            Detail {
                text: "100% CPU represents one core. Measurements refresh here every second."
                color: Theme.muted
            }
        }
    }
    Detail {
        text: "On battery power, Musica stops loudness, full waveform and duplicate scans. Restart them after reconnecting power."
        color: Theme.muted
    }
    Timer {
        interval: 1000
        repeat: true
        running: root.monitoring && root.visible && !!root.controller && root.controller.uiActive
        triggeredOnStart: true
        onTriggered: {
            if (root.diagnostics) root.diagnostics.refresh();
            root.audio = root.controller.playbackBackend.audioDiagnostics();
        }
    }
}
