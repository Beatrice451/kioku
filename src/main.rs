#![cfg_attr(all(windows, not(debug_assertions)), windows_subsystem = "windows")]

mod apkg;
mod backup;
mod bulk;
mod decks;
mod dictionary;
#[cfg(unix)]
mod ipc;
mod platform;
#[cfg(windows)]
mod ipc {
    pub(super) use super::run as request;
}
mod languages;
mod media;
mod packs;
mod query;
mod shortcuts;
mod stats;
mod study;
mod table;
mod templates;
mod theme;
mod universal;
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
    platform::profile(&xdg_base(key, default), key == "XDG_CONFIG_HOME")
}
use platform::base as xdg_base;
fn run(q: &Value) -> Result<Value> {
    ensure!(q.is_object(), "Expected a request object");
    let data = root("XDG_DATA_HOME", ".local/share");
    let config = root("XDG_CONFIG_HOME", ".config");
    fs::create_dir_all(data.join("backups"))?;
    fs::create_dir_all(&config)?;
    fs::create_dir_all(data.join("media"))?;
    let lock = fs::OpenOptions::new()
        .create(true)
        .truncate(false)
        .read(true)
        .write(true)
        .open(data.join("collection.lock"))?;
    lock.lock()?;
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
    ensure!(version <= 9, "Newer collection format");
    if version == 1 {
        decks::migrate(&mut db, &data.join("backups"))?;
    }
    if version == 1 || version == 2 {
        languages::migrate(&mut db, &data.join("backups"))?;
    }
    if (1..=3).contains(&version) {
        stats::migrate(&mut db, &data.join("backups"))?;
    }
    if (1..=8).contains(&version) {
        templates::migrate(&mut db, &data.join("backups"))?;
    }
    if version == 0 {
        let tx = db.transaction()?;
        tx.execute_batch(include_str!("schema.sql"))?;
        tx.execute_batch(decks::V2)?;
        tx.execute_batch(languages::V3)?;
        tx.execute_batch(stats::V4)?;
        templates::install(&tx)?;
        if demo {
            demo::populate(&tx, now.timestamp())?;
        }
        tx.commit()?;
    }
    let keep = cfg
        .get("keep")
        .and_then(|v| v.as_integer())
        .unwrap_or(14)
        .clamp(1, 365);
    backup::daily(&db, &data, now.date_naive(), keep as usize)?;
    match q["op"].as_str() {
        Some("ankiInspect" | "ankiImport") => {
            return apkg::process(&mut db, &data, q, now.timestamp());
        }
        Some("cardCounts") => return templates::card_counts(&db),
        Some("templateFile") => return templates::transfer(&db, q),
        Some("backup") => return Ok(json!({"saved":backup::export(&db,&data)?})),
        Some("audit") => return backup::audit(&db, &data),
        Some("restore") => {
            ensure!(q["confirm"] == true, "Restore requires confirmation");
            let path = q["path"]
                .as_str()
                .ok_or_else(|| anyhow::anyhow!("Missing snapshot path"))?;
            return Ok(
                json!({"previous":backup::restore(&mut db,&data,std::path::Path::new(path))?}),
            );
        }
        _ => {}
    }
    if q["op"] == "settings" {
        for key in [
            "limit",
            "retention",
            "again",
            "maximum",
            "keep",
            "reviewLimit",
            "order",
            "relearn",
            "step",
        ] {
            if let Some(n) = q[key].as_i64() {
                cfg.insert(key.into(), n.into());
            }
        }
        if let Some(v) = q["bury"].as_bool() {
            cfg.insert("bury".into(), v.into());
        }
        if let Some(v) = q["expanded"].as_bool() {
            cfg.insert("expanded".into(), v.into());
        }
        if let Some(language) = q.get("language") {
            let code = language.as_str().unwrap_or_default();
            ensure!(matches!(code, "en" | "ru"), "Unsupported language");
            cfg.insert("language".into(), code.into());
        }
        if let Some(keys) = q.get("shortcuts") {
            cfg.insert(
                "shortcuts".into(),
                toml::Value::try_from(shortcuts::validate(keys)?)?,
            );
        }
        let temp = path.with_extension(format!("{}.tmp", std::process::id()));
        fs::write(&temp, toml::to_string(&cfg)?)?;
        fs::rename(temp, &path)?;
    }
    let num = |k: &str, v| cfg.get(k).and_then(|x| x.as_integer()).unwrap_or(v);
    let tx = db.transaction_with_behavior(rusqlite::TransactionBehavior::Immediate)?;

    let again = num("again", 1).clamp(1, 10);
    let maximum = num("maximum", 36500).clamp(1, 36500);
    let mut input = q.clone();
    if q["op"] == "settings" {
        input["op"] = json!("list");
    }
    input["reviewLimit"] = json!(num("reviewLimit", 0).clamp(0, 9999));
    input["order"] = json!(num("order", 0).clamp(0, 2));
    input["relearn"] = json!(num("relearn", 0).clamp(0, 120));
    input["step"] = json!(num("step", 0).clamp(0, 120));
    input["bury"] = json!(cfg.get("bury").and_then(|v| v.as_bool()).unwrap_or(false));
    input["again"] = json!(again);
    input["maximum"] = json!(maximum);
    let pictures = universal::attach(&mut input, &data)?;
    let audio = media::attach(&mut input, &data)?;
    let mut out = core::execute(
        &tx,
        &input,
        now.timestamp(),
        num("retention", 90).clamp(70, 99) as f32 / 100.,
        num("limit", 20).clamp(0, 999),
    )?;
    out["templates"] = templates::catalog(&tx)?;
    let saved = audio.map(|p| p.keep()).transpose()?;
    if let Err(e) = tx.commit() {
        if let Some(file) = saved {
            let _ = fs::remove_file(file);
        }
        return Err(e.into());
    }
    for image in pictures {
        image.keep()?;
    }
    out["dataRoot"] = json!(data);
    for key in ["reviewLimit", "step", "bury", "order", "relearn"] {
        out[key] = input[key].clone();
    }
    out["keep"] = json!(num("keep", 14).clamp(1, 365));
    out["again"] = json!(again);
    out["maximum"] = json!(maximum);
    out["expanded"] = json!(
        cfg.get("expanded")
            .and_then(|x| x.as_bool())
            .unwrap_or(false)
    );
    let default_language = if demo && platform::setting("LANGUAGE").as_deref() == Some("ru") {
        "ru"
    } else {
        "en"
    };
    out["language"] = json!(
        cfg.get("language")
            .and_then(|v| v.as_str())
            .filter(|code| matches!(*code, "en" | "ru"))
            .unwrap_or(default_language)
    );
    out["defaultKeys"] = json!(shortcuts::DEFAULTS);
    out["shortcuts"] = cfg
        .get("shortcuts")
        .and_then(|v| shortcuts::validate(&json!(v)).ok())
        .map(|v| json!(v))
        .unwrap_or_else(|| json!(shortcuts::DEFAULTS));
    out["demo"] = json!(demo);
    Ok(out)
}
fn handle(input: &str) -> String {
    serde_json::from_str(input)
        .map_err(anyhow::Error::from)
        .and_then(|q: Value| {
            if q["op"] == "resources" {
                packs::request(&q)
            } else {
                ipc::request(&q)
            }
        })
        .unwrap_or_else(|e| json!({"error":e.to_string()}))
        .to_string()
}
fn main() -> Result<()> {
    let temp = if env::args().any(|s| s == "--demo") {
        let d = tempfile::tempdir()?;
        if matches!(env::var("MEGURI_PAGE").as_deref(), Ok("import" | "wizard")) {
            fs::write(
                d.path().join("lesson-03.tsv"),
                "Expression\tKana\tEnglish\tTags\n食べる\tた||\tTo eat\tgenki/03\n水\tみず\tWater\tgenki/03\n飲む\tの|\tTo drink\tgenki/03\n",
            )?;
        }
        if matches!(
            env::var("MEGURI_PAGE").as_deref(),
            Ok("anki-test" | "anki-preview" | "anki-card")
        ) {
            fs::copy(env::var("MEGURI_TEST_APKG")?, d.path().join("sample.apkg"))?;
        }
        if env::var("MEGURI_PAGE").as_deref() == Ok("loadtest") {
            use std::io::Write;
            let mut f = std::io::BufWriter::new(fs::File::create(d.path().join("large.tsv"))?);
            writeln!(f, "front\tmeaning")?;
            for i in 1..=10000 {
                writeln!(f, "Fixture {i}\t山")?;
            }
            f.flush()?;
        }
        DEMO.set(d.path().into()).unwrap();
        Some(d)
    } else {
        None
    };
    let a = env::args()
        .skip(1)
        .filter(|s| s != "--demo")
        .collect::<Vec<_>>();
    let mut q = match a.first().map(String::as_str) {
        None => {
            let code = bridge::run();
            drop(temp);
            std::process::exit(code)
        }
        Some("palette") if a.len() == 1 => {
            println!("{}", theme::colours());
            return Ok(());
        }
        #[cfg(unix)]
        Some("--daemon") if temp.is_none() => return ipc::serve(),
        Some("anki-preview") if a.len() == 2 => {
            json!({"op":"ankiInspect","path":fs::canonicalize(&a[1])?})
        }
        Some("anki-import") if a.len() == 3 => {
            json!({"op":"ankiImport","path":fs::canonicalize(&a[1])?,"digest":a[2]})
        }
        Some("import") if a.len() == 3 => {
            json!({"op":"import","id":a[1].parse::<i64>()?,"path":fs::canonicalize(&a[2])?})
        }
        Some("deck") if a.len() == 2 => json!({"op":"deck","name":a[1]}),
        Some("backup" | "audit") => json!({"op":a[0]}),
        Some("restore") if a.len() == 3 && a[2] == "--confirm" => {
            json!({"op":"restore","path":fs::canonicalize(&a[1])?,"confirm":true})
        }
        Some("stats" | "decks") => json!({"op":"list"}),
        _ => bail!(
            "meguri-srs [--demo] [palette | decks | stats | deck NAME | import ID FILE | anki-preview FILE | anki-import FILE DIGEST | backup | audit | restore FILE --confirm]"
        ),
    };
    q["view"] = json!("summary");
    let v = ipc::request(&q)?;
    println!(
        "{}",
        match a[0].as_str() {
            "stats" =>
                json!({"days":v["days"],"ratings":v["ratings"],"cards":v["total"],"timed":v["timed"],"elapsed":v["elapsed"]}),
            "backup" | "audit" | "restore" | "anki-preview" | "anki-import" => v,
            _ => v["decks"].clone(),
        }
    );
    Ok(())
}
