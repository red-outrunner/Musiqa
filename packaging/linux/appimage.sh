#!/usr/bin/env bash
set -euo pipefail

appdir=${1:?Pass the extracted Musica Linux package directory}
version=${2:?Pass the release version}
tools=${3:?Pass the directory containing appimagetool and the x86_64 runtime}
mkdir -p dist
image="$PWD/dist/Musica-$version-x86_64.AppImage"

# Use the same launcher as the tarball. A desktop integration tool may
# hide the entry if TryExec expects musicplayer to be installed globally.
test -x "$appdir/Musica"
ln -sfn Musica "$appdir/AppRun"
sed -i '/^TryExec=/d' "$appdir/usr/share/applications/musica.desktop"
ARCH=x86_64 VERSION="$version" APPIMAGE_EXTRACT_AND_RUN=1 \
    "$tools/appimagetool-x86_64.AppImage" --runtime-file "$tools/runtime-x86_64" \
    "$appdir" "$image"

# Hosted CI runners need to exercise the actual AppImage without a FUSE mount.
profile=$(mktemp -d)
trap 'rm -rf "$profile"' EXIT
unset LD_LIBRARY_PATH QT_PLUGIN_PATH QT_QPA_PLATFORM_PLUGIN_PATH QML2_IMPORT_PATH QML_IMPORT_PATH
export QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software APPIMAGE_EXTRACT_AND_RUN=1
export XDG_CONFIG_HOME="$profile/config" XDG_CACHE_HOME="$profile/cache" XDG_DATA_HOME="$profile/data"
test "$("$image" --version)" = "Musica $version"
"$image" --smoke-test
