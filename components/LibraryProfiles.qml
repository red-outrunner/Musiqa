import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import QtQuick.Dialogs as NativeDialogs

ScrollView {
    id: root
    required property var controller
    readonly property var studio: controller.libraryBackend.studio
    signal status(string text)
    signal restore()
    contentWidth: availableWidth
    clip: true
    component Note: Text {
        Layout.fillWidth: true; Layout.minimumWidth: 0; wrapMode: Text.WordWrap
        color: Theme.secondary; font: Theme.controlFont; textFormat: Text.PlainText
    }
    ColumnLayout {
        width: root.availableWidth - Theme.gap(12)
        spacing: Theme.gap(12)
        Note { text: "Music libraries"; color: Theme.accent; font.bold: true }
        Note { text: "Each library has its own music sources, tags, playlists, favorites, listening history and queues. Switching saves your session and reopens Musica. Changes to shared audio files affect every library." }
        Repeater {
            model: root.studio.profiles
            delegate: RowLayout {
                id: entry
                required property var modelData
                Layout.fillWidth: true
                Note { text: entry.modelData.name; color: Theme.text }
                ActionButton {
                    primary: false
                    enabled: entry.modelData.id !== root.studio.profile
                    text: enabled ? "Switch & reopen" : "Active"
                    onClicked: if (!root.studio.switchProfile(entry.modelData.id)) root.status(root.studio.message)
                }
            }
        }
        RowLayout {
            TextField {
                id: newName; objectName: "newLibraryName"
                Layout.fillWidth: true; Layout.minimumWidth: 0
                placeholderText: "New library name"; font: Theme.controlFont
                onAccepted: create.clicked()
            }
            ActionButton {
                id: create; objectName: "createLibrary"; text: "Create"
                onClicked: { if (root.studio.createProfile(newName.text)) newName.clear(); root.status(root.studio.message); }
            }
        }
        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.border }
        Note { text: "Library backups"; color: Theme.accent; font.bold: true }
        CheckBox {
            objectName: "autoLibraryBackup"
            text: "Back up daily while Musica is open"
            Layout.fillWidth: true
            checked: root.studio.automaticBackup; font: Theme.controlFont
            onToggled: root.studio.automaticBackup = checked
            contentItem: Note { text: parent.text; leftPadding: parent.indicator.width + parent.spacing; verticalAlignment: Text.AlignVCenter }
        }
        Note { text: "Musica keeps the seven newest backups made here, including scheduled backups. They contain library data and preferences. Audio files and Trash are excluded." }
        Note { text: root.studio.backupFolder + "\nLast backup · " + (root.studio.lastBackup || "None"); color: Theme.text; wrapMode: Text.WrapAnywhere }
        RowLayout {
            ActionButton { text: "Choose folder"; primary: false; onClicked: choose.open() }
            ActionButton { text: "Open folder"; primary: false; onClicked: root.studio.showBackups() }
        }
        RowLayout {
            ActionButton {
                objectName: "workspaceBackupNow"; text: "Back up now"
                onClicked: { root.studio.backup(root.controller.prepareLibraryBackup()); root.status(root.studio.message); }
            }
            ActionButton { text: "Restore…"; primary: false; onClicked: root.restore() }
        }
    }
    NativeDialogs.FolderDialog {
        id: choose
        title: "Choose backup folder"
        onAccepted: root.studio.chooseBackupFolder(selectedFolder)
    }
}
