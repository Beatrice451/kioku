// GUI snapshots are bounded. Full card text is materialized only for the
// current page or the next review. Deck counters include descendants.
use super::*;
use rusqlite::functions::FunctionFlags;
use std::collections::{BTreeSet, HashMap};

const PAGE: i64 = 40;
const COLUMNS: &str = "SELECT c.id,n.id,n.deck,c.reverse,c.due,c.last,c.revision,n.front,n.reading,n.meaning,n.extra,n.tags,n.audio,n.pitch,n.kind,n.ru,n.translation,n.onyomi,n.kunyomi,n.custom,EXISTS(SELECT 1 FROM cards sibling WHERE sibling.note=n.id AND sibling.reverse=1),(SELECT json_group_array(json_object('slot',s.reverse,'paused',s.suspended,'revision',s.revision)) FROM cards s WHERE s.note=n.id AND s.active=1),(SELECT media FROM anki_imports WHERE note=n.id)";
const FROM: &str = " FROM cards c JOIN notes n ON n.id=c.note";
const ORDER: &str = " ORDER BY c.last IS NULL,c.due,c.id";
const TREE: &str = "WITH RECURSIVE branch(id) AS (SELECT ?1 UNION SELECT decks.id FROM decks JOIN branch ON decks.parent=branch.id) ";
const MATCH:&str=" FROM cards c JOIN notes n ON c.note=n.id JOIN decks d ON d.id=n.deck WHERE c.active=1 AND (?1=0 OR n.deck IN branch)
 AND (?2='' OR tagged(n.tags,?2)) AND (?3='' OR contains_text(n.front||' '||plain_reading(n.reading)||' '||n.meaning||' '||coalesce(n.tags,'')||' '||coalesce(n.extra,'')||' '||coalesce(n.ru,'')||' '||coalesce(n.translation,'')||' '||coalesce(n.onyomi,'')||' '||coalesce(n.kunyomi,'')||' '||coalesce((SELECT group_concat(value,' ') FROM json_each(n.custom)),'')||' '||d.name,?3))";

fn install_filters(db: &Connection) -> Result<()> {
    let flags = FunctionFlags::SQLITE_UTF8 | FunctionFlags::SQLITE_DETERMINISTIC;
    db.create_scalar_function("prompt_key", 1, flags, |ctx| {
        Ok(ctx.get_raw(0).as_str().unwrap_or("").trim().to_lowercase())
    })?;
    db.create_scalar_function("plain_reading", 1, flags, |ctx| {
        let s = ctx.get_raw(0).as_str().unwrap_or("");
        Ok(s.split('|')
            .map(|part| {
                part.split_once(':')
                    .filter(|(n, _)| n.parse::<u32>().is_ok())
                    .map_or(part, |(_, r)| r)
            })
            .collect::<String>())
    })?;
    db.create_scalar_function("contains_text", 2, flags, |ctx| {
        let text = ctx.get_raw(0).as_str().unwrap_or("");
        let query = ctx.get_raw(1).as_str().unwrap_or("");
        Ok(text.to_lowercase().contains(query))
    })?;
    db.create_scalar_function("tagged", 2, flags, |ctx| {
        let text = ctx.get_raw(0).as_str().unwrap_or("");
        let tag = ctx.get_raw(1).as_str().unwrap_or("");
        Ok(text
            .split_whitespace()
            .any(|t| t == tag || t.strip_prefix(tag).is_some_and(|s| s.starts_with('/'))))
    })?;
    Ok(())
}

fn cards(db: &Connection, sql: &str, p: impl rusqlite::Params, now: i64) -> Result<Vec<Value>> {
    let mut st = db.prepare(sql)?;
    let mut rows = st.query(p)?;
    let mut out = vec![];
    while let Some(r) = rows.next()? {
        let num = |i: usize| r.get::<_, i64>(i);
        let due = num(4)?;
        let last: Option<i64> = r.get(5)?;
        let state = match last {
            None => 0,
            Some(t) if due.saturating_sub(t) < 86400 => 1,
            _ => 2,
        };
        let mut c = json!({"id":num(0)?,"note":num(1)?,"deck":num(2)?,"reverse":num(3)?,"revision":num(6)?,"state":state,"ready":due<=now,"due":due});
        for (i, key) in [
            "front",
            "reading",
            "meaning",
            "extra",
            "tags",
            "audio",
            "pitch",
            "kind",
            "ru",
            "translation",
            "onyomi",
            "kunyomi",
        ]
        .iter()
        .enumerate()
        {
            c[key] = json!(r.get::<_, Option<String>>(i + 7)?.unwrap_or_default());
        }
        c["custom"] = serde_json::from_str(&r.get::<_, String>(19)?)?;
        c["both"] = json!(r.get::<_, bool>(20)?);
        c["siblings"] = serde_json::from_str(&r.get::<_, String>(21)?)?;
        if let Some(media) = r.get::<_, Option<String>>(22)? {
            c["attachments"] = serde_json::from_str(&media)?;
        }
        c["stamp"] = json!(fingerprint(&c));
        out.push(c);
    }
    Ok(out)
}
fn fingerprint(c: &Value) -> String {
    let mut h = blake3::Hasher::new();
    for field in [
        "deck",
        "front",
        "reading",
        "meaning",
        "extra",
        "tags",
        "audio",
        "pitch",
        "kind",
        "ru",
        "translation",
        "onyomi",
        "kunyomi",
        "custom",
    ] {
        h.update(c[field].to_string().as_bytes()).update(&[0]);
    }
    h.finalize().to_hex().to_string()
}
pub fn current_stamp(db: &Connection, id: i64) -> Result<Value> {
    let c = cards(
        db,
        &format!("{COLUMNS}{FROM} WHERE n.id=? LIMIT 1"),
        [id],
        0,
    )?;
    Ok(c.first().ok_or_else(|| anyhow::anyhow!("Missing note"))?["stamp"].clone())
}
pub fn check_edit(db: &Connection, id: i64, q: &Value) -> Result<()> {
    if let Some(stamp) = q["stamp"].as_str() {
        ensure!(
            current_stamp(db, id)? == stamp,
            "This note changed. Copy your edits and reopen the note."
        );
    }
    Ok(())
}

fn filter(q: &Value) -> String {
    let extra = match q["scope"].as_str() {
        Some("duplicates") => {
            " AND prompt_key(n.front) IN (SELECT prompt_key(front) FROM notes WHERE ?1=0 OR deck IN branch GROUP BY prompt_key(front) HAVING count(*)>1)"
        }
        Some("paused") => {
            " AND EXISTS (SELECT 1 FROM cards s WHERE s.note=n.id AND s.active=1 AND s.suspended=1)"
        }
        _ => "",
    };
    format!("{MATCH}{extra}")
}

pub fn selection(db: &Connection, q: &Value, now: i64) -> Result<Vec<Value>> {
    install_filters(db)?;
    let selection = filter(q);
    let restriction = if q["all"] == true {
        " AND n.id NOT IN (SELECT value FROM json_each(?4))"
    } else {
        " AND n.id IN (SELECT value FROM json_each(?4))"
    };
    let sql = format!(
        "{TREE}{COLUMNS}{selection} AND c.id=(SELECT min(s.id) FROM cards s WHERE s.note=n.id AND s.active=1){restriction} ORDER BY n.id"
    );
    let deck = q["selected"].as_i64().unwrap_or(0);
    let tag = q["tag"].as_str().unwrap_or("");
    let term = q["search"].as_str().unwrap_or("").trim().to_lowercase();
    let ids = q["ids"]
        .as_array()
        .map(|_| q["ids"].to_string())
        .unwrap_or_else(|| "[]".into());
    cards(db, &sql, params![deck, tag, term, ids], now)
}

pub fn fill(db: &Connection, q: &Value, out: &mut Value, now: i64) -> Result<()> {
    let mut decks = decks::list(db)?;
    let view = q["view"].as_str().unwrap_or("legacy");
    if view == "legacy" {
        out["cards"] = json!(cards(
            db,
            &format!("{COLUMNS}{FROM} WHERE c.active=1{ORDER}"),
            [],
            now
        )?);
        out["decks"] = json!(decks);
        return Ok(());
    }
    let mut totals = HashMap::<i64, [i64; 4]>::new();
    let mut st=db.prepare("SELECT deck,COUNT(*),COUNT(*) FILTER(WHERE due<=?1 AND cards.id NOT IN hidden AND last IS NULL),COUNT(*) FILTER(WHERE due<=?1 AND cards.id NOT IN hidden AND due-last<86400),COUNT(*) FILTER(WHERE due<=?1 AND cards.id NOT IN hidden AND due-last>=86400) FROM cards JOIN notes ON notes.id=cards.note WHERE cards.active=1 GROUP BY deck")?;
    let mut rows = st.query([now])?;
    let mut all = [0; 4];
    while let Some(r) = rows.next()? {
        let id: i64 = r.get(0)?;
        let row: [i64; 4] = [r.get(1)?, r.get(2)?, r.get(3)?, r.get(4)?];
        for i in 0..4 {
            all[i] += row[i];
        }
        totals.insert(id, row);
    }
    let direct = totals.clone();
    for d in &decks {
        let own = direct
            .get(&d["id"].as_i64().unwrap())
            .copied()
            .unwrap_or_default();
        for ancestor in d["ancestors"].as_array().unwrap() {
            let dest = totals.entry(ancestor.as_i64().unwrap()).or_default();
            for i in 0..4 {
                dest[i] += own[i];
            }
        }
    }
    for d in &mut decks {
        let counts = totals
            .get(&d["id"].as_i64().unwrap())
            .copied()
            .unwrap_or_default();
        d["total"] = json!(counts[0]);
        d["counts"] = json!(&counts[1..]);
    }
    out["decks"] = json!(decks);
    out["total"] = json!(all[0]);
    out["counts"] = json!(&all[1..]);
    out["cards"] = json!([]);
    if view != "browse" && view != "review" {
        return Ok(());
    }
    install_filters(db)?;
    let deck = q["selected"].as_i64().unwrap_or(0);
    let tag = q["tag"].as_str().unwrap_or("");
    let term = q["search"].as_str().unwrap_or("").trim().to_lowercase();
    let left = out["left"].as_i64().unwrap_or(0);
    let review_left = out["reviewLeft"].as_i64().unwrap_or(0);
    let selection = filter(q);
    let (notes, learning, reviews, new): (i64, i64, i64, i64) = db.query_row(
        &format!(
            "{TREE}SELECT
        COUNT(DISTINCT c.note),
        COUNT(*) FILTER(WHERE due<=?4 AND c.id NOT IN hidden AND due-last<86400),
        COUNT(*) FILTER(WHERE due<=?4 AND c.id NOT IN hidden AND due-last>=86400),
        COUNT(*) FILTER(WHERE due<=?4 AND c.id NOT IN hidden AND last IS NULL){selection}"
        ),
        params![deck, tag, term, now],
        |r| Ok((r.get(0)?, r.get(1)?, r.get(2)?, r.get(3)?)),
    )?;
    out["matches"] = json!(notes);
    out["remaining"] = json!(learning + review_left.min(reviews) + left.min(new));
    let query = format!("{TREE}{COLUMNS}{selection}");
    if view == "browse" {
        let offset = q["offset"]
            .as_i64()
            .unwrap_or(0)
            .clamp(0, (notes - 1).max(0))
            / PAGE
            * PAGE;
        let ordering = if q["scope"] == "duplicates" {
            " ORDER BY prompt_key(n.front),n.id"
        } else {
            ORDER
        };
        let mut tags = BTreeSet::new();
        let mut st = db.prepare("SELECT DISTINCT tags FROM notes WHERE tags<>''")?;
        let mut rows = st.query([])?;
        while let Some(row) = rows.next()? {
            for t in row.get_ref(0)?.as_str()?.split_whitespace() {
                for (pos, _) in t.match_indices('/') {
                    if pos > 0 {
                        tags.insert(t[..pos].to_owned());
                    }
                }
                tags.insert(t.to_owned());
            }
        }
        out["tags"] = json!(tags);
        out["offset"] = json!(offset);
        out["pageSize"] = json!(PAGE);
        out["cards"] = json!(cards(
            db,
            &format!(
                "{query} AND c.id=(SELECT min(s.id) FROM cards s WHERE s.note=n.id AND s.active=1){ordering} LIMIT {PAGE} OFFSET ?4"
            ),
            params![deck, tag, term, offset],
            now
        )?);
    } else {
        let ordering = match q["order"].as_i64() {
            Some(1) => "c.last IS NOT NULL,c.due",
            Some(2) => "c.last IS NULL,c.due-c.last>=86400,c.due",
            _ => "c.last IS NULL,c.due",
        };
        let focus = out["focus"].as_i64().unwrap_or(0);
        out["cards"] = json!(cards(
            db,
            &format!(
                "{query} AND c.due<=?4 AND c.id NOT IN hidden AND ((c.last IS NULL AND ?5>0) OR c.due-c.last<86400 OR (c.due-c.last>=86400 AND ?7>0)) ORDER BY c.id=?6 DESC,{ordering},c.id LIMIT 1"
            ),
            params![deck, tag, term, now, left, focus, review_left],
            now
        )?);
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn page_boundaries_unicode_conflicts_and_review_limit() -> Result<()> {
        let db = Connection::open_in_memory()?;
        db.execute_batch(include_str!("schema.sql"))?;
        db.execute_batch(decks::V2)?;
        db.execute_batch(languages::V3)?;
        db.execute_batch(stats::V4)?;
        templates::install(&db)?;
        db.execute_batch(
            "INSERT INTO decks(name) VALUES('Genki');
 INSERT INTO decks(name,parent) VALUES('Lesson',1);
 WITH RECURSIVE gen(n) AS (SELECT 1 UNION ALL SELECT n+1 FROM gen WHERE n<10000)
 INSERT INTO notes(deck,front,reading,meaning,extra,tags)
 SELECT 2,'学生'||n,'がく|せい','Студент','','genki/02 noun' FROM gen;
 INSERT INTO cards(note) SELECT id FROM notes;",
        )?;
        let mut q = json!({"op":"list","view":"browse","offset":9960,"tag":"genki","selected":1,"search":"СТУДЕНТ"});
        let run = |q: &Value| core::execute(&db, q, 100, 0.9, 12);
        let start = std::time::Instant::now();
        let result = run(&q)?;
        println!(
            "10k / last filtered page: {:?}, {} bytes",
            start.elapsed(),
            result.to_string().len()
        );
        assert_eq!(result["cards"].as_array().unwrap().len(), 40);
        assert_eq!(result["matches"], 10000);
        assert_eq!(result["cards"][39]["note"], 10000);
        assert_eq!(result["decks"][0]["counts"][0], 10000);
        assert_eq!(result["remaining"], 12);
        let stale = result["cards"][39].clone();
        db.execute("UPDATE notes SET meaning='Edited' WHERE id=10000", [])?;
        assert!(check_edit(&db, 10000, &stale).is_err());
        q["search"] = json!("がくせい");
        q["view"] = json!("review");
        let first = run(&q)?;
        assert_eq!(first["remaining"], 12);
        assert_eq!(first["cards"].as_array().unwrap().len(), 1);
        q["tag"] = json!("genki/0");
        assert_eq!(run(&q)?["remaining"], 0);
        q["view"] = json!("summary");
        let summary = run(&q)?;
        assert_eq!(summary["cards"], json!([]));
        assert_eq!(summary["total"], 10000);
        Ok(())
    }
}
