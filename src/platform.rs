use std::{env, path::PathBuf, process::Command};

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
        let exe = env::current_exe().expect("Cannot locate Kioku");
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
    let path = absolute("KIOKU_PYTHON").unwrap_or_else(|| {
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
