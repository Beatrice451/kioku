use super::*;
use std::{
    io::{Read, Write},
    path::Path,
};
const MAX: u64 = 32 * 1024 * 1024;

// Collection references always use one portable filename below media/.
pub fn local(name: &str) -> bool {
    let Some(file) = name.strip_prefix("media/") else {
        return false;
    };
    let stem = file
        .split('.')
        .next()
        .unwrap()
        .trim_end()
        .to_ascii_uppercase();
    !file.is_empty()
        && !file.ends_with([' ', '.'])
        && !file.contains(['/', '\\', ':', '*', '?', '"', '<', '>', '|'])
        && !file.chars().any(|c| c.is_ascii_control())
        && !matches!(stem.as_str(), "CON" | "PRN" | "AUX" | "NUL")
        && !["COM", "LPT"].iter().any(|prefix| {
            stem.strip_prefix(prefix).is_some_and(|n| {
                matches!(
                    n,
                    "1" | "2" | "3" | "4" | "5" | "6" | "7" | "8" | "9" | "¹" | "²" | "³"
                )
            })
        })
}

#[test]
fn portable_names() {
    assert!(local("media/山 и лес.wav"));
    for file in [
        "../bad", r"..\bad", "NUL.wav", "com1.mp3", "x:stream", "a.", "b ", "a?b",
    ] {
        assert!(!local(&format!("media/{file}")));
    }
}

pub fn attach(input: &mut Value, data: &Path) -> Result<Option<tempfile::TempPath>> {
    if input["op"] != "save" {
        return Ok(None);
    }
    let name = input["audio"].as_str().unwrap_or("").trim();
    if name.is_empty() {
        return Ok(None);
    }
    let path = Path::new(name);
    if name.starts_with("media/") {
        ensure!(
            local(name) && data.join(name).is_file(),
            "Missing collection audio"
        );
        return Ok(None);
    }
    ensure!(
        path.is_absolute() && path.is_file(),
        "Select a local audio file"
    );
    let ext = path
        .extension()
        .and_then(|s| s.to_str())
        .unwrap_or("")
        .to_ascii_lowercase();
    ensure!(
        matches!(
            ext.as_str(),
            "wav" | "ogg" | "opus" | "flac" | "mp3" | "m4a" | "aac"
        ),
        "Unsupported audio extension"
    );
    let dir = data.join("media");
    fs::create_dir_all(&dir)?;
    if path.parent() == Some(dir.as_path())
        && local(&format!(
            "media/{}",
            path.file_name().unwrap().to_string_lossy()
        ))
    {
        input["audio"] = json!(format!(
            "media/{}",
            path.file_name().unwrap().to_string_lossy()
        ));
        return Ok(None);
    }
    let mut bytes = Vec::new();
    fs::File::open(path)?
        .take(MAX + 1)
        .read_to_end(&mut bytes)?;
    ensure!(
        !bytes.is_empty() && bytes.len() <= MAX as usize,
        "Audio must be nonempty and at most 32 MiB"
    );
    let mut tmp = tempfile::Builder::new()
        .prefix("clip-")
        .suffix(&format!(".{ext}"))
        .tempfile_in(dir)?;
    tmp.write_all(&bytes)?;
    tmp.as_file().sync_all()?;
    input["audio"] = json!(format!(
        "media/{}",
        tmp.path().file_name().unwrap().to_string_lossy()
    ));
    Ok(Some(tmp.into_temp_path()))
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn portable_audio_and_cleanup() -> Result<()> {
        let dir = tempfile::tempdir()?;
        let file = dir.path().join("sample.wav");
        fs::write(&file, b"example")?;
        let mut input = json!({"op":"save","audio":file});
        let mut failed = input.clone();
        drop(attach(&mut failed, dir.path())?);
        assert!(!dir.path().join(failed["audio"].as_str().unwrap()).exists());
        let audio = attach(&mut input, dir.path())?.unwrap().keep()?;
        fs::remove_file(file)?;
        assert_eq!(fs::read(audio)?, b"example");
        assert!(attach(&mut input, dir.path())?.is_none());
        input["audio"] = json!("media/../collection.db");
        assert!(attach(&mut input, dir.path()).is_err());
        Ok(())
    }
}
