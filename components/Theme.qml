pragma Singleton
import QtQuick
import MusicPlayer 1.0

QtObject {
    id: root
    property bool uiActive: true
    readonly property DisplaySettings preferences: DisplaySettings { objectName: "displayPreferences" }
    readonly property var cache: ArtworkCache
    readonly property bool light: preferences.theme === "light" || preferences.theme === "boho"
    function coverName(track) {
        if (!track) return "";
        return track.album && track.album !== "Unknown album" ? track.album : (track.title || track.artist || "");
    }
    function tone(dark, teal, black, boho, indigo) {
        return ({dark, light: teal, black, boho, indigo})[preferences.theme] || dark;
    }
    readonly property color accent: preferences.accentColor
    readonly property color onAccent: light ? "#ffffff" : "#062c2d"
    readonly property color background: tone("#0f191d", "#dbeaea", "#000000", "#f3e4cf", "#101125")
    readonly property color sidebar: tone("#0b1418", "#cedfdf", "#000000", "#e5cfb3", "#0b0c1c")
    readonly property color surface: tone("#17262b", "#e7f1f1", "#101010", "#fbf0df", "#1c1e38")
    readonly property color raised: tone("#20373e", "#d1e3e3", "#202020", "#ebd8c0", "#292b4a")
    readonly property color input: tone("#102127", "#ddeaea", "#090909", "#f7e9d6", "#15162d")
    readonly property color hover: Qt.tint(raised, Qt.rgba(accent.r, accent.g, accent.b, 0.08))
    readonly property color selected: Qt.tint(raised, Qt.rgba(accent.r, accent.g, accent.b, 0.16))
    readonly property color playing: Qt.tint(background, Qt.rgba(accent.r, accent.g, accent.b, 0.08))
    readonly property color text: preferences.highContrast ? (light ? "#000000" : "#ffffff") : (light ? "#142f35" : "#e5f2f4")
    readonly property color secondary: preferences.highContrast ? (light ? "#222222" : "#eeeeee") : (light ? "#3e626b" : "#b0cbd1")
    readonly property color muted: preferences.highContrast ? secondary : (light ? "#526f78" : "#8ba8b1")
    readonly property color border: preferences.highContrast ? secondary : (light ? "#a9c6cd" : "#3c5964")
    readonly property color nowPlayingTop: Qt.tint(background, Qt.rgba(accent.r, accent.g, accent.b, 0.14))
    readonly property color danger: light ? "#a52735" : "#ffb0b8"
    readonly property color warning: light ? "#885118" : "#eec58f"
    readonly property real pointSize: preferences.fontPointSize * preferences.textScale
    readonly property real systemPixels: preferences.fontPointSize * preferences.logicalDpi / 72
    readonly property real unitScale: Math.max(1, systemPixels / 13)
    readonly property real textPixels: systemPixels * preferences.textScale
    readonly property font controlFont: Qt.font({family: preferences.fontFamily, pointSize: root.pointSize})
    readonly property bool compact: preferences.density === "compact" || ((preferences.density === "automatic" || preferences.density === "gallery")
        && (preferences.windowWidth < dp(1100) || preferences.windowHeight < dp(760)))
    function textSize(designSize) { return pointSize * Math.max(0.9, designSize / 12); }
    function dp(value) { return Math.round(value * unitScale); }
    function gap(value) { return Math.round(value * unitScale * (compact ? 0.86 : 1.1)); }
    function controlHeight(value) { return Math.ceil(Math.max(dp(value) * (compact ? 0.9 : 1.1), textPixels * 1.6 + gap(8))); }
    function rowHeight(value) { return Math.ceil(Math.max(dp(value) * (compact ? 0.9 : 1.1), textPixels * 2.8 + gap(12))); }
}
