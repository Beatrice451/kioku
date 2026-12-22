use super::*;
#[test]
fn migration_and_branch_history() -> Result<()> {
    let mut db = Connection::open_in_memory()?;
    db.execute_batch(include_str!("schema.sql"))?;
    db.execute_batch(decks::V2)?;
    db.execute_batch(languages::V3)?;
    db.execute_batch(
        "insert into decks(name) values('A'),('B'); update decks set parent=1 where id=2;
 insert into notes(deck,front,meaning) values(1,'a','A'),(2,'b','B');
 insert into cards(note) values(1),(2);
 insert into reviews(card,at,rating) values(1,100,3);",
    )?;
    let dir = tempfile::tempdir()?;
    migrate(&mut db, dir.path())?;
    assert!(dir.path().join("before-v4.db").is_file());
    db.execute(
        "insert into reviews(card,at,rating,elapsed_ms) values(2,120,4,3250)",
        [],
    )?;
    let branch = history(&db, 150, 1)?;
    assert_eq!(branch["days"][90], 2);
    assert_eq!(branch["timed"], 1);
    assert_eq!(branch["elapsed"], 3250);
    assert_eq!(history(&db, 150, 2)?["days"][90], 1);
    Ok(())
}
pub const V4: &str = "ALTER TABLE reviews ADD COLUMN elapsed_ms INTEGER CHECK(elapsed_ms BETWEEN 0 AND 60000); PRAGMA user_version=4;";
pub fn migrate(db: &mut Connection, dir: &std::path::Path) -> Result<()> {
    let mut path = dir.join("before-v4.db");
    if path.exists() {
        path = dir.join(format!(
            "before-v4-{}.db",
            chrono::Utc::now().timestamp_micros()
        ));
    }
    backup::snapshot(db, &path)?;
    let tx = db.transaction_with_behavior(rusqlite::TransactionBehavior::Immediate)?;
    ensure!(
        tx.query_row("PRAGMA user_version", [], |r| r.get::<_, i64>(0))? == 3,
        "Expected schema v3"
    );
    tx.execute_batch(V4)?;
    tx.commit()?;
    Ok(())
}
pub fn history(db: &Connection, now: i64, deck: i64) -> Result<Value> {
    let mut days = [0i64; 91];
    let mut ratings = [0i64; 4];
    let today = study::day(now)?;
    let mut undo = 0;
    let mut timed = 0;
    let mut elapsed = 0i64;
    let mut stmt=db.prepare("WITH RECURSIVE branch(id) AS (
 SELECT ?1 UNION SELECT decks.id FROM decks JOIN branch ON decks.parent=branch.id)
 SELECT r.at,r.rating,r.id,r.due IS NOT NULL,r.elapsed_ms FROM reviews r JOIN cards c ON c.id=r.card JOIN notes n ON n.id=c.note
 WHERE r.at BETWEEN ?2 AND ?3 AND (?1=0 OR n.deck IN branch) ORDER BY r.id")?;
    let mut rows = stmt.query(params![deck, now - 92 * 86400, now])?;
    while let Some(r) = rows.next()? {
        let age = (today - study::day(r.get(0)?)?).num_days();
        if !(0..91).contains(&age) {
            continue;
        }
        days[90 - age as usize] += 1;
        let rating = r.get::<_, usize>(1)?;
        ensure!((1..=4).contains(&rating), "Invalid rating in history");
        ratings[rating - 1] += 1;
        if let Some(ms) = r.get::<_, Option<i64>>(4)? {
            timed += 1;
            elapsed += ms;
        }
        if age == 0 && r.get(3)? {
            undo = r.get::<_, i64>(2)?;
        }
    }
    Ok(
        json!({"days":days.as_slice(),"ratings":ratings,"elapsed":elapsed,"timed":timed,"undo":undo,"today":today.to_string()}),
    )
}
