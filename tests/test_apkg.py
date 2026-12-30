"""Isolated package round trip, run by smoke.sh without an Anki installation."""
import base64
import io
import json
import os
from pathlib import Path
import sqlite3
import subprocess
import sys
import wave
import zipfile

binary = Path(sys.argv[1]).resolve()
root = Path(sys.argv[2]).resolve() / "package-test"
root.mkdir()
os.environ.update(XDG_DATA_HOME=str(root), XDG_CONFIG_HOME=str(root / "config"), MEGURI_NO_DAEMON="1")


def run(*args, fail=False):
    result = subprocess.run([binary, *args], capture_output=True, encoding="utf-8")
    if fail:
        assert result.returncode, result.stdout
        return
    assert not result.returncode, result.stderr
    return json.loads(result.stdout)


fields = ["Front", "Back", "Example", "Mnemonic"]
model = dict(name="Test", flds=[dict(name=f, ord=i) for i, f in enumerate(fields)],
             tmpls=[dict(ord=0, qfmt="{{Front}}", afmt="{{FrontSide}}<hr>{{Back}} {{Example}} {{Mnemonic}}"),
                    dict(ord=1, qfmt="{{Back}}", afmt="{{Front}}"),
                    dict(ord=2, qfmt="{{Example}}", afmt="{{Back}}")])
src = root / "collection.anki2"
with sqlite3.connect(src) as db:
    db.executescript("""
        CREATE TABLE col(crt,decks,models);
        CREATE TABLE notes(id,guid,mid,tags,flds);
        CREATE TABLE cards(id,nid,ord,did,odid,queue,type,due,odue,ivl);
        CREATE TABLE revlog(id,cid,ease,time);
        INSERT INTO cards VALUES(1,1,0,9,0,2,2,100,0,5),(2,1,1,9,0,-1,0,1,0,0),(3,1,2,9,0,0,0,2,0,0);
        INSERT INTO revlog VALUES(1700000000000,1,3,2000),(1700086400000,1,4,70000),(1700000010000,1,0,0);
    """)
    db.execute("INSERT INTO col VALUES(?,?,?)",
               (1700000000, json.dumps({"9": {"name": "Study::Words"}}), json.dumps({"8": model})))
    db.execute("INSERT INTO notes VALUES(1,'fixture',8,' noun lesson ',?)",
               ("\x1f".join(["<b>山</b><script>doNotRun()</script>", "Mountain [sound:a.wav]",
                             '山です。<img src="p.png">', "Rock &amp; sky [sound:missing.mp3]"]),))
silence = io.BytesIO()
with wave.open(silence, "wb") as w:
    w.setparams((1, 2, 8000, 0, "NONE", ""))
    w.writeframes(bytes(800))
png = base64.b64decode("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=")
path = root / "test.apkg"
with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as z:
    z.write(src, src.name)
    z.writestr("media", json.dumps({"0": "a.wav", "1": "p.png", "2": "../../ignored.png"}))
    z.writestr("0", silence.getvalue())
    z.writestr("1", png)
    z.writestr("../ignored", "ignored")
report = run("anki-preview", path)
assert [report[k] for k in ("imported", "cards", "reviews", "media", "missing")] == [1, 3, 2, 2, 1], report
run("anki-import", path, "stale", fail=True)
assert run("stats")["cards"] == 0 and not list((root / "meguri-srs/media").iterdir())
assert not (root / "ignored").exists()
run("anki-import", path, report["digest"])
assert run("anki-preview", path)["duplicates"] == 1
with sqlite3.connect(root / "meguri-srs/collection.db") as db:
    row = db.execute("select front,meaning,tags,custom from notes").fetchone()
    assert row[:3] == ("山", "Mountain", "noun lesson"), row
    assert "Rock & sky" in json.loads(row[3]).values()
    assert db.execute("select count(*) from decks where parent is not null").fetchone()[0] == 1
    assert db.execute("select count(*) from cards where suspended=1").fetchone()[0] == 1
    assert db.execute("select due,last,stability>0 from cards where reverse=0").fetchone() == (1708640000,1700086400,1)
    assert db.execute("select count(*),max(elapsed_ms) from reviews where due is null").fetchone() == (2,60000)
    assert db.execute("select count(*) from cards where reverse>=2").fetchone()[0] == 1
backup = run("backup")["saved"]
os.environ["XDG_DATA_HOME"] = str(root / "restored")
run("restore", backup, "--confirm")
assert run("audit") == {"references":2, "missing":[], "external":[]}
assert run("anki-preview", path)["imported"] == 0
assert run("stats")["cards"] == 3
print("MEGURI_APKG_OK")

