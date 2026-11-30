#!/bin/sh
# Builds a launcher for an Exec Room you run from a clone: the same app (window, Dock icon, menu, Quit that stops
# every agent run, Show Log), but it starts `node room-server.js` in your clone, with that clone's own settings,
# data and port, as `npm run room` in a terminal does. Nothing of the clone is copied into it: it always runs what
# is checked out there, so after pulling changes, Quit and open it again.
#
#   CODE_DIR=~/exec-room scripts/build-launcher.sh
#
# CODE_DIR   the clone (a folder with room-server.js). Required.
# NAME       the launcher's name in the Dock and the menu (default "Exec Room (clone)"). Give each clone its own.
# BUNDLE_ID  its macOS id (default derived from NAME). Different from the downloadable app's, so the two never share
#            preferences, and can run side by side on different ports.
# NODE       the Node to run it with (default: the `node` on your PATH now; at least version 22).
# SIGN_ID    a "Developer ID Application: …" certificate, or "-" (default) to sign it for this Mac only.
#
# It is built for this Mac's own processor, Apple silicon or Intel, and runs natively on it, never through Rosetta.
# Unlike the downloadable app, a launcher works on Intel Macs too: it brings no Node of its own, and Sparkle's
# framework has both.
#
# The launcher stays on the Mac it was built on: it names a folder and a Node there. It has no updates of its own.
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
VERSION=$(sed -n 's/^version: *//p' "$ROOT/exec-room.ref")
NAME=${NAME:-Exec Room (clone)}
slug=$(printf '%s' "$NAME" | tr '[:upper:]' '[:lower:]' | tr -cs 'a-z0-9' '-' | sed 's/^-//;s/-$//')
BUNDLE_ID=${BUNDLE_ID:-nu.andrs.exec-room.launcher.$slug}
SIGN_ID=${SIGN_ID:--}
# The processor itself, not `uname -m`, which says x86_64 in a terminal that runs through Rosetta.
if [ "$(sysctl -n hw.optional.arm64 2>/dev/null || echo 0)" = 1 ]; then ARCH=arm64; else ARCH=x86_64; fi
APP="$ROOT/build/$NAME.app"

fail() { echo "build-launcher: $*" >&2; exit 1; }

[ -n "${CODE_DIR:-}" ] || fail "set CODE_DIR to your clone of Exec Room"
CODE_DIR=$(cd "$CODE_DIR" 2>/dev/null && pwd) || fail "the folder isn't there"
[ -f "$CODE_DIR/room-server.js" ] || fail "$CODE_DIR has no room-server.js: give the folder of your clone"
[ -d "$CODE_DIR/node_modules" ] || fail "$CODE_DIR has no node_modules: run npm install there first"
NODE=${NODE:-$(command -v node || true)}
[ -n "$NODE" ] && [ -x "$NODE" ] || fail "no node found: set NODE to its full path"
NODE=$(cd "$(dirname "$NODE")" && pwd)/$(basename "$NODE")
major=$("$NODE" -p 'process.versions.node.split(".")[0]')
[ "$major" -ge 22 ] || fail "$NODE is Node $major; Exec Room needs 22 or later"
[ "$BUNDLE_ID" != "nu.andrs.exec-room" ] || fail "BUNDLE_ID must differ from the downloadable app's"

echo "build-launcher: the program"
swift build --package-path "$ROOT" -c release --arch "$ARCH" >/dev/null
BIN=$(swift build --package-path "$ROOT" -c release --arch "$ARCH" --show-bin-path)/ExecRoom

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Frameworks"
cp "$BIN" "$APP/Contents/MacOS/ExecRoom"
install_name_tool -add_rpath "@executable_path/../Frameworks" "$APP/Contents/MacOS/ExecRoom"

# The app's Info.plist with the launcher's name and id, the clone and the Node it runs, and no updates.
plist="$APP/Contents/Info.plist"
sed -e "s/@VERSION@/$VERSION/g" -e "s|@FEED_URL@||g" "$ROOT/Resources/Info.plist" > "$plist"
pb() { /usr/libexec/PlistBuddy -c "$1" "$plist"; }
pb "Set :CFBundleName $NAME"
pb "Set :CFBundleDisplayName $NAME"
pb "Set :CFBundleIdentifier $BUNDLE_ID"
for key in SUFeedURL SUPublicEDKey SUEnableAutomaticChecks SUScheduledCheckInterval; do pb "Delete :$key"; done
pb "Add :ExecRoomCodeFolder string $CODE_DIR"
pb "Add :ExecRoomNode string $NODE"

# The program links Sparkle, so it comes along (without its XPC services), though a launcher never updates.
sparkle="$ROOT/.build/artifacts/sparkle/Sparkle/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework"
[ -d "$sparkle" ] || fail "Sparkle.framework isn't in .build/artifacts: run \`swift package resolve\`"
ditto "$sparkle" "$APP/Contents/Frameworks/Sparkle.framework"
rm -rf "$APP/Contents/Frameworks/Sparkle.framework/Versions/B/XPCServices" "$APP/Contents/Frameworks/Sparkle.framework/XPCServices"

echo "build-launcher: the icon, the clone's own mark in the launcher's colours with a folder badge"
"$ROOT/scripts/make-icon.sh" "$CODE_DIR/public/mark.svg" "$APP/Contents/Resources/AppIcon.icns" launcher

# A signature for this Mac only can't use the hardened runtime: macOS would then refuse to load Sparkle (see
# build-app.sh). With a Developer ID everything is signed by the same developer, so it can.
if [ "$SIGN_ID" = "-" ]; then stamp=""; else stamp="--options runtime --timestamp"; fi
sparkle_in="$APP/Contents/Frameworks/Sparkle.framework"
for part in "$sparkle_in/Versions/B/Autoupdate" "$sparkle_in/Versions/B/Updater.app" "$sparkle_in" "$APP"; do
    codesign --force --sign "$SIGN_ID" $stamp "$part"
done
codesign --verify --strict --deep "$APP" || fail "the signature doesn't check out"

echo "build-launcher: $APP"
echo "build-launcher: runs $CODE_DIR with $NODE (Node $major), for $ARCH. Move it to Applications, or anywhere, and open it."
