use super::*;
use chrono::{DateTime, Local, NaiveDate};
pub fn day(timestamp: i64) -> Result<NaiveDate> {
    Ok(DateTime::from_timestamp(timestamp, 0)
        .ok_or_else(|| anyhow::anyhow!("Invalid review date"))?
        .with_timezone(&Local)
        .date_naive())
}

// Build eligibility from the journal so undo, midnight and changes to the
// preference do not have to rewrite siblings' FSRS state.
pub fn allowances(db: &Connection, q: &Value, now: i64, limit: i64) -> Result<(i64, i64)> {
    db.execute_batch(
        "CREATE TEMP TABLE IF NOT EXISTS hidden(id INTEGER PRIMARY KEY);DELETE FROM hidden; INSERT INTO hidden SELECT id FROM cards WHERE suspended=1;",
    )?;
    let today = day(now)?;
    let mut new = limit;
    let mut reviews = q["reviewLimit"]
        .as_i64()
        .filter(|n| *n > 0)
        .unwrap_or(i64::from(i32::MAX));
    let mut st = db.prepare(
        "SELECT at,card,last,due FROM reviews WHERE at>=? AND at<=? AND due IS NOT NULL",
    )?;
    let mut rows = st.query(params![now - 2 * 86400, now])?;
    let mut hide=db.prepare("INSERT OR IGNORE INTO hidden SELECT b.id FROM cards a JOIN cards b ON a.note=b.note WHERE a.id=? AND a.id<>b.id")?;
    while let Some(r) = rows.next()? {
        if day(r.get(0)?)? != today {
            continue;
        }
        let last: Option<i64> = r.get(2)?;
        match last {
            None => new -= 1,
            Some(t) if r.get::<_, i64>(3)?.saturating_sub(t) >= 86400 => reviews -= 1,
            _ => (),
        }
        if q["bury"] == true {
            hide.execute([r.get::<_, i64>(1)?])?;
        }
    }
    Ok((new.max(0), reviews.max(0)))
}
pub fn validate(db: &Connection, q: &Value, now: i64, limit: i64, id: i64) -> Result<()> {
    let (new, reviews) = allowances(db, q, now, limit)?;
    let ok: bool = db.query_row(
        "SELECT EXISTS(SELECT 1 FROM cards WHERE active=1 AND id=? AND due<=? AND id NOT IN hidden AND
  ((last IS NULL AND ?>0) OR due-last<86400 OR (due-last>=86400 AND ?>0)))",
        params![id, now, new, reviews],
        |r| r.get(0),
    )?;
    ensure!(
        ok,
        "Queue changed or daily limit reached. Reopen this review."
    );
    Ok(())
}
#[cfg(test)]
mod tests {
    use super::*;
    fn setup() -> Result<Connection> {
        let db = Connection::open_in_memory()?;
        db.execute_batch(include_str!("schema.sql"))?;
        db.execute_batch(decks::V2)?;
        db.execute_batch(languages::V3)?;
        db.execute_batch(stats::V4)?;
        templates::install(&db)?;
        db.execute("INSERT INTO decks(name) VALUES('Japanese')", [])?;
        core::save(
            &db,
            &json!({"deck":1,"front":"木","meaning":"Tree","both":true}),
        )?;
        Ok(db)
    }
    #[test]
    fn local_midnight_resets_both_limits_and_expires_undo() -> Result<()> {
        // Spring-forward and fall-back dates in America/New_York. Also run
        // in other zones to catch UTC cutoffs and non-integral offsets.
        for (month, day) in [(3, 8), (11, 1)] {
            let at_midnight = |date: NaiveDate| {
                date.and_hms_opt(0, 0, 0)
                    .unwrap()
                    .and_local_timezone(Local)
                    .earliest()
                    .unwrap()
                    .timestamp()
            };
            let date = NaiveDate::from_ymd_opt(2026, month, day).unwrap();
            let start = at_midnight(date);
            let end = at_midnight(date.succ_opt().unwrap());
            let db = setup()?;
            db.execute(
                "UPDATE cards SET due=?1,last=?1-86400,stability=1,difficulty=5,fast=1 WHERE id=2",
                [start],
            )?;
            let mut q =
                json!({"op":"rate","view":"review","id":1,"rating":3,"revision":0,"reviewLimit":1});
            core::execute(&db, &q, start, 0.9, 1)?;
            q["id"] = json!(2);
            let last = core::execute(&db, &q, start + 1, 0.9, 1)?;
            assert_eq!(allowances(&db, &q, end - 1, 1)?, (0, 0));
            assert_eq!(allowances(&db, &q, end, 1)?, (1, 1));
            assert_eq!(stats::history(&db, end, 0)?["undo"], 0);
            let stale = json!({"op":"undo","review":last["undo"]});
            assert!(core::execute(&db, &stale, end, 0.9, 1).is_err());
            assert_eq!(stats::history(&db, end, 0)?["days"][89], 2);
        }
        Ok(())
    }
    #[test]
    fn sibling_midnight_learning_and_undo() -> Result<()> {
        let db = setup()?;
        let noon = chrono::Local::now()
            .date_naive()
            .and_hms_opt(12, 0, 0)
            .unwrap()
            .and_local_timezone(chrono::Local)
            .earliest()
            .unwrap()
            .timestamp();
        let mut q = json!({"op":"rate","view":"review","id":1,"rating":3,"revision":0,"bury":true,"step":15});
        let a = core::execute(&db, &q, noon, 0.9, 10)?;
        assert_eq!(a["remaining"], 0);
        q["op"] = json!("list");
        let b = core::execute(&db, &q, noon + 900, 0.9, 10)?;
        assert_eq!(b["remaining"], 1);
        assert_eq!(b["cards"][0]["id"], 1);
        let tomorrow = core::execute(&db, &q, noon + 86400, 0.9, 10)?;
        assert_eq!(tomorrow["remaining"], 2);
        q["op"] = json!("undo");
        q["review"] = a["undo"].clone();
        let after = core::execute(&db, &q, noon + 901, 0.9, 10)?;
        assert_eq!(after["remaining"], 2);
        assert_eq!(after["left"], 10);
        Ok(())
    }
    #[test]
    fn review_cap_leaves_relearning_available() -> Result<()> {
        let db = setup()?;
        db.execute_batch("UPDATE cards SET due=100000,last=13600,stability=1,difficulty=5,fast=1")?;
        let mut q =
            json!({"op":"rate","view":"review","id":1,"rating":1,"revision":0,"reviewLimit":1});
        let out = core::execute(&db, &q, 100000, 0.9, 5)?;
        assert_eq!(out["remaining"], 0);
        q["id"] = json!(2);
        assert!(core::execute(&db, &q, 100000, 0.9, 5).is_err());
        q["op"] = json!("list");
        let later = core::execute(&db, &q, 100060, 0.9, 5)?;
        assert_eq!(later["remaining"], 1);
        assert_eq!(later["cards"][0]["id"], 1);
        Ok(())
    }
}
