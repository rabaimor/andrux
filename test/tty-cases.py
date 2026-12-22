#!/usr/bin/env python3
"""tty-cases.py CASE FOLDER PROGRAM: one case of the kernel rig's terminal, what
the caller saw of it printed as facts. The rig runs each case twice, once with
PROGRAM the test program itself, test/sud-tty.c, as a setuid file the kernel
starts, once with it the stand-in su, and holds the second to the first.
FOLDER is where a case keeps its files. The facts: "job ...", the job's change as
the shell saw it; "settings ...", the terminal's beside its first ones; "screen
...", every byte shown; "missing ...", a text that never came; tty_facts.py's.
The cases of the start itself are tty_starts.py's.
"""
import os
import signal
import time

import tty_starts
from tty_facts import CASE, MARK, WORK, busy, left, marked, p, procs
from tty_term import Term

SCRIPT = ["/usr/bin/bash", "-c"]


def dev(t):
    t.run(p("ids", "dev", "front", "size", "exit", 7))
    t.done()


def resize(t):
    t.run(p("size", "wait"))
    t.expect("waiting")
    t.size(44, 111)
    t.expect("size 44 111")
    t.type("\x03")
    t.done()


def keys(t):
    """Ctrl+C, then Ctrl+\\, each with a child in the program's group."""
    for k in ("\x03", "\x1c"):
        t.run(p("child", "wait"))
        t.expect("waiting")
        t.type(k)
        t.wait()
        left()
    t.settings()
    t.screen()


def stop(t):
    t.run(p("cont", "line", "exit", 4))
    t.expect("ready")
    t.type("\x1a")
    t.wait()
    t.settings()
    t.ask("fg")
    t.expect("continued")
    t.type("hello\n")
    t.done()


def back(t):
    t.run(p("cont", "line", "exit", 4))
    t.expect("ready")
    t.type("\x1a")
    t.wait()
    t.ask("bg")
    t.wait()
    t.settings()
    t.ask("fg")
    t.expect("continued")
    t.expect("continued")
    t.type("hello\n")
    t.done()


def itself(t):
    """A program that stops itself, by the one signal nothing can hold."""
    t.run(p("raise", 19, "line", "exit", 4))
    t.wait()
    t.settings()
    t.ask("fg")
    t.expect("ready")
    t.type("hello\n")
    t.done()


def behind(t):
    """Started in the background."""
    t.run(p("line", "exit", 4), front=False)
    t.wait()
    t.settings()
    t.ask("fg")
    time.sleep(0.3)
    t.type("hello\n")
    t.done()


def alone(t):
    """No shell above: Ctrl+Z stops nothing."""
    t.expect("ready")
    t.type("\x1a")
    t.wait(0.7)
    t.type("hello\n")
    t.done()


def script(t):
    """Ctrl+C ends a script's loop, not one start of it."""
    t.run([*SCRIPT, 'for i in 1 2 3; do "$@"; echo "after $?"; done; echo end', "x", *p("child", "wait")])
    t.expect("waiting")
    t.type("\x03")
    t.done()
    left()


def pipein(t):
    t.run([*SCRIPT, 'echo data | "$@"', "x", *p("in", "dev", "line", "exit", 4)])
    t.expect("ready")
    time.sleep(0.3)
    t.type("typed\n")
    t.done()


def pipeout(t):
    """What is typed shows by the terminal, the program's lines by the pipe: two
    ways to one screen, either first on a busy machine, so the pipe's reader
    shows each line a moment after it came."""
    t.run([*SCRIPT, '"$@" | while IFS= read -r l; do sleep 0.3; echo "$l"; done', "x", *p("dev", "line", "exit", 4)])
    t.expect("ready")
    time.sleep(0.3)
    t.type("typed\n")
    t.done()


def tofile(t):
    out = os.path.join(WORK, "out")
    t.run(p("ids", "dev", "size", "exit", 4), stdout=out)
    t.done()
    print("file", open(out).read().replace("\n", "|"))


def flood(t):
    """1 MB of every byte each way at once, the terminal raw."""
    import threading
    n = 1 << 20
    want = bytes((i * 7 + i // 251) & 255 for i in range(n))
    t.run(p("flood", n, "exit", 4))
    t.expect("raw\n")
    at = t.at

    def typed():
        i = 0
        while i < n:
            i += os.write(t.m, want[i:i + 4096])
    w = threading.Thread(target=typed, daemon=True)
    w.start()
    end = time.monotonic() + 30
    while len(t.seen) - at < n and time.monotonic() < end:
        t.read(0.2)
    print("bytes", "ok" if t.seen[at:at + n] == want else f"bad, {len(t.seen) - at} read")
    t.seen = t.seen[:at] + t.seen[at + n:]
    t.done()


def killed(t):
    t.run(p("wait"))
    t.expect("waiting")
    for d, _ in procs("sud-tty"):
        os.kill(d, signal.SIGKILL)
    t.done()


def term(t):
    t.run(p("wait"))
    t.expect("waiting")
    t.ask("kill", 15)
    t.done()


def gone(t):
    """The caller's own process killed: through sud its program is hung up."""
    t.run(p("child", "wait"))
    t.expect("waiting")
    t.ask("kill", 9)
    t.wait()
    left()


def hangup(t):
    t.run(p("child", "wait"))
    t.expect("waiting")
    t.hangup()
    left()


def nohup(t):
    """The terminal closed under a job that ignores the hangup."""
    t.run(p("sleep", 1200, "mark", MARK), ignore=[1])
    time.sleep(0.3)
    t.hangup()
    busy()
    time.sleep(0.8)
    marked()


def apart(t):
    """What the program leaves running outlives it."""
    t.run(p("apart", MARK, "exit", 4))
    t.done()
    time.sleep(0.9)
    marked()


def late(t):
    """The same, still in the program's own group, the one in front."""
    t.run(p("late", MARK, "exit", 4))
    t.done()
    time.sleep(0.9)
    marked()


def orphan(t):
    """A read by a job in the background with no shell above it."""
    t.run([*SCRIPT, '("$@" &)', "x", *p("ignore", 1, "sleep", 500, "line", "mark", MARK)])
    t.wait()
    t.settings()
    time.sleep(0.8)
    busy()
    marked()


def long(t):
    """More words than one buffer of a socket holds."""
    t.run(p("mark", MARK, "x" * 100000, "exit", 6))
    t.wait()
    marked()


def words(t):
    t.run(p("say", "a\udcff\udcfeb", "umask", "exit", 4), umask=0o027)
    t.done()


def secret(t):
    """A program that turns its echo off before it asks: what is typed the
    moment it asks is never shown."""
    shown = 0
    for _ in range(40):
        at = t.at = len(t.seen)
        t.run(p("secret", "exit", 4))
        t.expect("secret? ")
        t.type("hush\n")
        t.expect("read 5")
        while not t.ask("state"):
            t.read(0.01)
        shown += b"hush" in t.seen[at:]
    print("shown", shown, "of 40")


t = Term(alone=p("line", "exit", 4)) if CASE == "alone" else Term()
try:
    (globals().get(CASE) or getattr(tty_starts, CASE))(t)
finally:
    t.end()
