import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import MusicPlayer 1.0

ColumnLayout {
    id: root
    required property var track
    spacing: Theme.gap(10)
    function choose(hex) {
        Theme.preferences.artworkColors = false;
        Theme.preferences.customAccent = hex;
        accentField.text = Qt.binding(() => Theme.preferences.customAccent);
        accentField.focus = false;
    }
    RowLayout {
        Layout.fillWidth: true
        Label { text: "Accent color"; color: Theme.text; font: Theme.controlFont; Layout.fillWidth: true }
        ActionButton {
            text: "Theme default"; primary: false
            objectName: "resetAccent"
            onClicked: root.choose("")
        }
    }
    Flow {
        Layout.fillWidth: true
        Layout.preferredHeight: implicitHeight
        spacing: Theme.gap(8)
        Repeater {
            model: ["#52d6cd", "#7db7ff", "#b7a9ff", "#fd91b9", "#ff927b", "#f6c96e", "#99d977"]
            delegate: Button {
                required property string modelData
                objectName: "accentSwatch" + modelData
                width: Theme.dp(36); height: width
                Accessible.name: "Set accent " + modelData
                Keys.onReturnPressed: clicked()
                Keys.onEnterPressed: clicked()
                onClicked: root.choose(modelData)
                background: Rectangle {
                    anchors.fill: parent
                    color: "transparent"; radius: width / 2
                    border.width: parent.visualFocus || (!Theme.preferences.artworkColors && Theme.preferences.customAccent === parent.modelData) ? 2 : 0
                    border.color: Theme.text
                    Rectangle { anchors.fill: parent; anchors.margins: 4; radius: width / 2; color: parent.parent.modelData }
                }
            }
        }
    }
    RowLayout {
        Layout.fillWidth: true
        TextField {
            id: accentField
            objectName: "customAccentInput"
            Layout.fillWidth: true; Layout.minimumWidth: 0
            text: Theme.preferences.customAccent
            placeholderText: "#RRGGBB"
            Accessible.name: "Custom accent in hexadecimal"
            selectByMouse: true; maximumLength: 7
            font: Theme.controlFont
            validator: RegularExpressionValidator { regularExpression: /#[0-9a-fA-F]{6}/ }
            onAccepted: root.choose(text)
        }
        ActionButton {
            objectName: "applyAccent"
            enabled: accentField.acceptableInput
            text: "Apply"
            onClicked: root.choose(accentField.text)
        }
    }
    Text {
        Layout.fillWidth: true
        wrapMode: Text.WordWrap; color: Theme.secondary; font: Theme.controlFont
        text: Theme.preferences.artworkColors ? "Album colors override the accent when artwork is available."
            : "The accent adjusts to keep text readable on your theme."
    }
    CheckBox {
        objectName: "artworkBackgroundCheck"
        text: "Show album artwork behind Now Playing"
        checked: Theme.preferences.artworkBackground
        onToggled: Theme.preferences.artworkBackground = checked
        Layout.fillWidth: true
        font: Theme.controlFont
        contentItem: Text { text: parent.text; font: parent.font; color: Theme.text; wrapMode: Text.WordWrap; leftPadding: parent.indicator.width + parent.spacing; verticalAlignment: Text.AlignVCenter }
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: Theme.gap(14)
        enabled: Theme.preferences.artworkBackground && !Theme.preferences.highContrast
        ArtworkBackdrop {
            objectName: "artworkBlurPreview"
            track: root.track
            sampleName: "Musica"
            visible: parent.enabled
            Layout.preferredWidth: Math.min(Theme.dp(116), root.width * 0.26)
            Layout.preferredHeight: Layout.preferredWidth * 0.7
            Accessible.name: "Background blur preview"
        }
        ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: Theme.gap(4)
            RowLayout {
                Layout.fillWidth: true
                Label {
                    text: "Background blur"; font: Theme.controlFont; color: Theme.text
                    Layout.fillWidth: true; wrapMode: Text.WordWrap
                }
                Label { text: Math.round(blur.value) + "%"; font: Theme.controlFont; color: Theme.secondary }
            }
            Slider {
                id: blur
                objectName: "artworkBlurSlider"
                Layout.fillWidth: true; Layout.minimumWidth: 0
                from: 0; to: 100; stepSize: 5; snapMode: Slider.SnapAlways
                value: Theme.preferences.artworkBlur
                Accessible.name: "Album background blur"
                // SnapAlways limits updates to the 5% steps, including during a drag.
                onMoved: Theme.preferences.artworkBlur = Math.round(value)
            }
        }
    }
    Label { visible: Theme.preferences.highContrast; Layout.fillWidth: true; wrapMode: Text.WordWrap; text: "High contrast hides artwork backgrounds."; color: Theme.secondary; font: Theme.controlFont }
}
