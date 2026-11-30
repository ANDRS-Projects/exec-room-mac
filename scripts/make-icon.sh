#!/bin/sh
# Makes the app icon from Exec Room's own mark: public/mark.svg, scaled into Apple's icon grid (824 of 1024 pixels,
# centred), then every size macOS asks for. qlmanage renders the SVG with the system's WebKit.
#
#   scripts/make-icon.sh <path/to/public/mark.svg> <out/AppIcon.icns> [launcher]
#
# Used by scripts/build-app.sh (the mark at the pinned commit) and scripts/build-launcher.sh (the clone's mark, with
# "launcher"). A launcher's icon differs from the app's in colour and shape, so the two can't be mixed up in the
# Dock: navy and cream swap places, the square gets a navy border, and a folder badge sits bottom right.
set -eu

[ $# -eq 2 ] || [ $# -eq 3 ] || { echo "usage: scripts/make-icon.sh <mark.svg> <AppIcon.icns> [launcher]" >&2; exit 1; }
[ -f "$1" ] || { echo "make-icon: $1 isn't there" >&2; exit 1; }
icon_tmp=$(mktemp -d)
trap 'rm -rf "$icon_tmp"' EXIT
python3 - "$1" "$icon_tmp/icon.svg" "${3:-}" <<'PY'
import re, sys
mark = open(sys.argv[1]).read()
inner = re.sub(r"<title>.*?</title>", "", re.search(r"<svg[^>]*>(.*)</svg>", mark, re.S).group(1), flags=re.S)
extra = ""
if sys.argv[3] == "launcher":
    navy, cream = "#1A1A2E", "#F4EFE6"
    inner = inner.replace(f'fill="{navy}"/>', f'fill="{cream}" stroke="{navy}" stroke-width="2.5"/>', 1)  # the square
    inner = inner.replace(f'r="15" fill="{cream}"/>', f'r="15" fill="{navy}"/>', 1)                        # the cream circle
    extra = (f'<circle cx="49" cy="49" r="12" fill="{navy}" stroke="{cream}" stroke-width="2"/>'
             '<path d="M42.5 44.5 h5 l2 2 h7 v9 h-14 z" fill="#C9A227"/>')                                    # folder badge
k = 824 / 60  # the mark's square runs from 2 to 62 in its 64-unit box
open(sys.argv[2], "w").write(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">'
                             f'<g transform="translate({100 - 2 * k:.3f} {100 - 2 * k:.3f}) scale({k:.5f})">{inner}{extra}</g></svg>')
PY
qlmanage -t -s 1024 -o "$icon_tmp" "$icon_tmp/icon.svg" >/dev/null 2>&1
[ -s "$icon_tmp/icon.svg.png" ] || { echo "make-icon: couldn't draw the icon from $1" >&2; exit 1; }
mkdir "$icon_tmp/AppIcon.iconset"
for size in 16 32 128 256 512; do
    sips -z $size $size "$icon_tmp/icon.svg.png" --out "$icon_tmp/AppIcon.iconset/icon_${size}x${size}.png" >/dev/null
    sips -z $((size * 2)) $((size * 2)) "$icon_tmp/icon.svg.png" --out "$icon_tmp/AppIcon.iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$icon_tmp/AppIcon.iconset" -o "$2"
