#!/usr/bin/env python3
"""Build a local Kanjium + Tofugu/WaniKani index. No network access."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import sqlite3
import tempfile
import unicodedata
import zipfile


def key(word, kana):
    kana = unicodedata.normalize("NFC", kana or word)
    return word, "".join(chr(ord(c) - 96) if "ァ" <= c <= "ヶ" else c for c in kana)


def build(accents, archive, root, extension="mp3"):
    root.mkdir(parents=True, exist_ok=True)
    records = {}
    for line in accents.read_text(encoding="utf-8-sig").splitlines():
        word, kana, values = line.split("\t")[:3]
        entry = records.setdefault(key(word, kana), ([], ""))
        for raw in values.split(","):
            match = re.fullmatch(r"(?:\([^)]+\))?(\d+)", raw.strip())
            if match and int(match[1]) not in entry[0]:
                entry[0].append(int(match[1]))
    with tempfile.TemporaryDirectory(dir=root) as tmp:
        tmp = Path(tmp)
        if archive:
            voices = root / "voices"
            voices.mkdir(exist_ok=True)
            with zipfile.ZipFile(archive) as z:
                for item in z.infolist():
                    match = re.fullmatch(r"(.+)【(.+)】\." + extension, Path(item.filename).name)
                    if not match or not 0 < item.file_size <= 2**20:
                        continue
                    data = z.read(item)
                    name = hashlib.sha256(data).hexdigest() + "." + extension
                    (tmp / name).write_bytes(data)
                    os.replace(tmp / name, voices / name)
                    pair = key(*match.groups())
                    records[pair] = (records.get(pair, ([], ""))[0], name)
        out = tmp / "pronunciation.sqlite3"
        db = sqlite3.connect(out)
        db.execute("""CREATE TABLE pronunciation(word TEXT,kana TEXT,pitches TEXT,voice TEXT,
                      PRIMARY KEY(word,kana)) WITHOUT ROWID""")
        db.executemany("INSERT INTO pronunciation VALUES(?,?,?,?)",
                       ((w, k, json.dumps(p), v) for (w, k), (p, v) in records.items() if p or v))
        db.commit()
        print(db.execute("SELECT sum(pitches!='[]'),sum(voice!='') FROM pronunciation").fetchone())
        db.close()
        os.replace(out, root / out.name)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("accents", type=Path)
    parser.add_argument("directory", type=Path)
    parser.add_argument("--audio", type=Path)
    parser.add_argument("--format", choices=["ogg", "mp3"], default="mp3")
    args = parser.parse_args()
    build(args.accents, args.audio, args.directory, args.format)

