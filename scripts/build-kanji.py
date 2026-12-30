#!/usr/bin/env python3
"""Build a read-only Kanji index next to the Meguri vocabulary database."""
from collections import defaultdict
import gzip
import json
import os
from pathlib import Path
import runpy
import sqlite3
import sys
import tempfile
import unicodedata
import xml.etree.ElementTree as ET
import zipfile

kana_tools = runpy.run_path(str(Path(__file__).with_name("build-dictionary.py")))
hiragana = kana_tools["hiragana"]
romanize = kana_tools["romanize"]

# Prefer the basic meaning of a character to an unrelated lexical sense.
BASIC = dict(zip("水火木金土日月山川人学食語本大小中上下左右雨空年時生海友校先",
    "вода огонь дерево золото земля день луна гора река человек учёба еда язык книга большой маленький середина верх низ лево право дождь небо год время жизнь море друг школа предыдущий".split(), strict=True))
PREFERRED = {
    "水": ["水曜日", "水泳", "水道", "水分", "海水", "水着"],
    "人": ["日本人", "一人", "二人", "大人", "人気", "外国人"],
    "食": ["食べる", "食事", "食物", "朝食", "昼食", "夕食"],
    "語": ["日本語", "英語", "単語", "物語", "語学"],
    "学": ["学校", "学生", "大学", "学ぶ", "留学生", "学年"],
}


def vocabulary(path):
    single, compounds = defaultdict(list), defaultdict(list)
    db = sqlite3.connect(path.resolve().as_uri() + "?mode=ro", uri=True)
    for word, kana, ruby, en, ru, rank in db.execute("""
        SELECT word,kana,ruby,en,ru,rank FROM words JOIN terms USING(id)
        WHERE term=word AND (length(word)=1 OR (rank<25 AND length(word)<=6))
        ORDER BY rank, length(word), length(en), id"""):
        if len(word) == 1:
            single[word].append((kana, en, ru))
        else:
            for char in set(word):
                rows = compounds[char]
                if len(rows) < 10 or word in PREFERRED.get(char, []):
                    if not any(r["word"] == word for r in rows):
                        rows.append(dict(word=word, kana=kana, reading=ruby, meaning=en, ru=ru))
    db.close()
    return single, compounds


def read_paths(svg, names, char):
    name = f"kanji/{ord(char):05x}.svg"
    if name not in names:
        return []
    root = ET.fromstring(svg.read(name))
    return [p.attrib["d"] for p in root.iter("{http://www.w3.org/2000/svg}path")]


def build(db, xml, svg, levels, words):
    single, compounds = vocabulary(words)
    names = set(svg.namelist())
    db.executescript("""
        CREATE TABLE glyphs(symbol TEXT PRIMARY KEY, summary TEXT, details TEXT);
        CREATE TABLE terms(term TEXT, rank INTEGER, symbol TEXT, kana TEXT,
            PRIMARY KEY(term, rank, symbol)) WITHOUT ROWID;
    """)
    for event, node in ET.iterparse(xml):
        if node.tag != "character":
            continue
        ch = node.findtext("literal")
        def readings(kind):
            values = [r.text for r in node.findall(f".//reading[@r_type='ja_{kind}']")]
            return list(dict.fromkeys(v for v in values if v == v.strip("-") or v.strip("-") not in values))
        on, kun = readings("on"), readings("kun")
        senses = [m.text for m in node.findall(".//meaning") if not m.get("m_lang")]
        radical = int(node.findtext("radical/rad_value[@rad_type='classical']", "0"))
        key = unicodedata.normalize("NFKC", chr(0x2eff + radical)) if radical else ""
        freq = int(node.findtext("misc/freq", "10000"))
        clean = [hiragana(r.strip("-").replace(".", "")) for r in kun + on]
        entries = [e for e in single[ch] if e[0] in clean]
        preferred = next((e for e in entries if e[2]), entries[0] if entries else None)
        kana = preferred[0] if preferred else next(iter(clean), "")
        ru = BASIC.get(ch, preferred[2] if preferred else "")
        en = ", ".join(senses[:3]) or (preferred[1] if preferred else "")
        summary = dict(word=ch, kana=kana, reading=kana, meaning=en, ru=ru,
                       onyomi="、".join(on), kunyomi="、".join(kun),
                       exampleMeaning=preferred[1] if preferred else en)
        related = compounds[ch]
        order = PREFERRED.get(ch, [])
        related.sort(key=lambda r: order.index(r["word"]) if r["word"] in order else len(order))
        details = dict(radical=key, number=radical, strokes=int(node.findtext("misc/stroke_count","0")),
                       jlpt=levels.get(ch, {}).get("jlpt_new"), related=related[:6],
                       paths=read_paths(svg, names, ch))
        db.execute("INSERT INTO glyphs VALUES(?,?,?)",
                   (ch, json.dumps(summary, ensure_ascii=False), json.dumps(details, ensure_ascii=False)))
        terms = {}
        def add(text, penalty, matched):
            term = text.strip().lower()
            score = penalty + freq
            if term and (term not in terms or score < terms[term][0]):
                terms[term] = (score, matched)
        add(ch, 0, kana)
        for r in clean:
            penalty = 0 if r == kana else 250
            add(r, penalty, r)
            add(romanize(r), penalty, r)
        for term in senses + ru.split(","):
            add(term, 0, kana)
        db.executemany("INSERT INTO terms VALUES(?,?,?,?)",
                       ((term, rank, ch, r) for term, (rank,r) in terms.items()))
        node.clear()
    db.commit()
    print(db.execute("SELECT COUNT(*),sum(json_array_length(details,'$.paths')>0) FROM glyphs").fetchone())


if __name__ == "__main__":
    if len(sys.argv) not in (4,5):
        sys.exit("Usage: build-kanji.py kanjidic2.xml.gz kanjivg-main.zip words.sqlite3 [kanji.json]")
    words = Path(sys.argv[3])
    levels = json.loads(Path(sys.argv[4]).read_text()) if len(sys.argv) == 5 else {}
    with tempfile.TemporaryDirectory(dir=words.parent) as tmp:
        path = Path(tmp) / "kanji.sqlite3"
        db = sqlite3.connect(path)
        with gzip.open(sys.argv[1]) as xml, zipfile.ZipFile(sys.argv[2]) as svg:
            build(db, xml, svg, levels, words)
        db.close()
        os.replace(path, words.with_name("kanji.sqlite3"))
