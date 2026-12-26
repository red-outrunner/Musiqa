import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "TimeFormat.js" as TimeFormat

Label {
    id: root
    required property var controller
    readonly property var player: controller.playbackBackend
    readonly property int current: controller.currentQueueIndex
    readonly property bool active: controller.queueOpen && controller.uiActive && controller.queueCount > 0
    readonly property var durations: {
        if (!active) return [];
        const revision = controller.libraryBackend.songs.revision;
        return controller.libraryBackend.queueDurations(controller.queueUrls);
    }
    readonly property real speed: player.tools.speed
    readonly property real fade: player.crossfadeEnabled ? player.crossfadeSeconds * 1000 : 0
    // Recompute the upcoming songs only on a queue or playback option change.
    // The position ticker below touches just the current song and first transition.
    readonly property var upcoming: {
        let total = 0, first = 0, previous = 0;
        const seen = new Set();
        const start = current + 1;
        const urls = controller.queueUrls;
        if (current >= 0) seen.add(urls[current]);
        const resume = player.tools.resumeLongTracks;
        for (let i = start; i < durations.length; ++i) {
            const duration = durations[i];
            if (!(duration > 0)) return null;
            const offset = duration >= 600000 && resume && !seen.has(urls[i])
                ? player.tools.resumePosition(urls[i], duration) : 0;
            if (duration >= 600000) seen.add(urls[i]);
            const length = (duration - offset) / speed;
            if (i === start) first = length;
            const overlap = Math.min(fade, previous, length);
            total += length - overlap;
            previous = length - overlap;
        }
        return {length: total, first: first};
    }
    readonly property real currentDuration: current >= 0 && active ? player.duration || durations[current] || 0 : 0
    readonly property real elapsed: active && current >= 0 ? Math.floor(player.position / 1000) * 1000 : 0
    readonly property real currentLeft: Math.max(0, currentDuration - elapsed) / speed
    readonly property real remaining: upcoming ? currentLeft + upcoming.length - Math.min(currentLeft, fade, upcoming.first) : 0
    property real now: Date.now()
    Timer {
        running: root.active
        interval: 1000; repeat: true; triggeredOnStart: true
        onTriggered: root.now = Date.now()
    }
    function finish(ms) {
        const end = new Date(now + ms);
        const day = end.toDateString() === new Date(now).toDateString() ? "" : Qt.formatDate(end, "ddd d MMM") + " ";
        return day + Qt.formatTime(end, Qt.locale().timeFormat(Locale.ShortFormat));
    }
    text: {
        if (!active) return "";
        if (player.tools.loopB >= 0) return "A–B repeat · No fixed finish time";
        if (controller.repeatMode === 2) return "Repeating song · No fixed finish time";
        if (!upcoming || (current >= 0 && !currentDuration)) return "Queue duration unavailable";
        const time = TimeFormat.duration(Math.ceil(remaining / 1000) * 1000);
        if (controller.repeatMode === 1) return time + " left this pass · Queue repeats";
        if (remaining <= 0) return "Queue finished";
        const end = finish(remaining);
        if (controller.shortLayout)
            return time + " left · " + (controller.isPlaying ? "Ends ~" + end : "~" + end + " if started now");
        return time + " left · " + (controller.isPlaying ? "Ends around " : "If started now, ends around ") + end;
    }
    color: Theme.secondary; font: Theme.controlFont
    wrapMode: Text.WordWrap; Layout.fillWidth: true; Layout.minimumWidth: 0
}
