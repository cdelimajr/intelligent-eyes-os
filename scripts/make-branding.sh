#!/usr/bin/env bash
# Gumagawa ng PNG na logo, wallpaper, boot images mula sa SVG sa branding/.
# Gamit: scripts/make-branding.sh <output-dir>
set -euo pipefail
SRC="$(cd "$(dirname "$0")/../branding" && pwd)"
OUT="${1:?output dir}"
mkdir -p "$OUT"

svg() { rsvg-convert -w "$2" -h "$3" "$SRC/$1" -o "$OUT/$4"; }

svg delima-logo.svg 256 256 delima-logo.png
svg delima-logo.svg 128 128 delima-logo-128.png
svg delima-logo.svg 48 48 delima-logo-48.png
svg delima-wallpaper.svg 1920 1080 delima-wallpaper.png
svg delima-wallpaper.svg 3840 2160 delima-wallpaper-4k.png
svg delima-wordmark.svg 560 120 delima-wordmark.png
cp "$SRC"/delima-logo.svg "$SRC"/delima-start.svg "$SRC"/delima-wallpaper.svg "$OUT/"

# GRUB background (madilim para mabasa ang menu)
rsvg-convert -w 1024 -h 768 --keep-aspect-ratio "$SRC/delima-wallpaper.svg" -o "$OUT/tmp-grub.png" || true
convert "$SRC/delima-wallpaper.svg" -resize 1024x768^ -gravity center -extent 1024x768 \
  -fill '#000000' -colorize 45% "$OUT/delima-grub.png" 2>/dev/null \
  || convert "$OUT/delima-wallpaper.png" -resize 1024x768^ -gravity center -extent 1024x768 \
     -fill '#000000' -colorize 45% "$OUT/delima-grub.png"
rm -f "$OUT/tmp-grub.png"

# Login screen background (bahagyang malabo, parang Windows lock screen)
convert "$OUT/delima-wallpaper.png" -blur 0x12 -fill '#000000' -colorize 20% "$OUT/delima-login.png"

# Plymouth boot screen watermark
cp "$OUT/delima-wordmark.png" "$OUT/watermark.png"
echo "Branding ready: $OUT"
