#!/bin/bash
# Checks the map, the trip finder and backups. Works on a Mac or on Linux with swiftc.
set -e; cd "$(dirname "$0")"; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
${SWIFTC:-swiftc} -O -swift-version 5 -o "$T/test" ../ios/Sources/Core.swift ../ios/Sources/Camera.swift main.swift && "$T/test" ../ios/Resources
