use super::*;
use std::path::Path;

#[test]
fn preserves_legacy_note_and_copy() -> Result<()> {
    let mut db = Connection::open_in_memory()?;
    db.execute_batch(include_str!("schema.sql"))?;
    db.execute_batch(decks::V2)?;
    db.execute_batch(
        "INSERT INTO decks(name) VALUES('Genki');
 INSERT INTO notes(deck,front,meaning) VALUES(1,'日','Day');
 INSERT INTO cards(note,due) VALUES(1,99);",
    )?;
    let dir = tempfile::tempdir()?;
    migrate(&mut db, dir.path())?;
    let old = Connection::open(dir.path().join("before-v3.db"))?;
    assert_eq!(
        old.query_row("PRAGMA user_version", [], |r| r.get::<_, u32>(0))?,
        2
    );
    assert_eq!(
        db.query_row(
            "SELECT meaning,ru,due FROM notes JOIN cards ON note=notes.id",
            [],
            |r| Ok((
                r.get::<_, String>(0)?,
                r.get::<_, String>(1)?,
                r.get::<_, i64>(2)?
            ))
        )?,
        ("Day".into(), "".into(), 99)
    );
    Ok(())
}

pub const V3: &str = "ALTER TABLE notes ADD COLUMN ru TEXT NOT NULL DEFAULT '';
ALTER TABLE notes ADD COLUMN translation TEXT NOT NULL DEFAULT '';
ALTER TABLE notes ADD COLUMN onyomi TEXT NOT NULL DEFAULT '';
ALTER TABLE notes ADD COLUMN kunyomi TEXT NOT NULL DEFAULT '';
PRAGMA user_version=3;";

pub fn migrate(db: &mut Connection, dir: &Path) -> Result<()> {
    let mut path = dir.join("before-v3.db");
    if path.exists() {
        path = dir.join(format!(
            "before-v3-{}.db",
            chrono::Utc::now().timestamp_micros()
        ));
    }
    backup::snapshot(db, &path)?;
    let tx = db.transaction_with_behavior(rusqlite::TransactionBehavior::Immediate)?;
    ensure!(
        tx.query_row("PRAGMA user_version", [], |r| r.get::<_, i64>(0))? == 2,
        "Expected schema v2"
    );
    tx.execute_batch(V3)?;
    tx.commit()?;
    Ok(())
}
