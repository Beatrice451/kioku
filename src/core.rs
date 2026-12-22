use super::*;
use fsrs::{FSRS, ItemState, MemoryState};
fn options(
    db: &Connection,
    id: i64,
    now: i64,
    retention: f32,
    q: &Value,
) -> Result<[(ItemState, i64); 4]> {
    let (last, s, d, fast): (Option<i64>, Option<f32>, Option<f32>, Option<f32>) = db.query_row(
        "SELECT last,stability,difficulty,fast FROM cards WHERE id=?",
        [id],
        |r| Ok((r.get(0)?, r.get(1)?, r.get(2)?, r.get(3)?)),
    )?;
    let old = s.zip(d).map(|(stability, difficulty)| MemoryState {
        stability_fast: fast.unwrap_or(stability),
        stability,
        difficulty,
    });
    let days = (now - last.unwrap_or(now)).max(0) / 86400;
    let v = FSRS::default().next_states(old, retention, days as u32)?;
    let mut floor = 0;
    let mut out = [v.again, v.hard, v.good, v.easy].map(|x| {
        floor = (x.interval.round() as i64).max(1).max(floor);
        (
            x,
            86400 * floor.min(q["maximum"].as_i64().unwrap_or(36500).clamp(1, 36500)),
        )
    });
    out[0].1 = 60 * q["again"].as_i64().unwrap_or(1).clamp(1, 10);
    if last.is_none() {
        out[1].1 = 600;
    }
    Ok(out)
}
fn field<'a>(q: &'a Value, key: &str) -> &'a str {
    q[key].as_str().unwrap_or("").trim()
}
fn save(db: &Connection, q: &Value) -> Result<()> {
    let f = |k| field(q, k);
    ensure!(
        !f("front").is_empty() && !f("meaning").is_empty(),
        "Enter a prompt and meaning"
    );
    let p = params![
        q["deck"].as_i64(),
        f("front"),
        f("reading"),
        f("meaning"),
        f("extra"),
        f("tags"),
        f("audio"),
        f("pitch"),
        f("kind"),
        q["note"].as_i64().unwrap_or(0)
    ];
    if q["note"].as_i64().unwrap_or(0) > 0 {
        ensure!(db.execute("UPDATE notes SET deck=?1,front=?2,reading=?3,meaning=?4,extra=?5,tags=?6,audio=?7,pitch=?8,kind=?9 WHERE id=?10",p)?==1,"Missing note");
    } else {
        db.execute("INSERT INTO notes(deck,front,reading,meaning,extra,tags,audio,pitch,kind) VALUES(?,?,?,?,?,?,?,?,?)",&p[..9])?;
        let id = db.last_insert_rowid();
        db.execute("INSERT INTO cards(note) VALUES(?)", [id])?;
        if q["both"] == true {
            db.execute("INSERT INTO cards(note,reverse) VALUES(?,1)", [id])?;
        }
    }
    Ok(())
}
pub fn execute(db: &Connection, q: &Value, now: i64, ret: f32, limit: i64) -> Result<Value> {
    let id = q["id"].as_i64().unwrap_or(0);
    let mut focus = 0;
    match field(q, "op") {
        "deck" => {
            let name = field(q, "name");
            ensure!(!name.is_empty(), "Enter a deck name");
            decks::set(db, id, name, q["parentId"].as_i64().unwrap_or(0))?;
        }
        "removeDeck" => {
            db.execute("DELETE FROM decks WHERE id=?", [id])?;
        }
        "save" => save(db, q)?,
        "delete" => {
            db.execute("DELETE FROM notes WHERE id=?", [id])?;
        }
        "import" => {
            let path = field(q, "path");
            let mut reader = csv::ReaderBuilder::new()
                .delimiter(if path.ends_with(".tsv") { b'\t' } else { b',' })
                .from_path(path)?;
            let headers = reader.headers()?.clone();
            ensure!(
                ["front", "meaning"]
                    .iter()
                    .all(|x| headers.iter().any(|k| k == *x)),
                "Expected front and meaning headers"
            );
            for line in reader.records() {
                let line = line?;
                let mut n = json!({"deck":id,"kind":"Basic"});
                for k in [
                    "front", "reading", "meaning", "extra", "tags", "pitch", "kind",
                ] {
                    if let Some(i) = headers.iter().position(|x| x == k) {
                        n[k] = json!(line[i].to_string());
                    }
                }
                save(db, &n)?;
            }
        }
        "preview" => {
            return Ok(
                json!({"times":options(db,id,now,ret,q)?.map(|(_,t)|if t<86400{format!("{}m",t/60)}else{format!("{}d",t/86400)})}),
            );
        }
        "rate" => {
            let rating = q["rating"].as_u64().unwrap_or(0);
            ensure!((1..=4).contains(&rating), "Invalid rating");
            let (x, t) = options(db, id, now, ret, q)?[rating as usize - 1].clone();
            ensure!(db.execute("INSERT INTO reviews(card,at,rating,due,last,stability,difficulty,fast) SELECT id,?,?,due,last,stability,difficulty,fast FROM cards WHERE id=? AND revision=? AND due<=?",params![now,rating,id,q["revision"].as_i64(),now])?==1,"Card is no longer due");
            db.execute("UPDATE cards SET due=?,last=?,stability=?,difficulty=?,fast=?,revision=revision+1 WHERE id=?",params![now+t,now,x.memory.stability,x.memory.difficulty,x.memory.stability_fast,id])?;
        }
        "undo" => {
            let (rid, card): (i64, i64) = db.query_row(
                "SELECT id,card FROM reviews WHERE due IS NOT NULL ORDER BY id DESC LIMIT 1",
                [],
                |r| Ok((r.get(0)?, r.get(1)?)),
            )?;
            ensure!(Some(rid) == q["review"].as_i64(), "Review history changed");
            db.execute("UPDATE cards SET (due,last,stability,difficulty,fast)=(SELECT due,last,stability,difficulty,fast FROM reviews WHERE id=?), revision=revision+1 WHERE id=?",params![rid,card])?;
            db.execute("DELETE FROM reviews WHERE id=?", [rid])?;
            focus = card;
        }
        "list" => {}
        _ => bail!("Unknown operation"),
    }
    let mut days = [0i64; 91];
    let mut new_today = 0;
    let mut ratings = [0; 4];
    let mut undo = 0;
    let date = |t| {
        chrono::DateTime::from_timestamp(t, 0)
            .unwrap()
            .with_timezone(&chrono::Local)
            .date_naive()
    };
    let today = date(now);
    let mut stmt = db.prepare(
        "SELECT at,rating,last IS NULL,id,due IS NOT NULL FROM reviews WHERE at>=? ORDER BY id",
    )?;
    let mut rows = stmt.query([now - 92 * 86400])?;
    while let Some(r) = rows.next()? {
        let age = (today - date(r.get(0)?)).num_days();
        if (0..91).contains(&age) {
            days[90 - age as usize] += 1;
            ratings[r.get::<_, usize>(1)? - 1] += 1;
        }
        if age == 0 {
            new_today += r.get::<_, i64>(2)?;
            if r.get(4)? {
                undo = r.get(3)?;
            }
        }
    }
    let decks = decks::list(db)?;
    let mut cards = vec![];
    let mut notes=db.prepare("SELECT c.id,n.id,n.deck,c.reverse,c.due,c.last,c.revision,n.front,n.reading,n.meaning,n.extra,n.tags,n.audio,n.pitch,n.kind FROM cards c JOIN notes n ON n.id=c.note ORDER BY c.last IS NULL,c.due,c.id")?;
    let mut rows = notes.query([])?;
    while let Some(r) = rows.next()? {
        let num = |i: usize| r.get::<_, i64>(i);
        let due = num(4)?;
        let last: Option<i64> = r.get(5)?;
        let state = match last {
            None => 0,
            Some(t) if due - t < 86400 => 1,
            _ => 2,
        };
        let mut c = json!({"id":num(0)?,"note":num(1)?,"deck":num(2)?,"reverse":num(3)?,"revision":num(6)?,"state":state,"ready":due<=now,"due":due});
        for (i, key) in [
            "front", "reading", "meaning", "extra", "tags", "audio", "pitch", "kind",
        ]
        .iter()
        .enumerate()
        {
            c[key] = json!(r.get::<_, String>(i + 7)?);
        }
        cards.push(c);
    }
    Ok(
        json!({"focus":focus,"decks":decks,"cards":cards,"undo":undo,"days":days.as_slice(),"ratings":ratings,"left":(limit-new_today).max(0),"limit":limit,"retention":(ret*100.).round() as i32}),
    )
}

#[cfg(test)]
mod tests {
    use super::*;
    fn setup() -> Result<Connection> {
        let db = Connection::open_in_memory()?;
        db.execute_batch(include_str!("schema.sql"))?;
        db.execute_batch(decks::V2)?;
        execute(&db, &json!({"op":"deck","name":"Genki"}), 100, 0.9, 10)?;
        execute(
            &db,
            &json!({"op":"save","deck":1,"front":"山","meaning":"Mountain","both":true}),
            100,
            0.9,
            10,
        )?;
        Ok(db)
    }
    #[test]
    fn reverses_share_edits_but_not_scheduling() -> Result<()> {
        let db = setup()?;
        let v = execute(
            &db,
            &json!({"op":"rate","rating":3,"id":1,"revision":0}),
            100,
            0.9,
            10,
        )?;
        assert_eq!(v["left"], 9);
        let v = execute(
            &db,
            &json!({"op":"save","deck":1,"note":1,"front":"月","meaning":"Moon"}),
            100,
            0.9,
            10,
        )?;
        assert_eq!(v["cards"][0]["front"], "月");
        assert_eq!(v["cards"][1]["front"], "月");
        assert_eq!(v["cards"][0]["ready"], false);
        assert_eq!(v["cards"][1]["ready"], true);
        Ok(())
    }
    #[test]
    fn undo_and_stale_answer() -> Result<()> {
        let db = setup()?;
        let q = json!({"op":"rate","id":1,"rating":1,"revision":0});
        let v = execute(&db, &q, 100, 0.9, 10)?;
        assert_eq!(v["cards"][0]["due"], 160);
        assert!(execute(&db, &q, 200, 0.9, 10).is_err());
        let u = execute(&db, &json!({"op":"undo","review":v["undo"]}), 101, 0.9, 10)?;
        assert_eq!(u["cards"][0]["due"], 0);
        assert_eq!(u["days"][90], 0);
        assert_eq!(u["left"], 10);
        assert!(execute(&db, &q, 200, 0.9, 10).is_err());
        Ok(())
    }
    #[test]
    fn preview_matches_review() -> Result<()> {
        for i in 1..=4 {
            let db = setup()?;
            let p = execute(&db, &json!({"op":"preview","id":1}), 100, 0.9, 10)?;
            let s = p["times"][i - 1].as_str().unwrap();
            let t = s[..s.len() - 1].parse::<i64>()? * if s.ends_with('m') { 60 } else { 86400 };
            let v = execute(
                &db,
                &json!({"op":"rate","id":1,"rating":i,"revision":0}),
                100,
                0.9,
                10,
            )?;
            assert_eq!(v["cards"][0]["due"], 100 + t);
        }
        Ok(())
    }
}

#[cfg(test)]
#[test]
fn custom_steps_and_cap() -> Result<()> {
    let db = Connection::open_in_memory()?;
    db.execute_batch(include_str!("schema.sql"))?;
    db.execute_batch(decks::V2)?;
    db.execute_batch("INSERT INTO decks(name) VALUES('Genki')")?;
    save(&db, &json!({"front":"猫","meaning":"Cat","deck":1}))?;
    let q = json!({"op":"preview","id":1,"again":4,"maximum":1});
    let v = execute(&db, &q, 100, 0.9, 20)?;
    assert_eq!(v["times"], json!(["4m", "10m", "1d", "1d"]));
    let v = execute(
        &db,
        &json!({"op":"rate","id":1,"rating":4,"maximum":1,"revision":0}),
        100,
        0.9,
        20,
    )?;
    assert_eq!(v["cards"][0]["due"], 86500);
    Ok(())
}
