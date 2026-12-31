# Musica 1.1.0

An update to Musica, the offline music player by **weo sikho fuzile**.

- Resume long mixes, jump to chapters, loop a section with A–B repeat, or change playback speed while preserving pitch. Waveform progress bars are optional and off by default.
- Press **Ctrl+K** to find commands and pin frequently used settings.
- Explore your collection with **Daily mix**, **Artist radio**, and monthly or yearly listening summaries.
- Organize separate libraries, find duplicates by audio fingerprint, and schedule daily backups.
- In **Settings → Artist credits**, select **Ampersand &** to split shared credits into clickable artist names. Leave it off for band names that contain `&`.
- Check decoder CPU use, memory, buffer health and interruptions in **Audio diagnostics**.
- On Windows, Musica now keeps library data and shared artwork under `%LOCALAPPDATA%\Musica`. If Musica finds an older library in `C:\HKEY_CURRENT_USER\Software\Musica`, it offers to copy it into your profile.

Download a built package under **Assets**:

- **Windows 10/11 x64:** extract the entire Windows ZIP and open `bin/musicplayer.exe`. Windows may need the [Microsoft Visual C++ x64 runtime](https://aka.ms/vs/17/release/vc_redist.x64.exe).
- **Linux AppImage (x86_64)** — Download the `.AppImage`, allow execution in the file properties, then double-click it.
- **Linux archive (x86_64)** — If FUSE is unavailable, extract the Linux `.tar.gz` and run `Musica` from the extracted folder.

ARM packages are not included. The source archive matches this release, and `SHA256SUMS.txt` lists the download checksums. See the [README](https://github.com/red-outrunner/Musiqa/blob/v1.1.0/README.md) for the short usage guide.

Playback integration checks run on Linux with an audio output. Runners without an audio device skip those checks; software mixer and packaging checks still run.
