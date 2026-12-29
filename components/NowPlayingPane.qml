import QtQuick
import MusicPlayer 1.0
import QtQuick.Controls
import QtQuick.Layouts
import "TimeFormat.js" as TimeFormat

Rectangle {
    id: root
    property var track: null
    property var waveform: null
    property var tools: null
    property bool remaining: false
    signal timeRequested()
    signal focusRequested()
    signal mixRequested()
    property bool playing: false
    property bool shuffled: false
    property int repeatMode: 0
    property real position: 0
    property real duration: 0
    property real volume: 0.65
    property bool muted: false
    property bool seekable: false
    property bool fullscreen: false
    property bool queueOpen: false
    property alias queueButtonItem: nowPlayingQueueControl
    function focusPlayback() { playPause.forceActiveFocus(Qt.TabFocusReason); }
    signal fullscreenRequested
    signal shareSongRequested
    signal shareScreenshotRequested
    signal closeRequested
    signal artistRequested(var credit)
    signal albumRequested
    signal playPauseRequested
    signal previousRequested
    signal nextRequested
    signal shuffleRequested
    signal repeatRequested
    signal favoriteRequested
    signal seekRequested(real position)
    signal volumeRequested(real volume)
    signal muteRequested
    signal queueRequested
    signal menuRequested(Item anchor)
    signal lyricsRequested()
    signal bookmarksRequested()
    function time(ms) {
        return TimeFormat.duration(ms);
    }
    gradient: Gradient {
        GradientStop {
            position: 0
            color: Theme.nowPlayingTop
        }
        GradientStop {
            position: 0.75
            color: Theme.background
        }
        GradientStop {
            position: 1
            color: Theme.background
        }
    }
    ArtworkBackdrop {
        id: backdrop
        objectName: "artworkBackdrop"
        anchors.fill: parent
        track: root.track
        visible: Theme.preferences.artworkBackground && !Theme.preferences.highContrast && !!root.track
        opacity: Theme.light ? 0.62 : 0.74
    }
    // Preserve the colors around the cover and shade the text and controls.
    Rectangle {
        id: shade
        anchors.fill: parent
        visible: backdrop.visible
        readonly property real controlsStart: Math.max(0.15, Math.min(0.9,
            (detailsScroll.x + nowPlayingContent.x + controlsColumn.x) / Math.max(1, width)))
        function tone(alpha) {
            return Qt.rgba(Theme.background.r, Theme.background.g, Theme.background.b, alpha);
        }
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: shade.tone(0.04) }
            GradientStop { position: shade.controlsStart * 0.45; color: shade.tone(0.12) }
            GradientStop { position: shade.controlsStart; color: shade.tone(0.78) }
            GradientStop { position: 1; color: shade.tone(0.74) }
        }
    }
    Rectangle {
        anchors { top: parent.top; left: parent.left; right: parent.right }
        height: detailsScroll.y + Theme.gap(96)
        visible: backdrop.visible
        gradient: Gradient {
            GradientStop { position: 0; color: shade.tone(0.92) }
            GradientStop { position: 0.32; color: shade.tone(0.78) }
            GradientStop { position: 0.62; color: shade.tone(0.30) }
            GradientStop { position: 0.84; color: shade.tone(0.06) }
            GradientStop { position: 1; color: shade.tone(0) }
        }
    }
    // A painted Rectangle doesn't consume input. Keep this behind the visible
    // controls so artwork and empty space cannot activate covered library rows.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        preventStealing: true
        onPressed: function(mouse) { mouse.accepted = true; }
        onWheel: function(event) { event.accepted = true; }
    }
    RowLayout {
        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            margins: Theme.gap(28)
        }
        spacing: Theme.gap(12)
        IconButton {
            objectName: "closeNowPlayingButton"
            symbol: "back"
            label: "Back (Alt+Left)"
            onClicked: root.closeRequested()
        }
        ColumnLayout {
            spacing: Theme.gap(5)
            Text {
                text: "NOW PLAYING"
                font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(10)
                font.weight: Font.DemiBold
                font.letterSpacing: 2
                color: Theme.accent
            }
            Text {
                text: root.track ? root.track.album : ""
                font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(12)
                color: Theme.secondary
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
            Layout.fillWidth: true
        }
        Button {
            objectName: "nowPlayingMixButton"
            visible: !!root.tools
            horizontalPadding: Theme.gap(12); verticalPadding: Theme.gap(7)
            text: root.tools ? (root.tools.loopB >= 0 ? "A–B  " : "") + root.tools.speed + "×" : ""
            Accessible.name: "Playback speed and A–B repeat"
            ToolTip.visible: hovered || visualFocus
            ToolTip.text: Accessible.name
            onClicked: root.mixRequested()
            Keys.onReturnPressed: clicked()
            contentItem: Text { text: parent.text; font: Theme.controlFont; color: Theme.accent }
            background: Rectangle { radius: height / 2; color: parent.hovered ? Theme.hover : Theme.surface; border.color: parent.visualFocus ? Theme.accent : Theme.border }
        }
        IconButton {
            objectName: "focusModeButton"
            symbol: "focusMode"; label: "Distraction-free listening"
            enabled: !!root.track
            onClicked: root.focusRequested()
        }
        IconButton {
            objectName: "nowPlayingFullscreenButton"
            symbol: root.fullscreen ? "collapse" : "expand"
            label: (root.fullscreen ? "Exit fullscreen" : "Fullscreen Now Playing") + (Theme.preferences.shortcuts.fullscreen ? " (" + Theme.preferences.shortcuts.fullscreen + ")" : "")
            checked: root.fullscreen
            onClicked: root.fullscreenRequested()
        }
        IconButton {
            objectName: "nowPlayingShareButton"
            symbol: "share"; label: "Share song or screenshot"
            enabled: !!root.track
            onClicked: shareOptions.popup()
            Menu {
                id: shareOptions
                font: Theme.controlFont
                palette.window: Theme.surface; palette.text: Theme.text; palette.windowText: Theme.text
                palette.highlight: Theme.accent; palette.highlightedText: Theme.onAccent
                MenuItem { objectName: "nowPlayingShareSong"; text: "Share audio file…"; onTriggered: root.shareSongRequested() }
                MenuItem { objectName: "nowPlayingShareScreenshot"; text: "Share screenshot…"; onTriggered: root.shareScreenshotRequested() }
            }
        }
        IconButton {
            id: nowPlayingQueueControl
            objectName: "nowPlayingQueueButton"
            symbol: "queue"
            label: root.queueOpen ? "Close play queue" : "Open play queue"
            checked: root.queueOpen
            onClicked: root.queueRequested()
        }
    }
    Flickable {
        id: detailsScroll
        objectName: "nowPlayingScroll"
        anchors {
            fill: parent
            leftMargin: Theme.gap(24); rightMargin: Theme.gap(24)
            topMargin: Theme.controlHeight(80); bottomMargin: root.fullscreen ? clock.height + Theme.gap(16) : Theme.gap(20)
        }
        clip: true
        contentWidth: width
        contentHeight: nowPlayingContent.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        LibraryScrollHandler { view: detailsScroll }
        ScrollBar.vertical: ScrollBar {}
    RowLayout {
        id: nowPlayingContent
        width: Math.min(detailsScroll.width, Theme.dp(990))
        x: (detailsScroll.width - width) / 2
        y: Math.max(0, (detailsScroll.height - implicitHeight) / 2)

        spacing: Theme.gap(root.width < Theme.dp(850) ? 20 : 32)
        CoverArt {
            objectName: "nowPlayingArtwork"
            TapHandler { onDoubleTapped: root.fullscreenRequested() }
            HoverHandler { id: artworkHover; cursorShape: Qt.PointingHandCursor }
            ToolTip.visible: artworkHover.hovered
            ToolTip.delay: 600
            ToolTip.text: root.fullscreen ? "Double-click to leave fullscreen" : "Double-click for fullscreen"
            Layout.preferredWidth: Math.min(Theme.dp(430), root.width * 0.36, Math.max(Theme.dp(110), root.height - Theme.dp(160)))
            Layout.preferredHeight: Layout.preferredWidth
            Layout.alignment: Qt.AlignVCenter
            albumName: Theme.coverName(root.track); artwork: root.track ? root.track.artwork : ""
            artStyle: root.track ? root.track.artStyle : 0
            radius: Theme.dp(14)
        }
        ColumnLayout {
            id: controlsColumn
            Layout.fillWidth: true
            Layout.maximumWidth: Theme.dp(520)
            Layout.alignment: Qt.AlignVCenter
            spacing: Theme.gap(root.height < Theme.dp(600) ? 8 : 17)
            Text {
                objectName: "sourceQuality"
                AudioQuality { id: quality; tools: root.tools; track: root.track }
                text: quality.label || "LOCAL AUDIO"
                Layout.fillWidth: true; Layout.minimumWidth: 0; wrapMode: Text.WordWrap
                color: Theme.muted
                font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(9)
                font.letterSpacing: 1.6
            }
            RowLayout {
                Layout.fillWidth: true
                Text {
                    id: songTitle
                    objectName: "nowPlayingTitle"
                    text: root.track ? root.track.title : "Nothing playing yet"
                    Layout.fillWidth: true
                    // Keep a two-line slot so titles never shift the controls below.
                    Layout.preferredHeight: Math.ceil(titleFontMetrics.height) * maximumLineCount
                    Layout.minimumHeight: Layout.preferredHeight
                    Layout.maximumHeight: Layout.preferredHeight
                    color: Theme.text
                    font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(root.height < Theme.dp(600) ? 22 : 36)
                    font.weight: Font.DemiBold
                    font.letterSpacing: -0.8
                    verticalAlignment: Text.AlignVCenter
                    wrapMode: Text.WordWrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    FontMetrics {
                        id: titleFontMetrics
                        font: songTitle.font
                    }
                }
                IconButton {
                    objectName: "nowPlayingFavoriteButton"
                    symbol: "heart"
                    label: root.track && root.track.favorite ? "Remove from favorites" : "Add to favorites"
                    glyphColor: root.track && root.track.favorite ? "#ef4444" : Theme.muted
                    filled: !!root.track && root.track.favorite
                    enabled: !!root.track
                    onClicked: root.favoriteRequested()
                }
                IconButton {
                    id: moreButton
                    objectName: "nowPlayingMoreButton"
                    symbol: "more"
                    label: "Song options"
                    enabled: !!root.track
                    onClicked: root.menuRequested(moreButton)
                }
            }
            ArtistLinks {
                objectName: "nowPlayingArtistLink"
                Layout.fillWidth: true
                track: root.track
                placeholder: "Choose a song from your library"
                color: Theme.accent
                font.pointSize: Theme.textSize(root.height < Theme.dp(600) ? 14 : 21)
                onArtistChosen: function(credit) { root.artistRequested(credit); }
            }
            Button {
                id: albumLink
                Keys.onReturnPressed: clicked()
                Keys.onEnterPressed: clicked()
                objectName: "nowPlayingAlbumLink"
                Layout.fillWidth: true
                padding: Theme.gap(0)
                hoverEnabled: true
                enabled: !!root.track
                Accessible.name: "Go to album " + (root.track ? root.track.album : "")
                contentItem: Text {
                    text: root.track ? "From  " + root.track.album : ""
                    color: albumLink.hovered ? Theme.secondary : Theme.muted
                    font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(12)
                    font.underline: albumLink.hovered || albumLink.visualFocus
                    elide: Text.ElideRight
                }
                background: Item {}
                onClicked: root.albumRequested()
            }
            RowLayout {
                Layout.fillWidth: true
                ActionButton { objectName: "nowPlayingLyricsButton"; text: "Lyrics"; symbol: "lyrics"; primary: false; enabled: !!root.track; onClicked: root.lyricsRequested() }
                ActionButton { objectName: "nowPlayingBookmarksButton"; text: "Chapters"; symbol: "bookmark"; Accessible.name: "Chapters and bookmarks"; primary: false; enabled: !!root.track; onClicked: root.bookmarksRequested() }
                Item { Layout.fillWidth: true }
            }
            ColumnLayout {
                Layout.fillWidth: true
                Layout.topMargin: root.height < 600 ? 1 : 12
                spacing: Theme.gap(1)
                RowLayout {
                    Layout.fillWidth: true
                    spacing: Theme.gap(6)
                    IconButton {
                        objectName: "buildWaveform"
                        visible: !!root.waveform && root.waveform.available && !root.waveform.complete
                        symbol: root.waveform && root.waveform.scanning ? "close" : "waveform"
                        label: root.waveform && root.waveform.scanning ? "Cancel waveform analysis" : "Build full waveform for this song"
                        onClicked: root.waveform.scanning ? root.waveform.cancel() : root.waveform.generate()
                    }
                    PlaybackSlider {
                        id: seekSlider
                        loopTools: root.tools
                        waveform: root.waveform
                        verticalPadding: 1
                        Layout.preferredHeight: Theme.controlHeight(40)
                        objectName: "nowPlayingSeekSlider"
                        Layout.fillWidth: true
                        to: Math.max(1, root.duration)
                        value: root.position
                        enabled: root.seekable
                        onValueRequested: target => root.seekRequested(target)
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    TimeButton {
                        objectName: "nowPlayingTime"
                        elapsed: root.position; duration: root.duration; remaining: root.remaining
                        font.pointSize: Theme.textSize(10)
                        onClicked: root.timeRequested()
                    }
                    Item {
                        Layout.fillWidth: true
                    }
                    Text {
                        text: root.time(root.duration)
                        color: Theme.muted
                        font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(10)
                    }
                }
            }
            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: root.width < 850 ? 10 : 18
                IconButton {
                    symbol: "shuffle"
                    label: "Toggle shuffle"
                    checkable: true
                    checked: root.shuffled
                    onClicked: root.shuffleRequested()
                }
                IconButton {
                    symbol: "previous"
                    label: "Previous track"
                    onClicked: root.previousRequested()
                    enabled: !!root.track
                }
                IconButton {
                    id: playPause
                    objectName: "nowPlayingPlayPauseButton"
                    symbol: root.playing ? "pause" : "play"
                    label: root.playing ? "Pause" : "Play"
                    implicitWidth: Theme.dp(58)
                    implicitHeight: Theme.dp(58)
                    padding: Theme.gap(17)
                    surfaceColor: Theme.accent
                    glyphColor: Theme.onAccent
                    enabled: !!root.track
                    onClicked: root.playPauseRequested()
                }
                IconButton {
                    symbol: "next"
                    label: "Next track"
                    enabled: !!root.track
                    onClicked: root.nextRequested()
                }
                Item {
                    Layout.preferredWidth: Theme.dp(36)
                    Layout.preferredHeight: Theme.dp(36)
                    IconButton {
                        anchors.fill: parent
                        symbol: "repeat"
                        label: root.repeatMode === 0 ? "Repeat off" : root.repeatMode === 1 ? "Repeat all" : "Repeat one"
                        checkable: true
                        checked: root.repeatMode > 0
                        onClicked: root.repeatRequested()
                    }
                    Text {
                        anchors {
                            top: parent.top
                            right: parent.right
                        }
                        text: "1"
                        color: Theme.accent
                        font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(9)
                        visible: root.repeatMode === 2
                    }
                }
            }
            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: Theme.gap(12)
                VolumeButton {
                    objectName: "nowPlayingMute"
                    muted: root.muted; volume: root.volume
                    onAdjusted: level => root.volumeRequested(level)
                    onClicked: root.muteRequested()
                }
                PlaybackSlider {
                    objectName: "nowPlayingVolumeSlider"
                    Layout.preferredWidth: Math.min(Theme.dp(155), root.width * 0.22)
                    volumeControl: true
                    muted: root.muted
                    value: root.volume
                    onValueRequested: target => root.volumeRequested(target)
                }
            }
        }
    }
    }

    Text {
        id: clock
        objectName: "fullscreenClock"
        visible: root.fullscreen
        anchors { bottom: parent.bottom; bottomMargin: Theme.gap(6); horizontalCenter: parent.horizontalCenter }
        color: Theme.secondary
        font: Theme.controlFont
        text: Qt.formatTime(new Date(), "hh:mm")
        Timer {
            running: Theme.uiActive && clock.visible
            repeat: true
            triggeredOnStart: true
            interval: 1000
            onTriggered: clock.text = Qt.formatTime(new Date(), "hh:mm")
        }
    }
}
