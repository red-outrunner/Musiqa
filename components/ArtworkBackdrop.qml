import QtQuick
import MusicPlayer 1.0

Image {
    id: backdrop
    required property var track
    property string sampleName: ""
    source: {
        const revision = Theme.cache.revision;
        if (!visible) return "";
        const name = Theme.coverName(track) || sampleName;
        const artwork = track && track.artwork;
        if (!artwork && !name) return "";
        const cover = artwork ? encodeURIComponent(artwork) + "?revision=" + revision
                              : "print/" + encodeURIComponent(name);
        return "image://artwork/backdrop/" + Theme.preferences.artworkBlur + "/" + cover;
    }
    cache: false
    asynchronous: true
    fillMode: Image.PreserveAspectCrop
    clip: true
    // Keep the previous frame during slider changes on Qt versions that support it.
    Component.onCompleted: {
        if ("retainWhileLoading" in backdrop) backdrop.retainWhileLoading = true;
    }
}
