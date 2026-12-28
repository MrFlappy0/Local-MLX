#!/bin/sh
# Render an HTML scene with headless Chrome. The page receives ?w=&h= (and &t= for video).
#   render.sh still scene.html WIDTH HEIGHT out.png [query]
#   render.sh video scene.html WIDTH HEIGHT SECONDS out.mp4 [query]     30 fps; long ones: run in background
# MUSIC=file.m4a adds a licensed soundtrack. WIDTH >= 500, video sizes even.
set -eu
CHROME="${CHROME:-/Applications/Google Chrome.app/Contents/MacOS/Google Chrome}"
die() { echo "$1" >&2; exit 1; }
enc() { printf %s "$1" | sed -e 's/%/%25/g' -e 's/ /%20/g' -e 's/#/%23/g' -e 's/?/%3F/g'; }
shot() { # out url
  rm -f "$1"
  perl -e 'alarm 60; exec @ARGV' "$CHROME" --headless=new --disable-gpu --hide-scrollbars --allow-file-access-from-files \
    --force-device-scale-factor=1 --window-size="$W,$H" --virtual-time-budget=3000 --screenshot="$1" "$2" >/dev/null 2>&1 || true
  [ -s "$1" ] || die "render failed: $2"
}
if [ "${1:-}" = frame ]; then # internal: one video frame
  W=$4 H=$5; t=$(awk -v i="$6" 'BEGIN { printf "%.4f", i / 30 }')
  shot "$2/$(printf %05d "$6").png" "$3&t=$t"; exit 0
fi
[ $# -ge 5 ] || die "usage: see header of $0"
mode=$1 W=$3 H=$4
[ -f "$2" ] || die "scene not found: $2"
[ "$W" -ge 500 ] || die "width must be >= 500 (Chrome lays out narrower pages at 500)"
url="file://$(enc "$(cd "$(dirname "$2")" && pwd)/$(basename "$2")")?w=$W&h=$H"
case $mode in
  still) shot "$5" "$url${6:+&$6}" ;;
  video)
    [ $((W % 2)) -eq 0 ] && [ $((H % 2)) -eq 0 ] || die "video sizes must be even"
    frames=$(mktemp -d); trap 'rm -rf "$frames"' EXIT
    n=$(awk -v s="$5" 'BEGIN { print int(s * 30) }')
    awk -v n="$n" 'BEGIN { for (i = 0; i < n; i++) print i }' |
      xargs -P "${JOBS:-6}" -I{} "$0" frame "$frames" "$url${7:+&$7}" "$W" "$H" {}
    if [ -n "${MUSIC:-}" ]; then
      ffmpeg -v error -y -framerate 30 -i "$frames/%05d.png" -i "$MUSIC" -af apad -t "$5" -c:a aac -c:v libx264 -crf 17 -pix_fmt yuv420p -movflags +faststart "$6"
    else
      ffmpeg -v error -y -framerate 30 -i "$frames/%05d.png" -c:v libx264 -crf 17 -pix_fmt yuv420p -movflags +faststart "$6"
    fi ;;
  *) die "mode: still | video" ;;
esac
