#!/bin/zsh
# Local and CI check: core tests, generated-project drift, and Release builds for iOS and macOS.
#
#   scripts/check.sh
#
# UI checks run locally in the simulator (see AGENTS.md, "Local validation").
set -euo pipefail

cd "$(git -C "$(dirname "$0")" rev-parse --show-toplevel)"

swift test
scripts/xcodegen.sh --check

for destination in 'generic/platform=iOS Simulator' 'generic/platform=macOS'; do
  echo "Building Release for $destination"
  xcodebuild -project Hjkl.xcodeproj -scheme Hjkl -configuration Release \
    -destination "$destination" -derivedDataPath build/ci \
    CODE_SIGNING_ALLOWED=NO build -quiet
done
