#!/usr/bin/env bash
# Regenerate the Qt and Windows assets from the Linux SVG (librsvg, ImageMagick).
set -euo pipefail
cd "$(dirname "$0")/.."
rsvg-convert -w 512 -h 512 packaging/meguri-srs.svg -o packaging/meguri-srs.png
magick packaging/meguri-srs.png -define icon:auto-resize=256,128,96,64,48,40,32,24,20,16 packaging/windows/meguri-srs.ico
