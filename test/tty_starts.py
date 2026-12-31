"""tty_starts.py: cases of tty-cases.py about the start itself: held at one of
its steps, sud ended and started again under it, and stock busybox's su and
login, whose shell must have job control. busybox prints its prompt before it
turns the echo off (libbb/bb_askpass.c), so a password typed in that instant
shows: 244 of 600 times by the kernel's own start, 63 of 600 through sud, on a
busy machine, 2026-12-22. So the typist here waits a moment, as a hand does;
tty-cases.py's secret is the case of a program that turns it off first.
"""
import os
import signal
import time

from tty_facts import MARK, PROG, WORK, left, marked, p, parent, procs


def held(t):
    """A start held at one step by the rig's build of sud, and what comes then:
    a key, "close" the terminal, "su" killed, or "kill" sud's own process."""
    hold, act, sud = os.environ["HOLD"], os.environ["ACT"], os.environ["SUD"]
    t.run(p("mark", MARK, "wait"))
    end = time.monotonic() + 5
    while not os.path.exists(hold.replace("hold-", "held-")):
        if time.monotonic() > end:
            print("missing: the hold")
            break
        time.sleep(0.01)
    if act == "close":
        t.hangup()
    elif act == "su":
        t.ask("kill", 9)
    elif act == "kill":
        # found first, then killed: the kernel ends the program with it at once
        for d in [d for d, _ in procs("bionicbox") if parent(d) == sud]:
            os.kill(d, signal.SIGKILL)
    else:
        t.type({"c": "\x03", "quit": "\x1c", "z": "\x1a"}[act])
    time.sleep(0.15)
    os.unlink(hold)
    time.sleep(0.4)
    if act not in ("close", "kill"):
        # at the last step the key is the program's own and changes the job;
        # Ctrl+\\ first has the kernel write a core, slow on a busy machine
        t.wait(5 if hold.endswith("-go") else 0.3)
    marked()
    print("real root", len([u for name in ("sud-tty", "bionicbox") for d, u in procs(name) if u == 0 and str(d) != sud and act in ("close", "su", "kill")]))
    if act != "close":
        t.ask("kill", 9)
    left()
    print("rest", len(list(procs("bionicbox"))) - 1)


def deaf(t):
    """su killed under a program that ignores the hangup: it lives on."""
    t.run(p("ignore", 1, "sleep", 700, "mark", MARK))
    time.sleep(0.3)
    t.ask("kill", 9)
    time.sleep(0.8)
    marked()


def restart(t):
    """sud ended and started again under a session: FILE says when."""
    t.run(p("line", "line", "exit", 5))
    t.expect("ready")
    t.type("one\n")
    t.expect("line one")
    t.expect("ready")
    open(os.path.join(WORK, "now"), "w").close()
    while not os.path.exists(os.path.join(WORK, "done")):
        time.sleep(0.02)
    t.type("two\n")
    t.done()


def stock(t):
    """busybox's own su: its shell has job control, a job inside stopped and
    brought back."""
    t.run([PROG, "sys"])
    t.expect("Password: ")
    time.sleep(0.3)
    t.type("syspw\n")
    shell(t)


def inner(t):
    """su's shell stopped from outside while a job of its is in front, then fg:
    whose Ctrl+C is it then?"""
    t.run([PROG, "sys"])
    t.expect("Password: ")
    time.sleep(0.3)
    t.type("syspw\n")
    t.expect("$ ")
    time.sleep(0.3)
    t.type("sleep 100\n")
    time.sleep(0.4)
    for d, _ in procs("busybox"):
        os.kill(d, signal.SIGSTOP)
    for d, _ in procs("su"):
        os.kill(d, signal.SIGSTOP)
    t.wait()
    t.ask("fg")
    time.sleep(0.3)
    t.type("\x03")
    time.sleep(0.4)
    print("the job", "goes on" if os.system("pgrep -x sleep > /dev/null") == 0 else "ended")
    t.screen()
    os.system("pkill -KILL -x sleep")
    t.ask("kill", 9)


def stocklogin(t):
    t.run([PROG])
    t.expect("login: ")
    t.type("sys\n")
    t.expect("Password: ")
    time.sleep(0.3)
    t.type("syspw\n")
    shell(t)


def shell(t):
    """Each line typed once the shell waits for it, as a hand would."""
    def ready():
        t.expect("$ ")
        time.sleep(0.3)
    ready()
    t.type("sleep 100\n")
    time.sleep(0.3)
    t.type("\x1a")
    t.expect("Stopped")
    ready()
    t.type("fg\n")
    time.sleep(0.3)
    t.type("\x03")
    ready()
    t.type("cd /; exec 3</dev/tty && echo tty; umask; exit 3\n")
    t.done()
