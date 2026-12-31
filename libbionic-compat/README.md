# libbionic-compat

The one library for what bionic, Android's C library, lacks that a Linux program expects.
Every package is linked with it ahead of bionic, so a gap found later is fixed here, never by a rebuild of the packages.

- [What it gives](#what-it-gives)
- [How a program finds it](#how-a-program-finds-it)
- [What stands behind the calls](#what-stands-behind-the-calls)
- [Its files](#its-files)
- [How it is proven](#how-it-is-proven)

## What it gives

- **`calls.tsv` is the whole list:** each call, the header that declares it, the Android it first stands in, and how the static archive holds it. The builder opens the NDK's headers by it, the recipe exports by it and stops at a difference either way, and the test tries every name in it.
- **The rule:** every call musl has and bionic lacks on Android 7, the oldest Android supported, and those bionic answers as Android's own system, not as Linux's. What stays out, with its reason, is at the top of the list.
- **Answered as on Linux where bionic answers otherwise:**
  - users and groups from the system's `etc/passwd` and `etc/group` first, then bionic's own ids;
  - names on the network from `etc/resolv.conf` and `etc/hosts` while Android's own resolver is absent, services from `etc/services` first;
  - `system`, `popen` and `wordexp` run the system's `sh`; temporary files go to its `tmp`;
  - `setlocale` goes by `LC_ALL`, the category's variable and `LANG`, one category at a time, and `gettext` reads the catalogs of the language it was given;
  - a pattern is matched by musl's matcher: `sed` and `grep` know `\|`, `\+`, `\?`, `\w` and `\b` in a basic one, and a letter outside ASCII is one letter;
  - a letter is a letter in every script, by musl's tables, where bionic asks a library that newer Androids hide from a program outside them;
  - `syslog` goes to the syslogd its owner started, else to Android's log, else nowhere;
  - a file closed behind its stream's back is an error at most: Android 11 and newer end the program there, which the library turns off as it is loaded (`fdsan.c`);
  - `faccessat` knows `AT_EACCESS`, and `tcsetattr`'s `TCSAFLUSH` works where Android's policy refuses it.
- **For a static program on an old kernel:** r30's `libc.a` asks for two things Linux before 4.14 has not, one of them at every start, where it ends the program. `kernel.c` answers both, so the base runs from Linux 3.10 on, Android 7's oldest.

## How a program finds it

- **A dynamic program** names it as each on Linux names its libc, and it is marked global (`DF_1_GLOBAL`), which Android's loader searches ahead of everything a program names from Android 9 on; before that, the naming does it. Bionic's own function behind one of these is taken out of `libc.so` by name.
- **A static program** links `libbionic-compat.a` with the linker flags in `wrap.flags`, which the recipe writes from the list. The archive holds no call r30's `libc.a` has right.
- **Its headers:** the NDK's own, with the level guard lifted from every call the list names and a few lines added (`andrux-aports/builder/headers`); and those bionic lacks whole, in the package's `-dev`: `shadow.h`, `libintl.h`, `wordexp.h`, `sys/kd.h` and twelve more.

## What stands behind the calls

- **musl's own files** at one release, unchanged but for the paths the layout forces, each compiled as its own unit behind `musl.h`, `musl-net.h`, `musl-text.h` or `musl-regex.h`, which give what they take from musl's insides.
- **bionic's own files** at one commit, for what a phone with a newer Android has: `glob`, `posix_spawn`, `backtrace`, the complex calls, `nl_langinfo`, the hash tables.
- **andrux's own**, where neither fits: one file a topic, each opening with what it does and why.
- **A call bionic has on newer phones** is given there too, the same code on every level. One trap: where bionic's own newer call is made of the one given here (the `_unlocked` ones), ours asks bionic's by name, or the two would call each other for ever.
- **A static program's name lookups** go to netd's `dnsproxyd` while Android runs, as a dynamic one's do (`netd.c`).

## Its files

- No file passes 300 lines, and the build stops on one that does.
- The system's paths are compiled in from the layout file, by `BIONIC_COMPAT_` names the recipe gives.
- It needs `libc.so`, `libm.so` and `libdl.so` alone, no C++ runtime.
- Its recipe is `andrux-aports/main/libbionic-compat`, which reads this folder as `COMPAT_SRC`.

## How it is proven

- `test/compat-calls.sh`: every call tried on Google's own Android 7, 8, 9 and 14, dynamic and static, with no phone, on this machine's kernel.
- `test/old-kernel.sh`: `kernel.c` on this machine's kernel made to answer as Linux 3.10 to 5.4, its mutants caught; and any static program given, the same way.
- `test/pwd-rule.sh`: users and groups, on a phone.
