#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/pawshift-tests.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
mkdir -p "${TMPDIR:-/tmp}/pawshift-swift-cache"
xcrun swiftc -swift-version 5 -module-cache-path "${TMPDIR:-/tmp}/pawshift-swift-cache" Sources/PetModel.swift Sources/PetAppearance.swift Sources/CustomPetLibrary.swift Tests/main.swift -o "$TEST_DIR/model-tests"
"$TEST_DIR/model-tests"
