use super::*;
pub fn colours() -> Value {
    if DEMO.get().is_some() {
        return json!({});
    }
    let path = env::var_os("KIOKU_SCHEME")
        .map(PathBuf::from)
        .unwrap_or_else(|| {
            root("XDG_STATE_HOME", ".local/state")
                .with_file_name("caelestia")
                .join("scheme.json")
        });
    let Ok(data) = fs::read(path) else {
        return json!({});
    };
    let Ok(value) = serde_json::from_slice::<Value>(&data) else {
        return json!({});
    };
    let map = value
        .get("colours")
        .or_else(|| value.get("colors"))
        .unwrap_or(&value);
    let mut out = json!({});
    for key in [
        "primary",
        "surface",
        "surfaceContainer",
        "surfaceContainerLow",
        "onSurface",
        "onSurfaceVariant",
    ] {
        if let Some(hex) = map[key].as_str() {
            let h = hex.trim_start_matches('#');
            if h.len() == 6 && h.bytes().all(|b| b.is_ascii_hexdigit()) {
                out[key] = json!(format!("#{h}"))
            }
        }
    }
    // Avoid mixing a light theme with dark-only secondary surfaces.
    if let Some(bg) = out["surface"].as_str()
        && u8::from_str_radix(&bg[1..3], 16).unwrap() > 128
    {
        return json!({});
    }
    out
}
