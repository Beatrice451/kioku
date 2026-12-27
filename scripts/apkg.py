"""Read Anki package containers and convert declarative fields to plain text.
Only fixed, generated file names are used in the private staging directory.
"""
import contextlib
from html.parser import HTMLParser
import json
from pathlib import Path
import re
import sys
import urllib.parse
import zipfile

MIB = 1024 * 1024
if sys.platform == "win32":
    import ctypes as c
    from ctypes import wintypes as w

    class Limits(c.Structure):
        # JOBOBJECT_EXTENDED_LIMIT_INFORMATION on Win64.
        _fields_ = [
            ("process_time", c.c_int64), ("job_time", c.c_int64),
            ("flags", w.DWORD), ("min_ws", c.c_size_t), ("max_ws", c.c_size_t),
            ("active", w.DWORD), ("affinity", c.c_size_t), ("priority", w.DWORD),
            ("scheduling", w.DWORD), ("io", c.c_uint64 * 6),
            ("memory", c.c_size_t), ("rest", c.c_size_t * 3),
        ]

    kernel = c.WinDLL("kernel32", use_last_error=True)
    kernel.CreateJobObjectW.restype = w.HANDLE
    kernel.SetInformationJobObject.argtypes = [w.HANDLE, c.c_int, c.c_void_p, w.DWORD]
    kernel.AssignProcessToJobObject.argtypes = [w.HANDLE, w.HANDLE]
    kernel.GetCurrentProcess.restype = w.HANDLE
    job = kernel.CreateJobObjectW(None, None)
    limits = Limits(process_time=150 * 10_000_000, flags=0x102, memory=1024 * MIB)
    if (not job or not kernel.SetInformationJobObject(job, 9, c.byref(limits), c.sizeof(limits))
            or not kernel.AssignProcessToJobObject(job, kernel.GetCurrentProcess())):
        raise c.WinError(c.get_last_error())
else:
    import resource
    resource.setrlimit(resource.RLIMIT_AS, (1024 * MIB, 1024 * MIB))
    resource.setrlimit(resource.RLIMIT_CPU, (150, 155))


def proto(data):
    """Yield scalar and length-delimited fields of an Anki protobuf."""
    pos = 0

    def varint():
        nonlocal pos
        value = 0
        for shift in range(0, 70, 7):
            byte = data[pos]
            pos += 1
            value |= (byte & 127) << shift
            if byte < 128:
                return value
        raise ValueError("Invalid metadata")

    while pos < len(data):
        tag = varint()
        kind = tag & 7
        if kind == 0:
            yield tag >> 3, varint()
        else:
            size = varint() if kind == 2 else {1: 8, 5: 4}[kind]
            if size > len(data) - pos:
                raise ValueError("Truncated metadata")
            yield tag >> 3, data[pos:pos + size]
            pos += size


def stream(source):
    try:
        from compression import zstd
        return zstd.ZstdFile(source)
    except ImportError:
        try:
            import zstandard
        except ImportError:
            raise ValueError("This package needs Python 3.14 or python-zstandard")
        return zstandard.ZstdDecompressor().stream_reader(source)


def unpack():
    with zipfile.ZipFile("source.apkg") as z:
        names = set(z.namelist())
        if len(names) != len(z.infolist()) or len(names) > 150000:
            raise ValueError("Ambiguous or oversized package")
        db = next((f for f in ("collection.anki21b", "collection.anki21", "collection.anki2") if f in names), None)
        if not db:
            raise ValueError("No Anki database in this file")
        modern = db.endswith("b")
        left = 2048 * MIB

        def read(name, limit, dest=None):
            nonlocal left
            with contextlib.ExitStack() as stack:
                f = stack.enter_context(z.open(name))
                if modern:
                    f = stack.enter_context(stream(f))
                if dest is None:
                    data = f.read(limit + 1)
                    if len(data) > limit:
                        raise ValueError("Media index too large")
                    return data
                with open(dest, "xb") as out:
                    while chunk := f.read(MIB):
                        left -= len(chunk)
                        limit -= len(chunk)
                        if min(left, limit) < 0:
                            raise ValueError("Package exceeds unpacking limits")
                        out.write(chunk)

        read(db, 512 * MIB, "anki.db")
        mapping = {}
        if "media" in names and z.getinfo("media").file_size:
            raw = read("media", 32 * MIB)
            if modern:
                for key, entry in proto(raw):
                    if key == 1:
                        info = dict(proto(entry))
                        mapping[str(info.get(255, len(mapping)))] = info[1].decode()
            else:
                mapping = json.loads(raw or b"{}")
        assets = {}
        for number, name in mapping.items():
            if not re.fullmatch(r"[0-9]{1,9}", number) or number not in names:
                continue
            ext = name.rsplit(".", 1)[-1].lower()
            if "." not in name:
                continue
            if ext in ("jpg", "jpeg", "png", "gif", "webp"):
                kind = "image"
            elif ext in ("wav", "mp3", "ogg", "opus", "m4a", "aac", "flac"):
                kind = "audio"
            else:
                continue
            if not modern and z.getinfo(number).file_size > 32 * MIB:
                continue
            local = "asset-" + number + "." + ext
            read(number, 32 * MIB, local)
            if Path(local).stat().st_size:
                assets[name] = [local, kind]
        Path("media.json").write_text(json.dumps(assets), encoding="utf8")


class Plain(HTMLParser):
    def __init__(self, value):
        super().__init__()
        self.parts = []
        self.skip = False
        self.refs = []
        self.feed(value)
        self.close()
        text = "".join(self.parts).replace("\xa0", " ").strip()
        self.text = re.sub(r"\[sound:([^\]]+)\]", self.sound, text, flags=re.I).strip()

    def sound(self, match):
        self.refs.append(match[1])
        return ""

    def handle_starttag(self, tag, attrs):
        if tag in ("script", "style"):
            self.skip = True
        elif not self.skip:
            if tag in ("br", "p", "div", "li", "hr"):
                self.parts.append("\n")
            if tag in ("img", "audio", "source") and dict(attrs).get("src"):
                self.refs.append(dict(attrs)["src"])

    def handle_endtag(self, tag):
        if tag in ("script", "style"):
            self.skip = False

    def handle_data(self, data):
        if not self.skip:
            self.parts.append(data)


def formats(template):
    if "config" not in template:
        return template.get("qfmt", ""), template.get("afmt", "")
    cfg = dict(proto(bytes.fromhex(template["config"])))
    return tuple(cfg.get(i, b"").decode() for i in (1, 2))


def layout(template, keys):
    q, a = formats(template)

    def side(fmt, default, front):
        blocks = []
        for match in re.finditer(r"\{\{([^{}]+)\}\}", Plain(fmt).text):
            token = match[1].strip()
            if token.startswith(("#", "^", "/", "!")):
                continue
            field = token.split(":")[-1].strip()
            if field == "FrontSide":
                blocks.extend(front)
                blocks.append({"key": "divider"})
            elif field in keys:
                blocks.append({"key": keys[field], "mode": "hint" if token.startswith("hint:") else "filled"})
            elif field == "Tags":
                blocks.append({"key": "tags"})
            if len(blocks) > 90:
                raise ValueError("Too many template blocks")
        return blocks or [{"key": default}]

    front = side(q, "front", [])
    back = side(a, "meaning", front)
    if back[-1]["key"] == "divider":
        back.append({"key": "meaning"})
    return {"front": front, "back": back}


def convert():
    models = json.loads(Path("models.json").read_text(encoding="utf8"))
    media = json.loads(Path("media.json").read_text(encoding="utf8"))
    specs = {}
    for mid, model in models.items():
        fields = [f["name"] for f in sorted(model["flds"], key=lambda f: f["ord"])]
        if not 1 <= len(fields) <= 54 or len(set(fields)) != len(fields):
            raise ValueError("Unsupported field list")
        keys = {}
        for i, name in enumerate(fields):
            normalized = name.strip().casefold()
            key = "x_anki_" + str(i)
            if i == 0:
                key = "front"
            elif normalized in ("reading", "kana", "кана", "чтение", "読み方"):
                key = "reading"
            elif normalized in ("meaning", "back", "definition", "translation", "перевод", "значение"):
                key = "meaning"
            elif normalized in ("example", "sentence", "пример"):
                key = "extra"
            if key in keys.values():
                key = "x_anki_" + str(i)
            keys[name] = key
        if "meaning" not in keys.values() and len(fields) > 1:
            keys[next((f for f in fields if keys[f].startswith("x_")), fields[1])] = "meaning"
        templates = {t["ord"]: t for t in model["tmpls"]}
        cloze = any("cloze:" in formats(t)[0].lower() for t in templates.values())
        specs[mid] = (keys, templates, cloze)

    with open("raw", encoding="utf8") as rows, open("converted", "w", encoding="utf8") as out:
        for line in rows:
            note = json.loads(line)
            mid = str(note["mid"])
            keys, templates, cloze = specs[mid]
            values = note.pop("flds").split("\x1f")
            if len(values) != len(keys):
                raise ValueError("Field count does not match note type")
            attachments = []
            text = {}
            missing = 0
            for key, value in zip(keys.values(), values):
                part = Plain(value)
                for name in part.refs:
                    asset = media.get(name) or media.get(urllib.parse.unquote(name))
                    if asset:
                        attachments.append([key, *asset])
                    else:
                        missing += 1
                text[key] = part.text or ("[Media]" if part.refs else "")
            groups = {}
            for card in note.pop("cards"):
                group = (card["did"], card["ord"] if cloze else -1)
                groups.setdefault(group, []).append(card)
            for (did, index), cards in groups.items():
                fields = dict(text)
                if cloze:
                    pattern = r"\{\{c(\d+)::([^{}]*?)\}\}"
                    def hide(m):
                        answer, _, hint = m[2].partition("::")
                        return "[" + (hint or "…") + "]" if int(m[1]) == index + 1 else answer
                    question = re.sub(pattern, hide, text["front"])
                    answer = re.sub(pattern, lambda m: m[2].split("::")[0], text["front"])
                    fields.update(front=question, meaning=(answer + "\n" + text.get("meaning", "")).strip())
                    layouts = [{"front":[{"key":"front"}], "back":[{"key":"meaning"}]}]
                else:
                    layouts = [layout(templates.get(c["ord"], {}), keys) for c in cards]
                fields["front"] = fields.get("front") or "[Empty question]"
                fields["meaning"] = fields.get("meaning") or "[Empty answer]"
                info = dict(note, did=did, index=index, cards=cards, fields=fields,
                            model=models[mid]["name"], keys=keys, layouts=layouts,
                            attachments=attachments, missing=missing)
                out.write(json.dumps(info, ensure_ascii=False) + "\n")
                if out.tell() > 512 * MIB:
                    raise ValueError("Converted collection too large")


try:
    (unpack if sys.argv[1] == "unpack" else convert)()
except Exception as error:
    sys.exit("Anki package: " + str(error)[:240])

