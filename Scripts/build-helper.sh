#!/bin/zsh
# Builds the Now Playing helper into the given folder.
# It needs an arm64e slice, because /usr/bin/perl runs as arm64e, and Swift packages cannot make one.
set -e
source_file="${0:A:h}/../Helper/NowPlayingHelper.m"
mkdir -p "$1"
xcrun clang -dynamiclib -fobjc-arc -Os -Wall -Wextra -Wno-unused-parameter -fvisibility=hidden \
    -arch arm64e -arch arm64 -mmacosx-version-min=26.0 \
    -framework Foundation -framework ImageIO -framework CoreGraphics -framework UniformTypeIdentifiers \
    "$source_file" -o "$1/NowPlayingHelper.dylib"
codesign --force --sign "${PERCH_IDENTITY:--}" "$1/NowPlayingHelper.dylib" 2>/dev/null
