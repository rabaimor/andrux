# libbionic-compat

The one library for what bionic, Android's C library, lacks that a Linux program expects.
Every package is linked with it ahead of bionic, so a gap found later is fixed here, never by a rebuild of the packages.

- Today it answers users and groups from the system's `etc/passwd` and `etc/group` first, then bionic's own ids, and gives the shadow file's functions and glibc's walks bionic has none of.
- It also holds the functions bionic gained after API 24, the oldest Android supported, which the sysroot's headers declare at every level: `mblen`, `futimes`, `lutimes`, `futimesat` (`levels.c`), and `glob`, `globfree` (`glob.c`). They are in the shared library alone, since a static program links a `libc.a` that has them.
- `glob` is bionic's own, FreeBSD's `glob.c` at the bionic commit its recipe pins, fetched and compiled unchanged; its `glob.h` is bionic's from the same commit, the API 28 guard lifted, shipped in the library's `-dev`, which the build machine's sysroot keeps.
- One source file a topic, each opening with what it does; `compat.h` is what they share. No file passes 300 lines, and the build stops on one that does.
- The system's paths are compiled in from the layout file: `BIONIC_COMPAT_SYSCONFDIR`, `BIONIC_COMPAT_HOMEDIR`, `BIONIC_COMPAT_NOLOGIN`; `shadow.h` carries `@BIONIC_COMPAT_SYSCONFDIR@` for the build to fill.
- A dynamic program loads `libbionic-compat.so` ahead of `libc.so`; a static one links `libbionic-compat.a` with the linker's `--wrap` flags in `wrap.flags`.
- Its package recipe reads this folder as `COMPAT_SRC`. The lookups are checked by `test/pwd-rule.sh`.
