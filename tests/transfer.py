"""Exercise native backups in private profiles, optionally across two hosts."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import sqlite3
import subprocess
import sys
import tempfile
from contextlib import closing


def fingerprint(profile):
    with closing(sqlite3.connect((profile / "collection.db").as_uri() + "?mode=ro", uri=True)) as db:
        tables = ["notes", "cards", "reviews", "decks", "anki_imports"]
        result = {name: list(db.execute(f"SELECT * FROM {name} ORDER BY rowid")) for name in tables}
    result["files"] = {p.name: hashlib.sha256(p.read_bytes()).hexdigest()
                       for p in (profile / "media").iterdir() if p.is_file()}
    return hashlib.sha256(json.dumps(result, sort_keys=True).encode()).hexdigest()


def check(binary, work, source=None, export=None):
    env = dict(os.environ, MEGURI_NO_DAEMON="1", XDG_CONFIG_HOME=str(work / "config"),
               XDG_STATE_HOME=str(work / "state"), XDG_DATA_HOME=str(work / "destination"))
    if source:
        archive = source / "test.meguri"
        if not archive.exists():
            archive = source / "test.kioku"
        expected = (source / "digest.txt").read_text().strip()
    else:
        subprocess.run([sys.executable, Path(__file__).with_name("test_apkg.py"), binary, work],
                       env=env, check=True, timeout=120)
        profile = work / "package-test/meguri-srs"
        archive, = (profile / "backups").glob("*.meguri")
        expected = fingerprint(profile)

    def cli(*args):
        return json.loads(subprocess.check_output([binary, *args], env=env, timeout=60))

    cli("restore", archive.resolve(), "--confirm")
    if cli("audit") != {"references": 2, "missing": [], "external": []}:
        raise RuntimeError("Missing or external media")
    actual = fingerprint(work / "destination/meguri-srs")
    if actual != expected:
        raise RuntimeError("Collection or media changed during transfer")
    if export:
        export.mkdir(parents=True, exist_ok=False)
        shutil.copyfile(cli("backup")["saved"], export / "test.meguri")
        (export / "digest.txt").write_text(actual + "\n")
    print("MEGURI_TRANSFER_OK", actual)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("binary", type=Path)
    parser.add_argument("--source", type=Path)
    parser.add_argument("--export", type=Path)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="Meguri тест # ") as folder:
        check(args.binary.resolve(), Path(folder).resolve(), args.source, args.export)
