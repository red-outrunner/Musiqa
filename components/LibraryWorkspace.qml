import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Dialogs as NativeDialogs

Dialog {
    id: root
    objectName: "libraryWorkspace"
    required property var controller
    readonly property var library: controller.libraryBackend
    readonly property var studio: library.studio
    property var details: ({})
    property var songs: []
    property var nodes: []
    property var deletedItems: []
    property var tagNames: []
    property var stats: ({})
    property string feedback: ""
    property var seed: null
    readonly property var pages: ["Discover", "Listening personality", "Musica Wrapped", "Custom tags",
                                  "Playlist folders", "Missing artwork", "Recently deleted", "Libraries & backups"]
    readonly property var kinds: ["daily", "rediscover", "forgotten", "radio", "anniversary", "queue"]
    readonly property var labels: ["Daily mix", "Rediscover", "Forgotten favorites", "Artist radio", "On this day", "Smart queue"]
    readonly property int page: pages.indexOf(section.currentText)
    readonly property string kind: kinds[mix.currentIndex] || "daily"
    readonly property var node: nodes[nodeBox.currentIndex] || ({})
    readonly property var targets: details.urls || (controller.selectedUrls.length ? controller.selectedUrls : seed ? [seed.fileUrl] : [])
    readonly property string titleForSongs: page === 0 ? mix.currentText : page === 3 ? tagFilter.currentText :
        page === 4 ? node.name || "Playlist" : "Missing artwork"
    modal: true
    anchors.centerIn: parent
    width: Math.min(Theme.dp(820), parent.width - Theme.gap(24))
    height: Math.min(Theme.dp(740), parent.height - Theme.gap(24))
    padding: Theme.gap(18)
    font: Theme.controlFont
    background: Rectangle { color: Theme.surface; radius: Theme.dp(14); border.color: Theme.border }
    component Hint: Text {
        Layout.fillWidth: true; Layout.minimumWidth: 0
        color: Theme.secondary; font: Theme.controlFont; wrapMode: Text.WordWrap
        textFormat: Text.PlainText
    }
    component Choice: ComboBox {
        Layout.fillWidth: true; Layout.minimumWidth: 0
        font: Theme.controlFont
    }
    function refresh() {
        if (!visible) return;
        if (page === 0) {
            const seedUrl = seed ? seed.fileUrl : "";
            songs = studio.discover(kind, seedUrl, kind === "queue" ? controller.queueUrls : [], days.value);
        } else if (page === 1 || page === 2) {
            stats = studio.summary(page === 1 ? "personality" : period.currentIndex ? "year" : "month", offset.value);
        } else if (page === 3) {
            songs = tagFilter.currentIndex < 0 ? [] : studio.discover("tag", tagFilter.currentText, [], 0);
        } else if (page === 4) {
            songs = node.id ? studio.nestedSongs(node.id) : [];
            destination.currentIndex = Math.max(0, nodes.findIndex(item => item.id === node.parentId) + 1);
        } else if (page === 5) songs = studio.discover("missing", "", [], 0);
        else if (page === 6) deletedItems = studio.deleted();
        songList.positionViewAtBeginning();
    }
    function loadSection() {
        feedback = "";
        if (page === 3) {
            tagNames = studio.allTags();
            names.text = targets.length === 1 ? studio.tags(targets[0]).join(", ") : "";
        }
        if (page === 4) nodes = studio.tree();
        refresh();
    }
    function editTags(operation) {
        if (studio.editTags(targets, names.text, operation)) {
            const value = names.text.split(",")[0].trim().toLowerCase();
            tagNames = studio.allTags();
            tagFilter.currentIndex = Math.max(0, tagNames.findIndex(tag => tag.toLowerCase() === value));
            refresh();
        }
        feedback = studio.message;
    }
    function play(song) {
        if (song && controller.startPlayback(song, songs, titleForSongs, false)) close();
    }
    onOpened: {
        seed = details.track || controller.currentTrack;
        section.currentIndex = Math.max(0, pages.indexOf(details.page || "Discover"));
        mix.currentIndex = Math.max(0, kinds.indexOf(details.kind || "daily"));
        loadSection();
    }
    Connections {
        target: root.library
        function onMetadataSaved(url) { if (root.visible && root.page === 5) root.refresh(); }
    }
    contentItem: ColumnLayout {
        spacing: Theme.gap(10)
        RowLayout {
            Layout.fillWidth: true
            Label { text: "Library"; color: Theme.accent; font: Theme.controlFont; visible: root.width > Theme.dp(600) }
            Choice {
                id: section
                objectName: "workspaceSection"
                model: root.pages; Accessible.name: "Library tools"
                onActivated: root.loadSection()
            }
            IconButton { symbol: "close"; label: "Close"; onClicked: root.close() }
        }
        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.border }
        Hint { visible: !!root.feedback; text: root.feedback; color: Theme.accent; maximumLineCount: 2; elide: Text.ElideRight }
        ColumnLayout {
            visible: root.page === 0
            Layout.fillWidth: true
            RowLayout {
                Choice {
                    id: mix
                    objectName: "discoveryKind"
                    model: root.labels; Accessible.name: "Mix"
                    onActivated: root.refresh()
                }
                SpinBox {
                    id: days
                    visible: root.kind === "forgotten"
                    from: 30; to: 90; value: 60; stepSize: 5
                    Accessible.name: "Days since last listen"
                    onValueModified: root.refresh()
                }
                IconButton { symbol: "refresh"; label: "Refresh mix"; onClicked: root.refresh() }
            }
            Hint {
                text: [
                    "A new selection each day based on your plays, favorite artists and genres.",
                    "Past favorites and repeat listens that you haven’t heard in 30 days.",
                    "Favorites with no recorded listening in the past " + days.value + " days.",
                    root.seed ? "Based on " + root.seed.artist + " · Similar artists, genres and tags from this library." : "Pick Artist radio from a song menu or play a song first.",
                    "Songs you listened to on this date last year. Only saved history is available.",
                    "Suggestions outside your queue. Play them now or add them for later."
                ][mix.currentIndex] || ""
            }
            CheckBox {
                objectName: "smartQueueCheck"
                text: "Suggest songs when the queue ends"
                checked: root.studio.smartQueue
                onToggled: root.studio.smartQueue = checked
                font: Theme.controlFont
                Layout.fillWidth: true
                contentItem: Hint { text: parent.text; leftPadding: parent.indicator.width + parent.spacing; verticalAlignment: Text.AlignVCenter }
            }
        }
        ColumnLayout {
            Layout.fillWidth: true; visible: root.page === 3
            Hint {
                text: root.targets.length ? "Editing " + (root.targets.length === 1 ? (root.library.trackForUrl(root.targets[0]).title || "one song") : root.targets.length + " selected songs")
                      + ". Separate library-only tags with commas." : "Select songs in the library to edit tags, or browse your tags below."
            }
            RowLayout {
                visible: root.targets.length > 0
                TextField {
                    id: names
                    objectName: "tagNames"
                    Layout.fillWidth: true; Layout.minimumWidth: 0
                    Accessible.name: "Custom tags"
                    placeholderText: "Chill, Workout, Deep House, Driving"
                    font: Theme.controlFont
                    onAccepted: root.editTags("add")
                }
                IconButton { objectName: "addTags"; symbol: "plus"; label: "Add these tags"; onClicked: root.editTags("add") }
                IconButton { symbol: "close"; label: "Remove these tags"; onClicked: root.editTags("remove") }
                IconButton { symbol: "save"; label: "Replace all tags"; visible: root.targets.length === 1; onClicked: root.editTags("replace") }
            }
            Choice {
                id: tagFilter
                objectName: "tagFilter"
                model: root.tagNames
                Accessible.name: "Browse tagged songs"
                displayText: count ? currentText : "No tags yet"
                onActivated: root.refresh()
            }
        }
        ColumnLayout {
            visible: root.page === 4
            Layout.fillWidth: true
            RowLayout {
                Choice {
                    id: nodeBox
                    objectName: "playlistTree"
                    model: root.nodes.map(node => (node.folder ? "Folder   " : "Playlist   ") + node.path)
                    displayText: count ? currentText : "No playlists or folders yet"
                    Accessible.name: "Playlist or folder"
                    onActivated: root.refresh()
                }
                IconButton {
                    visible: !!root.node.folder
                    symbol: "trash"; label: "Remove folder and move contents up"
                    onClicked: { root.studio.removeFolder(root.node.id); root.loadSection(); root.feedback = root.studio.message; }
                }
                IconButton {
                    visible: !!root.node.id && !root.node.folder
                    symbol: "list"; label: "Open playlist"
                    onClicked: { root.controller.openCollection("Playlists", root.node); root.close(); }
                }
            }
            RowLayout {
                Choice {
                    id: destination
                    objectName: "playlistDestination"
                    model: ["Top level"].concat(root.nodes.map(node => node.path))
                    Accessible.name: "Destination folder or parent playlist"
                    readonly property string chosen: currentIndex > 0 && root.nodes[currentIndex - 1] ? root.nodes[currentIndex - 1].id : ""
                }
                ActionButton {
                    primary: false; text: "Move here"; enabled: !!root.node.id
                    onClicked: {
                        const id = root.node.id;
                        if (root.studio.moveNode(id, destination.chosen)) {
                            root.nodes = root.studio.tree();
                            nodeBox.currentIndex = root.nodes.findIndex(item => item.id === id);
                            root.refresh();
                        }
                        root.feedback = root.studio.message;
                    }
                }
            }
            RowLayout {
                TextField {
                    id: folderName; objectName: "playlistFolderName"
                    Layout.fillWidth: true; Layout.minimumWidth: 0
                    placeholderText: "New folder in destination"; font: Theme.controlFont
                    onAccepted: createFolder.clicked()
                }
                IconButton {
                    id: createFolder; objectName: "createPlaylistFolder"
                    symbol: "plus"; label: "Create folder in destination"
                    onClicked: {
                        if (root.studio.createFolder(folderName.text, destination.chosen)) { folderName.clear(); root.loadSection(); }
                        root.feedback = root.studio.message;
                    }
                }
            }
            Hint { text: "Choose a playlist or folder, then its destination. Playback includes songs in all children." }
        }
        Hint { visible: root.page === 5; text: "Choose a song to add a local cover or look up artwork online. Preview changes before saving." }
        RowLayout {
            visible: [0, 3, 4, 5].includes(root.page)
            Layout.fillWidth: true
            Hint { text: root.songs.length + (root.songs.length === 1 ? " song" : " songs") }
            ActionButton {
                text: "Play"; symbol: "play"; enabled: root.songs.length > 0; visible: root.page !== 5
                onClicked: root.play(root.songs[0])
            }
            IconButton {
                symbol: "queue"; label: "Append all to queue"; enabled: root.songs.length > 0
                onClicked: { root.controller.enqueueTracks(root.songs, false); root.close(); }
            }
            IconButton {
                symbol: "save"; label: "Save as playlist"; enabled: root.songs.length > 0
                onClicked: { root.controller.saveMix(root.titleForSongs, root.songs); root.close(); }
            }
        }
        ListView {
            id: songList
            objectName: "workspaceSongs"
            visible: [0, 3, 4, 5].includes(root.page)
            Layout.fillWidth: true; Layout.fillHeight: true
            clip: true
            model: visible ? root.songs : []
            ScrollBar.vertical: ScrollBar {}
            Hint { anchors.centerIn: parent; width: parent.width * 0.9; horizontalAlignment: Text.AlignHCenter; visible: !songList.count; text: root.page === 5 ? "No missing covers found." : "No matching songs in this library yet." }
            delegate: ItemDelegate {
                id: song
                required property var modelData
                required property int index
                width: songList.width - Theme.dp(12)
                height: Theme.rowHeight(62)
                objectName: "workspaceSong" + index
                Accessible.name: modelData.title + " · " + modelData.artist
                onClicked: root.page === 5 ? root.controller.editSong(modelData) : root.play(modelData)
                TapHandler { acceptedButtons: Qt.MiddleButton; onTapped: root.controller.enqueueTrack(song.modelData, false) }
                background: Rectangle { color: song.hovered || song.visualFocus ? Theme.selected : "transparent"; radius: Theme.dp(8) }
                contentItem: RowLayout {
                    CoverArt {
                        Layout.preferredWidth: Theme.dp(42); Layout.preferredHeight: Theme.dp(42)
                        albumName: Theme.coverName(song.modelData); artwork: song.modelData.artwork || ""
                        MixProgress { controller: root.controller; track: song.modelData }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true; Layout.minimumWidth: 0; spacing: 1
                        Hint { text: song.modelData.title; color: Theme.text; elide: Text.ElideRight; maximumLineCount: 1 }
                        Hint {
                            text: song.modelData.artist + " · " + song.modelData.album + (song.modelData.lastListened ? " · " + song.modelData.lastListened : "")
                            color: Theme.muted; elide: Text.ElideRight; maximumLineCount: 1
                        }
                    }
                    IconButton {
                        symbol: root.page === 5 ? "edit" : "queue"; label: root.page === 5 ? "Edit cover and tags" : "Append song"
                        onClicked: {
                            if (root.page === 5) root.controller.editSong(song.modelData);
                            else { root.controller.enqueueTrack(song.modelData, false); root.feedback = "Added " + song.modelData.title; }
                        }
                    }
                }
            }
        }
        RowLayout {
            visible: root.page === 2
            Choice { id: period; model: ["Monthly", "Yearly"]; Accessible.name: "Wrapped period"; onActivated: { offset.value = 0; root.refresh(); } }
            Hint { text: "Periods back" }
            SpinBox { id: offset; from: 0; to: period.currentIndex ? 2 : 24; Accessible.name: "Periods back"; onValueModified: root.refresh() }
        }
        ScrollView {
            id: recap
            visible: root.page === 1 || root.page === 2
            Layout.fillHeight: true; Layout.fillWidth: true
            contentWidth: availableWidth; clip: true
            ColumnLayout {
                width: recap.availableWidth; spacing: Theme.gap(14)
                Hint {
                    text: root.stats.period || ""
                    font.pointSize: Theme.textSize(22); font.weight: Font.DemiBold; color: Theme.accent
                }
                Hint {
                    text: root.stats.ms ? root.controller.formatTime(root.stats.ms) + " listened  ·  " + root.stats.plays + " plays  ·  " + root.stats.tracks
                         + " songs  ·  " + root.stats.artistCount + " artists  ·  " + root.stats.days + " active days" : "No listening recorded for this period."
                }
                Repeater {
                    model: ["genres", "artists", "songs", "weekdays"]
                    delegate: ColumnLayout {
                        id: category
                        required property string modelData
                        required property int index
                        readonly property var rows: root.stats[modelData] || []
                        visible: rows.length > 0
                        Layout.fillWidth: true
                        Hint { text: ["Favorite genres", "Top artists", "Most heard", "Busiest listening days"][category.index]; color: Theme.text; font.bold: true }
                        Repeater {
                            model: category.rows
                            delegate: ColumnLayout {
                                id: stat
                                required property var modelData
                                Layout.fillWidth: true
                                RowLayout {
                                    Hint { text: stat.modelData.name; maximumLineCount: 1; elide: Text.ElideRight }
                                    Text { text: root.controller.formatTime(stat.modelData.ms); color: Theme.secondary; font: Theme.controlFont }
                                }
                                Rectangle {
                                    Layout.fillWidth: true; Layout.preferredHeight: Theme.dp(5); radius: height / 2; color: Theme.border
                                    Rectangle { height: parent.height; radius: height / 2; color: Theme.accent; width: parent.width * stat.modelData.ms / Math.max(1, category.rows[0].ms) }
                                }
                            }
                        }
                    }
                }
                Hint { text: "Based on saved listening dates. Older summaries may be incomplete."; color: Theme.muted }
            }
        }
        Hint { visible: root.page === 6; text: "Recover playlists and songs moved to Trash from this library. If your system hides Trash locations, restore the file there first." }
        ListView {
            id: recovery
            visible: root.page === 6
            clip: true; Layout.fillWidth: true; Layout.fillHeight: true
            model: root.deletedItems
            ScrollBar.vertical: ScrollBar {}
            Hint { visible: !recovery.count; anchors.centerIn: parent; text: "Nothing to recover." }
            delegate: RowLayout {
                id: removed
                required property var modelData
                width: recovery.width - Theme.dp(12)
                height: Math.max(Theme.rowHeight(72), implicitHeight)
                Hint { text: (removed.modelData.playlist ? "Playlist · " : "Song · ") + removed.modelData.name + "\n" + removed.modelData.when }
                ActionButton {
                    primary: false; text: "Restore"
                    onClicked: { root.studio.recover(removed.modelData.id); root.feedback = root.studio.message; root.refresh(); }
                }
            }
        }
        LibraryProfiles {
            visible: root.page === 7
            Layout.fillHeight: true; Layout.fillWidth: true
            controller: root.controller
            onStatus: text => root.feedback = text
            onRestore: { root.close(); root.controller.openLibraryTools("backup"); }
        }
    }
}
