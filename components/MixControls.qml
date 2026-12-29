import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtMultimedia
import MusicPlayer 1.0
import "TimeFormat.js" as TimeFormat

Popup {
    id: root
    required property var player
    readonly property var tools: player.tools
    function stamp(ms) {
        return ms < 0 ? "—" : TimeFormat.duration(ms) + "." + String(Math.floor(ms % 1000)).padStart(3, "0");
    }
    readonly property bool activeLoop: tools.loopB >= 0
    objectName: "mixControls"
    anchors.centerIn: parent
    width: Math.min(Theme.dp(470), parent.width - Theme.gap(24))
    height: Math.min(implicitHeight, parent.height - Theme.gap(24))
    focus: true
    padding: Theme.gap(20)
    modal: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    background: Rectangle { radius: Theme.dp(14); color: Theme.surface; border.color: Theme.border }
    contentItem: ScrollView {
        id: scroll
        contentWidth: availableWidth
        implicitHeight: column.implicitHeight
        clip: true
        ColumnLayout {
            id: column
            width: scroll.availableWidth
            spacing: Theme.gap(12)
            RowLayout {
                Layout.fillWidth: true
                Label {
                    Layout.fillWidth: true; wrapMode: Text.WordWrap
                    text: "Speed and A–B repeat"; color: Theme.text
                    font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(16); font.bold: true
                }
                IconButton { symbol: "close"; label: "Close playback controls"; onClicked: root.close() }
            }
            RowLayout {
                Layout.fillWidth: true
                Label { text: "Speed"; color: Theme.secondary; font: Theme.controlFont }
                ComboBox {
                    objectName: "playbackSpeedBox"
                    Layout.fillWidth: true
                    enabled: root.tools.hasFfmpeg
                    readonly property var rates: [0.5, 0.65, 0.75, 0.8, 0.9, 1, 1.1, 1.2, 1.25, 1.5, 1.75, 2]
                    model: rates.map(rate => rate === 1 ? "1×  ·  Normal" : rate + "×")
                    currentIndex: rates.indexOf(root.tools.speed)
                    displayText: currentIndex < 0 ? root.tools.speed + "×" : currentText
                    onActivated: index => root.tools.speed = rates[index]
                    Accessible.name: "Playback speed"
                    font: Theme.controlFont
                }
            }
            Label {
                Layout.fillWidth: true; wrapMode: Text.WordWrap
                text: root.tools.hasFfmpeg ? "Pitch stays the same. Speed resets when Musica closes." : "The installed audio library lacks the atempo filter."
                font: Theme.controlFont; color: Theme.secondary
            }
            Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.border }
            RowLayout {
                Layout.fillWidth: true
                IconButton {
                    symbol: root.player.playbackState === MediaPlayer.PlayingState ? "pause" : "play"
                    label: root.player.playbackState === MediaPlayer.PlayingState ? "Pause" : "Play"
                    enabled: root.player.seekable
                    onClicked: root.player.playbackState === MediaPlayer.PlayingState ? root.player.pause() : root.player.play()
                }
                PlaybackSlider {
                    objectName: "mixSeekSlider"
                    loopTools: root.tools
                    Layout.fillWidth: true
                    enabled: root.player.seekable
                    value: Theme.uiActive && root.visible ? root.player.position : 0
                    to: Math.max(1, root.player.duration)
                    onValueRequested: target => root.player.position = target
                }
                Label { text: root.stamp(Theme.uiActive && root.visible ? root.player.position : 0); color: Theme.text; font: Theme.controlFont }
            }
            RowLayout {
                Layout.fillWidth: true
                ActionButton {
                    objectName: "markLoopA"; text: "Set A"; primary: false
                    enabled: Theme.uiActive && root.visible && root.player.seekable && root.player.position <= root.player.duration - 250
                    onClicked: root.tools.markA(root.player.position)
                }
                Label { text: root.stamp(root.tools.loopA); color: Theme.secondary; font: Theme.controlFont }
                Item { Layout.fillWidth: true }
                ActionButton { objectName: "clearLoop"; text: "Clear"; primary: false; enabled: root.tools.loopA >= 0; onClicked: root.tools.clearLoop() }
            }
            RowLayout {
                Layout.fillWidth: true
                ActionButton {
                    objectName: "markLoopB"; text: "Set B"
                    enabled: Theme.uiActive && root.visible && root.tools.loopA >= 0 && root.player.position >= root.tools.loopA + 250
                    onClicked: root.tools.markB(root.player.position)
                }
                Label { text: root.stamp(root.tools.loopB); color: Theme.secondary; font: Theme.controlFont }
            }
            Label {
                Layout.fillWidth: true; wrapMode: Text.WordWrap; font: Theme.controlFont
                color: root.activeLoop ? Theme.accent : Theme.secondary
                text: root.activeLoop ? "Repeating A–B. Clear the loop or seek outside it to continue."
                    : root.tools.loopA < 0 ? "Choose a starting point and press Set A." : "Play or seek at least 0.25 seconds ahead, then press Set B."
            }
        }
    }
}
