#!/usr/bin/env python3
"""Build a separate Meguri example index from JMdict_e_examp.gz and examples.utf.gz."""
from collections import defaultdict
import gzip
import os
from pathlib import Path
import re
import runpy
import sqlite3
import sys
import tempfile
import xml.etree.ElementTree as ET

# Match the display glosses used in words.sqlite3.
GLOSSES = runpy.run_path(str(Path(__file__).with_name("build-dictionary.py")))["GLOSSES"]
LANG = "{http://www.w3.org/XML/1998/namespace}lang"
TOKEN = re.compile(r"([^({\[~]+)(?:\(([^)]+)\))?(?:\[(\d+)\])?(?:\{([^}]+)\})?(~)?")


def corpus(path):
    # B lines give the dictionary headword, optional reading, sense and inflected form.
    index = defaultdict(list)
    with gzip.open(path, "rt", encoding="utf-8-sig") as src:
        pair = None
        for line in src:
            if line.startswith("A: "):
                pair = None
                text, _, ids = line[3:].strip().partition("#ID=")
                jp, _, en = text.partition("\t")
                if jp and en and len(jp) <= 68 and len(en) <= 130:
                    pair = (jp, en, ids.split("_")[-1])
            elif pair and line.startswith("B: "):
                for token in line[3:].split():
                    m = TOKEN.fullmatch(token)
                    if not m:
                        continue
                    word, kana, sense, form, checked = m.groups()
                    if (form or word) not in pair[0]:
                        continue
                    index[word].append((kana, int(sense or 0), checked, pair))
                pair = None
    return index


def candidates(entry, index):
    spellings = [e.text for e in entry.findall("k_ele/keb")]
    senses = entry.findall("sense")
    for reading in entry.findall("r_ele"):
        kana = reading.findtext("reb")
        allowed = [e.text for e in reading.findall("re_restr")]
        words = [kana] if reading.find("re_nokanji") is not None else allowed or spellings or [kana]
        for word in words:
            overrides = GLOSSES.get((word, kana), [])
            position = 0
            for number, sense in enumerate(senses, 1):
                ks = [k.text for k in sense.findall("stagk")]
                rs = [r.text for r in sense.findall("stagr")]
                if (ks and word not in ks) or (rs and kana not in rs):
                    continue
                gloss = sense.findtext("gloss")
                if position < len(overrides):
                    gloss = overrides[position][0]
                position += 1
                if not gloss:
                    continue
                key = (word, kana, gloss)
                for example in sense.findall("example"):
                    lines = {s.get(LANG): s.text for s in example.findall("ex_sent")}
                    jp, en = lines.get("jpn"), lines.get("eng")
                    if jp and en and (word in jp or (spellings and word == spellings[0])):
                        yield key, 0, (jp, en, example.findtext("ex_srce", ""))
                for hint, sense_id, checked, pair in index.get(word, ()):
                    if hint and hint not in (kana, "#" + entry.findtext("ent_seq")):
                        continue
                    if sense_id and sense_id != number:
                        continue
                    # Untagged examples are ambiguous. Require an English gloss match
                    # for polysemous words instead of guessing the sense.
                    if not sense_id and len(senses) > 1:
                        keyword = gloss.removeprefix("to ").split(" (")[0].lower()
                        if not re.search(r"\b" + re.escape(keyword) + r"\b", pair[1], re.I):
                            continue
                    yield key, 1 if checked or sense_id else 2, pair


def build(path, dictionary, sentences):
    index = corpus(sentences)
    db = sqlite3.connect(path)
    db.execute("""CREATE TABLE examples(
        word TEXT, kana TEXT, meaning TEXT, rank INTEGER, jp TEXT, en TEXT, source TEXT,
        PRIMARY KEY(word,kana,meaning,rank,jp)) WITHOUT ROWID""")
    with gzip.open(dictionary) as stream:
        events = ET.iterparse(stream, events=("start", "end"))
        _, root = next(events)
        for event, entry in events:
            if event != "end" or entry.tag != "entry":
                continue
            grouped = defaultdict(dict)
            for key, priority, (jp, en, source) in candidates(entry, index):
                score = priority * 4 + len(jp) + len(en) // 3 + (12 if key[0] not in jp else 0)
                old = grouped[key].get(jp)
                if old is None or score < old[0]:
                    grouped[key][jp] = (score, en, source)
            for key, pairs in grouped.items():
                top = sorted(pairs.items(), key=lambda p: p[1][0])[:12]
                db.executemany("INSERT OR IGNORE INTO examples VALUES(?,?,?,?,?,?,?)",
                               ((*key, score, jp, en, source) for jp, (score, en, source) in top))
            root.clear()
    db.commit()
    print(db.execute("SELECT COUNT(*),COUNT(DISTINCT jp) FROM examples").fetchone())
    db.close()


if __name__ == "__main__":
    if len(sys.argv) != 4:
        sys.exit("Usage: build-examples.py JMdict_e_examp.gz examples.utf.gz OUTPUT.sqlite3")
    dest = Path(sys.argv[3])
    dest.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=dest.parent) as work:
        tmp = Path(work) / "examples.sqlite3"
        build(tmp, sys.argv[1], sys.argv[2])
        os.replace(tmp, dest)
