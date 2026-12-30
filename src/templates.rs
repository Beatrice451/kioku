use super::*;
use std::collections::HashSet;
use std::path::Path;

#[test]
fn upgrade_v8_imports() -> Result<()> {
    let dir = tempfile::tempdir()?;
    fs::create_dir(dir.path().join("backups"))?;
    let mut db = Connection::open_in_memory()?;
    for sql in [
        include_str!("schema.sql"),
        decks::V2,
        languages::V3,
        stats::V4,
    ] {
        db.execute_batch(sql)?;
    }
    install_v5(&db)?;
    install_v6(&db)?;
    install_v7(&db)?;
    install_v8(&db)?;
    db.execute_batch("INSERT INTO decks(name) VALUES('Study');INSERT INTO notes(deck,front,meaning,kind) VALUES(1,'水','water','Vocabulary'); INSERT INTO cards(note,due,suspended) VALUES(1,99,1);")?;
    let archive = backup::export(&db, dir.path())?;
    migrate(&mut db, dir.path())?;
    let old = Connection::open(dir.path().join("before-v9.db"))?;
    assert_eq!(
        old.query_row("PRAGMA user_version", [], |r| r.get::<_, i64>(0))?,
        8
    );
    let mut restored = profile()?;
    backup::restore(&mut restored, dir.path(), &archive)?;
    for c in [&db, &restored] {
        assert!(
            c.prepare("SELECT 1 FROM cards WHERE suspended=1 AND due=99")?
                .exists([])?
        );
    }
    Ok(())
}

#[test]
fn upgrade_v7_suspension() -> Result<()> {
    let dir = tempfile::tempdir()?;
    fs::create_dir(dir.path().join("backups"))?;
    let mut db = Connection::open_in_memory()?;
    for sql in [
        include_str!("schema.sql"),
        decks::V2,
        languages::V3,
        stats::V4,
    ] {
        db.execute_batch(sql)?;
    }
    install_v5(&db)?;
    install_v6(&db)?;
    install_v7(&db)?;
    db.execute_batch("INSERT INTO decks(name) VALUES('Study');INSERT INTO notes(deck,front,meaning,kind) VALUES(1,'水','water','Vocabulary'); INSERT INTO cards(note,due,stability) VALUES(1,99,5);")?;
    let archive = backup::export(&db, dir.path())?;
    migrate(&mut db, dir.path())?;
    let old = Connection::open(dir.path().join("before-v8.db"))?;
    assert_eq!(
        old.query_row("PRAGMA user_version", [], |r| r.get::<_, i64>(0))?,
        7
    );
    let mut restored = profile()?;
    backup::restore(&mut restored, dir.path(), &archive)?;
    for c in [&db, &restored] {
        assert!(
            c.prepare(
                "SELECT 1 FROM cards WHERE active=1 AND suspended=0 AND due=99 AND stability=5"
            )?
            .exists([])?
        );
    }
    Ok(())
}

#[test]
fn upgrade_v6_preserves_history() -> Result<()> {
    let dir = tempfile::tempdir()?;
    fs::create_dir(dir.path().join("backups"))?;
    let mut db = Connection::open_in_memory()?;
    for sql in [
        include_str!("schema.sql"),
        decks::V2,
        languages::V3,
        stats::V4,
    ] {
        db.execute_batch(sql)?;
    }
    install_v5(&db)?;
    install_v6(&db)?;
    db.execute_batch("INSERT INTO decks(name) VALUES('Study');INSERT INTO notes(deck,front,meaning,kind) VALUES(1,'水','water','Vocabulary'); INSERT INTO cards(note,reverse,due,stability) VALUES(1,0,9,3),(1,1,77,5); INSERT INTO reviews(card,at,rating) VALUES(2,1,3);")?;
    let archive = backup::export(&db, dir.path())?;
    migrate(&mut db, dir.path())?;
    let old = Connection::open(dir.path().join("before-v7.db"))?;
    assert_eq!(
        old.query_row("PRAGMA user_version", [], |r| r.get::<_, i64>(0))?,
        6
    );
    let mut restored = profile()?;
    backup::restore(&mut restored, dir.path(), &archive)?;
    for c in [&db, &restored] {
        assert!(c.prepare("SELECT 1 FROM cards JOIN reviews ON cards.id=reviews.card WHERE active=1 AND reverse=1 AND cards.due=77 AND cards.stability=5")?.exists([])?);
    }
    Ok(())
}

#[test]
fn upgrade_preserves_study_and_backup() -> Result<()> {
    let dir = tempfile::tempdir()?;
    let mut db = Connection::open_in_memory()?;
    db.execute_batch(include_str!("schema.sql"))?;
    db.execute_batch(decks::V2)?;
    db.execute_batch(languages::V3)?;
    db.execute_batch(stats::V4)?;
    db.execute_batch(
        "INSERT INTO decks(name) VALUES('Test');
        INSERT INTO notes(deck,front,meaning,kind) VALUES(1,'水','water','Kanji');
        INSERT INTO cards(note,due,stability,revision) VALUES(1,556,4,7);
        INSERT INTO reviews(card,at,rating) VALUES(1,42,3);",
    )?;
    fs::create_dir(dir.path().join("backups"))?;
    let old_archive = backup::export(&db, dir.path())?;
    migrate(&mut db, dir.path())?;
    let mut fresh = profile()?;
    backup::restore(&mut fresh, dir.path(), &old_archive)?;
    assert_eq!(catalog(&fresh)?["types"].as_array().unwrap().len(), 4);
    assert_eq!(
        fresh.query_row("SELECT due FROM cards", [], |row| row.get::<_, i64>(0))?,
        556
    );
    let copy = Connection::open(dir.path().join("before-v5.db"))?;
    assert_eq!(
        copy.query_row("PRAGMA user_version", [], |r| r.get::<_, i64>(0))?,
        4
    );
    assert!(db.prepare("SELECT 1 FROM notes JOIN cards ON cards.note=notes.id JOIN reviews ON reviews.card=cards.id WHERE kind='Kanji' AND custom='{}' AND cards.due=556 AND cards.stability=4 AND revision=7 AND rating=3")?.exists([])?);
    assert_eq!(catalog(&db)?["types"].as_array().unwrap().len(), 4);
    Ok(())
}

pub fn migrate(db: &mut Connection, dir: &Path) -> Result<()> {
    let version = db.query_row("PRAGMA user_version", [], |r| r.get::<_, i64>(0))?;
    ensure!((4..=8).contains(&version), "Expected schema v4 through v8");
    for target in version + 1..=9 {
        let mut path = dir.join(format!("before-v{target}.db"));
        if path.exists() {
            path = dir.join(format!(
                "before-v{target}-{}.db",
                chrono::Utc::now().timestamp_micros()
            ));
        }
        backup::snapshot(db, &path)?;
        let tx = db.transaction_with_behavior(rusqlite::TransactionBehavior::Immediate)?;
        if target == 5 {
            install_v5(&tx)?;
        } else if target == 6 {
            install_v6(&tx)?;
        } else if target == 7 {
            install_v7(&tx)?;
        } else if target == 8 {
            install_v8(&tx)?;
        } else {
            install_v9(&tx)?;
        }
        tx.commit()?;
    }
    Ok(())
}

const BASES: [&str; 4] = ["Vocabulary", "Kanji", "Grammar", "Basic"];
const CORE: [(&str, &str, &str); 11] = [
    ("front", "Prompt", "日本語"),
    ("reading", "Reading", "にほんご"),
    ("meaning", "Meaning", "English or primary meaning"),
    ("ru", "Russian", "Японский язык"),
    ("onyomi", "On’yomi", "ニチ・ジツ"),
    ("kunyomi", "Kun’yomi", "ひ・か"),
    ("extra", "Example", "Sentence or explanation"),
    ("translation", "Translation", "Example translation"),
    ("tags", "Tags", "genki/01"),
    ("pitch", "Pitch", "Accent number"),
    ("audio", "Audio", "Absolute file path"),
];

pub fn factory(base: &str) -> Value {
    let fields = CORE
        .iter()
        .map(|(key, label, hint)| {
            let format = match *key {
                "extra" | "translation" => "Multiline",
                "reading" => "Reading",
                "audio" => "Audio",
                "pitch" => "Pitch",
                "front" if base == "Kanji" => "Kanji",
                "front" => "Expression",
                "meaning" => "Meaning",
                _ => "Text",
            };
            json!({"key":key,"label":label,"format":format,"hint":hint,"initial":"",
            "enabled":base=="Kanji" || !matches!(*key,"onyomi"|"kunyomi"),
            "mandatory":matches!(*key,"front"|"meaning")})
        })
        .collect::<Vec<_>>();
    json!({"id":base,"base":base,"name":base,"fields":fields,"revision":1})
}

pub fn install(db: &Connection) -> Result<()> {
    install_v5(db)?;
    install_v6(db)?;
    install_v7(db)?;
    install_v8(db)?;
    install_v9(db)
}

pub fn install_v9(db: &Connection) -> Result<()> {
    db.execute_batch("CREATE TABLE anki_imports(note INTEGER PRIMARY KEY REFERENCES notes(id) ON DELETE CASCADE,
 source TEXT NOT NULL UNIQUE,media TEXT NOT NULL CHECK(json_valid(media) AND json_type(media)='array'));
 PRAGMA user_version=9;")?;
    Ok(())
}

pub fn install_v8(db: &Connection) -> Result<()> {
    db.execute_batch("ALTER TABLE cards ADD COLUMN suspended INTEGER NOT NULL DEFAULT 0 CHECK(suspended IN (0,1));
 CREATE INDEX suspended_cards ON cards(note) WHERE suspended=1;
 PRAGMA user_version=8;")?;
    Ok(())
}

pub fn install_v7(db: &Connection) -> Result<()> {
    db.execute_batch(
        "ALTER TABLE note_types ADD COLUMN variants TEXT NOT NULL DEFAULT '[]';
 ALTER TABLE cards ADD COLUMN active INTEGER NOT NULL DEFAULT 1 CHECK(active IN (0,1));
 CREATE TABLE study_profiles(deck INTEGER PRIMARY KEY REFERENCES decks(id) ON DELETE CASCADE,
 retention INTEGER NOT NULL CHECK(retention BETWEEN 70 AND 99),
 maximum INTEGER NOT NULL CHECK(maximum BETWEEN 1 AND 36500));
 PRAGMA user_version=7;",
    )?;
    Ok(())
}

pub fn install_v6(db: &Connection) -> Result<()> {
    ensure!(
        db.query_row("PRAGMA user_version", [], |row| row.get::<_, i64>(0))? == 5,
        "Expected schema v5"
    );
    db.execute_batch("ALTER TABLE note_types ADD COLUMN layout TEXT NOT NULL DEFAULT '{}'; PRAGMA user_version=6;")?;
    Ok(())
}

pub fn install_v5(db: &Connection) -> Result<()> {
    ensure!(
        db.query_row("PRAGMA user_version", [], |r| r.get::<_, i64>(0))? == 4,
        "Expected schema v4"
    );
    db.execute_batch("ALTER TABLE notes ADD COLUMN custom TEXT NOT NULL DEFAULT '{}';
        CREATE TABLE note_types(id TEXT PRIMARY KEY NOT NULL, name TEXT UNIQUE NOT NULL, base TEXT NOT NULL, fields TEXT NOT NULL, revision INTEGER NOT NULL);
        CREATE TABLE deck_types(deck INTEGER PRIMARY KEY REFERENCES decks(id) ON DELETE CASCADE, kind TEXT NOT NULL REFERENCES note_types(id) ON DELETE CASCADE);
        CREATE INDEX notes_by_type ON notes(kind);
        UPDATE notes SET kind='Vocabulary' WHERE kind IS NULL OR kind='';
        PRAGMA user_version=5;")?;
    for base in BASES {
        db.execute(
            "INSERT INTO note_types VALUES(?1,?1,?1,?2,1)",
            params![base, factory(base)["fields"].to_string()],
        )?;
    }
    Ok(())
}

fn read(row: &rusqlite::Row) -> rusqlite::Result<Value> {
    let layout: Value = serde_json::from_str(&row.get::<_, String>(5)?).map_err(|e| {
        rusqlite::Error::FromSqlConversionFailure(5, rusqlite::types::Type::Text, Box::new(e))
    })?;
    let variants: Value = serde_json::from_str(&row.get::<_, String>(6)?).map_err(|e| {
        rusqlite::Error::FromSqlConversionFailure(6, rusqlite::types::Type::Text, Box::new(e))
    })?;
    let fields: String = row.get(3)?;
    let fields: Value = serde_json::from_str(&fields).map_err(|e| {
        rusqlite::Error::FromSqlConversionFailure(3, rusqlite::types::Type::Text, Box::new(e))
    })?;
    Ok(
        json!({"variants":variants,"layout":layout,"id":row.get::<_,String>(0)?,"name":row.get::<_,String>(1)?,"base":row.get::<_,String>(2)?,"fields":fields,"revision":row.get::<_,i64>(4)?}),
    )
}
pub fn get(db: &Connection, id: &str) -> Result<Value> {
    Ok(db.query_row("SELECT * FROM note_types WHERE id=?", [id], read)?)
}
pub fn card_counts(db: &Connection) -> Result<Value> {
    let mut counts = json!({});
    let mut stmt = db.prepare(
        "SELECT c.reverse,count(distinct c.id) FILTER(WHERE c.active=1),
        count(r.id),count(r.id) FILTER(WHERE r.rating>1)
        FROM cards c LEFT JOIN reviews r ON r.card=c.id WHERE c.reverse>=2 GROUP BY c.reverse",
    )?;
    let mut rows = stmt.query([])?;
    while let Some(r) = rows.next()? {
        counts[r.get::<_, i64>(0)?.to_string()] = json!({"cards":r.get::<_,i64>(1)?,"reviews":r.get::<_,i64>(2)?,"passed":r.get::<_,i64>(3)?});
    }
    Ok(counts)
}

pub fn catalog(db: &Connection) -> Result<Value> {
    let mut result: Value = serde_json::from_str(include_str!("templates.json"))?;
    let types = db
        .prepare("SELECT * FROM note_types ORDER BY rowid")?
        .query_map([], read)?
        .collect::<rusqlite::Result<Vec<_>>>()?;
    let mut defaults = json!({});
    let mut st = db.prepare("SELECT deck,kind FROM deck_types")?;
    let mut rows = st.query([])?;
    while let Some(row) = rows.next()? {
        defaults[row.get::<_, i64>(0)?.to_string()] = json!(row.get::<_, String>(1)?);
    }
    result["library"] = json!(BASES.map(factory));
    result["defaults"] = defaults;
    let mut blank = factory("Basic");
    for f in blank["fields"].as_array_mut().unwrap() {
        f["enabled"] = json!(matches!(text(f, "key"), "front" | "meaning" | "tags"));
        if f["key"] == "front" || f["key"] == "meaning" {
            f["hint"] = json!("");
        }
    }
    result["blank"] = blank["fields"].take();
    result["types"] = json!(types);
    Ok(result)
}
fn text<'a>(v: &'a Value, k: &str) -> &'a str {
    v[k].as_str().unwrap_or("").trim()
}
fn custom(k: &str) -> bool {
    k.starts_with("x_")
        && k.len() <= 64
        && k.bytes().all(|c| c.is_ascii_alphanumeric() || c == b'_')
}
fn validate_style(style: &Value) -> Result<()> {
    for (key, value) in style
        .as_object()
        .ok_or_else(|| anyhow::anyhow!("Invalid style"))?
    {
        let valid = match key.as_str() {
            "size" => value.as_u64().is_some_and(|n| (10..=120).contains(&n)),
            "margin" | "padding" | "radius" => value.as_u64().is_some_and(|n| n <= 40),
            "weight" => matches!(value.as_u64(), Some(400 | 500 | 600 | 700)),
            "align" => matches!(value.as_str(), Some("Left" | "Center" | "Right")),
            "font" => value.as_str().is_some_and(|v| {
                !v.is_empty() && v.len() <= 256 && !v.chars().any(char::is_control)
            }),
            "ink" | "background" => value.as_str().is_some_and(|v| {
                matches!(
                    (key.as_str(), v),
                    ("ink", "Primary" | "Muted" | "Accent") | ("background", "Surface" | "Accent")
                ) || (v.len() == 7
                    && v.starts_with('#')
                    && v[1..].bytes().all(|b| b.is_ascii_hexdigit()))
            }),
            _ => false,
        };
        ensure!(valid, "Invalid block style: {key}");
    }
    Ok(())
}

fn validate(t: &Value) -> Result<()> {
    let name = text(t, "name");
    ensure!(
        !name.is_empty() && name.chars().count() <= 64,
        "Enter a template name (up to 64 characters)."
    );
    ensure!(BASES.contains(&text(t, "base")), "Unknown base template");
    let fields = t["fields"]
        .as_array()
        .ok_or_else(|| anyhow::anyhow!("Missing fields"))?;
    ensure!(fields.len() <= 64, "A template supports up to 64 fields.");
    let mut keys = HashSet::new();
    let mut labels = HashSet::new();
    let defaults = factory(text(t, "base"));
    for f in fields {
        let key = text(f, "key");
        let label = text(f, "label");
        if let Some(policy) = f.get("policy") {
            ensure!(
                key != "front"
                    && matches!(
                        policy.as_str(),
                        Some("auto" | "empty" | "suggest" | "manual")
                    ),
                "Invalid fill policy"
            );
        }
        if let Some(source) = f.get("source") {
            let src = source.as_str().unwrap_or_default();
            ensure!(
                match key {
                    "front" => false,
                    "audio" | "pitch" | "reading" => src == key,
                    _ => matches!(
                        src,
                        "word"
                            | "kana"
                            | "meaning"
                            | "ru"
                            | "onyomi"
                            | "kunyomi"
                            | "extra"
                            | "translation"
                    ),
                },
                "Invalid field source"
            );
        }
        ensure!(keys.insert(key) && f["key"] == key, "Invalid field key");
        ensure!(
            !label.is_empty() && label.chars().count() <= 48 && labels.insert(label.to_lowercase()),
            "Field names must be distinct and contain 1–48 characters."
        );
        ensure!(
            f["enabled"].is_boolean()
                && f["mandatory"].is_boolean()
                && f["initial"].is_string()
                && f["hint"].is_string(),
            "Invalid field properties"
        );
        ensure!(
            f.get("check").is_none_or(Value::is_boolean),
            "Invalid answer setting"
        );
        ensure!(
            f.get("japanese").is_none_or(Value::is_boolean),
            "Invalid language setting"
        );
        if matches!(text(f, "format"), "Image" | "Occlusion") {
            ensure!(text(f, "initial").is_empty(), "Select images per note.");
        }
        if custom(key) {
            ensure!(
                matches!(
                    text(f, "format"),
                    "Text"
                        | "Multiline"
                        | "Markdown"
                        | "Code"
                        | "Formula"
                        | "Image"
                        | "Occlusion"
                        | "Cloze"
                ),
                "Invalid custom field type"
            );
        } else {
            ensure!(
                (matches!(key, "front" | "meaning")
                    && matches!(
                        text(f, "format"),
                        "Text" | "Multiline" | "Markdown" | "Code" | "Formula" | "Cloze"
                    ))
                    || defaults["fields"]
                        .as_array()
                        .unwrap()
                        .iter()
                        .any(|a| a["key"] == key && a["format"] == f["format"]),
                "Invalid built-in field"
            );
        }
        ensure!(
            key != "audio" || text(f, "initial").is_empty(),
            "Select audio per note."
        );
        if matches!(key, "front" | "meaning") {
            ensure!(
                f["enabled"] == true && f["mandatory"] == true,
                "Prompt and meaning must be required."
            );
        }
    }
    ensure!(
        CORE.iter().all(|(key, _, _)| keys.contains(key)),
        "Missing built-in field"
    );
    validate_layout(t, fields, &keys)?;
    if let Some(items) = t.get("variants") {
        let variants = items
            .as_array()
            .ok_or_else(|| anyhow::anyhow!("Invalid card types"))?;
        ensure!(variants.len() <= 32, "Use up to 32 additional card types.");
        let mut names = HashSet::from(["forward".to_owned(), "reverse".to_owned()]);
        let mut slots = HashSet::new();
        for v in variants {
            let name = text(v, "name");
            ensure!(
                !name.is_empty() && name.chars().count() <= 48 && names.insert(name.to_lowercase()),
                "Use distinct card names of 1–48 characters."
            );
            ensure!(
                v["enabled"].is_boolean() && v["layout"].is_object(),
                "Invalid card settings"
            );
            let field = text(v, "requires");
            ensure!(
                v["requires"] == field
                    && (field.is_empty()
                        || fields
                            .iter()
                            .any(|f| f["key"] == field && f["enabled"] == true)),
                "Select an enabled condition field for {name}."
            );
            if let Some(slot) = v.get("slot") {
                ensure!(
                    slot.as_i64().is_some_and(|s| s >= 2 && slots.insert(s)),
                    "Invalid card ID"
                );
            }
            validate_layout(v, fields, &keys)?;
        }
    }
    Ok(())
}
fn validate_layout(t: &Value, fields: &[Value], keys: &HashSet<&str>) -> Result<()> {
    if let Some(layout) = t.get("layout") {
        let sides = layout
            .as_object()
            .ok_or_else(|| anyhow::anyhow!("Invalid layout"))?;
        for (side, list) in sides {
            ensure!(
                matches!(
                    side.as_str(),
                    "front" | "back" | "reverseFront" | "reverseBack"
                ),
                "Invalid side"
            );
            let blocks = list
                .as_array()
                .ok_or_else(|| anyhow::anyhow!("Invalid blocks"))?;
            ensure!(blocks.len() <= 96, "Use up to 96 blocks per side.");
            let mut meaningful = false;
            for block in blocks {
                let key = text(block, "key");
                if let Some(style) = block.get("style") {
                    validate_style(style)?;
                }
                ensure!(
                    block["key"] == key
                        && (keys.contains(key)
                            || matches!(key, "divider" | "spacer" | "title" | "kanji" | "strokes")),
                    "Unknown block"
                );
                ensure!(
                    block.get("mode").is_none()
                        || matches!(block["mode"].as_str(), Some("filled" | "hint" | "always")),
                    "Unknown visibility"
                );
                for opt in ["ruby", "label", "pair"] {
                    ensure!(
                        block.get(opt).is_none_or(Value::is_boolean),
                        "Invalid block option"
                    );
                }
                if key == "title" {
                    ensure!(
                        (1..=100).contains(&text(block, "text").chars().count()),
                        "Enter a heading (up to 100 characters)."
                    );
                } else if !matches!(key, "spacer" | "divider") {
                    meaningful |= matches!(key, "kanji" | "strokes")
                        || fields
                            .iter()
                            .any(|f| f["key"] == key && f["enabled"] == true);
                }
            }
            ensure!(
                meaningful,
                "Add a visible field to {side} or reset that side."
            );
        }
    }
    Ok(())
}

pub fn check_archive(db: &Connection) -> Result<()> {
    for base in BASES {
        ensure!(get(db, base)?["base"] == base, "Missing built-in template");
    }
    let mut slots = HashSet::new();
    for t in catalog(db)?["types"].as_array().unwrap() {
        validate(t)?;
        ensure!(
            t["variants"]
                .as_array()
                .unwrap()
                .iter()
                .all(|v| v["slot"].as_i64().is_some_and(|id| slots.insert(id))),
            "Missing or duplicate card ID"
        );
    }
    ensure!(
        !db.prepare(
            "SELECT 1 FROM cards c JOIN notes n ON n.id=c.note
        WHERE c.active=1 AND c.reverse>=2 AND NOT EXISTS
        (SELECT 1 FROM note_types t,json_each(t.variants) v WHERE t.id=n.kind
        AND json_extract(v.value,'$.slot')=c.reverse AND json_extract(v.value,'$.enabled')=1)"
        )?
        .exists([])?,
        "Unknown active card type"
    );
    ensure!(!db.prepare("SELECT 1 FROM notes WHERE NOT json_valid(custom) OR json_type(custom)<>'object' LIMIT 1")?.exists([])?,"Invalid custom fields");
    Ok(())
}

pub fn change(db: &Connection, q: &Value) -> Result<Value> {
    let action = text(q, "action");
    let id = text(q, "id");
    if action == "default" {
        let deck = q["deck"].as_i64().unwrap_or(0);
        if id.is_empty() {
            db.execute("DELETE FROM deck_types WHERE deck=?", [deck])?;
        } else {
            get(db, id)?;
            db.execute(
                "INSERT OR REPLACE INTO deck_types VALUES(?,?)",
                params![deck, id],
            )?;
        }
        return Ok(json!({}));
    }
    let old = if id.is_empty() {
        Value::Null
    } else {
        get(db, id)?
    };
    if !old.is_null() {
        ensure!(
            q["revision"] == old["revision"],
            "This template has changed. Reopen it before saving."
        );
    }
    if action == "delete" {
        ensure!(
            !id.is_empty() && !BASES.contains(&id) && q["confirm"] == true,
            "Only custom templates can be deleted after confirmation."
        );
        let count: i64 = db.query_row("SELECT count(*) FROM notes WHERE kind=?", [id], |r| {
            r.get(0)
        })?;
        ensure!(
            count == 0,
            "Used by {count} notes. Change their template before deleting."
        );
        db.execute("DELETE FROM note_types WHERE id=?", [id])?;
        return Ok(json!({"id":"Vocabulary"}));
    }
    let mut t = match action {
        "reset" if BASES.contains(&id) => factory(id),
        "save" => q.clone(),
        _ => bail!("Unknown template action"),
    };
    if t.get("variants").is_none() {
        t["variants"] = json!([]);
    }
    validate(&t)?;
    let mut highest:i64=db.query_row("SELECT max(1,coalesce((SELECT max(reverse) FROM cards),1),coalesce((SELECT max(json_extract(v.value,'$.slot')) FROM note_types,json_each(variants) v),1))",[],|r|r.get(0))?;
    for v in t["variants"].as_array_mut().unwrap() {
        if id.is_empty() || v.get("slot").is_none() {
            highest = highest
                .checked_add(1)
                .ok_or_else(|| anyhow::anyhow!("Card ID overflow"))?;
            v["slot"] = json!(highest);
        } else {
            ensure!(
                old["variants"]
                    .as_array()
                    .unwrap()
                    .iter()
                    .any(|prev| prev["slot"] == v["slot"]),
                "Unknown card ID"
            );
        }
    }
    let name = text(&t, "name");
    let base = text(&t, "base");
    ensure!(
        old.is_null() || old["base"] == base,
        "Cannot change the base of an existing template."
    );
    let mut st = db.prepare("SELECT name FROM note_types WHERE id<>?")?;
    for row in st.query_map([id], |r| r.get::<_, String>(0))? {
        ensure!(
            row?.to_lowercase() != name.to_lowercase(),
            "A template with this name already exists."
        );
    }
    let mut deleted = Vec::new();
    if let Some(fields) = old["fields"].as_array() {
        for f in fields {
            let k = text(f, "key");
            if custom(k)
                && !t["fields"]
                    .as_array()
                    .unwrap()
                    .iter()
                    .any(|v| v["key"] == k)
            {
                deleted.push(k);
            }
        }
    }
    if !deleted.is_empty() {
        let ids = json!(deleted).to_string();
        let count:i64=db.query_row("SELECT count(*) FROM notes WHERE kind=? AND EXISTS (SELECT 1 FROM json_each(notes.custom) WHERE key IN (SELECT value FROM json_each(?)) AND trim(value)<>'')",params![id,ids],|r|r.get(0))?;
        if count > 0 && q["confirmCount"].as_i64() != Some(count) {
            return Ok(json!({"affected":count}));
        }
    }
    if !id.is_empty() && old["variants"] != t["variants"] {
        db.execute_batch("SAVEPOINT generation")?;
        let changes = sync_cards(db, id, None, &t["variants"])?;
        if changes != [0, 0, 0] && q["confirmCards"] != json!(changes) {
            db.execute_batch("ROLLBACK TO generation; RELEASE generation")?;
            return Ok(json!({"changes":changes}));
        }
        db.execute_batch("RELEASE generation")?;
    }
    for k in deleted {
        db.execute(
            "UPDATE notes SET custom=json_remove(custom,?) WHERE kind=?",
            params![format!("$.{k}"), id],
        )?;
    }
    let fields = t["fields"].to_string();
    let layout = t
        .get("layout")
        .cloned()
        .unwrap_or_else(|| json!({}))
        .to_string();
    let key = if id.is_empty() {
        let key: String = db.query_row("SELECT 'type_'||lower(hex(randomblob(12)))", [], |r| {
            r.get(0)
        })?;
        db.execute(
            "INSERT INTO note_types VALUES(?,?,?,?,1,?,?)",
            params![key, name, base, fields, layout, t["variants"].to_string()],
        )?;
        key
    } else {
        db.execute(
            "UPDATE note_types SET name=?,fields=?,layout=?,variants=?,revision=revision+1 WHERE id=?",
            params![name, fields, layout,t["variants"].to_string(), id],
        )?;
        id.to_owned()
    };
    if !id.is_empty() && old["fields"] != t["fields"] {
        universal::rebuild(db, id, &t["fields"])?;
    }
    Ok(json!({"id":key}))
}

pub fn prepare(db: &Connection, q: &Value) -> Result<Value> {
    let mut note = q.clone();
    let id = if text(q, "kind").is_empty() {
        "Vocabulary"
    } else {
        text(q, "kind")
    };
    let t = get(db, id)?;
    ensure!(
        q["typeRevision"].is_null() || q["typeRevision"] == t["revision"],
        "Template changed. Reopen the note before saving."
    );
    note["kind"] = json!(id);
    let mut values = json!({});
    for f in t["fields"].as_array().unwrap() {
        let k = text(f, "key");
        let value = if custom(k) { &q["custom"][k] } else { &q[k] };
        let v = value
            .as_str()
            .unwrap_or_else(|| {
                if f["enabled"] == true {
                    text(f, "initial")
                } else {
                    ""
                }
            })
            .trim();
        if k != "meaning" && f["enabled"] == true && f["mandatory"] == true {
            ensure!(!v.is_empty(), "Fill in {}.", text(f, "label"));
        }
        if custom(k) {
            values[k] = json!(v);
        } else {
            note[k] = json!(v);
        }
    }
    note["custom"] = values;
    note["tasks"] = json!(universal::slots(&t["fields"], &note)?);
    ensure!(
        !text(&note, "meaning").is_empty() || note["tasks"] != json!([]),
        "Enter an answer or mark a group."
    );
    note["variants"] = t["variants"].clone();
    Ok(note)
}
#[cfg(test)]
fn profile() -> Result<Connection> {
    let db = Connection::open_in_memory()?;
    db.execute_batch("PRAGMA foreign_keys=ON;")?;
    db.execute_batch(include_str!("schema.sql"))?;
    db.execute_batch(decks::V2)?;
    db.execute_batch(languages::V3)?;
    db.execute_batch(stats::V4)?;
    install(&db)?;
    db.execute("INSERT INTO decks(name) VALUES('Test')", [])?;
    Ok(db)
}

#[test]
fn template_lifecycle() -> Result<()> {
    let db = profile()?;
    let mut t = factory("Basic");
    t["id"] = json!("");
    t["action"] = json!("save");
    t["name"] = json!("My notes");
    t["fields"].as_array_mut().unwrap().insert(0,json!({"key":"x_memory","format":"Multiline","label":"Memory","mandatory":true,"enabled":true,"hint":"Why?","initial":""}));
    let id = change(&db, &t)?["id"].clone();
    assert!(change(&db, &t).is_err());
    change(&db, &json!({"action":"default","id":id,"deck":1}))?;
    assert_eq!(catalog(&db)?["defaults"]["1"], id);
    let mut note = json!({"kind":id,"deck":1,"front":"手","meaning":"hand","both":true});
    assert!(core::save(&db, &note).is_err());
    note["custom"] = json!({"x_memory":"A mnemonic"});
    core::save(&db, &note)?;
    let dir = tempfile::tempdir()?;
    fs::create_dir(dir.path().join("backups"))?;
    let archive = backup::export(&db, dir.path())?;
    let mut restored = profile()?;
    backup::restore(&mut restored, dir.path(), &archive)?;
    assert_eq!(catalog(&restored)?, catalog(&db)?);
    let result = core::execute(
        &restored,
        &json!({"op":"list","view":"browse","search":"mnemonic"}),
        100,
        0.9,
        10,
    )?;
    assert_eq!(result["cards"][0]["custom"]["x_memory"], "A mnemonic");
    assert_eq!(result["cards"][0]["kind"], id);
    assert_eq!(
        db.query_row("SELECT count(*) FROM cards WHERE note=1", [], |r| r
            .get::<_, usize>(0))?,
        2
    );
    t["id"] = id.clone();
    t["name"] = json!("Renamed");
    t["fields"][0]["label"] = json!("Note");
    t["fields"].as_array_mut().unwrap().reverse();
    change(&db, &t)?;
    assert!(change(&db, &t).is_err());
    t["revision"] = json!(2);
    t["fields"].as_array_mut().unwrap().pop();
    assert_eq!(change(&db, &t)?["affected"], 1);
    let saved = || db.query_row("SELECT custom FROM notes", [], |r| r.get::<_, String>(0));
    assert!(saved()?.contains("mnemonic"));
    t["confirmCount"] = json!(1);
    change(&db, &t)?;
    assert_eq!(saved()?, "{}");
    let delete = json!({"action":"delete","id":id,"revision":3,"confirm":true});
    assert!(change(&db, &delete).is_err());
    db.execute("DELETE FROM notes", [])?;
    change(&db, &delete)?;
    assert_eq!(catalog(&db)?["defaults"], json!({}));
    Ok(())
}

#[test]
fn upgrade_v5_layouts_and_old_archive() -> Result<()> {
    let dir = tempfile::tempdir()?;
    fs::create_dir(dir.path().join("backups"))?;
    let mut db = Connection::open_in_memory()?;
    for schema in [
        include_str!("schema.sql"),
        decks::V2,
        languages::V3,
        stats::V4,
    ] {
        db.execute_batch(schema)?;
    }
    install_v5(&db)?;
    db.execute_batch(
        "UPDATE note_types SET name='My words' WHERE id='Vocabulary';
        INSERT INTO decks(name) VALUES('Study');
        INSERT INTO deck_types VALUES(1,'Vocabulary');",
    )?;
    let archive = backup::export(&db, dir.path())?;
    migrate(&mut db, dir.path())?;
    let copy = Connection::open(dir.path().join("before-v6.db"))?;
    assert_eq!(
        copy.query_row("PRAGMA user_version", [], |row| row.get::<_, i64>(0))?,
        5
    );
    assert_eq!(get(&db, "Vocabulary")?["layout"], json!({}));
    let mut target = profile()?;
    backup::restore(&mut target, dir.path(), &archive)?;
    assert_eq!(catalog(&target)?, catalog(&db)?);
    Ok(())
}

#[test]
fn card_sides_roundtrip_and_reset() -> Result<()> {
    let db = profile()?;
    let mut t = get(&db, "Vocabulary")?;
    t["action"] = json!("save");
    for invalid in [
        json!({"front":[]}),
        json!({"front":[{"key":"front","style":{"size":121}}]}),
        json!({"front":[{"key":"front","style":{"ink":"red"}}]}),
        json!({"back":[{"key":"divider"}]}),
        json!({"front":[{"key":"unknown"}]}),
        json!({"front":[{"key":"front","mode":"invalid"}]}),
    ] {
        t["layout"] = invalid;
        assert!(change(&db, &t).is_err());
    }
    t["layout"] = json!({"front":[{"key":"front","ruby":true,"style":{"ink":"#BBCDEE","size":48}},{"key":"meaning","mode":"hint"}],"reverseBack":[{"key":"pitch"},{"key":"front"}]});
    change(&db, &t)?;
    let saved = get(&db, "Vocabulary")?;
    assert_eq!(saved["layout"], t["layout"]);
    change(
        &db,
        &json!({"action":"reset","id":"Vocabulary","revision":2}),
    )?;
    assert_eq!(get(&db, "Vocabulary")?["layout"], json!({}));
    Ok(())
}

#[test]
fn automation_rules_roundtrip() -> Result<()> {
    let db = profile()?;
    let mut t = get(&db, "Vocabulary")?;
    t["action"] = json!("save");
    let fields = t["fields"].as_array_mut().unwrap();
    let i = fields.iter().position(|f| f["key"] == "meaning").unwrap();
    t["fields"][i]["source"] = json!("audio");
    assert!(change(&db, &t).is_err());
    t["fields"][i]["source"] = json!("kana");
    t["fields"][i]["policy"] = json!("overwrite");
    assert!(change(&db, &t).is_err());
    t["fields"][i]["policy"] = json!("suggest");
    change(&db, &t)?;
    assert_eq!(get(&db, "Vocabulary")?["fields"], t["fields"]);
    Ok(())
}

// Slots 0 and 1 belong to the original forward and optional reverse cards.
// Keep inactive cards so their scheduler state survives a missing field.
pub fn sync_cards(
    db: &Connection,
    kind: &str,
    note: Option<i64>,
    variants: &Value,
) -> Result<[usize; 3]> {
    db.execute_batch("CREATE TEMP TABLE IF NOT EXISTS wanted(note INTEGER,slot INTEGER,PRIMARY KEY(note,slot));DELETE FROM wanted;")?;
    for v in variants
        .as_array()
        .unwrap()
        .iter()
        .filter(|v| v["enabled"] == true)
    {
        let field = text(v, "requires");
        let condition = if field.is_empty() {
            "1".to_string()
        } else if custom(field) {
            format!("trim(coalesce(json_extract(custom,'$.{field}'),''))<>''")
        } else {
            ensure!(
                CORE.iter().any(|(k, _, _)| *k == field),
                "Invalid condition"
            );
            format!("trim(coalesce({field},''))<>''")
        };
        let scope = if note.is_some() { "id=?2" } else { "kind=?2" };
        db.execute(
            &format!("INSERT INTO wanted SELECT id,?1 FROM notes WHERE {scope} AND {condition}"),
            params![
                v["slot"].as_i64(),
                note.map(|n| n.to_string())
                    .unwrap_or_else(|| kind.to_owned())
            ],
        )?;
    }
    let scope = if note.is_some() {
        "note=?1"
    } else {
        "note IN (SELECT id FROM notes WHERE kind=?1)"
    };
    let scope_value = note
        .map(|n| n.to_string())
        .unwrap_or_else(|| kind.to_owned());
    let paused=db.execute(&format!("UPDATE cards SET active=0,revision=revision+1 WHERE {scope} AND reverse>=2 AND active=1 AND (note,reverse) NOT IN wanted"),[scope_value])?;
    let resumed = db.execute(
        "UPDATE cards SET active=1,revision=revision+1 WHERE active=0 AND (note,reverse) IN wanted",
        [],
    )?;
    let added=db.execute("INSERT INTO cards(note,reverse) SELECT note,slot FROM wanted WHERE true ON CONFLICT(note,reverse) DO NOTHING",[])?;
    Ok([added, paused, resumed])
}

const MAX_TEMPLATE: u64 = 2 * 1024 * 1024;
pub fn transfer(db: &Connection, q: &Value) -> Result<Value> {
    use std::io::{Read, Write};
    let path = Path::new(q["path"].as_str().unwrap_or_default());
    ensure!(
        path.is_absolute() && path.extension().is_some_and(|x| x == "json"),
        "Choose a .json file."
    );
    if q["action"] == "export" {
        let t = get(db, text(q, "id"))?;
        let data = serde_json::to_vec_pretty(
            &json!({"format":"meguri-template","version":1,"name":t["name"],"base":t["base"],"fields":t["fields"],"layout":t["layout"],"variants":t["variants"]}),
        )?;
        ensure!(
            data.len() <= MAX_TEMPLATE as usize,
            "Template exceeds 2 MiB."
        );
        let mut file = tempfile::NamedTempFile::new_in(path.parent().unwrap())?;
        file.write_all(&data)?;
        file.persist_noclobber(path).map_err(|e| e.error)?;
        return Ok(json!({"saved":true}));
    }
    ensure!(
        q["action"] == "import" && path.is_file(),
        "Choose a template file."
    );
    let mut data = Vec::new();
    fs::File::open(path)?
        .take(MAX_TEMPLATE + 1)
        .read_to_end(&mut data)?;
    ensure!(
        data.len() <= MAX_TEMPLATE as usize,
        "Template exceeds 2 MiB."
    );
    let t: Value = serde_json::from_slice(&data)?;
    ensure!(
        t["layout"].is_object() && t["variants"].is_array(),
        "Missing template layout"
    );
    ensure!(
        matches!(
            t["format"].as_str(),
            Some("meguri-template" | "kioku-template")
        ) && t["version"] == 1,
        "Unsupported template format."
    );
    validate(&t)?;
    Ok(
        json!({"draft":{"id":"","base":t["base"],"name":t["name"],"fields":t["fields"],"layout":t["layout"],"variants":t["variants"]}}),
    )
}

#[test]
fn generation_and_portable_templates() -> Result<()> {
    let db = profile()?;
    core::save(
        &db,
        &json!({"deck":1,"front":"日","meaning":"day","reading":"ひ","both":true}),
    )?;
    core::save(&db, &json!({"deck":1,"front":"山","meaning":"mountain"}))?;
    let mut t = get(&db, "Vocabulary")?;
    t["action"] = json!("save");
    t["variants"] = json!([{"name":"Read","requires":"reading","enabled":true,"layout":{"front":[{"key":"front"}],"back":[{"key":"reading"}]}}]);
    let changes = change(&db, &t)?["changes"].clone();
    assert_eq!(changes, json!([1, 0, 0]));
    assert_eq!(
        db.query_row("SELECT count(*) FROM cards", [], |r| r.get::<_, usize>(0))?,
        3
    );
    t["confirmCards"] = changes;
    change(&db, &t)?;
    db.execute("UPDATE cards SET due=99,stability=5 WHERE reverse=2", [])?;
    for reading in ["", "ひ"] {
        core::save(
            &db,
            &json!({"deck":1,"note":1,"front":"日","meaning":"day","reading":reading}),
        )?;
        assert_eq!(
            db.query_row(
                "SELECT active FROM cards WHERE reverse=2 AND due=99 AND stability=5",
                [],
                |r| r.get::<_, bool>(0)
            )?,
            !reading.is_empty()
        );
    }
    let dir = tempfile::tempdir()?;
    let path = dir.path().join("test.json");
    let export = json!({"action":"export","path":path,"id":"Vocabulary"});
    transfer(&db, &export)?;
    assert!(transfer(&db, &export).is_err());
    let import = json!({"action":"import","path":path});
    let mut copy = transfer(&db, &import)?["draft"].clone();
    let mut legacy: Value = serde_json::from_slice(&fs::read(&path)?)?;
    assert_eq!(legacy["format"], "meguri-template");
    legacy["format"] = json!("kioku-template");
    fs::write(&path, serde_json::to_vec(&legacy)?)?;
    assert_eq!(transfer(&db, &import)?["draft"], copy);
    assert_eq!(copy["id"], "");
    copy["name"] = json!("Copy");
    copy["action"] = json!("save");
    let saved = change(&db, &copy)?;
    assert_ne!(get(&db, text(&saved, "id"))?["variants"][0]["slot"], 2);
    fs::write(&path, "{}")?;
    assert!(transfer(&db, &import).is_err());
    Ok(())
}

#[test]
fn variant_pause_keeps_ratings_and_rejects_stale_answers() -> Result<()> {
    let db = profile()?;
    let mut t = get(&db, "Vocabulary")?;
    t["action"] = json!("save");
    t["variants"] = json!([{"name":"Recall","requires":"","enabled":true,"layout":{"front":[{"key":"meaning"}]}}]);
    change(&db, &t)?;
    core::save(&db, &json!({"deck":1,"front":"水","meaning":"water"}))?;
    let run = |q: Value| core::execute(&db, &q, 100, 0.9, 10);
    run(json!({"op":"rate","id":2,"revision":0,"rating":3}))?;
    assert_eq!(card_counts(&db)?["2"]["passed"], 1);
    for enabled in [false, true] {
        let mut t = get(&db, "Vocabulary")?;
        t["action"] = json!("save");
        t["variants"][0]["enabled"] = json!(enabled);
        let counts = change(&db, &t)?["changes"].clone();
        assert_eq!(
            counts,
            if enabled {
                json!([0, 0, 1])
            } else {
                json!([0, 1, 0])
            }
        );
        t["confirmCards"] = counts;
        change(&db, &t)?;
        assert_eq!(card_counts(&db)?["2"]["reviews"], 1);
        assert_eq!(
            run(json!({"op":"list","view":"summary"}))?["total"],
            if enabled { 2 } else { 1 }
        );
        assert!(
            core::execute(
                &db,
                &json!({"op":"rate","id":2,"revision":1,"rating":3}),
                10000000,
                0.9,
                10
            )
            .is_err()
        );
    }
    assert!(
        db.prepare("SELECT 1 FROM cards WHERE id=1 AND last IS NULL AND due=0")?
            .exists([])?
    );
    Ok(())
}

#[test]
fn grouped_questions_keep_history() -> Result<()> {
    let db = profile()?;
    let mut t = factory("Basic");
    t["name"] = json!("Fill");
    t["id"] = json!("");
    t["action"] = json!("save");
    t["fields"][0]["format"] = json!("Cloze");
    let kind = change(&db, &t)?["id"].clone();
    let mut note = json!({"deck":1,"kind":kind,"front":"{{c1::a}} {{c2::b::hint}} {{c1::c}}","meaning":"test"});
    let id = core::save(&db, &note)?;
    let browse = core::execute(&db, &json!({"op":"list","view":"browse"}), 100000, 0.9, 10)?;
    assert_eq!(browse["matches"], 1);
    assert_eq!(browse["cards"][0]["siblings"].as_array().unwrap().len(), 2);
    let list = core::execute(&db, &json!({"op":"list","view":"review"}), 100000, 0.9, 10)?;
    let card = &list["cards"][0];
    assert_eq!(card["reverse"], -2);
    core::execute(
        &db,
        &json!({"op":"rate","view":"review","id":card["id"],"revision":card["revision"],"rating":3}),
        100000,
        0.9,
        10,
    )?;
    note["note"] = json!(id);
    note["meaning"] = json!("");
    core::save(&db, &note)?;
    let mut invalid = note.clone();
    invalid["front"] = json!("plain");
    assert!(core::save(&db, &invalid).is_err());
    note["meaning"] = json!("test");
    for text in ["{{c2::b}}", "plain", "{{c1::a}} {{c2::b}}"] {
        note["front"] = json!(text);
        core::save(&db, &note)?;
    }
    assert!(db.prepare("SELECT 1 FROM cards c JOIN reviews r ON c.id=r.card WHERE c.reverse=-2 AND c.active AND c.due>100000")?.exists([])?);
    assert!(
        db.prepare("SELECT 1 FROM cards WHERE reverse=-3 AND last IS NULL AND active")?
            .exists([])?
    );
    for bad in ["{{c0::a}}", "{{c1::}}", "{{c1::a", "{{c1::a {{c2::b}}}}"] {
        note["front"] = json!(bad);
        assert!(core::save(&db, &note).is_err());
    }
    Ok(())
}

#[test]
fn portable_masked_image() -> Result<()> {
    let db = profile()?;
    let dir = tempfile::tempdir()?;
    let dest = tempfile::tempdir()?;
    for root in [dir.path(), dest.path()] {
        fs::create_dir(root.join("media"))?;
        fs::create_dir(root.join("backups"))?;
    }
    let mut t = factory("Basic");
    t["id"] = json!("");
    t["name"] = json!("Atlas");
    t["action"] = json!("save");
    t["fields"].as_array_mut().unwrap().push(json!({"key":"x_img","format":"Occlusion","mandatory":true,"enabled":true,"initial":"","hint":"","label":"Atlas"}));
    let kind = change(&db, &t)?["id"].clone();
    let points = json!([{"x":0,"y":0},{"x":0.5,"y":0.5},{"x":1,"y":0}]);
    let data = json!({"src":"draft","masks":[{"points":points,"group":1},{"points":points,"group":1},{"points":points,"group":2}]});
    let source = Path::new(env!("CARGO_MANIFEST_DIR")).join("docs/screenshots/home.png");
    let mut note = json!({"op":"save","deck":1,"front":"atlas","meaning":"test","kind":kind,"pictures":{"x_img":source},"custom":{"x_img":data.to_string()}});
    let mut failed = note.clone();
    drop(universal::attach(&mut failed, dir.path())?);
    assert_eq!(fs::read_dir(dir.path().join("media"))?.count(), 0);
    for item in universal::attach(&mut note, dir.path())? {
        item.keep()?;
    }
    core::save(&db, &note)?;
    let archive = backup::export(&db, dir.path())?;
    let mut other = profile()?;
    backup::restore(&mut other, dest.path(), &archive)?;
    assert_eq!(backup::audit(&other, dest.path())?["references"], 1);
    assert_eq!(
        other.query_row("SELECT count(*) FROM cards WHERE active=1", [], |r| r
            .get::<_, usize>(0))?,
        2
    );
    let mut pic: Value = serde_json::from_str(note["custom"]["x_img"].as_str().unwrap())?;
    assert_eq!(
        fs::read(dest.path().join(pic["src"].as_str().unwrap()))?,
        fs::read(source)?
    );
    pic["masks"][0]["points"][1]["x"] = json!(1.3);
    note["custom"]["x_img"] = json!(pic.to_string());
    assert!(core::save(&db, &note).is_err());
    Ok(())
}
