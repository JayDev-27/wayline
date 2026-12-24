#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."
workspace="$(mktemp -d)"
trap 'rm -rf "$workspace"' EXIT
swiftc -O -swift-version 5 \
    Sources/Windowflight/Journey.swift Sources/Windowflight/FlightState.swift \
    Sources/Windowflight/FlightRenderer.swift Sources/Windowflight/LockScreen.swift \
    Tests/EngineChecks.swift -o "$workspace/engine-checks"
"$workspace/engine-checks" "$PWD/Sources/Windowflight/Resources"
