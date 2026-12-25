#!/bin/zsh
# Checks the real island on the real screen.
#   --full-screen       opens a test window in full screen for a few seconds
#   --mission-control   opens and closes Mission Control twice
#   --media             tests media with a player that makes no sound
#   --system            tests volume and brightness with tiny changes, then puts them back
#   --lock-rehearsal    tests the Lock Screen widgets on the desktop, never on the Lock Screen
#   --snapshots <dir>   saves pictures of each state
#   --frames-only       only times opening and closing, without the other checks
set -e -o pipefail
cd "${0:A:h}/.."
build="${PERCH_BUILD_DIR:-.build}"
# The Command Line Tools list folders that do not exist, and the linker warns about each one.
swift build --product IslandChecks --scratch-path "$build" 2>&1 | grep -v "search path"
bin="$(swift build --product IslandChecks --scratch-path "$build" --show-bin-path)"
if (( ${@[(Ie)--media]} )); then
    swift build --product SilentPlayer --scratch-path "$build" 2>&1 | grep -v "search path"
    Scripts/build-helper.sh "$build/helper"
    # macOS only treats it as a player when it is a proper app.
    player="$build/SilentPlayer.app/Contents"
    mkdir -p "$player/MacOS"
    cp "$bin/SilentPlayer" "$player/MacOS/SilentPlayer"
    cp App/SilentPlayer-Info.plist "$player/Info.plist"
    codesign --force --sign - "$build/SilentPlayer.app" 2>/dev/null
    export PERCH_HELPER="${build:A}/helper/NowPlayingHelper.dylib" PERCH_SILENT_PLAYER="${player:A}/MacOS/SilentPlayer"
fi
exec "$bin/IslandChecks" "$@"
