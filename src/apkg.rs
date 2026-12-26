use super::*;
use anyhow::Context;
use rusqlite::{OpenFlags, OptionalExtension};
use std::{
    collections::{BTreeSet, HashMap},
    io::{BufRead, BufReader, BufWriter, Read, Write},
    path::Path,
    process::Command,
};

fn helper(dir: &Path, stage: &str) -> Result<()> {
    let output = Command::new("python3")
        .args(["-I", "-c", include_str!("../scripts/apkg.py"), stage])
        .current_dir(dir)
        .output()
        .context("Python 3 is required for Anki packages")?;
    ensure!(
        output.status.success(),
        "Could not read package. {}",
        String::from_utf8_lossy(&output.stderr)
    );
    Ok(())
}

fn source(dir: &Path) -> Result<Connection> {
    let db = Connection::open_with_flags(
        dir.join("anki.db"),
        OpenFlags::SQLITE_OPEN_READ_ONLY | OpenFlags::SQLITE_OPEN_NO_MUTEX,
    )?;
    db.create_collation("unicase", |a, b| a.to_lowercase().cmp(&b.to_lowercase()))?;
    db.execute_batch(
        "PRAGMA trusted_schema=OFF; PRAGMA query_only=ON; PRAGMA cell_size_check=ON;",
    )?;
    ensure!(!db.prepare("SELECT 1 FROM sqlite_schema WHERE type IN ('view','trigger') OR upper(sql) LIKE 'CREATE VIRTUAL%'")?.exists([])?,"Unsupported database objects");
    Ok(db)
}

fn extract(db: &Connection, dir: &Path) -> Result<(i64, HashMap<i64, String>)> {
    let (created, legacy, models): (i64, String, String) =
        db.query_row("SELECT crt,decks,models FROM col LIMIT 1", [], |r| {
            Ok((r.get(0)?, r.get(1)?, r.get(2)?))
        })?;
    let mut decks = HashMap::new();
    let mut types = json!({});
    if db
        .prepare("SELECT 1 FROM sqlite_schema WHERE name='notetypes'")?
        .exists([])?
    {
        let mut st = db.prepare("SELECT id,name FROM decks")?;
        let mut rows = st.query([])?;
        while let Some(r) = rows.next()? {
            decks.insert(r.get(0)?, r.get::<_, String>(1)?.replace('\u{1f}', "::"));
        }
        let mut st = db.prepare("SELECT id,name FROM notetypes")?;
        let mut rows = st.query([])?;
        while let Some(r) = rows.next()? {
            types[r.get::<_, i64>(0)?.to_string()] =
                json!({"name":r.get::<_,String>(1)?,"flds":[],"tmpls":[]});
        }
        for (key, sql) in [
            (
                "flds",
                "SELECT ntid,ord,name,'' FROM fields WHERE ntid IN (SELECT id FROM notetypes)",
            ),
            (
                "tmpls",
                "SELECT ntid,ord,name,hex(config) FROM templates WHERE ntid IN (SELECT id FROM notetypes)",
            ),
        ] {
            let mut st = db.prepare(sql)?;
            let mut rows = st.query([])?;
            while let Some(r) = rows.next()? {
                types[r.get::<_,i64>(0)?.to_string()][key].as_array_mut().context("Unknown Anki model")?.push(json!({"ord":r.get::<_,i64>(1)?,"name":r.get::<_,String>(2)?,"config":r.get::<_,String>(3)?}));
            }
        }
    } else {
        let map: Value = serde_json::from_str(&legacy)?;
        for (id, d) in map.as_object().context("Invalid decks")? {
            decks.insert(
                id.parse()?,
                d["name"].as_str().context("Missing deck name")?.to_owned(),
            );
        }
        types = serde_json::from_str(&models)?;
    }
    fs::write(dir.join("models.json"), serde_json::to_vec(&types)?)?;
    let mut raw = BufWriter::new(fs::File::create(dir.join("raw"))?);
    let mut notes = db.prepare("SELECT id,guid,mid,tags,flds FROM notes ORDER BY id")?;
    let mut cards=db.prepare("SELECT id,ord,CASE WHEN odid>0 THEN odid ELSE did END,queue,type,CASE WHEN odid>0 THEN odue ELSE due END,ivl FROM cards WHERE nid=? ORDER BY ord")?;
    let mut rows = notes.query([])?;
    let mut total = 0;
    while let Some(r) = rows.next()? {
        let id: i64 = r.get(0)?;
        let mut siblings = Vec::new();
        let mut cr = cards.query([id])?;
        while let Some(c) = cr.next()? {
            siblings.push(json!({"id":c.get::<_,i64>(0)?,"ord":c.get::<_,i64>(1)?,"did":c.get::<_,i64>(2)?,"queue":c.get::<_,i64>(3)?,"type":c.get::<_,i64>(4)?,"due":c.get::<_,i64>(5)?,"ivl":c.get::<_,i64>(6)?}));
            ensure!(siblings.len() <= 500, "Too many cards per note");
        }
        ensure!(!siblings.is_empty(), "Anki note {id} has no cards");
        let fields: String = r.get(4)?;
        total += fields.len();
        ensure!(
            fields.len() <= 4 * 1024 * 1024 && total <= 256 * 1024 * 1024,
            "Anki fields exceed import limits"
        );
        writeln!(
            raw,
            "{}",
            json!({"guid":r.get::<_,String>(1)?,"mid":r.get::<_,i64>(2)?,"tags":r.get::<_,String>(3)?,"flds":fields,"cards":siblings})
        )?;
    }
    raw.flush()?;
    Ok((created, decks))
}

fn deck(db: &Connection, path: &str) -> Result<i64> {
    let mut parent = 0;
    for (depth, part) in path.split("::").enumerate() {
        ensure!(depth < 64, "Deck tree is too deep");
        let base = part.trim();
        ensure!(!base.is_empty(), "Empty deck name");
        for i in 1.. {
            let name = if i == 1 {
                base.to_string()
            } else {
                format!("{base} ({i})")
            };
            let found = db
                .query_row(
                    "SELECT id,coalesce(parent,0) FROM decks WHERE name=?",
                    [&name],
                    |r| Ok((r.get::<_, i64>(0)?, r.get::<_, i64>(1)?)),
                )
                .optional()?;
            if let Some((id, p)) = found {
                if p != parent {
                    continue;
                }
                parent = id;
            } else {
                decks::set(db, 0, &name, parent)?;
                parent = db.last_insert_rowid();
            }
            break;
        }
    }
    Ok(parent)
}

fn template(db: &Connection, n: &Value) -> Result<Value> {
    let mut t = templates::factory("Basic");
    t["id"] = json!("");
    t["action"] = json!("save");
    let base = n["model"]
        .as_str()
        .context("Invalid template name")?
        .chars()
        .take(40)
        .collect::<String>();
    for i in 1.. {
        let name = if i == 1 {
            format!("Anki · {base}")
        } else {
            format!("Anki · {base} ({i})")
        };
        if !db
            .prepare("SELECT 1 FROM note_types WHERE name=? COLLATE NOCASE")?
            .exists([&name])?
        {
            t["name"] = json!(name);
            break;
        }
    }
    let fields = t["fields"].as_array_mut().unwrap();
    for f in fields.iter_mut() {
        let key = f["key"].as_str().unwrap();
        let enabled =
            matches!(key, "front" | "meaning" | "tags" | "audio") || n["fields"].get(key).is_some();
        if key != "front" {
            f["policy"] = json!("manual");
        }
        f["enabled"] = json!(enabled);
    }
    for (label, k) in n["keys"].as_object().context("Missing keys")? {
        if k.as_str().unwrap_or("").starts_with("x_") {
            let mut name = label.trim().chars().take(40).collect::<String>();
            if name.is_empty()
                || fields
                    .iter()
                    .any(|f| f["label"].as_str().unwrap().to_lowercase() == name.to_lowercase())
            {
                name = format!(
                    "Field {} · {}",
                    fields.len(),
                    label.chars().take(32).collect::<String>()
                );
            }
            fields.push(json!({"key":k,"label":name,"format":"Multiline","enabled":true,"mandatory":false,"hint":"","initial":"","policy":"manual"}));
        }
    }
    let layouts = n["layouts"].as_array().context("Missing layouts")?;
    t["layout"] = layouts[0].clone();
    if layouts.len() > 1 {
        t["layout"]["reverseFront"] = layouts[1]["front"].clone();
        t["layout"]["reverseBack"] = layouts[1]["back"].clone();
    }
    t["variants"]=json!(layouts.iter().enumerate().skip(2).map(|(i,l)|json!({"name":format!("Card {}",i+1),"enabled":true,"requires":"","layout":l})).collect::<Vec<_>>());
    let saved = templates::change(db, &t)?;
    templates::get(
        db,
        saved["id"]
            .as_str()
            .context("Could not save Anki template")?,
    )
}

fn number(v: &Value, key: &str) -> Result<i64> {
    v[key].as_i64().context("Invalid numeric field")
}
fn schedule(
    db: &Connection,
    src: &Connection,
    c: &Value,
    id: i64,
    crt: i64,
    now: i64,
) -> Result<usize> {
    let mut count = 0;
    let mut last = None;
    let mut memory = None;
    let fsrs = fsrs::FSRS::default();
    // A NULL previous due date marks imported reviews as history only.
    // They never become undo targets or consume today's local allowances.
    let mut st = src.prepare_cached(
        "SELECT id,ease,time FROM revlog WHERE cid=? AND ease BETWEEN 1 AND 4 ORDER BY id",
    )?;
    let mut rows = st.query([number(c, "id")?])?;
    let mut insert =
        db.prepare_cached("INSERT INTO reviews(card,at,rating,elapsed_ms) VALUES(?,?,?,?)")?;
    while let Some(row) = rows.next()? {
        let at = row.get::<_, i64>(0)? / 1000;
        ensure!((0..=253402300799).contains(&at), "Invalid review date");
        let rating = row.get::<_, i64>(1)?;
        insert.execute(params![
            id,
            at,
            rating,
            row.get::<_, i64>(2)?.clamp(0, 60000)
        ])?;
        let states = fsrs.next_states(memory, 0.9, ((at - last.unwrap_or(at)) / 86400) as u32)?;
        memory = Some(
            match rating {
                1 => states.again,
                2 => states.hard,
                3 => states.good,
                _ => states.easy,
            }
            .memory,
        );
        last = Some(at);
        count += 1;
    }
    let kind = number(c, "type")?;
    let raw = number(c, "due")?;
    let days = number(c, "ivl")?.clamp(1, 36500);
    let due = if kind == 0 {
        0
    } else if raw >= 1_000_000_000 {
        raw
    } else {
        crt.saturating_add(raw.saturating_mul(86400))
    }
    .clamp(0, 253402300799);
    if kind == 0 {
        last = None;
        memory = None;
    } else if last.is_none() {
        last = Some((due - days * 86400).min(now).max(0));
    }
    let s = memory.map(|m| m.stability).or(last.map(|_| days as f32));
    db.execute(
        "UPDATE cards SET suspended=?,due=?,last=?,stability=?,difficulty=?,fast=? WHERE id=?",
        params![
            c["queue"] == -1,
            due,
            last,
            s,
            memory.map(|m| m.difficulty).or(last.map(|_| 5.0)),
            memory.map(|m| m.stability_fast).or(s),
            id
        ],
    )?;
    Ok(count)
}

#[derive(Default)]
struct Media {
    paths: HashMap<String, String>,
    files: HashMap<PathBuf, PathBuf>,
    created: Vec<PathBuf>,
}
impl Drop for Media {
    fn drop(&mut self) {
        for file in &self.created {
            let _ = fs::remove_file(file);
        }
    }
}
impl Media {
    fn resolve(&mut self, dir: &Path, data: &Path, local: &str) -> Result<String> {
        if let Some(name) = self.paths.get(local) {
            return Ok(name.clone());
        }
        ensure!(
            local.starts_with("asset-")
                && local
                    .bytes()
                    .all(|b| b.is_ascii_alphanumeric() || matches!(b, b'.' | b'-')),
            "Invalid media reference"
        );
        let src = dir.join(local);
        let hash = blake3::Hasher::new()
            .update_reader(fs::File::open(&src)?)?
            .finalize();
        let path = format!("media/anki-{}.{}", hash, local.rsplit('.').next().unwrap());
        let target = data.join(&path);
        if target.try_exists()? {
            ensure!(
                target.symlink_metadata()?.is_file()
                    && blake3::Hasher::new()
                        .update_reader(fs::File::open(&target)?)?
                        .finalize()
                        == hash,
                "Conflicting media file"
            );
        } else {
            self.files.insert(target, src);
        }
        self.paths.insert(local.into(), path.clone());
        Ok(path)
    }
    fn persist(&mut self) -> Result<()> {
        for (target, source) in &self.files {
            let mut f = tempfile::NamedTempFile::new_in(target.parent().unwrap())?;
            std::io::copy(&mut fs::File::open(source)?, &mut f)?;
            f.as_file().sync_all()?;
            f.persist_noclobber(target)?;
            self.created.push(target.clone());
        }
        Ok(())
    }
}

pub fn process(db: &mut Connection, data: &Path, q: &Value, now: i64) -> Result<Value> {
    let path = Path::new(q["path"].as_str().unwrap_or(""));
    ensure!(
        path.is_file()
            && path
                .extension()
                .is_some_and(|x| x.eq_ignore_ascii_case("apkg")),
        "Select an .apkg file"
    );
    let commit = q["op"] == "ankiImport";
    let tmp = tempfile::tempdir()?;
    let dir = tmp.path();
    let archive = dir.join("source.apkg");
    let limit = 1024 * 1024 * 1024;
    ensure!(
        std::io::copy(
            &mut fs::File::open(path)?.take(limit + 1),
            &mut fs::File::create(&archive)?
        )? <= limit,
        "Package exceeds 1 GiB"
    );
    let mut digest = blake3::Hasher::new();
    digest.update_reader(fs::File::open(&archive)?)?;
    helper(dir, "unpack")?;
    let src = source(dir)?;
    let (crt, decks) =
        extract(&src, dir).map_err(|e| anyhow::anyhow!("Could not read Anki tables: {e:#}"))?;
    helper(dir, "convert")?;
    // Preview and commit use the same path. Only an approved digest can
    // persist the staged files and commit the transaction.
    let mut media = Media::default();
    let mut types = HashMap::new();
    let mut paths = HashMap::new();
    let mut examples = Vec::new();
    let (mut notes, mut duplicates, mut cards, mut reviews, mut missing) = (0, 0, 0, 0, 0);
    let tx = db.transaction_with_behavior(rusqlite::TransactionBehavior::Immediate)?;
    let mut existing = BTreeSet::new();
    for line in BufReader::new(fs::File::open(dir.join("converted"))?).lines() {
        let n: Value = serde_json::from_str(&line?)?;
        let group = n["cards"].as_array().context("Missing cards")?;
        let key = json!([n["guid"], group[0]["ord"]]).to_string();
        ensure!(
            n["guid"].as_str().is_some_and(|s| !s.is_empty()),
            "Missing Anki GUID"
        );
        if !existing.insert(key.clone())
            || tx
                .prepare_cached("SELECT 1 FROM anki_imports WHERE source=?")?
                .exists([&key])?
        {
            duplicates += 1;
            continue;
        }
        digest
            .update(&(key.len() as u64).to_le_bytes())
            .update(key.as_bytes());
        let did = number(&n, "did")?;
        let name = decks.get(&did).context("Missing deck")?;
        if !paths.contains_key(name) {
            paths.insert(name.clone(), deck(&tx, name)?);
        }
        let signature = json!([n["mid"], n["layouts"]]).to_string();
        if !types.contains_key(&signature) {
            types.insert(signature.clone(), template(&tx, &n)?);
        }
        let t = &types[&signature];
        let mut note = json!({"kind":t["id"],"deck":paths[name],"tags":n["tags"],"both":group.len()>1,"custom":{}});
        for (k, v) in n["fields"].as_object().context("Invalid fields")? {
            if k.starts_with("x_") {
                note["custom"][k] = v.clone();
            } else {
                note[k] = v.clone();
            }
        }
        let mut assets = Vec::new();
        for a in n["attachments"].as_array().context("Invalid media")? {
            let path = media.resolve(dir, data, a[1].as_str().context("Missing media")?)?;
            if a[2] == "audio" && note["audio"].is_null() {
                note["audio"] = json!(path);
            }
            assets.push(json!({"key":a[0],"kind":a[2],"path":path}));
        }
        missing += number(&n, "missing")?;
        let id = core::save(&tx, &note)?;
        tx.execute(
            "INSERT INTO anki_imports VALUES(?,?,?)",
            params![id, key, json!(assets).to_string()],
        )?;
        for (i, c) in group.iter().enumerate() {
            let slot = if i < 2 {
                i as i64
            } else {
                number(&t["variants"][i - 2], "slot")?
            };
            let cid = tx.query_row(
                "SELECT id FROM cards WHERE note=? AND reverse=?",
                params![id, slot],
                |r| r.get(0),
            )?;
            if q["history"] != false {
                reviews += schedule(&tx, &src, c, cid, crt, now)?;
            }
            cards += 1;
        }
        if examples.len() < 4 {
            examples.push(json!({"deck":name,"front":note["front"].as_str().unwrap().chars().take(80).collect::<String>(),"meaning":note["meaning"].as_str().unwrap().chars().take(80).collect::<String>()}));
        }
        notes += 1;
    }
    ensure!(notes + duplicates > 0, "No notes in this package");
    digest.update(&[u8::from(q["history"] != false)]);
    let token = digest.finalize().to_hex().to_string();
    if commit {
        ensure!(
            q["digest"] == token && notes > 0,
            "Package or selection changed. Preview again."
        );
        media.persist()?;
        tx.commit()?;
        media.created.clear();
    } else {
        tx.rollback()?;
    }
    Ok(
        json!({"digest":token,"imported":notes,"cards":cards,"reviews":reviews,"decks":paths.len(),"types":types.len(),"duplicates":duplicates,"missing":missing,"media":media.paths.len(),"examples":examples}),
    )
}
