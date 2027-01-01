# mutants-sud.sh: enter-mutants.sh's rows for sud and its stand-ins, sourced by
# it; its helper rs is there. Each takes one guard out, and the kernel rig's
# case named must then fail.
#
# Not here, since another guard does its work when it is gone, and the rig sees
# no difference: the kill of a program whose start failed (PTRACE_O_EXITKILL
# kills it as sud's process ends).
k() { rs "$2" "$3" "$4" "$5" "$6" kernel-rig "$1"; } # k CASES ROW CASE FILE OLD NEW

# ---------------------------------------------------------------- the request
k sud "sud starts only a program with the setuid or setgid bit" 3 cmd/sud/request.rs 'm.uid() != 0 || mode & 0o6000 == 0 ||' 'm.uid() != 0 ||'
k sud "sud starts only a root-owned program" 4 cmd/sud/request.rs 'm.uid() != 0 || mode & 0o6000 == 0 ||' 'mode & 0o6000 == 0 ||'
k sud "the setgid bit gives the file's group" 2 cmd/sud/request.rs 'egid: if mode & 0o2000 != 0 { m.gid() } else { pgid },' 'egid: pgid,'
k sud "effective uid 0 only by the setuid bit" 2 cmd/sud/request.rs 'euid: if mode & 0o4000 != 0 { 0 } else { puid },' 'euid: 0,'
k sud "the request's sender is the one that connected" 10 cmd/sud/request.rs 'if spid != pid {' 'if false {'
k sud "every part of a request from one process" 10 cmd/sud/request.rs 'if by.0 != cred.0 {' 'if false {'
k sud "a name sud starts is a plain one" 11 cmd/sud/request.rs 'if !crate::users::plain_name(&name) {' 'if false {'
k sud "TERM only as a terminal's name" 5 cmd/sud/request.rs 'Some(("TERM", v)) if v.chars().all(|c| c.is_ascii_alphanumeric() || "-_.+".contains(c)) =>' 'Some(("TERM", v)) =>'
k tty "a request read to its length" 48 cmd/sud/request.rs 'while body.len() < len {' 'while false {'
k sud "nothing sent to a socket whose holder is not root" 14 standin/mod.rs 'Ok((_, 0, _)) => {}' 'Ok(_) => {}'
k sud "the caller's folder by O_PATH, one it may enter but not list" 6 standin/mod.rs '.custom_flags(sys::O_PATH)' '.custom_flags(0)'
k sud "root's stand-in starts the program itself" 13 standin/mod.rs 'if sys::uid() == 0 {' 'if false {'

# ---------------------------------------------------------------- the start
k sud "the program's environment sud's alone" 5 cmd/sud/start.rs 'let env = sys::c_words(env.iter()' 'env.extend(std::env::vars().map(|(k, v)| OsString::from(format!("{k}={v}")))); let env = sys::c_words(env.iter()'
k sud "the program started in the caller's folder" 1 cmd/sud/start.rs 'sys::change_dir_fd(r.files[3].as_raw_fd())?;' ''
k tty "the caller's umask" 49 cmd/sud/start.rs 'sys::set_umask(r.umask);' ''
k tty "every signal's handling the default in the program" 31 cmd/sud/start.rs 'for s in 1..32 {' 'for s in 1..1 {'
k sud "a start whose call failed ends it" 12 cmd/sud/ptrace.rs 'if r1 != 0 || r2 != 0 || r3 != 0 { return Err(err(&line)); }' ''
k sud "the program's own instruction put back" 1 cmd/sud/ptrace.rs 'poke(p, c::PTRACE_POKETEXT, at, word)?;' ''
k "tty hold" "the kernel kills a held program with sud's process" 53 cmd/sud/ptrace.rs 'sys::pt(c::PTRACE_SETOPTIONS, p, 0, c::PTRACE_O_EXITKILL)?;' ''
k "tty hold" "the child ends with sud's process before it is traced" 53 cmd/sud/start.rs 'sys::at_parents_end(sys::SIGKILL)?;' ''
k "tty hold" "a parent gone before the child asked for its end" 53 cmd/sud/start.rs 'if sys::parent() != me {' 'if false {'
k tty "the program outlives sud's process once it is let go" 50 cmd/sud/start.rs 'sys::at_parents_end(0)' 'Ok(())'
k "tty hold" "no key of the caller's ends sud's process" 51 cmd/sud/mod.rs 'sys::set_signal(s, sys::SIG_IGN); }' 'let _ = s; }'
k "tty hold" "the program in front only once its ids are set" 51 cmd/sud/start.rs 'ptrace::guard(p)?;' 'if let Some((t, true)) = &r.tty { tty::set_front(t.as_raw_fd(), p)?; } ptrace::guard(p)?;'
k tty "a session of the start's own" 29 cmd/sud/mod.rs 'if let Err(e) = sys::new_session() { return refuse(&mut c, &format!("no session of its own: {e}")); }' ''

# ---------------------------------------------------------------- after the start
k sud "the program hung up when its stand-in is gone" 8 cmd/sud/watch.rs 'self.send(SIGHUP);' ''
k sud "the program's exit code handed back" 1 cmd/sud/watch.rs 'self.tell(&format!("E {}\n", (st >> 8) & 0xff));' 'self.tell("E 0\n");'
k tty "sud's process in front before it ends" 46 cmd/sud/watch.rs $'self.to_front(sys::group());\n        let s = st' 'let s = st'
k "tty hold" "sud's process in front at a stop" 55 cmd/sud/watch.rs $'self.to_front(sys::group());\n                self.tell' 'self.tell'
k tty "the caller's terminal raw before the program can ask" 57 standin/mod.rs 'let front = term.as_mut().map(|t| t.look());' 'let front = term.as_ref().map(|t| t.wants && t.in_front());'
k tty "the settings back at a stop" 32 standin/relay.rs $'if let Some(t) = &mut self.term { t.back(); }\n        let stood' 'let stood'
k tty "a signal the caller ignored stays ignored" 45 standin/relay.rs 'sigs.retain(|s| !sys::ignored(*s));' ''
k tty "a key that ended the program told to the caller's whole group" 37 standin/relay.rs 'key && (n == SIGINT || n == SIGQUIT)' 'false && key'
k tty "a read no shell can bring to the front answered" 47 standin/relay.rs 'if asks && !stood { self.hang_up(); }' ''
k tty "each line ended once" 33 standin/relay.rs "if twice && c == b'\\r'" "if false && twice && c == b'\\r'"
k tty "a script's job in the background leaves the terminal alone" 47 standin/term.rs '(is_own(0) || sys::group() == sys::pid())' '(is_own(0) || true)'

# ---------------------------------------------------------------- an older Android's kernel, before Linux 4.13
old() { RIG_KERNEL=3.10 k "$@"; }
old sud "a caller's groups from its own status file alone" 10 cmd/sud/request.rs 'if place(own.metadata().map_err(not)?) != place(std::fs::metadata(os::sysp(&format!("/proc/{pid}/status"))).map_err(not)?) {' 'if false {'
old tty "a terminal's other side by its number" 50 sys/tty.rs 'if !matches!(e.raw_os_error(), Some(c::ENOTTY | c::EINVAL)) { return Err(e); }' 'if e.raw_os_error().is_some() { return Err(e); }'

k sud "root's stand-in never starts itself" 13 standin/mod.rs 'if own(&path) {' 'if false {'

# ---------------------------------------------------------------- a restart heard
k restart "a property kept needs init's word" 64 cmd/initrc/down.rs 'if written.is_none() && !ends_all(&word) { return None; }' ''
k restart "the reason's own file says a restart by itself" 66 cmd/initrc/down.rs 'written.is_none() && ' ''
k restart "no other file beside it says one" 66 cmd/initrc/down.rs ' && name == file' ''
k restart "a restart of Android's userspace alone ends nothing" 67 cmd/initrc/down.rs ' && w.next() != Some("userspace")' ''
k restart "a restart heard as root alone" 64 cmd/initrc/down.rs 'if sys::uid() != 0 {' 'if false {'
k restart "nowhere to hear a restart is no failure" 68 cmd/initrc/down.rs 'by force: {e}")); return 0; }' 'by force: {e}")); return 1; }'
k restart "what came in a folder read off" 64 cmd/initrc/down.rs 'heard(&folders.read_off())' 'heard(&[])'
k restart "Android 8's folder watched" 66 cmd/initrc/down.rs '("/data/misc/reboot", WRITTEN)' '("/data/misc/none", WRITTEN)'
k restart "Android 9's folder watched" 66 cmd/initrc/down.rs '("/data/property", PLACED)' '("/data/none", PLACED)'
k restart "Android 11's folder watched" 66 cmd/initrc/down.rs '("/metadata/bootstat", WRITTEN)' '("/metadata/none", WRITTEN)'
k restart "setuid honoured in the root's own mount" 71 os/selfmount.rs 'format!("{},suid", options(dir))' 'options(dir)'
k restart "--check's mount in a view of its own" 71 cmd/initrc/check.rs 'sys::own_view().and_then(|_| os::self_mount(dir))' 'os::self_mount(dir)'
k restart "the wait for dinit outlives init's signal to all" 69 cmd/initrc/down.rs 'sys::set_signal(SIGTERM, sys::SIG_IGN);' ''
k restart "and dinit's to the service's group" 69 cmd/initrc/down.rs 'let _ = sys::new_session();' ''
k restart "nothing taken off before dinit's end" 69 cmd/initrc/down.rs '.status() {' '.spawn().map(|_| std::process::ExitStatus::default()) {'
k restart "nothing taken off when dinit did not end" 69 cmd/initrc/down.rs 'Ok(s) if s.success() => {}' 'Ok(_) if true => {}'
k restart "a mount's name with a space" 69 os/selfmount.rs '.map(|x| x.replace("\\040", " "))' '.map(String::from)'
k mount "what is mounted inside the root comes along" 80 sys/mod.rs 'c::MS_BIND | c::MS_REC, std::ptr::null()' 'c::MS_BIND, std::ptr::null()'
k mount "the root's own mount taken off, and what lay under it" 80 os/selfmount.rs ' || (m.at == dir && m.from != "/")' ''
k mount "the last mounted taken off first" 80 os/selfmount.rs 'mounts().into_iter().rev()' 'mounts().into_iter()'
k restart "what is mounted inside the tree taken off" 69 cmd/initrc/down.rs 'os::detach(&p)' 'std::io::Result::Ok(())'
