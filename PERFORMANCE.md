# Musica performance measurements

Development measurements after 1.0.1, recorded on 22 November 2026. Timings vary with hardware, Qt, operating-system caches, and library content.

## Local reference run

Fedora Linux 44, Intel Core i5-1334U, x86_64, Qt 6.11.2, Release build. The startup check used Qt's offscreen platform and software renderer with an isolated, empty library.

| Startup/process measurement | Recorded value |
| --- | ---: |
| Launch to first displayed frame | 651 ms |
| Resident memory, including shared library pages | 179.7 MiB |
| Idle app-process CPU over a 2.95-second sample | 0.12% of one CPU core |

CPU and memory counters describe the Musica process. External decoder subprocesses have their own resource usage. These startup measurements use an empty profile; library page queries are measured separately below.

## Synthetic large-library queries

The desktop test creates a temporary SQLite library with cached metadata, reopens it, searches and sorts songs, and fetches 100 widely spaced metadata pages. Fixture creation is outside the reported query timings.

| Songs | Title sort | Exact-title search | 100 page fetches | Cached track records afterward |
| ---: | ---: | ---: | ---: | ---: |
| 10,000 | 6 ms | 2 ms | 57 ms | 144 |
| 50,000 | 30 ms | 12 ms | 59 ms | 144 |

The cache count covers this one model. Other views, artwork, and audio buffers have separate caches. Gesture scrolling has separate functional UI tests; these timings describe metadata fetches. Battery-life, rendered frame-rate, physical sleep/Bluetooth, and NVDA/Orca measurements require real-device checks.

## Battery saver

Choose **Off**, **On battery power**, or **Always** in **Settings → Laptop and performance**. Automatic mode uses desktop power notifications when available.

- Decorative color transitions and new artwork-accent analysis are reduced.
- Periodic playback-position snapshots are limited to five per second.
- Audible-listening progress notifications are limited to ten per second. Pause, resume, seek, and finish boundaries remain immediate.
- Audio mixing, crossfade timing, and scrolling keep their normal scheduling.
- Process measurements refresh only while their settings section is visible. Measurements stay on the computer.

## Reproduce

Run the CMake-discovered `musica_desktop` and `musica_startup_measurement` checks using your CMake test integration. Query measurements appear as `PERFORMANCE` records in the desktop test output; the startup check writes `build/test-results/startup-metrics.json`.

For a standalone startup measurement, launch the built application with `--benchmark report.json`. It creates a temporary empty profile, samples startup and idle resource use, writes JSON, and exits. Normal settings and music remain in their existing profile.

To inspect a real collection, open **Settings → Laptop and performance**. Use the operating system's process monitor to include decoder subprocesses when measuring complete playback resource use.

## Playback buffering and writes

Each active decoder keeps up to 20 seconds of 32-bit floating-point PCM in memory. At 48 kHz stereo the audio occupies up to 7.68 MB per track. The player creates no temporary PCM files. Decoder processes, pipe buffers and the output device use additional memory.

Playback starts as soon as samples arrive. The decoder initially fills about two seconds, then gradually builds up to 17 seconds ahead of the mixer. It waits when the buffer is full or playback pauses. Brief CPU spikes can still occur during decoder startup. Rapid track changes and seeks share a 45 ms delay before a new decoder starts, and replacing a track cancels its decoder.

For gapless playback and automatic crossfades, the player normally starts buffering the next track eight seconds before the planned transition. Enabling crossfade on manual skips prepares the first two seconds earlier so a skip can start a fade immediately. During a fade, both tracks refill independently.

Seeks reuse samples in the buffer. For other positions in local files, the player asks FFmpeg to seek directly to the requested timestamp. Without the FFmpeg executable, the Qt decoder reads and discards the prefix, so long seeks can take longer and use more CPU.

Waveforms are off by default. While disabled, the player skips waveform measurement and rendering and cancels any full-track analysis. When enabled, the waveform uses 768 one-byte levels per track measured from the samples already entering the buffer. Unread sections stay blank. Opening Now Playing does not start another decoder. Requesting a full waveform starts a separate FFmpeg process that analyzes mono audio at 8 kHz, with input limited to 40 times playback speed. This can temporarily raise CPU usage. Changing tracks cancels analysis. Up to 64 completed analyses are cached in memory for this session. No waveform files are written.

Queue position and listening history have 30-second periodic checkpoints. Queue edits, qualified plays and normal shutdown can also trigger saves. A crash may lose the latest interval of progress. The playback state file includes all saved queues and history, so larger histories can increase the size of each save.

Changing speed or silence skipping reopens the decoder at the current timestamp. The rolling window stays bounded in output frames. A–B repeat limits further prefetch to the end of the selection. A loop longer than the retained audio window may need to seek and refill on each pass.

Loudness analysis is started explicitly in Audio output. It uses a single background FFmpeg process at a time with a 30× input rate limit. Results are keyed by the local URL and checked against file size and modification time. Chapter probing runs only when the chapters panel is opened.

### Playback startup comparison

On 23 December 2026, two local runs per build used a fresh profile, Qt's offscreen software renderer and a queue of three identical ten-minute silent MP3s (44.1 kHz stereo, 128 kb/s). The measurement covers the first four seconds after FFmpeg appeared. It sums user and system CPU time for the player and its live and exited children across all cores.

| Measurement | Previous engine | Rolling buffer |
| --- | ---: | ---: |
| Combined CPU seconds | 13.65–14.88 | 0.67–0.74 |
| PCM produced | 460.8 MB | About 3.7 MB |
| Songs decoded during the sample | 2 | 1 |

The previous engine completed both songs during the sample. The rolling buffer decoded only the beginning of the first song. CPU seconds measure work across cores and can exceed elapsed time. These results describe startup on one machine before the waveform display was added. Peak CPU percentage, physical disk writes and battery life were not measured.
