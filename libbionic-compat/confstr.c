/* confstr.c: confstr, which bionic has at no level: make 4.4's posix_spawn
 * way needs it, and python and getconf give it on. musl's own confstr.c at
 * the release the recipe pins, compiled unchanged but for the one path it
 * answers, where the system's standard programs are (_CS_PATH): the recipe
 * writes the tree's bin, from the layout, where musl names /bin:/usr/bin, as
 * the layout forces. The names it takes are musl's, in the toolchain's
 * unistd.h with its declaration (builder/ndk-patches).
 * In both the shared library and the archive: libc.a has no confstr. */
#ifndef BIONIC_COMPAT_STATIC
#pragma GCC visibility push(default)
#endif
#include <unistd.h>
#ifndef BIONIC_COMPAT_STATIC
#pragma GCC visibility pop
#endif

#include "musl/confstr.c"
