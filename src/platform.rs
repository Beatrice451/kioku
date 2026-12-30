use std::{
    env,
    ffi::OsString,
    path::{Path, PathBuf},
    process::Command,
};

// Keep existing profiles in place. Never overwrite or merge two collections.
pub fn profile(base: &Path, config: bool) -> PathBuf {
    let current = base.join("meguri-srs");
    let previous = base.join("kioku");
    let marker = if config {
        "config.toml"
    } else {
        "collection.db"
    };
    if !current.join(marker).exists() && previous.join(marker).is_file() {
        previous
    } else {
        current
    }
}

pub fn dictionary(base: &Path) -> PathBuf {
    let current = base.join("meguri-srs-dictionary");
    let previous = base.join("kioku-dictionary");
    if !current.exists() && previous.is_dir() {
        previous
    } else {
        current
    }
}

pub fn setting_os(name: &str) -> Option<OsString> {
    env::var_os(format!("MEGURI_{name}")).or_else(|| env::var_os(format!("KIOKU_{name}")))
}

pub fn setting(name: &str) -> Option<String> {
    setting_os(name)?.into_string().ok()
}

#[test]
fn previous_profiles_remain_in_place() -> std::io::Result<()> {
    use std::fs;
    let temp = tempfile::tempdir()?;
    let base = temp.path();
    let new = base.join("meguri-srs");
    let old = base.join("kioku");
    fs::create_dir(&old)?;
    fs::create_dir(&new)?;
    for (config, marker) in [(false, "collection.db"), (true, "config.toml")] {
        assert_eq!(profile(base, config), new);
        fs::write(old.join(marker), "old")?;
        assert_eq!(profile(base, config), old);
        fs::write(new.join(marker), "new")?;
        assert_eq!(profile(base, config), new);
        assert_eq!(fs::read(old.join(marker))?, b"old");
    }
    let packs = base.join("meguri-srs-dictionary");
    let legacy = base.join("kioku-dictionary");
    assert_eq!(dictionary(base), packs);
    fs::create_dir(&legacy)?;
    assert_eq!(dictionary(base), legacy);
    fs::create_dir(&packs)?;
    assert_eq!(dictionary(base), packs);
    Ok(())
}

fn absolute(key: &str) -> Option<PathBuf> {
    env::var_os(key)
        .map(PathBuf::from)
        .filter(|p| p.is_absolute())
}

pub fn base(key: &str, default: &str) -> PathBuf {
    if let Some(path) = absolute(key) {
        return path;
    }
    #[cfg(windows)]
    {
        let _ = default;
        let exe = env::current_exe().expect("Cannot locate Meguri");
        let dir = exe.parent().unwrap();
        let config = key == "XDG_CONFIG_HOME";
        if dir.join("portable.flag").is_file() {
            return dir
                .join("profile")
                .join(if config { "config" } else { "data" });
        }
        absolute(if config { "APPDATA" } else { "LOCALAPPDATA" }).unwrap_or_else(|| {
            absolute("USERPROFILE")
                .expect("Missing Windows user profile")
                .join("AppData")
                .join(if config { "Roaming" } else { "Local" })
        })
    }
    #[cfg(not(windows))]
    absolute("HOME")
        .expect("Missing home directory")
        .join(default)
}

fn helper(path: PathBuf) -> Command {
    #[cfg(windows)]
    {
        use std::os::windows::process::CommandExt;
        let mut cmd = Command::new(path);
        cmd.creation_flags(0x08000000); // CREATE_NO_WINDOW
        cmd
    }
    #[cfg(not(windows))]
    Command::new(path)
}

pub fn python() -> Command {
    let path = setting_os("PYTHON")
        .map(PathBuf::from)
        .filter(|p| p.is_absolute())
        .unwrap_or_else(|| {
            #[cfg(windows)]
            {
                let bundled = env::current_exe()
                    .unwrap()
                    .with_file_name("python")
                    .join("python.exe");
                if bundled.is_file() {
                    return bundled;
                }
                "python.exe".into()
            }
            #[cfg(not(windows))]
            "python3".into()
        });
    let mut command = helper(path);
    command.args(["-I", "-X", "utf8"]);
    command
}

pub fn curl() -> Command {
    #[cfg(windows)]
    let path = absolute("SystemRoot")
        .expect("Missing SystemRoot")
        .join("System32/curl.exe");
    #[cfg(not(windows))]
    let path = "curl".into();
    helper(path)
}
