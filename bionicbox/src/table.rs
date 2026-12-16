//! The base's table, usr/lib/base/layout: path kind owner group mode label
//! [target]; "= word value" lines set words the others name.
pub struct Row { pub owner: String, pub group: String, pub mode: String, pub label: String }

pub fn row(table: &str, path: &str) -> Option<Row> {
    let t = std::fs::read_to_string(table).ok()?;
    let mut vals: Vec<(String, String)> = vec![];
    let mut found = None;
    for l in t.lines() {
        let w: Vec<&str> = l.split_whitespace().collect();
        if w.is_empty() { continue; }
        if w[0] == "=" {
            if w.len() >= 3 { vals.push((w[1].to_string(), w[2].to_string())); }
            continue;
        }
        if w[0] == path && found.is_none() {
            found = Some(Row {
                owner: w.get(2).unwrap_or(&"").to_string(),
                group: w.get(3).unwrap_or(&"").to_string(),
                mode: w.get(4).unwrap_or(&"").to_string(),
                label: w.get(5).unwrap_or(&"").to_string(),
            });
        }
    }
    let mut r = found?;
    for (k, v) in &vals {
        if &r.owner == k { r.owner = v.clone(); }
        if &r.group == k { r.group = v.clone(); }
        if &r.label == k { r.label = v.clone(); }
    }
    Some(r)
}
/// The mode of a line, its fifth field, the last line of that path.
pub fn mode_of(table: &str, path: &str) -> Option<String> {
    let t = std::fs::read_to_string(table).ok()?;
    let mut m = None;
    for l in t.lines() {
        let w: Vec<&str> = l.split_whitespace().collect();
        if w.first() == Some(&path) { m = w.get(4).map(|s| s.to_string()); }
    }
    m
}
pub fn mode_ok(m: &str) -> bool { (m.len() == 3 || m.len() == 4) && m.chars().all(|c| ('0'..='7').contains(&c)) }
