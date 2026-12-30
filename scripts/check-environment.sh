#!/usr/bin/env bash
# Local checks only. No profile access, network calls or configuration writes.
set -eu
cd "$(dirname "$0")/.."
bin=${MEGURI_BIN:-${KIOKU_BIN:-target/debug/meguri-srs}}
if [[ ! -x $bin ]]; then
    printf 'Run cargo build --locked first or set MEGURI_BIN.\n' >&2
    exit 1
fi
export MEGURI_SCHEME=${MEGURI_SCHEME-${KIOKU_SCHEME-${XDG_STATE_HOME:-$HOME/.local/state}/caelestia/scheme.json}}
printf 'Session %s, Qt input module %s\n' "${XDG_SESSION_TYPE:-unknown}" "${QT_IM_MODULE:-auto}"
if command -v qmake6 >/dev/null; then
    qmake6 -query QT_VERSION
    plugins=$(qmake6 -query QT_INSTALL_PLUGINS)
    if compgen -G "$plugins/platforms/libqwayland*.so" >/dev/null; then
        echo "Qt Wayland plugin found"
    else
        echo "Check Qt Wayland plugin"
    fi
fi
if command -v fc-match >/dev/null; then
    fc-match --format 'Japanese font %{family}\n' 'Noto Sans CJK JP:lang=ja'
fi
if [[ ! -r $MEGURI_SCHEME ]]; then echo "Cannot read scheme.json. Set MEGURI_SCHEME to select another file."; fi
printf 'Accepted Caelestia colours '
"$bin" palette
if [[ ${1:-} == --demo ]]; then
    unset MEGURI_PAGE MEGURI_SCREENSHOT
    exec "$bin" --demo
fi
