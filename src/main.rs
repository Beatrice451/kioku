mod decks;
mod ipc;
mod media;
mod theme;
static DEMO: std::sync::OnceLock<PathBuf> = std::sync::OnceLock::new();
mod bridge;
mod core;
mod demo;
use anyhow::{Result, bail, ensure};
use rusqlite::{Connection, params};
use serde_json::{Value, json};
use std::{env, fs, path::PathBuf};
fn root(key: &str, default: &str) -> PathBuf {
    if env::args().any(|a| a == "--demo") {
        return DEMO.get().unwrap().clone();
    }
    env::var_os(key)
        .map(PathBuf::from)
        .filter(|p| p.is_absolute())
        .unwrap_or_else(|| PathBuf::from(env::var_os("HOME").unwrap()).join(default))
        .join("kioku")
}
fn run(q: &Value) -> Result<Value> {
    ensure!(q.is_object(), "Expected a request object");
    let data = root("XDG_DATA_HOME", ".local/share");
    let config = root("XDG_CONFIG_HOME", ".config");
    fs::create_dir_all(data.join("backups"))?;
    fs::create_dir_all(&config)?;
    fs::create_dir_all(data.join("media"))?;
    let path = config.join("config.toml");
    let mut cfg: toml::Table = if path.exists() {
        fs::read_to_string(&path)?.parse()?
    } else {
        Default::default()
    };
    let mut db = Connection::open(data.join("collection.db"))?;
    db.execute_batch("PRAGMA foreign_keys=ON; PRAGMA busy_timeout=3000;")?;
    let demo = env::args().any(|a| a == "--demo");
    let now = chrono::Local::now();
    let version: i64 = db.query_row("PRAGMA user_version", [], |r| r.get(0))?;
    ensure!(version <= 2, "Newer collection format");
    if version == 1 {
        decks::migrate(&mut db, &data.join("backups"))?;
    }
    if version == 0 {
        let tx = db.transaction()?;
        tx.execute_batch(include_str!("schema.sql"))?;
        tx.execute_batch(decks::V2)?;
        if demo {
            demo::populate(&tx, now.timestamp())?;
        }
        tx.commit()?;
    } else {
        let copy = data.join(format!("backups/{}.db", now.date_naive()));
        if !copy.exists() || q["op"] == "backup" {
            let part = copy.with_extension(format!("{}.tmp", std::process::id()));
            db.backup("main", &part, None)?;
            fs::rename(
                part,
                if q["op"] == "backup" {
                    data.join(format!("backups/{}.db", now.timestamp_millis()))
                } else {
                    copy
                },
            )?;
        }
    }
    if q["op"] == "settings" {
        for key in ["limit", "retention", "again", "maximum"] {
            if let Some(n) = q[key].as_i64() {
                cfg.insert(key.into(), n.into());
            }
        }
        if let Some(v) = q["expanded"].as_bool() {
            cfg.insert("expanded".into(), v.into());
        }
        let temp = path.with_extension(format!("{}.tmp", std::process::id()));
        fs::write(&temp, toml::to_string(&cfg)?)?;
        fs::rename(temp, &path)?;
    }
    let num = |k: &str, v| cfg.get(k).and_then(|x| x.as_integer()).unwrap_or(v);
    let tx = db.transaction_with_behavior(rusqlite::TransactionBehavior::Immediate)?;
    let list = json!({"op":"list"});
    let again = num("again", 1).clamp(1, 10);
    let maximum = num("maximum", 36500).clamp(1, 36500);
    let mut input = q.clone();
    input["again"] = json!(again);
    input["maximum"] = json!(maximum);
    let audio = media::attach(&mut input, &data)?;
    let mut out = core::execute(
        &tx,
        if q["op"] == "settings" || q["op"] == "backup" {
            &list
        } else {
            &input
        },
        now.timestamp(),
        num("retention", 90).clamp(70, 99) as f32 / 100.,
        num("limit", 20).clamp(0, 999),
    )?;
    let saved = audio.map(|p| p.keep()).transpose()?;
    if let Err(e) = tx.commit() {
        if let Some(file) = saved {
            let _ = fs::remove_file(file);
        }
        return Err(e.into());
    }
    out["dataRoot"] = json!(data);
    out["again"] = json!(again);
    out["maximum"] = json!(maximum);
    out["expanded"] = json!(
        cfg.get("expanded")
            .and_then(|x| x.as_bool())
            .unwrap_or(true)
    );
    out["demo"] = json!(demo);
    out["theme"] = theme::colours();
    Ok(out)
}
fn handle(input: &str) -> String {
    serde_json::from_str(input)
        .map_err(anyhow::Error::from)
        .and_then(|q| ipc::request(&q))
        .unwrap_or_else(|e| json!({"error":e.to_string()}))
        .to_string()
}
fn main() -> Result<()> {
    let temp = if env::args().any(|s| s == "--demo") {
        let d = tempfile::tempdir()?;
        DEMO.set(d.path().into()).unwrap();
        Some(d)
    } else {
        None
    };
    let a = env::args()
        .skip(1)
        .filter(|s| s != "--demo")
        .collect::<Vec<_>>();
    let q = match a.first().map(String::as_str) {
        None => {
            let code = bridge::run();
            drop(temp);
            std::process::exit(code)
        }
        Some("--daemon") if temp.is_none() => return ipc::serve(),
        Some("import") if a.len() == 3 => {
            json!({"op":"import","id":a[1].parse::<i64>()?,"path":a[2]})
        }
        Some("deck") if a.len() == 2 => json!({"op":"deck","name":a[1]}),
        Some("backup") => json!({"op":"backup"}),
        Some("stats" | "decks") => json!({"op":"list"}),
        _ => bail!("kioku [--demo] [decks | stats | deck NAME | import ID FILE | backup]"),
    };
    let v = ipc::request(&q)?;
    println!(
        "{}",
        match a[0].as_str() {
            "stats" =>
                json!({"days":v["days"],"ratings":v["ratings"],"cards":v["cards"].as_array().unwrap().len()}),
            _ => v["decks"].clone(),
        }
    );
    Ok(())
}
