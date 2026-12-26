import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import MusicPlayer 1.0

GridView {
    id: gallery
    required property var controller
    required property var tracks
    readonly property int columns: Math.max(1, Math.floor(width / Math.max(Theme.dp(176), Theme.textPixels * 10)))
    cellWidth: Math.floor(width / columns)
    cellHeight: cellWidth + Math.max(Theme.dp(56), Theme.textPixels * 3.6)
    boundsBehavior: Flickable.StopAtBounds
    clip: true
    reuseItems: true
    currentIndex: -1
    highlightFollowsCurrentItem: false
    model: visible && !controller.restoringNavigation ? tracks : null
    onContentYChanged: if (visible) controller.scheduleViewSave()
    LibraryScrollHandler { view: gallery }
    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

    delegate: Item {
        id: tile
        required property int index
        objectName: "gallerySong" + index
        width: gallery.cellWidth
        height: gallery.cellHeight
        property bool pooled: false
        GridView.onPooled: pooled = true
        GridView.onReused: pooled = false
        readonly property var track: {
            const revision = gallery.tracks.revision;
            return pooled || index < 0 ? ({}) : gallery.tracks.get(index);
        }
        readonly property bool current: !!track.fileUrl && gallery.controller.currentUrl === track.fileUrl
        readonly property bool selected: gallery.controller.selectedUrls.indexOf(track.fileUrl) >= 0
        activeFocusOnTab: !pooled
        Accessible.role: Accessible.Button
        Accessible.name: (track.title || "") + ", " + (track.artist || "")
        Accessible.onPressAction: play()
        function play() {
            if (track.fileUrl) gallery.controller.playTrack(track, gallery.tracks.entries());
        }
        function focusOffset(delta) {
            const target = Math.max(0, Math.min(gallery.count - 1, index + delta));
            gallery.positionViewAtIndex(target, GridView.Contain);
            gallery.forceLayout();
            const item = gallery.itemAtIndex(target);
            if (item) item.forceActiveFocus(Qt.TabFocusReason);
        }
        onActiveFocusChanged: if (activeFocus) gallery.positionViewAtIndex(index, GridView.Contain)
        Keys.onReturnPressed: play()
        Keys.onEnterPressed: play()
        Keys.onMenuPressed: more.clicked()
        Keys.onLeftPressed: focusOffset(-1)
        Keys.onRightPressed: focusOffset(1)
        Keys.onUpPressed: focusOffset(-gallery.columns)
        Keys.onDownPressed: focusOffset(gallery.columns)
        Rectangle {
            anchors.fill: parent; anchors.margins: Theme.gap(4)
            radius: Theme.dp(10)
            color: tile.selected ? Theme.selected : tile.current ? Theme.playing : pointer.containsMouse ? Theme.hover : "transparent"
            border.width: tile.activeFocus || tile.current ? 2 : 0
            border.color: Theme.accent
            MouseArea {
                id: pointer
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                onClicked: mouse => {
                    if (mouse.button === Qt.MiddleButton) gallery.controller.enqueueTrack(tile.track, false);
                    else if (mouse.button === Qt.RightButton) more.clicked();
                    else if (mouse.modifiers & Qt.ControlModifier) select.clicked();
                    else tile.play();
                }
            }
            ColumnLayout {
                anchors.fill: parent; anchors.margins: Theme.gap(7)
                spacing: Theme.gap(5)
                CoverArt {
                    id: sleeve
                    MixProgress { controller: gallery.controller; track: tile.track }
                    pooled: tile.pooled
                    albumName: Theme.coverName(tile.track)
                    artwork: tile.track.artwork || ""
                    Layout.fillWidth: true
                    Layout.preferredHeight: width
                    CheckBox {
                        id: select
                        objectName: "gallerySelect" + tile.index
                        anchors { left: parent.left; top: parent.top; margins: Theme.gap(6) }
                        padding: Theme.gap(4)
                        checked: tile.selected
                        Accessible.name: "Select " + (tile.track.title || "")
                        background: Rectangle { radius: Theme.dp(5); color: Theme.surface }
                        onClicked: gallery.controller.toggleSelection(tile.track.fileUrl)
                    }
                    Label {
                        anchors { right: parent.right; bottom: parent.bottom; margins: Theme.gap(6) }
                        text: (gallery.controller.showPlayCount ? (tile.track.playCount || 0) + "×  ·  " : "") + gallery.controller.formatTime(tile.track.duration)
                        font: Theme.controlFont
                        padding: Theme.gap(4); color: "white"
                        background: Rectangle { radius: Theme.dp(5); color: "#bc10181c" }
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: Theme.gap(3)
                    ColumnLayout {
                        spacing: Theme.gap(2)
                        Layout.fillWidth: true; Layout.minimumWidth: 0
                        Text {
                            Layout.fillWidth: true; Layout.minimumWidth: 0
                            text: tile.track.title || ""
                            color: tile.current ? Theme.accent : Theme.text
                            font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(12); font.weight: Font.DemiBold
                            elide: Text.ElideRight
                            ToolTip.visible: truncated && pointer.containsMouse
                            ToolTip.text: text
                        }
                        ArtistLinks {
                            Layout.fillWidth: true; Layout.minimumWidth: 0
                            track: tile.track
                            onArtistChosen: credit => gallery.controller.openArtistCredit(credit)
                        }
                    }
                    IconButton {
                        id: more
                        objectName: "galleryOptions" + tile.index
                        symbol: "more"; label: "Song options"
                        onClicked: gallery.controller.openTrackMenu(tile.track, more)
                    }
                }
            }
        }
    }
}
