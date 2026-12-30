//! Optional local resources, separate from the collection and its backups.
use super::*;
use rusqlite::OpenFlags;
use std::{
    path::Path,
    process::{Command, Stdio},
    sync::{
        Mutex,
        atomic::{AtomicBool, Ordering},
    },
    time::Duration,
};

struct Pack {
    id: &'static str,
    group: &'static str,
    title: &'static str,
    size: &'static str,
    files: &'static [(&'static str, &'static str)],
}
const WORDS: &[(&str, &str)] = &[
    ("JMdict.gz", "https://www.edrdg.org/pub/Nihongo/JMdict.gz"),
    (
        "ruby.zip",
        "https://github.com/Doublevil/JmdictFurigana/releases/download/2.3.1%2B2026-11-25/JmdictFurigana.json.zip",
    ),
];
const VOICES: &[(&str, &str)] = &[(
    "voices.zip",
    "https://codeload.github.com/tofugu/japanese-vocabulary-pronunciation-audio/zip/9725e0e7d628ab616e8b14e126d3daa33eba8d36",
)];
const CATALOG: &[Pack] = &[
    Pack {
        id: "words",
        group: "words",
        title: "JMdict · Full",
        size: "27 MiB",
        files: WORDS,
    },
    Pack {
        id: "common",
        group: "words",
        title: "JMdict · Common words",
        size: "27 MiB",
        files: WORDS,
    },
    Pack {
        id: "examples",
        group: "examples",
        title: "JMdict + Tanaka",
        size: "24 MiB",
        files: &[
            (
                "examples.gz",
                "https://www.edrdg.org/pub/Nihongo/JMdict_e_examp.gz",
            ),
            (
                "tanaka.gz",
                "https://www.edrdg.org/pub/Nihongo/examples.utf.gz",
            ),
        ],
    },
    Pack {
        id: "kanji",
        group: "kanji",
        title: "KANJIDIC2 + KanjiVG",
        size: "20 MiB",
        files: &[
            (
                "kanji.gz",
                "https://www.edrdg.org/kanjidic/kanjidic2.xml.gz",
            ),
            (
                "svg.zip",
                "https://github.com/KanjiVG/kanjivg/releases/download/r20260714/kanjivg-20260714-main.zip",
            ),
            (
                "kanji.json",
                "https://raw.githubusercontent.com/davidluzgouveia/kanji-data/master/kanji.json",
            ),
        ],
    },
    Pack {
        id: "pitch",
        group: "pitch",
        title: "Kanjium",
        size: "3 MiB",
        files: &[(
            "accents.txt",
            "https://raw.githubusercontent.com/mifunetoshiro/kanjium/master/data/source_files/raw/accents.txt",
        )],
    },
    Pack {
        id: "mp3",
        group: "audio",
        title: "Tofugu · MP3",
        size: "233 MiB",
        files: VOICES,
    },
    Pack {
        id: "ogg",
        group: "audio",
        title: "Tofugu · Ogg",
        size: "233 MiB",
        files: VOICES,
    },
];

fn pack(id: &str) -> Result<&'static Pack> {
    CATALOG
        .iter()
        .find(|p| p.id == id)
        .ok_or_else(|| anyhow::anyhow!("Unknown resource"))
}
fn filename(group: &str) -> &'static str {
    match group {
        "words" => "words.sqlite3",
        "examples" => "examples.sqlite3",
        "kanji" => "kanji.sqlite3",
        _ => "pronunciation.sqlite3",
    }
}

struct Store {
    root: PathBuf,
    external: Option<PathBuf>,
}
impl Store {
    fn current() -> Self {
        Self {
            root: platform::dictionary(&xdg_base("XDG_DATA_HOME", ".local/share")),
            external: platform::setting_os("DICTIONARY").map(PathBuf::from),
        }
    }
    fn choices(&self) -> Result<Value> {
        match fs::read(self.root.join("selection.json")) {
            Ok(bytes) => {
                let v: Value = serde_json::from_slice(&bytes)?;
                ensure!(v.is_object(), "Invalid resource selection");
                Ok(v)
            }
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(json!({})),
            Err(e) => Err(e.into()),
        }
    }
    fn save(&self, v: &Value) -> Result<()> {
        let f = tempfile::NamedTempFile::new_in(&self.root)?;
        serde_json::to_writer(f.as_file(), v)?;
        f.as_file().sync_all()?;
        f.persist(self.root.join("selection.json"))?;
        Ok(())
    }
    fn folder(&self, p: &Pack) -> PathBuf {
        self.root.join("packs").join(p.id)
    }
    fn legacy(&self, p: &Pack) -> Option<PathBuf> {
        if matches!(p.id, "common" | "ogg") {
            return None;
        }
        let base = self.root.join(filename(p.group));
        if p.id == "mp3" && self.root.join("audio.sqlite3").is_file() {
            return Some(self.root.join("audio.sqlite3"));
        }
        if !base.is_file() {
            return None;
        }
        if p.id == "mp3" {
            // The folder may also contain unrelated, manually added recordings.
            let voices = fs::read_dir(self.root.join("voices")).ok()?;
            if !voices
                .flatten()
                .any(|e| valid_clip(&e.file_name().to_string_lossy()))
            {
                return None;
            }
        }
        Some(base)
    }
    fn installed(&self, p: &Pack) -> Option<PathBuf> {
        let file = self.folder(p).join(filename(p.group));
        if file.is_file() {
            Some(file)
        } else {
            self.legacy(p)
        }
    }
    fn selected(&self, choices: &Value, group: &str) -> Option<&'static Pack> {
        CATALOG.iter().find(|p| {
            p.group == group
                && choices[group].as_str().is_none_or(|id| p.id == id)
                && self.installed(p).is_some()
        })
    }
    fn catalog(&self) -> Result<Value> {
        if let Some(path) = &self.external {
            return Ok(json!({"external":path,"packs":[]}));
        }
        let choices = self.choices()?;
        let mut rows = Vec::new();
        for p in CATALOG {
            let file = self.installed(p);
            let mut size = file
                .as_ref()
                .and_then(|f| f.metadata().ok())
                .map_or(0, |m| m.len());
            if p.group == "audio"
                && let Some(path) = &file
            {
                if self.legacy(p).as_ref() == Some(path) && path.ends_with("pronunciation.sqlite3")
                {
                    size = 0
                }
                if let Ok(files) = fs::read_dir(path.with_file_name("voices")) {
                    size += files
                        .flatten()
                        .filter(|e| valid_clip(&e.file_name().to_string_lossy()))
                        .filter_map(|e| e.metadata().ok())
                        .map(|m| m.len())
                        .sum::<u64>();
                }
            }
            rows.push(json!({"id":p.id,"group":p.group,"title":p.title,"download":p.size,
                "installed":file.is_some(),"size":size,"active":self.selected(&choices,p.group).is_some_and(|x|x.id==p.id)}));
        }
        Ok(json!({"packs":rows}))
    }
    fn change(&self, q: &Value) -> Result<Value> {
        let action = q["action"].as_str().unwrap_or("");
        if action == "list" {
            return self.catalog();
        }
        ensure!(
            self.external.is_none(),
            "Custom dictionary paths are read-only"
        );
        let p = pack(q["id"].as_str().unwrap_or(""))?;
        let base = self.root.join("packs");
        ensure!(
            !self.root.is_symlink() && !base.is_symlink() && !self.folder(p).is_symlink(),
            "Unsafe resource path"
        );
        fs::create_dir_all(&base)?;
        let lock = fs::File::options()
            .write(true)
            .create(true)
            .truncate(false)
            .open(base.join(".lock"))?;
        lock.try_lock()
            .map_err(|_| anyhow::anyhow!("Another resource operation is running"))?;
        let mut choices = self.choices()?;
        let active = self.selected(&choices, p.group).map(|p| p.id);
        match action {
            "use" | "off" => {
                ensure!(self.installed(p).is_some(), "Resource not installed");
                choices[p.group] = json!(if action == "use" { p.id } else { "off" });
            }
            "download" => {
                ensure!(self.installed(p).is_none(), "Already installed");
                let words = self
                    .selected(&choices, "words")
                    .and_then(|x| self.installed(x));
                if p.id == "kanji" {
                    ensure!(
                        words.is_some(),
                        "Enable a word dictionary first to build related vocabulary."
                    )
                }
                install(self, p, words.as_deref())?;
                choices[p.group] = json!(active.unwrap_or(p.id));
            }
            "remove" => {
                ensure!(q["confirm"] == true, "Confirm removal first");
                self.remove(p)?;
                if active == Some(p.id) {
                    choices[p.group] = json!("off");
                }
            }
            _ => bail!("Invalid resource operation"),
        }
        self.save(&choices)?;
        self.catalog()
    }

    fn remove(&self, p: &Pack) -> Result<()> {
        let file = self
            .installed(p)
            .ok_or_else(|| anyhow::anyhow!("Not installed"))?;
        ensure!(!file.is_symlink(), "Cannot remove linked resources");
        if file.starts_with(self.folder(p)) {
            let dir = self.folder(p);
            ensure!(
                fs::read_to_string(dir.join(".meguri")).or_else(|e| {
                    if e.kind() == std::io::ErrorKind::NotFound {
                        fs::read_to_string(dir.join(".kioku"))
                    } else {
                        Err(e)
                    }
                })? == p.id,
                "Not a managed resource"
            );
            let trash = tempfile::tempdir_in(self.root.join("packs"))?;
            fs::rename(dir, trash.path().join("removed"))?;
            trash.close()?;
            return Ok(());
        }
        // Older versions shared one index for pitch and MP3. Preserve the other half.
        let db = Connection::open_with_flags(&file, OpenFlags::SQLITE_OPEN_READ_ONLY)?;
        validate(&db, p)?;
        if p.id == "pitch"
            && self.legacy(pack("mp3")?).as_ref() == Some(&file)
            && !self.root.join("audio.sqlite3").exists()
        {
            let tmp = tempfile::NamedTempFile::new_in(&self.root)?;
            let mut dst = Connection::open(tmp.path())?;
            dst.execute_batch("CREATE TABLE pronunciation(word,kana,pitches,voice,PRIMARY KEY(word,kana)) WITHOUT ROWID;")?;
            let tx = dst.transaction()?;
            let mut query =
                db.prepare("SELECT word,kana,voice FROM pronunciation WHERE voice!=''")?;
            let mut rows = query.query([])?;
            while let Some(row) = rows.next()? {
                tx.execute(
                    "INSERT INTO pronunciation VALUES(?,?,'[]',?)",
                    params![
                        row.get::<_, String>(0)?,
                        row.get::<_, String>(1)?,
                        row.get::<_, String>(2)?
                    ],
                )?;
            }
            tx.commit()?;
            drop(dst);
            tmp.persist_noclobber(self.root.join("audio.sqlite3"))?;
        }
        if p.id == "mp3" {
            let dir = self.root.join("voices");
            ensure!(!dir.is_symlink(), "Cannot remove linked audio");
            let mut query =
                db.prepare("SELECT DISTINCT voice FROM pronunciation WHERE voice!=''")?;
            let names = query
                .query_map([], |r| r.get::<_, String>(0))?
                .collect::<rusqlite::Result<Vec<_>>>()?;
            for name in names.into_iter().filter(|s| valid_clip(s)) {
                let path = dir.join(name);
                if path.is_file() {
                    fs::remove_file(path)?;
                }
            }
            let _ = fs::remove_dir(dir);
            if file.ends_with("pronunciation.sqlite3") {
                return Ok(());
            }
        }
        drop(db);
        fs::remove_file(file)?;
        Ok(())
    }
}

pub fn valid_clip(name: &str) -> bool {
    name.strip_suffix(".mp3")
        .or_else(|| name.strip_suffix(".ogg"))
        .is_some_and(|id| id.len() == 64 && id.bytes().all(|b| b.is_ascii_hexdigit()))
}
pub fn source(group: &str) -> Option<PathBuf> {
    let s = Store::current();
    if let Some(path) = s.external {
        return Some(if group == "words" {
            path
        } else {
            path.with_file_name(filename(group))
        });
    }
    s.installed(s.selected(&s.choices().ok()?, group)?)
}

fn validate(db: &Connection, p: &Pack) -> Result<()> {
    let query = match p.group {
        "words" => "SELECT word,kana,ruby,en,ru FROM words JOIN terms USING(id) LIMIT 1",
        "examples" => "SELECT word,kana,meaning,jp,en FROM examples LIMIT 1",
        "kanji" => "SELECT summary,details FROM glyphs JOIN terms USING(symbol) LIMIT 1",
        "audio" => "SELECT word,kana,voice FROM pronunciation WHERE voice!='' LIMIT 1",
        _ => "SELECT word,kana,pitches FROM pronunciation WHERE pitches!='[]' LIMIT 1",
    };
    db.query_row(query, [], |_| Ok(()))?;
    Ok(())
}

static STATUS: Mutex<String> = Mutex::new(String::new());
static CANCEL: AtomicBool = AtomicBool::new(false);
fn status(msg: String) {
    *STATUS.lock().unwrap() = msg;
}
pub fn progress(cancel: bool) -> String {
    if cancel {
        CANCEL.store(true, Ordering::Relaxed);
    }
    STATUS.lock().unwrap().clone()
}
pub fn request(q: &Value) -> Result<Value> {
    CANCEL.store(false, Ordering::Relaxed);
    status("Checking resources…".into());
    let result = Store::current().change(q);
    status(String::new());
    result
}

fn run_step(cmd: &mut Command, folder: &Path, label: &str, download: Option<&Path>) -> Result<()> {
    status(label.into());
    let log = tempfile::tempfile_in(folder)?;
    let mut child = cmd
        .current_dir(folder)
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(log.try_clone()?)
        .spawn()
        .map_err(|e| {
            anyhow::anyhow!(
                "Could not start {}: {e}",
                cmd.get_program().to_string_lossy()
            )
        })?;
    loop {
        if CANCEL.load(Ordering::Relaxed) {
            let _ = child.kill();
            let _ = child.wait();
            bail!("Download cancelled")
        }
        if let Some(result) = child.try_wait()? {
            if result.success() {
                return Ok(());
            }
            use std::io::{Read, Seek};
            let mut out = String::new();
            let mut log = log;
            log.rewind()?;
            log.take(16384).read_to_string(&mut out)?;
            bail!(
                "{label}: {}",
                out.lines().last().unwrap_or("Operation failed")
            )
        }
        if let Some(file) = download
            && let Ok(m) = file.metadata()
        {
            status(format!("{label} · {:.1} MiB", m.len() as f64 / 1048576.));
        }
        std::thread::sleep(Duration::from_millis(150));
    }
}

fn install(store: &Store, p: &Pack, words: Option<&Path>) -> Result<()> {
    let temp = tempfile::tempdir_in(store.root.join("packs"))?;
    let dir = temp.path();
    for (index, (name, url)) in p.files.iter().enumerate() {
        let path = dir.join(name);
        let label = format!("Downloading {name} ({}/{})", index + 1, p.files.len());
        run_step(
            platform::curl().args([
                "-q",
                "--fail",
                "--silent",
                "--show-error",
                "--location",
                "--proto",
                "=https",
                "--proto-redir",
                "=https",
                "--max-filesize",
                "335544320",
                "--connect-timeout",
                "20",
                "--max-time",
                "900",
                "--retry",
                "2",
                "--output",
                name,
                url,
            ]),
            dir,
            &label,
            Some(&path),
        )?;
    }
    build_pack(store, p, words, dir)
}

fn build_pack(store: &Store, p: &Pack, words: Option<&Path>, dir: &Path) -> Result<()> {
    let out = dir.join("result");
    fs::create_dir(&out)?;
    for (name, code) in [
        (
            "build-dictionary.py",
            include_str!("../scripts/build-dictionary.py"),
        ),
        (
            "build-examples.py",
            include_str!("../scripts/build-examples.py"),
        ),
        ("build-kanji.py", include_str!("../scripts/build-kanji.py")),
        (
            "build-pronunciation.py",
            include_str!("../scripts/build-pronunciation.py"),
        ),
    ] {
        fs::write(dir.join(name), code)?;
    }
    let mut cmd = platform::python();
    match p.id {
        "words" | "common" => {
            cmd.args([
                "build-dictionary.py",
                "JMdict.gz",
                "ruby.zip",
                "result/words.sqlite3",
            ]);
            if p.id == "common" {
                cmd.arg("--common");
            }
        }
        "examples" => {
            cmd.args([
                "build-examples.py",
                "examples.gz",
                "tanaka.gz",
                "result/examples.sqlite3",
            ]);
        }
        "kanji" => {
            fs::copy(
                words.ok_or_else(|| anyhow::anyhow!("Missing dictionary"))?,
                dir.join("words.sqlite3"),
            )?;
            cmd.args([
                "build-kanji.py",
                "kanji.gz",
                "svg.zip",
                "words.sqlite3",
                "kanji.json",
            ]);
        }
        "pitch" => {
            cmd.args(["build-pronunciation.py", "accents.txt", "result"]);
        }
        "ogg" | "mp3" => {
            fs::write(dir.join("empty.txt"), "")?;
            cmd.args([
                "build-pronunciation.py",
                "empty.txt",
                "result",
                "--audio",
                "voices.zip",
                "--format",
                p.id,
            ]);
        }
        _ => bail!("Unknown format"),
    }
    run_step(&mut cmd, dir, "Building the offline index", None)?;
    if p.id == "kanji" {
        fs::rename(dir.join("kanji.sqlite3"), out.join("kanji.sqlite3"))?;
    }
    let db = Connection::open_with_flags(
        out.join(filename(p.group)),
        OpenFlags::SQLITE_OPEN_READ_ONLY,
    )?;
    validate(&db, p)?;
    ensure!(
        db.query_row("PRAGMA quick_check", [], |r| r.get::<_, String>(0))? == "ok",
        "Index verification failed"
    );
    drop(db);
    fs::write(out.join(".meguri"), p.id)?;
    ensure!(
        !store.folder(p).exists(),
        "Resource directory already exists"
    );
    ensure!(!CANCEL.load(Ordering::Relaxed), "Download cancelled");
    fs::rename(out, store.folder(p))?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    fn store(dir: &tempfile::TempDir) -> Store {
        Store {
            root: dir.path().to_path_buf(),
            external: None,
        }
    }
    #[test]
    fn old_audio_survives_pitch_removal() -> Result<()> {
        let tmp = tempfile::tempdir()?;
        let s = store(&tmp);
        let path = s.root.join("pronunciation.sqlite3");
        let clip = format!("{}.mp3", "a".repeat(64));
        fs::create_dir(s.root.join("voices"))?;
        fs::write(s.root.join("voices").join(&clip), "fixture")?;
        let db = Connection::open(&path)?;
        db.execute_batch("CREATE TABLE pronunciation(word,kana,pitches,voice);")?;
        db.execute(
            "INSERT INTO pronunciation VALUES('橋','はし','[2]',?)",
            [&clip],
        )?;
        drop(db);
        ensure!(s.change(&json!({"action":"remove","id":"pitch"})).is_err());
        s.change(&json!({"action":"remove","id":"pitch","confirm":true}))?;
        assert!(!path.exists());
        let index = s.installed(pack("mp3")?).unwrap();
        assert_eq!(
            Connection::open(&index)?
                .query_row("SELECT voice FROM pronunciation", [], |r| r
                    .get::<_, String>(0))?,
            clip
        );
        s.change(&json!({"action":"remove","id":"mp3","confirm":true}))?;
        assert!(!index.exists());
        assert!(!s.root.join("voices").join(clip).exists());
        Ok(())
    }

    #[test]
    fn old_pitch_and_unrelated_files_survive_audio_removal() -> Result<()> {
        let tmp = tempfile::tempdir()?;
        let s = store(&tmp);
        let path = s.root.join("pronunciation.sqlite3");
        let clip = format!("{}.mp3", "b".repeat(64));
        let voices = s.root.join("voices");
        fs::create_dir(&voices)?;
        fs::write(voices.join(&clip), b"audio")?;
        fs::write(voices.join("personal.mp3"), b"keep")?;
        let db = Connection::open(&path)?;
        db.execute_batch("CREATE TABLE pronunciation(word,kana,pitches,voice);")?;
        db.execute(
            "INSERT INTO pronunciation VALUES('橋','はし','[2]',?)",
            [&clip],
        )?;
        drop(db);
        s.change(&json!({"action":"remove","id":"mp3","confirm":true}))?;
        assert!(s.installed(pack("mp3")?).is_none());
        assert_eq!(s.installed(pack("pitch")?).unwrap(), path);
        assert!(!voices.join(clip).exists());
        s.change(&json!({"action":"remove","id":"pitch","confirm":true}))?;
        assert_eq!(fs::read(voices.join("personal.mp3"))?, b"keep");
        assert!(!s.root.join("audio.sqlite3").exists());
        Ok(())
    }

    #[test]
    fn failed_build_does_not_replace_active_pack() -> Result<()> {
        let tmp = tempfile::tempdir()?;
        let s = store(&tmp);
        fs::create_dir(s.root.join("packs"))?;
        let dir = tempfile::tempdir_in(s.root.join("packs"))?;
        fs::write(s.root.join("words.sqlite3"), b"existing")?;
        fs::write(dir.path().join("ruby.zip"), b"broken")?;
        assert!(build_pack(&s, pack("common")?, None, dir.path()).is_err());
        assert!(!s.folder(pack("common")?).exists());
        assert_eq!(s.selected(&s.choices()?, "words").unwrap().id, "words");
        Ok(())
    }

    #[test]
    fn selection_is_persistent_and_scoped() -> Result<()> {
        let tmp = tempfile::tempdir()?;
        let s = store(&tmp);
        fs::write(s.root.join("words.sqlite3"), "original")?;
        let common = pack("common")?;
        fs::create_dir_all(s.folder(common))?;
        fs::write(s.folder(common).join("words.sqlite3"), "compact")?;
        fs::write(s.folder(common).join(".kioku"), "common")?;
        s.change(&json!({"action":"use","id":"common"}))?;
        assert_eq!(
            store(&tmp).selected(&s.choices()?, "words").unwrap().id,
            "common"
        );
        s.change(&json!({"action":"off","id":"common"}))?;
        assert!(s.selected(&s.choices()?, "words").is_none());
        s.change(&json!({"action":"use","id":"words"}))?;
        s.change(&json!({"action":"remove","id":"common","confirm":true}))?;
        assert_eq!(s.selected(&s.choices()?, "words").unwrap().id, "words");
        assert!(
            s.change(&json!({"action":"remove","id":"../words","confirm":true}))
                .is_err()
        );
        assert!(s.change(&json!({"action":"use","id":"common"})).is_err());
        assert_eq!(
            fs::read_to_string(s.root.join("words.sqlite3"))?,
            "original"
        );
        Ok(())
    }

    #[test]
    #[ignore = "downloads external resources into an isolated folder"]
    fn online_catalog() -> Result<()> {
        let tmp = tempfile::tempdir()?;
        let s = store(&tmp);
        for id in env::var("MEGURI_TEST_PACKS")
            .unwrap_or("pitch".into())
            .split(',')
        {
            println!("Testing {id}");
            s.change(&json!({"action":"download","id":id}))?;
            assert!(s.installed(pack(id)?).is_some());
        }
        Ok(())
    }
}
