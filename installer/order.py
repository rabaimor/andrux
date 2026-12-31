#!/usr/bin/env python3
"""order.py RECIPES LAYOUT NAME...: the recipes to build for the packages NAME
to be built, a line each, every one after what it is built against and what
that needs to be installed; RECIPES is the folder of recipes, abuild's.

What only runs while a package is built, makedepends_build, is a tool and no
recipe of this list: a phone takes it built. order.py --tools prints those of
the same recipes instead, for tools.sh. A recipe is read by the shell, as
abuild reads it. Ends with 1 when a name has no recipe here.
"""
import os
import re
import subprocess
import sys

# a recipe's words, each on a line of its own; its output has no place there
READ = r'''
cd "$1" && . ./APKBUILD > /dev/null 2>&1 || exit 1
for v in "$pkgname $subpackages" "$provides" "${makedepends_host-$makedepends} $depends $depends_dev" "$makedepends_build"; do
	printf '%s\n' "$(echo $v)"
done
'''


def bare(word):
    """A dependency without its version."""
    return re.split(r"[<>=~]", word)[0]


def read(recipes, layout):
    """Each recipe's needs and tools, and which recipe makes each package."""
    needs, tools, makes = {}, {}, {}
    for name in sorted(os.listdir(recipes)):
        folder = os.path.join(recipes, name)
        if not os.path.exists(os.path.join(folder, "APKBUILD")):
            continue
        env = dict(os.environ, LAYOUT=layout, startdir=folder, srcdir="/nowhere/src", pkgdir="/nowhere/pkg")
        env.setdefault("CARCH", "aarch64")
        got = subprocess.run(["sh", "-c", READ, "-", folder], env=env, capture_output=True, text=True)
        if got.returncode:
            sys.exit(f"order.py: {name}: its recipe can't be read")
        made, gives, wants, runs = ([w for w in line.split() if w[0] != "!"] for line in got.stdout.split("\n")[:4])
        # a file or a program by its own name, /bin/sh or cmd:sh, is apk's to find
        needs[name], tools[name] = [bare(w) for w in wants if ":" not in w and w[0] != "/"], [bare(w) for w in runs]
        for w in made:
            makes[w.split(":")[0]] = name
        for w in gives:
            makes.setdefault(bare(w), name)
    return needs, tools, makes


def order(names, needs, makes):
    """Depth first, so what a recipe needs stands before it."""
    out, seen = [], set()

    def visit(package, by):
        name = makes.get(package)
        if name is None:
            sys.exit(f"order.py: {package}{by}: no recipe here makes it")
        if name in seen:
            return
        seen.add(name)
        for w in needs[name]:
            visit(w, f", which {name} needs")
        out.append(name)

    for n in names:
        visit(n, "")
    return out


words = sys.argv[1:]
only_tools = words[:1] == ["--tools"]
if only_tools:
    words = words[1:]
if len(words) < 2:
    sys.exit("usage: order.py [--tools] RECIPES LAYOUT NAME...")
needs, tools, makes = read(words[0], os.path.abspath(words[1])) if words[2:] else ({}, {}, {})
wanted = order(words[2:], needs, makes)
if only_tools:
    wanted = sorted({w for name in wanted for w in tools[name]})
print(*wanted, sep="\n", end="\n" if wanted else "")
