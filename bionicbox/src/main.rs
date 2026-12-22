//! bionicbox: andrux's own core, one static program. Each command is a link
//! to it; it runs the one it was started as, by its name, followed through
//! links to a name it knows, or by its first word: bionicbox enter ...
//! bionicbox --list prints the names, one a line, as busybox --list does.
//! Each command is a module of cmd/, its contract and its rig in its doc;
//! beside them the parts they share: conf, environ, os, say, standin, sys,
//! table, users.
#![cfg_attr(feature = "rig", allow(dead_code))]
mod cmd;
mod conf;
mod environ;
mod os;
mod say;
mod standin;
mod sys;
mod table;
mod users;

/// A command's entry: its own path, then its words.
type Entry = fn(String, Vec<String>) -> i32;
/// Every command: its link's name and its module's entry. A name is written
/// here alone: build.sh takes the links a package makes, bionicbox.links,
/// from these lines, and a command's own lines name it as it was started.
const COMMANDS: &[(&str, Entry)] = &[
    ("enter", cmd::enter::main),
    ("initrc", cmd::initrc::main),
    ("sud", |_, a| cmd::sud::main(a)),
    ("su", |_, a| cmd::su::main(a)),
    ("passwd", |_, a| cmd::passwd::main(a)),
    ("doas", |_, a| cmd::doas::main(a)),
    ("login", |_, a| cmd::login::main(a)),
    ("af", cmd::android::main),
];

fn entry_of(name: &str) -> Option<Entry> { COMMANDS.iter().find(|(n, _)| *n == name).map(|(_, e)| *e) }
fn names(sep: &str) -> String { COMMANDS.iter().map(|(n, _)| *n).collect::<Vec<_>>().join(sep) }
fn base(p: &str) -> &str { p.rsplit('/').next().unwrap_or(p) }

/// The command a path names: its own last part, else each link's on the way.
fn command_of(path: &str) -> Option<String> {
    let mut p = std::path::PathBuf::from(path);
    for _ in 0..8 {
        let b = p.file_name()?.to_string_lossy().into_owned();
        if entry_of(&b).is_some() { return Some(b); }
        let next = std::fs::read_link(&p).ok()?;
        p = if next.is_absolute() { next } else { p.parent()?.join(next) };
    }
    None
}

fn main() {
    let mut args: Vec<String> = std::env::args_os().map(|a| a.to_string_lossy().into_owned()).collect();
    let argv0 = args.first().cloned().unwrap_or_default();
    let mut cmd = command_of(&argv0);
    if cmd.is_none() && base(&argv0) == "bionicbox" && args.len() > 1 {
        if args.len() == 2 && args[1] == "--list" { println!("{}", names("\n")); std::process::exit(0) }
        if entry_of(&args[1]).is_some() { cmd = Some(args.remove(1)); }
    }
    let Some((cmd, entry)) = cmd.and_then(|c| entry_of(&c).map(|e| (c, e))) else {
        eprintln!("bionicbox: started as '{argv0}', a name it has no command for; its commands: {}", names(" "));
        std::process::exit(2)
    };
    let rest: Vec<String> = args.into_iter().skip(1).collect();
    std::process::exit(entry(os::bin(&cmd), rest))
}
