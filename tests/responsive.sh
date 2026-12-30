#!/usr/bin/env bash
# Capture after a live resize. Pass an output directory to keep the images.
set -euo pipefail
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
out=${1:-$work}
mkdir -p "$out"
unset DISPLAY WAYLAND_DISPLAY MEGURI_DICTIONARY KIOKU_DICTIONARY
export XDG_DATA_HOME="$work/data" XDG_CONFIG_HOME="$work/config" XDG_STATE_HOME="$work/state" XDG_RUNTIME_DIR="$work"
export MEGURI_NO_DAEMON=1 QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software QT_FORCE_STDERR_LOGGING=1
echo '{"mode":"light","colours":{"surface":"fffaff","onSurface":"53251b","primary":"9b4417"}}' > "$work/light.json"

capture() {
    local size=$1 scale=$2 scheme=$3 page file
    shift 3
    for page in "$@"; do
        file="$out/$size-$scale-$page.png"
        echo "$file"
        MEGURI_SIZE="$size" QT_SCALE_FACTOR="$scale" MEGURI_SCHEME="$scheme" MEGURI_PAGE="$page" MEGURI_SCREENSHOT="$file" \
            timeout 15 target/debug/meguri-srs --demo 2>"$work/log" || { cat "$work/log"; exit 1; }
        if grep -E 'qrc:/.*:[0-9]+|Binding loop|ReferenceError|TypeError|failed to load component' "$work/log"; then
            exit 1
        fi
        python3 - "$file" "$size" "$scale" <<'PY'
import struct, sys
with open(sys.argv[1], 'rb') as image:
    actual = struct.unpack(">II", image.read(24)[16:])
expected = tuple(round(int(i) * float(sys.argv[3])) for i in sys.argv[2].split("x"))
assert actual == expected, (actual, expected)
PY
    done
}

export MEGURI_LANGUAGE=en
capture 520x520 1 "" home stress empty browse stats keys resources collection layout-pair long-review editor
capture 640x660 1 "" small
capture 960x650 1.5 "$work/light.json" home review editor
capture 1920x1080 1 "$work/light.json" sidebar settings

export MEGURI_LANGUAGE=ru
out="$out/ru"
mkdir -p "$out"
export MEGURI_TEST_IMAGE="$PWD/docs/screenshots/home.png"
capture 520x520 1 "" home browse keys templates editor review study-anatomy study-diagram study-mask study-write study-cloze study-formula study-code study-typing
capture 1140x760 1.5 "$work/light.json" settings layout-style
