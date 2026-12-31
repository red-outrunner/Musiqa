# Musica 1.1.0

A local music player for your own collection, created by **weo sikho fuzile**. Playback and library browsing work offline. Online artwork lookup is optional.

[Download the latest release](https://github.com/red-outrunner/Musiqa/releases/latest)

## Download and open

- **Windows 10/11, Intel or AMD 64-bit:** download the Windows ZIP, extract the whole folder, then open `bin/musicplayer.exe`. Keep the DLLs and folders beside it. Install the [Microsoft Visual C++ x64 runtime](https://aka.ms/vs/17/release/vc_redist.x64.exe) if Windows asks for it.
- **Linux AppImage (x86_64)** — Download the `.AppImage`, allow execution in the file properties, then double-click it. From a terminal in the download folder, run `chmod +x Musica-1.1.0-x86_64.AppImage` and then `./Musica-1.1.0-x86_64.AppImage`.
- **Linux archive (x86_64)** — If FUSE is unavailable, extract the Linux `.tar.gz` and run `./Musica` inside the extracted folder. See [building from source](./BUILDING.md) if you prefer to compile it yourself.

Choose a built package under **Assets**. The automatic “Source code” downloads are for developers. ARM builds are not provided yet.

### Upgrading on Windows

Windows keeps Musica’s library files and shared artwork cache under `%LOCALAPPDATA%\Musica`. Library profiles keep their own databases and queues. Playback preferences remain in your Windows user registry.

An older build could save library files in a folder named `C:\HKEY_CURRENT_USER\Software\Musica`. On first launch, if Musica detects those files for a previous installation, it offers to copy them to your profile. Choose **Yes** if the files are yours. **No** starts with a new database. **Cancel** exits without importing. Check your songs and queues before cleaning up any old files. The disk folder and the Windows registry are separate.

## Start listening

1. Open Musica and choose **Add a folder** in the sidebar. Select your music folder and let the first scan finish.
2. Browse **Albums**, **Artists**, **Genres**, or **Folders**, or search for a song.
3. Click a song to play its collection. Use **Play all** or **Shuffle** to start the whole page.
4. Click the cover or song title in the bottom bar to open **Now Playing**. The playback controls move into the page. Fullscreen adds a clock at the bottom.

Library scanning is manual. After adding or moving music on disk, use the scan button to refresh it. Musica remembers your queue and listening position when you close it.

## Everyday controls

- In **Settings → Artist credits**, enable **Show individual artists in shared credits** and choose which separators to use. Select **Ampersand &** to give each artist in `Artist A & Artist B` a separate link. Leave it off to keep band names containing `&` together. This setting leaves the audio tags unchanged.
- **Queue:** the queue button opens and closes the playing list. Search it, use **×** to remove a song, or clear the search and drag songs to reorder. **Current song** jumps back to the playing track.
- **Multiple queues** let you switch between up to four collections. Starting a fifth replaces the oldest. Use **×** on a queue tab to remove it after confirmation. With one queue left, **×** closes the panel and keeps the queue.
- **Most played** and **Least played** sort songs by qualified plays. Folders, albums and playlists use the sum of their songs’ plays. **Rarely played** includes songs with one to four plays, starting with the least played. Unplayed songs appear in **Never played**.
- **Song menus:** right-click a song or use **⋯** to play next, add to a queue or playlist, share, view information, or edit metadata.
- **Favorites:** click the heart; a red heart marks a favorite. **Most Played** counts a play after at least half the song has been heard.
- **Batch editing:** select songs with their checkboxes, then use the selection toolbar. Metadata and cover edits are written to the audio files.
- **Moving from another player:** open **Settings → Library tools → Import from another player**. Preview an M3U/M3U8, PLS, XSPF, or WPL playlist, optionally match moved files in your music folder, and import the selected songs.
- **Undo:** press **Ctrl+Z** to undo recent queue and playlist changes. File deletion and metadata writes are not covered by this undo.

## Discover your collection

Open **Discover** in the sidebar and use the top menu to switch tools. You can also find each tool with **Ctrl+K**.

- **Daily mix** uses favorite songs, play counts, artist and genre listening time, and a daily selection that favors less recent plays. **Rediscover** brings back former favorites and repeat listens after 30 days. **Forgotten favorites** lets you choose 30–90 days, including favorites without a recorded play.
- Start **Artist radio** from a song’s menu. Suggestions come from matching artists, genres and custom tags in this library. **Smart queue** suggests up to six songs outside the current queue. Turn on **Suggest songs when the queue ends** to see them when playback ends. Suggestions wait for you to press Play.
- **On this day** looks up the same date last year. **Listening personality** ranks genres, artists, songs and days of the week. **Musica Wrapped** covers a month or a calendar year. Use **Periods back** to view earlier months or years. Musica retains daily totals for the current year and the previous two calendar years. Earlier versions kept only 90 days, so some summaries will be partial.
- Play a mix, append it to your queue or save a copy as a regular playlist.

## Organize and protect your library

- **Custom tags** works from a song’s menu or the selected songs menu. Enter comma-separated names such as Chill, Workout, Deep House or Driving. Use the plus to add them or the × to remove them. Tags stay in the library. Choose a tag in Discover to play matching songs.
- **Playlist folders** lets you create folders and move playlists under a folder or another playlist. The first selector chooses the item, and the second chooses the destination. Playing a parent includes its children, with each song included once. Removing a folder moves its contents up one level.
- **Missing artwork** lists tracks without a usable cover. Select a song to choose a local image or press **Find online**. With an embedded MusicBrainz release group ID, the app requests an image from [Cover Art Archive](https://musicbrainz.org/doc/Cover_Art_Archive/API). Otherwise it sends the artist and album to [MusicBrainz](https://musicbrainz.org/doc/MusicBrainz_API/Search) to find candidates. Artwork requests can redirect to the Internet Archive. Audio files stay on your device.
- In **Edit metadata & cover**, choose **Suggest corrections** to compare current tags with local suggestions based on filenames, formatting and library details. **Apply** fills the editor. Only **Save to file** writes the changes or embeds the previewed artwork.
- In **Settings → Library tools → Find duplicate files**, choose **Exact copies** for byte-identical files or **Audio fingerprints** to compare the first two minutes of recordings of similar duration. Fingerprinting runs locally with FFmpeg and Chromaprint. Short or uninformative clips may be skipped. Review possible matches individually. Only exact matches offer bulk removal.
- **Recently deleted** records up to 500 songs and playlists deleted through Musica. Audio remains in the system Trash until restored or emptied. On systems that hide Trash paths, restore the original file using the system first, then choose **Restore** in Musica. Recovery never replaces a file at the original path.
- **Libraries & backups** lets you create a separate collection with its own music sources, playlists, tags, favorites, history and queues. Switching libraries saves the current session and reopens Musica. Shared audio files still reflect edits or deletions made in another library.
- Daily automatic backups are off by default. Enable them and choose a folder to save a snapshot once per day while the app is open. The seven latest snapshots created there through this panel are retained. These backups include library data, queues and preferences. Back up your audio files separately.

## Listening shortcuts

- Press **Ctrl+K** or choose **More → Command palette** to find playback actions and settings. Type a few words, use ↑ and ↓ to choose a result, then press Enter. Change the shortcut in **Settings → Keyboard shortcuts**.
- Click the pin beside a setting in the palette or beside the section selector in **Settings**. Pins appear first in the palette and in the **Pinned** menu in Settings. Click the pin again to remove it.
- Middle-click a song to append it to the active queue without interrupting playback. The queue shows the time left and an estimated finish based on speed, saved mix positions and crossfades. While paused it assumes playback starts now. Repeat modes indicate when there is no fixed end.
- Click elapsed time to switch between elapsed and remaining time in both player views. Scroll over either speaker icon to adjust the volume in 5% steps.
- Double-click the player artwork to enter or leave fullscreen. In **Now Playing**, choose **Distraction-free listening** for artwork, title, artist and a slim progress bar. Move the pointer to reveal controls. Press **Esc** to return.
- **Now Playing** and **Song info** show the source format, sample rate and bit depth or bitrate when available. A progress strip on the cover marks unfinished long mixes when resume is enabled. Hover over the cover to see the saved time and percentage.

## Long mixes and playback

- Open **Now Playing → Chapters** to jump to a cue point or add a named bookmark at the current time or a typed timestamp. Musica checks for a matching `.cue` file beside the recording, then embedded chapters. **Open .cue** links another sheet to this recording. Multi-file sheets use the matching audio filename. Embedded chapters need `ffprobe`.
- Select **1×** in Now Playing or **More → Speed and A–B repeat** in the bottom player. Play or seek to the beginning of a passage and press **Set A**. Move at least 0.25 seconds ahead and press **Set B**. **Clear** or seek outside the range to end the loop.
- Choose a speed from **0.5× to 2×** in the same panel. FFmpeg preserves pitch and the timeline uses the original recording’s timestamps. Speed resets to 1× on launch.
- **Settings → Playback** remembers separate positions for tracks of at least 10 minutes by default. The first five seconds and last ten seconds count as a fresh start. Press Previous after resuming to start over. A restored queue keeps its own position.
- Enable **Smart shuffle** in **Settings → Playback** to space out artists and albums and put recently heard songs last. Set the history window from 1 to 90 days. Songs stay in the queue even when repeats are unavoidable.
- **Skip silence** in **Settings → Playback** is optional. It looks for quiet edges of at least 150 ms, keeps a small margin around the sound and skips up to 12 seconds per edge at normal speed. Pauses inside the track are preserved.

## Output devices and loudness

**Settings → Audio output** can remember Musica’s volume and equalizer separately for each device reported by the operating system. Enable this option and adjust each output once. Devices sharing a single system output identifier also share a profile.

For untagged files, select the current queue, visible songs or selected songs and press **Analyze**. Open **Songs** without filters first to analyze your library. The optional background scan uses FFmpeg, skips files with ReplayGain tags or current measurements, and can be canceled. It leaves music files unchanged. Choose **Track** or **Album** to apply normalization. Track and album tags take priority over saved measurements. **Off** leaves the original levels in place.

## Make it yours

- Use the **Library layout** button beside Shuffle to switch between **Automatic**, **Compact**, **Comfortable** and **Gallery**. Gallery keeps your song selection and sort order. You can also change the layout in **Settings → Display and layout**. Switch to a list to drag playlist tracks or resize columns. Default columns fit the window by narrowing the album column, then hiding album and duration when needed. Custom widths can scroll horizontally.
- In **Settings → Appearance**, choose a preset accent or enter a color such as `#7DB7FF`. Choosing a color turns off automatic album accents. Turn on **Show album artwork behind Now Playing** and drag **Background blur** to preview the effect. The foreground cover stays sharp. High contrast hides the background and reduced motion disables the transition. Albums without covers get a landscape and initials based on their name.
- Waveforms are off by default. Enable **Settings → Playback → Show waveforms on playback bars** to see a waveform build as you listen. Turning it off cancels analysis and restores the plain progress bar. To see the entire track before listening through it, use the waveform button beside the **Now Playing** seek bar. Press **×** to cancel the analysis. You can seek anywhere while it runs.

Choose **Teal dark**, **Teal light**, **Absolute dark**, **Bohemian light** or **Midnight indigo** in **Settings**. You can also change text size, layout, keyboard shortcuts and audio output. Optional controls include crossfade from **0–70 seconds**, gapless playback, a sleep timer, mono/stereo, and a **5–15 band equalizer**.

In the player’s **More → Gapless / crossfade** menu, enable **Crossfade when skipping** to blend songs when pressing Next. It uses your fade duration and is off by default; automatic crossfade works as usual. If the next song is not buffered yet, it skips normally.

Artist-credit splitting is optional. No automatic BPM/key analysis or startup library scan runs.

**Settings → Laptop and performance** includes an audio diagnostics dashboard. Press **Ctrl+K** and search for **Audio diagnostics** to check decoder CPU use, memory, seconds buffered and interruptions. The dashboard also shows how many songs the last rescan processed, reused and removed.

- Rescans check for new, changed and missing files, including folder artwork. The first scan after upgrading records the cache information for later scans.
- **Settings → Artwork cache** sets the shared memory budget for covers, placeholders and blurred backgrounds. The default is 32 MiB. Set it to 0 to disable retention. Images currently displayed still need memory.
- On battery power, loudness, full waveform and duplicate scans stop automatically. You can restart them on external power. This works independently of the battery saver setting when power monitoring is available.
- Minimizing Musica reduces visual updates while playback, sleep timers, listening history and desktop controls continue to work.

**Settings → Laptop and performance** also contains battery saver, pause-on-disconnect and optional resume after sleep. Playback integrates with Linux MPRIS or Windows media controls. High contrast and larger icon controls are available under **Display and layout**; songs and collections also support keyboard navigation.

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
