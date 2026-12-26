use super::*;
use std::collections::BTreeSet;
use std::io::Write;
use std::path::Path;
use tempfile::TempPath;

// Slots 0, 1 and >=2 already mean forward, reverse and template variants.
// -1 is the bulk selection sentinel. Group numbers are stable within a note.
fn group(n: &str) -> Result<i64> {
    ensure!(
        n.len() <= 4
            && !n.is_empty()
            && !n.starts_with('0')
            && n.bytes().all(|c| c.is_ascii_digit()),
        "Use a group from 1 to 9999."
    );
    Ok(n.parse()?)
}

fn clozes(text: &str, slots: &mut BTreeSet<i64>) -> Result<()> {
    let mut rest = text;
    while let Some((_, tail)) = rest.split_once("{{c") {
        let (body, next) = tail
            .split_once("}}")
            .ok_or_else(|| anyhow::anyhow!("Invalid cloze."))?;
        let (n, value) = body
            .split_once("::")
            .ok_or_else(|| anyhow::anyhow!("Invalid cloze."))?;
        ensure!(
            !value.contains("{{") && !value.split("::").next().unwrap_or("").trim().is_empty(),
            "Invalid cloze."
        );
        slots.insert(-1 - group(n)?);
        rest = next;
    }
    Ok(())
}

pub fn picture_path(name: &str) -> bool {
    name.strip_prefix("media/pic-")
        .and_then(|v| v.strip_suffix(".png"))
        .is_some_and(|s| s.len() == 64 && s.bytes().all(|c| c.is_ascii_hexdigit()))
}

fn picture(value: &str, masked: bool, slots: &mut BTreeSet<i64>) -> Result<()> {
    let pic: Value = serde_json::from_str(value).map_err(|_| anyhow::anyhow!("Invalid image."))?;
    ensure!(
        picture_path(pic["src"].as_str().unwrap_or("")),
        "Invalid image."
    );
    ensure!(pic["masks"].is_array(), "Invalid image.");
    if masked {
        let masks = pic["masks"]
            .as_array()
            .ok_or_else(|| anyhow::anyhow!("Draw a mask first."))?;
        ensure!(!masks.is_empty() && masks.len() <= 256, "Draw 1–256 masks.");
        for mask in masks {
            ensure!(
                mask.get("label").is_none_or(Value::is_string),
                "Invalid mask."
            );
            let g = group(&mask["group"].to_string())?;
            let points = mask["points"]
                .as_array()
                .ok_or_else(|| anyhow::anyhow!("Invalid mask."))?;
            ensure!(
                (3..=128).contains(&points.len())
                    && points.iter().all(|p| ["x", "y"]
                        .iter()
                        .all(|key| p[*key].as_f64().is_some_and(|v| (0.0..=1.0).contains(&v)))),
                "Invalid mask."
            );
            slots.insert(-10001 - g);
        }
    }
    Ok(())
}

pub fn slots(fields: &Value, note: &Value) -> Result<BTreeSet<i64>> {
    let mut wanted = BTreeSet::new();
    for field in fields.as_array().unwrap() {
        if field["enabled"] != true {
            continue;
        }
        let key = field["key"].as_str().unwrap_or_default();
        let data = if key.starts_with("x_") {
            &note["custom"][key]
        } else {
            &note[key]
        };
        let value = data.as_str().unwrap_or("").trim();
        if value.is_empty() {
            continue;
        }
        match field["format"].as_str() {
            Some("Cloze") => clozes(value, &mut wanted)?,
            Some("Image" | "Occlusion") => {
                picture(value, field["format"] == "Occlusion", &mut wanted)?
            }
            _ => (),
        }
    }
    ensure!(wanted.len() <= 256, "Too many groups.");
    Ok(wanted)
}

pub fn sync(db: &Connection, id: i64, slots: &BTreeSet<i64>) -> Result<()> {
    let list = json!(slots).to_string();
    db.execute("UPDATE cards SET active=0,revision=revision+1 WHERE note=?1 AND reverse<=0 AND active=1 AND reverse NOT IN (SELECT value FROM json_each(?2)) AND (reverse<0 OR ?2<>'[]')",params![id,list])?;
    if slots.is_empty() {
        db.execute(
            "UPDATE cards SET active=1,revision=revision+1 WHERE note=? AND reverse=0 AND active=0",
            [id],
        )?;
    }
    for slot in slots.iter().rev() {
        db.execute("INSERT INTO cards(note,reverse) VALUES(?,?) ON CONFLICT(note,reverse) DO UPDATE SET active=1,revision=revision+1 WHERE active=0",params![id,slot])?;
    }
    Ok(())
}

pub fn rebuild(db: &Connection, kind: &str, fields: &Value) -> Result<()> {
    let mut st = db.prepare("SELECT id,front,meaning,custom FROM notes WHERE kind=?")?;
    let mut rows = st.query([kind])?;
    while let Some(r) = rows.next()? {
        let custom: Value = serde_json::from_str(&r.get::<_, String>(3)?)?;
        let note =
            json!({"front":r.get::<_,String>(1)?,"meaning":r.get::<_,String>(2)?,"custom":custom});
        let tasks = slots(fields, &note)?;
        ensure!(
            !tasks.is_empty() || !note["meaning"].as_str().unwrap_or("").trim().is_empty(),
            "Add answers before removing generated cards."
        );
        sync(db, r.get(0)?, &tasks)?;
    }
    Ok(())
}

// The GUI re-encodes selected files with Qt. Never interpret stored field text
// as an import request: only explicit, transient picture selections are copied.
pub fn attach(input: &mut Value, data: &Path) -> Result<Vec<TempPath>> {
    let mut pending = Vec::new();
    if input["op"] != "save" {
        return Ok(pending);
    }
    if let Some(paths) = input["pictures"].take().as_object() {
        for (key, source) in paths {
            ensure!(key.starts_with("x_"), "Invalid image.");
            let path = Path::new(source.as_str().unwrap_or(""));
            ensure!(
                path.is_absolute()
                    && path
                        .symlink_metadata()
                        .is_ok_and(|m| m.is_file() && m.len() <= 64 * 1024 * 1024),
                "Invalid image."
            );
            let bytes = fs::read(path)?;
            ensure!(bytes.starts_with(b"\x89PNG\r\n\x1a\n"), "Invalid image.");
            let name = format!("media/pic-{}.png", blake3::hash(&bytes).to_hex());
            let dest = data.join(&name);
            if !dest.exists() {
                let mut file = tempfile::NamedTempFile::new_in(data.join("media"))?;
                file.write_all(&bytes)?;
                file.as_file().sync_all()?;
                let tmp = file.into_temp_path();
                tmp.persist_noclobber(&dest)?;
                pending.push(TempPath::try_from_path(dest)?);
            } else {
                ensure!(
                    dest.symlink_metadata()?.is_file() && fs::read(&dest)? == bytes,
                    "Conflicting media file"
                );
            }
            let mut pic: Value = serde_json::from_str(input["custom"][key].as_str().unwrap_or(""))?;
            ensure!(pic.is_object(), "Invalid image.");
            pic["src"] = json!(name);
            input["custom"][key] = json!(pic.to_string());
        }
    }
    Ok(pending)
}
