#!/usr/bin/env bash
# Gumagawa ng PNG na logo, wallpaper, boot images mula sa SVG sa branding/.
# Gamit: scripts/make-branding.sh <output-dir>
set -euo pipefail
SRC="$(cd "$(dirname "$0")/../branding" && pwd)"
OUT="${1:?output dir}"
mkdir -p "$OUT"

svg() { rsvg-convert -w "$2" -h "$3" "$SRC/$1" -o "$OUT/$4"; }

svg ie-logo.svg 256 256 ie-logo.png
svg ie-logo.svg 128 128 ie-logo-128.png
svg ie-logo.svg 48 48 ie-logo-48.png
svg ie-wallpaper.svg 1920 1080 ie-wallpaper.png
svg ie-wallpaper.svg 3840 2160 ie-wallpaper-4k.png
svg ie-wordmark.svg 560 120 ie-wordmark.png
cp "$SRC"/ie-logo.svg "$SRC"/ie-start.svg "$SRC"/ie-wallpaper.svg "$OUT/"

# GRUB background (madilim para mabasa ang menu)
rsvg-convert -w 1024 -h 768 --keep-aspect-ratio "$SRC/ie-wallpaper.svg" -o "$OUT/tmp-grub.png" || true
convert "$SRC/ie-wallpaper.svg" -resize 1024x768^ -gravity center -extent 1024x768 \
  -fill '#000000' -colorize 45% "$OUT/ie-grub.png" 2>/dev/null \
  || convert "$OUT/ie-wallpaper.png" -resize 1024x768^ -gravity center -extent 1024x768 \
     -fill '#000000' -colorize 45% "$OUT/ie-grub.png"
rm -f "$OUT/tmp-grub.png"

# Login screen background (bahagyang malabo, parang Windows lock screen)
convert "$OUT/ie-wallpaper.png" -blur 0x12 -fill '#000000' -colorize 20% "$OUT/ie-login.png"

# Plymouth boot screen watermark
cp "$OUT/ie-wordmark.png" "$OUT/watermark.png"
echo "Branding ready: $OUT"
