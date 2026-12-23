# Musica 1.0.1

An offline music player for your own music collection, created by **weo sikho fuzile**.

[Download the latest release](https://github.com/red-outrunner/Musiqa/releases/latest)

## Download and open

- **Windows 10/11, Intel or AMD 64-bit:** download the Windows ZIP, extract the whole folder, then open `bin/musicplayer.exe`. Keep the DLLs and folders beside it. Install the [Microsoft Visual C++ x64 runtime](https://aka.ms/vs/17/release/vc_redist.x64.exe) if Windows asks for it.
- **Linux, Intel or AMD 64-bit:** download the Linux archive, extract it, and run `./Musica` inside the extracted folder. See [building from source](./BUILDING.md) if you prefer to compile it yourself.

Choose a built package under **Assets**. The automatic “Source code” downloads are for developers. ARM builds are not provided yet.

## Start listening

1. Open Musica and choose **Add a folder** in the sidebar. Select your music folder and let the first scan finish.
2. Browse **Albums**, **Artists**, **Genres**, or **Folders**, or search for a song.
3. Click a song to play its collection. Use **Play all** or **Shuffle** to start the whole page.
4. Click the cover or song title in the bottom bar to open **Now Playing**. The playback controls move into the page. Fullscreen adds a clock at the bottom.

Library scanning is manual. After adding or moving music on disk, use the scan button to refresh it. Musica remembers your queue and listening position when you close it.

## Everyday controls

- **Queue:** the queue button opens and closes the playing list. Search it, use **×** to remove a song, or clear the search and drag songs to reorder. **Current song** jumps back to the playing track.
- **Multiple queues** let you switch between up to four collections. Starting a fifth replaces the oldest. Use **×** on a queue tab to remove it after confirmation. With one queue left, **×** closes the panel and keeps the queue.
- **Most played** and **Least played** sort songs by qualified plays. Folders, albums and playlists use the sum of their songs’ plays. **Rarely played** includes songs with one to four plays, starting with the least played. Unplayed songs appear in **Never played**.
- **Song menus:** right-click a song or use **⋯** to play next, add to a queue or playlist, share, view information, or edit metadata.
- **Favorites:** click the heart; a red heart marks a favorite. **Most Played** counts a play after at least half the song has been heard.
- **Batch editing:** select songs with their checkboxes, then use the selection toolbar. Metadata and cover edits are written to the audio files.
- **Moving from another player:** open **Settings → Library tools → Import from another player**. Preview an M3U/M3U8, PLS, XSPF, or WPL playlist, optionally match moved files in your music folder, and import the selected songs.
- **Undo:** press **Ctrl+Z** to undo recent queue and playlist changes. File deletion and metadata writes are not covered by this undo.

## Make it yours

- Use the **Library layout** button beside Shuffle to switch between **Automatic**, **Compact**, **Comfortable** and **Gallery**. Gallery keeps your song selection and sort order. You can also change the layout in **Settings → Display and layout**. Switch to a list to drag playlist tracks or resize columns. Default columns fit the window by narrowing the album column, then hiding album and duration when needed. Custom widths can scroll horizontally.
- In **Settings → Appearance**, choose a preset accent or enter a color such as `#7DB7FF`. Choosing a color turns off automatic album accents. You can also toggle the **Now Playing** artwork background and adjust its blur. High contrast hides the background and reduced motion disables the transition. Albums without covers get a landscape and initials based on their name.
- Waveforms are off by default. Enable **Settings → Playback → Show waveforms on playback bars** to see a waveform build as you listen. Turning it off cancels analysis and restores the plain progress bar. To see the entire track before listening through it, use the waveform button beside the **Now Playing** seek bar. This option requires the FFmpeg executable. Press **×** to cancel the analysis. You can seek anywhere while it runs.

Choose **Teal dark**, **Teal light**, **Absolute dark**, **Bohemian light** or **Midnight indigo** in **Settings**. You can also change text size, layout, keyboard shortcuts and audio output. Optional controls include crossfade from **0–70 seconds**, gapless playback, a sleep timer, mono/stereo, and a **5–15 band equalizer**.

In the player’s **More → Gapless / crossfade** menu, enable **Crossfade when skipping** to blend songs when pressing Next. It uses your fade duration and is off by default; automatic crossfade works as usual. If the next song is not buffered yet, it skips normally.

ReplayGain uses existing loudness tags. **Track** checks the song being prepared. **Album** can check other songs on the same album for an album gain tag. **Off** stops the lookup. Artist-credit splitting is optional. No automatic BPM/key analysis or startup library scan runs.

**Settings → Laptop and performance** contains battery saver, pause-on-disconnect, optional resume after sleep, and local startup/RAM/CPU measurements. Playback integrates with Linux MPRIS or Windows media controls. High contrast and larger icon controls are available under **Display and layout**; songs and collections also support keyboard navigation.

See [performance measurements](./PERFORMANCE.md) for the benchmark method and recorded results.

## Useful shortcuts

| Shortcut | Action |
| --- | --- |
| Tab / Shift+Tab | Move focus forward or backward |
| Enter | Open a focused collection, play a song or press a button |
| Space | Play or pause, or activate a focused button |
| Arrow keys on a slider | Adjust volume by 2% or seek by one step |
| Page Up / Page Down on a slider | Adjust volume by 10% or seek by five steps |
| Home / End on a slider | Jump to the start or end of the slider |
| Left / Right | Seek by your chosen 5–30 second step |
| Ctrl+Left / Ctrl+Right | Previous / next song |
| Ctrl+F | Search |
| Ctrl+O | Open audio files |
| Ctrl+, | Settings |
| Alt+Left | Back |
| F11 | Fullscreen Now Playing |
| Escape | Close the current overlay |
| Ctrl+Q | Quit |

You can also drag audio files into the window or choose Musica from your file manager’s **Open with** menu.

## Help and contributing

[Report a problem](https://github.com/red-outrunner/Musiqa/issues) · [Build from source](./BUILDING.md) · [Contribute](./CONTRIBUTING.md)

Licensed under [GPL-3.0-or-later](./LICENSE). Contributions and donations are welcome. See [third-party notices](./THIRD_PARTY_NOTICES.md) for dependency licenses.
