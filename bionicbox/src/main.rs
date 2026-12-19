//! bionicbox: andrux's own core, one static program. Each command is a link
//! to it; it runs the one it was started as, by its name, followed through
//! links to a name it knows, or by its first word: bionicbox enter ...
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

const COMMANDS: &[&str] = &["enter", "initrc", "sud", "su", "passwd", "doas", "login", "android"];

fn base(p: &str) -> &str { p.rsplit('/').next().unwrap_or(p) }

/// The command a path names: its own last part, else each link's on the way.
fn command_of(path: &str) -> Option<String> {
    let mut p = std::path::PathBuf::from(path);
    for _ in 0..8 {
        let b = p.file_name()?.to_string_lossy().into_owned();
        if COMMANDS.contains(&b.as_str()) { return Some(b); }
        let next = std::fs::read_link(&p).ok()?;
        p = if next.is_absolute() { next } else { p.parent()?.join(next) };
    }
    None
}

fn main() {
    let mut args: Vec<String> = std::env::args_os().map(|a| a.to_string_lossy().into_owned()).collect();
    let argv0 = args.first().cloned().unwrap_or_default();
    let mut cmd = command_of(&argv0);
    if cmd.is_none() && base(&argv0) == "bionicbox" && args.len() > 1 && COMMANDS.contains(&args[1].as_str()) {
        cmd = Some(args.remove(1));
    }
    let Some(cmd) = cmd else {
        eprintln!("bionicbox: started as '{argv0}', a name it has no command for; its commands: {}", COMMANDS.join(" "));
        std::process::exit(2)
    };
    let rest: Vec<String> = args.into_iter().skip(1).collect();
    let me = os::bin(&cmd);
    let code = match cmd.as_str() {
        "enter" => cmd::enter::main(me, rest),
        "initrc" => cmd::initrc::main(me, rest),
        "sud" => cmd::sud::main(rest),
        "su" => cmd::su::main(rest),
        "passwd" => cmd::passwd::main(rest),
        "doas" => cmd::doas::main(rest),
        "android" => cmd::android::main(me, rest),
        _ => cmd::login::main(rest),
    };
    std::process::exit(code)
}
