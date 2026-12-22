"""tty_facts.py: what a case of tty-cases.py reads beside the terminal: its
words, CASE FOLDER PROGRAM, the processes a start left, the file it marked.
"""
import os
import sys
import time

CASE, WORK, PROG = sys.argv[1:4]
MARK = os.path.join(WORK, "mark")


def p(*words):
    return [PROG, *map(str, words)]


def procs(name):
    """Every live process whose program's file has that name: pid, real uid."""
    for d in filter(str.isdigit, os.listdir("/proc")):
        try:
            if os.path.basename(os.readlink(f"/proc/{d}/exe")) == name:
                s = open(f"/proc/{d}/status").read()
                if "State:\tZ" not in s:
                    yield int(d), int(s.split("Uid:")[1].split()[0])
        except OSError:
            pass


def parent(d):
    """A process's parent, "" once it is gone."""
    try:
        return open(f"/proc/{d}/stat").read().rsplit(")", 1)[1].split()[1]
    except OSError:
        return ""


def left():
    time.sleep(0.4)
    print("left", len(list(procs("sud-tty"))))


def marked():
    print("mark", open(MARK).read().strip().replace("\n", "|") if os.path.exists(MARK) else "none")


def busy():
    """Whether anything of the start turns in a circle."""
    def ticks():
        n = 0
        for name in ("bionicbox", "sud-tty"):
            for d, _ in procs(name):
                try:
                    f = open(f"/proc/{d}/stat").read().rsplit(")", 1)[1].split()
                    n += int(f[11]) + int(f[12])
                except OSError:
                    pass
        return n
    a = ticks()
    time.sleep(0.6)
    print("busy", "yes" if ticks() - a > 12 else "no")
