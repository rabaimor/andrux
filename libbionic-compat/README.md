# libbionic-compat

The one library for what bionic, Android's C library, lacks that a Linux program expects.
Every package is linked with it ahead of bionic, so a gap found later is fixed here, never by a rebuild of the packages.

- Today it answers users and groups from the system's `etc/passwd` and `etc/group` first, then bionic's own ids, and gives the shadow file's functions and glibc's walks bionic has none of.
- It also holds the functions bionic gained after API 24, the oldest Android supported, which the sysroot's headers declare at every level: `mblen`, `futimes`, `lutimes`, `futimesat` (`levels.c`), `glob`, `globfree` (`glob.c`), `posix_spawn` with its 26 attribute and file-action calls (`spawn.cpp`) and `backtrace`, `backtrace_symbols`, `backtrace_symbols_fd` (`execinfo.cpp`). They are in the shared library alone, since a static program links a `libc.a` that has them.
- `glob`, `posix_spawn` and `backtrace` are bionic's own code, its `glob.c` (FreeBSD's), `spawn.cpp` and `execinfo.cpp` at the bionic commit the recipe pins, fetched and compiled unchanged; what they call that bionic gained later (`sigaction64` and the 64-bit signal sets, `close_range`, `memfd_create`) is given hidden beside them, bionic's own function where the phone has it, else the same system call. Their headers are the NDK's own, kept in the build machine's toolchain with the level guard lifted from every call the library exports; a header alias with no symbol of its own (`spawn.h`'s `addchdir`, a rename of `addchdir_np`) keeps its guard, since a configure test links the name itself.
- Termux's `libandroid-utimes` is `levels.c`'s three calls, folded with no code of its own. C++ with no C++ runtime: the library needs `libc.so` and `libdl.so` alone.
- One source file a topic, each opening with what it does; `compat.h` is what they share. No file passes 300 lines, and the build stops on one that does.
- The system's paths are compiled in from the layout file: `BIONIC_COMPAT_SYSCONFDIR`, `BIONIC_COMPAT_HOMEDIR`, `BIONIC_COMPAT_NOLOGIN`; `shadow.h` carries `@BIONIC_COMPAT_SYSCONFDIR@` for the build to fill.
- A dynamic program loads `libbionic-compat.so` ahead of `libc.so`; a static one links `libbionic-compat.a` with the linker's `--wrap` flags in `wrap.flags`.
- Its package recipe reads this folder as `COMPAT_SRC`. The lookups are checked by `test/pwd-rule.sh`.
