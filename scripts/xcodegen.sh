#!/bin/zsh
# Regenerates the Xcode project with the pinned XcodeGen version.
#
#   <this script>            regenerate from the spec (commit the result)
#   <this script> --check    regenerate and fail if any generated file changed (CI drift check)
#
# Extra arguments go to `xcodegen generate`. The generated project, Info.plists, entitlements
# and shared schemes are committed; the spec stays the source of truth. A matching local
# `xcodegen` is used when present, otherwise the release build is downloaded once and cached.
# Xcode rewrites shared scheme files in its own format when it saves them. The check counts that
# as drift too, because scheme settings (such as the archive configuration) never reach
# project.pbxproj: run this script again before committing.
set -euo pipefail

XCODEGEN_VERSION="2.46.0"
XCODEGEN_SHA256="4d9e34b62172d645eed6457cac13fc222569974098ef4ee9c3368bedf0196806"
SPEC="project.yml"

cd "$(git -C "$(dirname "$0")" rev-parse --show-toplevel)"

check=0
args=()
for arg in "$@"; do
  case "$arg" in
    --check) check=1 ;;
    *) args+=("$arg") ;;
  esac
done

resolve_xcodegen() {
  if command -v xcodegen >/dev/null 2>&1 \
     && [[ "$(xcodegen --version 2>/dev/null)" == "Version: $XCODEGEN_VERSION" ]]; then
    command -v xcodegen
    return
  fi
  local cache="${XCODEGEN_CACHE_DIR:-$HOME/Library/Caches/screamxy-xcodegen}/$XCODEGEN_VERSION"
  local bin="$cache/xcodegen/bin/xcodegen"
  if [[ ! -x "$bin" ]]; then
    local tmp
    tmp="$(mktemp -d)"
    echo "Downloading XcodeGen $XCODEGEN_VERSION" >&2
    curl -sSfL -o "$tmp/xcodegen.zip" \
      "https://github.com/yonaskolb/XcodeGen/releases/download/$XCODEGEN_VERSION/xcodegen.zip"
    echo "$XCODEGEN_SHA256  $tmp/xcodegen.zip" | shasum -a 256 -c - >/dev/null
    mkdir -p "$cache"
    unzip -q -o "$tmp/xcodegen.zip" -d "$cache"
    rm -rf "$tmp"
  fi
  echo "$bin"
}

xcodegen_bin="$(resolve_xcodegen)"
# The content of every tracked and untracked file that git doesn't ignore, so the check also sees
# a change to a file that was already modified before generation.
# Paths that are gone from disk are left out, so any other error is a real one and stops the script:
# without the hashes, the check would compare nothing with nothing and pass.
generated_state() {
  git ls-files -z --cached --others --exclude-standard \
    | while IFS= read -r -d '' file; do
        if [[ -f "$file" ]]; then print -rn -- "$file"$'\0'; fi
      done \
    | xargs -0 shasum -a 256 -- | sort
}
if (( check )); then
  before="$(generated_state)"
fi
"$xcodegen_bin" generate --spec "$SPEC" "${args[@]}"

if (( check )); then
  after="$(generated_state)"
  # Paths whose content differs, appeared or disappeared ("<hash>  <path>", indented by comm).
  changed="$(comm -3 <(print -r -- "$before") <(print -r -- "$after") \
    | sed -E 's/^[[:space:]]*[0-9a-f]+  //' | sort -u)"
  if [[ -n "$changed" ]]; then
    echo "Generated project is out of date with $SPEC. Run $0 and commit the result:" >&2
    print -r -- "$changed" >&2
    git --no-pager diff --stat >&2
    exit 1
  fi
  echo "Generated project matches $SPEC (XcodeGen $XCODEGEN_VERSION)."
fi
