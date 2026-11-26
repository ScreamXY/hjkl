#!/bin/zsh
# Local and CI check: core tests, generated-project drift, Release builds for iOS and macOS,
# and a Debug build of the app and the UI tests (compiled, not run).
#
#   scripts/check.sh
#
# The UI tests run locally with scripts/ui-test.sh (see AGENTS.md, "Local validation").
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

echo "Building Debug and UI tests for iOS Simulator"
xcodebuild -project Hjkl.xcodeproj -scheme Hjkl -configuration Debug \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath build/ci \
  CODE_SIGNING_ALLOWED=NO build-for-testing -quiet
