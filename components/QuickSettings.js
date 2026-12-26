.pragma library

const sections = ["Appearance", "Playback", "Laptop and performance", "Audio output", "Equalizer",
                  "Artist credits", "Display and layout", "Artwork cache", "Keyboard shortcuts", "Library tools", "About"];

function items(controller, preferences) {
    const player = controller.playbackBackend;
    const options = [
        ["Smart shuffle", preferences, "avoidRecentShuffle"],
        ["Skip silence", player.tools, "skipSilence"],
        ["Resume long tracks", player.tools, "resumeLongTracks"],
        ["Per-device profiles", player.tools, "deviceProfiles"],
        ["Show waveforms", player, "waveformEnabled"],
        ["Enable equalizer", player, "equalizerEnabled"],
        ["Gapless playback", player, "gaplessEnabled"],
        ["Crossfade", player, "crossfadeEnabled"],
        ["Artwork background", preferences, "artworkBackground"],
        ["Artwork accent colors", preferences, "artworkColors"],
        ["High contrast", preferences, "highContrast"],
        ["Large controls", preferences, "largeControls"],
        ["Reduce motion", preferences, "reducedMotion"]
    ];
    return options.map(([name, target, key]) => ({
        name: name, id: key, hint: target[key] ? "On" : "Off",
        run: () => { target[key] = !target[key]; }
    })).concat(sections.map(name => ({
        name: name, id: name, hint: "Settings", run: () => controller.openSettingsSection(name)
    })));
}

function toggle(preferences, id) {
    const pins = Array.from(preferences.pinnedSettings);
    preferences.pinnedSettings = pins.includes(id) ? pins.filter(item => item !== id) : pins.concat([id]);
}
