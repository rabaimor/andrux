#!/bin/bash
# enter-mutants.sh: a case of a rig counts only once the code with its guard
# taken out fails it. Each row takes one guard out of a copy, names the case
# that must then fail and its rig.
#
#   rs ROW CASE FILE OLD NEW [kernel-rig CASES]: bionicbox's guards. OLD, exact
#     text found once in bionicbox/src/FILE, becomes NEW in a copy of
#     bionicbox/; the copy is built, x86_64, the rig's build (feature rig) for
#     enter-rig.sh, the kernel rig's (kfault, test/kernel-rig.layout) for
#     kernel-rig.sh, by a quick profile, no LTO and no optimizing, which
#     changes no behaviour. A mutant that does not build is a fault of the row.
#     enter-rig runs its CASE alone; kernel-rig its files of CASES, and its
#     CASE must show a FAIL line. sud's rows are in mutants-sud.sh beside this.
#     Before the first row of a case the same case runs with nothing taken
#     out: a rig that fails by itself catches nothing.
#   row ROW CASE SED FILE layout-rig: the base's shell tool, base-layout,
#     edited by sed in a copy of tree/; layout-rig runs whole, CASE 0.
#
# Run inside the same capped scope as the rigs, the kernel rig's busybox named:
#   RIG_BUSYBOX=/tmp/kernel-rig-bb/busybox systemd-run --user --scope -q -p Delegate=yes -p TasksMax=300 -p MemoryMax=1G timeout 3600 bash test/enter-mutants.sh
# about an hour: a kernel-rig row runs that rig's files it names.
# Without RIG_BUSYBOX the kernel rig's rows fail as not run. MUTANTS=<text>
# runs only the rows whose name holds it, RIGS=kernel-rig those of that rig.
#
# Retired with the shell door on 2026-12-16, a guard of its three starts and
# no longer anything's: the caller's environment left by env -i before any
# tool runs, the boot entry starting itself again with an empty one, its own
# word proven in init's view, --dir handed into init's view and to the
# user's part, the ids handed on to the read-back, pidof's fallback; and the
# ssh su's four rows, with su-rig.sh.
set -u
PATH=/usr/bin
export PATH
HERE=$(cd "$(/usr/bin/dirname "$0")/.." && pwd -P)
M=/tmp/enter-mutant.$$
T=/tmp/enter-mutants-target
bad=0
export CARGO_PROFILE_RELEASE_LTO=false CARGO_PROFILE_RELEASE_OPT_LEVEL=0 CARGO_PROFILE_RELEASE_CODEGEN_UNITS=16
lit() { # lit FILE OLD NEW: OLD, found exactly once, becomes NEW
	/usr/bin/python3 -I -c 'import sys
p, o, n = sys.argv[1:]
s = open(p).read()
c = s.count(o)
if c != 1:
    print(f"found {c} times")
    sys.exit(1)
open(p, "w").write(s.replace(o, n))' "$@"
}
# only ROW RIG: whether MUTANTS and RIGS, when set, let the row run
only() {
	[ -z "${RIGS:-}" ] || [ "$RIGS" = "$2" ] || return 1
	[ -z "${MUTANTS:-}" ] || case $1 in *"$MUTANTS"*) return 0 ;; *) return 1 ;; esac
}
build() { # build RIG FOLDER OUT: FOLDER's bionicbox as RIG needs it, into OUT
	# the whole one apart: cargo takes two copies for one and goes by their
	# times, so a mutant copied before the whole was built came out whole
	local t=$T; [ "$2" != "$HERE" ] || t=$T-whole
	if [ "$1" = kernel-rig ]; then
		LAYOUT=$HERE/test/kernel-rig.layout OUT=$3 CARGO_TARGET_DIR=$t-k /bin/sh "$2/bionicbox/build.sh" --kfault x86_64-linux-android
	else
		OUT=$3 CARGO_TARGET_DIR=$t /bin/sh "$2/bionicbox/build.sh" --rig x86_64-linux-android
	fi > "$M.build" 2>&1
}
try() { # try RIG CASES OUT: RIG's CASES by the program in OUT
	if [ "$1" = kernel-rig ]; then RIG_CASES=$2 RIG_BIONICBOX=$3/x86_64-linux-android/bionicbox /bin/bash "$HERE/test/kernel-rig.sh"
	else RIG_BIONICBOX=$3/x86_64-linux-android/bionicbox /bin/bash "$HERE/test/enter-rig.sh" "$2"; fi > "$M.out" 2>&1
}
declare -A sound
sound() { # sound RIG CASES: whether they pass with nothing taken out, tried once
	local k="$1 $2"
	if [ -z "${sound[$k]:-}" ]; then
		[ -d "$M.whole-$1" ] || build "$1" "$HERE" "$M.whole-$1" || { echo "DOES NOT BUILD, nothing taken out: $(/usr/bin/grep -m1 '^error' "$M.build")"; exit 1; }
		try "$1" "$2" "$M.whole-$1" && sound[$k]=yes || { sound[$k]=no; echo "THE RIG FAILS BY ITSELF, $k: $(/usr/bin/grep -m1 '^FAIL' "$M.out" | /usr/bin/cut -c1-200)"; }
	fi
	[ "${sound[$k]}" = yes ]
}
rs() {
	local name=$1 case_n=$2 f=$3 old=$4 new=$5 rig=${6:-enter-rig} cases=${7:-door} why
	only "$name" "$rig" || return 0
	/usr/bin/rm -rf "$M"
	# the size check with it: the build runs it first; and the compat library,
	# whose kernel.c is linked in
	/usr/bin/mkdir -p "$M/test"
	/usr/bin/cp -R "$HERE/bionicbox" "$HERE/libbionic-compat" "$HERE/default.layout" "$M/" && /usr/bin/cp "$HERE/test/size-check.sh" "$M/test/"
	if ! why=$(lit "$M/bionicbox/src/$f" "$old" "$new"); then echo "MUTANT NOT MADE: $name, $f: its text $why"; bad=1; return; fi
	if [ "$rig" = kernel-rig ] && [ -z "${RIG_BUSYBOX:-}" ]; then echo "NOT RUN: $name, kernel-rig needs RIG_BUSYBOX"; bad=1; return; fi
	[ "$rig" = kernel-rig ] || cases=$case_n
	sound "$rig" "$cases" || { echo "NOT TRIED: $name: its case fails with nothing taken out"; bad=1; return; }
	build "$rig" "$M" "$M/out" || { echo "MUTANT DOES NOT BUILD: $name: $(/usr/bin/grep -m1 '^error' "$M.build")"; bad=1; return; }
	if [ "$rig" = kernel-rig ]; then
		try "$rig" "$cases" "$M/out"
		if /usr/bin/grep -q "^FAIL $case_n " "$M.out"; then
			echo "caught: $name, by kernel-rig's case $case_n: $(/usr/bin/grep -c "^FAIL $case_n " "$M.out") checks failed"
		else
			echo "NOT CAUGHT: $name, kernel-rig's case $case_n passed without it"; bad=1
		fi
	elif try "$rig" "$cases" "$M/out"; then
		echo "NOT CAUGHT: $name, enter-rig's case $case_n passed without it"; bad=1
	else
		echo "caught: $name, by enter-rig's case $case_n: $(/usr/bin/grep -c '^FAIL' "$M.out") checks failed"
	fi
}
row() { # row <name> <case> <sed program> <the file under tree/> layout-rig
	only "$1" "$5" || return 0
	f=$4
	rig=$5
	/usr/bin/rm -rf "$M"
	/usr/bin/cp -R "$HERE/tree" "$M"
	/usr/bin/sed -i -e "$3" "$M/$f"
	if /usr/bin/cmp -s "$M/$f" "$HERE/tree/$f"; then echo "MUTANT NOT MADE: $1"; bad=1; return; fi
	if ! /bin/bash -n "$M/$f"; then echo "MUTANT DOES NOT PARSE: $1"; bad=1; return; fi
	if RIG_TREE=$M /bin/bash "$HERE/test/$rig.sh" "$2" > "$M.out" 2>&1; then
		echo "NOT CAUGHT: $1, $rig's case $2 passed without it"; bad=1
	else
		echo "caught: $1, by $rig's case $2: $(/usr/bin/grep -c '^FAIL' "$M.out") checks failed"
	fi
}

# ---------------------------------------------------------------- the door, door.rs
rs "the check that the door stands in init's view" 1 cmd/enter/inside.rs 'if vnow != vinit {' 'if false {'
rs "the door goes into init's view from another" 6 cmd/enter/mod.rs 'if vme == vinit {' 'if true {'
rs "HOME set for the session" 5 cmd/enter/landed.rs '("HOME", &w.h), ' ''
rs "PATH set for the session" 5 cmd/enter/landed.rs ', ("PATH", &path)' ''
rs "the refusal of any caller but root" 10 cmd/enter/mod.rs 'if !d.guide && me != Some(0) {' 'if false {'
rs "the session's environment the built one alone" 5 cmd/enter/landed.rs 'let e = crate::sys::exec(&sh, &argv, &words);' 'words.extend(d.caller.iter().map(|(k, v)| { let mut w = OsString::from(format!("{k}=")); w.push(v); w })); let e = crate::sys::exec(&sh, &argv, &words);'
rs "the door's proof of its own path in init's view" 20 cmd/enter/mod.rs 'if devino(&there).is_none() || devino(&there) != devino(&d.me_path) {' 'if false {'
rs "enter.conf's user line" 5 cmd/enter/user.rs 'let mut dflt = conf.last("user").map(|s| s.to_string()).unwrap_or_else(|| "root".into());' 'let mut dflt: String = "root".into();'
rs "a user no one has taken entered by the default shell" 33 cmd/enter/user.rs 'if p.shell == os::bin("nologin")' 'if false'
rs "enter alone is root" 15 cmd/enter/user.rs '.unwrap_or_else(|| "root".into());' '.unwrap_or_else(|| "sys".into());'
rs "a command's own bytes" 7 cmd/enter/mod.rs 'd.cmd = args[i + 1..].join(OsStr::new(" "));' 'd.cmd = args[i + 1..].join(OsStr::new(" ")).to_string_lossy().into_owned().into();'
rs "a handed on value's own bytes" 7 cmd/enter/inside.rs 'wd.push(v);' 'wd.push(v.to_string_lossy().as_ref());'
rs "one stop at a time" 57 cmd/android/stop.rs 'let _one = record::alone();' ''
rs "one start at a time" 57 cmd/android/start.rs 'let _one = record::alone();' ''
rs "network: netd still runs" 58 cmd/android/network.rs 'if plan::state("netd") == "running" {' 'if false {'
rs "network: default is IPv4's alone" 51 cmd/android/network.rs 'if v6 { &LINUX[..1] } else { &LINUX[..] }' '&LINUX[..]'
rs "network: no rule put in twice" 60 cmd/android/network.rs '.filter(|(p, _)| all.iter().all(|r| r.pref != *p))' ''
rs "network: entry 1 before Android 13" 60 cmd/android/network.rs '("/sys/fs/bpf/map_netd_configuration_map", 1)' '("/sys/fs/bpf/map_netd_configuration_map", 0)'
rs "network: IPv6 started afresh" 51 cmd/android/network.rs '&& set(&off, "1")' '&& false'
rs "network: never for every interface" 51 cmd/android/network.rs '"default" | "lo"' '"none"'
rs "network: IPv6 on where it was off" 51 cmd/android/network.rs 'if value(&off) == "1" {' 'if false {'
rs "network: all's switch left alone" 51 cmd/android/network.rs 'if name == "all" { continue; }' ''
rs "kept: by its program too" 55 cmd/android/plan.rs '.chain(lines.iter().filter_map(|w| w.program.rsplit('"'/'"').next()))' ''
rs "kept: what init would restart the phone for" 55 cmd/android/plan.rs ' && !lines.iter().any(|w| w.fatal)' ''
rs "kept: and that is said" 50 cmd/android/plan.rs 'if !self.cant.is_empty() {' 'if false {'
rs "kept: a critical one goes" 50 cmd/android/plan.rs 'Some("reboot_on_failure") if inside' 'Some("critical") | Some("reboot_on_failure") if inside'
rs "kept: the managers last" 55 cmd/android/mod.rs '&["vndservicemanager", "hwservicemanager", "servicemanager"]' '&[]'
rs "kept: a comment names nothing" 55 cmd/android/plan.rs '.filter_map(|l| l.split('"'#'"').next())' ''
rs "kept: no file, no stop" 55 cmd/android/plan.rs 'nothing stopped"))?;' 'nothing stopped")).unwrap_or_default();'
rs "kept: a name that does not run is said" 55 cmd/android/plan.rs 'if !self.unknown.is_empty() {' 'if false {'
rs "kept: a stop says it too" 55 cmd/android/stop.rs 'planned.say_unknown();' ''
rs "apps: thawed after the kill" 75 cmd/android/apps.rs 'os::thaw(*pid);' ''
rs "apps: its own group's leader alone" 75 os/cgroup.rs ' && p.ends_with(&own)' ''
rs "apps: zygote's program alone" 75 cmd/android/apps.rs 'starts_with("app_process")' 'starts_with("")'
rs "apps: an owner who keeps zygote" 75 cmd/android/apps.rs 'if plan::state("zygote") != "stopped" { return; }' ''
rs "a package's setuid name asked of sud" 76 main.rs 'if cmd.is_none() && base(&argv0) != "bionicbox"' 'if false'
rs "a name with no program there refused" 76 main.rs '.is_file() {' '.is_file() || true {'
rs "solo: started by the stop" 61 cmd/android/stop.rs 'solo::on();' ''
rs "solo: ended by the start" 61 cmd/android/start.rs 'solo::off();' ''
rs "solo: on again when a start gives up" 65 cmd/android/start.rs 'solo::on(); return 1;' 'return 1;'
rs "solo: waits for what still ends" 61 cmd/android/solo.rs 'if !all.iter().any(moving) { break; }' 'if all.len() > 0 { break; }'
rs "solo: a dinit that never answers" 64 cmd/android/solo.rs 'if Instant::now() > end {' 'if false {'
rs "solo: the last answer counts" 63 cmd/android/solo.rs 'while let Ok(now) = list(end) {' 'loop { let now = list(end).unwrap_or_default();'
rs "solo: one started by hand" 63 cmd/android/solo.rs 'dinitctl(end, &["release", "--no-wait", "--ignore-unstarted", n])' 'n'
rs "solo: a release waits for nothing" 63 cmd/android/solo.rs '"release", "--no-wait", ' '"release", '
rs "solo: what still starts is said" 70 cmd/android/solo.rs 'if !starting.is_empty() {' 'if false {'
rs "solo: what still starts is no failure" 70 cmd/android/solo.rs '!up.split('"' '"').chain(starting.split('"' '"'))' '!up.split('"' '"')'
rs "solo: on with nothing in it" 62 cmd/android/solo.rs 'let asked = dinitctl(end, &["start"' 'if names.is_empty() { return; } let asked = dinitctl(end, &["start"'
rs "storage: said by the stop" 71 cmd/android/stop.rs 'storage::standing();' ''
rs "storage: the stop's own processes in /" 71 cmd/android/mod.rs 'let _ = std::env::set_current_dir("/");' ''
rs "storage: an open file" 71 cmd/android/storage.rs '.chain(files)' '.chain(files.take(0))'
rs "storage: a mapping" 71 cmd/android/storage.rs 'links.chain(mapped)' 'links.chain(mapped.take(0))'
rs "storage: a root" 71 cmd/android/storage.rs '["cwd", "root", "exe"]' '["cwd", "exe"]'
rs "storage: a card's own file system" 71 cmd/android/storage.rs '"/mnt/media_rw/"' '"/none/"'
rs "storage: the volume by another mount" 71 cmd/android/storage.rs '"/mnt/user/"' '"/none/"'
rs "storage: not all of /mnt" 71 cmd/android/storage.rs '"/mnt/user/"' '"/mnt/"'
rs "storage: never the stop itself" 71 cmd/android/storage.rs '!ours.contains(p)' 'true || ours.contains(p)'
rs "storage: never one of init's" 71 cmd/android/storage.rs '!os::in_process_group(' 'true || os::in_process_group('
rs "storage: the way in, for /sdcard alone" 71 cmd/android/storage.rs 'w.contains("/emulated/")' '!w.is_empty()'
rs "storage: nobody, nothing said" 51 cmd/android/storage.rs 'if found.is_empty() { return; }' ''
rs "state: a stop by another's hand" 73 cmd/android/record.rs 'if !off.is_empty() {' 'if false {'
rs "state: Android not started yet" 73 cmd/android/record.rs 'else if plan::state("zygote").is_empty() {' 'else if false {'
rs "network: netd's first rule" 58 cmd/android/network.rs '= 10000..=32000;' '= 10001..=32000;' kernel-rig net
rs "network: nothing outside netd's" 59 cmd/android/network.rs '= 10000..=32000;' '= 9999..=32001;' kernel-rig net
rs "network: a link that stands keeps its address" 77 cmd/android/network.rs 'theirs.iter().filter(|n| os::no_link(n))' 'theirs.iter()'
rs "network: the interfaces netd's rules name alone" 77 cmd/android/network.rs 'let mut out = 0;' 'let mut out = 0; theirs.extend(all.iter().filter_map(|r| r.out.clone()));'
rs "network: an address by its interface's number" 70 sys/netlink.rs 'if at::<4>(b, c::ifaddrmsg_ifa_index).map(u32::from_ne_bytes) == Some(index) {' 'if true {' kernel-rig net
rs "network: a second address gone with the first" 70 sys/netlink.rs 'Some(c::EADDRNOTAVAIL) => {}' 'Some(c::EPERM) => {}' kernel-rig net
rs "network: a rule by its own bytes" 58 sys/netlink.rs 'ACK, &r.bytes,' 'ACK, &r.bytes[..RULE_HEAD],' kernel-rig net
rs "a half-made home taken away again" 25 cmd/enter/inside.rs 'let _ = os::rmdir(h);' ''
rs "a number is digits alone" 29 cmd/enter/user.rs 'if user.as_bytes()[0].is_ascii_digit() && users::number(&user).is_none() {' 'if false {'
rs "a name Android hands keeps Android's value over the caller's" 30 cmd/enter/inside.rs 'if handed.contains(&n) || passed.contains(&n) { continue; }' 'if passed.contains(&n) { continue; }'
rs "etc/passwd before Android's own names" 33 cmd/enter/user.rs '} else { users::pw_find(&passwd, By::Name(&user)) };' '} else { None };'
rs "inet for a user etc/passwd doesn't list" 33 cmd/enter/inside.rs 'gl.push(3003);' ''
rs "a listed user's groups from etc/group" 33 cmd/enter/inside.rs 'gl.extend(users::groups_of(&os::etc("group"), &w.n, w.g));' ''
rs "its line's home" 33 cmd/enter/user.rs 'let h = if !ph.is_empty() { ph } else if' 'let h = if false { ph } else if'
rs "its line's shell" 33 cmd/enter/landed.rs 'if !w.ps.is_empty() { sh = w.ps.clone(); } else if' 'if false { sh = w.ps.clone(); } else if'
rs "the drop read back" 40 cmd/enter/inside.rs 'if !held {' 'if false {'
rs "the groups held read back" 40 cmd/enter/inside.rs 'for x in &hs { if !gs.contains(x) { held = false; } }' ''
rs "the session enters su's folder" 37 cmd/enter/landed.rs 'if std::env::set_current_dir(&d.dir).is_err() {' 'if true {'
rs "--dir a full path alone" 37 cmd/enter/mod.rs 'if !Path::new(s).is_absolute() {' 'if false {'
rs "the same folder by device and inode, or home" 26 cmd/enter/landed.rs '} else if devino(".").unwrap_or_default() != d.dirid || os::rig_fault("dir-other-view") {' '} else if os::rig_fault("dir-other-view") {' kernel-rig
rs "--dir's folder read in the caller's view" 37 cmd/enter/mod.rs 'Some(x) => d.dirid = x,' 'Some(_) => d.dirid = String::new(),'
rs "Linux's umask for a session" 5 cmd/enter/landed.rs 'crate::sys::set_umask(0o022);' ''
rs "the user's run/user folder made by the door" 5 cmd/enter/inside.rs 'if !std::path::Path::new(&ruu).is_dir() {' 'if false {'
rs "run/user made by the door when missing" 5 cmd/enter/inside.rs 'if !std::path::Path::new(&ru).is_dir() {' 'if false {'
rs "a home's mode the table's home/* line" 8 cmd/enter/inside.rs 'let hm = table::mode_of(&lay, hk)' 'let hm = Some(String::from("0755"))'
rs "root's home by the table's root line" 8 cmd/enter/inside.rs 'let hk = if w.u == 0 { "root" } else { "home/*" };' 'let hk = "home/*";'
rs "a home's owner before its mode" 8 cmd/enter/inside.rs $'let ok = doit(g, &format!("chown {}:{} {h}", w.u, w.g), || os::chown(h, w.u, w.g))\n            && doit(g, &format!("chmod {hm} {h}"), || os::chmod(h, &hm));' $'let ok = doit(g, &format!("chmod {hm} {h}"), || os::chmod(h, &hm))\n            && doit(g, &format!("chown {}:{} {h}", w.u, w.g), || os::chown(h, w.u, w.g));'
rs "busybox's sh the default shell" 14 cmd/enter/landed.rs 'if sh.is_empty() { sh = os::bin("sh"); }' 'if sh.is_empty() { sh = os::sysp("/system/bin/sh"); }'
rs "the door's root from its real path, through a link under another name" 41 main.rs 'let next = std::fs::read_link(&p).ok()?;' 'let next: std::path::PathBuf = None?;'

# ---------------------------------------------------------------- the environment, environ.rs
rs "Android's own variables taken by the list's names alone" 5 environ.rs ' && want.iter().any(|w| w == n)' ''
rs "no name a session may not take, whatever list names it" 30 environ.rs 'want.retain(|n| ok_name(n));' ''
rs "no socket of a service's, whatever list names it" 30 environ.rs ' || n.starts_with("ANDROID_SOCKET_")' ''
rs "the first line of a name stands" 39 environ.rs ' && !got.iter().any(|(g, _)| g == n)' ''
rs "a line under a property only while it holds" 39 environ.rs 'v == "*" || v == now' 'true || v == now'
rs "any value of a property, by its star" 39 environ.rs 'v == "*" || v == now' 'v == now'
rs "no value init would build of a property" 39 environ.rs ' && !v.contains("${")' ''
rs "the class paths by load_exports" 39 environ.rs '["load_exports", f] if runs' '["no_exports", f] if runs'
rs "the door says when no line of Android's was read" 39 environ.rs 'if got.is_empty() {' 'if false {'
rs "Android 7's PATH from init's first child by its start" 39 os/ids.rs 'Some((after.get(19)?.parse().ok()?, pid))' 'Some((0, pid))'
rs "Android 7's PATH from a child of init's alone" 39 os/ids.rs 'if after.get(1)? != "1" { return None; }' ''
rs "a process's name holding what follows it in stat" 39 os/ids.rs "rsplit_once(')')" "split_once(')')"
rs "TMPDIR the tree's own tmp" 5 environ.rs 'words.push(format!("TMPDIR={}", os::tmp()));' ''
rs "LANG for every session" 5 environ.rs 'words.push("LANG=C.UTF-8".into());' ''
rs "XDG_RUNTIME_DIR for a user" 5 environ.rs 'words.push(format!("XDG_RUNTIME_DIR={}", os::run(&format!("user/{u}"))));' ''
rs "no XDG_RUNTIME_DIR for every user alike" 18 environ.rs 'if let Some(u) = u {' 'if let Some(u) = u.or(Some(0)) {'
rs "the tree's usr/local/bin on PATH" 5 environ.rs 'format!("{}:{}:{}", os::local_bin(), os::bin("")' 'format!("{}{}:{}", "", os::bin("")'

# ---------------------------------------------------------------- the users, users.rs
rs "a passwd line's home a full path" 33 users.rs $'if !get(5).starts_with(\'/\') { bad = Some(format!("its home, \'{}\', is no full path", get(5))); }' ''
rs "a passwd line's number digits alone" 33 users.rs $'if number(get(2)).is_none() { bad = Some(format!("its number, \'{}\', is none", get(2))); }' ''
rs "a group by its members alone" 33 users.rs "if !members.split(',').any(|m| m == name) { continue; }" ''
rs "a group line's number digits alone" 33 users.rs 'match number(num) {' 'match Some(num.parse::<u32>().unwrap_or(0)) {'

# ---------------------------------------------------------------- the memory limit, os/memory.rs
rs "the memory limit in a session" 66 cmd/enter/inside.rs 'os::limit_memory(g, |l| note(&format!("    {l}")))' 'Ok::<(), String>(())'
rs "the memory limit before dinit" 69 cmd/initrc/mod.rs 'os::limit_memory(false, |l| say(&format!("    {l}")))' 'Ok::<(), String>(())'
rs "the memory limit's guide does nothing" 66 os/memory.rs 'if guide { return Ok(()); }' ''
rs "the memory limit's least" 67 os/memory.rs '.filter(|n| *n >= LEAST)' ''
rs "the memory limit in whole pages" 66 os/memory.rs 'mem / 3 & PAGES' 'mem / 3'
rs "the memory limit written only when it is another" 66 os/memory.rs 'if read(&f) != n { write(&f, &n)?; }' 'write(&f, &n)?;'
rs "the memory limit raised in v1's order" 66 os/memory.rs 'mem > now' 'false'
rs "no group left without its memory limit" 67 os/memory.rs 'if set.is_err() && new {' 'if false {'
rs "a group that was there kept when its new limit is refused" 67 os/memory.rs 'if set.is_err() && new {' 'if set.is_err() {'
rs "memory groups told by what the kernel has" 68 os/memory.rs 'names_memory(&format!("{m}/cgroup.controllers")).then_some((m, false))' 'Some((m, false))'
rs "memory handed on to v2's groups" 61 os/memory.rs 'write(&handed, "+memory")?;' '' kernel-rig mem
rs "the memory limit's swap" 61 os/memory.rs '("memory.swap.max", swap)' '("memory.swap.max", mem)' kernel-rig mem
rs "a session in the memory group" 62 os/memory.rs 'write(&format!("{dir}/cgroup.procs"), "$$")?;' '' kernel-rig mem

# ---------------------------------------------------------------- the boot entry, initrc.rs
rs "the boot entry's proof of its own path" 21 cmd/initrc/mod.rs 'if !same_file(&format!("{}{me}", os::sysp("/proc/1/root")), &me) {' 'if false {'
rs "the boot entry's refusal of any caller but root" 19 cmd/initrc/mod.rs 'if uid != Some(0) {' 'if false {'
rs "the boot entry proves it stands in init's view" 19 cmd/initrc/mod.rs 'if os::view_of("self").unwrap_or_default() != vinit {' 'if false {'
rs "the tree's labels looked at" 72 cmd/initrc/labels.rs 'Ok(wrong) if wrong.is_empty() => return,' 'Ok(_) if true => return,'
rs "the tree's labels set only when they are wrong" 72 cmd/initrc/labels.rs 'Ok(wrong) if wrong.is_empty() => return,' ''
rs "a relabel asked for until it ended well" 72 cmd/initrc/labels.rs 'let _ = std::fs::write(&asks, "");' ''
rs "a relabel done is asked for no more" 72 cmd/initrc/labels.rs 'let _ = std::fs::remove_file(&asks);' ''
rs "a relabel asked for by hand needs no look" 72 cmd/initrc/labels.rs 'if !std::path::Path::new(&asks).exists() {' 'if true {'
rs "the hostname set at a new boot alone" 43 cmd/initrc/mod.rs 'if newboot { hostname::set(); }' 'hostname::set();'
rs "a comment in etc/hostname is no name" 18 cmd/initrc/hostname.rs " && !l.starts_with('#')" ''
rs "the hostname set again after Android's init" 74 cmd/initrc/hostname.rs 'if now(kernel) == ANDROIDS {' 'if false {'
rs "a hostname typed meanwhile stays" 74 cmd/initrc/hostname.rs 'if now(kernel) == ANDROIDS {' 'if now(kernel) != name {'
rs "nothing waits for the hostname past Android's boot" 74 cmd/initrc/hostname.rs 'if last { return; }' ''
rs "no process for the hostname with Android up" 18 cmd/initrc/hostname.rs ' || booted() { return; }' ' { return; }'
rs "a new boot only when initrc mounted run" 18 cmd/initrc/ram.rs 'if *p == "run" { newboot = true; }' ''
rs "the root's own mount before run" 79 cmd/initrc/mod.rs $'    ram::own_mount();\n    let newboot = ram::ram_folders(&lay);' $'    let newboot = ram::ram_folders(&lay);\n    ram::own_mount();'
rs "the root's own mount left as it is when made" 79 cmd/initrc/ram.rs 'if mounted(&r) {' 'if false {'
rs "no mount of the root over one inside it" 79 cmd/initrc/ram.rs '} else if let Some(p) = os::mounted_inside(&r) {' '} else if let Some(p) = None::<String> {'
rs "the root's mount keeps the options it had" 79 os/selfmount.rs 'let opts = format!("{},suid", options(dir));' 'let opts = "suid".to_string();'
rs "a refused mount of the root taken off again" 79 os/selfmount.rs 'if fault("fail-remount") { let _ = super::umount(dir);' 'if fault("fail-remount") {'
rs "a RAM folder already mounted left as it is" 43 cmd/initrc/ram.rs $'left as it is"));\n            continue;' $'left as it is"));'
rs "a RAM folder's label from the table" 18 cmd/initrc/ram.rs 'if os::chown(path, u, g).is_err() || os::set_label(path, &row.label).is_err() {' 'if os::chown(path, u, g).is_err() {'
rs "/dev/shm left as it is when mounted" 43 cmd/initrc/ram.rs 'if mounted(&shm) {' 'if false {'
rs "a valid machine-id kept" 43 cmd/initrc/ram.rs 'if !hex(&cur) {' 'if true {'
rs "a RAM folder unmounted again when its label fails" 43 cmd/initrc/ram.rs 'let _ = os::umount(path);' ''
rs "dinit started with the one environment" 18 cmd/initrc/mod.rs 'c.args(dargs).env_clear().envs(' 'c.args(dargs).envs('
rs "the boot entry's one umask" 18 cmd/initrc/mod.rs 'crate::sys::set_umask(0o022);' ''
rs "a broken pipe ends the session's programs" 78 sys/mod.rs '    set_signal(c::SIGPIPE, SIG_DFL);' ''
rs "tmp in RAM only by fstab's word" 18 cmd/initrc/ram.rs 'let mut ram = vec![("run", os::run(""))];' 'let mut ram = vec![("run", os::run("")), ("tmp", os::tmp())];'
rs "fstab's tmp line by its path and type" 44 cmd/initrc/ram.rs 'if w.get(1) == Some(&tmpp.as_str()) && w.get(2) == Some(&"tmpfs") {' 'if true {'
rs "fstab's options added for tmp" 44 cmd/initrc/ram.rs 'if *p == "tmp" && ft != "defaults" { o = format!("{o},{ft}"); }' ''
rs "fstab's options checked" 44 cmd/initrc/ram.rs 'if !ft.chars().all(|c| c.is_ascii_alphanumeric() || "=,._%-".contains(c)) {' 'if false {'
rs "run/user at a new boot" 18 cmd/initrc/ram.rs 'if newboot || !std::path::Path::new(&ru).is_dir() {' 'if false {'
rs "sshd's environment written" 18 cmd/initrc/sshenv.rs 'let ok = os::mkdir_all(&s).is_ok()' 'let ok = false && os::mkdir_all(&s).is_ok()'

# sud and its stand-ins: the kernel rig's rows
. "$HERE/test/mutants-sud.sh"

# ---------------------------------------------------------------- base-layout, the installer's shell tool
# layout-rig takes no case: the whole rig runs, 0 standing for it
row "a users' file written only when missing" 0 's/put "\[ -e \$P \] || \[ -L \$P \] || /put "[ -L $P ] || /' usr/bin/base-layout layout-rig
row "a users' file never written through a link" 0 's/ || \[ -L \$P \] || / || /' usr/bin/base-layout layout-rig
row "an empty users' file never moved into place" 0 's/put "\[ ! -s \$P.new \] || mv -n/put "mv -n/' usr/bin/base-layout layout-rig
row "a group already 65533: no nogroup beside it" 0 '/case \$ufgs in \*" \${ux#\*:} "\*) continue ;; esac/d' usr/lib/base/users layout-rig
row "a group of Android's named sshd: Alpine's sshd group left out" 0 '/case \$ufg in "\${ux%%:\*}":\*|/d' usr/lib/base/users layout-rig
/usr/bin/rm -rf "$M" "$M.out" "$M.build" "$M".whole-*
[ "$bad" = 0 ] && echo "enter-mutants: every mutant caught" || echo "enter-mutants: a mutant went through"
[ "$bad" = 0 ]
