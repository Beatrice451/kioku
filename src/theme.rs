use super::*;
pub fn colours() -> Value {
    if DEMO.get().is_some() && env::var_os("KIOKU_SCHEME").is_none() {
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
    palette(&value)
}

fn palette(value: &Value) -> Value {
    let map = value
        .get("colours")
        .or_else(|| value.get("colors"))
        .unwrap_or(value);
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
    // Secondary controls still use dark backgrounds. Reject the entire
    // palette if it would hide labels on either type of surface.
    let colour = |key: &str, fallback: &str| luminance(out[key].as_str().unwrap_or(fallback));
    let lightest = [
        colour("surface", "#121116"),
        colour("surfaceContainer", "#201f27"),
        colour("surfaceContainerLow", "#1a191f"),
        luminance("#221e30"),
    ]
    .into_iter()
    .fold(0.0, f64::max);
    for (key, fallback) in [
        ("primary", "#c7b9fc"),
        ("onSurface", "#eeeaf5"),
        ("onSurfaceVariant", "#aaa5b8"),
    ] {
        if (colour(key, fallback) + 0.05) / (lightest + 0.05) < 4.5 {
            return json!({});
        }
    }
    out
}

fn luminance(hex: &str) -> f64 {
    let channel = |offset| {
        let c = u8::from_str_radix(&hex[offset..offset + 2], 16).unwrap() as f64 / 255.;
        if c <= 0.04045 {
            c / 12.92
        } else {
            ((c + 0.055) / 1.055).powf(2.4)
        }
    };
    0.2126 * channel(1) + 0.7152 * channel(3) + 0.0722 * channel(5)
}

#[test]
fn dark_palette_formats_and_contrast() {
    let colours = json!({"primary":"abbcee","surface":"#121117","ignored":"abcabc"});
    for input in [
        colours.clone(),
        json!({"colors":colours}),
        json!({"colours":colours}),
    ] {
        assert_eq!(
            palette(&input),
            json!({"primary":"#abbcee","surface":"#121117"})
        );
    }
    for invalid in [
        json!({"primary":"@@@@@@"}),
        json!({"surface":"00ff00"}),
        json!({"onSurface":"121116"}),
        json!({"primary":"#123"}),
    ] {
        assert_eq!(palette(&invalid), json!({}));
    }
}
