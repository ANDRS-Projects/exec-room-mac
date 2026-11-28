#!/bin/sh
# Writes Sparkle's update list (appcast.xml) for one release to stdout: the version, where its disk image is, its
# size and its signature with the Exec Room update key, the macOS it needs, and a link to its release notes.
#
#   SPARKLE_BIN=/path/to/Sparkle-2.x/bin scripts/appcast.sh <disk image> <version> <download URL> <notes URL>
#
# SPARKLE_BIN  the bin/ folder of Sparkle's release (sign_update). sign_update signs with the key saved in the
#              Keychain as "exec-room" (made with `generate_keys --account exec-room`); the key itself never leaves it.
#
# Every app since 0.1.2 checks the list attached to the latest release, and installs an update only when its
# signature matches the public key in its Info.plist and it is signed by the same Developer ID.
set -eu

[ $# -eq 4 ] || { echo "usage: scripts/appcast.sh <disk image> <version> <download URL> <notes URL>" >&2; exit 1; }
DMG=$1 VERSION=$2 URL=$3 NOTES=$4
[ -f "$DMG" ] || { echo "appcast: $DMG isn't there" >&2; exit 1; }
[ -x "${SPARKLE_BIN:-}/sign_update" ] || { echo "appcast: set SPARKLE_BIN to the bin folder of Sparkle's release" >&2; exit 1; }

# sign_update prints the item's attributes: sparkle:edSignature="…" length="…"
signed=$("$SPARKLE_BIN/sign_update" --account exec-room "$DMG")
case "$signed" in *'sparkle:edSignature="'*'length="'*) ;; *) echo "appcast: sign_update gave no signature" >&2; exit 1 ;; esac
date=$(LC_ALL=C date -u "+%a, %d %b %Y %H:%M:%S +0000")
min=$(sed -n '/LSMinimumSystemVersion/{n;s/.*<string>\(.*\)<\/string>.*/\1/p;}' "$(dirname "$0")/../Resources/Info.plist")

cat <<EOF
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Exec Room for Mac</title>
    <item>
      <title>Exec Room for Mac $VERSION</title>
      <pubDate>$date</pubDate>
      <sparkle:version>$VERSION</sparkle:version>
      <sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>$min</sparkle:minimumSystemVersion>
      <sparkle:releaseNotesLink>$NOTES</sparkle:releaseNotesLink>
      <enclosure url="$URL" $signed type="application/octet-stream"/>
    </item>
  </channel>
</rss>
EOF
