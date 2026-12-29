import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Dialogs as NativeDialogs
import QtMultimedia
import MusicPlayer 1.0
import "components"
import "components/TimeFormat.js" as TimeFormat
import "components/SmartShuffle.js" as SmartShuffle

ApplicationWindow {
    id: win
    objectName: "musicaWindow"
    visible: true
    width: 1280
    height: 850
    minimumWidth: Math.min(720, Math.max(320, Theme.preferences.availableGeometry.width - Theme.dp(16)))
    minimumHeight: Math.min(440, Math.max(240, Theme.preferences.availableGeometry.height - Theme.dp(48)))
    readonly property var displayPreferences: Theme.preferences
    readonly property bool uiActive: visibility !== Window.Minimized && visibility !== Window.Hidden
    Binding { target: Theme; property: "uiActive"; value: win.uiActive }
    Binding { target: player; property: "onBattery"; value: Theme.preferences.onBattery }
    Binding { target: library.maintenance; property: "onBattery"; value: Theme.preferences.onBattery }
    readonly property bool narrowLayout: width < Theme.dp(1000)
    readonly property bool shortLayout: height < Theme.dp(700)
    Component.onCompleted: {
        Theme.preferences.watchWindow(win);
        library.setArtistSeparation(Theme.preferences.splitArtists, Theme.preferences.artistSeparators);
        queueEntries.synchronize(queueItems);
    }
    title: (currentTrack ? currentTrack.title + " · Musica " : "Musica ") + Qt.application.version
    color: Theme.background
    font: Theme.controlFont
    palette.window: Theme.surface
    palette.base: Theme.input
    palette.text: Theme.text
    palette.windowText: Theme.text
    palette.button: Theme.raised
    palette.buttonText: Theme.text
    palette.highlight: Theme.accent
    palette.highlightedText: Theme.onAccent
    palette.mid: Theme.border
    palette.light: Theme.surface
    palette.dark: Theme.border
    palette.midlight: Theme.raised
    palette.shadow: Theme.border
    palette.alternateBase: Theme.raised
    palette.placeholderText: Theme.muted

    readonly property color accent: Theme.accent
    readonly property color textColor: Theme.text
    readonly property color secondary: Theme.muted
    readonly property var libraryBackend: library
    readonly property var playbackBackend: player
    readonly property var sharingBackend: sharing
    property string activePage: "Overview"
    property bool shuttingDown: false
    property string collectionName: ""
    property string collectionKind: ""
    property string collectionArtist: ""
    property string collectionId: ""
    property string searchQuery: ""
    readonly property bool searching: searchQuery.trim().length > 0
    property string appliedSearchQuery: ""
    property string searchCategory: "song"
    property var searchReturnScroll: null
    property real pendingSearchOffset: -1
    property real pendingArtistOffset: -1
    property int artworkSize: 220
    property int sidebarSize: 222
    property bool sidebarCollapsed: false
    readonly property bool sidebarCompact: narrowLayout || sidebarCollapsed
    property bool artistAlbumView: true
    property var expandedArtistAlbums: []
    readonly property bool artistAlbumsVisible: collectionKind === "artist" && !!collectionName && artistAlbumView && !searching
    property var songFilters: ({})
    readonly property int activeFilterCount: Object.keys(songFilters).length
    readonly property bool galleryLayout: Theme.preferences.density === "gallery"
    readonly property var songView: galleryLayout ? songGallery : songList
    readonly property var visibleSongColumns: {
        const shown = Theme.preferences.songColumns.filter(column => column.visible);
        if (Theme.preferences.columnsCustomized) return shown;
        if (!fitsDuration) return [];
        return fitsAlbum ? shown : shown.filter(column => column.key === "duration");
    }
    property string resizingColumn: ""
    property real pendingColumnWidth: 0
    readonly property bool tightTable: contentScroll.width < Theme.dp(570)
    readonly property real songCellGap: Theme.gap(tightTable ? 6 : 12)
    readonly property real songEdge: Theme.gap(tightTable ? 7 : 16)
    readonly property real songCoverSize: Theme.dp(tightTable ? 34 : 40)
    readonly property real songActionSize: Theme.dp(Theme.preferences.largeControls ? 44 : 30)
    readonly property real preferredTitleWidth: tightTable ? Math.max(Theme.dp(80), Theme.textPixels * 4) : Math.max(Theme.dp(160), Theme.textPixels * 9)
    // Match the header and row geometry. Keep scrolling for user-sized columns.
    readonly property bool showPlayCount: activePage === "Most Played" || sortBy === "Rare" || sortBy === "Plays"
    readonly property real playCountWidth: Math.max(Theme.dp(tightTable ? 54 : 72), Theme.textPixels * 4.5)
    readonly property real songTableBase: 2 * songEdge + 2 * Theme.dp(24) + songCoverSize + 2 * songActionSize
        + (showPlayCount ? playCountWidth : 0) + songCellGap * (5 + (showPlayCount ? 1 : 0))
    readonly property real songTitleMinimumWidth: Theme.preferences.columnsCustomized ? preferredTitleWidth
        : Math.max(0, Math.min(preferredTitleWidth, contentScroll.width - songTableBase))
    readonly property real remainingSongWidth: contentScroll.width - songTableBase - songTitleMinimumWidth
    readonly property real autoDurationWidth: Math.max(Theme.dp(70), Theme.textPixels * 4.8)
    readonly property real autoAlbumWidth: Math.floor(remainingSongWidth - 2 * songCellGap - autoDurationWidth)
    readonly property bool fitsDuration: remainingSongWidth >= autoDurationWidth + songCellGap
    readonly property bool fitsAlbum: autoAlbumWidth >= Math.max(Theme.dp(108), Theme.textPixels * 6.5)
    readonly property real songTableWidth: Math.max(contentScroll.width, songTableBase + songTitleMinimumWidth
        + visibleSongColumns.reduce((sum, column) => sum + songColumnWidth(column) + songCellGap, 0))
    readonly property bool overviewSummary: activePage === "Overview" && !searchQuery.trim() && activeFilterCount === 0
    property string currentUrl: ""
    property var selectedTrack: null
    property var selectedUrls: []
    readonly property int selectedCount: selectedUrls.length
    readonly property int selectedVisibleCount: {
        if (!selectedUrls.length) return 0;
        const revision = visibleTracks.revision;
        return visibleTracks.countMatchingUrls(selectedUrls);
    }
    property var queueSource: []
    property var queueItems: []
    readonly property var queueUrls: queueItems.map(item => item.fileUrl)
    property string currentQueueId: ""
    property int queueSerial: 0
    readonly property int queueCount: queueItems.length
    readonly property int currentQueueIndex: queueItems.findIndex(item => item.id === currentQueueId)
    property bool showRemaining: false
    property bool focusListening: false
    onFocusListeningChanged: {
        if (focusListening) {
            toastMessage = "";
            queueOpen = false;
            nowPlayingOpen = true;
            focusPlayer.forceActiveFocus();
        } else if (nowPlayingOpen && nowPlayingLoader.item) nowPlayingLoader.item.focusPlayback();
    }
    property bool nowPlayingOpen: false
    property bool fullscreenNowPlaying: false
    property int fullscreenReturnVisibility: Window.Windowed
    property int mainWindowRestoreVisibility: Window.Windowed
    property var navigationHistory: []
    property bool restoringNavigation: false
    property int navigationRevision: 0
    property var savedPages: ({})
    property bool viewPreferencesLoaded: false
    readonly property bool canGoBack: nowPlayingOpen || navigationHistory.length > 0
    readonly property real playerBarExtent: nowPlayingOpen ? 0 : playerBar.height
    property bool shuffleEnabled: false
    property int repeatMode: 0
    property bool queueOpen: false
    property string queueSearch: ""
    onQueueSearchChanged: {
        queueSearchTimer.stop();
        if (!queueSearch.trim()) queueEntries.synchronize(queueItems);
        else queueSearchTimer.restart();
    }
    property bool muted: false
    component KeyboardButton: Button {
        Keys.onReturnPressed: clicked()
        Keys.onEnterPressed: clicked()
        onVisualFocusChanged: if (visualFocus && parent === sidebarNavigation) win.revealItem(sidebarScroll, this)
    }
    property string sortBy: "Title"
    property string albumSortKey: "title"
    property bool albumSortDescending: false
    property string artistSortKey: "name"
    property bool artistSortDescending: false
    property string genreSortKey: "name"
    property bool genreSortDescending: false
    property string albumViewStyle: "grid"
    property string artistViewStyle: "grid"
    readonly property bool collectionListView: !collectionName && ((activePage === "Albums" && albumViewStyle === "list") || (activePage === "Artists" && artistViewStyle === "list"))
    readonly property string groupPageKind: activePage === "Artists" ? "artist" : activePage === "Genres" ? "genre" : activePage === "Playlists" ? "playlist" : "album"
    readonly property bool isGroupPage: activePage === "Albums" || activePage === "Artists" || activePage === "Genres" || activePage === "Playlists"
    readonly property bool browsingCollections: !collectionName && isGroupPage
    property string playlistSortKey: "name"
    property bool playlistSortDescending: false
    readonly property string groupSortKey: activePage === "Playlists" ? playlistSortKey : activePage === "Artists" ? artistSortKey : activePage === "Genres" ? genreSortKey : albumSortKey
    readonly property bool groupSortDescending: activePage === "Playlists" ? playlistSortDescending : activePage === "Artists" ? artistSortDescending : activePage === "Genres" ? genreSortDescending : albumSortDescending
    readonly property var groupSortOptions: baseSortOptions.concat([{key: "plays", label: "Most played"}, {key: "rare", label: "Least played"}])
    readonly property var baseSortOptions: activePage === "Playlists" ? [{key: "name", label: "Playlist name"}] : activePage === "Genres"
        ? [{key: "name", label: "Genre name"}, {key: "count", label: "Number of songs"}, {key: "duration", label: "Hours"}, {key: "added", label: "Recently added"}]
        : activePage === "Artists"
        ? [{key: "name", label: "Artist name"}, {key: "count", label: "Number of songs"}, {key: "duration", label: "Hours"}]
        : [{key: "added", label: "Recently added"}, {key: "artist", label: "Artist name"}, {key: "title", label: "Title"}]
    readonly property string groupSortLabel: {
        const option = groupSortOptions.find(item => item.key === groupSortKey);
        return option ? option.label : "Title";
    }
    property string toastMessage: ""
    property var undoHistory: []
    property bool applyingUndo: false
    readonly property bool canUndoAction: undoHistory.length > 0
    readonly property string undoActionLabel: canUndoAction ? undoHistory[undoHistory.length - 1].label : ""
    property bool sessionRestored: false
    property bool restoringSession: false
    property double restorePosition: -1
    property bool playAfterQueueRestore: false
    property bool desktopControlsAvailable: false
    property string desktopControlsName: "Unavailable in this session"
    property var desktopEnvironment: null
    property var appDiagnostics: null
    property string pendingOpenUrl: ""
    signal playbackSeeked(double position)
    readonly property bool isPlaying: player.playbackState === MediaPlayer.PlayingState
    readonly property bool editingText: !!activeFocusItem && activeFocusItem.cursorPosition !== undefined
    readonly property var currentTrack: {
        if (!currentUrl || !library.trackCount)
            return selectedTrack;
        const track = library.trackForUrl(currentUrl);
        return track.fileUrl ? track : selectedTrack;
    }
    readonly property var albums: library.albums
    readonly property var artists: library.artists
    readonly property int favoriteCount: library.favoriteCount
    readonly property var visibleTracks: searching && searchResultsLoader.item ? searchResultsLoader.item.songs : activePage === "Most Played" ? library.mostPlayed : library.songs
    readonly property var visibleGroups: activePage === "Artists" ? artists : activePage === "Genres" ? library.genres : activePage === "Playlists" ? library.playlists : albums
    readonly property string pageTitle: collectionName || (activePage === "Songs" ? "All songs" : activePage)
    readonly property string folderPath: activePage === "Folders" && collectionKind === "folder" ? collectionId : ""
    readonly property var folderData: {
        if (activePage !== "Folders") return {path: "", parent: "", folders: [], count: 0};
        const revision = library.songs.revision;
        return library.folderBrowser(folderPath);
    }

    function revealItem(view, item) {
        const y = item.mapToItem(view.contentItem, 0, 0).y;
        if (y < view.contentY) view.contentY = y;
        else if (y + item.height > view.contentY + view.height) view.contentY = y + item.height - view.height;
    }
    function openExternalFiles(urls, append) { library.openFiles(urls, !!append); }
    function focusSearch() {
        if (nowPlayingOpen) closeNowPlaying();
        searchField.forceActiveFocus();
        searchField.selectAll();
    }
    function clearSearch() {
        searchField.clear();
        searchField.focus = false;
    }
    function commitSearch() { searchDelay.stop(); appliedSearchQuery = searchQuery.trim(); }
    function isPinned(kind, id) { const pins = library.pinnedCollections; return library.collectionPinned(kind, id); }
    function togglePin(kind, id, name) {
        const pinned = !isPinned(kind, id);
        if (library.setCollectionPinned(kind, id, name, pinned)) showToast(pinned ? "Pinned to sidebar." : "Unpinned.");
    }
    function openPinned(pin) {
        if (pin.kind === "folder") { openFolder(pin); return; }
        const page = pin.kind === "artist" ? "Artists" : pin.kind === "genre" ? "Genres" : pin.kind === "playlist" ? "Playlists"
            : pin.kind === "smart" || pin.kind === "customSmart" ? "Smart playlists" : "Albums";
        openCollection(page, {id: pin.id, name: pin.name, kind: pin.kind});
    }
    function openFolder(folder) {
        if (!folder.id) { visitPage("Folders", null); return; }
        const name = folder.name || folder.id.split("/").filter(part => part).pop() || folder.id;
        visitPage("Folders", {kind: "folder", id: folder.id, name: name});
    }
    function openFolderParent() {
        if (library.folders.indexOf(folderPath) >= 0) visitPage("Folders", null);
        else openFolder({id: folderData.parent || "", name: ""});
    }
    function openSmartEditor(details) { smartEditor.details = details || {}; smartEditor.open(); }
    function openLibraryTools(page) { libraryTools.begin(page || "repair"); }
    function openWorkspace(page, kind, track, urls) {
        queueOpen = false;
        workspace.details = {page: page || "Discover", kind: kind || "daily", track: track || null, urls: urls || null};
        workspace.open();
    }
    function editSong(track) { metadataEditor.begin(track.fileUrl); }
    function saveMix(name, tracks) {
        queuePlaylistPanel.details = {name: name, urls: tracks.map(song => song.fileUrl)};
        queuePlaylistPanel.open();
    }
    function openPlaylistMigration() { playlistMigrationPanel.open(); }
    function openLyrics(track) {
        if (!track && !currentTrack) return;
        lyricsPanel.track = track || currentTrack;
        lyricsPanel.details = {followCurrentSong: !track || track.fileUrl === currentUrl};
        lyricsPanel.open();
    }
    function openTrackBookmarks(track) {
        if (!track) return;
        bookmarkPanel.track = track;
        bookmarkPanel.position = track.fileUrl === currentUrl ? player.position : 0;
        bookmarkPanel.open();
    }
    function playBookmark(track, position) {
        if (!track) return;
        if (track.fileUrl === currentUrl) { seekPlayback(position); player.play(); }
        else {
            startPlayback(track, [track], track.title, false);
            restorePosition = position; playAfterQueueRestore = true; applyRestoredPosition();
        }
    }
    function prepareLibraryBackup() {
        savePagePreferences();
        persistSession();
        return {display: Theme.preferences.exportPreferences(), playback: player.exportOptions(), lyrics: player.lyrics.exportAttachments()};
    }
    function prepareLibraryRestore() { persistSession(); player.pause(); sessionSave.stop(); viewSaveTimer.stop(); }
    function restoreLibraryBackup(extra) {
        viewSaveTimer.stop(); viewPreferencesLoaded = false; savedPages = ({}); undoHistory = []; songFilters = ({});
        player.stop(); player.source = "";
        if (extra.display) Theme.preferences.importPreferences(extra.display);
        if (extra.playback) player.importOptions(extra.playback);
        if (extra.lyrics) player.lyrics.importAttachments(extra.lyrics);
        selectedUrls = []; navigationHistory = []; collectionName = ""; collectionId = ""; collectionKind = ""; activePage = "Overview";
        searchField.clear();
        applyQueueSession(library.playbackSession(), false);
        restorePagePreferences();
        showToast("Backup restored. Press Play to resume.");
    }
    function repairedLibraryUrls(mapping) {
        const resume = isPlaying;
        player.lyrics.remapSources(mapping);
        selectedUrls = selectedUrls.map(url => mapping[url] || url);
        player.stop(); player.source = "";
        applyQueueSession(library.playbackSession(), resume);
        showToast("Moved files relinked.");
    }

    function pageSnapshot() {
        const scroll = searching && searchReturnScroll ? Object.assign({}, searchReturnScroll) : {
            outer: contentScroll.contentY - contentScroll.originY, groups: groupGrid.contentY - groupGrid.originY,
            songs: songView.contentY - songView.originY, songsX: galleryLayout ? 0 : songList.contentX - songList.originX};
        scroll.results = searchResultsLoader.item ? searchResultsLoader.item.scrollPosition : 0;
        scroll.artistAlbums = artistAlbumsLoader.item ? artistAlbumsLoader.item.scrollPosition : 0;
        return {
            page: activePage, kind: collectionKind, id: collectionId, name: collectionName, artist: collectionArtist,
            search: searchQuery, searchCategory: searchCategory, expandedArtistAlbums: expandedArtistAlbums.slice(), filters: songFilters, sort: sortBy, selection: selectedUrls.slice(), nowPlaying: nowPlayingOpen,
            scroll: scroll
        };
    }
    function scheduleViewSave() { if (viewPreferencesLoaded && !restoringNavigation) viewSaveTimer.restart(); }
    function rememberPage() {
        cacheCurrentPage();
        if (!restoringNavigation) navigationHistory = navigationHistory.slice(-99).concat([pageSnapshot()]);
    }
    function pageStateKey() { return activePage + "|" + collectionKind + "|" + collectionId; }
    function cacheCurrentPage() {
        if (!viewPreferencesLoaded || restoringNavigation) return;
        const page = pageSnapshot(); delete page.selection; delete page.nowPlaying;
        const pages = Object.assign({}, savedPages);
        const key = pageStateKey(); delete pages[key]; pages[key] = page;
        const keys = Object.keys(pages); for (let i = 0; i < keys.length - 100; ++i) delete pages[keys[i]];
        savedPages = pages;
    }
    function savePagePreferences() {
        if (!viewPreferencesLoaded || restoringNavigation || !library.libraryReady) return;
        cacheCurrentPage();
        library.saveViewState({version: 1, lastKey: pageStateKey(), pages: savedPages,
            playlistSortKey: playlistSortKey, playlistSortDescending: playlistSortDescending,
            albumSortKey: albumSortKey, albumSortDescending: albumSortDescending,
            artistSortKey: artistSortKey, artistSortDescending: artistSortDescending,
            genreSortKey: genreSortKey, genreSortDescending: genreSortDescending,
            albumViewStyle: albumViewStyle, artistViewStyle: artistViewStyle,
            artworkSize: artworkSize, sidebarSize: sidebarSize, sidebarCollapsed: sidebarCollapsed, artistAlbumView: artistAlbumView});
    }
    function applyPageState(page) {
        activePage = page.page; collectionKind = page.kind || ""; collectionId = page.id || "";
        collectionName = page.name || ""; collectionArtist = page.artist || "";
        expandedArtistAlbums = page.expandedArtistAlbums || [];
        sortBy = page.sort || "Title"; searchCategory = page.searchCategory || "song"; searchField.text = page.search || ""; songFilters = page.filters || {};
    }
    function restorePagePreferences() {
        if (viewPreferencesLoaded) return;
        const saved = library.savedViewState();
        savedPages = saved.pages || {};
        restoringNavigation = true;
        playlistSortKey = saved.playlistSortKey || "name"; playlistSortDescending = !!saved.playlistSortDescending;
        albumSortKey = saved.albumSortKey || "title"; albumSortDescending = !!saved.albumSortDescending;
        artistSortKey = saved.artistSortKey || "name"; artistSortDescending = !!saved.artistSortDescending;
        genreSortKey = saved.genreSortKey || "name"; genreSortDescending = !!saved.genreSortDescending;
        albumViewStyle = saved.albumViewStyle || "grid"; artistViewStyle = saved.artistViewStyle || "grid";
        artworkSize = saved.artworkSize || 220; sidebarSize = saved.sidebarSize || 222;
        sidebarCollapsed = !!saved.sidebarCollapsed; artistAlbumView = saved.artistAlbumView !== false;
        const page = savedPages[saved.lastKey];
        if (page) applyPageState(page);
        restoringNavigation = false; viewPreferencesLoaded = true;
        if (page) restorePageScroll(page.scroll);
    }
    function restorePageScroll(positions) {
        const revision = ++navigationRevision;
        const saved = positions || {};
        pendingSearchOffset = saved.results || 0;
        pendingArtistOffset = saved.artistAlbums || 0;
        if (searchQuery.trim()) searchReturnScroll = saved;
        Qt.callLater(function() {
            if (revision !== win.navigationRevision) return;
            groupGrid.forceLayout(); songView.forceLayout();
            // Reset old origins after filtering, then restore relative offsets.
            groupGrid.positionViewAtBeginning(); songView.positionViewAtBeginning();
            for (const pair of [[contentScroll, saved.outer || 0], [groupGrid, saved.groups || 0], [songView, saved.songs || 0]]) {
                const view = pair[0], maximum = Math.max(0, view.contentHeight - view.height);
                view.contentY = view.originY + Math.max(0, Math.min(maximum, pair[1]));
            }
            songList.contentX = songList.originX + Math.max(0, Math.min(songList.contentWidth - songList.width, saved.songsX || 0));
            if (artistAlbumsLoader.item && win.pendingArtistOffset >= 0) {
                artistAlbumsLoader.item.restoreScroll(win.pendingArtistOffset); win.pendingArtistOffset = -1;
            }
        });
    }
    function visitPage(page, group) {
        const kind = group ? (group.kind || (page === "Artists" ? "artist" : page === "Genres" ? "genre" : page === "Playlists" ? "playlist" : "album")) : "";
        if (!group && page === activePage && !collectionName && !nowPlayingOpen && !searching) return;
        rememberPage();
        restoringNavigation = true;
        closeNowPlaying();
        queueOpen = false;
        selectedUrls = [];
        expandedArtistAlbums = [];
        songFilters = ({});
        activePage = page;
        collectionKind = kind;
        collectionId = group ? group.id : "";
        collectionName = group ? group.name : "";
        collectionArtist = kind === "album" ? (group.subtitle || "") : "";
        sortBy = kind === "album" ? "Track" : kind === "playlist" ? "Order" :
            kind === "smart" ? (group.id === "recent" ? "Added" : group.id === "rare" ? "Rare" : "Title") :
            page === "Most Played" ? "Plays" : "Title";
        searchField.clear();
        const savedPage = savedPages[pageStateKey()];
        if (savedPage) applyPageState(savedPage);
        restoringNavigation = false;
        restorePageScroll(savedPage ? savedPage.scroll : {});
    }
    function navigate(page) { visitPage(page, null); }
    function showGroup(group) { visitPage(activePage, group); }
    function openCollection(page, group) { visitPage(page, group); }
    function goBack() {
        if (queueOpen) { queueOpen = false; return; }
        if (focusListening) { focusListening = false; return; }
        if (nowPlayingOpen) { closeNowPlaying(); return; }
        if (!navigationHistory.length) return;
        const previous = navigationHistory[navigationHistory.length - 1];
        navigationHistory = navigationHistory.slice(0, -1);
        restoringNavigation = true;
        activePage = previous.page;
        collectionKind = previous.kind; collectionId = previous.id;
        collectionName = previous.name; collectionArtist = previous.artist;
        sortBy = previous.sort;
        expandedArtistAlbums = previous.expandedArtistAlbums || [];
        searchCategory = previous.searchCategory || "song";
        searchField.text = previous.search;
        songFilters = previous.filters || {};
        selectedUrls = previous.selection.filter(url => !!library.trackForUrl(url).fileUrl);
        nowPlayingOpen = previous.nowPlaying;
        restoringNavigation = false;
        restorePageScroll(previous.scroll);
    }
    property bool returnFocusToCover: false
    function toggleNowPlaying(fromKeyboard) {
        if (nowPlayingOpen) { closeNowPlaying(); return; }
        queueOpen = false;
        returnFocusToCover = !!fromKeyboard;
        nowPlayingOpen = true;
        if (returnFocusToCover && nowPlayingLoader.item) nowPlayingLoader.item.focusPlayback();
    }
    function closeNowPlaying() {
        leaveFullscreenNowPlaying();
        nowPlayingOpen = false;
        if (returnFocusToCover && !restoringNavigation) playerBar.focusCover();
        returnFocusToCover = false;
    }
    function leaveFullscreenNowPlaying() {
        if (!fullscreenNowPlaying) return;
        fullscreenNowPlaying = false;
        win.showNormal();
        if (fullscreenReturnVisibility === Window.Maximized) win.showMaximized();
    }
    function toggleFullscreenNowPlaying() {
        if (fullscreenNowPlaying) { leaveFullscreenNowPlaying(); return; }
        fullscreenReturnVisibility = win.visibility === Window.Maximized ? Window.Maximized : Window.Windowed;
        queueOpen = false; playbackOptions.close(); sleepPopup.close();
        nowPlayingOpen = true; fullscreenNowPlaying = true;
        win.showFullScreen();
    }
    function playGroup(group, kind) {
        const tracks = library.tracksForGroup(kind, group.id);
        if (tracks.length)
            startPlayback(tracks[0], tracks, group.name, false);
    }
    function setGroupSort(key) {
        if (!groupSortOptions.some(option => option.key === key) || groupSortKey === key) return;
        if (activePage === "Playlists") { playlistSortKey = key; playlistSortDescending = key === "plays"; }
        else if (activePage === "Artists") { artistSortKey = key; artistSortDescending = key !== "name" && key !== "rare"; }
        else if (activePage === "Genres") { genreSortKey = key; genreSortDescending = key !== "name" && key !== "rare"; }
        else { albumSortKey = key; albumSortDescending = key === "added" || key === "plays"; }
    }
    function setGroupSortDescending(descending) {
        if (groupSortKey === "plays" || groupSortKey === "rare") {
            setGroupSort(descending ? "plays" : "rare");
            return;
        }
        if (activePage === "Playlists") playlistSortDescending = descending;
        else if (activePage === "Artists") artistSortDescending = descending;
        else if (activePage === "Genres") genreSortDescending = descending;
        else albumSortDescending = descending;
    }
    function formatCollectionDuration(ms) {
        if (ms <= 0) return "0 min";
        const minutes = Math.max(1, Math.floor(ms / 60000));
        const hours = Math.floor(minutes / 60);
        return hours ? hours + " h" + (minutes % 60 ? " " + minutes % 60 + " min" : "") : minutes + " min";
    }
    function formatTime(ms) {
        return TimeFormat.duration(ms);
    }
    function songColumnWidth(column) {
        const preferred = Math.max(Theme.dp(resizingColumn === column.key ? pendingColumnWidth : column.width), Theme.textPixels * (column.key === "duration" ? 4.8 : 2.5));
        return column.key === "album" && !Theme.preferences.columnsCustomized && resizingColumn !== "album"
            ? Math.min(preferred, Math.max(0, autoAlbumWidth)) : preferred;
    }
    function songColumnValue(track, key) {
        if (key === "duration") return track.duration > 0 ? formatTime(track.duration) : "—";
        if (key === "year") return String(track.year || track.date || "—").slice(0, 4);
        if (key === "format") {
            const extension = String(track.fileUrl || "").match(/\.([a-z0-9]{2,8})$/i);
            return track.format || (extension ? extension[1].toUpperCase() : "—");
        }
        return track[key] || "—";
    }
    function commitColumnWidth(key, width) {
        const columns = Theme.preferences.songColumns.map(column => ({key: column.key, width: column.key === key ? Math.max(50, Math.min(500, Math.round(width))) : column.width, visible: column.visible}));
        resizingColumn = ""; Theme.preferences.songColumns = columns;
    }
    function showToast(message) {
        toastMessage = message;
        toastTimer.restart();
    }
    function rememberAction(action) {
        if (applyingUndo) return;
        undoHistory = undoHistory.slice(-19).concat([action]);
    }
    function queueEditSnapshot() {
        return {queue: queueItems.slice(), source: queueSource.slice(), currentId: currentQueueId,
            position: restorePosition >= 0 ? restorePosition : player.position, shuffle: shuffleEnabled,
            repeat: repeatMode, serial: queueSerial, muted: muted};
    }
    function rememberQueueEdit(label, before) {
        rememberAction({kind: "queue", bank: library.activeQueueId, label: label, before: before});
    }
    function undoLastAction() {
        if (!canUndoAction) return;
        const action = undoHistory[undoHistory.length - 1];
        undoHistory = undoHistory.slice(0, -1);
        applyingUndo = true;
        let restored = false;
        if (action.kind === "playlist") {
            restored = library.undoPlaylistEdit(action.token);
            if (restored && collectionKind === "playlist") {
                const playlist = library.playlists.entries().find(entry => entry.id === collectionId);
                if (playlist) collectionName = playlist.name;
                else navigate("Playlists");
            }
        } else if (action.kind === "queue") {
            const active = action.bank === library.activeQueueId;
            if (active) persistSession();
            restored = library.restoreQueueEdit(action.bank, action.before);
            if (restored && active) {
                const saved = library.playbackSession();
                const keepPlayingEntry = (saved.queue || []).some(entry => entry.id === currentQueueId);
                if (keepPlayingEntry) {
                    restoringSession = true; shuffleEnabled = !!saved.shuffle;
                    queueSource = saved.source || []; queueItems = saved.queue || [];
                    restoringSession = false;
                    persistSession();
                } else {
                    player.pause(); player.source = ""; library.beginPlayback("");
                    applyQueueSession(saved, false);
                }
            }
        }
        applyingUndo = false;
        showToast(restored ? "Undone: " + action.label : "This action can no longer be undone.");
    }
    function trackForUrl(url) {
        if (!library.trackCount)
            return null;
        const track = library.trackForUrl(url);
        return track.fileUrl ? track : null;
    }
    function shuffled(urls, first, tracks) {
        const result = urls.slice();
        for (let i = result.length - 1; i > 0; --i) {
            const j = Math.floor(Math.random() * (i + 1));
            const value = result[i];
            result[i] = result[j];
            result[j] = value;
        }
        if (Theme.preferences.avoidRecentShuffle) {
            const recent = new Set(library.recentlyPlayedUrls(Theme.preferences.shuffleRecentDays));
            const metadata = new Map();
            if (tracks) for (const track of tracks) metadata.set(track.fileUrl, track);
            return SmartShuffle.arrange(result, first, recent, url => metadata.get(url) || trackForUrl(url));
        }
        if (first) {
            const index = result.findIndex(item => item.id === first);
            if (index > 0) result.unshift(result.splice(index, 1)[0]);
        }
        return result;
    }
    function playUrl(url) {
        const entry = queueItems.find(item => item.fileUrl === url);
        if (entry)
            playQueueItem(entry.id);
        else {
            const track = trackForUrl(url);
            if (track)
                startPlayback(track, [track], track.title, false);
        }
    }
    function newQueueItem(url) {
        return {
            id: String(++queueSerial),
            fileUrl: url
        };
    }
    function playQueueItem(id) {
        playQueueEntry(id, false);
    }
    function playQueueEntry(id, crossfadeOnSkip) {
        const entry = queueItems.find(item => item.id === id);
        if (!entry)
            return;
        const track = trackForUrl(entry.fileUrl);
        if (!track) {
            showToast("This song is no longer in your library.");
            return;
        }
        const resume = entry.fileUrl !== currentUrl ? player.tools.resumePosition(entry.fileUrl, track.duration || 0) : 0;
        const blended = !resume && crossfadeOnSkip === true && player.crossfadeOnSkip && player.crossfadeEnabled
                        && player.crossfadeSeconds > 0 && player.crossfadeToEntry(id, entry.fileUrl, track);
        currentQueueId = id;
        restorePosition = -1;
        selectedTrack = track;
        currentUrl = entry.fileUrl;
        if (!blended) {
            player.playEntry(id, entry.fileUrl, Object.assign({}, playbackInfo(track), {resumeMs: resume}));
            if (resume) showToast("Resumed at " + formatTime(resume) + ". Press Previous to restart.");
        }
        // Stage the next entry now. The playback worker schedules decoding.
        prepareTimer.stop();
        prepareNextTrack();
    }
    function playTrack(track, tracks) {
        startPlayback(track, tracks, playbackContextName(track), shuffleEnabled);
    }
    function playbackContextName(track) {
        const query = searchQuery.trim();
        if (query) return "Search: " + query;
        if (collectionName) return collectionName;
        if (activePage === "Songs") return "All songs";
        if (activePage === "Overview") return "Library";
        if (activePage === "Listening dashboard") return track ? track.title : "Listening history";
        return activePage;
    }
    function startPlayback(track, tracks, name, shuffle, pickFirst) {
        if (!track || !tracks || !tracks.length || !tracks.some(item => item.fileUrl === track.fileUrl)) return false;
        if (!sessionRestored) restoreSession();
        // Save the outgoing queue before changing its shuffle state or order.
        persistSession();
        const source = tracks.map(item => newQueueItem(item.fileUrl));
        const chosen = source.find(item => item.fileUrl === track.fileUrl);
        const items = shuffle ? shuffled(source, pickFirst ? "" : chosen.id, tracks) : source.slice();
        const selected = shuffle ? items[0] : chosen;
        const id = library.startPlaybackQueue(name || track.title || "Queue", {queue: items, source: source,
            currentId: selected.id, position: 0, shuffle: !!shuffle, repeat: repeatMode, serial: queueSerial, muted: muted});
        if (!id) return false;
        undoHistory = undoHistory.filter(action => action.kind !== "queue" || action.bank !== id);
        restoringSession = true;
        queueSource = source;
        shuffleEnabled = !!shuffle;
        queueItems = items;
        restoringSession = false;
        playAfterQueueRestore = false;
        playQueueItem(selected.id);
        sessionSave.restart();
        Qt.callLater(function() { if (queueOpen) queuePopup.scrollToCurrentSong(); });
        return true;
    }
    function enqueueTrack(track, playNext) {
        if (track) enqueueTracks([track], playNext);
    }
    function enqueueTracks(tracks, playNext) {
        if (!tracks.length) return;
        const before = queueEditSnapshot();
        const entries = tracks.map(track => newQueueItem(track.fileUrl));
        const active = queueItems.slice(), original = queueSource.slice();
        const nextIndex = playNext ? Math.max(0, currentQueueIndex + 1) : active.length;
        const sourceIndex = playNext ? Math.max(0, original.findIndex(item => item.id === currentQueueId) + 1) : original.length;
        // Insert the entire batch once so Play next preserves album/selection order.
        queueSource = original.slice(0, sourceIndex).concat(entries, original.slice(sourceIndex));
        queueItems = active.slice(0, nextIndex).concat(entries, active.slice(nextIndex));
        rememberQueueEdit(playNext ? "Insert songs next" : "Add songs to queue", before);
        showToast((playNext ? "Playing next: " : "Added to queue: ") + (tracks.length === 1 ? tracks[0].title : tracks.length + " songs"));
    }
    function toggleSelection(url) {
        selectedUrls = selectedUrls.indexOf(url) >= 0 ? selectedUrls.filter(item => item !== url) : selectedUrls.concat([url]);
    }
    function selectVisibleSongs() {
        const urls = visibleTracks.fileUrls();
        const visible = new Set(urls), selected = new Set(selectedUrls);
        selectedUrls = selectedVisibleCount === urls.length ? selectedUrls.filter(url => !visible.has(url)) :
            selectedUrls.concat(urls.filter(url => !selected.has(url)));
    }
    function selectedSongs() {
        // Follow the displayed order, with songs hidden by search kept afterwards.
        const visible = visibleTracks.entriesForUrls(selectedUrls);
        const shown = visible.map(track => track.fileUrl);
        return visible.concat(selectedUrls.filter(url => shown.indexOf(url) < 0).map(url => library.trackForUrl(url)).filter(track => !!track.fileUrl));
    }
    function deselectSongs(urls) {
        if (!selectedUrls.length || !urls.length) return;
        const completed = new Set(urls);
        selectedUrls = selectedUrls.filter(url => !completed.has(url));
    }
    function handleBatchAction(action, tracks) {
        if (!tracks || !tracks.length) return;
        const urls = tracks.map(track => track.fileUrl);
        if (action === "play" || action === "shuffle") {
            const shuffle = action === "shuffle";
            const name = (collectionName || "Selected songs") + (collectionName ? " · Selection" : "");
            if (startPlayback(tracks[0], tracks, name, shuffle, true)) deselectSongs(urls);
        } else if (action === "queue" || action === "next") {
            enqueueTracks(tracks, action === "next");
            deselectSongs(urls);
        } else if (action === "playlist") {
            playlistDialog.track = null; playlistDialog.tracks = tracks; playlistDialog.open();
        } else if (action === "favorite" || action === "unfavorite") {
            if (library.setTracksFavorite(urls, action === "favorite")) {
                deselectSongs(urls);
                showToast(action === "favorite" ? "Added to favorites." : "Removed from favorites.");
            }
        } else if (action === "metadata") batchMetadataEditor.begin(tracks);
        else if (action === "trash") { trashDialog.track = null; trashDialog.tracks = tracks; trashDialog.open(); }
        else if (action === "removePlaylist" && library.removeTracksFromPlaylist(collectionId, urls)) deselectSongs(urls);
    }
    function openGroupMenu(group, kind, anchor, mouse) {
        groupMenu.group = group; groupMenu.kind = kind;
        groupMenu.pinned = isPinned(kind, group.id);
        groupMenu.tracks = library.tracksForGroup(kind, group.id);
        groupMenu.parent = anchor;
        if (mouse) groupMenu.popup(mouse.x, mouse.y);
        else groupMenu.popup();
    }
    function refreshCollectionAfterMetadata(urls) {
        Theme.cache.invalidate();
        if (currentUrl) selectedTrack = library.trackForUrl(currentUrl);
        if (!collectionName || (collectionKind !== "album" && collectionKind !== "artist" && collectionKind !== "genre")) return;
        const remaining = library.tracksForGroup(collectionKind, collectionId);
        const first = remaining.length ? remaining[0] : library.trackForUrl(urls[0] || "");
        if (first && first.fileUrl) {
            if (collectionKind === "genre") {
                const genre = library.genreForTag(first.genre || "");
                collectionId = genre.id; collectionName = genre.name;
                return;
            }
            const credits = first.artistCredits || [{id: first.artistId, name: first.artist}];
            const credit = credits.find(artist => artist.id === collectionId) || credits[0];
            collectionId = collectionKind === "album" ? first.albumId : credit.id;
            collectionName = collectionKind === "album" ? first.album : credit.name;
            collectionArtist = collectionKind === "album" ? first.albumArtist : "";
        }
    }
    function stopAndClearTrack() {
        library.beginPlayback("");
        player.stop();
        player.source = "";
        currentUrl = "";
        selectedTrack = null;
        currentQueueId = "";
        nowPlayingOpen = false;
    }
    function removeQueueItem(id) {
        const index = queueItems.findIndex(item => item.id === id);
        if (index < 0)
            return;
        const before = queueEditSnapshot();
        const wasCurrent = id === currentQueueId;
        queueSource = queueSource.filter(item => item.id !== id);
        queueItems = queueItems.filter(item => item.id !== id);
        if (wasCurrent) {
            if (queueItems.length)
                playQueueItem(queueItems[Math.min(index, queueItems.length - 1)].id);
            else
                stopAndClearTrack();
        }
        rememberQueueEdit("Remove song from queue", before);
        showToast("Removed from queue. Undo is available.");
    }
    function removeDeletedSong(url) {
        const index = currentQueueIndex;
        const wasCurrent = currentUrl === url;
        queueSource = queueSource.filter(item => item.fileUrl !== url && !!library.trackForUrl(item.fileUrl).fileUrl);
        queueItems = queueItems.filter(item => item.fileUrl !== url && !!library.trackForUrl(item.fileUrl).fileUrl);
        if (wasCurrent) {
            if (queueItems.length)
                playQueueItem(queueItems[Math.min(Math.max(index, 0), queueItems.length - 1)].id);
            else
                stopAndClearTrack();
        }
    }
    function openArtist(track) {
        if (!track)
            return;
        const credits = track.artistCredits || [{id: track.artistId, name: track.artist}];
        if (credits.length === 1) openArtistCredit(credits[0]);
        else { artistPicker.credits = credits; artistPicker.open(); }
    }
    function openArtistCredit(credit) {
        if (credit) openCollection("Artists", {id: credit.id, name: credit.name, subtitle: ""});
    }
    function openAlbum(track) {
        if (!track)
            return;
        openCollection("Albums", {
            id: track.albumId,
            name: track.album,
            subtitle: track.albumArtist
        });
    }
    function openTrackMenu(track, anchor, queueId) {
        if (!track)
            return;
        trackMenu.track = track;
        trackMenu.queueId = queueId || "";
        trackMenu.inPlaylist = collectionKind === "playlist" && !!collectionName && track.playlistIds && track.playlistIds.indexOf(collectionId) >= 0;
        trackMenu.parent = anchor;
        trackMenu.x = Math.max(0, anchor.width - trackMenu.width);
        trackMenu.y = anchor.height;
        trackMenu.open();
    }
    function handleTrackAction(action) {
        const track = trackMenu.track;
        if (!track)
            return;
        if (action === "queue" || action === "next")
            enqueueTrack(track, action === "next");
        else if (action === "play") {
            if (trackMenu.queueId)
                playQueueItem(trackMenu.queueId);
            else {
                const tracks = visibleTracks.entries();
                playTrack(track, tracks.some(t => t.fileUrl === track.fileUrl) ? tracks : [track]);
            }
        } else if (action === "favorite")
            library.toggleFavorite(track.fileUrl);
        else if (action === "artist")
            openArtist(track);
        else if (action === "album")
            openAlbum(track);
        else if (action === "playlist") {
            playlistDialog.track = track;
            playlistDialog.open();
        } else if (action === "removePlaylist")
            library.removeFromPlaylist(collectionId, track.fileUrl);
        else if (action === "info") {
            infoDialog.details = library.trackInfo(track.fileUrl);
            infoDialog.open();
        } else if (action === "reveal")
            library.revealTrack(track.fileUrl);
        else if (action === "share") sharing.prepareSong(track);
        else if (action === "screenshot") shareNowPlayingScreenshot();
        else if (action === "editMetadata") editSong(track);
        else if (action === "tags") openWorkspace("Custom tags", "", track, [track.fileUrl]);
        else if (action === "radio") openWorkspace("Discover", "radio", track);
        else if (action === "bookmarks") openTrackBookmarks(track);
        else if (action === "lyrics") openLyrics(track);
        else if (action === "trash") {
            trashDialog.track = track;
            trashDialog.open();
        }
    }
    function playAll(shuffle) {
        if (visibleTracks.count === 0)
            return;
        const tracks = visibleTracks.entries();
        startPlayback(tracks[0], tracks, playbackContextName(tracks[0]), shuffle, true);
    }
    function togglePlayback() {
        if (isPlaying)
            player.pause();
        else if (currentUrl) {
            if (player.mediaStatus === MediaPlayer.EndOfMedia)
                library.beginPlayback(currentUrl);
            player.play();
        } else if (queueItems.length)
            playQueueItem(queueItems[0].id);
        else
            playAll(false);
    }
    function nextTrack(automatic) {
        if (!queueUrls.length)
            return;
        if (automatic && repeatMode === 2) {
            player.playEntry(currentQueueId, currentUrl, currentTrack || {});
            playbackSeeked(0);
            prepareTimer.restart();
            return;
        }
        let index = currentQueueIndex + 1;
        if (index >= queueUrls.length) {
            if (automatic && repeatMode === 0) {
                if (library.studio.smartQueue && !shuttingDown && !focusListening && uiActive)
                    openWorkspace("Discover", "queue", currentTrack);
                return;
            }
            index = 0;
        }
        playQueueEntry(queueItems[index].id, !automatic);
    }
    function previousTrack() {
        if (player.position > 3000) {
            player.playEntry(currentQueueId, currentUrl, currentTrack || {});
            playbackSeeked(0);
            prepareTimer.restart();
            return;
        }
        if (!queueUrls.length)
            return;
        const index = currentQueueIndex;
        playQueueItem(queueItems[(index - 1 + queueItems.length) % queueItems.length].id);
    }
    function recordListeningSample() {
        player.checkpoint();
    }
    function seekPlayback(position) {
        recordListeningSample();
        player.position = position;
        prepareTimer.restart();
        playbackSeeked(position);
    }
    function seekBy(direction) {
        if (!currentUrl || !player.seekable) return;
        const target = player.position + direction * Theme.preferences.seekSeconds * 1000;
        seekPlayback(Math.max(0, Math.min(Math.max(0, player.duration - 1), target)));
    }
    function persistSession() {
        if (!sessionRestored || restoringSession || !library.libraryReady) return;
        recordListeningSample();
        library.savePlaybackSession({queue: queueItems, source: queueSource, currentId: currentQueueId,
            position: restorePosition >= 0 ? restorePosition : player.position,
            shuffle: shuffleEnabled, repeat: repeatMode, serial: queueSerial, muted: muted});
    }
    function restoreSession() {
        if (sessionRestored || !library.libraryReady) return;
        applyQueueSession(library.playbackSession(), false);
        restorePagePreferences();
    }
    function applyQueueSession(saved, autoplay) {
        restoringSession = true;
        queueSource = saved.source || [];
        shuffleEnabled = !!saved.shuffle;
        repeatMode = saved.repeat || 0;
        muted = !!saved.muted;
        queueSerial = Math.max(queueSerial, saved.serial || 0);
        queueItems = saved.queue || [];
        currentQueueId = saved.currentId || "";
        const entry = queueItems.find(item => item.id === currentQueueId);
        currentUrl = ""; selectedTrack = null; restorePosition = -1;
        playAfterQueueRestore = autoplay;
        if (entry) {
            selectedTrack = trackForUrl(entry.fileUrl);
            currentUrl = entry.fileUrl;
            library.beginPlayback(currentUrl);
            player.source = currentUrl;
            // Install the cached duration before duration/status signals may
            // restore a seek. The first decoded fragment is not the track length.
            player.updateTrackInfo(currentUrl, selectedTrack || {});
            restorePosition = saved.position || 0;
            applyRestoredPosition();
        } else playAfterQueueRestore = false;
        restoringSession = false;
        sessionRestored = true;
        Qt.callLater(function() { if (queueOpen) queuePopup.scrollToCurrentSong(); });
    }
    function activateSavedQueue(id) {
        if (id === library.activeQueueId) return;
        persistSession();
        const resume = isPlaying;
        if (!library.activateQueue(id)) return;
        player.stop(); player.source = ""; library.beginPlayback("");
        applyQueueSession(library.playbackSession(), resume);
    }
    function createSavedQueue(name) {
        persistSession();
        const id = library.createQueue(name);
        if (!id) return;
        player.stop(); player.source = ""; library.beginPlayback("");
        applyQueueSession(library.playbackSession(), false);
    }
    function confirmQueueRemoval(id) {
        if (library.savedQueues.length < 2) return;
        const target = library.savedQueues.find(queue => queue.id === id);
        if (id && !target) return;
        queueRemoval.queueId = id;
        queueRemoval.queueName = target ? target.name : "";
        queueRemoval.open();
    }
    function deleteSavedQueue(id) {
        const active = id === library.activeQueueId, resume = isPlaying;
        if (!library.deleteQueue(id)) return;
        if (active) {
            player.stop(); player.source = ""; library.beginPlayback("");
            applyQueueSession(library.playbackSession(), resume);
        }
    }
    function saveQueueAsPlaylist() {
        if (!queueItems.length) return;
        persistSession();
        const active = library.savedQueues.find(queue => queue.id === library.activeQueueId);
        queueOpen = false;
        queuePlaylistPanel.details = {name: active ? active.name : "Queue", urls: queueItems.map(item => item.fileUrl)};
        queuePlaylistPanel.open();
    }
    function shareNowPlayingScreenshot() {
        if (!currentTrack) return;
        queueOpen = false;
        nowPlayingOpen = true;
        Qt.callLater(function() { sharing.captureNowPlaying(nowPlayingLoader.item); });
    }
    function applyRestoredPosition() {
        if (restorePosition < 0 || player.mediaStatus !== MediaPlayer.LoadedMedia || !player.seekable) return;
        const position = Math.min(restorePosition, Math.max(0, player.duration - 1));
        restorePosition = -1;
        library.seekPlayback(currentUrl, position);
        player.position = position;
        playbackSeeked(position);
        if (playAfterQueueRestore) { playAfterQueueRestore = false; player.play(); }
    }
    function moveQueueItem(id, beforeId) {
        if (id === beforeId) return;
        const item = queueItems.find(entry => entry.id === id);
        if (!item) return;
        const oldIndex = queueItems.findIndex(entry => entry.id === id);
        if ((!beforeId && oldIndex === queueItems.length - 1) || (beforeId && queueItems.findIndex(entry => entry.id === beforeId) === oldIndex + 1)) return;
        const before = queueEditSnapshot();
        const move = function(items) {
            const result = items.filter(entry => entry.id !== id);
            const index = beforeId ? result.findIndex(entry => entry.id === beforeId) : result.length;
            result.splice(index < 0 ? result.length : index, 0, item);
            return result;
        };
        queueSource = move(queueSource);
        queueItems = move(queueItems);
        rememberQueueEdit("Reorder queue", before);
    }
    function movePlaylistSong(url, beforeUrl) {
        if (collectionKind === "playlist" && sortBy === "Order" && !searchQuery)
            library.movePlaylistTrack(collectionId, url, beforeUrl);
    }
    function openSmart(id, name) {
        openCollection("Smart playlists", {kind: "smart", id: id, name: name});
    }
    function openPlaylistMenu(group, anchor) {
        playlistMenu.playlist = group;
        playlistMenu.parent = anchor;
        playlistMenu.popup();
    }
    function quitPlayer() {
        savePagePreferences();
        if (shuttingDown) return;
        shuttingDown = true;
        sessionSave.stop(); prepareTimer.stop();
        player.pause();
        persistSession();
        win.hide();
        Qt.quit();
    }
    function openAudioFiles() { openMusicDialog.open(); }
    function openSleepTimer() { sleepPopup.open(); }
    function openCommands() { queueOpen = false; commandPanel.open(); }
    function openSettingsSection(name) {
        displayDialog.open();
        displayDialog.item.goToSection(name);
    }
    function openDisplaySettings() {
        displayDialog.open();
    }
    function openSongColumnSettings() { columnSettings.open(); }
    function openMixControls() { mixPanel.open(); }
    function openAudioSettings() { openSettingsSection("Audio output"); }
    function restoreMainPlayer() {
        if (fullscreenNowPlaying) win.showFullScreen();
        else if (win.visibility === Window.Minimized || win.visibility === Window.Hidden) {
            if (mainWindowRestoreVisibility === Window.Maximized) win.showMaximized();
            else win.showNormal();
        }
        win.raise(); win.requestActivate();
    }
    function desktopCommand(command, value) {
        if (command === "toggle") togglePlayback();
        else if (command === "play") { if (!isPlaying) togglePlayback(); }
        else if (command === "pause") player.pause();
        else if (command === "stop") { recordListeningSample(); player.stop(); library.beginPlayback(currentUrl); playbackSeeked(0); }
        else if (command === "next") { if (currentQueueIndex + 1 < queueItems.length || repeatMode !== 0) nextTrack(false); }
        else if (command === "previous") previousTrack();
        else if (command === "seek") seekPlayback(value);
        else if (command === "shuffle") shuffleEnabled = value;
        else if (command === "repeat") repeatMode = value;
        else if (command === "volume") { muted = false; library.volume = value; }
        else if (command === "raise") restoreMainPlayer();
        else if (command === "quit") quitPlayer();
        else if (command === "open") openExternalFiles([value], false);
    }
    Connections {
        target: player
        function onReplayGainChanged() { prepareTimer.restart(); }
    }
    Connections {
        target: player.tools
        function onVolumeRequested(value) { library.volume = value; }
        function onPreferencesChanged() { prepareTimer.restart(); }
        function onProcessingChanged() { prepareTimer.restart(); }
        function onLoopChanged() { prepareTimer.restart(); }
    }
    Connections {
        target: player.waveform
        function onFailed() { win.showToast("Couldn’t build the full waveform. Playback can continue.") }
    }
    function playbackInfo(track) {
        if (player.replayGainMode !== "album" || !track.albumId) return track;
        return Object.assign({}, track, {albumFiles: library.tracksForGroup("album", track.albumId).map(song => song.fileUrl)});
    }
    function prepareNextTrack() {
        if (!currentUrl || !queueItems.length) { player.prepareNext("", "", {}); return; }
        const current = library.trackForUrl(currentUrl);
        player.updateTrackInfo(currentUrl, playbackInfo(current));
        let index = repeatMode === 2 ? currentQueueIndex : currentQueueIndex + 1;
        if (index >= queueItems.length) index = repeatMode === 1 ? 0 : -1;
        const next = index >= 0 ? queueItems[index] : null;
        const info = next ? playbackInfo(library.trackForUrl(next.fileUrl)) : {};
        const resume = next && next.fileUrl !== currentUrl ? player.tools.resumePosition(next.fileUrl, info.duration || 0) : 0;
        player.prepareNext(next ? next.id : "", next ? next.fileUrl : "", Object.assign({}, info, {resumeMs: resume}));
    }
    onClosing: function(event) { event.accepted = true; quitPlayer(); }
    onVisibilityChanged: function(visibility) {
        if (!fullscreenNowPlaying && (visibility === Window.Windowed || visibility === Window.Maximized))
            mainWindowRestoreVisibility = visibility;
        if (fullscreenNowPlaying && (visibility === Window.Windowed || visibility === Window.Maximized)) {
            // Some window systems report an intermediate restored state while
            // entering fullscreen. Check the completed transition before syncing.
            Qt.callLater(function() {
                if (win.fullscreenNowPlaying && (win.visibility === Window.Windowed || win.visibility === Window.Maximized))
                    win.fullscreenNowPlaying = false;
            });
        }
    }
    onQueueItemsChanged: {
        sessionSave.restart(); prepareTimer.restart();
        queueEntries.synchronize(queueItems);
    }
    onCurrentQueueIdChanged: { sessionSave.restart(); prepareTimer.restart(); queueEntries.synchronize(queueItems); }
    onRepeatModeChanged: {
        sessionSave.restart();
        // A seek near the end can render the next voice before a deferred
        // preparation runs. Apply repeat changes before accepting that seek.
        if (sessionRestored) prepareNextTrack();
        else prepareTimer.restart();
    }
    onMutedChanged: sessionSave.restart()
    onSearchQueryChanged: {
        searchDelay.stop();
        if (!restoringNavigation) pendingSearchOffset = -1;
        if (searchQuery.trim().length) searchDelay.restart();
        else {
            appliedSearchQuery = "";
            if (!restoringNavigation && searchReturnScroll) restorePageScroll(searchReturnScroll);
            searchReturnScroll = null;
        }
    }
    onArtworkSizeChanged: viewSaveTimer.restart()
    onSidebarSizeChanged: viewSaveTimer.restart()
    onSidebarCollapsedChanged: viewSaveTimer.restart()
    onArtistAlbumViewChanged: viewSaveTimer.restart()
    onExpandedArtistAlbumsChanged: viewSaveTimer.restart()
    onSongFiltersChanged: if (!restoringNavigation) {
        if (searchQuery.trim()) {
            pendingSearchOffset = -1;
            if (searchResultsLoader.item) searchResultsLoader.item.resetScroll();
        } else restorePageScroll({});
    }
    onNowPlayingOpenChanged: if (!nowPlayingOpen) {
        focusListening = false;
        coverClickTimeout.stop();
        leaveFullscreenNowPlaying();
    }
    function refreshArtworkAccent() {
        if (uiActive) Theme.preferences.setArtwork(currentTrack && currentTrack.artwork ? currentTrack.artwork : "");
    }
    onUiActiveChanged: refreshArtworkAccent()
    onCurrentTrackChanged: refreshArtworkAccent()
    onShuffleEnabledChanged: {
        sessionSave.restart();
        if (restoringSession || !queueSource.length)
            return;
        const before = queueEditSnapshot(); before.shuffle = !shuffleEnabled;
        const items = shuffleEnabled ? shuffled(queueSource, currentQueueId, null) : queueSource.slice();
        queueItems = items;
        rememberQueueEdit("Change shuffle order", before);
    }
    Timer { id: sessionSave; interval: 400; onTriggered: win.persistSession() }
    Timer { id: viewSaveTimer; interval: 500; onTriggered: win.savePagePreferences() }
    Timer {
        id: searchDelay; interval: 100
        onTriggered: {
            win.appliedSearchQuery = win.searchQuery.trim();
            if (searchResultsLoader.item) {
                searchResultsLoader.item.resetScroll();
                const offset = win.pendingSearchOffset, query = win.appliedSearchQuery, category = win.searchCategory;
                if (offset >= 0) Qt.callLater(function() {
                    if (searchResultsLoader.item && query === win.appliedSearchQuery && category === win.searchCategory)
                        searchResultsLoader.item.restoreScroll(offset);
                });
            }
            win.pendingSearchOffset = -1;
        }
    }
    Timer { id: prepareTimer; interval: 40; onTriggered: win.prepareNextTrack() }
    Timer {
        id: queueSearchTimer; interval: 150
        onTriggered: { queueEntries.synchronize(win.queueItems); queueList.positionViewAtBeginning(); }
    }
    Timer { interval: 30000; repeat: true; running: win.sessionRestored; onTriggered: win.persistSession() }

    TrackListModel {
        id: library
        objectName: "library"
        onPlaylistEditRecorded: function(label, token) {
            win.rememberAction({kind: "playlist", label: label, token: token});
            win.showToast(label + ". Undo is available.");
        }
        onFilesOpened: function(tracks, name, append) {
            if (append) {
                win.enqueueTracks(tracks, false);
            } else if (tracks.length) win.startPlayback(tracks[0], tracks, name, false);
        }
        onOpeningFilesChanged: if (openingFiles) win.showToast("Opening selected music…")
        onScanningChanged: if (!scanning) Theme.cache.invalidate()
        onLibraryReadyChanged: win.restoreSession()
        onTracksChanged: {
            const kept = win.selectedUrls.filter(url => !!library.trackForUrl(url).fileUrl);
            if (kept.length !== win.selectedUrls.length) win.selectedUrls = kept;
            prepareTimer.restart();
            if (win.pendingOpenUrl && win.trackForUrl(win.pendingOpenUrl)) {
                const url = win.pendingOpenUrl;
                win.pendingOpenUrl = "";
                win.playUrl(url);
            }
        }
        onImportError: function (message) {
            win.showToast(message);
        }
        onAlbumMerged: function (previousId, albumId) {
            if (win.collectionKind === "album" && win.collectionId === previousId)
                win.collectionId = albumId;
        }
        onTrackRemoved: function (url) {
            win.removeDeletedSong(url);
        }
    }
    Connections {
        target: library.maintenance
        function onUrlsRelinked(mapping) { win.repairedLibraryUrls(mapping); }
        function onRestored(extraSettings) { win.restoreLibraryBackup(extraSettings); }
    }
    Connections {
        target: Theme.preferences
        function onArtistSettingsChanged() {
            library.setArtistSeparation(Theme.preferences.splitArtists, Theme.preferences.artistSeparators);
            if (win.collectionKind === "artist" && win.collectionId && !library.tracksForGroup("artist", win.collectionId).length)
                win.navigate("Artists");
        }
    }
    Binding {
        target: library.songs
        property: "search"
        value: win.searchQuery
    }
    Binding { target: library.songs; property: "filters"; value: win.songFilters }
    Binding { target: library.mostPlayed; property: "filters"; value: win.songFilters }
    Binding {
        target: library.songs
        property: "favoritesOnly"
        value: win.activePage === "Favorites"
    }
    Binding {
        target: library.songs
        property: "collectionKind"
        value: win.collectionKind
    }
    Binding {
        target: library.songs
        property: "collectionId"
        value: win.collectionName ? win.collectionId : ""
    }
    Binding {
        target: library.songs
        property: "sortKey"
        value: win.sortBy
    }
    Binding {
        target: library.albums
        property: "search"
        value: win.searchQuery
    }
    Binding { target: library.playlists; property: "sortKey"; value: win.playlistSortKey }
    Binding { target: library.playlists; property: "sortDirection"; value: win.playlistSortDescending ? "descending" : "ascending" }
    Binding { target: library.mostPlayed; property: "sortKey"; value: win.activePage === "Most Played" ? win.sortBy : "plays" }
    Binding { target: library.albums; property: "sortKey"; value: win.albumSortKey }
    Binding { target: library.albums; property: "sortDirection"; value: win.albumSortDescending ? "descending" : "ascending" }
    Binding {
        target: library.artists
        property: "search"
        value: win.searchQuery
    }
    Binding { target: library.artists; property: "sortKey"; value: win.artistSortKey }
    Binding { target: library.artists; property: "sortDirection"; value: win.artistSortDescending ? "descending" : "ascending" }
    Binding { target: library.genres; property: "search"; value: win.searchQuery }
    Binding { target: library.genres; property: "sortKey"; value: win.genreSortKey }
    Binding { target: library.genres; property: "sortDirection"; value: win.genreSortDescending ? "descending" : "ascending" }
    Binding {
        target: library.mostPlayed
        property: "search"
        value: win.searchQuery
    }
    Binding {
        target: library.playlists
        property: "search"
        value: win.searchQuery
    }
    GroupMenu {
        id: groupMenu
        objectName: "groupMenu"
        onActionRequested: function(action) {
            if (action === "pin") win.togglePin(kind, group.id, group.name);
            else if (action === "view") {
                win.openCollection(kind === "artist" ? "Artists" : kind === "genre" ? "Genres" : "Albums", group);
            } else if (action === "grouping") albumEditor.start(group.id);
            else if (action === "reveal" && tracks.length) library.revealTrack(tracks[0].fileUrl);
            else if ((action === "play" || action === "shuffle") && tracks.length) {
                const shuffle = action === "shuffle";
                win.startPlayback(tracks[0], tracks, group.name, shuffle, true);
            } else win.handleBatchAction(action, tracks);
        }
    }
    Sharing {
        id: sharing
        objectName: "sharing"
        onReady: function(details) { sharePanel.details = details; sharePanel.open(); }
        onError: function(message) { win.showToast(message); }
        onCopied: win.showToast("Copied. Paste into your chat or another app.")
        onExported: win.showToast("Shared copy saved.")
    }
    LazyPanel { id: sharePanel; sourceComponent: ShareDialog { parent: Overlay.overlay; sharing: win.sharingBackend } }
    LazyPanel {
        id: smartEditor
        objectName: "smartPlaylistEditorLoader"
        sourceComponent: SmartPlaylistEditor {
            objectName: "smartPlaylistEditor"; parent: Overlay.overlay; library: win.libraryBackend
            onSaved: function(id, name) { if (win.collectionKind === "customSmart" && win.collectionId === id) win.collectionName = name; win.showToast("Smart playlist saved."); }
            onDeleted: function(id) { if (win.collectionId === id) win.navigate("Smart playlists"); }
        }
    }
    LazyPanel {
        id: bookmarkPanel
        objectName: "trackBookmarksLoader"
        property real position: 0
        sourceComponent: TrackBookmarksDialog {
            objectName: "trackBookmarksDialog"; parent: Overlay.overlay; library: win.libraryBackend; controller: win
            position: track && track.fileUrl === win.currentUrl ? player.position : bookmarkPanel.position
            onSeekRequested: function(track, position) { win.playBookmark(track, position); }
        }
    }
    LazyPanel {
        id: lyricsPanel
        objectName: "lyricsPanelLoader"
        sourceComponent: LyricsDialog {
            parent: Overlay.overlay; player: win.playbackBackend
            followCurrentSong: lyricsPanel.details.followCurrentSong !== false
            onSeekRequested: function(track, position) { win.playBookmark(track || win.currentTrack, position); }
        }
    }
    Timer {
        id: dailyBackup
        interval: library.studio.automaticBackup ? 60000 : 0
        running: library.studio.automaticBackup && win.sessionRestored && !win.shuttingDown
        repeat: true
        onTriggered: {
            if (!library.studio.backupDue() || library.maintenance.busy) return;
            if (!library.studio.backup(win.prepareLibraryBackup())) win.showToast(library.studio.message);
        }
    }
    LazyPanel {
        id: workspace
        sourceComponent: LibraryWorkspace { parent: Overlay.overlay; controller: win }
    }
    LazyPanel {
        id: libraryTools
        objectName: "libraryToolsLoader"
        sourceComponent: LibraryMaintenanceDialog { parent: Overlay.overlay; controller: win }
    }
    LazyPanel {
        id: playlistMigrationPanel
        objectName: "playlistMigrationLoader"
        sourceComponent: PlaylistMigrationDialog { parent: Overlay.overlay; controller: win }
    }
    LazyPanel {
        id: queuePlaylistPanel
        sourceComponent: QueuePlaylistDialog {
            parent: Overlay.overlay
            library: win.libraryBackend
            onSaved: function(name) { win.showToast("Playlist saved: " + name); }
        }
    }
    LazyPanel {
        id: queueManager
        objectName: "queueManagerLoader"
        sourceComponent: QueueManagerDialog { id: queueManagerContent; parent: Overlay.overlay; controller: win }
    }
    // Tabs and the queue manager can open this confirmation independently.
    Dialog {
        id: queueRemoval
        objectName: "deleteSavedQueueDialog"
        property string queueId: ""
        property string queueName: ""
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(Theme.dp(420), parent.width - Theme.gap(24))
        height: Math.min(Theme.dp(150) + Theme.textPixels * 6, parent.height - Theme.gap(24))
        title: queueId ? "Remove queue?" : "Remove other queues?"
        modal: true
        focus: true
        font: Theme.controlFont
        standardButtons: Dialog.Ok | Dialog.Cancel
        background: Rectangle { color: Theme.surface; radius: Theme.dp(10); border.color: Theme.border }
        contentItem: ScrollView {
            id: deleteScroll
            contentWidth: availableWidth
            clip: true
            Text {
                width: deleteScroll.availableWidth
                text: (queueRemoval.queueId ? "Remove “" + queueRemoval.queueName + "” and its entries?" : "Remove all queues except the active one?")
                      + " Your audio files and playlists will be kept."
                textFormat: Text.PlainText
                color: Theme.text; font: Theme.controlFont; wrapMode: Text.WordWrap
            }
        }
        onAccepted: {
            if (queueId) win.deleteSavedQueue(queueId);
            else { win.persistSession(); library.removeOtherQueues(); }
        }
    }
    TrackMenu {
        id: trackMenu
        objectName: "trackMenu"
        onActionRequested: function (action) {
            win.handleTrackAction(action);
        }
    }
    Dialog {
        id: artistPicker
        objectName: "artistPicker"
        property var credits: []
        parent: Overlay.overlay
        modal: true
        title: "Choose an artist"
        width: Math.min(Theme.dp(420), parent.width - Theme.dp(24))
        height: Math.min(Theme.dp(100) + artistPickerList.contentHeight, parent.height - Theme.dp(24))
        x: (parent.width - width) / 2; y: (parent.height - height) / 2
        font: Theme.controlFont
        background: Rectangle { color: Theme.surface; radius: Theme.dp(12); border.color: Theme.border }
        contentItem: ListView {
            id: artistPickerList
            clip: true
            model: artistPicker.credits
            delegate: ItemDelegate {
                required property var modelData
                required property int index
                objectName: "chooseArtist" + index
                Keys.onReturnPressed: clicked()
                Keys.onEnterPressed: clicked()
                width: artistPickerList.width
                text: modelData.name
                font: Theme.controlFont
                onClicked: { artistPicker.close(); win.openArtistCredit(modelData); }
            }
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
        }
        standardButtons: Dialog.Close
    }
    LazyPanel {
        id: playlistDialog
        objectName: "playlistDialogLoader"
        sourceComponent: PlaylistDialog {
        id: playlistDialogContent
        objectName: "playlistDialog"
        parent: Overlay.overlay
        library: win.libraryBackend
        onSaved: function (name) {
            win.deselectSongs(playlistDialogContent.urls);
            win.showToast("Saved to playlist: " + name);
        }
    }
    }
    LazyPanel {
        id: albumEditor
        objectName: "albumEditorLoader"
        sourceComponent: AlbumEditorDialog {
        id: albumEditorContent
        objectName: "albumEditor"
        parent: Overlay.overlay
        library: win.libraryBackend
        onGroupingSaved: { win.navigate("Albums"); win.showToast("Album grouping updated." + (library.canUndoAlbumEdit ? " Undo is available in Manage albums." : "")); }
    }
    }
    Menu {
        id: savedSmartMenu
        property var details: ({})
        font: Theme.controlFont
        MenuItem { text: "Edit rules…"; visible: savedSmartMenu.details.rules !== undefined; height: visible ? implicitHeight : 0; onTriggered: win.openSmartEditor(savedSmartMenu.details) }
        MenuItem { text: win.isPinned(savedSmartMenu.details.rules !== undefined ? "customSmart" : "smart", savedSmartMenu.details.id || "") ? "Unpin from sidebar" : "Pin to sidebar"; onTriggered: win.togglePin(savedSmartMenu.details.rules !== undefined ? "customSmart" : "smart", savedSmartMenu.details.id, savedSmartMenu.details.name) }
    }
    Menu {
        id: playlistMenu
        objectName: "playlistMenu"
        property var playlist: ({})
        MenuItem { text: win.isPinned("playlist", playlistMenu.playlist.id || "") ? "Unpin from sidebar" : "Pin to sidebar"; onTriggered: win.togglePin("playlist", playlistMenu.playlist.id, playlistMenu.playlist.name) }
        palette.window: Theme.raised
        palette.text: Theme.text
        palette.windowText: Theme.text
        palette.highlight: Theme.accent
        MenuItem {
            objectName: "renamePlaylistAction"
            text: "Rename playlist"
            onTriggered: { playlistRenameField.text = playlistMenu.playlist.name; renamePlaylistDialog.open(); }
        }
        MenuItem {
            objectName: "exportPlaylistAction"
            text: "Export M3U playlist…"
            onTriggered: {
                exportPlaylistDialog.selectedFile = library.musicFolder.toString() + "/" + playlistMenu.playlist.name.replace(/[/\\:*?\"<>|]/g, "_") + ".m3u8";
                exportPlaylistDialog.open();
            }
        }
        MenuSeparator {}
        MenuItem { objectName: "deletePlaylistAction"; text: "Delete playlist…"; onTriggered: deletePlaylistDialog.open() }
    }
    Dialog {
        id: renamePlaylistDialog
        objectName: "renamePlaylistDialog"
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Theme.dp(400)
        modal: true
        title: "Rename playlist"
        standardButtons: Dialog.Save | Dialog.Cancel
        palette.windowText: Theme.text
        palette.text: Theme.text
        palette.button: Theme.raised
        palette.buttonText: Theme.text
        background: Rectangle { color: Theme.surface; radius: Theme.dp(12); border.color: Theme.border }
        contentItem: TextField {
            id: playlistRenameField
            objectName: "playlistRenameField"
            color: Theme.text
            selectByMouse: true
            maximumLength: 80
            Accessible.name: "Playlist name"
            background: Rectangle { color: Theme.input; radius: Theme.dp(6); border.color: Theme.border }
        }
        onOpened: { playlistRenameField.forceActiveFocus(); playlistRenameField.selectAll(); }
        onAccepted: {
            if (library.renamePlaylist(playlistMenu.playlist.id, playlistRenameField.text)) {
                if (win.collectionId === playlistMenu.playlist.id) win.collectionName = playlistRenameField.text.trim();
                win.showToast("Playlist renamed.");
            }
        }
    }
    Dialog {
        id: deletePlaylistDialog
        objectName: "deletePlaylistDialog"
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Theme.dp(410)
        modal: true
        title: "Delete playlist?"
        standardButtons: Dialog.Ok | Dialog.Cancel
        palette.windowText: Theme.text
        palette.text: Theme.text
        palette.button: Theme.raised
        palette.buttonText: Theme.text
        background: Rectangle { color: Theme.surface; radius: Theme.dp(12); border.color: Theme.border }
        contentItem: Text { text: "Delete “" + (playlistMenu.playlist.name || "this playlist") + "”? Your music files stay in your library."; wrapMode: Text.WordWrap; color: Theme.secondary }
        onOpened: { standardButton(Dialog.Ok).text = "Delete playlist"; standardButton(Dialog.Ok).objectName = "confirmDeletePlaylist"; }
        onAccepted: {
            if (library.deletePlaylist(playlistMenu.playlist.id)) {
                win.navigate("Playlists"); win.showToast("Playlist deleted.");
            }
        }
    }
    LazyPanel {
        id: infoDialog
        objectName: "infoDialogLoader"
        sourceComponent: SongInfoDialog {
        id: infoDialogContent
        objectName: "songInfoDialog"
        tools: player.tools
        parent: Overlay.overlay
        onArtistChosen: function(credit) { infoDialog.close(); win.openArtistCredit(credit); }
    }
    LazyPanel {
        id: advancedSearch
        objectName: "advancedSearchLoader"
        sourceComponent: AdvancedSearchDialog {
            parent: Overlay.overlay
            onFiltersApplied: function(filters) { win.songFilters = filters; }
        }
    }
    LazyPanel { id: columnSettings; objectName: "songColumnsLoader"; sourceComponent: SongColumnsDialog { parent: Overlay.overlay } }
    }
    LazyPanel {
        id: metadataEditor
        objectName: "metadataEditorLoader"
        sourceComponent: MetadataEditor {
        id: metadataEditorContent
        objectName: "metadataEditor"
        parent: Overlay.overlay
        library: win.libraryBackend
        onSaved: function(url) {
            win.deselectSongs([url]);
            win.refreshCollectionAfterMetadata([url]);
            win.showToast("Metadata and artwork saved to the audio file.");
        }
    }
    }
    LazyPanel {
        id: batchMetadataEditor
        objectName: "batchMetadataEditorLoader"
        sourceComponent: BatchMetadataEditor {
        id: batchMetadataEditorContent
        objectName: "batchMetadataEditor"
        parent: Overlay.overlay
        library: win.libraryBackend
        onSaved: function(count, savedUrls) {
            win.deselectSongs(savedUrls);
            win.refreshCollectionAfterMetadata(savedUrls);
            win.showToast("Metadata saved to " + count + (count === 1 ? " audio file." : " audio files."));
        }
    }
    }
    LazyPanel {
        id: mixPanel
        sourceComponent: MixControls { parent: Overlay.overlay; player: win.playbackBackend }
    }
    PlaybackOptions {
        id: playbackOptions
        objectName: "playbackOptions"
        parent: Overlay.overlay
        player: win.playbackBackend
        x: win.width - width - 20
        y: win.height - win.playerBarExtent - height - 10
    }
    SleepTimerPopup {
        id: sleepPopup
        objectName: "sleepTimerPopup"
        parent: Overlay.overlay
        player: win.playbackBackend
        x: win.width - width - 20
        y: win.height - win.playerBarExtent - height - 10
    }
    Dialog {
        id: trashDialog
        objectName: "trashSongDialog"
        property var track: null
        property var tracks: []
        readonly property var pendingTracks: tracks.length ? tracks : track ? [track] : []
        onClosed: tracks = []
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(Theme.dp(430), win.width - Theme.gap(24))
        height: Math.min(Theme.dp(240) + Theme.textPixels * 8, win.height - Theme.gap(24))
        font: Theme.controlFont
        modal: true
        title: pendingTracks.length > 1 ? "Delete " + pendingTracks.length + " songs?" : "Delete song?"
        padding: Theme.gap(22)
        standardButtons: Dialog.Ok | Dialog.Cancel
        palette.windowText: Theme.text
        palette.text: Theme.text
        palette.button: Theme.raised
        palette.buttonText: Theme.text
        background: Rectangle {
            color: Theme.surface
            radius: Theme.dp(12)
            border.color: Theme.border
        }
        contentItem: ScrollView {
            id: trashScroll
            contentWidth: availableWidth
            clip: true
            Text {
            width: trashScroll.availableWidth
            text: (trashDialog.pendingTracks.length === 1 ? "Move “" + trashDialog.pendingTracks[0].title + "” to Trash?" :
                "Move these " + trashDialog.pendingTracks.length + " songs to Trash?\n\n" +
                trashDialog.pendingTracks.slice(0, 8).map(track => "• " + track.artist + " — " + track.title).join("\n") +
                (trashDialog.pendingTracks.length > 8 ? "\n… and " + (trashDialog.pendingTracks.length - 8) + " more" : "")) +
                "\n\nThe audio files will also be removed from your queue and playlists. You can restore them from your system Trash."
            color: Theme.secondary
            font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(13)
            wrapMode: Text.WordWrap
            }
        }
        onOpened: {
            standardButton(Dialog.Ok).text = "Move to Trash";
            standardButton(Dialog.Ok).objectName = "confirmTrashButton";
        }
        onAccepted: {
            const urls = pendingTracks.map(item => item.fileUrl);
            const oldUrl = win.currentUrl;
            const wasCurrent = urls.indexOf(oldUrl) >= 0;
            const wasPlaying = win.isPlaying;
            const oldPosition = player.position;
            if (wasCurrent) { player.stop(); player.source = ""; }
            const result = library.trashTracks(urls);
            if (wasCurrent && win.currentUrl === oldUrl && library.trackForUrl(oldUrl).fileUrl) {
                player.source = oldUrl; player.position = oldPosition;
                if (wasPlaying) player.play();
            }
            const errors = result.errors || [];
            if (errors.length) win.showToast(result.removed.length + " moved to Trash. " + errors.length + " failed: " + errors[0].error);
            else if (result.removed.length) win.showToast("Moved to Trash: " + result.removed.length + (result.removed.length === 1 ? " song." : " songs."));
        }
    }
    PlaybackEngine {
        id: player
        objectName: "player"
        entryId: win.currentQueueId
        Component.onCompleted: tools.activateProfile()
        audioOutput.volume: library.volume
        audioOutput.muted: win.muted
        uiSuspended: !win.uiActive
        economyMode: Theme.preferences.batterySaverActive
        pauseOnDisconnect: Theme.preferences.pauseOnDisconnect
        onOutputInterrupted: { win.persistSession(); win.showToast("Audio output disconnected. Playback paused."); }
        onDurationChanged: win.applyRestoredPosition()
        onSeekableChanged: win.applyRestoredPosition()
        onMediaStatusChanged: win.applyRestoredPosition()
        onTrackAdvanced: function(id, url) {
            win.currentQueueId = id;
            const track = library.trackForUrl(url.toString());
            win.currentUrl = track.fileUrl || url.toString();
            win.selectedTrack = track;
            prepareTimer.restart();
        }
        onAdvanceRequested: win.nextTrack(true)
        onListeningProgress: function(token, url, position, duration, playing, finished, timestamp) {
            library.observeAudiblePlayback(token, url.toString(), position, duration, playing, finished, timestamp);
        }
        onListeningSeeked: function(token, position, timestamp) { library.seekAudiblePlayback(token, position, timestamp); }
        onSleepChanged: if (!sleepAfterTrack) prepareTimer.restart()
        onSleepTriggered: { win.persistSession(); win.showToast("Sleep timer · Playback stopped."); }
        onErrorOccurred: function (error, errorString) {
            win.showToast("Couldn't play this track. " + errorString);
        }
    }
    NativeDialogs.FileDialog {
        id: openMusicDialog
        objectName: "openMusicDialog"
        title: "Open and play music"
        currentFolder: library.musicFolder
        fileMode: NativeDialogs.FileDialog.OpenFiles
        nameFilters: ["Audio files (*.mp3 *.flac *.wav *.ogg *.oga *.opus *.m4a *.aac *.aif *.aiff *.wma)"]
        onAccepted: win.openExternalFiles(selectedFiles, false)
    }
    NativeDialogs.FileDialog {
        id: fileDialog
        title: "Add music to your library"
        currentFolder: library.musicFolder
        fileMode: NativeDialogs.FileDialog.OpenFiles
        nameFilters: ["Audio files (*.mp3 *.flac *.wav *.ogg *.oga *.opus *.m4a *.aac *.aif *.aiff *.wma)", "All files (*)"]
        onAccepted: library.addFiles(selectedFiles)
    }
    NativeDialogs.FolderDialog {
        id: folderDialog
        title: "Choose a music folder"
        currentFolder: library.musicFolder
        onAccepted: library.addFolder(selectedFolder)
    }
    NativeDialogs.FileDialog {
        id: importPlaylistDialog
        objectName: "importPlaylistDialog"
        title: "Import M3U playlist"
        currentFolder: library.musicFolder
        fileMode: NativeDialogs.FileDialog.OpenFile
        nameFilters: ["M3U playlists (*.m3u *.m3u8)"]
        onAccepted: { if (library.importPlaylist(selectedFile)) { win.navigate("Playlists"); win.showToast("Playlist imported."); } }
    }
    NativeDialogs.FileDialog {
        id: exportPlaylistDialog
        objectName: "exportPlaylistDialog"
        title: "Export M3U playlist"
        fileMode: NativeDialogs.FileDialog.SaveFile
        defaultSuffix: "m3u8"
        nameFilters: ["M3U8 playlist (*.m3u8)", "M3U playlist (*.m3u)"]
        onAccepted: { if (library.exportPlaylist(playlistMenu.playlist.id, selectedFile)) win.showToast("Playlist exported."); }
    }
    LazyPanel {
        id: commandPanel
        sourceComponent: CommandPalette { controller: win; parent: Overlay.overlay }
    }
    Shortcut {
        sequence: Theme.preferences.shortcuts.palette
        enabled: !Theme.preferences.capturingShortcut && !win.queueOpen
        onActivated: win.openCommands()
    }
    LazyPanel {
        id: displayDialog
        objectName: "displayDialogLoader"
        sourceComponent: DisplaySettingsDialog {
        id: displayDialogContent
        parent: Overlay.overlay
        controller: win
    }
    }
    Shortcut {
        enabled: !Theme.preferences.capturingShortcut
        sequence: Theme.preferences.shortcuts.settings
        context: Qt.ApplicationShortcut
        onActivated: win.openDisplaySettings()
    }
    Shortcut {
        enabled: !Theme.preferences.capturingShortcut
        sequence: Theme.preferences.shortcuts.quit
        context: Qt.ApplicationShortcut
        onActivated: win.quitPlayer()
    }
    Shortcut {
        sequence: Theme.preferences.shortcuts.playPause
        enabled: !Theme.preferences.capturingShortcut && !win.editingText
            && !(win.activeFocusItem instanceof AbstractButton && Theme.preferences.shortcuts.playPause === "Space")
        onActivated: win.togglePlayback()
    }
    Shortcut {
        sequence: Theme.preferences.shortcuts.undo
        enabled: win.canUndoAction && !Theme.preferences.capturingShortcut && !win.editingText
        onActivated: win.undoLastAction()
    }
    Shortcut {
        sequence: Theme.preferences.shortcuts.next
        enabled: !Theme.preferences.capturingShortcut && (!win.editingText)
        onActivated: win.nextTrack(false)
    }
    Shortcut {
        sequence: Theme.preferences.shortcuts.seekForward
        enabled: !Theme.preferences.capturingShortcut && (!!win.currentUrl && !win.editingText && (!win.activeFocusItem || win.activeFocusItem.value === undefined || win.activeFocusItem.objectName === "progressSlider"))
        onActivated: win.seekBy(1)
    }
    Shortcut {
        sequence: Theme.preferences.shortcuts.seekBackward
        enabled: !Theme.preferences.capturingShortcut && (!!win.currentUrl && !win.editingText && (!win.activeFocusItem || win.activeFocusItem.value === undefined || win.activeFocusItem.objectName === "progressSlider"))
        onActivated: win.seekBy(-1)
    }
    Shortcut {
        sequence: Theme.preferences.shortcuts.previous
        enabled: !Theme.preferences.capturingShortcut && (!win.editingText)
        onActivated: win.previousTrack()
    }
    Shortcut {
        enabled: !win.queueOpen && !Theme.preferences.capturingShortcut
        sequence: Theme.preferences.shortcuts.search
        onActivated: win.focusSearch()
    }
    Shortcut {
        enabled: !Theme.preferences.capturingShortcut
        sequence: Theme.preferences.shortcuts.addFiles
        onActivated: openMusicDialog.open()
    }
    Shortcut {
        sequence: Theme.preferences.shortcuts.back
        enabled: !Theme.preferences.capturingShortcut && (win.canGoBack)
        onActivated: win.goBack()
    }
    Shortcut {
        sequence: "Backspace"
        enabled: !Theme.preferences.capturingShortcut && win.canGoBack && !win.editingText
        onActivated: win.goBack()
    }
    Shortcut {
        enabled: !Theme.preferences.capturingShortcut
        sequence: Theme.preferences.shortcuts.fullscreen
        onActivated: win.toggleFullscreenNowPlaying()
    }
    Shortcut {
        sequence: "Escape"
        enabled: !win.queueOpen && !Theme.preferences.capturingShortcut
        onActivated: {
            if (win.focusListening) win.focusListening = false;
            else if (win.fullscreenNowPlaying) win.leaveFullscreenNowPlaying();
            else if (win.nowPlayingOpen) win.closeNowPlaying();
            else win.clearSearch();
        }
    }

    Rectangle {
        id: sidebar
        objectName: "sidebar"
        visible: !win.fullscreenNowPlaying
        width: win.sidebarCompact ? Theme.dp(68) : Math.min(Theme.dp(win.sidebarSize), win.width * 0.36)
        anchors {
            left: parent.left
            top: parent.top
            bottom: win.nowPlayingOpen ? parent.bottom : playerBar.top
        }
        color: Theme.sidebar
        Rectangle {
            anchors.right: parent.right
            width: Theme.dp(1)
            height: parent.height
            color: Theme.border
        }

        Row {
            x: Theme.dp(win.sidebarCompact ? 13 : 26)
            y: Theme.dp(35)
            spacing: Theme.gap(10)
            Image {
                objectName: "appLogo"
                source: "assets/musica.png"
                width: Theme.dp(42)
                height: Theme.dp(42)
                fillMode: Image.PreserveAspectFit
                mipmap: true
            }
            Text {
                objectName: "appWordmark"
                text: "musica."
                width: Math.max(0, parent.parent.width - parent.x - Theme.dp(42) - parent.spacing - Theme.gap(10))
                fontSizeMode: Text.HorizontalFit
                minimumPointSize: 6
                clip: true
                visible: !win.sidebarCompact
                color: win.textColor
                font.family: Theme.preferences.fontFamily; font.pointSize: Theme.preferences.fontPointSize * 26 / 12
                font.weight: Font.Bold
                font.letterSpacing: -1
                anchors.verticalCenter: parent.verticalCenter
            }
        }
        Text {
            x: Theme.dp(27)
            y: Theme.dp(109)
            text: "LIBRARY"
                        visible: !win.sidebarCompact
            color: Theme.muted
            font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(10)
            font.weight: Font.DemiBold
            font.letterSpacing: 1.7
        }
        Flickable {
            id: sidebarScroll
            objectName: "sidebarScroll"
            x: Theme.dp(14)
            y: Theme.dp(win.sidebarCompact ? 96 : 139)
            width: parent.width - 28
            height: Math.max(0, parent.height - y - Theme.dp(win.sidebarCompact ? 16 : 58))
            contentWidth: width
            contentHeight: sidebarNavigation.height
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            LibraryScrollHandler { view: sidebarScroll }
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
        Column {
            id: sidebarNavigation
            width: parent.width
            spacing: Theme.gap(Theme.compact ? 4 : 7)
            PinnedCollectionsPane { width: parent.width; controller: win }
            Repeater {
                model: [
                    {
                        page: "Overview",
                        icon: "home"
                    },
                    {
                        page: "Songs",
                        icon: "music"
                    },
                    {
                        page: "Albums",
                        icon: "album"
                    },
                    {
                        page: "Artists",
                        icon: "artist"
                    },
                    {
                        page: "Genres",
                        icon: "genre"
                    },
                    { page: "Folders", icon: "folder" },
                    {
                        page: "Smart playlists",
                        icon: "smart"
                    },
                    {
                        page: "Listening dashboard",
                        icon: "played"
                    },
                    { page: "Discover", icon: "smart" }
                ]
                delegate: KeyboardButton {
                    id: navButton
                    required property var modelData
                    objectName: "nav" + modelData.page
                    width: parent.width
                    height: Theme.controlHeight(Theme.compact ? 34 : 44)
                    hoverEnabled: true
                ToolTip.visible: hovered && win.sidebarCompact
                ToolTip.text: Accessible.name
                    Accessible.name: modelData.page
                    onClicked: modelData.page === "Discover" ? win.openWorkspace() : win.navigate(modelData.page)
                    background: Rectangle {
                        radius: Theme.dp(7)
                        color: win.activePage === navButton.modelData.page ? Theme.selected : navButton.hovered ? Theme.hover : "transparent"
                        border.width: navButton.visualFocus ? 1 : 0
                        border.color: win.accent
                    }
                    contentItem: RowLayout {
                        spacing: win.sidebarCompact ? 0 : Theme.gap(13)
                        Icon {
                            name: navButton.modelData.icon
                            color: win.activePage === navButton.modelData.page ? win.accent : Theme.muted
                            Layout.preferredWidth: Theme.dp(19)
                            Layout.preferredHeight: Theme.dp(19)
                            Layout.leftMargin: win.sidebarCompact ? 0 : Theme.gap(12)
                        }
                        Text {
                            text: navButton.modelData.page
                        visible: !win.sidebarCompact
                            color: win.activePage === navButton.modelData.page ? win.accent : Theme.secondary
                            font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(navButton.modelData.page === "Listening dashboard" ? 10 : 12)
                            font.weight: win.activePage === navButton.modelData.page ? Font.DemiBold : Font.Normal
                            Layout.fillWidth: true
                        }
                        Rectangle {
                            Layout.preferredWidth: Theme.dp(5)
                            Layout.preferredHeight: Theme.dp(5)
                            radius: Theme.dp(3)
                            color: win.accent
                            visible: !win.sidebarCompact && win.activePage === navButton.modelData.page
                            Layout.rightMargin: Theme.gap(10)
                        }
                    }
                }
            }
            Rectangle {
                width: parent.width - 22
                height: Theme.dp(1)
                color: Theme.hover
                anchors.horizontalCenter: parent.horizontalCenter
                Layout.topMargin: Theme.gap(12)
            }
            Text {
                text: "COLLECTION"
                        visible: !win.sidebarCompact
                x: Theme.dp(13)
                height: Theme.controlHeight(Theme.compact ? 28 : 36)
                verticalAlignment: Text.AlignVCenter
                color: Theme.muted
                font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(10)
                font.weight: Font.DemiBold
                font.letterSpacing: 1.5
            }
            KeyboardButton {
                id: favoritesNav
                objectName: "navFavorites"
                width: parent.width
                height: Theme.controlHeight(Theme.compact ? 34 : 44)
                hoverEnabled: true
                ToolTip.visible: hovered && win.sidebarCompact
                ToolTip.text: Accessible.name
                Accessible.name: "Favorites"
                onClicked: win.navigate("Favorites")
                background: Rectangle {
                    radius: Theme.dp(7)
                    color: win.activePage === "Favorites" ? Theme.selected : favoritesNav.hovered ? Theme.hover : "transparent"
                    border.width: favoritesNav.visualFocus ? 1 : 0
                    border.color: win.accent
                }
                contentItem: RowLayout {
                    spacing: win.sidebarCompact ? 0 : Theme.gap(13)
                    Icon {
                        name: "heart"
                        color: win.favoriteCount > 0 ? "#ef4444" : win.activePage === "Favorites" ? win.accent : Theme.muted
                        filled: win.favoriteCount > 0
                        Layout.preferredWidth: Theme.dp(19)
                        Layout.preferredHeight: Theme.dp(19)
                        Layout.leftMargin: win.sidebarCompact ? 0 : Theme.gap(12)
                    }
                    Text {
                        text: "Favorites"
                        visible: !win.sidebarCompact
                        color: win.activePage === "Favorites" ? win.accent : Theme.secondary
                        font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(12)
                        Layout.fillWidth: true
                    }
                    Text {
                        text: win.favoriteCount
                        visible: !win.sidebarCompact
                        color: Theme.muted
                        font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(11)
                        Layout.rightMargin: Theme.gap(10)
                    }
                }
            }
            KeyboardButton {
                id: mostPlayedNav
                objectName: "navMostPlayed"
                width: parent.width
                height: Theme.controlHeight(Theme.compact ? 34 : 44)
                hoverEnabled: true
                ToolTip.visible: hovered && win.sidebarCompact
                ToolTip.text: Accessible.name
                Accessible.name: "Most Played"
                onClicked: win.navigate("Most Played")
                background: Rectangle {
                    radius: Theme.dp(7)
                    color: win.activePage === "Most Played" ? Theme.selected : mostPlayedNav.hovered ? Theme.hover : "transparent"
                    border.width: mostPlayedNav.visualFocus ? 1 : 0
                    border.color: win.accent
                }
                contentItem: RowLayout {
                    spacing: win.sidebarCompact ? 0 : Theme.gap(13)
                    Icon {
                        name: "played"
                        color: win.activePage === "Most Played" ? win.accent : Theme.muted
                        Layout.preferredWidth: Theme.dp(19)
                        Layout.preferredHeight: Theme.dp(19)
                        Layout.leftMargin: win.sidebarCompact ? 0 : Theme.gap(12)
                    }
                    Text {
                        text: "Most Played"
                        visible: !win.sidebarCompact
                        color: win.activePage === "Most Played" ? win.accent : Theme.secondary
                        font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(12)
                        Layout.fillWidth: true
                    }
                }
            }
            KeyboardButton {
                id: playlistsNav
                objectName: "navPlaylists"
                width: parent.width
                height: Theme.controlHeight(Theme.compact ? 34 : 44)
                hoverEnabled: true
                ToolTip.visible: hovered && win.sidebarCompact
                ToolTip.text: Accessible.name
                Accessible.name: "Playlists"
                onClicked: win.navigate("Playlists")
                background: Rectangle {
                    radius: Theme.dp(7)
                    color: win.activePage === "Playlists" ? Theme.selected : playlistsNav.hovered ? Theme.hover : "transparent"
                    border.width: playlistsNav.visualFocus ? 1 : 0
                    border.color: win.accent
                }
                contentItem: RowLayout {
                    spacing: win.sidebarCompact ? 0 : Theme.gap(13)
                    Icon {
                        name: "queue"
                        color: win.activePage === "Playlists" ? win.accent : Theme.muted
                        Layout.preferredWidth: Theme.dp(19)
                        Layout.preferredHeight: Theme.dp(19)
                        Layout.leftMargin: win.sidebarCompact ? 0 : Theme.gap(12)
                    }
                    Text {
                        text: "Playlists"
                        visible: !win.sidebarCompact
                        color: win.activePage === "Playlists" ? win.accent : Theme.secondary
                        font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(12)
                        Layout.fillWidth: true
                    }
                    Text {
                        text: library.playlists.count
                        visible: !win.sidebarCompact
                        color: Theme.muted
                        font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(11)
                        Layout.rightMargin: Theme.gap(10)
                    }
                }
            }
            KeyboardButton {
                id: addFolderNav
                width: parent.width
                height: Theme.controlHeight(Theme.compact ? 34 : 44)
                hoverEnabled: true
                ToolTip.visible: hovered && win.sidebarCompact
                ToolTip.text: Accessible.name
                Accessible.name: "Add music folder"
                onClicked: folderDialog.open()
                background: Rectangle {
                    radius: Theme.dp(7)
                    color: addFolderNav.hovered ? Theme.hover : "transparent"
                    border.width: addFolderNav.visualFocus ? 1 : 0
                    border.color: win.accent
                }
                contentItem: RowLayout {
                    spacing: win.sidebarCompact ? 0 : Theme.gap(13)
                    Icon {
                        name: "folder"
                        color: Theme.muted
                        Layout.preferredWidth: Theme.dp(19)
                        Layout.preferredHeight: Theme.dp(19)
                        Layout.leftMargin: win.sidebarCompact ? 0 : Theme.gap(12)
                    }
                    Text {
                        text: "Add a folder"
                        visible: !win.sidebarCompact
                        color: Theme.secondary
                        font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(12)
                        Layout.fillWidth: true
                    }
                    Icon {
                        name: "plus"
                        color: Theme.muted
                        visible: !win.sidebarCompact
                        Layout.preferredWidth: Theme.dp(14)
                        Layout.preferredHeight: Theme.dp(14)
                        Layout.rightMargin: Theme.gap(8)
                    }
                }
            }
        }
        }

        Row {
            id: offlineStatus
            visible: !win.sidebarCompact
            x: Theme.dp(27)
            spacing: Theme.gap(8)
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Theme.gap(22)
            Rectangle {
                width: Theme.dp(6)
                height: Theme.dp(6)
                radius: Theme.dp(3)
                color: win.accent
                anchors.verticalCenter: parent.verticalCenter
            }
            Text {
                text: "Musica"
                color: Theme.muted
                font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(10)
            }
        }
    }

    MouseArea {
        objectName: "sidebarResizeHandle"
        x: sidebar.width - width / 2; y: 0
        width: Theme.dp(8); height: sidebar.height; z: 4
        enabled: !win.narrowLayout && !win.fullscreenNowPlaying
        hoverEnabled: true; cursorShape: Qt.SplitHCursor
        activeFocusOnTab: true
        Accessible.name: "Resize sidebar"
        onPositionChanged: function(mouse) {
            if (!pressed) return;
            const size = mapToItem(win.contentItem, mouse.x, mouse.y).x / Theme.unitScale;
            win.sidebarCollapsed = size < 110;
            if (!win.sidebarCollapsed) win.sidebarSize = Math.round(Math.max(160, Math.min(340, size)));
        }
        onDoubleClicked: { win.sidebarCollapsed = false; win.sidebarSize = 222; }
        Keys.onLeftPressed: win.sidebarSize = Math.max(160, win.sidebarSize - 10)
        Keys.onRightPressed: { win.sidebarCollapsed = false; win.sidebarSize = Math.min(340, win.sidebarSize + 10); }
        Rectangle { anchors.horizontalCenter: parent.horizontalCenter; width: Theme.dp(2); height: parent.height; visible: parent.containsMouse || parent.pressed || parent.activeFocus; color: Theme.accent }
    }

    Item {
        id: mainArea
        visible: !win.fullscreenNowPlaying
        enabled: !win.nowPlayingOpen
        anchors {
            left: sidebar.right
            right: parent.right
            top: parent.top
            bottom: selectionBar.visible ? selectionBar.top : playerBar.top
        }
        RowLayout {
            id: topBar
            height: Theme.controlHeight(win.shortLayout ? 56 : 76)
            anchors {
                left: parent.left
                right: parent.right
                leftMargin: Theme.gap(win.width < Theme.dp(650) ? 14 : 34)
                rightMargin: Theme.gap(win.width < Theme.dp(650) ? 14 : 34)
                top: parent.top
            }
            spacing: Theme.gap(win.narrowLayout ? 8 : 16)
            IconButton {
                objectName: "sidebarToggleButton"
                symbol: "sidebar"
                label: win.sidebarCollapsed ? "Expand sidebar" : "Collapse sidebar"
                visible: !win.narrowLayout
                onClicked: win.sidebarCollapsed = !win.sidebarCollapsed
            }
            IconButton {
                objectName: "backButton"
                symbol: "back"
                label: "Back (Alt+Left)"
                enabled: win.canGoBack
                onClicked: win.goBack()
            }
            Text {
                text: win.shortLayout ? win.pageTitle : "Your library"
                visible: !win.narrowLayout || (win.shortLayout && !searchField.activeFocus && !win.searching)
                Layout.minimumWidth: 0
                Layout.maximumWidth: topBar.width * 0.30
                ToolTip.visible: titleHover.hovered && truncated
                ToolTip.text: text
                HoverHandler { id: titleHover }
                elide: Text.ElideRight
                color: Theme.secondary
                font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(13)
                font.weight: Font.DemiBold
            }
            Item {
                Layout.fillWidth: true
                Layout.preferredWidth: 0
                visible: topBar.width > Theme.dp(780)
            }
            Rectangle {
                id: searchBox
                readonly property string shortcut: Theme.preferences.shortcuts.search || ""
                Layout.preferredWidth: Theme.dp(140)
                Layout.fillWidth: true
                Layout.minimumWidth: Theme.dp(80)
                Layout.maximumWidth: topBar.width > Theme.dp(780) ? Theme.dp(420) : Number.POSITIVE_INFINITY
                Layout.preferredHeight: Theme.controlHeight(38)
                radius: Theme.dp(20)
                color: Theme.input
                border.color: searchField.activeFocus ? Theme.accent : Theme.border
                border.width: searchField.activeFocus ? 2 : 1
                Rectangle {
                    id: keyHint
                    anchors { right: parent.right; rightMargin: Theme.gap(10); verticalCenter: parent.verticalCenter }
                    visible: !searchField.activeFocus && !searchField.text && searchBox.shortcut.length > 0
                        && searchBox.width > width + Theme.dp(150)
                    width: keyText.implicitWidth + Theme.gap(12)
                    height: keyText.implicitHeight + Theme.gap(4)
                    radius: Theme.dp(5); color: Theme.raised
                    Text {
                        id: keyText
                        anchors.centerIn: parent
                        text: searchBox.shortcut
                        color: Theme.secondary
                        font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(10)
                    }
                    TapHandler { onTapped: win.focusSearch() }
                }
                Icon {
                    x: Theme.dp(13)
                    anchors.verticalCenter: parent.verticalCenter
                    name: "search"
                    color: Theme.muted
                    width: Theme.dp(17)
                    height: Theme.dp(17)
                }
                TextField {
                    id: searchField
                    objectName: "searchField"
                    anchors {
                        fill: parent
                        leftMargin: Theme.dp(36)
                        rightMargin: keyHint.visible ? keyHint.width + Theme.gap(16) : text.length ? Theme.dp(32) : Theme.dp(10)
                    }
                    padding: Theme.gap(0)
                    font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(11)
                    color: win.textColor
                    placeholderText: width > Theme.textPixels * 18 ? "Search songs, artists, albums, genres"
                        : width > Theme.textPixels * 8 ? "Search library" : "Search"
                    placeholderTextColor: Theme.muted
                    selectByMouse: true
                    background: Item {}
                    onTextChanged: {
                        if (!win.searching && text.trim() && !win.restoringNavigation) {
                            win.searchReturnScroll = win.pageSnapshot().scroll;
                            win.searchCategory = "song";
                        }
                        win.searchQuery = text;
                    }
                    onAccepted: if (searchResultsLoader.item) searchResultsLoader.item.playFirst()
                    Accessible.name: "Search library"
                }
                IconButton {
                    width: Theme.dp(27)
                    height: Theme.dp(27)
                    padding: Theme.gap(8)
                    anchors {
                        right: parent.right
                        rightMargin: Theme.gap(4)
                        verticalCenter: parent.verticalCenter
                    }
                    symbol: "close"
                    label: "Clear search"
                    visible: searchField.text.length > 0
                    onClicked: win.clearSearch()
                }
            }
            IconButton {
                objectName: "scanLibraryButton"
                visible: !(win.shortLayout && win.narrowLayout && compactActionsButton.visible)
                symbol: "refresh"
                label: library.scanning ? library.scanStatus : "Scan library for changes"
                enabled: !library.scanning
                onClicked: library.rescan()
            }
            IconButton {
                objectName: "undoActionButton"; symbol: "undo"
                visible: !win.narrowLayout || win.canUndoAction
                enabled: win.canUndoAction
                label: win.canUndoAction ? "Undo " + win.undoActionLabel : "Undo"
                onClicked: win.undoLastAction()
            }
            IconButton {
                objectName: "advancedSearchButton"
                visible: win.searching || win.activePage === "Overview" || songsSection.visible
                symbol: "filter"
                label: "Advanced search" + (win.activeFilterCount ? " · " + win.activeFilterCount + " filters active" : "")
                checked: win.activeFilterCount > 0
                Rectangle {
                    visible: win.activeFilterCount > 0
                    anchors { right: parent.right; top: parent.top }
                    width: Math.max(Theme.dp(14), filterCount.implicitWidth + Theme.dp(4))
                    height: Math.max(Theme.dp(14), filterCount.implicitHeight)
                    radius: height / 2; color: Theme.accent
                    Text {
                        id: filterCount; anchors.centerIn: parent; text: win.activeFilterCount
                        color: Theme.onAccent; font.bold: true; font.pixelSize: Theme.dp(11)
                    }
                }
                onClicked: { advancedSearch.details = win.songFilters; advancedSearch.open(); }
            }
            IconButton {
                id: compactActionsButton
                objectName: "compactLibraryActionsButton"
                visible: win.shortLayout && !(win.collectionKind === "playlist" && win.collectionName)
                symbol: "more"
                label: "Library actions"
                onClicked: compactActions.popup()
                Menu {
                    id: compactActions
                    font: Theme.controlFont
                    MenuItem {
                        visible: win.narrowLayout; height: visible ? implicitHeight : 0
                        text: library.scanning ? library.scanStatus : "Scan library for changes"
                        enabled: !library.scanning
                        onTriggered: library.rescan()
                    }
                    MenuItem { text: "Add music…"; onTriggered: fileDialog.open() }
                    MenuItem { text: "Add a folder…"; onTriggered: folderDialog.open() }
                    MenuItem { text: "Manage albums…"; onTriggered: albumEditor.start(win.collectionKind === "album" ? win.collectionId : "") }
                    MenuItem { text: "New playlist…"; onTriggered: { playlistDialog.track = null; playlistDialog.open(); } }
                    MenuItem { text: "Import playlist…"; onTriggered: importPlaylistDialog.open() }
                }
            }
            IconButton {
                id: collectionPlaylistMore
                objectName: "collectionPlaylistOptions"
                visible: win.collectionKind === "playlist" && !!win.collectionName
                symbol: "more"
                label: "Rename, export, or delete playlist"
                onClicked: win.openPlaylistMenu({id: win.collectionId, name: win.collectionName}, collectionPlaylistMore)
            }
            IconButton {
                objectName: "displaySettingsButton"
                symbol: "settings"
                    label: "Settings" + (Theme.preferences.shortcuts.settings ? " (" + Theme.preferences.shortcuts.settings + ")" : "")
                onClicked: win.openDisplaySettings()
            }
        }

        Flickable {
            id: contentScroll
            objectName: "contentScroll"
            visible: !win.searching && !win.artistAlbumsVisible
            anchors {
                left: parent.left
                right: parent.right
                top: topBar.bottom
                bottom: parent.bottom
                leftMargin: Theme.gap(win.width < Theme.dp(650) ? 14 : 34)
                rightMargin: Theme.gap(win.width < Theme.dp(650) ? 14 : 34)
                bottomMargin: Theme.gap(16)
            }
            clip: true
            contentWidth: width
            contentHeight: interactive ? contentColumn.implicitHeight : height
            interactive: win.overviewSummary || (win.activePage === "Smart playlists" && !win.collectionName)
            flickableDirection: Flickable.VerticalFlick
            boundsBehavior: Flickable.StopAtBounds
            maximumFlickVelocity: 12000
            flickDeceleration: 1000
            pixelAligned: false
            onContentYChanged: if (win.viewPreferencesLoaded && !win.restoringNavigation) viewSaveTimer.restart()
            LibraryScrollHandler {
                view: contentScroll
            }
            ScrollBar.vertical: ScrollBar {
                policy: contentScroll.interactive ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
            }
            ColumnLayout {
                id: contentColumn
                width: contentScroll.width
                spacing: Theme.gap(win.shortLayout ? 10 : 24)
                RowLayout {
                    id: pageHeading
                    visible: !win.shortLayout
                    Layout.fillWidth: true
                    spacing: Theme.gap(12)
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: Theme.dp(0)
                        spacing: Theme.gap(7)
                        Text {
                            objectName: "libraryScanStatusLabel"
                            visible: library.scanning || library.metadataFailures > 0
                            text: library.scanStatus
                            color: Theme.muted
                            font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(9)
                            font.weight: Font.DemiBold
                            font.letterSpacing: 1.7
                        }
                        RowLayout {
                            spacing: Theme.gap(8)
                            Text {
                                text: win.pageTitle
                                color: win.textColor
                                font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(win.narrowLayout ? 27 : 31)
                                font.weight: Font.DemiBold
                                font.letterSpacing: -0.9
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                        }
                    }
                    ActionButton {
                        objectName: "editSmartPlaylistButton"
                        visible: win.collectionKind === "customSmart" && !!win.collectionName
                        text: "Edit rules"; symbol: "edit"; primary: false
                        onClicked: { const entry = library.customSmartPlaylists.find(item => item.id === win.collectionId); if (entry) win.openSmartEditor(entry); }
                    }
                    ActionButton {
                        objectName: "manageAlbumsButton"
                        visible: win.activePage === "Albums"
                        symbol: "grid"
                        text: "Manage albums"
                        primary: false
                        onClicked: albumEditor.start(win.collectionKind === "album" && win.collectionName ? win.collectionId : "")
                    }
                    ActionButton {
                        objectName: "playlistFoldersButton"
                        visible: win.activePage === "Playlists" && !win.narrowLayout
                        symbol: "folder"; text: "Folders"; primary: false
                        onClicked: win.openWorkspace("Playlist folders")
                    }
                    ActionButton {
                        objectName: "importPlaylistButton"
                        visible: win.activePage === "Playlists"
                        symbol: "folder"
                        text: "Import M3U"
                        primary: false
                        onClicked: importPlaylistDialog.open()
                    }
                    ActionButton {
                        visible: !win.overviewSummary || library.trackCount > 0
                        text: win.activePage === "Playlists" ? "New playlist" : "Add music"
                        symbol: "plus"
                        primary: false
                        onClicked: {
                            if (win.activePage === "Playlists") {
                                playlistDialog.track = null;
                                playlistDialog.open();
                            } else
                                fileDialog.open();
                        }
                    }
                }

                OverviewPane {
                    objectName: "overviewPane"
                    controller: win
                    onAddFiles: fileDialog.open()
                    onAddFolder: folderDialog.open()
                    visible: win.overviewSummary
                    Layout.fillWidth: true
                }
                Loader {
                    active: win.activePage === "Listening dashboard"
                    visible: active
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.max(0, contentScroll.height - (pageHeading.visible ? pageHeading.implicitHeight + contentColumn.spacing : 0))
                    sourceComponent: ListeningDashboard {
                    objectName: "listeningDashboard"
                    visible: win.activePage === "Listening dashboard"
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.max(0, contentScroll.height - (pageHeading.visible ? pageHeading.implicitHeight + contentColumn.spacing : 0))
                    property var frozenStatistics: ({})
                    statistics: win.uiActive && !win.nowPlayingOpen ? library.dashboard : frozenStatistics
                    onStatisticsChanged: if (win.uiActive && !win.nowPlayingOpen) frozenStatistics = statistics
                    onPlayTrack: function(track) { win.playTrack(track, [track]); }
                    onQueueTrack: track => win.enqueueTrack(track, false)
                    controller: win
                    onOpenArtist: function(artist) { win.openCollection("Artists", {id: artist.id, name: artist.name, subtitle: ""}); }
                }
                }
                ColumnLayout {
                    visible: win.activePage === "Smart playlists" && !win.collectionName
                    Layout.fillWidth: true
                    spacing: Theme.gap(18)
                    Text { text: "Playlists update when you add music and listen."; color: Theme.muted; wrapMode: Text.WordWrap; font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(12); Layout.fillWidth: true }
                    RowLayout {
                        Layout.fillWidth: true
                        ActionButton { objectName: "newSmartPlaylistButton"; text: "New smart playlist"; symbol: "plus"; primary: false; onClicked: win.openSmartEditor({}) }
                        Item { Layout.fillWidth: true }
                        PlayOrder { id: smartOrder; objectName: "smartPlayOrder"; defaultLabel: "Default order"; Accessible.name: "Sort smart playlists" }
                    }
                    GridLayout {
                        Layout.fillWidth: true
                        columns: Math.max(1, Math.min(3, Math.floor(width / Math.max(Theme.dp(220), Theme.textPixels * 12))))
                        rowSpacing: Theme.gap(14)
                        columnSpacing: Theme.gap(14)
                        Repeater {
                            model: win.activePage === "Smart playlists" && !win.collectionName
                                ? smartOrder.ordered(library.smartPlaylists.map((item, i) => Object.assign({}, item, {cardId: "smartPlaylist" + i}))
                                    .concat(library.customSmartPlaylists.map((item, i) => Object.assign({}, item, {cardId: "customSmartCard" + i})))) : []
                            delegate: KeyboardButton {
                                id: smartCard
                                required property var modelData
                                required property int index
                                objectName: modelData.cardId
                                Accessible.name: modelData.name + ", " + modelData.count + " songs"
                                onVisualFocusChanged: if (visualFocus) win.revealItem(contentScroll, smartCard)
                                Layout.fillWidth: true
                                Layout.preferredHeight: Math.max(Theme.dp(220), contentItem.implicitHeight + padding * 2)
                                padding: Theme.gap(20)
                                onClicked: modelData.rules !== undefined ? win.openCollection("Smart playlists", {kind: "customSmart", id: modelData.id, name: modelData.name}) : win.openSmart(modelData.id, modelData.name)
                                IconButton {
                                    id: smartMore
                                    anchors.right: parent.right; anchors.top: parent.top; anchors.margins: Theme.gap(8)
                                    symbol: "more"; label: "Smart playlist options"
                                    onClicked: { savedSmartMenu.details = smartCard.modelData; savedSmartMenu.parent = smartMore; savedSmartMenu.popup(); }
                                }
                                background: Rectangle { radius: Theme.dp(12); color: smartCard.hovered ? Theme.hover : Theme.surface; border.width: smartCard.visualFocus ? 2 : 1; border.color: smartCard.visualFocus ? Theme.accent : Theme.border }
                                contentItem: ColumnLayout {
                                    spacing: Theme.gap(14)
                                    Icon { name: smartCard.modelData.icon; color: Theme.accent; Layout.preferredWidth: Theme.dp(32); Layout.preferredHeight: Theme.dp(32) }
                                    Text { text: smartCard.modelData.name; color: Theme.text; font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(win.narrowLayout ? 14 : 18); font.weight: Font.DemiBold; Layout.fillWidth: true; wrapMode: Text.WordWrap }
                                    Text { text: smartCard.modelData.description; color: Theme.muted; font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(11); Layout.fillWidth: true; wrapMode: Text.WordWrap }
                                    Item { Layout.fillHeight: true }
                                    Text { text: smartCard.modelData.count + (smartCard.modelData.count === 1 ? " song" : " songs") + " · " + smartCard.modelData.playCount + (smartCard.modelData.playCount === 1 ? " play" : " plays"); Layout.fillWidth: true; wrapMode: Text.WordWrap; color: Theme.accent; font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(12)}
                                }
                            }
                        }
                    }
                }

                FolderBrowserPane {
                    id: folderBrowserPane
                    objectName: "folderBrowserPane"
                    visible: win.activePage === "Folders"
                    Layout.fillWidth: true
                    controller: win
                    details: win.folderData
                    onFolderRequested: function(folder) { win.openFolder(folder); }
                }

                // Full collection pages.
                RowLayout {
                    id: groupSorting
                    objectName: "groupSortingToolbar"
                    visible: win.browsingCollections
                    Layout.fillWidth: true
                    spacing: Theme.gap(8)
                    Text {
                        text: win.visibleGroups.count + (win.activePage === "Playlists" ? (win.visibleGroups.count === 1 ? " playlist" : " playlists") : win.activePage === "Genres"
                            ? win.visibleGroups.count === 1 ? " genre" : " genres"
                            : win.activePage === "Artists"
                            ? win.visibleGroups.count === 1 ? " artist" : " artists"
                            : win.visibleGroups.count === 1 ? " album" : " albums")
                        color: Theme.muted
                        font: Theme.controlFont
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                    }
                    KeyboardButton {
                        id: groupSortButton
                        objectName: "groupSortButton"
                        font: Theme.controlFont
                        implicitWidth: contentItem.implicitWidth + padding * 2
                        implicitHeight: Math.max(Theme.controlHeight(36), contentItem.implicitHeight + padding * 2)
                        padding: Theme.gap(10)
                        hoverEnabled: true
                        onClicked: groupSortMenu.popup()
                        Accessible.name: "Sort by " + win.groupSortLabel
                        background: Rectangle { radius: Theme.dp(6); color: groupSortButton.hovered ? Theme.hover : Theme.surface; border.width: groupSortButton.visualFocus ? 2 : 1; border.color: groupSortButton.visualFocus ? Theme.accent : Theme.border }
                        contentItem: RowLayout {
                            spacing: Theme.gap(8)
                            Icon { name: "sort"; color: Theme.secondary; Layout.preferredWidth: Theme.dp(17); Layout.preferredHeight: Theme.dp(17) }
                            Text { text: win.groupSortLabel; color: Theme.text; font: Theme.controlFont }
                            Icon { name: "chevron"; color: Theme.secondary; Layout.preferredWidth: Theme.dp(12); Layout.preferredHeight: Theme.dp(12) }
                        }
                        Menu {
                            id: groupSortMenu
                            objectName: "groupSortMenu"
                            font: Theme.controlFont
                            palette.window: Theme.raised
                            palette.windowText: Theme.text
                            palette.highlight: Theme.accent
                            palette.highlightedText: Theme.onAccent
                            palette.text: Theme.text
                            Repeater {
                                model: win.groupSortOptions
                                delegate: MenuItem {
                                    required property var modelData
                                    objectName: "groupSortOption_" + modelData.key
                                    text: modelData.label
                                    checkable: true
                                    checked: win.groupSortKey === modelData.key
                                    onTriggered: win.setGroupSort(modelData.key)
                                }
                            }
                            MenuSeparator {}
                            MenuItem {
                                objectName: "groupSortAscending"
                                text: "Ascending"
                                checkable: true
                                checked: !win.groupSortDescending
                                onTriggered: win.setGroupSortDescending(false)
                            }
                            MenuItem {
                                objectName: "groupSortDescending"
                                text: "Descending"
                                checkable: true
                                checked: win.groupSortDescending
                                onTriggered: win.setGroupSortDescending(true)
                            }
                        }
                    }
                    IconButton {
                        objectName: "groupSortDirectionButton"
                        symbol: win.groupSortDescending ? "sortDescending" : "sortAscending"
                        label: win.groupSortDescending ? "Descending. Click for ascending." : "Ascending. Click for descending."
                        onClicked: win.setGroupSortDescending(!win.groupSortDescending)
                    }
                    IconButton {
                        id: artworkSizeButton
                        objectName: "artworkSizeButton"
                        visible: !win.collectionListView
                        symbol: "album"; label: "Adjust artwork size"
                        onClicked: artworkSizing.open()
                        Popup {
                            id: artworkSizing
                            width: Theme.dp(260)
                            height: artworkSizingContent.implicitHeight + padding * 2
                            x: Math.min(0, parent.width - width); y: parent.height
                            padding: Theme.gap(16); margins: Theme.gap(8)
                            background: Rectangle { color: Theme.surface; radius: Theme.dp(8); border.color: Theme.border }
                            contentItem: ColumnLayout {
                                id: artworkSizingContent
                                Label { text: "Artwork size · " + win.artworkSize; color: Theme.text; font: Theme.controlFont }
                                Slider {
                                    objectName: "artworkSizeSlider"
                                    Layout.fillWidth: true
                                    from: 150; to: 320; stepSize: 10; snapMode: Slider.SnapAlways; value: win.artworkSize
                                    Accessible.name: "Album and artist artwork size"
                                    onMoved: {
                                        const first = Math.max(0, groupGrid.indexAt(1, groupGrid.contentY + 1));
                                        win.artworkSize = Math.round(value);
                                        Qt.callLater(function() { groupGrid.positionViewAtIndex(first, GridView.Beginning); });
                                    }
                                }
                            }
                        }
                    }
                    IconButton {
                        objectName: "collectionViewToggle"
                        visible: win.activePage === "Albums" || win.activePage === "Artists"
                        symbol: win.collectionListView ? "grid" : "list"
                        label: win.collectionListView ? "Switch to artwork grid" : "Switch to list view"
                        onClicked: {
                            const index = Math.max(0, groupGrid.indexAt(1, groupGrid.contentY + 1));
                            const mode = win.collectionListView ? "grid" : "list";
                            if (win.activePage === "Artists") win.artistViewStyle = mode; else win.albumViewStyle = mode;
                            Qt.callLater(function() { groupGrid.positionViewAtIndex(index, GridView.Beginning); });
                        }
                    }
                }
                GridView {
                    id: groupGrid
                    objectName: "groupGrid"
                    visible: win.isGroupPage && !win.collectionName && win.visibleGroups.count > 0
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.max(0, contentScroll.height - (pageHeading.visible ? pageHeading.implicitHeight + contentColumn.spacing : 0)
                        - (groupSorting.visible ? groupSorting.implicitHeight + contentColumn.spacing : 0))
                    cellWidth: win.collectionListView ? width : Math.floor(width / Math.max(1, Math.floor(width / Theme.dp(win.artworkSize))))
                    cellHeight: win.collectionListView ? Math.max(Theme.dp(84), Theme.textPixels * 4.8) : Math.ceil(cellWidth + Math.max(Theme.dp(64), Theme.textPixels * 4))
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    flickableDirection: Flickable.VerticalFlick
                    maximumFlickVelocity: 12000
                    flickDeceleration: 1000
                    pixelAligned: false
                    onContentYChanged: if (win.viewPreferencesLoaded && !win.restoringNavigation) viewSaveTimer.restart()
                    LibraryScrollHandler {
                        view: groupGrid
                    }
                    reuseItems: true
                    cacheBuffer: cellHeight
                    ScrollBar.vertical: ScrollBar {
                        policy: ScrollBar.AsNeeded
                    }
                    model: win.restoringNavigation || !visible ? null : win.visibleGroups
                    delegate: Item {
                        id: groupCard
                        property bool pooled: false
                        GridView.onPooled: pooled = true
                        GridView.onReused: pooled = false
                        readonly property var modelData: {
                            const revision = win.visibleGroups.revision;
                            const entry = pooled ? ({}) : win.visibleGroups.get(index);
                            return entry.id ? entry : ({id: "", name: "", subtitle: "", trackCount: 0, artwork: "", artStyle: 0});
                        }
                        required property int index
                        objectName: "groupCard" + index
                        activeFocusOnTab: !pooled
                        onActiveFocusChanged: if (activeFocus) groupGrid.positionViewAtIndex(index, GridView.Contain)
                        Accessible.role: Accessible.Button
                        Accessible.name: (modelData.name || "Collection") + ", " + modelData.trackCount + " songs"
                        Accessible.onPressAction: win.showGroup(groupCard.modelData)
                        Keys.onReturnPressed: win.showGroup(groupCard.modelData)
                        Keys.onEnterPressed: win.showGroup(groupCard.modelData)
                        Keys.onMenuPressed: win.openGroupMenu(groupCard.modelData, win.groupPageKind, groupCard)
                        width: groupGrid.cellWidth
                        height: groupGrid.cellHeight
                        Rectangle { anchors.fill: parent; z: 5; color: "transparent"; visible: groupCard.activeFocus; border.width: 2; border.color: Theme.accent; radius: Theme.dp(7) }
                        Rectangle { anchors.fill: parent; anchors.bottomMargin: 1; visible: win.collectionListView; radius: Theme.dp(7); color: groupMouse.containsMouse ? Theme.hover : Theme.surface }
                        CoverArt {
                            id: groupCover
                            pooled: groupCard.pooled
                            x: win.collectionListView ? Theme.gap(12) : 0
                            y: win.collectionListView ? (parent.height - height) / 2 : 0
                            width: win.collectionListView ? Theme.dp(54) : parent.width - 20
                            height: width
                            albumName: groupCard.modelData.name || ""
                            artwork: groupCard.modelData.artwork
                            artStyle: groupCard.modelData.artStyle
                            radius: win.activePage === "Artists" ? width / 2 : 8
                        }
                        Text {
                            id: groupTitle
                            objectName: "groupTitle" + groupCard.index
                            x: win.collectionListView ? groupCover.x + groupCover.width + Theme.gap(14) : 0
                            y: win.collectionListView ? Theme.gap(12) : groupCover.height + Theme.gap(10)
                            width: win.collectionListView ? parent.width - x - Theme.dp(65) : groupCover.width
                            text: groupCard.modelData.name
                            color: win.textColor
                            font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(13)
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }
                        Text {
                            objectName: "groupDetails" + groupCard.index
                            x: groupTitle.x
                            y: groupTitle.y + groupTitle.implicitHeight + Theme.gap(6)
                            width: groupTitle.width
                            text: (groupCard.modelData.subtitle ? groupCard.modelData.subtitle + " · " : "") + groupCard.modelData.trackCount
                                + (groupCard.modelData.trackCount === 1 ? " song" : " songs")
                                + (win.activePage === "Artists" || win.activePage === "Genres" ? " · " + win.formatCollectionDuration(groupCard.modelData.duration || 0) : "")
                            color: win.secondary
                            font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(11)
                            elide: Text.ElideRight
                        }
                        MouseArea {
                            id: groupMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: function(mouse) {
                                if (mouse.button === Qt.RightButton) {
                                    if (win.activePage === "Playlists") win.openPlaylistMenu(groupCard.modelData, groupCard);
                                    else win.openGroupMenu(groupCard.modelData, win.groupPageKind, groupCard, mouse);
                                } else win.showGroup(groupCard.modelData);
                            }
                        }
                        IconButton {
                            id: groupPlaylistMore
                            objectName: "playlistOptions" + groupCard.index
                            visible: win.activePage === "Playlists"
                            anchors.right: groupCover.right
                            anchors.top: groupCover.top
                            anchors.margins: Theme.gap(8)
                            width: Theme.dp(32)
                            height: Theme.dp(32)
                            padding: Theme.gap(8)
                            symbol: "more"
                            label: "Playlist options"
                            surfaceColor: Theme.surface
                            onClicked: win.openPlaylistMenu(groupCard.modelData, groupPlaylistMore)
                        }
                        IconButton {
                            anchors {
                                right: groupCover.right
                                bottom: groupCover.bottom
                                margins: Theme.gap(10)
                            }
                            width: Theme.dp(40)
                            height: Theme.dp(40)
                            padding: Theme.gap(11)
                            visible: groupMouse.containsMouse || hovered
                            symbol: "play"
                            label: "Play " + groupCard.modelData.name
                            surfaceColor: win.accent
                            glyphColor: Theme.onAccent
                            onClicked: win.playGroup(groupCard.modelData, win.groupPageKind)
                        }
                    }
                }

                ColumnLayout {
                    id: songsSection
                    Layout.fillWidth: true
                    spacing: Theme.gap(win.shortLayout ? 8 : 15)
                    visible: (win.activePage === "Overview" && !win.overviewSummary) || win.activePage === "Songs" || win.activePage === "Favorites" || win.activePage === "Most Played" || win.collectionName.length > 0 || (win.isGroupPage && win.visibleGroups.count === 0)
                    RowLayout {
                        id: songActions
                        Layout.fillWidth: true
                        Text {
                            text: win.activePage === "Overview" ? "Search results" : ""
                            visible: text.length > 0
                            color: win.textColor
                            font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(18)
                            font.weight: Font.DemiBold
                        }
                        Text {
                            text: library.scanning ? library.scanStatus : win.visibleTracks.count + (win.visibleTracks.count === 1 ? " song" : " songs") + (win.collectionKind === "playlist" && win.sortBy === "Order" && !win.searchQuery && !win.narrowLayout && !win.galleryLayout ? " · Drag the handles to reorder" : "")
                            elide: Text.ElideRight
                            Layout.minimumWidth: 0
                            color: Theme.muted
                            font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(11)
                            Layout.fillWidth: true
                        }
                        ActionButton {
                            objectName: "playAllButton"
                            text: "Play all"
                            symbol: "play"
                            implicitHeight: Math.max(Theme.controlHeight(33), contentItem.implicitHeight + Theme.gap(12))
                            enabled: win.visibleTracks.count > 0
                            onClicked: win.playAll(false)
                        }
                        ActionButton {
                            objectName: "showArtistAlbumsButton"
                            visible: win.collectionKind === "artist" && !!win.collectionName
                            text: "Albums"; symbol: "album"; primary: false
                            onClicked: win.artistAlbumView = true
                        }
                        ActionButton {
                            objectName: "editAlbumMetadataButton"
                            visible: win.collectionKind === "album" && !!win.collectionName
                            text: win.narrowLayout ? "Edit tags" : "Edit all metadata"
                            symbol: "edit"
                            primary: false
                            enabled: !library.metadataBusy && win.visibleTracks.count > 0
                            onClicked: batchMetadataEditor.begin(library.tracksForGroup("album", win.collectionId))
                        }
                        IconButton {
                            symbol: "shuffle"
                            label: "Shuffle all"
                            enabled: win.visibleTracks.count > 0
                            onClicked: win.playAll(true)
                        }
                        IconButton {
                            objectName: "libraryLayoutButton"
                            symbol: win.galleryLayout ? "list" : "grid"
                            label: "Library layout"
                            onClicked: layoutMenu.popup()
                            Menu {
                                id: layoutMenu
                                Repeater {
                                    model: ["Automatic", "Compact", "Comfortable", "Gallery"]
                                    delegate: MenuItem {
                                        required property string modelData
                                        text: modelData
                                        checkable: true
                                        checked: Theme.preferences.density === modelData.toLowerCase()
                                        onTriggered: Theme.preferences.density = modelData.toLowerCase()
                                    }
                                }
                            }
                        }
                        CheckBox {
                            visible: win.galleryLayout
                            tristate: true
                            checkState: win.selectedVisibleCount === 0 ? Qt.Unchecked : win.selectedVisibleCount === win.visibleTracks.count ? Qt.Checked : Qt.PartiallyChecked
                            enabled: win.visibleTracks.count > 0
                            Accessible.name: "Select all visible songs"
                            ToolTip.visible: hovered
                            ToolTip.text: Accessible.name
                            onClicked: win.selectVisibleSongs()
                        }
                        IconButton { objectName: "songColumnsButton"; visible: !win.galleryLayout; symbol: "columns"; label: "Choose, resize and reorder song columns"; onClicked: win.openSongColumnSettings() }
                        IconButton {
                            objectName: "pinCollectionButton"
                            visible: !!win.collectionName
                            symbol: "pin"
                            checked: win.isPinned(win.collectionKind, win.collectionId)
                            label: checked ? "Unpin collection" : "Pin collection to sidebar"
                            onClicked: win.togglePin(win.collectionKind, win.collectionId, win.collectionName)
                        }
                        KeyboardButton {
                            id: sortButton
                            readonly property bool iconOnly: win.tightTable || (win.collectionName.length > 0 && win.narrowLayout)
                            ToolTip.visible: iconOnly && (hovered || visualFocus)
                            ToolTip.text: Accessible.name
                            Accessible.name: "Sort by " + label(win.sortBy)
                            function label(key) { return key === "Added" ? "Recently added" : key === "Plays" ? "Most played" : key === "Rare" ? "Least played" : key; }
                            implicitHeight: Theme.dp(32)
                            implicitWidth: iconOnly ? Theme.dp(36) : Math.max(Theme.dp(124), contentItem.implicitWidth + horizontalPadding * 2)
                            hoverEnabled: true
                            onClicked: sortMenu.popup()
                            background: Rectangle {
                                radius: Theme.dp(6)
                                color: sortButton.hovered ? Theme.hover : "transparent"
                                border.color: sortButton.visualFocus ? Theme.accent : "transparent"
                            }
                            contentItem: RowLayout {
                                spacing: Theme.gap(7)
                                Icon {
                                    name: "sort"
                                    color: Theme.muted
                                    Layout.preferredWidth: Theme.dp(16)
                                    Layout.preferredHeight: Theme.dp(16)
                                }
                                Text {
                                    visible: !sortButton.iconOnly
                                    text: sortButton.label(win.sortBy)
                                    color: Theme.secondary
                                    font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(11)
                                }
                                Icon {
                                    visible: !sortButton.iconOnly
                                    name: "chevron"
                                    color: Theme.muted
                                    Layout.preferredWidth: Theme.dp(12)
                                    Layout.preferredHeight: Theme.dp(12)
                                }
                            }
                            Menu {
                                id: sortMenu
                                palette.window: Theme.raised
                                palette.windowText: Theme.text
                                palette.highlight: Theme.accent
                                palette.highlightedText: Theme.onAccent
                                palette.text: Theme.text
                                Repeater {
                                    model: [win.collectionKind === "playlist" ? "Order" : "Track", "Title", "Artist", "Album", "Added", "Plays", "Rare"]
                                    delegate: MenuItem {
                                        required property string modelData
                                        text: sortButton.label(modelData)
                                        checkable: true
                                        checked: win.sortBy === modelData
                                        onTriggered: win.sortBy = modelData
                                    }
                                }
                            }
                        }
                    }
                    Item {
                        id: songColumns
                        visible: !win.galleryLayout
                        Layout.fillWidth: true
                        Layout.leftMargin: win.songEdge
                        Layout.rightMargin: win.songEdge
                        implicitHeight: songHeader.implicitHeight
                        clip: true
                        RowLayout {
                        id: songHeader
                        x: -songList.contentX
                        width: win.songTableWidth - 2 * win.songEdge
                        spacing: win.songCellGap
                        CheckBox {
                            objectName: "selectAllSongs"
                            Layout.preferredWidth: Theme.dp(24)
                            Layout.preferredHeight: Theme.dp(30)
                            padding: 0
                            tristate: true
                            checkState: win.selectedVisibleCount === 0 ? Qt.Unchecked : win.selectedVisibleCount === win.visibleTracks.count ? Qt.Checked : Qt.PartiallyChecked
                            nextCheckState: function() { return win.selectedVisibleCount === win.visibleTracks.count ? Qt.Unchecked : Qt.Checked; }
                            enabled: win.visibleTracks.count > 0
                            Accessible.name: "Select all visible songs"
                            onClicked: win.selectVisibleSongs()
                            ToolTip.visible: hovered
                            ToolTip.text: "Select all visible songs"
                        }
                        Text {
                            text: "#"
                            color: Theme.muted
                            font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(10)
                            Layout.preferredWidth: Theme.dp(24)
                        }
                        Text {
                            text: "TITLE"
                            Layout.leftMargin: win.songCoverSize + win.songCellGap
                            color: Theme.muted
                            font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(9)
                            font.letterSpacing: 1.3
                            Layout.fillWidth: true
                        }
                        Repeater {
                            model: win.visibleSongColumns
                            delegate: Item {
                                id: headerColumn
                                required property var modelData
                                Layout.preferredWidth: win.songColumnWidth(modelData)
                                Layout.preferredHeight: Theme.controlHeight(30)
                                Text {
                                    anchors.fill: parent; anchors.rightMargin: Theme.gap(8)
                                    verticalAlignment: Text.AlignVCenter
                                    horizontalAlignment: headerColumn.modelData.key === "duration" ? Text.AlignRight : Text.AlignLeft
                                    text: headerColumn.modelData.key === "duration" ? "TIME" : headerColumn.modelData.key.toUpperCase()
                                    color: Theme.muted; font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(9)
                                    elide: Text.ElideRight
                                }
                                Rectangle { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; width: 1; height: parent.height * 0.6; color: resizeHandle.containsMouse || resizeHandle.pressed ? Theme.accent : Theme.border }
                                MouseArea {
                                    id: resizeHandle
                                    objectName: "columnResize_" + headerColumn.modelData.key
                                    anchors.right: parent.right; anchors.top: parent.top; anchors.bottom: parent.bottom
                                    width: Theme.dp(10); hoverEnabled: true; cursorShape: Qt.SplitHCursor
                                    property real startX: 0
                                    property real startWidth: 0
                                    onPressed: function(mouse) { startX = mapToItem(win.contentItem, mouse.x, mouse.y).x; startWidth = headerColumn.width / Theme.unitScale; win.pendingColumnWidth = startWidth; win.resizingColumn = headerColumn.modelData.key; }
                                    onPositionChanged: function(mouse) { if (pressed) win.pendingColumnWidth = Math.max(50, Math.min(500, startWidth + (mapToItem(win.contentItem, mouse.x, mouse.y).x - startX) / Theme.unitScale)); }
                                    onReleased: win.commitColumnWidth(headerColumn.modelData.key, win.pendingColumnWidth)
                                    onCanceled: win.resizingColumn = ""
                                }
                            }
                        }
                        Text {
                            text: "PLAYS"
                            visible: win.showPlayCount
                            color: Theme.muted
                            font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(9)
                            font.letterSpacing: 1.3
                            Layout.preferredWidth: win.playCountWidth
                        }
                        Item {
                            Layout.preferredWidth: win.songActionSize
                        }
                        Item {
                            Layout.preferredWidth: win.songActionSize
                        }
                        }
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: Theme.dp(1)
                        color: Theme.border
                        visible: !win.galleryLayout
                    }
                    SongGallery {
                        id: songGallery
                        objectName: "songGallery"
                        controller: win
                        tracks: win.visibleTracks
                        visible: win.galleryLayout && win.visibleTracks.count > 0
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.max(0, contentScroll.height - (pageHeading.visible ? pageHeading.implicitHeight + contentColumn.spacing : 0)
                            - (folderBrowserPane.visible ? folderBrowserPane.implicitHeight + contentColumn.spacing : 0) - songActions.implicitHeight - songsSection.spacing)
                    }
                    ListView {
                        id: songList
                        visible: !win.galleryLayout
                        objectName: "songList"
                        Layout.fillWidth: true
                        Layout.preferredHeight: win.visibleTracks.count === 0 ? 0 : Math.max(0, contentScroll.height - (pageHeading.visible ? pageHeading.implicitHeight + contentColumn.spacing : 0) - (folderBrowserPane.visible ? folderBrowserPane.implicitHeight + contentColumn.spacing : 0) - songActions.implicitHeight - songColumns.implicitHeight - 1 - songsSection.spacing * 3)
                        // Model updates can reorder smart playlists during playback.
                        // Only explicit keyboard navigation should follow a row.
                        currentIndex: -1
                        highlightFollowsCurrentItem: false
                        interactive: songsSection.visible
                        flickableDirection: Flickable.AutoFlickIfNeeded
                        contentWidth: win.songTableWidth
                        maximumFlickVelocity: 12000
                        flickDeceleration: 1000
                        pixelAligned: false
                        onContentYChanged: if (win.viewPreferencesLoaded && !win.restoringNavigation) viewSaveTimer.restart()
                        LibraryScrollHandler {
                            view: songList
                        }
                        reuseItems: true
                        clip: true
                        model: win.restoringNavigation || !visible ? null : win.visibleTracks
                        boundsBehavior: Flickable.StopAtBounds
                        ScrollBar.vertical: ScrollBar {
                            policy: songList.interactive ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
                        }
                        ScrollBar.horizontal: ScrollBar { policy: songList.contentWidth > songList.width ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff }
                        delegate: Rectangle {
                            id: songRow
                            readonly property var track: {
                                const revision = win.visibleTracks.revision;
                                const entry = win.visibleTracks.get(index);
                                return entry.fileUrl ? entry : ({fileUrl: "", title: "", artist: "", album: "", artwork: "", artStyle: 0,
                                    favorite: false, playCount: 0, duration: 0, trackNumber: -1, discNumber: -1});
                            }
                            required property int index
                            objectName: "songRow" + index
                            activeFocusOnTab: true
                            onActiveFocusChanged: if (activeFocus) songList.positionViewAtIndex(index, ListView.Contain)
                            Accessible.role: Accessible.ListItem
                            Accessible.name: (track.title || "Unavailable track") + ", " + (track.artist || "Unknown artist")
                            Accessible.description: (track.album || "") + ", " + win.formatTime(track.duration || 0)
                            Accessible.onPressAction: win.playTrack(songRow.track, win.visibleTracks.entries())
                            Keys.onMenuPressed: win.openTrackMenu(songRow.track, rowMoreButton)
                            Keys.onReturnPressed: win.playTrack(songRow.track, win.visibleTracks.entries())
                            Keys.onEnterPressed: win.playTrack(songRow.track, win.visibleTracks.entries())
                            function focusNeighbor(offset) {
                                const target = Math.max(0, Math.min(songList.count - 1, index + offset));
                                songList.currentIndex = target; songList.positionViewAtIndex(target, ListView.Contain); songList.forceLayout();
                                const item = songList.itemAtIndex(target); if (item) item.forceActiveFocus(Qt.TabFocusReason);
                            }
                            Keys.onUpPressed: focusNeighbor(-1)
                            Keys.onDownPressed: focusNeighbor(1)
                            width: songList.contentWidth
                            height: Theme.rowHeight(65)
                            radius: Theme.dp(6)
                            border.width: activeFocus ? 2 : 0
                            border.color: Theme.accent
                            readonly property bool current: win.currentUrl === track.fileUrl
                            readonly property bool reorderable: win.collectionKind === "playlist" && win.sortBy === "Order" && !win.searchQuery
                            color: playlistDrop.containsDrag || win.selectedUrls.indexOf(track.fileUrl) >= 0 ? Theme.selected : current ? Theme.playing : rowMouse.containsMouse ? Theme.hover : "transparent"
                            Rectangle {
                                objectName: "playingIndicator" + songRow.index
                                visible: songRow.current
                                anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                                width: Theme.dp(3); radius: Theme.dp(2); color: Theme.accent
                            }
                            DropArea {
                                id: playlistDrop
                                objectName: "playlistDrop" + songRow.index
                                anchors.fill: parent
                                enabled: songRow.reorderable
                                keys: ["playlist:" + win.collectionId]
                                onDropped: function(drop) {
                                    const after = drop.y >= height / 2;
                                    const next = after && songRow.index + 1 < win.visibleTracks.count ? win.visibleTracks.get(songRow.index + 1).fileUrl : "";
                                    win.movePlaylistSong(drop.source.entryId, after ? next : songRow.track.fileUrl);
                                    drop.acceptProposedAction();
                                }
                            }
                            Rectangle { visible: playlistDrop.containsDrag; width: parent.width; height: Theme.dp(2); y: playlistDrop.drag.y < parent.height / 2 ? 0 : parent.height - 2; color: win.accent }
                            MouseArea {
                                id: rowMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                                onClicked: function (mouse) {
                                    if (mouse.button === Qt.MiddleButton)
                                        win.enqueueTrack(songRow.track, false);
                                    else if (mouse.button === Qt.RightButton)
                                        win.openTrackMenu(songRow.track, rowMoreButton);
                                    else if (mouse.modifiers & Qt.ControlModifier)
                                        win.toggleSelection(songRow.track.fileUrl);
                                    else
                                        win.playTrack(songRow.track, win.visibleTracks.entries());
                                }
                            }
                            RowLayout {
                                anchors {
                                    fill: parent
                                    leftMargin: win.songEdge
                                    rightMargin: win.songEdge
                                }
                                spacing: win.songCellGap
                                CheckBox {
                                    objectName: "selectSong" + songRow.index
                                    Layout.preferredWidth: Theme.dp(24)
                                    Layout.preferredHeight: Theme.dp(30)
                                    padding: 0
                                    checked: win.selectedUrls.indexOf(songRow.track.fileUrl) >= 0
                                    Accessible.name: "Select " + songRow.track.title
                                    onClicked: win.toggleSelection(songRow.track.fileUrl)
                                }
                                ReorderHandle {
                                    objectName: "playlistDrag" + songRow.index
                                    visible: songRow.reorderable
                                    Layout.preferredWidth: Theme.dp(24)
                                    Layout.preferredHeight: Theme.dp(30)
                                    entryId: songRow.track.fileUrl
                                    dragGroup: "playlist:" + win.collectionId
                                    delegateItem: songRow
                                    title: songRow.track.title
                                    view: songList
                                    onStep: function(direction) {
                                        const target = direction < 0 ? songRow.index - 1 : songRow.index + 2;
                                        if (target < 0) return;
                                        win.movePlaylistSong(entryId, target >= win.visibleTracks.count ? "" : win.visibleTracks.get(target).fileUrl);
                                    }
                                }
                                Item {
                                    visible: !songRow.reorderable
                                    MouseArea {
                                        anchors.fill: parent
                                        enabled: songRow.current
                                        acceptedButtons: Qt.LeftButton
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: win.togglePlayback()
                                    }
                                    Layout.preferredWidth: Theme.dp(24)
                                    Layout.preferredHeight: Theme.dp(22)
                                    Text {
                                        anchors.centerIn: parent
                                        text: win.collectionName && win.collectionKind === "album" && songRow.track.trackNumber >= 0 ? (songRow.track.discNumber > 1 ? songRow.track.discNumber + "." : "") + songRow.track.trackNumber : songRow.index + 1
                                        color: Theme.muted
                                        font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(11)
                                        visible: !songRow.current && !rowMouse.containsMouse
                                    }
                                    Icon {
                                        anchors.centerIn: parent
                                        name: songRow.current && win.isPlaying ? "pause" : "play"
                                        color: songRow.current ? win.accent : Theme.text
                                        width: Theme.dp(15)
                                        height: Theme.dp(15)
                                        visible: songRow.current || rowMouse.containsMouse
                                    }
                                }
                                CoverArt {
                                    Layout.preferredWidth: win.songCoverSize
                                    Layout.preferredHeight: win.songCoverSize
                                    radius: Theme.dp(5)
                                    albumName: Theme.coverName(songRow.track)
                                    artwork: songRow.track.artwork
                                    artStyle: songRow.track.artStyle
                                    MixProgress { objectName: "songProgress" + songRow.index; controller: win; track: songRow.track }
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: win.songTitleMinimumWidth
                                    spacing: Theme.gap(5)
                                    Text {
                                        objectName: "songTitleLabel" + songRow.index
                                        text: songRow.track.title
                                        HoverHandler { id: songTitleHover }
                                        ToolTip.visible: truncated && songTitleHover.hovered
                                        ToolTip.delay: 500
                                        ToolTip.text: text
                                        color: songRow.current ? win.accent : Theme.text
                                        font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(12)
                                        font.weight: Font.Medium
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }
                                    ArtistLinks {
                                        objectName: "songArtistLabel" + songRow.index
                                        track: songRow.track
                                        onArtistChosen: function(credit) { win.openArtistCredit(credit); }
                                        Layout.fillWidth: true
                                    }
                                }
                                Repeater {
                                    model: win.visibleSongColumns
                                    delegate: Text {
                                        required property var modelData
                                        objectName: "songColumn_" + modelData.key + "_" + songRow.index
                                        text: win.songColumnValue(songRow.track, modelData.key)
                                        color: Theme.muted; font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(10)
                                        Layout.preferredWidth: win.songColumnWidth(modelData)
                                        horizontalAlignment: modelData.key === "duration" ? Text.AlignRight : Text.AlignLeft
                                        rightPadding: Theme.gap(8)
                                        elide: Text.ElideRight
                                    }
                                }
                                Text {
                                    objectName: "songPlayCountLabel" + songRow.index
                                    text: songRow.track.playCount
                                    visible: win.showPlayCount
                                    elide: Text.ElideRight
                                    color: Theme.muted
                                    font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(9)
                                    Layout.preferredWidth: win.playCountWidth
                                }
                                IconButton {
                                    objectName: "favorite" + songRow.index
                                    symbol: "heart"
                                    label: songRow.track.favorite ? "Remove from favorites" : "Add to favorites"
                                    glyphColor: songRow.track.favorite ? "#ef4444" : Theme.muted
                                    filled: songRow.track.favorite
                                    Layout.preferredWidth: win.songActionSize
                                    Layout.preferredHeight: Theme.dp(30)
                                    padding: Theme.gap(8)
                                    onClicked: library.toggleFavorite(songRow.track.fileUrl)
                                }
                                IconButton {
                                    id: rowMoreButton
                                    objectName: "songOptions" + songRow.index
                                    symbol: "more"
                                    label: "Song options"
                                    Layout.preferredWidth: win.songActionSize
                                    Layout.preferredHeight: Theme.dp(30)
                                    padding: Theme.gap(7)
                                    onClicked: win.openTrackMenu(songRow.track, rowMoreButton)
                                }
                            }
                        }
                    }
                    ColumnLayout {
                        visible: win.visibleTracks.count === 0
                        Layout.fillWidth: true
                        Layout.topMargin: Theme.gap(12)
                        Layout.bottomMargin: Theme.gap(23)
                        spacing: Theme.gap(9)
                        ActionButton {
                            visible: win.activeFilterCount > 0 && !library.scanning
                            objectName: "clearEmptyFilters"
                            text: "Clear filters"; symbol: "close"
                            Layout.alignment: Qt.AlignHCenter
                            onClicked: win.songFilters = ({})
                        }
                        Icon {
                            visible: win.activeFilterCount === 0
                            name: win.searchQuery ? "search" : win.activePage === "Favorites" ? "heart" : "music"
                            color: Theme.muted
                            Layout.preferredWidth: Theme.dp(29)
                            Layout.preferredHeight: Theme.dp(29)
                            Layout.alignment: Qt.AlignHCenter
                        }
                        Text {
                            text: library.scanning ? library.scanStatus : win.activeFilterCount ? "No songs match your filters" : win.searchQuery ? "No matching music" : win.activePage === "Most Played" ? "No played songs yet" : win.activePage === "Playlists" ? (win.collectionName ? "This playlist is empty" : "No playlists") : win.activePage === "Favorites" ? "No favorites" : win.activePage === "Genres" && !win.collectionName ? "No genres" : "No songs"
                            color: Theme.secondary
                            font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(13)
                            font.weight: Font.Medium
                            Layout.alignment: Qt.AlignHCenter
                        }
                        Text {
                            visible: !win.activeFilterCount
                            text: win.searchQuery ? "Try another song, artist, album, or genre." : win.activePage === "Most Played" ? "Play at least 50% of a song to add a listen." : win.activePage === "Playlists" ? "Use a song's three-dot menu to add it to a playlist." : win.activePage === "Favorites" ? "Tap the heart beside a song to keep it here." : "Add audio files or a music folder."
                            color: Theme.muted
                            font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(11)
                            Layout.alignment: Qt.AlignHCenter
                        }
                    }
                }

            }
        }
    Loader {
        id: searchResultsLoader
        objectName: "searchResultsLoader"
        anchors.fill: contentScroll
        active: win.searching
        visible: active
        sourceComponent: SearchResultsPane { objectName: "searchResultsPane"; controller: win }
    }
    Loader {
        id: artistAlbumsLoader
        objectName: "artistAlbumsLoader"
        anchors.fill: contentScroll
        active: win.collectionKind === "artist" && !!win.collectionName && win.artistAlbumView && !win.restoringNavigation
        visible: active && !win.searching
        onLoaded: if (win.pendingArtistOffset >= 0) {
            item.restoreScroll(win.pendingArtistOffset); win.pendingArtistOffset = -1;
        }
        sourceComponent: ArtistAlbumsPane { objectName: "artistAlbumsPane"; controller: win }
    }
    }

    Loader {
        id: nowPlayingLoader
        objectName: "nowPlayingLoader"
        z: 2
        opacity: win.nowPlayingOpen ? 1 : 0
        active: win.nowPlayingOpen || opacity > 0
        visible: active && !win.focusListening
        enabled: win.nowPlayingOpen && !win.focusListening
        Behavior on opacity {
            enabled: win.uiActive && !Theme.preferences.reduceEffects
            NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
        }
        transform: Translate { y: win.fullscreenNowPlaying ? 0 : (1 - nowPlayingLoader.opacity) * Theme.dp(14) }
        anchors {
            left: win.fullscreenNowPlaying ? parent.left : sidebar.right
            right: parent.right
            top: parent.top
            bottom: parent.bottom
        }
        sourceComponent: NowPlayingPane {
        id: nowPlayingPane
        objectName: "nowPlayingPane"
        anchors.fill: parent
        waveform: player.waveformEnabled ? player.waveform : null
        tools: player.tools
        onMixRequested: win.openMixControls()
        remaining: win.showRemaining
        onTimeRequested: win.showRemaining = !win.showRemaining
        onFocusRequested: win.focusListening = true
        fullscreen: win.fullscreenNowPlaying
        queueOpen: win.queueOpen
        onShareSongRequested: if (win.currentTrack) sharing.prepareSong(win.currentTrack)
        onShareScreenshotRequested: win.shareNowPlayingScreenshot()
        onFullscreenRequested: win.toggleFullscreenNowPlaying()
        track: win.currentTrack
        playing: win.isPlaying
        shuffled: win.shuffleEnabled
        repeatMode: win.repeatMode
        position: win.uiActive ? player.position : 0
        duration: player.duration
        volume: library.volume
        muted: win.muted
        seekable: player.seekable
        onCloseRequested: win.goBack()
        onArtistRequested: function(credit) { win.openArtistCredit(credit); }
        onAlbumRequested: win.openAlbum(win.currentTrack)
        onPlayPauseRequested: win.togglePlayback()
        onPreviousRequested: win.previousTrack()
        onNextRequested: win.nextTrack(false)
        onShuffleRequested: win.shuffleEnabled = !win.shuffleEnabled
        onRepeatRequested: win.repeatMode = (win.repeatMode + 1) % 3
        onFavoriteRequested: if (win.currentTrack)
            library.toggleFavorite(win.currentUrl)
        onSeekRequested: function (position) {
            win.seekPlayback(position);
        }
        onVolumeRequested: function (volume) {
            library.volume = volume;
            win.muted = false;
        }
        onMuteRequested: win.muted = !win.muted
        onQueueRequested: win.queueOpen = !win.queueOpen
        onLyricsRequested: win.openLyrics(win.currentTrack)
        onBookmarksRequested: win.openTrackBookmarks(win.currentTrack)
        onMenuRequested: function (anchor) {
            win.openTrackMenu(win.currentTrack, anchor);
        }
    }
    }

    Rectangle {
        id: selectionBar
        objectName: "selectionBar"
        visible: win.selectedCount > 0 && !win.nowPlayingOpen
        enabled: !win.nowPlayingOpen
        z: 2
        anchors { left: sidebar.right; right: parent.right; bottom: playerBar.top }
        height: selectionActions.implicitHeight + Theme.gap(16)
        color: Theme.selected
        border.color: Theme.border
        RowLayout {
            id: selectionActions
            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: Theme.gap(18) }
            spacing: Theme.gap(8)
            IconButton { objectName: "clearSongSelection"; symbol: "close"; label: "Clear selection"; onClicked: win.selectedUrls = [] }
            Text { text: win.selectedCount + " selected"; color: Theme.text; font: Theme.controlFont; Layout.fillWidth: true; elide: Text.ElideRight }
            IconButton { objectName: "playSelectedSongs"; symbol: "play"; label: "Play selected songs"; visible: !win.narrowLayout; onClicked: win.handleBatchAction("play", win.selectedSongs()) }
            IconButton { objectName: "queueSelectedSongs"; symbol: "queue"; label: "Add selected songs to queue"; onClicked: win.handleBatchAction("queue", win.selectedSongs()) }
            ActionButton {
                objectName: "editSelectedMetadataButton"; text: win.narrowLayout ? "Edit tags" : "Edit metadata"; symbol: "edit"; primary: false
                enabled: !library.metadataBusy
                onClicked: win.handleBatchAction("metadata", win.selectedSongs())
            }
            IconButton {
                objectName: "selectedSongsOptions"; symbol: "more"; label: "Selected song actions"
                onClicked: selectedActions.popup()
                Menu {
                    id: selectedActions
                    font: Theme.controlFont
                    palette.window: Theme.raised; palette.windowText: Theme.text; palette.text: Theme.text; palette.highlight: Theme.accent
                    MenuItem { text: "Play selected"; onTriggered: win.handleBatchAction("play", win.selectedSongs()) }
                    MenuItem { text: "Play next"; onTriggered: win.handleBatchAction("next", win.selectedSongs()) }
                    MenuItem { text: "Custom tags…"; onTriggered: win.openWorkspace("Custom tags", "", null, win.selectedUrls) }
                    MenuItem { text: "Add to queue"; onTriggered: win.handleBatchAction("queue", win.selectedSongs()) }
                    MenuItem { text: "Add to playlist…"; onTriggered: win.handleBatchAction("playlist", win.selectedSongs()) }
                    MenuItem { text: "Add to favorites"; onTriggered: win.handleBatchAction("favorite", win.selectedSongs()) }
                    MenuItem { text: "Remove from favorites"; onTriggered: win.handleBatchAction("unfavorite", win.selectedSongs()) }
                    MenuItem { text: "Remove from this playlist"; visible: win.collectionKind === "playlist"; height: visible ? implicitHeight : 0; onTriggered: win.handleBatchAction("removePlaylist", win.selectedSongs()) }
                    MenuSeparator {}
                    MenuItem { objectName: "deleteSelectedSongs"; text: "Delete selected songs…"; onTriggered: win.handleBatchAction("trash", win.selectedSongs()) }
                }
            }
        }
    }
    Loader {
        id: focusPlayer
        active: win.focusListening
        z: 5
        anchors.fill: parent
        sourceComponent: FocusPlayer { controller: win; objectName: "focusPlayer" }
    }
    // Opening Now Playing hides the footer on the first click. Keep the
    // original cover hit area alive only during the double-click interval.
    Timer { id: coverClickTimeout; interval: Qt.styleHints.mouseDoubleClickInterval }
    MouseArea {
        id: secondCoverClick
        z: 6
        visible: coverClickTimeout.running && win.nowPlayingOpen
        onClicked: { coverClickTimeout.stop(); win.toggleFullscreenNowPlaying(); }
    }
    PlayerBar {
        id: playerBar
        onCoverOpened: button => {
            const point = button.mapToItem(win.contentItem, 0, 0);
            secondCoverClick.x = point.x; secondCoverClick.y = point.y;
            secondCoverClick.width = button.width; secondCoverClick.height = button.height;
            coverClickTimeout.restart();
        }
        objectName: "playerBar"
        enabled: !win.nowPlayingOpen
        visible: !win.nowPlayingOpen
        opacity: win.nowPlayingOpen ? 0 : 1
        Behavior on opacity {
            enabled: win.uiActive && !Theme.preferences.reduceEffects
            NumberAnimation { duration: 125; easing.type: Easing.OutCubic }
        }
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        controller: win
        onTransitionsRequested: playbackOptions.visible ? playbackOptions.close() : playbackOptions.open()
        onSleepRequested: sleepPopup.visible ? sleepPopup.close() : sleepPopup.open()
    }

    // Keep the view model alive across edits. Replacing a JavaScript array as
    // the ListView model resets its delegates, focus, and browsing position.
    ListModel {
        id: queueEntries
        objectName: "queueEntries"
        function synchronize(entries) {
            const current = entries.findIndex(entry => entry.id === win.currentQueueId);
            const sections = new Map(entries.map((entry, index) => [entry.id, index === current ? "Now playing" : index < current ? "Previously played" : "Up next"]));
            if (win.queueSearch.trim()) {
                const matching = new Set(library.queueSearchUrls(win.queueSearch, entries.map(entry => entry.fileUrl)));
                entries = entries.filter(entry => matching.has(entry.fileUrl));
            }
            const wanted = new Set(entries.map(entry => entry.id));
            for (let last = count - 1; last >= 0;) {
                if (wanted.has(get(last).entryId)) { --last; continue; }
                let first = last;
                while (first > 0 && !wanted.has(get(first - 1).entryId)) --first;
                remove(first, last - first + 1);
                last = first - 1;
            }
            for (let row = 0; row < entries.length; ++row) {
                const entry = entries[row];
                if (row >= count || get(row).entryId !== entry.id) {
                    let existing = row + 1;
                    while (existing < count && get(existing).entryId !== entry.id) ++existing;
                    if (existing < count) move(existing, row, 1);
                    else insert(row, {entryId: entry.id, fileUrl: entry.fileUrl, queueSection: sections.get(entry.id)});
                }
                if (get(row).fileUrl !== entry.fileUrl) setProperty(row, "fileUrl", entry.fileUrl);
                if (get(row).queueSection !== sections.get(entry.id)) setProperty(row, "queueSection", sections.get(entry.id));
            }
        }
        function indexOfEntry(id) {
            for (let i = 0; i < count; ++i) if (get(i).entryId === id) return i;
            return -1;
        }
    }
    Popup {
        id: queuePopup
        Shortcut {
            sequence: Theme.preferences.shortcuts.palette
            enabled: win.queueOpen && !Theme.preferences.capturingShortcut
            onActivated: win.openCommands()
        }
        objectName: "queuePopup"
        modal: true
        dim: false
        focus: true
        readonly property real headerBottom: win.queueOpen && win.nowPlayingOpen && nowPlayingLoader.item
            ? nowPlayingLoader.item.queueButtonItem.mapToItem(win.contentItem, 0, nowPlayingLoader.item.queueButtonItem.height).y : 0
        x: win.width - width - Theme.gap(12)
        y: headerBottom ? headerBottom + Theme.gap(10) : win.height - win.playerBarExtent - height - Theme.gap(12)
        width: Math.min(Theme.dp(480), win.width - Theme.gap(24))
        height: Math.max(0, Math.min(Theme.dp(520), win.height - win.playerBarExtent - (headerBottom ? headerBottom : 0) - Theme.gap(24)))
        visible: win.queueOpen
        onOpened: { queueSearchField.clear(); scrollToCurrentSong(); }
        onClosed: win.queueOpen = false
        function scrollToCurrentSong() {
            if (win.currentQueueIndex < 0) return;
            if (win.queueSearch) { queueSearchField.clear(); Qt.callLater(scrollToCurrentSong); return; }
            Theme.preferences.settleLayout(queueList);
            queueList.cancelFlick();
            queueList.forceLayout();
            queueList.positionViewAtIndex(queueEntries.indexOfEntry(win.currentQueueId), ListView.Center);
            const entry = win.currentQueueId;
            Qt.callLater(function() {
                if (!win.queueOpen || entry !== win.currentQueueId) return;
                queueList.forceLayout();
                const index = queueEntries.indexOfEntry(entry);
                queueList.positionViewAtIndex(index, ListView.Center);
                const row = queueList.itemAtIndex(index);
                if (row && row.height <= queueList.height) {
                    if (row.y < queueList.contentY) queueList.contentY = row.y;
                    else if (row.y + row.height > queueList.contentY + queueList.height) queueList.contentY = row.y + row.height - queueList.height;
                }
            });
        }
        padding: Theme.gap(win.shortLayout ? 12 : 18)
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        background: Rectangle {
            color: Theme.surface
            radius: Theme.dp(12)
            border.color: Theme.border
        }
        contentItem: ColumnLayout {
            spacing: Theme.gap(win.shortLayout ? 6 : 12)
            RowLayout {
                objectName: "queueTabs"
                Layout.fillWidth: true
                spacing: Theme.gap(4)
                Repeater {
                    model: library.savedQueues
                    delegate: KeyboardButton {
                        required property var modelData
                        required property int index
                        id: queueTab
                        objectName: "queueTab" + index
                        implicitHeight: Math.max(closeQueue.height, contentItem.implicitHeight + Theme.gap(12))
                        leftPadding: Theme.gap(8)
                        rightPadding: closeQueue.width + Theme.gap(2)
                        IconButton {
                            id: closeQueue
                            objectName: "closeQueue" + queueTab.index
                            readonly property bool canRemove: library.savedQueues.length > 1
                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                            width: Theme.dp(Theme.preferences.largeControls ? 44 : 32)
                            height: width
                            padding: Theme.dp(6)
                            symbol: "close"
                            glyphColor: canRemove && (hovered || visualFocus) ? Theme.danger : Theme.secondary
                            label: canRemove ? "Remove queue " + queueTab.modelData.name : "Close queue panel"
                            onClicked: {
                                if (!canRemove) { win.queueOpen = false; return; }
                                win.confirmQueueRemoval(queueTab.modelData.id);
                            }
                        }
                        Layout.fillWidth: true; Layout.minimumWidth: 0
                        checked: modelData.id === library.activeQueueId
                        Accessible.name: "Switch to " + modelData.name
                        ToolTip.visible: (hovered && !closeQueue.hovered) || visualFocus; ToolTip.text: modelData.name
                        onClicked: if (modelData.id !== library.activeQueueId) win.activateSavedQueue(modelData.id)
                        contentItem: Text { text: parent.modelData.name; color: parent.checked ? Theme.accent : Theme.secondary; font: Theme.controlFont; elide: Text.ElideRight; horizontalAlignment: Text.AlignHCenter }
                        background: Rectangle {
                            color: queueTab.checked ? Theme.selected : queueTab.hovered ? Theme.hover : Theme.raised
                            radius: Theme.dp(7)
                            border.width: queueTab.visualFocus ? 2 : 1
                            border.color: queueTab.visualFocus || queueTab.checked ? Theme.accent : "transparent"
                        }
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                TextField {
                    id: queueSearchField
                    objectName: "queueSearchField"
                    // A modal popup owns its shortcut context.
                    Shortcut {
                        sequence: Theme.preferences.shortcuts.search
                        enabled: win.queueOpen && !Theme.preferences.capturingShortcut
                        onActivated: { queueSearchField.forceActiveFocus(); queueSearchField.selectAll(); }
                    }
                    Shortcut {
                        sequence: "Escape"
                        enabled: win.queueOpen && queueSearchField.text.length > 0
                        onActivated: queueSearchField.clear()
                    }
                    Layout.fillWidth: true
                    Layout.minimumWidth: Theme.dp(45)
                    font: Theme.controlFont; selectByMouse: true
                    placeholderText: "Search queue"
                    rightPadding: clearQueueSearch.visible ? clearQueueSearch.width + Theme.gap(4) : leftPadding
                    IconButton {
                        id: clearQueueSearch
                        objectName: "clearQueueSearch"
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        width: Theme.dp(28); height: width; padding: Theme.dp(6)
                        symbol: "close"; label: "Clear queue search"
                        visible: queueSearchField.text.length > 0
                        onClicked: { queueSearchField.clear(); queueSearchField.forceActiveFocus(); }
                    }
                    maximumLength: 512
                    onTextChanged: win.queueSearch = text
                    Accessible.name: "Search queued songs by title, artist or album"
                }
                ActionButton {
                    objectName: "queueCurrentSongButton"
                    Layout.preferredWidth: win.shortLayout ? Theme.dp(52) : implicitWidth
                    Layout.maximumWidth: win.shortLayout ? Theme.dp(52) : Number.POSITIVE_INFINITY
                    text: win.shortLayout ? "" : "Current song"
                    symbol: "played"
                    primary: false
                    leftPadding: Theme.gap(10)
                    rightPadding: Theme.gap(10)
                    implicitHeight: Math.max(Theme.controlHeight(32), contentItem.implicitHeight + Theme.gap(10))
                    enabled: win.currentQueueIndex >= 0
                    ToolTip.visible: hovered
                    ToolTip.text: "Go to currently playing song"
                    Accessible.name: "Go to currently playing song"
                    onClicked: queuePopup.scrollToCurrentSong()
                }
                IconButton {
                    objectName: "manageQueuesButton"
                    symbol: "queue"; label: "Manage queues · up to four"
                    onClicked: { queueOpen = false; queueManager.begin(); }
                }
                IconButton {
                    objectName: "queueUndoButton"; symbol: "undo"; label: "Undo " + win.undoActionLabel
                    enabled: win.canUndoAction; onClicked: win.undoLastAction()
                }
                IconButton {
                    objectName: "saveQueuePlaylistButton"
                    symbol: "save"; label: "Save queue as new playlist"
                    enabled: win.queueCount > 0
                    onClicked: win.saveQueueAsPlaylist()
                }
                IconButton {
                    symbol: "close"
                    label: "Close queue panel"
                    visible: library.savedQueues.length !== 1
                    padding: Theme.dp(6)
                    Layout.preferredWidth: Theme.dp(32)
                    Layout.preferredHeight: Theme.dp(32)
                    onClicked: win.queueOpen = false
                }
            }
            Text {
                visible: win.queueUrls.length === 0
                text: "Play a song to start your queue."
                color: win.secondary
                font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(12)
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }
            Label {
                visible: win.queueSearch.length > 0 || !win.shortLayout
                text: win.queueSearch.trim() && !queueEntries.count && !queueSearchTimer.running
                    ? "No matching songs in this queue"
                    : (win.queueSearch.trim() ? queueEntries.count + (queueEntries.count === 1 ? " match · " : " matches · ") : "") + win.queueCount + " queued"
                color: Theme.muted; font: Theme.controlFont; Layout.fillWidth: true
            }
            QueueTime { objectName: "queueTime"; controller: win; visible: win.queueCount > 0 }
            ListView {
                id: queueList
                objectName: "queueList"
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                currentIndex: -1
                highlightFollowsCurrentItem: false
                LibraryScrollHandler { view: queueList }
                model: queueEntries
                section.property: "queueSection"
                section.criteria: ViewSection.FullString
                section.delegate: Rectangle {
                    required property string section
                    width: queueList.width; height: Theme.controlHeight(28)
                    color: Theme.surface
                    Text { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; text: parent.section; color: parent.section === "Now playing" ? Theme.accent : Theme.muted; font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(11); font.bold: true }
                }
                delegate: ItemDelegate {
                    id: queuedTrack
                    required property string entryId
                    required property string fileUrl
                    required property int index
                    objectName: "queueRow" + index
                    Keys.onReturnPressed: clicked()
                    Keys.onEnterPressed: clicked()
                    onVisualFocusChanged: if (visualFocus) queueList.positionViewAtIndex(index, ListView.Contain)
                    Accessible.name: (track.title || "Unavailable track") + ", " + (track.artist || "Unknown artist") + ", queue item " + (index + 1)
                    focusPolicy: Qt.StrongFocus
                    readonly property var track: win.trackForUrl(fileUrl)
                    width: ListView.view.width
                    height: Theme.rowHeight(54)
                    onClicked: win.playQueueItem(entryId)
                    TapHandler { acceptedButtons: Qt.MiddleButton; onTapped: win.enqueueTrack(queuedTrack.track, false) }
                    DropArea {
                        id: queueDrop
                        enabled: !win.queueSearch.trim()
                        anchors.fill: parent
                        keys: ["queue"]
                        onDropped: function(drop) {
                            const after = drop.y >= height / 2;
                            const next = after && queuedTrack.index + 1 < win.queueItems.length ? win.queueItems[queuedTrack.index + 1].id : "";
                            win.moveQueueItem(drop.source.entryId, after ? next : queuedTrack.entryId);
                            drop.acceptProposedAction();
                        }
                    }
                    Rectangle { visible: queueDrop.containsDrag; width: parent.width; height: Theme.dp(2); y: queueDrop.drag.y < parent.height / 2 ? 0 : parent.height - 2; color: win.accent; z: 2 }
                    background: Rectangle {
                        radius: Theme.dp(5)
                        border.width: queuedTrack.visualFocus ? 2 : 0
                        border.color: Theme.accent
                        color: queueDrop.containsDrag || queuedTrack.entryId === win.currentQueueId ? Theme.selected : queuedTrack.hovered ? Theme.hover : "transparent"
                    }
                    contentItem: RowLayout {
                        ReorderHandle {
                            objectName: "queueDrag" + queuedTrack.index
                            visible: !win.queueSearch.trim()
                            Layout.preferredWidth: Theme.dp(20)
                            Layout.preferredHeight: Theme.dp(30)
                            entryId: queuedTrack.entryId
                            dragGroup: "queue"
                            delegateItem: queuedTrack
                            title: queuedTrack.track ? queuedTrack.track.title : "Song"
                            view: queueList
                            onStep: function(direction) {
                                const target = direction < 0 ? queuedTrack.index - 1 : queuedTrack.index + 2;
                                if (target < 0) return;
                                win.moveQueueItem(entryId, target >= win.queueItems.length ? "" : win.queueItems[target].id);
                            }
                        }
                        CoverArt {
                            Layout.preferredWidth: Theme.dp(34)
                            Layout.preferredHeight: Theme.dp(34)
                            MixProgress { controller: win; track: queuedTrack.track }
                            albumName: Theme.coverName(queuedTrack.track)
                            artwork: queuedTrack.track ? queuedTrack.track.artwork : ""
                            artStyle: queuedTrack.track ? queuedTrack.track.artStyle : 0
                            radius: Theme.dp(4)
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: Theme.gap(4)
                            Text {
                                text: queuedTrack.track ? queuedTrack.track.title : "Unavailable track"
                                color: queuedTrack.entryId === win.currentQueueId ? win.accent : win.textColor
                                font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(11)
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                            Text {
                                text: queuedTrack.track ? queuedTrack.track.artist : ""
                                color: win.secondary
                                font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(10)
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                        }
                        IconButton {
                            id: queuedMore
                            symbol: "more"
                            label: "Song options"
                            Layout.preferredWidth: Theme.dp(27)
                            Layout.preferredHeight: Theme.dp(27)
                            padding: Theme.gap(6)
                            onClicked: win.openTrackMenu(queuedTrack.track, queuedMore, queuedTrack.entryId)
                        }
                        IconButton {
                            objectName: "removeQueue" + queuedTrack.index
                            symbol: "close"
                            label: "Remove from queue"
                            glyphColor: hovered || visualFocus ? Theme.danger : Theme.secondary
                            Layout.preferredWidth: Theme.dp(32)
                            Layout.preferredHeight: Theme.dp(32)
                            padding: Theme.dp(6)
                            onClicked: win.removeQueueItem(queuedTrack.entryId)
                        }
                    }
                }
                ScrollBar.vertical: ScrollBar {}
            }
        }
    }
    Rectangle {
        z: 5
        visible: win.toastMessage.length > 0
        width: Math.min(600, win.width - sidebar.width - 70)
        height: toastText.implicitHeight + 28
        anchors {
            horizontalCenter: mainArea.horizontalCenter
            bottom: selectionBar.visible ? selectionBar.top : playerBar.top
            bottomMargin: Theme.gap(18)
        }
        color: Theme.raised
        border.color: Theme.border
        radius: Theme.dp(9)
        Text {
            id: toastText
            anchors {
                left: parent.left
                right: closeToast.left
                verticalCenter: parent.verticalCenter
                leftMargin: Theme.gap(16)
                rightMargin: Theme.gap(10)
            }
            text: win.toastMessage
            color: Theme.text
            font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(12)
            wrapMode: Text.WordWrap
        }
        IconButton {
            id: closeToast
            anchors {
                right: parent.right
                verticalCenter: parent.verticalCenter
                rightMargin: Theme.gap(5)
            }
            symbol: "close"
            label: "Dismiss message"
            onClicked: win.toastMessage = ""
        }
    }
    Timer {
        id: toastTimer
        interval: 6500
        onTriggered: win.toastMessage = ""
    }
    DropArea {
        objectName: "externalMusicDropArea"
        anchors.fill: parent
        keys: ["text/uri-list"]
        onDropped: function (drop) {
            if (drop.hasUrls) {
                win.openExternalFiles(drop.urls, !!(drop.modifiers & Qt.ShiftModifier));
                drop.acceptProposedAction();
            }
        }
        Rectangle {
            anchors {
                fill: parent
                margins: Theme.gap(10)
            }
            visible: parent.containsDrag
            color: Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, 0.92)
            radius: Theme.dp(12)
            border {
                color: win.accent
                width: Theme.dp(2)
            }
            Column {
                anchors.centerIn: parent
                spacing: Theme.gap(14)
                Icon {
                    name: "music"
                    width: Theme.dp(44)
                    height: Theme.dp(44)
                    color: win.accent
                    anchors.horizontalCenter: parent.horizontalCenter
                }
                Text {
                    text: "Drop to play"
                    color: win.textColor
                    font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(24)
                    font.weight: Font.DemiBold
                }
                Text {
                    text: "Audio files or folders · Hold Shift to add to queue"
                    color: Theme.accent
                    font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(12)
                    anchors.horizontalCenter: parent.horizontalCenter
                }
            }
        }
    }
}
