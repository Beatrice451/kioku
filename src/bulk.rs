use super::*;
use anyhow::Context;
use std::collections::HashMap;

fn field<'a>(note: &'a Value, key: &str) -> &'a Value {
    if key.starts_with("x_") {
        &note["custom"][key]
    } else {
        &note[key]
    }
}
fn set(note: &mut Value, key: &str, value: Value) {
    if key.starts_with("x_") {
        note["custom"][key] = value;
    } else {
        note[key] = value;
    }
}
fn spec<'a>(template: &'a Value, key: &str) -> Result<&'a Value> {
    template["fields"]
        .as_array()
        .unwrap()
        .iter()
        .find(|f| f["key"] == key && f["enabled"] == true)
        .ok_or_else(|| {
            anyhow::anyhow!(
                "Field {key} is unavailable in {}. Select notes with matching fields.",
                template["name"]
            )
        })
}
fn edit(note: &mut Value, q: &Value, source: &Value, target: &Value) -> Result<()> {
    let value = q["value"].as_str().unwrap_or("").trim();
    match q["action"].as_str() {
        Some("move") => note["deck"] = q["destination"].clone(),
        Some("addTags" | "removeTags") => {
            ensure!(!value.is_empty(), "Enter tags separated by spaces.");
            let mut tags = note["tags"]
                .as_str()
                .unwrap_or("")
                .split_whitespace()
                .collect::<Vec<_>>();
            for t in value.split_whitespace() {
                if q["action"] == "removeTags" {
                    tags.retain(|v| *v != t);
                } else if !tags.contains(&t) {
                    tags.push(t);
                }
            }
            note["tags"] = json!(tags.join(" "));
        }
        Some("replace" | "append") => {
            let key = q["field"].as_str().unwrap_or("");
            spec(source, key)?;
            ensure!(key != "audio", "Use the note editor for audio.");
            let old = field(note, key).as_str().unwrap_or_default();
            let text = if q["action"] == "append" {
                ensure!(!value.is_empty(), "Enter text to append.");
                format!("{old} {value}").trim().to_string()
            } else {
                value.to_string()
            };
            set(note, key, json!(text));
        }
        Some("convert") => {
            let original = note.clone();
            for (dest, from) in q["mapping"].as_object().context("Missing mapping")? {
                let key = from.as_str().context("Invalid source field")?;
                spec(target, dest)?;
                spec(source, key)?;
                ensure!(
                    key != "audio" && dest != "audio",
                    "Audio is transferred separately."
                );
                set(note, dest, field(&original, key).clone());
            }
            note["kind"] = target["id"].clone();
        }
        _ => bail!("Unknown bulk action"),
    }
    Ok(())
}

// The preview runs the same validations and generation rules as the commit.
// Recheck the selection and revisions before applying an approved operation.
pub fn apply(db: &Connection, q: &Value, now: i64) -> Result<Value> {
    let mut notes = query::selection(db, q, now)?;
    ensure!(!notes.is_empty(), "Select notes first.");
    ensure!(
        Some(notes.len() as u64) == q["count"].as_u64(),
        "Selection changed. Refresh and select again."
    );
    let mut hash = blake3::Hasher::new();
    for key in [
        "action",
        "destination",
        "value",
        "field",
        "mapping",
        "slot",
        "target",
    ] {
        hash.update(q[key].to_string().as_bytes()).update(&[0]);
    }
    let mut types = HashMap::new();
    for n in &notes {
        hash.update(n["note"].to_string().as_bytes())
            .update(n["stamp"].as_str().unwrap().as_bytes())
            .update(n["siblings"].to_string().as_bytes());
        let kind = n["kind"].as_str().unwrap_or_default();
        if !types.contains_key(kind) {
            let t = templates::get(db, kind)?;
            hash.update(t["revision"].to_string().as_bytes());
            types.insert(kind.to_owned(), t);
        }
    }
    let target = if q["action"] == "convert" {
        let t = templates::get(db, q["target"].as_str().unwrap_or_default())?;
        hash.update(t["revision"].to_string().as_bytes());
        t
    } else {
        Value::Null
    };
    let token = hash.finalize().to_hex().to_string();
    let commit = q["confirm"].is_string();
    ensure!(
        !commit || q["confirm"] == token,
        "Selection or templates changed. Preview again."
    );
    if q["action"] == "move" {
        ensure!(
            db.prepare("SELECT 1 FROM decks WHERE id=?")?
                .exists([q["destination"].as_i64()])?,
            "Select a destination deck."
        );
    }
    db.execute_batch("SAVEPOINT batch")?;
    let result = (|| -> Result<Value> {
        let mut changed = 0;
        let mut examples = Vec::new();
        let card_action = matches!(q["action"].as_str(), Some("pause" | "resume"));
        for note in &mut notes {
            let before = note.clone();
            if card_action {
                let slot = q["slot"].as_i64().context("Select a card type")?;
                let pause = q["action"] == "pause";
                let n=db.execute("UPDATE cards SET suspended=?1,revision=revision+1 WHERE note=?2 AND active=1 AND suspended<>?1 AND (?3=-1 OR reverse=?3)",params![pause,note["note"].as_i64(),slot])?;
                if n == 0 {
                    continue;
                }
                changed += n;
            } else {
                edit(note, q, &types[note["kind"].as_str().unwrap()], &target)?;
                if *note == before {
                    continue;
                }
                core::save(db, note)
                    .with_context(|| format!("Cannot edit {}", before["front"]))
                    .map_err(|e| anyhow::anyhow!("{e:#}"))?;
                changed += 1;
            }
            if examples.len() < 3 {
                let key = match q["action"].as_str() {
                    Some("addTags" | "removeTags") => "tags",
                    Some("replace" | "append") => q["field"].as_str().unwrap_or("front"),
                    _ => "front",
                };
                let short = |v: &Value| {
                    v.as_str()
                        .unwrap_or_default()
                        .chars()
                        .take(55)
                        .collect::<String>()
                };
                let old = short(field(&before, key));
                let new = short(field(note, key));
                examples.push(if old == new {
                    short(&before["front"])
                } else {
                    format!("{old} → {new}")
                });
            }
        }
        ensure!(changed > 0, "Nothing to change for this selection.");
        Ok(
            json!({"token":token,"changed":changed,"unit":if card_action{"cards"}else{"notes"},"examples":examples,"done":commit}),
        )
    })();
    if !commit || result.is_err() {
        db.execute_batch("ROLLBACK TO batch")?;
    }
    db.execute_batch("RELEASE batch")?;
    result
}

#[cfg(test)]
mod tests {
    use super::*;
    fn setup() -> Result<Connection> {
        let db = Connection::open_in_memory()?;
        for sql in [
            include_str!("schema.sql"),
            decks::V2,
            languages::V3,
            stats::V4,
        ] {
            db.execute_batch(sql)?;
        }
        templates::install(&db)?;
        db.execute_batch("INSERT INTO decks(name) VALUES('One'),('Two')")?;
        for front in ["Water", "water", "木"] {
            core::save(
                &db,
                &json!({"deck":1,"front":front,"meaning":"Meaning","tags":"keep old","both":true}),
            )?;
        }
        Ok(db)
    }
    fn commit(db: &Connection, mut q: Value) -> Result<()> {
        q["confirm"] = apply(db, &q, 100)?["token"].clone();
        assert_eq!(apply(db, &q, 100)?["done"], true);
        Ok(())
    }
    #[test]
    fn duplicates_mapping_tags_and_conflicts() -> Result<()> {
        let db = setup()?;
        let q = json!({"scope":"duplicates","all":true,"count":2,"action":"addTags","value":"keep new"});
        let token = apply(&db, &q, 100)?;
        assert_eq!(token["changed"], 2);
        assert!(
            !db.prepare("SELECT 1 FROM notes WHERE tags LIKE '%new%'")?
                .exists([])?
        );
        commit(&db, q.clone())?;
        let mut stale = q.clone();
        stale["confirm"] = token["token"].clone();
        assert!(apply(&db, &stale, 100).is_err());
        commit(
            &db,
            json!({"ids":[1,2],"count":2,"action":"removeTags","value":"old"}),
        )?;
        commit(
            &db,
            json!({"ids":[1,2],"count":2,"action":"move","destination":2}),
        )?;
        commit(
            &db,
            json!({"ids":[1,2],"count":2,"action":"convert","target":"Basic","mapping":{"meaning":"front","front":"meaning"}}),
        )?;
        assert!(db.prepare("SELECT 1 FROM notes WHERE id=1 AND kind='Basic' AND deck=2 AND front='Meaning' AND meaning='Water' AND tags='keep new'")?.exists([])?);
        assert!(
            db.prepare("SELECT 1 FROM notes WHERE id=3 AND deck=1 AND tags='keep old'")?
                .exists([])?
        );
        Ok(())
    }
    #[test]
    fn all_except_and_atomic_failure() -> Result<()> {
        let db = setup()?;
        commit(
            &db,
            json!({"all":true,"ids":[2],"count":2,"action":"append","field":"meaning","value":"more"}),
        )?;
        assert_eq!(
            db.query_row(
                "SELECT count(*) FROM notes WHERE meaning='Meaning more' AND id<>2",
                [],
                |r| r.get::<_, usize>(0)
            )?,
            2
        );
        db.execute("UPDATE notes SET reading='みず' WHERE id=1", [])?;
        let q = json!({"ids":[1,2],"count":2,"action":"convert","target":"Basic","mapping":{"front":"reading"}});
        assert!(apply(&db, &q, 100).is_err());
        assert!(
            db.prepare("SELECT 1 FROM notes WHERE id=1 AND front='Water' AND kind='Vocabulary'")?
                .exists([])?
        );
        assert!(apply(&db,&json!({"ids":[1],"count":1,"action":"replace","field":"audio","value":"/tmp/test"}),100).is_err());
        Ok(())
    }

    #[test]
    fn suspension_is_independent_and_preserves_state() -> Result<()> {
        let db = setup()?;
        db.execute_batch("UPDATE cards SET due=99,last=10,stability=4 WHERE id=2")?;
        commit(&db, json!({"ids":[1],"count":1,"action":"pause","slot":1}))?;
        let r = core::execute(
            &db,
            &json!({"op":"list","view":"browse","scope":"paused"}),
            100,
            0.9,
            10,
        )?;
        assert_eq!(r["matches"], 1);
        assert_eq!(r["remaining"], 1);
        assert!(study::validate(&db, &json!({}), 100, 10, 2).is_err());
        commit(&db, json!({"ids":[1],"count":1,"action":"resume","slot":1}))?;
        assert!(
            db.prepare(
                "SELECT 1 FROM cards WHERE id=2 AND suspended=0 AND due=99 AND stability=4"
            )?
            .exists([])?
        );
        Ok(())
    }
}
