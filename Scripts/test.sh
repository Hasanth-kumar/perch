#!/bin/zsh
# Runs the unit tests. Extra arguments go to `swift test`, e.g. Scripts/test.sh --filter IslandCoreTests
#
# With only the Command Line Tools installed, incremental builds lose the test macro plugin,
# so its location is passed explicitly. Xcode does not need this.
set -e
cd "${0:A:h}/.."
flags=()
plugins="$(xcode-select -p)/usr/lib/swift/host/plugins/testing"
if [[ -d "$plugins" ]]; then flags=(-Xswiftc -plugin-path -Xswiftc "$plugins"); fi
exec swift test --scratch-path "${PERCH_BUILD_DIR:-.build}" "${flags[@]}" "$@"
