#!/usr/bin/env bash
set -euo pipefail
bin=${1:-target/debug/kioku}
work=$(mktemp -d)
trap 'if [[ -n ${pid:-} ]]; then kill "$pid" || true; fi; rm -rf -- "$work"' EXIT
export XDG_DATA_HOME="$work/data" XDG_CONFIG_HOME="$work/config" XDG_STATE_HOME="$work/state" XDG_RUNTIME_DIR="$work"
export QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software
"$bin" deck Genki
"$bin" --daemon &
pid=$!
for i in {1..100}; do [[ -S "$work/kioku.sock" ]] && break; sleep 0.03; done
test -S "$work/kioku.sock"
printf 'front,reading,meaning\n花,はな,Flower\n' >"$work/a.csv"
printf 'front\tmeaning\n山\tMountain\n' >"$work/b.tsv"
"$bin" import 1 "$work/a.csv"
"$bin" import 1 "$work/b.tsv"
printf 'front,meaning\n雪,Snow\n月,\n' >"$work/error.csv"
if "$bin" import 1 "$work/error.csv"; then exit 1; fi
"$bin" stats | grep -q '"cards":2'
"$bin" backup
python3 - "$work" <<'PY'
import sqlite3,sys,pathlib
p=pathlib.Path(sys.argv[1])/'data/kioku/backups'
assert any(sqlite3.connect(f).execute('select count(*) from notes').fetchone()[0]==2 for f in p.glob('*.db'))
PY
kill "$pid"; wait "$pid" || true; unset pid
"$bin" stats | grep -q '"cards":2'
KIOKU_PAGE=smoke KIOKU_SCREENSHOT="$work/ui.png" "$bin" --demo 2>"$work/log"
grep KIOKU_SMOKE_OK "$work/log"
"$bin" stats | grep -q '"cards":2'
