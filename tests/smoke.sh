#!/usr/bin/env bash
set -euo pipefail
export QT_FORCE_STDERR_LOGGING=1 QT_LOGGING_RULES="qml.debug=true"
bin=${1:-target/debug/kioku}
work=$(mktemp -d)
trap 'if [[ -n ${pid:-} ]]; then kill "$pid" || true; fi; rm -rf -- "$work"' EXIT
export XDG_DATA_HOME="$work/data" XDG_CONFIG_HOME="$work/config" XDG_STATE_HOME="$work/state" XDG_RUNTIME_DIR="$work"
export QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software
# Exercise an upgrade from the frozen alpha.1 schema, including review history.
python3 - "$work" <<'PYTEST'
import pathlib,sqlite3,sys
p=pathlib.Path(sys.argv[1])/'data/kioku'
p.mkdir(parents=True)
with sqlite3.connect(p/'collection.db') as db:
    db.executescript(pathlib.Path('src/schema.sql').read_text())
    db.executescript("""
    INSERT INTO decks(name) VALUES('Genki');
    INSERT INTO notes(deck,front,meaning,tags,kind,reading,extra) VALUES(1,'日','Day','genki/01','Kanji','ひ','');
    INSERT INTO cards(note,last,due,stability,difficulty,fast) VALUES(1,100,86500,2,3,2);
    INSERT INTO reviews(card,at,rating,due) VALUES(1,100,3,0);
    """)
PYTEST
"$bin" decks
python3 - "$work" <<'PYTEST'
import pathlib,sqlite3,sys
p=pathlib.Path(sys.argv[1])/'data/kioku'
for version,file in [(1,'backups/before-v2.db'),(2,'backups/before-v3.db'),(3,'backups/before-v4.db'),(4,'collection.db')]:
    with sqlite3.connect(p/file) as db:
        assert db.execute('pragma user_version').fetchone()==(version,)
        assert db.execute('select due,stability from cards').fetchone()==(86500,2)
        assert db.execute('select at,rating from reviews').fetchone()==(100,3)
        assert db.execute('pragma foreign_key_check').fetchall()==[]
PYTEST
"$bin" --daemon &
pid=$!
for i in {1..100}; do [[ -S "$work/kioku.sock" ]] && break; sleep 0.03; done
test -S "$work/kioku.sock"
XDG_DATA_HOME="$work/isolated" KIOKU_NO_DAEMON=1 "$bin" stats | grep -q '"cards":0'
printf 'front,reading,meaning\n花,はな,Flower\n' >"$work/a.csv"
printf 'front\tmeaning\n山\tMountain\n' >"$work/b.tsv"
"$bin" import 1 "$work/a.csv"
"$bin" import 1 "$work/b.tsv"
printf 'front,meaning\n雪,Snow\n月,\n' >"$work/error.csv"
if "$bin" import 1 "$work/error.csv"; then exit 1; fi
"$bin" stats | grep -q '"cards":3'
"$bin" backup
python3 - "$work" <<'PY'
import sqlite3,sys,pathlib
p=pathlib.Path(sys.argv[1])/'data/kioku/backups'
assert len(list(p.glob('*.kioku')))==1
PY
"$bin" deck Temporary
"$bin" restore "$work"/data/kioku/backups/*.kioku --confirm
if "$bin" decks | grep -q Temporary; then exit 1; fi
kill "$pid"; wait "$pid" || true; unset pid
"$bin" stats | grep -q '"cards":3'
KIOKU_PAGE=smoke KIOKU_SCREENSHOT="$work/ui.png" "$bin" --demo 2>"$work/log"
grep KIOKU_SMOKE_OK "$work/log"
"$bin" stats | grep -q '"cards":3'
KIOKU_PAGE=backup KIOKU_SCREENSHOT="$work/backup.png" "$bin" --demo 2>"$work/backup.log"
grep KIOKU_RESTORE_OK "$work/backup.log"
KIOKU_PAGE=loadtest timeout 45 "$bin" --demo 2>"$work/load.log" || { tail -10 "$work/load.log"; exit 1; }
grep 'Active GUI ticks' "$work/load.log"
grep KIOKU_LOAD_OK "$work/load.log"
KIOKU_PAGE=wizard timeout 15 "$bin" --demo 2>"$work/import.log" || { tail -10 "$work/import.log"; exit 1; }
grep KIOKU_IMPORT_OK "$work/import.log"
KIOKU_PAGE=keyboard timeout 15 "$bin" --demo 2>"$work/keys.log" || { tail -12 "$work/keys.log"; exit 1; }
grep KIOKU_KEYS_OK "$work/keys.log"
printf '%s\n' '{"colours":{"surface":"111111","primary":"ddeeff"}}' >"$work/palette.json"
KIOKU_SCHEME="$work/palette.json" "$bin" --demo palette | grep -q '"primary":"#ddeeff"'
# Observe the actual animated window background without modifying the desktop scheme.
scheme="$work/live.json"
printf '%s\n' '{"surface":"111111"}' >"$scheme"
KIOKU_SCHEME="$scheme" KIOKU_PAGE=palette-test "$bin" --demo 2>"$work/live.log" &
pid=$!
wait_for_colour() {
    for i in {1..150}; do
        if grep -Fq "$1" "$work/live.log"; then return 0; fi
        sleep 0.03
    done
    cat "$work/live.log" >&2
    return 1
}
wait_for_colour 'KIOKU_PALETTE_READY #111111'
printf '%s\n' '{"mode":"light","colours":{"surface":"fffaff","onSurface":"53251b"}}' >"$scheme.new"
mv "$scheme.new" "$scheme"
wait_for_colour 'KIOKU_FRAME #fffaff'
test "$(grep -c KIOKU_FRAME "$work/live.log")" -gt 1
printf '{' >"$scheme"
sleep 0.2
grep KIOKU_FRAME "$work/live.log" | tail -1 | grep -q '#fffaff'
printf '%s\n' '{"surface":"151515"}' >"$scheme"
wait_for_colour 'KIOKU_FRAME #151515'
kill "$pid"; wait "$pid" || true; unset pid
echo KIOKU_PALETTE_OK
export XDG_DATA_HOME="$work/example" KIOKU_NO_DAEMON=1
"$bin" deck Genki >/dev/null
"$bin" import 1 examples.tsv >/dev/null
"$bin" stats | grep -q '"cards":3'
python3 - "$XDG_DATA_HOME" <<'PY'
import sqlite3, sys
with sqlite3.connect(sys.argv[1]+'/kioku/collection.db') as db:
    assert db.execute("select reading,ru,translation from notes where front='今日の天気'").fetchone()==('2:きょう||てん|き','Сегодняшняя погода','How is the weather today?')
PY
