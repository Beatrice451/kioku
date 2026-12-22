use super::*;
pub const DEFAULTS: [&str; 10] = ["Space", "1", "2", "3", "4", "Ctrl+Z", "E", "R", "Z", "Esc"];

pub fn validate(value: &Value) -> Result<Vec<String>> {
    let keys = value
        .as_array()
        .filter(|a| a.len() == DEFAULTS.len())
        .ok_or_else(|| anyhow::anyhow!("Expected ten review shortcuts"))?;
    let mut result = Vec::new();
    for key in keys {
        let s = key.as_str().unwrap_or_default();
        let base = s.strip_prefix("Ctrl+").unwrap_or(s);
        ensure!(
            matches!(base, "Space" | "Esc")
                || (base.len() == 1
                    && base
                        .bytes()
                        .all(|b| b.is_ascii_uppercase() || b.is_ascii_digit())),
            "Choose a letter, digit, Space or Esc, optionally with Ctrl"
        );
        ensure!(
            !matches!(s, "Ctrl+B" | "Ctrl+N" | "Ctrl+F" | "Ctrl+R"),
            "{s} is a global shortcut"
        );
        ensure!(
            !result.iter().any(|prev| prev == s),
            "{s} is assigned twice"
        );
        result.push(s.to_string());
    }
    Ok(result)
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn rejects_conflicts_and_invalid_bindings() {
        let mut keys = json!(DEFAULTS);
        assert_eq!(validate(&keys).unwrap(), DEFAULTS);
        for bad in ["Ctrl+B", "Space", "Ctrl+N", "Ctrl+R", "X,Y", "", "Ctrl+F"] {
            keys[1] = json!(bad);
            assert!(validate(&keys).is_err());
        }
        keys[1] = json!("A");
        assert_eq!(validate(&keys).unwrap()[1], "A");
    }
}
