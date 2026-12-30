// Optional local broker. The XDG runtime directory must be private to this user.
use super::*;
use std::{
    io::{BufRead, BufReader, Read, Write},
    os::unix::{
        fs::PermissionsExt,
        net::{UnixListener, UnixStream},
    },
    time::Duration,
};
fn socket() -> Result<PathBuf> {
    let dir = PathBuf::from(env::var("XDG_RUNTIME_DIR")?);
    ensure!(
        dir.is_absolute() && dir.metadata()?.permissions().mode() & 0o077 == 0,
        "Expected private XDG_RUNTIME_DIR"
    );
    Ok(dir.join("meguri-srs.sock"))
}
pub fn request(q: &Value) -> Result<Value> {
    if !env::args().any(|s| s == "--demo")
        && platform::setting("NO_DAEMON").as_deref() != Some("1")
        && let Ok(path) = socket()
        && path.exists()
    {
        let mut conn = match UnixStream::connect(path) {
            Ok(c) => c,
            Err(e) if e.kind() == std::io::ErrorKind::ConnectionRefused => return run(q),
            Err(e) => return Err(e.into()),
        };
        conn.set_read_timeout(Some(Duration::from_secs(300)))?;
        conn.set_write_timeout(Some(Duration::from_secs(5)))?;
        writeln!(conn, "{}", q)?;
        let reply: Value = serde_json::from_reader(BufReader::new(conn))?;
        if let Some(e) = reply["error"].as_str() {
            bail!("{}", e)
        }
        return Ok(reply);
    }
    run(q)
}
pub fn serve() -> Result<()> {
    let path = socket()?;
    let guard = fs::File::create(path.with_extension("lock"))?;
    guard.try_lock()?;
    if path.exists() {
        ensure!(UnixStream::connect(&path).is_err(), "Already running");
        fs::remove_file(&path)?;
    }
    let server = UnixListener::bind(&path)?;
    for conn in server.incoming() {
        let mut s = conn?;
        let _ = s.set_read_timeout(Some(Duration::from_secs(4)));
        let _ = s.set_write_timeout(Some(Duration::from_secs(4)));
        let mut line = String::new();
        if BufReader::new((&s).take(1_048_576))
            .read_line(&mut line)
            .is_err()
        {
            continue;
        }
        let result = serde_json::from_str(&line)
            .map_err(anyhow::Error::from)
            .and_then(|q| run(&q))
            .unwrap_or_else(|e| json!({"error":e.to_string()}));
        let _ = writeln!(s, "{}", result);
    }
    Ok(())
}
