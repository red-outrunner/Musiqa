import QtQuick
import MusicPlayer 1.0
import QtQuick.Controls
import QtQuick.Layouts

Flickable {
    id: root
    required property var statistics
    readonly property var recentTracks: recentOrder.ordered(statistics.recent || [])
    readonly property real chartMaximum: Math.max(60000, ...(statistics.days || []).map(day => day.ms))
    signal playTrack(var track)
    signal queueTrack(var track)
    property var controller: null
    component DashboardRow: ItemDelegate {
        focusPolicy: Qt.StrongFocus
        Keys.onReturnPressed: clicked()
        Keys.onEnterPressed: clicked()
        onVisualFocusChanged: if (visualFocus) {
            const y = mapToItem(root.contentItem, 0, 0).y;
            if (y < root.contentY) root.contentY = y;
            else if (y + height > root.contentY + root.height) root.contentY = y + height - root.height;
        }
        background: Rectangle {
            radius: Theme.dp(7)
            color: parent.hovered ? Theme.hover : Theme.surface
            border.width: parent.visualFocus ? 2 : 0
            border.color: Theme.accent
        }
    }
    signal openArtist(var artist)
    contentWidth: width
    contentHeight: dashboardColumn.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    maximumFlickVelocity: 12000
    flickDeceleration: 1000
    LibraryScrollHandler { view: root }
    ScrollBar.vertical: ScrollBar {}
    function duration(ms) {
        const minutes = Math.floor(ms / 60000);
        return minutes >= 60 ? Math.floor(minutes / 60) + "h " + minutes % 60 + "m" : minutes + " min";
    }
    ColumnLayout {
        id: dashboardColumn
        width: root.width - 8
        spacing: Theme.gap(20)
        GridLayout {
            Layout.fillWidth: true
            columns: width >= Math.max(Theme.dp(600), Theme.textPixels * 40) ? 3 : 1
            rowSpacing: Theme.gap(14)
            columnSpacing: Theme.gap(14)
            Repeater {
                model: [
                    {label: "LISTENING · LAST 7 DAYS", value: root.duration(root.statistics.weeklyMs || 0)},
                    {label: "PLAYS · LAST 7 DAYS", value: String(root.statistics.weeklyPlays || 0)},
                    {label: "TOTAL LISTENING TIME", value: root.duration(root.statistics.totalMs || 0)}
                ]
                delegate: Rectangle {
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    Layout.minimumWidth: 0
                    Layout.fillHeight: true
                    Layout.preferredHeight: Math.max(Theme.dp(105), metricContent.implicitHeight + Theme.gap(32))
                    radius: Theme.dp(10)
                    color: Theme.surface
                    border.color: Theme.raised
                    Column {
                        id: metricContent
                        anchors.fill: parent
                        anchors.margins: Theme.gap(16)
                        spacing: Theme.gap(14)
                        Text { width: parent.width; text: modelData.label; wrapMode: Text.WordWrap; color: Theme.muted; font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(10); font.letterSpacing: 0.6 }
                        Text { width: parent.width; fontSizeMode: Text.HorizontalFit; minimumPointSize: Theme.textSize(14); text: modelData.value; color: Theme.accent; font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(28); font.weight: Font.DemiBold }
                    }
                }
            }
        }
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: Theme.dp(178)
            radius: Theme.dp(10)
            color: Theme.hover
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: Theme.gap(18)
                Text { text: "Your week in music"; color: Theme.text; font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(16); font.weight: Font.DemiBold }
                RowLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: Theme.gap(18)
                    Repeater {
                        model: (root.statistics.days || []).length
                        delegate: ColumnLayout {
                            required property int index
                            readonly property var modelData: (root.statistics.days || [])[index] || ({ms: 0, label: ""})
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: Theme.gap(6)
                            Text {
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                horizontalAlignment: Text.AlignHCenter
                                text: modelData.ms > 0 ? (modelData.ms < 60000 ? "<1 min" : root.duration(modelData.ms)) : ""
                                elide: Text.ElideRight
                                font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(10)
                                color: Theme.text
                            }
                            Item {
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                Layout.fillHeight: true
                                Rectangle {
                                    anchors.bottom: parent.bottom
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: Math.min(parent.width, 48)
                                    height: Math.max(3, parent.height * modelData.ms / root.chartMaximum)
                                    radius: Theme.dp(3)
                                    color: modelData.ms > 0 ? Theme.accent : Theme.border
                                    ToolTip.visible: barHover.hovered
                                    ToolTip.text: root.duration(modelData.ms)
                                    HoverHandler { id: barHover }
                                }
                            }
                            Text { Layout.alignment: Qt.AlignHCenter; text: modelData.label; color: Theme.muted; font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(10)}
                        }
                    }
                }
            }
        }
        GridLayout {
            Layout.fillWidth: true
            columns: width >= Math.max(Theme.dp(560), Theme.textPixels * 38) ? 2 : 1
            columnSpacing: Theme.gap(14)
            rowSpacing: Theme.gap(18)
            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignTop
                spacing: Theme.gap(8)
                Text { text: "Weekly favorites"; color: Theme.text; font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(17); font.weight: Font.DemiBold }
                Text { text: "Ranked by plays reaching 50%"; color: Theme.muted; font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(10)}
                Text { visible: !(root.statistics.weeklyTracks || []).length; text: "Your favorites will appear as you listen."; color: Theme.muted; font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(11); wrapMode: Text.WordWrap; Layout.fillWidth: true }
                Repeater {
                    model: (root.statistics.weeklyTracks || []).length
                    delegate: DashboardRow {
                        required property int index
                        readonly property var modelData: (root.statistics.weeklyTracks || [])[index] || ({})
                        objectName: "weeklyTrack" + index
                        Accessible.name: modelData.title + ", " + modelData.artist + ", " + modelData.weeklyPlays + " plays"
                        Layout.fillWidth: true
                        Layout.preferredHeight: Theme.rowHeight(57)
                        onClicked: root.playTrack(modelData)
                        TapHandler { acceptedButtons: Qt.MiddleButton; onTapped: root.queueTrack(parent.modelData) }
                        contentItem: RowLayout {
                            CoverArt { MixProgress { controller: root.controller; track: modelData } albumName: Theme.coverName(modelData); artwork: modelData.artwork || ""; artStyle: modelData.artStyle || 0; Layout.preferredWidth: Theme.dp(36); Layout.preferredHeight: Theme.dp(36); radius: Theme.dp(5) }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: Theme.gap(4)
                                Text { text: modelData.title; color: Theme.text; font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(11); elide: Text.ElideRight; Layout.fillWidth: true }
                                Text { text: modelData.artist; color: Theme.muted; font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(10); elide: Text.ElideRight; Layout.fillWidth: true }
                            }
                            Text { text: modelData.weeklyPlays + "×"; color: Theme.accent; font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(12)}
                        }
                    }
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignTop
                spacing: Theme.gap(8)
                Text { text: "Top artists"; color: Theme.text; font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(17); font.weight: Font.DemiBold }
                Text { text: "All time · ranked by listening time"; color: Theme.muted; font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(10)}
                Text { visible: !(root.statistics.topArtists || []).length; text: "Spend time with your favorite artists."; color: Theme.muted; font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(11); wrapMode: Text.WordWrap; Layout.fillWidth: true }
                Repeater {
                    model: (root.statistics.topArtists || []).length
                    delegate: DashboardRow {
                        required property int index
                        readonly property var modelData: (root.statistics.topArtists || [])[index] || ({})
                        Accessible.name: modelData.name + ", " + root.duration(modelData.ms)
                        Layout.fillWidth: true
                        Layout.preferredHeight: Theme.rowHeight(57)
                        onClicked: root.openArtist(modelData)
                        contentItem: RowLayout {
                            Icon { name: "artist"; color: Theme.accent; Layout.preferredWidth: Theme.dp(23); Layout.preferredHeight: Theme.dp(23) }
                            Text { text: modelData.name; color: Theme.text; font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(11); elide: Text.ElideRight; Layout.fillWidth: true }
                            Text { text: root.duration(modelData.ms); color: Theme.muted; font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(10)}
                        }
                    }
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            Text { text: "Recent listening"; color: Theme.text; font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(17); font.weight: Font.DemiBold; Layout.fillWidth: true; Layout.minimumWidth: 0; wrapMode: Text.WordWrap }
            PlayOrder { id: recentOrder; objectName: "recentPlayOrder"; visible: root.recentTracks.length > 1; defaultLabel: "Most recent"; Accessible.name: "Sort recent listening" }
        }
        Text { visible: !(root.statistics.recent || []).length; text: "Press play to start your listening history."; color: Theme.muted; font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(12)}
        Repeater {
            model: root.recentTracks.length
            delegate: DashboardRow {
                required property int index
                readonly property var modelData: root.recentTracks[index] || ({})
                objectName: "recentTrack" + index
                Accessible.name: modelData.title + ", " + modelData.artist + ", " + Qt.formatDateTime(new Date(modelData.listenedAt), "ddd dd MMM hh:mm")
                Layout.fillWidth: true
                Layout.preferredHeight: Theme.rowHeight(55)
                onClicked: root.playTrack(modelData)
                TapHandler { acceptedButtons: Qt.MiddleButton; onTapped: root.queueTrack(parent.modelData) }
                contentItem: RowLayout {
                    CoverArt { MixProgress { controller: root.controller; track: modelData } albumName: Theme.coverName(modelData); artwork: modelData.artwork || ""; artStyle: modelData.artStyle || 0; Layout.preferredWidth: Theme.dp(36); Layout.preferredHeight: Theme.dp(36); radius: Theme.dp(5) }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: Theme.gap(4)
                        Text { text: modelData.title; color: Theme.text; font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(11); elide: Text.ElideRight; Layout.fillWidth: true }
                        Text { text: modelData.artist + " · " + modelData.album; color: Theme.muted; font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(10); elide: Text.ElideRight; Layout.fillWidth: true }
                    }
                    Text { text: recentOrder.sortKey ? modelData.playCount + (modelData.playCount === 1 ? " play" : " plays") : Qt.formatDateTime(new Date(modelData.listenedAt), root.width < Theme.dp(500) ? "ddd hh:mm" : "ddd dd MMM · hh:mm"); color: Theme.muted; font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(10)}
                }
            }
        }
        Text { text: "A play counts when you listen to at least half a song. Pauses and skipped sections are excluded."; color: Theme.muted; font.family: Theme.preferences.fontFamily; font.pointSize: Theme.textSize(10); wrapMode: Text.WordWrap; Layout.fillWidth: true; Layout.bottomMargin: Theme.gap(12) }
    }
}
