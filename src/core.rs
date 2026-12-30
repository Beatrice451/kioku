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
    let (percent, cap):(Option<i64>,Option<i64>)=db.query_row("SELECT p.retention,p.maximum FROM cards c JOIN notes n ON n.id=c.note LEFT JOIN study_profiles p ON p.deck=n.deck WHERE c.id=? AND c.active=1",[id],|r|Ok((r.get(0)?,r.get(1)?)))?;
    let retention = percent.map_or(retention, |p| p.clamp(70, 99) as f32 / 100.);
    let maximum = cap
        .or_else(|| q["maximum"].as_i64())
        .unwrap_or(36500)
        .clamp(1, 36500);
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
        (x, 86400 * floor.min(maximum))
    });
    out[0].1 = 60 * q["again"].as_i64().unwrap_or(1).clamp(1, 10);
    let step = q["step"].as_i64().unwrap_or(0).clamp(0, 120) * 60;
    let previous: i64 = db.query_row(
        "SELECT COALESCE(due-last,0) FROM cards WHERE id=?",
        [id],
        |r| r.get(0),
    )?;
    if previous >= 86400
        && let Some(delay) = q["relearn"].as_i64().filter(|n| *n > 0)
    {
        out[0].1 = delay.min(120) * 60;
    }
    if step > 0 && previous < 86400 {
        let second = step.max(out[0].1 + 60);
        if previous < second {
            out[1].1 = (out[0].1 + second) / 120 * 60;
            out[2].1 = second;
        } else {
            out[1].1 = second;
        }
    } else if last.is_none() {
        out[1].1 = 600;
    }
    Ok(out)
}
fn field<'a>(q: &'a Value, key: &str) -> &'a str {
    q[key].as_str().unwrap_or("").trim()
}
pub(crate) fn save(db: &Connection, q: &Value) -> Result<i64> {
    let prepared = templates::prepare(db, q)?;
    let q = &prepared;
    let f = |k| field(q, k);
    ensure!(
        !f("front").is_empty() && (!f("meaning").is_empty() || q["tasks"] != json!([])),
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
        f("ru"),
        f("translation"),
        f("onyomi"),
        f("kunyomi"),
        q["custom"].to_string(),
        q["note"].as_i64().unwrap_or(0)
    ];
    let id = if q["note"].as_i64().unwrap_or(0) > 0 {
        ensure!(db.execute("UPDATE notes SET deck=?1,front=?2,reading=?3,meaning=?4,extra=?5,tags=?6,audio=?7,pitch=?8,kind=?9,ru=?10,translation=?11,onyomi=?12,kunyomi=?13,custom=json_patch(custom,?14) WHERE id=?15",p)?==1,"Missing note");
        q["note"].as_i64().unwrap()
    } else {
        db.execute("INSERT INTO notes(deck,front,reading,meaning,extra,tags,audio,pitch,kind,ru,translation,onyomi,kunyomi,custom) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?)",&p[..14])?;
        let id = db.last_insert_rowid();
        db.execute("INSERT INTO cards(note) VALUES(?)", [id])?;
        if q["both"] == true {
            db.execute("INSERT INTO cards(note,reverse) VALUES(?,1)", [id])?;
        }
        id
    };
    if q["note"].as_i64().unwrap_or(0) > 0 || q["variants"] != json!([]) {
        templates::sync_cards(db, f("kind"), Some(id), &q["variants"])?;
    }
    if q["note"].as_i64().unwrap_or(0) > 0 || q["tasks"] != json!([]) {
        universal::sync(db, id, &serde_json::from_value(q["tasks"].clone())?)?;
    }
    Ok(id)
}
pub fn execute(db: &Connection, q: &Value, now: i64, ret: f32, limit: i64) -> Result<Value> {
    let id = q["id"].as_i64().unwrap_or(0);
    let mut focus = 0;
    let mut report = Value::Null;
    match field(q, "op") {
        "bulk" => report = bulk::apply(db, q, now)?,
        "profile" => {
            let deck = q["deck"].as_i64().unwrap_or_default();
            if q["reset"] == true {
                db.execute("DELETE FROM study_profiles WHERE deck=?", [deck])?;
            } else {
                let retention = q["retention"].as_i64().unwrap_or_default();
                let maximum = q["maximum"].as_i64().unwrap_or_default();
                ensure!(
                    (70..=99).contains(&retention) && (1..=36500).contains(&maximum),
                    "Use 70–99% retention and 1–36500 days."
                );
                db.execute(
                    "INSERT OR REPLACE INTO study_profiles VALUES(?,?,?)",
                    params![deck, retention, maximum],
                )?;
            }
        }
        "template" => {
            let editing = q["editing"].as_i64().filter(|n| *n > 0);
            if let Some(note) = editing {
                query::check_edit(db, note, q)?;
            }
            report = templates::change(db, q)?;
            if let Some(note) = editing {
                report["stamp"] = query::current_stamp(db, note)?;
            }
        }
        "deck" => {
            let name = field(q, "name");
            ensure!(!name.is_empty(), "Enter a deck name");
            decks::set(db, id, name, q["parentId"].as_i64().unwrap_or(0))?;
        }
        "removeDeck" => {
            db.execute("DELETE FROM decks WHERE id=?", [id])?;
        }
        "save" => {
            if q["uniquePrompt"] == true {
                let exists: bool = db.query_row(
                    "SELECT EXISTS(SELECT 1 FROM notes WHERE deck=? AND front=?)",
                    params![q["deck"].as_i64(), field(q, "front")],
                    |row| row.get(0),
                )?;
                ensure!(!exists, "This word is already in this deck.");
            }
            if let Some(note) = q["note"].as_i64().filter(|n| *n > 0) {
                query::check_edit(db, note, q)?;
            }
            save(db, q)?;
        }
        "delete" => {
            query::check_edit(db, id, q)?;
            db.execute("DELETE FROM notes WHERE id=?", [id])?;
        }
        "inspect" => return table::process(db, q, true),
        "import" => {
            report = table::process(db, q, false)?;
        }
        "preview" => {
            return Ok(
                json!({"times":options(db,id,now,ret,q)?.map(|(_,t)|if t<86400{format!("{}m",t/60)}else{format!("{}d",t/86400)})}),
            );
        }
        "rate" => {
            let rating = q["rating"].as_u64().unwrap_or(0);
            ensure!((1..=4).contains(&rating), "Invalid rating");
            study::validate(db, q, now, limit, id)?;
            let (x, t) = options(db, id, now, ret, q)?[rating as usize - 1].clone();
            ensure!(db.execute("INSERT INTO reviews(card,at,rating,due,last,stability,difficulty,fast,elapsed_ms) SELECT id,?,?,due,last,stability,difficulty,fast,? FROM cards WHERE id=? AND revision=? AND due<=?",params![now,rating,q["elapsed"].as_i64().map(|x|x.clamp(0,60000)),id,q["revision"].as_i64(),now])?==1,"Card is no longer due");
            db.execute("UPDATE cards SET due=?,last=?,stability=?,difficulty=?,fast=?,revision=revision+1 WHERE id=?",params![now+t,now,x.memory.stability,x.memory.difficulty,x.memory.stability_fast,id])?;
        }
        "undo" => {
            let (rid, card, at): (i64, i64, i64) = db.query_row(
                "SELECT id,card,at FROM reviews WHERE due IS NOT NULL ORDER BY id DESC LIMIT 1",
                [],
                |r| Ok((r.get(0)?, r.get(1)?, r.get(2)?)),
            )?;
            ensure!(
                Some(rid) == q["review"].as_i64()
                    && at <= now
                    && study::day(at)? == study::day(now)?,
                "Review history changed"
            );
            db.execute("UPDATE cards SET (due,last,stability,difficulty,fast)=(SELECT due,last,stability,difficulty,fast FROM reviews WHERE id=?), revision=revision+1 WHERE id=?",params![rid,card])?;
            db.execute("DELETE FROM reviews WHERE id=?", [rid])?;
            focus = card;
        }
        "list" => {}
        _ => bail!("Unknown operation"),
    }
    let (left, review_left) = study::allowances(db, q, now, limit)?;
    let mut out = stats::history(db, now, q["statsDeck"].as_i64().unwrap_or(0))?;
    let mut profiles = json!({});
    let mut st = db.prepare("SELECT deck,retention,maximum FROM study_profiles")?;
    let mut rows = st.query([])?;
    while let Some(r) = rows.next()? {
        profiles[r.get::<_, i64>(0)?.to_string()] =
            json!({"retention":r.get::<_,i64>(1)?,"maximum":r.get::<_,i64>(2)?});
    }
    out["profiles"] = profiles;
    out["focus"] = json!(focus);
    out["left"] = json!(left);
    out["reviewLeft"] = json!(review_left);
    out["limit"] = json!(limit);
    out["retention"] = json!((ret * 100.).round() as i32);
    query::fill(db, q, &mut out, now)?;
    if q["op"] == "bulk" {
        out["bulk"] = report;
    } else if q["op"] == "template" {
        out["templateResult"] = report;
    } else if !report.is_null() {
        out["imported"] = report["inserted"].clone();
    }
    Ok(out)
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
    fn profile_and_queue_order() -> Result<()> {
        let db = setup()?;
        db.execute(
            "UPDATE cards SET last=1,due=86401,stability=5,difficulty=4 WHERE id=1",
            [],
        )?;
        let run = |q: Value| execute(&db, &q, 86401, 0.9, 10);
        run(json!({"op":"profile","deck":1,"retention":88,"maximum":1}))?;
        let preview = run(json!({"op":"preview","id":1,"relearn":15}))?;
        assert_eq!(preview["times"][0], "15m");
        assert_eq!(preview["times"][3], "1d");
        assert_eq!(
            run(json!({"op":"list","view":"review","order":1}))?["cards"][0]["id"],
            2
        );
        assert_eq!(
            run(json!({"op":"list","view":"review"}))?["cards"][0]["id"],
            1
        );
        run(json!({"op":"profile","deck":1,"reset":true}))?;
        assert_ne!(run(json!({"op":"preview","id":1}))?["times"][3], "1d");
        Ok(())
    }
    #[test]
    fn related_word_is_added_only_once() -> Result<()> {
        let db = setup()?;
        let q = json!({"op":"save","uniquePrompt":true,"deck":1,"front":"水泳","reading":"すい|えい","meaning":"swimming","kind":"Vocabulary"});
        execute(&db, &q, 100, 0.9, 10)?;
        assert!(execute(&db, &q, 100, 0.9, 10).is_err());
        assert_eq!(
            db.query_row("SELECT count(*) FROM notes WHERE front='水泳'", [], |r| r
                .get::<_, i64>(0))?,
            1
        );
        Ok(())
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
    db.execute_batch(languages::V3)?;
    db.execute_batch(stats::V4)?;
    templates::install(&db)?;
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
