#!/usr/bin/env bash
set -euo pipefail
unset KIOKU_DICTIONARY MEGURI_DICTIONARY KIOKU_SCHEME MEGURI_SCHEME KIOKU_NO_DAEMON MEGURI_NO_DAEMON
export QT_FORCE_STDERR_LOGGING=1 QT_LOGGING_RULES="qml.debug=true"
bin=${1:-target/debug/meguri-srs}
work=$(mktemp -d)
trap 'if [[ -n ${pid:-} ]]; then kill "$pid" || true; fi; rm -rf -- "$work"' EXIT
export XDG_DATA_HOME="$work/data" XDG_CONFIG_HOME="$work/config" XDG_STATE_HOME="$work/state" XDG_RUNTIME_DIR="$work"
export QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software
MEGURI_LANGUAGE=en MEGURI_PAGE=language-test timeout 12 "$bin" --demo 2>"$work/language.log" || { tail -12 "$work/language.log"; exit 1; }
grep MEGURI_LANGUAGE_OK "$work/language.log"
MEGURI_TEST_IMAGE="$PWD/docs/screenshots/home.png" MEGURI_PAGE=study-test timeout 15 "$bin" --demo 2>"$work/study.log" || { tail -12 "$work/study.log"; exit 1; }
grep MEGURI_STUDY_OK "$work/study.log"
MEGURI_PAGE=study-keys timeout 12 "$bin" --demo 2>"$work/typed.log" || { tail -12 "$work/typed.log"; exit 1; }
grep MEGURI_TYPED_OK "$work/typed.log"
python3 tests/test_apkg.py "$bin" "$work"
MEGURI_PAGE=anki-test MEGURI_TEST_APKG="$work/package-test/test.apkg" timeout 15 "$bin" --demo 2>"$work/anki.log" || { tail -12 "$work/anki.log"; exit 1; }
grep MEGURI_ANKI_OK "$work/anki.log" || { tail -12 "$work/anki.log"; exit 1; }
# Exercise the old Kioku directory and frozen alpha.1 schema, including review history.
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
for version,file in [(1,'backups/before-v2.db'),(2,'backups/before-v3.db'),(3,'backups/before-v4.db'),(4,'backups/before-v5.db'),(5,'backups/before-v6.db'),(6,'backups/before-v7.db'),(7,'backups/before-v8.db'),(8,'backups/before-v9.db'),(9,'collection.db')]:
    with sqlite3.connect(p/file) as db:
        assert db.execute('pragma user_version').fetchone()==(version,)
        assert db.execute('select due,stability from cards').fetchone()==(86500,2)
        assert db.execute('select at,rating from reviews').fetchone()==(100,3)
        assert db.execute('pragma foreign_key_check').fetchall()==[]
PYTEST
"$bin" --daemon &
pid=$!
for i in {1..100}; do [[ -S "$work/meguri-srs.sock" ]] && break; sleep 0.03; done
test -S "$work/meguri-srs.sock"
XDG_DATA_HOME="$work/isolated" MEGURI_NO_DAEMON=1 "$bin" stats | grep -q '"cards":0'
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
assert len(list(p.glob('*.meguri')))==1
PY
"$bin" deck Temporary
cp "$work"/data/kioku/backups/*.meguri "$work/legacy.kioku"
"$bin" restore "$work/legacy.kioku" --confirm
test ! -e "$work/data/meguri-srs/collection.db"
if "$bin" decks | grep -q Temporary; then exit 1; fi
kill "$pid"; wait "$pid" || true; unset pid
"$bin" stats | grep -q '"cards":3'
MEGURI_PAGE=smoke MEGURI_SCREENSHOT="$work/ui.png" "$bin" --demo 2>"$work/log"
grep MEGURI_SMOKE_OK "$work/log"
MEGURI_PAGE=layout-drag timeout 10 "$bin" --demo 2>"$work/drag.log" || { tail -12 "$work/drag.log"; exit 1; }
grep MEGURI_DRAG_OK "$work/drag.log"
for test in draft bulk; do
    MEGURI_PAGE="$test-test" timeout 12 "$bin" --demo 2>"$work/$test.log" || { tail -12 "$work/$test.log"; exit 1; }
    grep "MEGURI_${test^^}_OK" "$work/$test.log" || { tail -12 "$work/$test.log"; exit 1; }
done
MEGURI_PAGE=cards-test timeout 10 "$bin" --demo 2>"$work/cards.log" || { tail -12 "$work/cards.log"; exit 1; }
grep MEGURI_CARDS_OK "$work/cards.log" || { tail -12 "$work/cards.log"; exit 1; }
MEGURI_PAGE=layout-test timeout 10 "$bin" --demo 2>"$work/layout.log" || { tail -12 "$work/layout.log"; exit 1; }
grep MEGURI_LAYOUT_OK "$work/layout.log" || { tail -12 "$work/layout.log"; exit 1; }
MEGURI_PAGE=template-test timeout 10 "$bin" --demo 2>"$work/types.log" || { tail -12 "$work/types.log"; exit 1; }
grep MEGURI_TEMPLATES_OK "$work/types.log" || { tail -12 "$work/types.log"; exit 1; }
"$bin" stats | grep -q '"cards":3'
MEGURI_PAGE=backup MEGURI_SCREENSHOT="$work/backup.png" "$bin" --demo 2>"$work/backup.log"
grep MEGURI_RESTORE_OK "$work/backup.log"
MEGURI_PAGE=loadtest timeout 45 "$bin" --demo 2>"$work/load.log" || { tail -10 "$work/load.log"; exit 1; }
grep 'Active GUI ticks' "$work/load.log"
grep MEGURI_LOAD_OK "$work/load.log"
MEGURI_PAGE=wizard timeout 15 "$bin" --demo 2>"$work/import.log" || { tail -10 "$work/import.log"; exit 1; }
grep MEGURI_IMPORT_OK "$work/import.log"
MEGURI_PAGE=keyboard timeout 15 "$bin" --demo 2>"$work/keys.log" || { tail -12 "$work/keys.log"; exit 1; }
grep MEGURI_KEYS_OK "$work/keys.log"
python3 - "$work/words.db" <<'PYTEST'
import sqlite3, sys
with sqlite3.connect(sys.argv[1]) as db:
    db.executescript("""
    CREATE TABLE words(id INTEGER PRIMARY KEY,word,kana,ruby,en,ru);
    CREATE TABLE terms(term,rank,id);
    INSERT INTO words VALUES(1,'橋','はし','はし','bridge','мост'),
        (2,'箸','はし','はし','chopsticks','палочки'),
        (3,'日本','にほん','に|ほん','Japan','Япония');
    INSERT INTO terms VALUES('hashi',0,1),('hashi',1,2),('nihon',0,3);
    """)
with sqlite3.connect(sys.argv[1].removesuffix("words.db") + "examples.sqlite3") as db:
    db.executescript("""
    CREATE TABLE examples(word,kana,meaning,rank,jp,en);
    INSERT INTO examples VALUES('日本','にほん','Japan',1,'日本へようこそ。','Welcome to Japan.'),
        ('日本','にほん','Japan',2,'日本に住んでいます。','I live in Japan.');
    """)
with sqlite3.connect(sys.argv[1].removesuffix("words.db") + "kanji.sqlite3") as db:
    db.executescript("""
    CREATE TABLE glyphs(symbol,summary,details);
    CREATE TABLE terms(term,rank,symbol,kana);
    INSERT INTO terms VALUES('mizu',0,'水','みず');
    INSERT INTO glyphs VALUES('水','{"word":"水","kana":"みず","meaning":"water","ru":"вода","onyomi":"スイ","kunyomi":"みず"}',
        '{"paths":["M50,10 L50,90"],"related":[{"word":"水泳","reading":"すい|えい","kana":"すいえい","meaning":"swimming","ru":"плавание"}]}');
    """)
PYTEST
MEGURI_DICTIONARY="$work/words.db" MEGURI_PAGE=kanji-test timeout 10 "$bin" --demo 2>"$work/kanji.log" || { tail -12 "$work/kanji.log"; exit 1; }
grep MEGURI_KANJI_OK "$work/kanji.log" || { tail -12 "$work/kanji.log"; exit 1; }
MEGURI_DICTIONARY="$work/words.db" MEGURI_PAGE=dictionary-test timeout 10 "$bin" --demo 2>"$work/words.log" || { tail -12 "$work/words.log"; exit 1; }
grep MEGURI_DICTIONARY_OK "$work/words.log"
printf '%s\n' '{"colours":{"surface":"111111","primary":"ddeeff"}}' >"$work/palette.json"
MEGURI_SCHEME="$work/palette.json" "$bin" --demo palette | grep -q '"primary":"#ddeeff"'
# Observe the actual animated window background without modifying the desktop scheme.
unset MEGURI_SCHEME
mkdir -p "$XDG_STATE_HOME/caelestia"
scheme="$XDG_STATE_HOME/caelestia/scheme.json"
printf '%s\n' '{"surface":"111111"}' >"$scheme"
MEGURI_PAGE=palette-test "$bin" --demo 2>"$work/live.log" &
pid=$!
wait_for_colour() {
    for i in {1..150}; do
        if grep -Fq "$1" "$work/live.log"; then return 0; fi
        sleep 0.03
    done
    cat "$work/live.log" >&2
    return 1
}
wait_for_colour 'MEGURI_PALETTE_READY #111111'
printf '%s\n' '{"mode":"light","colours":{"surface":"fffaff","onSurface":"53251b"}}' >"$scheme.new"
mv "$scheme.new" "$scheme"
wait_for_colour 'MEGURI_FRAME #fffaff'
test "$(grep -c MEGURI_FRAME "$work/live.log")" -gt 1
printf '{' >"$scheme"
sleep 0.2
grep MEGURI_FRAME "$work/live.log" | tail -1 | grep -q '#fffaff'
printf '%s\n' '{"surface":"151515"}' >"$scheme"
wait_for_colour 'MEGURI_FRAME #151515'
kill "$pid"; wait "$pid" || true; unset pid
echo MEGURI_PALETTE_OK
export XDG_DATA_HOME="$work/example" MEGURI_NO_DAEMON=1
"$bin" deck Genki >/dev/null
"$bin" import 1 examples.tsv >/dev/null
"$bin" stats | grep -q '"cards":3'
python3 - "$XDG_DATA_HOME" <<'PY'
import sqlite3, sys
with sqlite3.connect(sys.argv[1]+'/meguri-srs/collection.db') as db:
    assert db.execute("select reading,ru,translation from notes where front='今日の天気'").fetchone()==('2:きょう||てん|き','Сегодняшняя погода','How is the weather today?')
PY
