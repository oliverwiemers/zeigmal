#!/bin/sh
# Runs the tests. With only the Command Line Tools installed, Swift does not reliably
# find the macros of the Testing library, so their folder is passed explicitly.
set -eu
cd "$(dirname "$0")/.."
swift test -Xswiftc -plugin-path -Xswiftc "$(xcode-select -p)/usr/lib/swift/host/plugins/testing" "$@"
