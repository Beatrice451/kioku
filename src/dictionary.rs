use super::*;
use rusqlite::OpenFlags;
use std::collections::HashSet;

fn normalize(text: &str) -> String {
    text.trim()
        .to_lowercase()
        .chars()
        .map(|ch| match ch {
            'ァ'..='ヶ' => char::from_u32(ch as u32 - 96).unwrap(),
            'ā' => 'a',
            'ī' => 'i',
            'ū' => 'u',
            'ē' => 'e',
            'ō' => 'o',
            _ => ch,
        })
        .collect()
}

pub fn lookup(text: &str) -> Result<Value> {
    let Some(path) = packs::source("words") else {
        return Ok(json!([]));
    };
    if !path.is_file() {
        return Ok(json!([]));
    }
    let db = Connection::open_with_flags(path, OpenFlags::SQLITE_OPEN_READ_ONLY)?;
    search(&db, text)
}

fn search(db: &Connection, text: &str) -> Result<Value> {
    let key = normalize(text);
    if key.is_empty() || key.len() > 256 {
        return Ok(json!([]));
    }
    // The primary key orders exact forms first. Bound the prefix scan even for one kana.
    let mut stmt = db.prepare(
        "WITH candidates AS MATERIALIZED (
           SELECT id, term, rank FROM terms
           WHERE term >= ?1 AND term < ?2 ORDER BY term, rank, id LIMIT 192
         )
         SELECT word,kana,ruby,en,ru FROM candidates JOIN words USING(id)
         ORDER BY term != ?1, rank, length(term), id",
    )?;
    let mut rows = stmt.query(params![key, format!("{key}\u{10ffff}")])?;
    let mut seen = HashSet::new();
    let mut results = Vec::new();
    while let Some(row) = rows.next()? {
        let word: String = row.get(0)?;
        let kana: String = row.get(1)?;
        let meaning: String = row.get(3)?;
        if !seen.insert((word.clone(), kana.clone(), meaning.clone())) {
            continue;
        }
        results.push(
            json!({"word":word, "kana":kana, "reading":row.get::<_,String>(2)?,
                            "meaning":meaning, "ru":row.get::<_,String>(4)?}),
        );
        if results.len() == 24 {
            break;
        }
    }
    Ok(Value::Array(results))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn exact_before_prefix_and_multiple_readings() -> Result<()> {
        let db = Connection::open_in_memory()?;
        db.execute_batch(
            "CREATE TABLE words(id INTEGER PRIMARY KEY,word,kana,ruby,en,ru);
            CREATE TABLE terms(term,rank,id);
            INSERT INTO words VALUES(1,'日本','にほん','に|ほん','Japan','Япония'),
                (2,'日本語','にほんご','に|ほん|ご','Japanese','японский язык'),
                (3,'日本','にっぽん','にっ|ぽん','Japan','Япония');
            INSERT INTO terms VALUES('nihon',5,1),('nihongo',0,2),('にほん',0,1),
                ('日本',0,1),('日本',1,3),('япония',0,1),('japan',0,1);",
        )?;
        for input in [" Nihon ", "ニホン", "Япония", "Japan"] {
            assert_eq!(search(&db, input)?[0]["reading"], "に|ほん");
        }
        assert_eq!(search(&db, "日本")?[1]["kana"], "にっぽん");
        assert_eq!(search(&db, "nih")?[0]["word"], "日本語");
        assert_eq!(search(&db, "%")?, json!([]));
        assert_eq!(search(&db, "")?, json!([]));
        Ok(())
    }
}

pub fn examples(word: &str, reading: &str, meaning: &str) -> Result<Value> {
    let Some(source) = packs::source("examples") else {
        return Ok(json!([]));
    };
    if !source.is_file() {
        return Ok(json!([]));
    }
    let db = Connection::open_with_flags(source, OpenFlags::SQLITE_OPEN_READ_ONLY)?;
    example_pairs(&db, word, reading, meaning)
}

fn example_pairs(db: &Connection, word: &str, reading: &str, meaning: &str) -> Result<Value> {
    let mut stmt = db.prepare(
        "SELECT jp,en FROM examples WHERE word=? AND kana=? AND meaning=?
         ORDER BY rank,jp LIMIT 12",
    )?;
    let rows = stmt.query_map(params![word, reading, meaning], |row| {
        let jp: String = row.get(0)?;
        let en: String = row.get(1)?;
        Ok(json!([jp, en]))
    })?;
    Ok(Value::Array(rows.collect::<rusqlite::Result<_>>()?))
}

#[test]
fn examples_respect_reading_sense_and_order() -> Result<()> {
    let db = Connection::open_in_memory()?;
    db.execute_batch(
        "CREATE TABLE examples(word,kana,meaning,rank,jp,en);
        INSERT INTO examples VALUES('端','はし','edge',2,'B','b'), ('端','はし','edge',1,'A','a'),
            ('端','はし','beginning',0,'C','c'), ('端','はじ','edge',0,'D','d');",
    )?;
    assert_eq!(
        example_pairs(&db, "端", "はし", "edge")?,
        json!([["A", "a"], ["B", "b"]])
    );
    assert_eq!(example_pairs(&db, "橋", "はし", "bridge")?, json!([]));
    Ok(())
}

// The character and vocabulary indexes are optional, read-only siblings.
pub fn kanji(input: &str, details: bool) -> Result<Value> {
    let source = packs::source("kanji").ok_or_else(|| anyhow::anyhow!("Kanji not installed"))?;
    let db = Connection::open_with_flags(source, OpenFlags::SQLITE_OPEN_READ_ONLY)?;
    if details {
        let (summary, extra): (String, String) = db.query_row(
            "SELECT summary,details FROM glyphs WHERE symbol=?",
            [input.trim()],
            |row| Ok((row.get(0)?, row.get(1)?)),
        )?;
        let mut data: Value = serde_json::from_str(&summary)?;
        let metadata: serde_json::Map<String, Value> = serde_json::from_str(&extra)?;
        data.as_object_mut()
            .ok_or_else(|| anyhow::anyhow!("Invalid character record"))?
            .extend(metadata);
        return Ok(data);
    }
    kanji_matches(&db, input)
}

fn kanji_matches(db: &Connection, input: &str) -> Result<Value> {
    let key = normalize(input);
    if key.is_empty() || key.len() > 128 {
        return Ok(json!([]));
    }
    let mut stmt = db.prepare(
        "WITH candidates AS MATERIALIZED (
           SELECT symbol, kana, term, rank FROM terms
           WHERE term >= ?1 AND term < ?2 ORDER BY term, rank, symbol LIMIT 256
         )
         SELECT symbol, kana, summary FROM candidates JOIN glyphs USING(symbol)
         ORDER BY term != ?1, rank, length(term), symbol",
    )?;
    let mut rows = stmt.query(params![key, format!("{key}\u{10ffff}")])?;
    let mut seen = HashSet::new();
    let mut matches = Vec::new();
    while let Some(row) = rows.next()? {
        if !seen.insert(row.get::<_, String>(0)?) {
            continue;
        }
        let mut entry: Value = serde_json::from_str(&row.get::<_, String>(2)?)?;
        let reading: String = row.get(1)?;
        if entry["kana"] != reading {
            entry["exampleMeaning"] = Value::Null;
        }
        entry["kana"] = json!(reading);
        entry["reading"] = json!(reading);
        matches.push(entry);
        if matches.len() == 24 {
            break;
        }
    }
    Ok(Value::Array(matches))
}

#[test]
fn kanji_uses_matched_reading_and_deduplicates() -> Result<()> {
    let db = Connection::open_in_memory()?;
    db.execute_batch(r#"CREATE TABLE glyphs(symbol,summary);
        CREATE TABLE terms(term,rank,symbol,kana);
        INSERT INTO glyphs VALUES('水','{"word":"水","kana":"みず","onyomi":"スイ","kunyomi":"みず","exampleMeaning":"water"}');
        INSERT INTO terms VALUES('sui',250,'水','すい'),('すい',250,'水','すい'),('mizu',0,'水','みず'),('水',0,'水','みず'),('sui2',0,'水','みず');"#)?;
    for key in ["sui", "スイ"] {
        let hits = kanji_matches(&db, key)?;
        assert_eq!(hits.as_array().unwrap().len(), 1);
        assert_eq!(hits[0]["reading"], "すい");
        assert!(hits[0]["exampleMeaning"].is_null());
    }
    assert_eq!(kanji_matches(&db, "mizu")?[0]["onyomi"], "スイ");
    assert_eq!(kanji_matches(&db, "水")?[0]["exampleMeaning"], "water");
    Ok(())
}

pub fn pronunciation(word: &str, kana: &str) -> Result<Value> {
    let read = |file: PathBuf| -> Option<Value> {
        let db = Connection::open_with_flags(&file, OpenFlags::SQLITE_OPEN_READ_ONLY).ok()?;
        pronunciation_in(&db, &file.with_file_name("voices"), word, kana).ok()
    };
    let pitch = packs::source("pitch");
    let audio = packs::source("audio");
    let combined = pitch == audio;
    let a = pitch.and_then(read).unwrap_or_default();
    if combined && !a.is_null() {
        return Ok(a);
    }
    let b = audio.and_then(read).unwrap_or_default();
    Ok(
        json!({"pitches":a["pitches"].as_array().cloned().unwrap_or_default(),"audio":b["audio"].as_str().unwrap_or("")}),
    )
}

fn pronunciation_in(
    db: &Connection,
    voices: &std::path::Path,
    word: &str,
    kana: &str,
) -> Result<Value> {
    let (pitches, voice): (String, String) = db.query_row(
        "SELECT pitches,voice FROM pronunciation WHERE word=? AND kana=?",
        params![word.trim(), normalize(kana)],
        |r| Ok((r.get(0)?, r.get(1)?)),
    )?;
    let pitches: Vec<u16> = serde_json::from_str(&pitches)?;
    let clip = voices.join(&voice);
    let valid = packs::valid_clip(&voice) && clip.is_file() && !clip.is_symlink();
    Ok(json!({"pitches":pitches,"audio":if valid {clip.to_str().unwrap_or_default()} else {""}}))
}

#[test]
fn pronunciation_requires_exact_pair_and_local_clip() -> Result<()> {
    let dir = tempfile::tempdir()?;
    let db = Connection::open_in_memory()?;
    db.execute_batch("CREATE TABLE pronunciation(word,kana,pitches,voice);
        INSERT INTO pronunciation VALUES('橋','はし','[2]','../bad.mp3'),('箸','はし','[1]',''),('日本','にっぽん','[3,0]','');")?;
    let get = |w, k| pronunciation_in(&db, dir.path(), w, k);
    assert_eq!(get("橋", "ハシ")?, json!({"pitches":[2],"audio":""}));
    assert_eq!(get("箸", "はし")?["pitches"], json!([1]));
    assert!(get("日本", "にほん").is_err());
    let name = format!("{}.mp3", "a".repeat(64));
    db.execute(
        "UPDATE pronunciation SET voice=? WHERE word='日本'",
        [&name],
    )?;
    assert_eq!(get("日本", "にっぽん")?["audio"], "");
    let file = dir.path().join(name);
    fs::write(&file, b"fixture")?;
    assert_eq!(
        get("日本", "にっぽん")?,
        json!({"pitches":[3,0],"audio":file})
    );
    Ok(())
}
