// CSV import is prepared and committed with the same parser. Preview does
// not write notes. The source digest binds confirmation to the reviewed file.
use super::*;
use anyhow::Context;
use std::collections::{HashMap, HashSet};
use std::io::Read;

const NAMES: [&str; 11] = [
    "front",
    "meaning",
    "reading",
    "extra",
    "tags",
    "pitch",
    "kind",
    "ru",
    "translation",
    "onyomi",
    "kunyomi",
];
fn field_names(header: &str) -> &str {
    match header
        .trim()
        .trim_start_matches('\u{feff}')
        .to_lowercase()
        .as_str()
    {
        "expression" | "word" | "prompt" | "kanji" | "japanese" | "слово" | "front" => "front",
        "meaning" | "back" | "translation" | "english" | "перевод" => "meaning",
        "russian" | "ru" | "русский" => "ru",
        "example translation" | "example_translation" | "sentence_translation" => "translation",
        "onyomi" => "onyomi",
        "kunyomi" => "kunyomi",
        "reading" | "kana" | "furigana" | "чтение" => "reading",
        "example" | "sentence" | "extra" | "пример" => "extra",
        "tags" | "tag" | "теги" => "tags",
        "pitch" | "accent" => "pitch",
        "kind" | "type" => "kind",
        _ => "",
    }
}
fn key(s: &str) -> String {
    s.trim().to_lowercase()
}

pub fn process(db: &Connection, q: &Value, preview: bool) -> Result<Value> {
    let path = q["path"]
        .as_str()
        .ok_or_else(|| anyhow::anyhow!("Choose a CSV or TSV file"))?;
    let deck = q["id"].as_i64().unwrap_or(0);
    ensure!(
        db.query_row(
            "SELECT EXISTS(SELECT 1 FROM decks WHERE id=?)",
            [deck],
            |r| r.get::<_, bool>(0)
        )?,
        "Select an existing deck"
    );
    let mut file = fs::File::open(path)?;
    ensure!(file.metadata()?.is_file(), "Expected a regular file");
    let mut bytes = Vec::new();
    // Snapshot the small text file once so it cannot change after validation.
    (&mut file)
        .take(64 * 1024 * 1024 + 1)
        .read_to_end(&mut bytes)?;
    ensure!(
        bytes.len() <= 64 * 1024 * 1024,
        "Split the input into files of at most 64 MiB"
    );
    let digest = blake3::hash(&bytes).to_hex().to_string();
    if !preview && let Some(prior) = q["digest"].as_str() {
        ensure!(
            prior == digest,
            "File changed. Open it again to review the new contents."
        );
    }
    let mut csv = csv::ReaderBuilder::new()
        .delimiter(if path.to_ascii_lowercase().ends_with(".tsv") {
            b'\t'
        } else {
            b','
        })
        .from_reader(bytes.as_slice());
    let headers = csv.headers()?.iter().map(str::to_owned).collect::<Vec<_>>();
    ensure!(!headers.is_empty(), "Empty file");
    let mut map = HashMap::new();
    for name in NAMES {
        let index = q["mapping"][name].as_i64().unwrap_or_else(|| {
            headers
                .iter()
                .position(|h| field_names(h) == name)
                .map_or(-1, |n| n as i64)
        });
        ensure!(
            index >= -1 && index < headers.len() as i64,
            "Invalid column for {name}"
        );
        map.insert(name, index);
    }
    let mapped = map["front"] >= 0 && map["meaning"] >= 0 && map["front"] != map["meaning"];
    ensure!(
        preview || mapped,
        "Choose distinct columns for Prompt and Meaning"
    );
    let mut seen: HashSet<String> = db
        .prepare("SELECT front FROM notes WHERE deck=?")?
        .query_map([deck], |r| Ok(key(&r.get::<_, String>(0)?)))?
        .collect::<rusqlite::Result<_>>()?;
    let mut duplicates = 0;
    let mut invalid = 0;
    let mut total = 0;
    let mut inserted = 0;
    let mut examples = vec![];
    for (i, record) in csv.records().enumerate() {
        let row = record.with_context(|| format!("Invalid table record {}", i + 2))?;
        total += 1;
        if !mapped {
            continue;
        }
        let get = |name: &str| row.get(map[name] as usize).unwrap_or("").trim();
        let a = get("front");
        let b = get("meaning");
        if a.is_empty() || b.is_empty() {
            ensure!(preview, "Record {} has an empty prompt or meaning", i + 2);
            invalid += 1;
            continue;
        }
        let duplicate = !seen.insert(key(a));
        if duplicate {
            duplicates += 1;
        }
        if preview {
            if examples.len() < 3 {
                examples.push(json!({"front":a.chars().take(70).collect::<String>(),"meaning":b.chars().take(70).collect::<String>(),"duplicate":duplicate}));
            }
            continue;
        }
        if duplicate && q["skip"] == true {
            continue;
        }
        let mut note = json!({"deck":deck,"both":q["both"]==true});
        for name in NAMES {
            note[name] = json!(get(name));
        }
        if !matches!(get("kind"), "Vocabulary" | "Kanji" | "Grammar" | "Basic") {
            note["kind"] = json!(if map["reading"] >= 0 {
                "Vocabulary"
            } else {
                "Basic"
            });
        }
        core::save(db, &note)?;
        inserted += 1;
    }
    if !preview && let Some(count) = q["expectedDuplicates"].as_i64() {
        ensure!(count == duplicates, "Deck changed. Preview the file again.");
    }
    Ok(
        json!({"headers":headers,"mapping":map,"digest":digest,"mapped":mapped,"examples":examples,
        "total":total,"duplicates":duplicates,"invalid":invalid,"inserted":inserted}),
    )
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn mapping_and_duplicate_policy() -> Result<()> {
        let db = Connection::open_in_memory()?;
        db.execute_batch(include_str!("schema.sql"))?;
        db.execute_batch(decks::V2)?;
        db.execute_batch(languages::V3)?;
        db.execute_batch(stats::V4)?;
        templates::install(&db)?;
        db.execute("INSERT INTO decks(name) VALUES('Test')", [])?;
        let table = tempfile::NamedTempFile::new()?;
        fs::write(table.path(), "A,B,Kana\nWater,水,みず\nWater,水,みず\n")?;
        let mut q = json!({"path":table.path(),"id":1,"skip":true,"both":true});
        assert_eq!(process(&db, &q, true)?["mapped"], false);
        q["mapping"] = json!({"front":1,"meaning":0});
        let report = process(&db, &q, true)?;
        assert_eq!(report["duplicates"], 1);
        assert_eq!(report["examples"][0]["front"], "水");
        assert_eq!(
            db.query_row("SELECT COUNT(*) FROM notes", [], |r| r.get::<_, usize>(0))?,
            0
        );
        q["digest"] = report["digest"].clone();
        assert_eq!(process(&db, &q, false)?["inserted"], 1);
        assert_eq!(
            db.query_row("SELECT COUNT(*) FROM cards", [], |r| r.get::<_, usize>(0))?,
            2
        );
        assert_eq!(process(&db, &q, true)?["duplicates"], 2);
        fs::write(table.path(), "A,B,Kana\nMoon,月,つき\n")?;
        assert!(process(&db, &q, false).is_err());
        Ok(())
    }
}
