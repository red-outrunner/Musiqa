import QtQuick
import QtQuick.Controls
import MusicPlayer 1.0

ComboBox {
    id: control
    required property string defaultLabel
    readonly property string sortKey: currentIndex === 1 ? "plays" : currentIndex === 2 ? "rare" : ""
    model: [defaultLabel, "Most played", "Least played"]
    font: Theme.controlFont
    focusPolicy: Qt.StrongFocus
    implicitContentWidthPolicy: ComboBox.WidestText
    palette.button: Theme.raised
    palette.buttonText: Theme.text
    palette.highlight: Theme.accent
    palette.highlightedText: Theme.onAccent

    // Preserve the page's original order for ties and when clearing the sort.
    function ordered(items) {
        if (!sortKey) return items;
        const direction = sortKey === "plays" ? -1 : 1;
        return items.slice().sort((a, b) => direction * ((a.playCount || 0) - (b.playCount || 0)));
    }
}
