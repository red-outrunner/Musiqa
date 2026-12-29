import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import MusicPlayer 1.0

ColumnLayout {
    id: root
    required property var player
    property var controller: null
    Layout.fillWidth: true
    spacing: Theme.gap(10)
    Label { text: "Audio output"; color: Theme.text; font: Theme.controlFont }
    ComboBox {
        objectName: "outputDeviceBox"
        Layout.fillWidth: true
        model: root.player.outputDevices
        textRole: "name"
        valueRole: "id"
        currentIndex: {
            const devices = root.player.outputDevices;
            for (let i = 0; i < devices.length; ++i)
                if (devices[i].id === root.player.outputDeviceId) return i;
            return 0;
        }
        onActivated: function(index) { root.player.outputDeviceId = root.player.outputDevices[index].id; }
        font: Theme.controlFont
        Accessible.name: "Audio output device"
    }
    RowLayout {
        Layout.fillWidth: true
        Label { text: "Channels"; color: Theme.text; font: Theme.controlFont }
        ComboBox {
            objectName: "outputModeBox"
            Layout.fillWidth: true
            model: ["Stereo", "Mono"]
            currentIndex: root.player.outputMode === "mono" ? 1 : 0
            onActivated: function(index) { root.player.outputMode = index === 1 ? "mono" : "stereo"; }
            font: Theme.controlFont
            Accessible.name: "Mono or stereo output"
        }
    }
    Text {
        Layout.fillWidth: true
        text: "Uses shared system audio. EasyEffects can process Musica on Linux. On Windows, select an output configured for Equalizer APO or a virtual audio device. An unavailable selection falls back to the system default."
        wrapMode: Text.WordWrap; color: Theme.muted; font: Theme.controlFont
    }
    CheckBox {
        objectName: "deviceProfilesCheck"
        text: "Remember volume and equalizer for each output device"
        checked: root.player.tools.deviceProfiles
        onToggled: root.player.tools.deviceProfiles = checked
        font: Theme.controlFont; Layout.fillWidth: true
        contentItem: Text { text: parent.text; font: parent.font; color: Theme.text; wrapMode: Text.WordWrap; leftPadding: parent.indicator.width + parent.spacing; verticalAlignment: Text.AlignVCenter }
    }
    Label {
        text: "Active output · " + root.player.outputDeviceName
        color: Theme.muted; font: Theme.controlFont; wrapMode: Text.WrapAnywhere; Layout.fillWidth: true
    }
    Label { text: "ReplayGain · loudness"; color: Theme.text; font: Theme.controlFont }
    ComboBox {
        objectName: "replayGainModeBox"
        Layout.fillWidth: true; font: Theme.controlFont
        model: ["Off", "Track", "Album"]
        currentIndex: ["off", "track", "album"].indexOf(root.player.replayGainMode)
        onActivated: function(index) { root.player.replayGainMode = ["off", "track", "album"][index]; }
        Accessible.name: "ReplayGain playback mode"
    }
    Text {
        Layout.fillWidth: true
        text: "Track and Album modes use ReplayGain tags first. For untagged songs, you can measure volume in the background. Results stay on this device and leave music files unchanged."
        wrapMode: Text.WordWrap; color: Theme.muted; font: Theme.controlFont
    }
    RowLayout {
        Layout.fillWidth: true
        enabled: !!root.controller && root.player.tools.canAnalyze
        ComboBox {
            id: scope
            objectName: "analysisScope"
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            font: Theme.controlFont
            Accessible.name: "Songs to analyze"
            enabled: !root.player.tools.analyzing
            model: ["Current queue", "Visible songs", "Selected songs"]
        }
        ActionButton {
            objectName: "analyzeLoudness"
            text: root.player.tools.analyzing ? "Cancel" : "Analyze"
            onClicked: {
                if (root.player.tools.analyzing) { root.player.tools.cancelAnalysis(); return; }
                const urls = scope.currentIndex === 0 ? root.controller.queueUrls :
                    scope.currentIndex === 1 ? root.controller.visibleTracks.fileUrls() : root.controller.selectedUrls;
                if (urls.length) root.player.tools.analyze(urls);
                else root.controller.showToast("Choose a group with at least one song.");
            }
        }
    }
    Label {
        Layout.fillWidth: true
        text: root.player.onBattery ? "Connect external power to analyze loudness." :
            !root.player.tools.canAnalyze ? "The installed audio library lacks the ReplayGain filter." :
            root.player.tools.analysisStatus || "Analysis reads one file at a time and can increase CPU use."
        wrapMode: Text.WordWrap; color: Theme.secondary; font: Theme.controlFont
    }
}
