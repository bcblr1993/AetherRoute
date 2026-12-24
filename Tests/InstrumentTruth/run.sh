#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
python3 Tests/InstrumentTruth/integration.py
python3 Tests/InstrumentTruth/controls.py
python3 Tests/InstrumentTruth/performance.py
tmp=$(mktemp -d)
trap 'rm -f "$tmp/test"; rmdir "$tmp"' EXIT
swiftc -warnings-as-errors Sources/AetherRouteApp/InstrumentMetrics.swift Tests/InstrumentTruth/main.swift -o "$tmp/test"
"$tmp/test"
