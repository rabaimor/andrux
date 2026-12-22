#!/usr/bin/env python3
"""extern-check.py: each function of bionic's that bionicbox declares by hand,
held against the NDK's own prototype for the three processors.

Rust takes an extern "C" block at its word: a wrong width or a missing "..."
compiles, and the call goes wrong on one processor alone. So each declaration
becomes a line of C++ that a compiler for that processor must agree with: as
many arguments, each as wide, the same width back, variadic or not. Signs are
left out: bionic itself has socklen_t signed on 32 bits alone.

  NDK=<the NDK r30's folder> python3 -I test/extern-check.py [SRC]

SRC is bionicbox/src unless named. 0 when every one agrees, 1 with a line for
each that does not, 2 when it can't run.
"""
import os
import pathlib
import re
import subprocess
import sys

# the newest Android's prototypes: the program is linked with the NDK's own
# libc.a, which holds every function, and the headers hide the later ones
TARGETS = ["aarch64-linux-android35", "armv7a-linux-androideabi35", "x86_64-linux-android35"]
# a width in bytes as C++ writes it; W is the processor's own, a pointer's
WIDTH = {"c_int": "4", "c_uint": "4", "u32": "4", "uid_t": "4", "gid_t": "4", "pid_t": "4", "c_long": "W", "c_ulong": "W", "usize": "W", "isize": "W", "c::mode_t": "sizeof(mode_t)", "!": "0", "": "0"}
HEAD = """#define _GNU_SOURCE
#define BIONIC_IOCTL_NO_SIGNEDNESS_OVERLOAD
#include <errno.h>
#include <fcntl.h>
#include <grp.h>
#include <poll.h>
#include <pwd.h>
#include <sched.h>
#include <signal.h>
#include <stdlib.h>
#include <sys/inotify.h>
#include <sys/ioctl.h>
#include <sys/mount.h>
#include <sys/prctl.h>
#include <sys/ptrace.h>
#include <sys/signalfd.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/syscall.h>
#include <sys/system_properties.h>
#include <sys/wait.h>
#include <sys/xattr.h>
#include <unistd.h>
enum { W = sizeof(void*) };
template <class T> struct Wide { enum { v = sizeof(T) }; };
template <> struct Wide<void> { enum { v = 0 }; };
template <int... n> struct Widths {};
template <class R, class... A> Widths<0, Wide<R>::v, Wide<A>::v...> of(R (*)(A...));
template <class R, class... A> Widths<1, Wide<R>::v, Wide<A>::v...> of(R (*)(A..., ...));
template <class T, class U> struct Same { enum { v = 0 }; };
template <class T> struct Same<T, T> { enum { v = 1 }; };
"""


def width(t, where):
    t = t.strip()
    if t.startswith(("*const ", "*mut ", 'extern "C" fn')):
        return "W"
    if t not in WIDTH:
        sys.exit(f"extern-check: {where}: a type it does not know: {t}")
    return WIDTH[t]


def split(args):
    """The arguments apart, a comma inside a function's own brackets not one."""
    out, depth, word = [], 0, ""
    for ch in args:
        depth += (ch == "(") - (ch == ")")
        if ch == "," and depth == 0:
            out.append(word)
            word = ""
        else:
            word += ch
    return [a.strip() for a in out + [word] if a.strip()]


def declared(src):
    for f in sorted(src.rglob("*.rs")):
        for block in re.findall(r'^extern "C" \{\n(.*?)^\}', f.read_text(), re.S | re.M):
            linked = None
            for line in block.splitlines():
                name = re.search(r'link_name = "(\w+)"', line)
                if name:
                    linked = name[1]
                fn = re.match(r"\s*fn (\w+)\((.*)\)(?: -> ([^;]+))?;", line)
                if not fn:
                    continue
                args = split(fn[2])
                more = args[-1:] == ["..."]
                widths = [width(a.split(":", 1)[1], fn[1]) for a in (args[:-1] if more else args)]
                yield f"{f.relative_to(src)}", linked or fn[1], ", ".join([str(int(more)), width(fn[3] or "", fn[1])] + widths)
                linked = None


def main():
    here = pathlib.Path(__file__).resolve().parent.parent
    src = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else here / "bionicbox/src"
    clang = pathlib.Path(os.environ.get("NDK", "")) / "toolchains/llvm/prebuilt/linux-x86_64/bin/clang++"
    if not clang.is_file():
        print("extern-check: set NDK, the NDK r30's folder", file=sys.stderr)
        return 2
    every = list(declared(src))
    if not every:
        print(f"extern-check: no extern block in {src}", file=sys.stderr)
        return 2
    text = HEAD + "".join(f'static_assert(Same<decltype(of(&{n})), Widths<{w}>>::v, "{f}: {n}");\n' for f, n, w in every)
    bad = 0
    for t in TARGETS:
        r = subprocess.run([clang, "--no-default-config", f"--target={t}", "-std=c++17", "-fsyntax-only", "-ferror-limit=0", "-x", "c++", "-"], input=text, text=True, capture_output=True)
        said = [re.sub(r"^<stdin>:\d+:\d+: ", "", l) for l in r.stderr.splitlines() if " error: " in l]
        for l in said:
            print(f"FAIL {t}: {l}")
        bad += len(said) or (r.returncode != 0)
    print(f"extern-check: {len(every)} functions on {len(TARGETS)} processors, {bad} failed")
    return 1 if bad else 0


sys.exit(main())
