"""tty_term.py: a terminal and the shell a caller has on it, for tty-cases.py.

Term opens a pseudo-terminal, as a terminal program does, and starts on it a
small shell of uid 2000 with job control: a session of its own, each job in a
group of its own, the terminal handed to it and taken back. It never sets the
terminal's settings, so what a job leaves behind can be seen. A case types on
the terminal, reads its screen and asks the shell what became of the job.
Run by the namespace's root, inside kernel-rig.sh.
"""
import fcntl
import json
import os
import resource
import select
import signal
import socket
import struct
import termios
import time

UID, GID, GROUPS = 2000, int(os.environ.get("GID", 2000)), [1015, 3003]
KEYS = (signal.SIGINT, signal.SIGQUIT, signal.SIGTSTP, signal.SIGTTIN, signal.SIGTTOU)


def drop():
    os.setgroups(GROUPS)
    os.setresgid(GID, GID, GID)
    os.setresuid(UID, UID, UID)
    resource.setrlimit(resource.RLIMIT_CORE, (0, 0))


def said(st):
    """A wait status in words."""
    if os.WIFSTOPPED(st):
        return f"stopped {os.WSTOPSIG(st)}"
    if os.WIFSIGNALED(st):
        return f"signal {os.WTERMSIG(st)}"
    return f"exit {os.WEXITSTATUS(st)}"


def start(slave, a):
    """In the job's own process: its files, its signals, its program."""
    files = [slave if a[k] is None else os.open(a[k], os.O_RDWR | os.O_CREAT, 0o666) for k in ("stdin", "stdout")]
    os.dup2(files[0], 0)
    os.dup2(files[1], 1)
    os.dup2(slave, 2)
    os.umask(a["umask"])
    for s in (*KEYS, signal.SIGHUP, signal.SIGPIPE):
        signal.signal(s, signal.SIG_IGN if s in a["ignore"] else signal.SIG_DFL)
    argv = [w.encode("utf-8", "surrogateescape") for w in a["argv"]]
    try:
        os.execve(argv[0], argv, {"PATH": "/usr/bin", "TERM": "xterm"})
    except OSError as e:
        os.write(2, f"rig: {a['argv'][0]}: {e}\n".encode())
    os._exit(126)


def shell(slave, ctl):
    """The caller's shell: one job at a time, each order answered."""
    os.setsid()
    fcntl.ioctl(slave, termios.TIOCSCTTY, 0)
    for s in KEYS:
        signal.signal(s, signal.SIG_IGN)
    drop()
    me, job = os.getpgrp(), 0
    while m := ctl.recv(1 << 20):
        op, a = json.loads(m)
        said_ = ""
        try:
            if op == "run":
                job = os.fork()
                if job == 0:
                    os.setpgid(0, 0)
                    if a["front"]:
                        os.tcsetpgrp(slave, os.getpid())
                    start(slave, a)
                said_ = str(job)
            elif op == "fg":
                os.tcsetpgrp(slave, job)
                os.killpg(job, signal.SIGCONT)
            elif op == "bg":
                os.killpg(job, signal.SIGCONT)
            elif op == "kill":
                os.kill(job, a)
            elif op == "state":
                p, st = os.waitpid(job, os.WNOHANG | os.WUNTRACED)
                if p:
                    said_ = said(st)
                    os.tcsetpgrp(slave, me)
        except OSError as e:
            said_ = f"rig: {op}: {e}"
        ctl.send(json.dumps(said_).encode())
    os._exit(0)


class Term:
    """alone: the job started as the session's own leader, no shell above it."""

    def __init__(self, rows=33, cols=99, alone=None):
        self.m, slave = os.openpty()
        self.size(rows, cols)
        self.first = termios.tcgetattr(self.m)
        self.seen, self.at, self.job, self.state = b"", 0, 0, ""
        self.ctl, there = socket.socketpair(socket.AF_UNIX, socket.SOCK_SEQPACKET)
        self.alone = alone is not None
        self.sh = os.fork()
        if self.sh == 0:
            os.close(self.m)
            self.ctl.close()
            if self.alone:
                os.setsid()
                fcntl.ioctl(slave, termios.TIOCSCTTY, 0)
                drop()
                start(slave, self.how(alone))
            shell(slave, there)
        os.close(slave)
        there.close()
        self.job = self.sh

    @staticmethod
    def how(argv, front=True, ignore=(), stdin=None, stdout=None, umask=0o022):
        return dict(argv=argv, front=front, ignore=list(ignore), stdin=stdin, stdout=stdout, umask=umask)

    def ask(self, op, a=None):
        self.ctl.send(json.dumps([op, a]).encode())
        return json.loads(self.ctl.recv(1 << 20) or '""')

    def run(self, argv, **k):
        self.job, self.state = int(self.ask("run", self.how(argv, **k))), ""

    def size(self, rows, cols):
        fcntl.ioctl(self.m, termios.TIOCSWINSZ, struct.pack("4H", rows, cols, 0, 0))

    def read(self, secs):
        """What the terminal shows within secs, added to the screen."""
        r, _, _ = select.select([self.m], [], [], secs)
        if not r:
            return b""
        try:
            b = os.read(self.m, 65536)
        except OSError:
            b = b""
        self.seen += b
        return b

    def expect(self, text, secs=5):
        """The screen until it shows text after what was last expected."""
        end = time.monotonic() + secs
        while (i := self.seen.find(text.encode(), self.at)) < 0:
            left = end - time.monotonic()
            if left <= 0:
                print(f"missing: {text!r}")
                return False
            self.read(min(left, 0.2))
        self.at = i + len(text.encode())
        return True

    def type(self, text):
        os.write(self.m, text.encode())

    def wait(self, secs=5):
        """The job's next change, said and returned: stopped N, signal N, exit N."""
        end = time.monotonic() + secs
        while time.monotonic() < end:
            if self.alone:
                p, st = os.waitpid(self.sh, os.WNOHANG | os.WUNTRACED)
                self.state = said(st) if p else ""
            else:
                self.state = self.ask("state")
            if self.state:
                break
            self.read(0.02)
        while self.read(0.05):
            pass
        print(f"job {self.state or 'running'}")
        return self.state

    def settings(self):
        """The terminal's settings beside those it had first."""
        try:
            now = termios.tcgetattr(self.m)
        except termios.error as e:
            return print(f"settings {e}")
        off = [n for n, k in (("ICANON", 3), ("ECHO", 3), ("ISIG", 3), ("OPOST", 1), ("ICRNL", 0)) if not now[k] & getattr(termios, n)]
        print("settings " + ("as before" if now == self.first else "changed, off: " + " ".join(off)))

    def screen(self):
        print("screen " + self.seen.decode("utf-8", "backslashreplace").replace("\r\n", "|").encode("unicode_escape").decode())

    def done(self, secs=5):
        """The job's end, the settings it left and all the screen showed."""
        self.wait(secs)
        self.settings()
        self.screen()

    def hangup(self):
        os.close(self.m)

    def end(self):
        """The shell gone, whatever the case did."""
        try:
            self.ctl.close()
            os.kill(self.sh, signal.SIGKILL)
            os.waitpid(self.sh, 0)
        except OSError:
            pass
