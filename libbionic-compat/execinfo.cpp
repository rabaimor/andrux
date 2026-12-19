/* execinfo.cpp: backtrace, backtrace_symbols and backtrace_symbols_fd,
 * bionic's from API 33, for the levels below it. Bionic's own execinfo.cpp
 * at the bionic commit the recipe pins, compiled here unchanged with its
 * ScopedFd.h and ErrnoRestorer.h beside it; execinfo.h is the NDK's own, its
 * level guards lifted in the builder's toolchain. Termux's
 * libandroid-execinfo is a library of its own design; this is what a phone
 * with API 33 or newer runs, so a program's backtrace reads the same on
 * every level.
 * The stack is walked by the unwinder the NDK's clang links into this
 * library, as into bionic. memfd_create, bionic's from API 30, which
 * backtrace_symbols writes through, is given hidden here as bionic does it:
 * the one system call.
 * In the shared library alone: a static program links r30's libc.a, which
 * has all three. C++ with no C++ runtime, as spawn.cpp. */
#ifndef BIONIC_COMPAT_STATIC
#include <dlfcn.h>
#include <stdlib.h>
#include <sys/mman.h>
#include <sys/syscall.h>
#include <unistd.h>
/* every call execinfo.h declares is the library's: declared here, so their
 * definitions below are exported and nothing else of bionic's file is */
#pragma GCC visibility push(default)
#include <execinfo.h>
#pragma GCC visibility pop

static int compat_memfd_create(const char *name, unsigned flags)
{
	return syscall(__NR_memfd_create, name, flags);
}
#define memfd_create(n, f) compat_memfd_create(n, f)

#include "bionic/execinfo.cpp"
#endif
