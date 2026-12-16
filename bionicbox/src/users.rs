//! The system's users, etc/passwd and etc/group under its root, in Linux's
//! own formats. A line it can't take is passed over, said, so a bad line
//! never locks the way in. An empty shell field means the system's default.
use crate::say::say;

pub struct Pw { pub name: String, pub uid: u32, pub gid: u32, pub home: String, pub shell: String }

pub fn plain_name(s: &str) -> bool {
    !s.is_empty() && !s.starts_with('.') && !s.starts_with('-') && s.chars().all(|c| c.is_ascii_alphanumeric() || "._-".contains(c))
}
/// digits alone, no zero in front but 0 itself
pub fn number(s: &str) -> Option<u32> {
    if s.is_empty() || !s.chars().all(|c| c.is_ascii_digit()) || (s.len() > 1 && s.starts_with('0')) { return None; }
    s.parse().ok()
}
fn plain_path(s: &str) -> bool {
    !s.ends_with('/') && !s.contains("//") && !s.contains("..") && s.chars().all(|c| c.is_ascii_alphanumeric() || "._/-".contains(c))
}

/// Why the fields of one line are not each one the door takes, or None.
fn pw_bad(f: &[&str]) -> Option<String> {
    let get = |i: usize| f.get(i).copied().unwrap_or("");
    let mut bad = None;
    if !plain_name(get(0)) { bad = Some(format!("its name, '{}', is no plain name", get(0))); }
    if number(get(2)).is_none() { bad = Some(format!("its number, '{}', is none", get(2))); }
    if number(get(3)).is_none() { bad = Some(format!("its group, '{}', is no number", get(3))); }
    if !get(5).starts_with('/') { bad = Some(format!("its home, '{}', is no full path", get(5))); }
    if !plain_path(get(5)) { bad = Some(format!("its home, '{}', holds a character or a form a line would take apart", get(5))); }
    if !(get(6).is_empty() || get(6).starts_with('/')) { bad = Some(format!("its shell, '{}', is no full path", get(6))); }
    if !get(6).is_empty() && (get(6).contains("//") || get(6).contains("..") || !get(6).chars().all(|c| c.is_ascii_alphanumeric() || "._/-".contains(c))) {
        bad = Some(format!("its shell, '{}', holds a character or a form a line would take apart", get(6)));
    }
    bad
}

pub enum By<'a> { Name(&'a str), Uid(&'a str) }

/// The first line of etc/passwd that holds the name or number and whose
/// every field is taken.
pub fn pw_find(passwd: &str, by: By) -> Option<Pw> {
    let t = std::fs::read_to_string(passwd).ok()?;
    for l in t.split('\n') {
        if l.is_empty() { continue; }
        // read -r with IFS=: puts the rest of the line into the last field
        let mut f: Vec<&str> = l.splitn(7, ':').collect();
        if let Some(last) = f.last_mut() { *last = last.strip_suffix('\r').unwrap_or(last); }
        let hit = match by { By::Name(n) => f[0] == n, By::Uid(u) => f.get(2) == Some(&u) };
        if !hit { continue; }
        if let Some(why) = pw_bad(&f) {
            say(&format!("[!] {passwd}: the line of '{}' is passed over: {why}", f[0]));
            continue;
        }
        return Some(Pw {
            name: f[0].to_string(),
            uid: number(f[2]).unwrap(),
            gid: number(f[3]).unwrap(),
            home: f[5].to_string(),
            shell: f.get(6).unwrap_or(&"").to_string(),
        });
    }
    None
}

/// The groups of etc/group whose members name the user, but its own group.
pub fn groups_of(group: &str, name: &str, own: u32) -> Vec<u32> {
    let mut out = vec![];
    let t = match std::fs::read_to_string(group) { Ok(t) => t, Err(_) => return out };
    for l in t.split('\n') {
        if l.is_empty() { continue; }
        let f: Vec<&str> = l.splitn(4, ':').collect();
        let members = f.get(3).map(|m| m.strip_suffix('\r').unwrap_or(m)).unwrap_or("");
        if !members.split(',').any(|m| m == name) { continue; }
        let num = f.get(2).copied().unwrap_or("");
        match number(num) {
            None => { say(&format!("[!] {group}: the group '{}' is passed over: its number, '{num}', is none", f[0])); }
            Some(n) => if n != own { out.push(n) },
        }
    }
    out
}
