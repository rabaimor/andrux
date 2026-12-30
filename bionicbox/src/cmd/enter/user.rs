//! enter, step 3: the user, from etc/passwd, else Android's own name or number.
use super::{die, Door, Who};
use crate::conf::Conf;
use crate::os;
use crate::say::say;
use crate::users::{self, By};

/// 3. The user.
pub(super) fn resolve(d: &Door, c: &str) -> Who {
    let conf = Conf::read(c);
    let mut dflt = conf.last("user").map(|s| s.to_string()).unwrap_or_else(|| "root".into());
    if !users::plain_name(&dflt) || dflt.as_bytes()[0].is_ascii_digit() {
        say(&format!("[!] the default user's name in {c}, '{dflt}', is no plain name: root goes in its place"));
        dflt = "root".into();
    }
    let user = if d.user.is_empty() { dflt } else { d.user.clone() };
    if !users::plain_name(&user) {
        die(&format!("'{user}' is no plain name or number of a user; nothing was done"));
    }
    if user.as_bytes()[0].is_ascii_digit() && users::number(&user).is_none() {
        die(&format!("'{user}' is no user's number as the door takes one, digits alone with no zero in front; nothing was done"));
    }
    let numeric = user.chars().all(|c| c.is_ascii_digit());
    let passwd = os::etc("passwd");
    let found = if numeric { users::pw_find(&passwd, By::Uid(&user)) } else { users::pw_find(&passwd, By::Name(&user)) };
    let r = os::root();
    let (n, u, g, ph, ps, pw) = match found {
        // nologin says a user no one has taken: root enters it all the same,
        // by the default shell, as one with no line; su refuses it
        Some(p) => (p.name, p.uid, p.gid, p.home, if p.shell == os::sbin("nologin") { String::new() } else { p.shell }, true),
        None => {
            let (n, u) = if !numeric {
                match os::android_uid(&user) {
                    Some(u) => (user.clone(), u),
                    None => die(&format!("no user '{user}': {passwd} lists no such name, and Android knows none; nothing was done")),
                }
            } else {
                let u: u32 = user.parse().unwrap();
                // a number Android has no name for goes by the number itself
                let n = os::android_name(u).filter(|n| users::plain_name(n)).unwrap_or_else(|| user.clone());
                (n, u)
            };
            (n, u, u, String::new(), String::new(), false)
        }
    };
    let h = if !ph.is_empty() { ph } else if u == 0 { format!("{r}/root") } else { format!("{r}/home/{n}") };
    Who { n, u, g, h, pw, ps }
}

