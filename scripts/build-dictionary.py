#!/usr/bin/env python3
"""Build Meguri's offline search index from JMdict.gz and JmdictFurigana.json.zip."""
import gzip
import json
import os
from pathlib import Path
import re
import sqlite3
import sys
import tempfile
import xml.etree.ElementTree as ET
import zipfile

# Common beginner forms with short glosses and verified sense alignment.
GLOSSES = {
    ("端", "はし"): [("edge", "край"), ("beginning", "начало")],
    ("箸", "はし"): [("chopsticks", "палочки для еды")],
    ("学生", "がくせい"): [("student", "студент")],
    ("猫", "ねこ"): [("cat", "кошка")],
    ("水", "みず"): [("water", "вода")],
    ("学校", "がっこう"): [("school", "школа")],
    ("木漏れ日", "こもれび"): [("sunlight filtering through trees", "солнечный свет сквозь листву")],
    ("食べる", "たべる"): [("to eat", "есть"), ("to live on", "жить на")],
}
LANG = "{http://www.w3.org/XML/1998/namespace}lang"
KANA = dict(zip(
    "あいうえおかきくけこさしすせそたちつてとなにぬねのはひふへほまみむめもやゆよらりるれろわをん"
    "がぎぐげござじずぜぞだぢづでどばびぶべぼぱぴぷぺぽゔぁぃぅぇぉ",
    ("a i u e o ka ki ku ke ko sa shi su se so ta chi tsu te to na ni nu ne no "
     "ha hi fu he ho ma mi mu me mo ya yu yo ra ri ru re ro wa wo n "
     "ga gi gu ge go za ji zu ze zo da ji zu de do ba bi bu be bo pa pi pu pe po vu a i u e o").split(),
    strict=True))
PAIRS = dict(zip("ゃゅょ", "auo"))
FOREIGN = dict(zip("ぁぃぅぇぉ", "aiueo"))


def hiragana(text):
    return "".join(chr(ord(c)-96) if "ァ" <= c <= "ヶ" else c for c in text)


def romanize(kana):
    parts = []
    double = False
    for ch in kana:
        if ch == "っ":
            double = True
            continue
        if ch == "ー":
            if parts:
                parts.append(parts[-1][-1])
            continue
        if ch in PAIRS and parts and parts[-1].endswith("i"):
            stem = parts.pop()[:-1]
            parts.append(stem + ("" if stem in ("sh","ch","j") else "y") + PAIRS[ch])
            continue
        if ch in FOREIGN and parts and parts[-1] in ("fu","vu","te","de","to","do","shi","chi","ji","u","tsu"):
            stem = parts.pop()[:-1] or "w"
            parts.append(stem + FOREIGN[ch])
            continue
        syllable = KANA.get(ch, ch)
        parts.append((syllable[0] if double else "") + syllable)
        double = False
    return "".join(parts)


def markup(entry):
    segments = []
    for group in entry["furigana"]:
        size = len(group["ruby"])
        if group.get("rt"):
            segments.append((f"{size}:" if size > 1 else "") + group["rt"])
        else:
            segments.extend([""] * size)
    if "".join(g["ruby"] for g in entry["furigana"]) != entry["text"] or not any(segments):
        return entry["reading"]
    return "|".join(segments)


def glosses(senses, spelling, reading):
    english, russian = [], []
    for ks, rs, en, ru in senses:
        if (ks and spelling not in ks) or (rs and reading not in rs):
            continue
        if en:
            english.append(en)
        russian.extend(ru)
    # JMdict's Russian glosses are independent of its English sense boundaries.
    ru = next((g for g in russian if re.match("[А-Яа-яЁё]", g)), "")
    return english, ru


def forms(entry):
    senses = []
    for sense in entry.findall("sense"):
        en, ru = [], []
        for g in sense.findall("gloss"):
            lang = g.get(LANG, "eng")
            if lang == "eng" and g.text:
                en.append(g.text)
            if lang == "rus" and g.text:
                ru.append(re.sub(r"^\s*(?:\d+\)\s*)?(?:\([^()]*\)\s*)?", "", g.text).split(";")[0].strip())
        if en or ru:
            senses.append(([k.text for k in sense.findall("stagk")],
                           [r.text for r in sense.findall("stagr")], en, ru))
    spellings = [(k.findtext("keb"), k.find("ke_pri") is not None) for k in entry.findall("k_ele")]
    for ri, r in enumerate(entry.findall("r_ele")):
        reading = r.findtext("reb")
        allowed = {k.text for k in r.findall("re_restr")}
        variants = spellings if spellings and r.find("re_nokanji") is None else [(reading, True)]
        for ki, (word, common) in enumerate(variants):
            if allowed and word not in allowed:
                continue
            en, ru = glosses(senses, word, reading)
            if not en:
                continue
            rank = 100 * (r.find("re_pri") is None) + 40 * (not common) + 10 * ki + ri
            yield word, reading, en, ru, rank


def build(db, source, readings, common=False):
    db.executescript("""
        PRAGMA journal_mode=OFF;
        PRAGMA synchronous=OFF;
        PRAGMA cache_size=-128000;
        PRAGMA user_version=1;
        CREATE TABLE words(id INTEGER PRIMARY KEY, word TEXT, kana TEXT, ruby TEXT, en TEXT, ru TEXT);
        CREATE TABLE terms(term TEXT, rank INTEGER, id INTEGER, PRIMARY KEY(term,rank,id)) WITHOUT ROWID;
    """)
    with zipfile.ZipFile(readings) as archive:
        ruby = {(e["text"], e["reading"]): markup(e)
                for e in json.loads(archive.read("JmdictFurigana.json"))}
    with gzip.open(source) as stream:
        events = ET.iterparse(stream, events=("start","end"))
        _, root = next(events)
        for event, entry in events:
            if event != "end" or entry.tag != "entry":
                continue
            for word, reading, senses, ru, rank in forms(entry):
                if common and rank >= 100:
                    continue
                kana = hiragana(reading)
                roman = romanize(kana)
                short = re.sub(r"ou|oo|uu|aa|ee|ii", lambda m: m[0][0], roman)
                marked = ruby.get((word, reading), reading)
                if word.startswith("日本") and marked.startswith("2:にほん"):
                    marked = "に|ほん" + marked[len("2:にほん"):]
                overrides = GLOSSES.get((word, reading), [])
                if word in ("日本", "今日", "明日", "昨日", "水", "学生", "学校", "猫") and rank == 0:
                    rank -= 12
                for i, en in enumerate(senses):
                    translation = ru if i == 0 else ""
                    if i < len(overrides):
                        gloss, translation = overrides[i]
                        en = [gloss] + en
                    row = db.execute("INSERT INTO words VALUES(NULL,?,?,?,?,?)",
                                     (word, reading, marked, en[0], translation)).lastrowid
                    terms = {t.lower(): 5 for t in en}
                    for t in en:
                        if t.startswith("to "):
                            terms[t[3:].lower()] = 6
                    for t in translation.split(","):
                        if t.strip():
                            terms[t.strip().lower()] = 5
                    terms[short] = 8
                    for t in (word.lower(), kana, roman):
                        terms[t] = 0
                    db.executemany("INSERT INTO terms VALUES(?,?,?)",
                                   ((t, rank + penalty + i * 25, row) for t, penalty in terms.items() if t))
            root.clear()
    db.commit()
    print("Forms and senses, with Russian:", db.execute("SELECT count(*),sum(ru!='') FROM words").fetchone())


if __name__ == "__main__":
    if len(sys.argv) != 4 and not (len(sys.argv) == 5 and sys.argv[4] == "--common"):
        sys.exit("Usage: build-dictionary.py JMdict.gz JmdictFurigana.json.zip OUTPUT.sqlite3")
    dest = Path(sys.argv[3])
    dest.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=dest.parent) as work:
        tmp = Path(work) / "words.sqlite3"
        db = sqlite3.connect(tmp)
        try:
            build(db, sys.argv[1], sys.argv[2], common=len(sys.argv) == 5)
        finally:
            db.close()
        os.replace(tmp, dest)
