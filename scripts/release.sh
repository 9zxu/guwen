#!/bin/sh
# Release a version: bump the version, build the dmg, tag, publish the GitHub release, and bump the Homebrew cask.
# Usage: scripts/release.sh <version> <notes.md>
# TAP points at the homebrew-tap checkout; defaults to ../homebrew-tap. DEVELOPER_DIR defaults to Xcode.app.
set -e
cd "$(dirname "$0")/.."
VERSION=${1:?usage: scripts/release.sh <version> <notes.md>}
NOTES=${2:?usage: scripts/release.sh <version> <notes.md>}
TAP=${TAP:-../homebrew-tap}
export DEVELOPER_DIR=${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}
CASK="$TAP/Casks/guwen.rb"

[ -z "$(git status --porcelain)" ] || { echo "guwen has uncommitted changes" >&2; exit 1; }
[ -z "$(git -C "$TAP" status --porcelain)" ] || { echo "$TAP has uncommitted changes" >&2; exit 1; }
[ -f "$CASK" ] || { echo "missing $CASK" >&2; exit 1; }
! git rev-parse -q --verify "refs/tags/v$VERSION" >/dev/null || { echo "tag v$VERSION exists" >&2; exit 1; }
[ -f "$NOTES" ] || { echo "missing $NOTES" >&2; exit 1; }

# Bump the version and regenerate the Xcode project.
BUILD=$(sed -n 's/^    CURRENT_PROJECT_VERSION: "\(.*\)"/\1/p' project.yml)
sed -i '' -e "s/^    MARKETING_VERSION: \".*\"/    MARKETING_VERSION: \"$VERSION\"/" \
  -e "s/^    CURRENT_PROJECT_VERSION: \".*\"/    CURRENT_PROJECT_VERSION: \"$((BUILD + 1))\"/" project.yml
xcodegen -q

# Build an ad-hoc signed Release app and package it.
xcodebuild -quiet -project Guwen.xcodeproj -scheme Guwen -configuration Release -destination generic/platform=macOS -derivedDataPath build build
STAGE=build/dmg
rm -rf "$STAGE"
mkdir -p "$STAGE" dist
cp -R build/Build/Products/Release/Guwen.app "$STAGE/"
ln -s /Applications "$STAGE/Applications"
DMG="dist/Guwen-$VERSION.dmg"
rm -f "$DMG"
hdiutil create -quiet -volname 古文筆記 -srcfolder "$STAGE" -format UDZO "$DMG"
SHA=$(shasum -a 256 "$DMG" | cut -d' ' -f1)

git commit -q -m "chore: release v$VERSION" -- project.yml Guwen.xcodeproj
git push -q
git tag "v$VERSION"
git push -q origin "v$VERSION"
gh release create "v$VERSION" "$DMG" --title "v$VERSION" --notes-file "$NOTES"

git -C "$TAP" pull -q --ff-only
sed -i '' -e "s/^  version \".*\"/  version \"$VERSION\"/" -e "s/^  sha256 \".*\"/  sha256 \"$SHA\"/" "$CASK"
git -C "$TAP" commit -q -m "feat(guwen): update to v$VERSION" -- Casks/guwen.rb
git -C "$TAP" push -q
echo "Released v$VERSION. Update with: brew update && brew upgrade --cask guwen"
