#!/bin/zsh
# Regenerates FleetPulse.xcodeproj and App/Info.plist from project.yml.
#
# XcodeGen is built from source with SwiftPM at a pinned release tag into .tools/ (git-ignored). Nothing
# is installed system-wide and no prebuilt binary is downloaded. The first run needs network access to
# clone XcodeGen and its SwiftPM dependencies; later runs reuse .tools/.
set -euo pipefail

XCODEGEN_TAG="2.49.1"
XCODEGEN_COMMIT="9a5e725b6f576216344d5d8f90e3ecab26672501"   # what tag $XCODEGEN_TAG pointed to when this was pinned

repo="${0:A:h:h}"
src="$repo/.tools/XcodeGen-$XCODEGEN_TAG"
bin="$src/.build/release/xcodegen"

if [[ ! -x "$bin" ]]; then
  mkdir -p "$repo/.tools"
  if [[ ! -d "$src" ]]; then
    git clone --quiet --depth 1 --branch "$XCODEGEN_TAG" https://github.com/yonaskolb/XcodeGen.git "$src"
  fi
  actual="$(git -C "$src" rev-parse HEAD)"
  if [[ "$actual" != "$XCODEGEN_COMMIT" ]]; then
    echo "XcodeGen $XCODEGEN_TAG resolved to $actual, expected $XCODEGEN_COMMIT. Refusing to build." >&2
    exit 1
  fi
  (cd "$src" && swift build -c release --product xcodegen)
fi

cd "$repo"
"$bin" generate --spec project.yml --project . --use-cache --cache-path .tools/xcodegen-cache
echo "Generated FleetPulse.xcodeproj with XcodeGen $("$bin" --version | sed 's/Version: //')"
