# kernel-rig-tty.sh: kernel-rig.sh's cases 29 to 50 and 57, the caller's terminal
# under a program sud started, sourced inside its sandbox. Each case runs
# twice: the test program, test/sud-tty.c, as a setuid file the kernel itself
# starts, from a mount without nosuid, then the same words through su and sud.
# What the caller saw, every byte of its screen, its shell's word on the job
# and its terminal's settings, must be the same.

T=$S/w/t
mkdir -p "$S/suid" "$T"
chmod 1777 "$T"
mount -t tmpfs -o mode=755,nodev tmpfs "$S/suid" || { bad "29 no mount that honours setuid"; return; }
cp "$S/out/sud-tty" "$S/suid/sud-tty"
cp "$S/out/sud-tty" "$R/usr/lib/test/sud-tty"
chown 0:0 "$S/suid/sud-tty"; chmod 4755 "$S/suid/sud-tty"
target 4755 0:0 "$R/usr/lib/test/sud-tty"

# one case by one start: its facts to $S/m or $S/o, nothing of it left
tty_case() { # tty_case CASE PROGRAM FILE
	rm -f "$T/mark" "$T/out"
	timeout -s KILL 60 python3 "$S/out/tty-cases.py" "$1" "$T" "$2" > "$S/$3" 2>&1
	pkill -KILL -x sud-tty; pkill -KILL -x su
}
# like N CASE TEXT [FACT]...: the kernel's own start shows each FACT, and the
# start through sud all that the kernel's shows, no more and no less
like() {
	local n=$1 c=$2 t=$3 f
	shift 3
	tty_case "$c" "$S/suid/sud-tty" m
	tty_case "$c" "$R/usr/lib/sud/su" o
	for f in "$@"; do
		grep -qxF -- "$f" "$S/m" || { bad "$n $t: the kernel's own start does not show '$f'" "$(cat "$S/m")"; return; }
	done
	if cmp -s "$S/m" "$S/o"; then ok "$n $t"; else bad "$n $t" "$(diff "$S/m" "$S/o")"; fi
}

like 29 dev "/dev/tty is there, the terminal its files, its group in front, the caller's size" "job exit 7" \
	"screen ids 2000 0 0|devtty yes|files 1 1 1|front yes|size 33 99|"
like 30 resize "a new size reaches it at once" "job signal 2"
like 31 keys "Ctrl+C and Ctrl+\\ end it and its child, and the caller's shell hears by which signal" "job signal 2" "job signal 3" "left 0"
like 32 stop "Ctrl+Z stops it, the settings back; fg goes on" "job stopped 20" "settings as before" "job exit 4"
like 33 back "bg, then its read stops it, then fg" "job stopped 20" "job stopped 21" "job exit 4"
like 34 itself "it stops itself; fg goes on" "job stopped 19" "job exit 4"
like 35 behind "started in the background, its read stops it; fg goes on" "job stopped 21" "job exit 4"
like 36 alone "no shell above: Ctrl+Z stops nothing" "job running" "job exit 4"
like 37 script "Ctrl+C ends a script's loop, not one start of it" "job signal 2" "left 0"
like 38 pipein "its input a pipe, /dev/tty there all the same" "job exit 4"
like 39 pipeout "its output a pipe, /dev/tty there all the same" "job exit 0"
like 40 tofile "its output a file, kept" "job exit 4" "file ids 2000 0 0|devtty yes|files 1 0 1|size 33 99|"
like 41 flood "1 MB of every byte each way at once" "bytes ok" "job exit 4" "settings as before"
like 42 killed "it is killed: the caller's shell hears it, the settings back" "job signal 9" "settings as before"
like 43 term "SIGTERM to the caller's own process" "job signal 15" "settings as before"
like 44 hangup "the terminal closed: it and its child end" "left 0"
like 45 nohup "the terminal closed under one that ignores the hangup: it goes on, nothing turns in a circle" "mark ids 2000 0 0" "busy no"
like 46 apart "what it leaves running lives on" "job exit 4" "mark ids 2000 0 0"
like 46 late "the same, in its own group" "job exit 4" "mark ids 2000 0 0"
like 47 orphan "a read in the background with no shell above: it goes on, nothing turns in a circle" "mark ids 2000 0 0" "busy no"
like 48 long "more words than one buffer of a socket holds" "job exit 6" "mark ids 2000 0 0"
like 49 words "its words' own bytes and the caller's umask" "job exit 4"
like 57 secret "typed the moment a program asks, its echo off by then: never shown" "shown 0 of 40"
# the caller's own process killed: no model, since the kernel's start has none
tty_case gone "$R/usr/lib/sud/su" o; rc=0
check "50 su killed: the program and its child are hung up" eval 'has "job signal 9" && has "left 0"'
tty_case deaf "$R/usr/lib/sud/su" o; rc=0
check "50 su killed under one that ignores the hangup: it lives on" has "mark ids 2000 0 0"
GID=0 tty_case deaf "$R/usr/lib/sud/su" o; rc=0
check "50 the same for a caller of group 0" has "mark ids 2000 0 0"
