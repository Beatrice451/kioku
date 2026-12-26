// Manual snapshots are single SQLite containers. The embedded collection is
// copied through the SQLite backup API, never by reading a live database file.
use super::*;
use anyhow::Context;
use std::{
    io::{Read, Write},
    path::Path,
};
use tempfile::NamedTempFile;

fn refs(db: &Connection) -> Result<Vec<String>> {
    let sql = if db.query_row("PRAGMA user_version", [], |r| r.get::<_, i64>(0))? >= 9 {
        "SELECT audio FROM notes WHERE audio<>'' UNION SELECT json_extract(m.value,'$.path') FROM anki_imports a,json_each(a.media) m
        UNION SELECT json_extract(f.value,'$.src') FROM notes n,json_each(n.custom) f
        WHERE CASE WHEN f.type='text' AND json_valid(f.value) THEN json_extract(f.value,'$.src') GLOB 'media/pic-*.png' ELSE 0 END ORDER BY 1"
    } else {
        "SELECT DISTINCT audio FROM notes WHERE audio<>'' ORDER BY audio"
    };
    Ok(db
        .prepare(sql)?
        .query_map([], |r| r.get(0))?
        .collect::<rusqlite::Result<_>>()?)
}
fn local(name: &str) -> bool {
    name.strip_prefix("media/")
        .is_some_and(|s| !s.is_empty() && !s.contains('/') && s != "." && s != "..")
}
pub fn audit(db: &Connection, data: &Path) -> Result<Value> {
    let mut missing = vec![];
    let mut external = vec![];
    let names = refs(db)?;
    for name in &names {
        if !local(name) {
            external.push(name);
        } else if !data
            .join(name)
            .symlink_metadata()
            .is_ok_and(|m| m.is_file() && m.len() > 0)
        {
            missing.push(name);
        }
    }
    Ok(json!({"references":names.len(),"missing":missing,"external":external}))
}

pub fn snapshot(db: &Connection, path: &Path) -> Result<()> {
    let file = NamedTempFile::new_in(path.parent().unwrap())?;
    db.backup("main", file.path(), None)?;
    file.as_file().sync_all()?;
    file.persist_noclobber(path)?;
    Ok(())
}

pub fn daily(db: &Connection, data: &Path, today: chrono::NaiveDate, keep: usize) -> Result<()> {
    let dir = data.join("backups");
    let path = dir.join(format!("{today}.db"));
    if path.exists() {
        return Ok(());
    }
    snapshot(db, &path)?;
    let mut days = vec![];
    for entry in fs::read_dir(&dir)? {
        let entry = entry?;
        let name = entry.file_name();
        if let Some(day) = name.to_str().and_then(|s| s.strip_suffix(".db"))
            && let Ok(date) = day.parse::<chrono::NaiveDate>()
            && date <= today
            && day == date.to_string()
            && entry.file_type()?.is_file()
        {
            days.push((date, entry.path()));
        }
    }
    days.sort();
    for (_, path) in days.into_iter().rev().skip(keep.max(1)) {
        fs::remove_file(path)?;
    }
    Ok(())
}

fn put(tx: &Connection, name: &str, path: &Path) -> Result<()> {
    let mut file = fs::File::open(path)?;
    let mut digest = blake3::Hasher::new();
    let mut buf = vec![0u8; 1024 * 1024];
    let mut part = 0;
    loop {
        let n = file.read(&mut buf)?;
        if n == 0 {
            break;
        }
        digest.update(&buf[..n]);
        tx.execute(
            "INSERT INTO chunks VALUES(?,?,?)",
            params![name, part, &buf[..n]],
        )?;
        part += 1;
    }
    ensure!(part > 0, "Empty file: {name}");
    tx.execute(
        "INSERT INTO manifest VALUES(?,?)",
        params![name, digest.finalize().to_hex().as_str()],
    )?;
    Ok(())
}
pub fn export(db: &Connection, data: &Path) -> Result<PathBuf> {
    let dir = data.join("backups");
    let dest = dir.join(format!(
        "Kioku-{}.kioku",
        chrono::Local::now().format("%Y%m%d-%H%M%S-%6f")
    ));
    let copy = NamedTempFile::new_in(&dir)?;
    db.backup("main", copy.path(), None)?;
    let names = refs(&Connection::open(copy.path())?)?;
    let tmp = NamedTempFile::new_in(&dir)?;
    {
        let mut package = Connection::open(tmp.path())?;
        let tx = package.transaction()?;
        tx.execute_batch("CREATE TABLE manifest(name TEXT PRIMARY KEY,digest TEXT NOT NULL);
            CREATE TABLE chunks(name TEXT,part INTEGER,bytes BLOB,PRIMARY KEY(name,part)) WITHOUT ROWID;
            PRAGMA user_version=1;")?;
        put(&tx, "collection.db", copy.path())?;
        for name in names {
            ensure!(
                local(&name),
                "Reattach external audio before backup: {name}"
            );
            let path = data.join(&name);
            ensure!(
                path.symlink_metadata().is_ok_and(|m| m.is_file()),
                "Missing audio: {name}"
            );
            put(&tx, &name, &path)?;
        }
        tx.commit()?;
    }
    tmp.as_file().sync_all()?;
    tmp.persist_noclobber(&dest)?;
    Ok(dest)
}

fn extract(package: &Connection, name: &str, file: &mut NamedTempFile) -> Result<()> {
    let expected: String = package
        .query_row("SELECT digest FROM manifest WHERE name=?", [name], |r| {
            r.get(0)
        })
        .with_context(|| format!("Missing entry: {name}"))?;
    let mut hasher = blake3::Hasher::new();
    let mut st = package.prepare("SELECT bytes FROM chunks WHERE name=? ORDER BY part")?;
    let mut rows = st.query([name])?;
    while let Some(r) = rows.next()? {
        let bytes = r.get_ref(0)?.as_blob()?;
        hasher.update(bytes);
        file.write_all(bytes)?;
    }
    ensure!(
        hasher.finalize().to_hex().as_str() == expected,
        "Damaged snapshot: {name}"
    );
    file.as_file().sync_all()?;
    Ok(())
}
fn schema(db: &Connection) -> Result<Vec<String>> {
    Ok(db
        .prepare("SELECT sql FROM sqlite_schema WHERE sql IS NOT NULL ORDER BY type,name")?
        .query_map([], |r| r.get(0))?
        .collect::<rusqlite::Result<_>>()?)
}
pub fn restore(db: &mut Connection, data: &Path, path: &Path) -> Result<PathBuf> {
    ensure!(
        path.extension().is_some_and(|e| e == "kioku"),
        "Choose a .kioku snapshot"
    );
    let package = Connection::open_with_flags(path, rusqlite::OpenFlags::SQLITE_OPEN_READ_ONLY)?;
    package.execute_batch("PRAGMA trusted_schema=OFF; BEGIN")?;
    ensure!(
        package.query_row("PRAGMA user_version", [], |r| r.get::<_, i64>(0))? == 1,
        "Unsupported archive"
    );
    let mut copy = NamedTempFile::new_in(data)?;
    extract(&package, "collection.db", &mut copy)?;
    let source = Connection::open(copy.path())?;
    source.execute_batch("PRAGMA trusted_schema=OFF")?;
    if source.query_row("PRAGMA user_version", [], |r| r.get::<_, i64>(0))? == 2 {
        let empty = Connection::open_in_memory()?;
        empty.execute_batch(include_str!("schema.sql"))?;
        empty.execute_batch(decks::V2)?;
        ensure!(
            schema(&source)? == schema(&empty)?,
            "Unrecognized v2 collection"
        );
        source.execute_batch(languages::V3)?;
    }
    if source.query_row("PRAGMA user_version", [], |r| r.get::<_, i64>(0))? == 3 {
        let empty = Connection::open_in_memory()?;
        empty.execute_batch(include_str!("schema.sql"))?;
        empty.execute_batch(decks::V2)?;
        empty.execute_batch(languages::V3)?;
        ensure!(
            schema(&source)? == schema(&empty)?,
            "Unrecognized v3 collection"
        );
        source.execute_batch(stats::V4)?;
    }
    if source.query_row("PRAGMA user_version", [], |r| r.get::<_, i64>(0))? == 4 {
        let empty = Connection::open_in_memory()?;
        empty.execute_batch(include_str!("schema.sql"))?;
        empty.execute_batch(decks::V2)?;
        empty.execute_batch(languages::V3)?;
        empty.execute_batch(stats::V4)?;
        ensure!(
            schema(&source)? == schema(&empty)?,
            "Unrecognized v4 collection"
        );
        templates::install(&source)?;
    }
    if source.query_row("PRAGMA user_version", [], |r| r.get::<_, i64>(0))? == 5 {
        let empty = Connection::open_in_memory()?;
        for schema_sql in [
            include_str!("schema.sql"),
            decks::V2,
            languages::V3,
            stats::V4,
        ] {
            empty.execute_batch(schema_sql)?;
        }
        templates::install_v5(&empty)?;
        ensure!(
            schema(&source)? == schema(&empty)?,
            "Unrecognized v5 collection"
        );
        templates::install_v6(&source)?;
    }
    if source.query_row("PRAGMA user_version", [], |r| r.get::<_, i64>(0))? == 6 {
        let empty = Connection::open_in_memory()?;
        for sql in [
            include_str!("schema.sql"),
            decks::V2,
            languages::V3,
            stats::V4,
        ] {
            empty.execute_batch(sql)?;
        }
        templates::install_v5(&empty)?;
        templates::install_v6(&empty)?;
        ensure!(
            schema(&source)? == schema(&empty)?,
            "Unrecognized v6 collection"
        );
        templates::install_v7(&source)?;
    }
    if source.query_row("PRAGMA user_version", [], |r| r.get::<_, i64>(0))? == 7 {
        let empty = Connection::open_in_memory()?;
        for sql in [
            include_str!("schema.sql"),
            decks::V2,
            languages::V3,
            stats::V4,
        ] {
            empty.execute_batch(sql)?;
        }
        templates::install_v5(&empty)?;
        templates::install_v6(&empty)?;
        templates::install_v7(&empty)?;
        ensure!(
            schema(&source)? == schema(&empty)?,
            "Unrecognized v7 collection"
        );
        templates::install_v8(&source)?;
    }
    if source.query_row("PRAGMA user_version", [], |r| r.get::<_, i64>(0))? == 8 {
        let empty = Connection::open_in_memory()?;
        for sql in [
            include_str!("schema.sql"),
            decks::V2,
            languages::V3,
            stats::V4,
        ] {
            empty.execute_batch(sql)?;
        }
        templates::install_v5(&empty)?;
        templates::install_v6(&empty)?;
        templates::install_v7(&empty)?;
        templates::install_v8(&empty)?;
        ensure!(
            schema(&source)? == schema(&empty)?,
            "Unrecognized v8 collection"
        );
        templates::install_v9(&source)?;
    }
    ensure!(
        schema(&source)? == schema(db)?
            && source.query_row("PRAGMA user_version", [], |r| r.get::<_, i64>(0))? == 9,
        "Incompatible collection"
    );
    ensure!(
        source.query_row("PRAGMA integrity_check", [], |r| r.get::<_, String>(0))? == "ok"
            && !source.prepare("PRAGMA foreign_key_check")?.exists([])?,
        "Invalid collection"
    );
    ensure!(
        decks::list(&source)?.len()
            == source.query_row("SELECT count(*) FROM decks", [], |r| r.get::<_, usize>(0))?,
        "Invalid deck tree"
    );
    templates::check_archive(&source)?;
    let mut staged = vec![];
    for name in refs(&source)? {
        ensure!(local(&name), "Invalid audio path");
        let dest = data.join(&name);
        let mut media = NamedTempFile::new_in(data.join("media"))?;
        extract(&package, &name, &mut media)?;
        if dest.try_exists()? {
            ensure!(
                dest.symlink_metadata()?.is_file()
                    && blake3::Hasher::new()
                        .update_reader(fs::File::open(&dest)?)?
                        .finalize()
                        == blake3::Hasher::new()
                            .update_reader(fs::File::open(media.path())?)?
                            .finalize(),
                "Audio conflict: {name}"
            );
        } else {
            staged.push((media.into_temp_path(), dest));
        }
    }
    drop(source);
    // Existing clips stay immutable, so the safety snapshot can always use them.
    let previous = data.join(format!(
        "backups/before-restore-{}.db",
        chrono::Utc::now().timestamp_micros()
    ));
    snapshot(db, &previous)?;
    for (media, dest) in staged {
        media.persist_noclobber(dest)?;
    }
    db.restore("main", copy.path(), None::<fn(rusqlite::backup::Progress)>)?;
    Ok(previous)
}

#[cfg(test)]
mod tests {
    use super::*;
    fn profile() -> Result<(tempfile::TempDir, Connection)> {
        let dir = tempfile::tempdir()?;
        fs::create_dir(dir.path().join("media"))?;
        fs::create_dir(dir.path().join("backups"))?;
        let db = Connection::open(dir.path().join("collection.db"))?;
        db.execute_batch(include_str!("schema.sql"))?;
        db.execute_batch(decks::V2)?;
        db.execute_batch(languages::V3)?;
        db.execute_batch(stats::V4)?;
        templates::install(&db)?;
        Ok((dir, db))
    }
    #[test]
    fn restore_to_new_profile_and_reject_damage() -> Result<()> {
        let (dir, db) = profile()?;
        demo::populate(&db, 1750000000)?;
        db.execute("update notes set audio='media/demo.wav' where id<3", [])?;
        assert_eq!(
            audit(&db, dir.path())?["missing"],
            json!(["media/demo.wav"])
        );
        assert!(export(&db, dir.path()).is_err());
        let audio = vec![41u8; 1_200_005];
        fs::write(dir.path().join("media/demo.wav"), &audio)?;
        let file = export(&db, dir.path())?;
        let (other, mut target) = profile()?;
        target.execute("insert into decks(name) values('Personal')", [])?;
        let safety = restore(&mut target, other.path(), &file)?;
        assert_eq!(
            Connection::open(safety)?
                .query_row("select name from decks", [], |r| r.get::<_, String>(0))?,
            "Personal"
        );
        assert_eq!(fs::read(other.path().join("media/demo.wav"))?, audio);
        assert_eq!(
            target.query_row("select count(*) from reviews", [], |r| r.get::<_, usize>(0))?,
            135
        );
        assert_eq!(
            target.query_row("select due from cards where id=1", [], |r| r
                .get::<_, i64>(0))?,
            1749999995
        );
        target.execute("insert into decks(name) values('New')", [])?;
        Connection::open(&file)?.execute(
            "update chunks set bytes=X'07' where name='media/demo.wav' and part=1",
            [],
        )?;
        assert!(restore(&mut target, other.path(), &file).is_err());
        assert_eq!(
            target.query_row("select count(*) from decks where name='New'", [], |r| r
                .get::<_, i64>(0))?,
            1
        );
        Ok(())
    }
    #[test]
    fn retention_only_removes_old_dailies() -> Result<()> {
        let (dir, db) = profile()?;
        let path = dir.path().join("backups/before-v2.db");
        snapshot(&db, &path)?;
        for day in 1..=4 {
            daily(
                &db,
                dir.path(),
                chrono::NaiveDate::from_ymd_opt(2025, 1, day).unwrap(),
                2,
            )?;
        }
        assert!(path.exists());
        assert_eq!(path.parent().unwrap().read_dir()?.count(), 3);
        Ok(())
    }
}
