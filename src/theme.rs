use super::*;
pub fn scheme_path() -> Option<PathBuf> {
    // Demo data is temporary, but the desktop palette belongs to the session.
    match platform::setting_os("SCHEME") {
        Some(path) if path.is_empty() => None,
        Some(path) => Some(path.into()),
        None if cfg!(windows) => None,
        None => Some(xdg_base("XDG_STATE_HOME", ".local/state").join("caelestia/scheme.json")),
    }
}

pub fn colours() -> Value {
    let Some(path) = scheme_path() else {
        return json!({});
    };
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
        "onPrimary",
        "primaryContainer",
        "onPrimaryContainer",
        "outlineVariant",
        "surfaceContainerLowest",
        "surfaceContainerHigh",
        "surfaceContainerHighest",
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
    if out == json!({}) {
        return out;
    }
    // Raw cached schemes do not include the mode field.
    let light = match value["mode"].as_str() {
        Some("light") => true,
        Some("dark") => false,
        _ => matches!((out["surface"].as_str(), out["onSurface"].as_str()),
                      (Some(bg), Some(fg)) if luminance(bg) > luminance(fg)),
    };
    if light {
        for (key, fallback) in [
            ("surface", "#fcfaff"),
            ("surfaceContainerLowest", "#ffffff"),
            ("surfaceContainerLow", "#f6f4fb"),
            ("surfaceContainer", "#f0eef5"),
            ("surfaceContainerHigh", "#ebe8ef"),
            ("surfaceContainerHighest", "#e4e1e9"),
            ("onSurface", "#1c1b20"),
            ("onSurfaceVariant", "#49464f"),
            ("primary", "#554579"),
            ("onPrimary", "#ffffff"),
            ("primaryContainer", "#e9dfff"),
            ("onPrimaryContainer", "#35275b"),
            ("outlineVariant", "#c9c5d0"),
        ] {
            if out[key].is_null() {
                out[key] = json!(fallback);
            }
        }
    }
    let colour = |key: &str, fallback: &str| luminance(out[key].as_str().unwrap_or(fallback));
    let surfaces = [
        colour("surface", "#121116"),
        colour("surfaceContainer", "#201f27"),
        colour("surfaceContainerLow", "#1a191f"),
        colour("surfaceContainerLowest", "#16151c"),
        colour("surfaceContainerHigh", "#302a40"),
        colour("surfaceContainerHighest", "#34303e"),
    ];
    let readable = |ink: f64, paper: f64| {
        let (bright, dark) = if light { (paper, ink) } else { (ink, paper) };
        (bright + 0.05) / (dark + 0.05) >= 4.5
    };
    for ink in [
        colour("primary", "#c7b9fc"),
        colour("onSurface", "#eeeaf5"),
        colour("onSurfaceVariant", "#aaa5b8"),
    ] {
        if surfaces.iter().any(|&bg| !readable(ink, bg)) {
            return json!({});
        }
    }
    if !readable(colour("primary", "#c7b9fc"), colour("onPrimary", "#271f3e")) {
        return json!({});
    }
    // Material containers may invert polarity even within the same mode.
    let a = colour("onPrimaryContainer", "#eeeaf5");
    let b = colour("primaryContainer", "#403653");
    if (a.max(b) + 0.05) / (a.min(b) + 0.05) < 4.5 {
        if light {
            out["primaryContainer"] = json!("#e9dfff");
            out["onPrimaryContainer"] = json!("#35275b");
        } else {
            out.as_object_mut().unwrap().remove("primaryContainer");
            out.as_object_mut().unwrap().remove("onPrimaryContainer");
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

#[test]
fn extended_palette_contrast() {
    let mut scheme = json!({"surfaceContainerHigh":"242424","primaryContainer":"333333",
        "onPrimaryContainer":"eeeeee","onPrimary":"222222","outlineVariant":"545454"});
    assert_eq!(palette(&scheme)["outlineVariant"], "#545454");
    assert_eq!(palette(&scheme)["primaryContainer"], "#333333");
    scheme["primaryContainer"] = json!("dddddd");
    assert!(palette(&scheme).get("primaryContainer").is_none());
    scheme["onPrimary"] = json!("ffffff");
    assert_eq!(palette(&scheme), json!({}));
}

#[test]
fn light_scheme_and_cached_colours() {
    let c = json!({"surface":"fffaff","onSurface":"53251b","primary":"9d4240",
        "onPrimary":"fff7f6","primaryContainer":"ffaba7","onPrimaryContainer":"702021"});
    let result = palette(&json!({"mode":"light","colours":c}));
    assert_eq!(result, palette(&c));
    assert_eq!(result["surface"], "#fffaff");
    assert_eq!(result["primaryContainer"], "#ffaba7");
    assert_eq!(result["surfaceContainerLowest"], "#ffffff");
    assert_eq!(
        palette(&json!({"mode":"light","colours":{"onSurface":"eeeeee"}})),
        json!({})
    );
}

// Preserve the system hue while meeting the same contrast checks as file themes.
pub fn system(light: bool, accent: &str) -> Value {
    let rgb = accent
        .strip_prefix('#')
        .filter(|s| s.len() == 6 && s.bytes().all(|b| b.is_ascii_hexdigit()))
        .and_then(|s| u32::from_str_radix(s, 16).ok())
        .unwrap_or(0x8070c0);
    for step in 0..=20 {
        let mix = |shift: u32| {
            (((rgb >> shift) & 255u32) * (20 - step) + if light { 0 } else { 255 * step }) / 20
        };
        let primary = format!("#{:02x}{:02x}{:02x}", mix(16), mix(8), mix(0));
        let result = palette(&json!({"mode":if light {"light"} else {"dark"},"primary":primary}));
        if result["primary"].is_string() {
            return result;
        }
    }
    json!({})
}

#[test]
fn native_colours() {
    for light in [true, false] {
        for accent in ["#ffffff", "#000000", "#0078d4", "invalid"] {
            let p = system(light, accent);
            assert!(p["primary"].is_string());
            assert_eq!(p["surface"].is_string(), light);
        }
    }
}
