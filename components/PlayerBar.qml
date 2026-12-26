import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import MusicPlayer 1.0

Rectangle {
    id: root
    required property var controller
    readonly property var player: controller.playbackBackend
    readonly property var library: controller.libraryBackend
    readonly property var track: controller.currentTrack
    readonly property bool stacked: width < Theme.dp(1100)
    function focusCover() { coverButton.forceActiveFocus(Qt.TabFocusReason); }
    signal coverOpened(Item button)
    signal transitionsRequested()
    signal sleepRequested()
    implicitHeight: Math.max(Theme.dp(104), footerGrid.implicitHeight + Theme.gap(24))
    height: implicitHeight
    color: Theme.surface
    Rectangle { width: parent.width; height: 1; color: Theme.border }
    GridLayout {
        id: footerGrid
        anchors.fill: parent
        anchors.margins: Theme.gap(12)
        columns: root.stacked ? 2 : 3
        columnSpacing: Theme.gap(14)
        rowSpacing: Theme.gap(6)
        RowLayout {
            Layout.row: 0; Layout.column: 0
            Layout.rowSpan: root.stacked ? 1 : 2
            Layout.fillWidth: true; Layout.minimumWidth: 0
            Layout.preferredWidth: Math.min(Theme.dp(300), root.width * 0.4)
            spacing: Theme.gap(10)
            Button {
                id: coverButton
                objectName: "nowPlayingCoverButton"
                Keys.onReturnPressed: clicked()
                Keys.onEnterPressed: clicked()
                Rectangle {
                    anchors.fill: parent; anchors.margins: -Theme.dp(3)
                    visible: parent.visualFocus || parent.hovered
                    color: "transparent"; radius: Theme.dp(8)
                    border.width: 2; border.color: Theme.accent
                }
                Layout.preferredWidth: Theme.dp(44); Layout.preferredHeight: Theme.dp(44)
                padding: 0; enabled: !!root.track
                Accessible.name: "Open now playing"
                ToolTip.visible: hovered && enabled; ToolTip.text: "Open Now Playing · Double-click for fullscreen"
                background: Item {}
                contentItem: CoverArt { radius: Theme.dp(7); albumName: Theme.coverName(root.track); artwork: root.track ? root.track.artwork : ""; artStyle: root.track ? root.track.artStyle : 0; opacity: root.track ? 1 : 0.65 }
                onClicked: {
                    if (!visualFocus) root.coverOpened(coverButton);
                    root.controller.toggleNowPlaying(visualFocus);
                }
            }
            ColumnLayout {
                Layout.fillWidth: true; Layout.minimumWidth: 0
                spacing: Theme.gap(4)
                Text {
                    objectName: "footerSongTitle"
                    HoverHandler { id: titleHover; enabled: !!root.track; cursorShape: Qt.PointingHandCursor }
                    TapHandler { enabled: !!root.track; onTapped: root.controller.toggleNowPlaying() }
                    ToolTip.visible: titleHover.hovered
                    ToolTip.delay: 600
                    ToolTip.text: "Open Now Playing"
                    text: root.track ? root.track.title : "No song selected"
                    color: Theme.text; font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(12)
                    font.weight: Font.DemiBold; elide: Text.ElideRight
                    Layout.fillWidth: true; Layout.minimumWidth: 0
                }
                ArtistLinks {
                    objectName: "footerArtistLink"
                    Layout.fillWidth: true; Layout.minimumWidth: 0
                    track: root.track
                    placeholder: root.track ? "" : "Choose a song to play"
                    onArtistChosen: function(credit) { root.controller.openArtistCredit(credit); }
                }
            }
            IconButton {
                objectName: "footerFavoriteButton"; symbol: "heart"
                Layout.preferredWidth: Theme.dp(28); Layout.preferredHeight: Theme.dp(28)
                padding: Theme.gap(6)
                label: root.track && root.track.favorite ? "Remove from favorites" : "Add to favorites"
                enabled: !!root.track; filled: !!root.track && root.track.favorite
                glyphColor: filled ? "#ef4444" : Theme.muted
                onClicked: root.library.toggleFavorite(root.controller.currentUrl)
            }
        }
        RowLayout {
            Layout.row: 0; Layout.column: 1
            Layout.fillWidth: true; Layout.alignment: Qt.AlignHCenter
            spacing: Theme.gap(10)
            Item { Layout.fillWidth: true }
            IconButton {
                objectName: "shuffleButton"; symbol: "shuffle"
                Layout.preferredWidth: Theme.dp(28); Layout.preferredHeight: Theme.dp(28)
                padding: Theme.gap(6)
                label: root.controller.shuffleEnabled ? "Turn shuffle off" : "Turn shuffle on"
                checked: root.controller.shuffleEnabled
                onClicked: root.controller.shuffleEnabled = !root.controller.shuffleEnabled
            }
            IconButton {
                objectName: "previousButton"; symbol: "previous"; label: "Previous song"
                Layout.preferredWidth: Theme.dp(28); Layout.preferredHeight: Theme.dp(28)
                padding: Theme.gap(6)
                enabled: root.controller.queueUrls.length > 0; onClicked: root.controller.previousTrack()
            }
            IconButton {
                objectName: "playPauseButton"; symbol: root.controller.isPlaying ? "pause" : "play"
                label: root.controller.isPlaying ? "Pause" : "Play"
                enabled: !!root.track || root.controller.visibleTracks.count > 0 || root.controller.queueItems.length > 0
                Layout.preferredWidth: Theme.dp(42); Layout.preferredHeight: Theme.dp(42)
                surfaceColor: Theme.accent; glyphColor: Theme.onAccent
                onClicked: root.controller.togglePlayback()
            }
            IconButton {
                objectName: "nextButton"; symbol: "next"; label: "Next song"
                Layout.preferredWidth: Theme.dp(28); Layout.preferredHeight: Theme.dp(28)
                padding: Theme.gap(6)
                enabled: root.controller.queueUrls.length > 0; onClicked: root.controller.nextTrack(false)
            }
            IconButton {
                objectName: "repeatButton"; symbol: "repeat"
                Layout.preferredWidth: Theme.dp(28); Layout.preferredHeight: Theme.dp(28)
                padding: Theme.gap(6)
                label: root.controller.repeatMode === 0 ? "Repeat off" : root.controller.repeatMode === 1 ? "Repeat queue" : "Repeat song"
                checked: root.controller.repeatMode !== 0
                onClicked: root.controller.repeatMode = (root.controller.repeatMode + 1) % 3
                Text { visible: root.controller.repeatMode === 2; anchors.right: parent.right; anchors.top: parent.top; text: "1"; color: Theme.accent; font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(9) }
            }
            Item { Layout.fillWidth: true }
        }
        RowLayout {
            Layout.row: 1; Layout.column: root.stacked ? 0 : 1
            Layout.columnSpan: 1
            Layout.fillWidth: true
            spacing: Theme.gap(8)
            TimeButton {
                objectName: "footerTime"
                elapsed: root.visible && root.controller.uiActive ? root.player.position : 0
                duration: root.player.duration
                remaining: root.controller.showRemaining
                onClicked: root.controller.showRemaining = !root.controller.showRemaining
            }
            PlaybackSlider {
                id: progress
                objectName: "progressSlider"
                loopTools: root.player.tools
                waveform: root.player.waveformEnabled ? root.player.waveform : null
                verticalPadding: 1
                Layout.fillWidth: true; Layout.minimumWidth: Theme.dp(60)
                to: Math.max(1, root.player.duration)
                value: root.visible && root.controller.uiActive ? root.player.position : 0
                enabled: !!root.track && root.player.seekable
                onValueRequested: target => root.controller.seekPlayback(target)
                Accessible.name: "Song position"
            }
            Text {
                text: root.controller.formatTime(root.player.duration); color: Theme.muted
                font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(9)
                Layout.preferredWidth: Math.max(implicitWidth, Theme.dp(32))
            }
        }
        RowLayout {
            Layout.row: root.stacked ? 1 : 0; Layout.column: root.stacked ? 1 : 2
            Layout.rowSpan: root.stacked ? 1 : 2; Layout.columnSpan: 1
            Layout.fillWidth: true; Layout.alignment: Qt.AlignVCenter
            spacing: Theme.gap(6)
            Item { Layout.fillWidth: root.stacked }
            IconButton {
                objectName: "queueButton"; symbol: "queue"; label: "Play queue"
                Layout.preferredWidth: Theme.dp(28); Layout.preferredHeight: Theme.dp(28)
                padding: Theme.gap(6)
                checked: root.controller.queueOpen; onClicked: root.controller.queueOpen = !root.controller.queueOpen
            }
            IconButton {
                objectName: "playerMoreButton"; symbol: "more"; label: "More playback options"
                Layout.preferredWidth: Theme.dp(28); Layout.preferredHeight: Theme.dp(28)
                padding: Theme.gap(6)
                checked: root.player.tools.loopB >= 0 || root.player.tools.speed !== 1 || root.player.crossfadeEnabled || root.player.sleepAfterTrack || root.player.sleepRemainingMs > 0 || root.player.equalizerEnabled
                onClicked: playerMore.popup()
                Menu {
                    id: playerMore
                    objectName: "playerMoreMenu"
                    font: Theme.controlFont
                    MenuItem { objectName: "crossfadeSettingsButton"; text: "Gapless / crossfade · " + (root.player.crossfadeEnabled ? root.player.crossfadeSeconds + " s" : "Off"); onTriggered: root.transitionsRequested() }
                    MenuItem {
                        objectName: "mixControlsButton"
                        text: "Speed and A–B repeat · " + root.player.tools.speed + "×" + (root.player.tools.loopB >= 0 ? " · Looping" : "")
                        onTriggered: root.controller.openMixControls()
                    }
                    MenuItem { objectName: "sleepTimerButton"; text: "Sleep timer" + (root.player.sleepAfterTrack || root.player.sleepRemainingMs > 0 ? " · Active" : ""); onTriggered: root.sleepRequested() }
                    MenuItem { objectName: "paletteButton"; text: "Command palette  " + Theme.preferences.shortcuts.palette; onTriggered: root.controller.openCommands() }
                    MenuItem { objectName: "audioSettingsButton"; text: "Audio output & equalizer…"; onTriggered: root.controller.openAudioSettings() }
                }
            }
            VolumeButton {
                objectName: "muteButton"
                muted: root.controller.muted; volume: root.library.volume
                onAdjusted: level => { root.library.volume = level; root.controller.muted = false; }
                Layout.preferredWidth: Theme.dp(28); Layout.preferredHeight: Theme.dp(28)
                padding: Theme.gap(6)
                onClicked: root.controller.muted = !root.controller.muted
            }
            PlaybackSlider {
                objectName: "volumeSlider"
                Layout.preferredWidth: Theme.dp(90)
                volumeControl: true
                muted: root.controller.muted
                value: root.library.volume
                onValueRequested: target => { root.library.volume = target; root.controller.muted = false; }
            }
            Item { Layout.fillWidth: root.stacked }
        }
    }
}
