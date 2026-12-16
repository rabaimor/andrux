//! KEY VALUE... files, as etc/enter.conf: the last line of a key wins for
//! one value; every line of a key for a list. A carriage return is taken off.
pub struct Conf { lines: Vec<(String, String)> }
impl Conf {
    pub fn read(path: &str) -> Conf {
        let mut lines = vec![];
        if let Ok(t) = std::fs::read_to_string(path) {
            for l in t.split('\n') {
                let l = l.strip_suffix('\r').unwrap_or(l);
                let l = l.trim_start();
                let (k, v) = match l.split_once(|c: char| c == ' ' || c == '\t') {
                    Some((k, v)) => (k, v.trim()),
                    None => (l.trim_end(), ""),
                };
                if k.is_empty() { continue; }
                lines.push((k.to_string(), v.to_string()));
            }
        }
        Conf { lines }
    }
    /// the last value of a key, its words after it
    pub fn last(&self, key: &str) -> Option<&str> {
        self.lines.iter().rev().find(|(k, _)| k == key).map(|(_, v)| v.as_str())
    }
    /// every word of every line of a key
    pub fn words(&self, key: &str) -> Vec<String> {
        self.lines.iter().filter(|(k, _)| k == key).flat_map(|(_, v)| v.split_whitespace().map(String::from)).collect()
    }
}
