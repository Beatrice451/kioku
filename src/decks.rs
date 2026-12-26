use super::*;

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn duplicate_names_on_create_and_rename() -> Result<()> {
        let db = Connection::open_in_memory()?;
        db.execute_batch(include_str!("schema.sql"))?;
        db.execute_batch(V2)?;
        set(&db, 0, "A", 0)?;
        set(&db, 0, "B", 0)?;
        for id in [0, 2] {
            assert_eq!(
                set(&db, id, "A", 1).unwrap_err().to_string(),
                "A deck with this name already exists."
            );
        }
        set(&db, 2, "B", 1)?;
        assert_eq!(list(&db)?.len(), 2);
        Ok(())
    }

    #[test]
    fn migration_backups_and_cycles() -> Result<()> {
        let dir = tempfile::tempdir()?;
        let mut db = Connection::open_in_memory()?;
        db.execute_batch(include_str!("schema.sql"))?;
        db.execute_batch("INSERT INTO decks(name) VALUES('A'),('B'),('C')")?;
        migrate(&mut db, dir.path())?;
        let copy = Connection::open(dir.path().join("before-v2.db"))?;
        assert_eq!(
            copy.query_row("pragma user_version", [], |r| r.get::<_, i64>(0))?,
            1
        );
        assert_eq!(list(&db)?.len(), 3);
        set(&db, 2, "B", 1)?;
        set(&db, 3, "C", 2)?;
        assert!(set(&db, 1, "A", 3).is_err());
        assert_eq!(list(&db)?[2]["path"], "A / B / C");
        assert!(db.execute("delete from decks where id=1", []).is_err());
        set(&db, 2, "B", 0)?;
        assert_eq!(list(&db)?[2]["path"], "B / C");
        Ok(())
    }
}

pub const V2: &str =
    "ALTER TABLE decks ADD COLUMN parent INTEGER REFERENCES decks(id) ON DELETE RESTRICT;
CREATE INDEX decks_parent ON decks(parent); PRAGMA user_version=2;";
pub fn migrate(db: &mut Connection, backups: &std::path::Path) -> Result<()> {
    let tmp = tempfile::NamedTempFile::new_in(backups)?;
    db.backup("main", tmp.path(), None)?;
    tmp.persist_noclobber(backups.join("before-v2.db"))
        .or_else(|e| {
            if e.error.kind() == std::io::ErrorKind::AlreadyExists {
                e.file.persist_noclobber(backups.join(format!(
                    "before-v2-{}.db",
                    chrono::Utc::now().timestamp_micros()
                )))
            } else {
                Err(e)
            }
        })?;
    let tx = db.transaction_with_behavior(rusqlite::TransactionBehavior::Immediate)?;
    if tx.query_row("pragma user_version", [], |r| r.get::<_, i64>(0))? == 1 {
        tx.execute_batch(V2)?;
    }
    tx.commit()?;
    Ok(())
}
pub fn set(db: &Connection, id: i64, name: &str, parent: i64) -> Result<()> {
    let taken: bool = db.query_row(
        "SELECT EXISTS(SELECT 1 FROM decks WHERE name=? AND id<>?)",
        params![name, id],
        |row| row.get(0),
    )?;
    ensure!(!taken, "A deck with this name already exists.");
    let parent = (parent > 0).then_some(parent);
    if id > 0 {
        let cycle:bool=db.query_row("WITH RECURSIVE ancestors(id) AS (SELECT ?1 UNION SELECT parent FROM decks JOIN ancestors a ON decks.id=a.id) SELECT EXISTS(SELECT 1 FROM ancestors WHERE id=?2)",params![parent,id],|r|r.get(0))?;
        ensure!(!cycle, "Select a parent outside this branch");
        ensure!(
            db.execute(
                "UPDATE decks SET name=?,parent=? WHERE id=?",
                params![name, parent, id]
            )? == 1,
            "Missing deck"
        );
    } else {
        db.execute(
            "INSERT INTO decks(name,parent) VALUES(?,?)",
            params![name, parent],
        )?;
    }
    Ok(())
}
pub fn list(db: &Connection) -> Result<Vec<Value>> {
    let mut st=db.prepare("WITH RECURSIVE tree(id,name,parent,path,ids) AS (
 SELECT id,name,0,name,json_array() FROM decks WHERE parent IS NULL
 UNION ALL SELECT d.id,d.name,d.parent,t.path||' / '||d.name,json_insert(t.ids,'$[#]',t.id)
 FROM decks d JOIN tree t ON d.parent=t.id)
 SELECT id,name,parent,path,ids,EXISTS(SELECT 1 FROM decks d WHERE d.parent=t.id) FROM tree t ORDER BY path COLLATE NOCASE")?;
    let mut rows = st.query([])?;
    let mut out = vec![];
    while let Some(r) = rows.next()? {
        let ids: Vec<i64> = serde_json::from_str(&r.get::<_, String>(4)?)?;
        out.push(json!({"id":r.get::<_,i64>(0)?,"name":r.get::<_,String>(1)?,"parentId":r.get::<_,i64>(2)?,"path":r.get::<_,String>(3)?,"ancestors":ids,"branch":r.get::<_,bool>(5)?}));
    }
    Ok(out)
}
