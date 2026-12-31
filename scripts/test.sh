#!/bin/bash
# Runs the engine, rules, career, storage and text tests on macOS, without a simulator.
# Optimised build: these tests play whole matches and whole seasons.
set -euo pipefail
cd "$(dirname "$0")/.."
swift test --package-path . -c release -Xswiftc -enable-testing "$@"
