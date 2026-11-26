#!/bin/zsh
# Local UI tests (UITests/): the pagers and their page indicators, keys and rotation.
# The app runs offline with the data in UITests/Fixtures, so no network is needed.
#
#   scripts/ui-test.sh                       first available iPhone and iPad simulators
#   scripts/ui-test.sh <udid> [<udid> ...]   these simulators
#
# Simulator suites run locally only (see AGENTS.md); CI only compiles the tests.
# Run nothing heavy at the same time: reader mode gives up after 12 s, and on a busy Mac the
# article can miss that ("Timed out waiting for story 1 with its article"). A freshly booted
# simulator is also slow for the first tests.
set -euo pipefail

cd "$(git -C "$(dirname "$0")" rev-parse --show-toplevel)"

# xcrun simctl needs Xcode, not only the Command Line Tools.
if [[ -z "${DEVELOPER_DIR:-}" && "$(xcode-select -p)" == *CommandLineTools* ]]; then
  export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi

devices=("$@")
if (( ${#devices} == 0 )); then
  for family in iPhone iPad; do
    udid=$(xcrun simctl list devices available \
      | grep -m1 -E "^ +$family " \
      | grep -oE '[0-9A-F]{8}(-[0-9A-F]{4}){3}-[0-9A-F]{12}' || true)
    if [[ -z "$udid" ]]; then
      echo "No available $family simulator. Create one in Xcode, or pass UDIDs." >&2
      exit 1
    fi
    devices+=("$udid")
  done
fi

failed=0
for udid in "${devices[@]}"; do
  name=$(xcrun simctl list devices | grep "$udid" | sed -E 's/^ +//; s/ \(.*//')
  echo "UI tests on $name ($udid)"
  log=$(mktemp -t hjkl-ui-test)
  if ! xcodebuild test -project Hjkl.xcodeproj -scheme Hjkl -destination "id=$udid" \
    -derivedDataPath build/ui-tests >"$log" 2>&1; then
    failed=1
  fi
  # One line per test, plus failures and build errors; the full log stays in $log.
  grep -E "^Test Case .*(passed|failed)|: error: |\*\* TEST" "$log" | sed -E 's/^Test Case .*\.([a-zA-Z]+)\]. /  \1 /' || true
  echo "  Full log: $log"
done
exit $failed
