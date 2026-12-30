#!/usr/bin/env python3
"""tree-for-layout.py LAYOUT OUT: the files of tree/, which stand as the
default layout has them, written to OUT as LAYOUT has them: each in its folder
there, every path it names told the same, and the table, usr/lib/base/layout,
with that layout's folders and links. By the default layout OUT is tree/ byte
for byte. The packages that carry the tree's files run it as they are built,
on a PC or on the phone; it needs nothing but Python.
"""
import os
import re
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
TABLE = "usr/lib/base/layout"
# Linux's usual names and the folder of the layout each leads to, a link
# where the layout has no folder of that name itself
USUAL = (("usr/bin", "BINDIR"), ("usr/sbin", "SBINDIR"), ("usr/lib", "LIBDIR"),
         ("bin", "BINDIR"), ("sbin", "SBINDIR"), ("lib", "LIBDIR"))
PROGRAMS = ("BINDIR", "SBINDIR", "LIBDIR", "LIBEXECDIR")


def read(path):
    with open(path) as h:
        return dict(re.findall(r"^([A-Z]+)=(.*)$", h.read(), re.M))


class Move:
    """From the default layout's folders to another's."""

    def __init__(self, old, new):
        self.old, self.new = old, new
        pairs = {old[k]: new[k] for k in ("PREFIX", "BINDIR", "LIBDIR", "DATADIR", "LOCALDIR", "SYSCONFDIR",
                                          "LOCALSTATEDIR", "RUNSTATEDIR", "TEMPDIR")}
        # the one tool of root's the tree names, by the folder of the others
        pairs[old["BINDIR"] + "/nologin"] = new["SBINDIR"] + "/nologin"
        self.pairs = sorted(pairs.items(), key=lambda p: -len(p[0]))
        # a name that begins another path of its own, or one of Android's, is left
        names = "|".join(re.escape(a) + ("(?![A-Za-z0-9_-])" if "/" in a else "(?=/)") for a, _ in self.pairs)
        self.named = re.compile(r"(?<![A-Za-z0-9_.-])(?<!/system/)(?:" + names + ")")
        self.root = re.compile(re.escape(old["ROOT"]) + r"(?![A-Za-z0-9_.-])")

    def path(self, p):
        """A path under the root, where the other layout has it."""
        for a, b in self.pairs:
            if p == a or p.startswith(a + "/"):
                return b + p[len(a):]
        return p

    def text(self, t):
        """Text with every path in it told the same."""
        return self.named.sub(lambda m: self.path(m.group()), self.root.sub(lambda _: self.new["ROOT"], t))


def leads(link, target):
    """The words of a link at one path of the root that leads to another."""
    return os.path.relpath("/" + target, "/" + (os.path.dirname(link) or "."))


def table(text, move):
    """The table's lines for the other layout, parents ahead of what is in them."""
    new, out, made = move.new, [], set()
    rows = [w for w in (l.split() for l in text.splitlines()) if len(w) > 5 and w[0][0] not in "#="]
    folders = {move.path(w[0]) for w in rows if w[1] == "d"} | {new[k] for k in PROGRAMS}
    folders |= {f[:i] for f in folders for i in range(len(f)) if f[i] == "/"}
    programs = tuple(new[k] + "/" for k in PROGRAMS)

    def line(path, rest):
        if path in made:
            return
        parent = os.path.dirname(path)
        if parent and parent not in made:
            folder(parent)
        made.add(path)
        out.append(f"{path:<35} {rest}")

    def folder(path):
        line(path, "d base base 755  " + ("prog" if (path + "/").startswith(programs) else "data"))

    for l in text.splitlines():
        w = l.split()
        if not w or w[0][0] == "#":
            out.append(move.text(l))
        elif w[0] == "=":
            out.append(re.sub(r"\S+$", new["OWNER"], l) if w[1] == "base" else l)
        elif w[1] != "l":
            path, rest = move.path(w[0]), l[len(w[0]):].lstrip()
            if path == w[0] and path not in made and (os.path.dirname(path) in made or "/" not in path):
                made.add(path)
                out.append(l)
            else:
                line(path, rest)
        elif w[0] in dict(USUAL):
            for k in PROGRAMS:
                folder(new[k])
            for name, key in USUAL:
                parent = os.path.dirname(name)
                # each at its own line, those of usr at the one line usr has
                here = name == w[0] or (parent and parent == os.path.dirname(w[0]))
                if here and name not in folders and (not parent or parent in folders):
                    line(name, "l base base -    data " + leads(name, new[key]))
        else:
            path = move.path(w[0])
            target = move.path(os.path.normpath(os.path.join(os.path.dirname(w[0]), w[6])))
            if path not in folders and path != target:
                line(path, re.sub(r"\S+$", lambda _: leads(path, target), l[len(w[0]):].lstrip()))
    return "\n".join(out) + "\n"


def main():
    if len(sys.argv) != 3:
        sys.exit("usage: tree-for-layout.py LAYOUT OUT")
    old, new, out = read(os.path.join(HERE, "default.layout")), read(sys.argv[1]), sys.argv[2]
    missing = sorted(set(old) - set(new))
    if missing:
        sys.exit("tree-for-layout.py: the layout has no " + ", ".join(missing))
    move, tree = Move(old, new), os.path.join(HERE, "tree")
    for folder, _, files in os.walk(tree):
        for name in files:
            source = os.path.join(folder, name)
            path = os.path.relpath(source, tree)
            to = os.path.join(out, move.path(path))
            os.makedirs(os.path.dirname(to), exist_ok=True)
            with open(source, encoding="utf-8") as h:
                text = h.read()
            with open(to, "w", encoding="utf-8") as h:
                h.write(table(text, move) if path == TABLE else move.text(text))
            shutil.copymode(source, to)


main()
