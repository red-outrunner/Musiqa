import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import "QuickSettings.js" as Quick

Popup {
    id: root
    required property var controller
    objectName: "commandPalette"
    modal: true; focus: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    width: Math.min(Theme.dp(600), parent.width - Theme.gap(28))
    height: Math.min(Theme.dp(500), parent.height - Theme.gap(28))
    x: (parent.width - width) / 2
    y: (parent.height - height) / 3
    padding: Theme.gap(14)
    background: Rectangle { color: Theme.surface; border.color: Theme.border; radius: Theme.dp(16) }
    readonly property var commands: {
        const c = controller, keys = Theme.preferences.shortcuts;
        const actions = [
            ["Audio diagnostics", "Performance", () => c.openSettingsSection("Laptop and performance")],
            ["Search library", keys.search, () => c.focusSearch()],
            ["Play queue", "", () => { c.focusListening = false; c.queueOpen = true; }],
            [c.isPlaying ? "Pause playback" : "Play", keys.playPause, () => c.togglePlayback()],
            ["Next song", keys.next, () => c.nextTrack(false)],
            ["Previous song", keys.previous, () => c.previousTrack()],
            ["Now Playing", "", () => { c.focusListening = false; c.nowPlayingOpen = true; }],
            [(c.focusListening ? "Exit " : "") + "Distraction-free listening", "", () => c.focusListening = !c.focusListening],
            [(c.fullscreenNowPlaying ? "Exit fullscreen" : "Fullscreen Now Playing"), keys.fullscreen, () => c.toggleFullscreenNowPlaying()],
            ["Speed and A–B repeat", "", () => c.openMixControls()],
            ["Settings", keys.settings, () => c.openDisplaySettings()],
            ["Song columns", "", () => c.openSongColumnSettings()],
            ["Open audio files", keys.addFiles, () => c.openAudioFiles()],
            ["Sleep timer", "", () => c.openSleepTimer()],
            ["Shuffle queue", c.shuffleEnabled ? "On" : "Off", () => c.shuffleEnabled = !c.shuffleEnabled]
        ];
        for (const page of ["Discover", "Listening personality", "Musica Wrapped", "Custom tags", "Playlist folders", "Missing artwork", "Recently deleted", "Libraries & backups"])
            actions.push([page, "Library", () => c.openWorkspace(page)]);
        for (const [title, kind] of [["Daily mix", "daily"], ["Rediscover", "rediscover"], ["Forgotten favorites", "forgotten"],
                                   ["On this day", "anniversary"], ["Artist radio", "radio"], ["Smart queue", "queue"]])
            actions.push([title, "Discover", () => c.openWorkspace("Discover", kind)]);
        actions.push(["Duplicate files and audio fingerprints", "Library", () => c.openLibraryTools("duplicates")]);
        if (c.currentTrack) {
            actions.push(["Chapters and bookmarks", "", () => c.openTrackBookmarks(c.currentTrack)]);
            actions.push(["Lyrics", "", () => c.openLyrics(c.currentTrack)]);
            actions.push([c.currentTrack.favorite ? "Remove from favorites" : "Add to favorites", "", () => c.libraryBackend.toggleFavorite(c.currentUrl)]);
        }
        return actions.map(a => ({name: a[0], hint: a[1], run: a[2]})).concat(Quick.items(c, Theme.preferences));
    }
    readonly property var pins: Array.from(Theme.preferences.pinnedSettings)
    readonly property var matches: {
        const words = query.text.trim().toLowerCase().split(/\s+/);
        const filtered = commands.filter(item => words.every(word =>
            (item.name + " " + (item.hint || "") + (item.id ? " settings" : "")).toLowerCase().includes(word)));
        return filtered.filter(item => pins.includes(item.id)).concat(filtered.filter(item => !pins.includes(item.id)));
    }
    function execute(command) {
        if (!command) return;
        root.close();
        command.run();
    }
    function move(delta) {
        if (results.count) results.currentIndex = (results.currentIndex + delta + results.count) % results.count;
    }
    onOpened: { query.clear(); results.currentIndex = 0; query.forceActiveFocus(); }
    contentItem: ColumnLayout {
        spacing: Theme.gap(8)
        RowLayout {
            Layout.fillWidth: true
            TextField {
                id: query
                objectName: "commandSearch"
                Layout.fillWidth: true; Layout.minimumWidth: 0
                placeholderText: "Find a command or setting"
                Accessible.name: placeholderText
                font: Theme.controlFont
                onTextChanged: results.currentIndex = 0
                Keys.onDownPressed: root.move(1)
                Keys.onUpPressed: root.move(-1)
                Keys.onReturnPressed: root.execute(root.matches[results.currentIndex])
                Keys.onEnterPressed: root.execute(root.matches[results.currentIndex])
            }
            IconButton { symbol: "close"; label: "Close command palette"; onClicked: root.close() }
        }
        ListView {
            id: results
            objectName: "commandResults"
            Layout.fillWidth: true; Layout.fillHeight: true
            clip: true
            model: root.matches
            onModelChanged: currentIndex = count ? 0 : -1
            ScrollBar.vertical: ScrollBar {}
            Label {
                visible: !results.count
                anchors.centerIn: parent
                text: "No matching commands"
                font: Theme.controlFont; color: Theme.muted
            }
            delegate: ItemDelegate {
                id: row
                required property var modelData
                required property int index
                objectName: "commandRow" + index
                width: results.width - Theme.dp(12)
                height: Math.max(Theme.controlHeight(46), contentItem.implicitHeight + Theme.gap(6))
                Accessible.name: modelData.name + " " + (modelData.hint || "")
                onClicked: root.execute(modelData)
                Keys.onReturnPressed: clicked()
                background: Rectangle {
                    color: row.visualFocus || row.ListView.isCurrentItem ? Theme.selected : row.hovered ? Theme.hover : "transparent"
                    radius: Theme.dp(8)
                }
                contentItem: RowLayout {
                    Text {
                        text: row.modelData.name
                        Layout.fillWidth: true; Layout.minimumWidth: 0
                        font: Theme.controlFont; color: Theme.text; wrapMode: Text.WordWrap
                    }
                    Text { text: row.modelData.hint || ""; color: Theme.muted; font: Theme.controlFont }
                    IconButton {
                        objectName: "pinCommand" + row.index
                        visible: !!row.modelData.id
                        symbol: "pin"; checked: root.pins.includes(row.modelData.id)
                        label: (checked ? "Unpin " : "Pin ") + row.modelData.name
                        onClicked: { query.forceActiveFocus(); Quick.toggle(Theme.preferences, row.modelData.id); }
                    }
                }
            }
        }
        Text {
            Layout.fillWidth: true; wrapMode: Text.WordWrap
            text: "↑ ↓  Select     Enter  Run     Esc  Close     ·     Pin settings to keep them at the top."
            color: Theme.muted; font: Theme.controlFont
        }
    }
}
