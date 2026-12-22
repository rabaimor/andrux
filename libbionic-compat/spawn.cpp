/* spawn.cpp: posix_spawn and its attribute and file-action calls, bionic's
 * from API 28 (the chdir actions from 34), for the levels below it. Bionic's
 * own spawn.cpp at the bionic commit the recipe pins, compiled here
 * unchanged with its ScopedSignalBlocker.h and macros.h beside it; spawn.h
 * is the NDK's own, its level guards lifted in the builder's toolchain.
 * Termux's libandroid-spawn is an older fork of the
 * same file with its signal calls narrowed to the 32-bit sets; this is what
 * a phone with API 34 or newer runs, so a program spawns the same on every
 * level.
 * What bionic's file calls that bionic gained only later is given here,
 * hidden, each as bionic does it: bionic's own function where the phone has
 * it, else the same system call bionic makes.
 * In the shared library alone: a static program links r30's libc.a, which
 * has all of it. C++ as bionic's is, with no C++ runtime: built with
 * -fno-exceptions -fno-rtti, it needs nothing beyond libc. */
#ifndef BIONIC_COMPAT_STATIC
#include <dlfcn.h>
#include <errno.h>
#include <sched.h>
#include <signal.h>
#include <string.h>
#include <sys/syscall.h>
#include <sys/types.h>
#include <unistd.h>
/* every call spawn.h declares is the library's: declared here, so their
 * definitions below are exported and nothing else of bionic's file is */
#pragma GCC visibility push(default)
#include <spawn.h>
#pragma GCC visibility pop

#define HIDE __attribute__((visibility("hidden")))

/* bionic's own NAME (lines.c), or null below the level that has it */
extern "C" HIDE void *__bionic_compat_libc(const char *name);
template <typename F> static F next(const char *name)
{
	return reinterpret_cast<F>(__bionic_compat_libc(name));
}

/* the 64-bit signal sets' bit calls, bionic's from API 28: plain bit work */
static int compat_sigfillset64(sigset64_t *set)
{
	memset(set, 0xff, sizeof(*set));
	return 0;
}

static unsigned long *bit(const sigset64_t *set, int sig, unsigned long *mask)
{
	const unsigned bits = 8 * sizeof(*set), per = 8 * sizeof(unsigned long);
	if (sig < 1 || unsigned(sig) > bits) {
		errno = EINVAL;
		return nullptr;
	}
	*mask = 1UL << ((sig - 1) % per);
	return const_cast<unsigned long *>(reinterpret_cast<const unsigned long *>(set)) + (sig - 1) / per;
}

static int compat_sigaddset64(sigset64_t *set, int sig)
{
	unsigned long m, *w = bit(set, sig, &m);
	if (!w)
		return -1;
	*w |= m;
	return 0;
}

static int compat_sigismember64(const sigset64_t *set, int sig)
{
	unsigned long m, *w = bit(set, sig, &m);
	return w ? (*w & m) != 0 : -1;
}

/* the kernel's own mask call, as ScopedSignalBlocker.h names it: hidden
 * here, so it never stands in for bionic's private one */
extern "C" HIDE int __rt_sigprocmask(int how, const sigset64_t *set, sigset64_t *old, size_t size)
{
	return syscall(__NR_rt_sigprocmask, how, set, old, size);
}

static int compat_sigprocmask64(int how, const sigset64_t *set, sigset64_t *old)
{
	static auto real = next<int (*)(int, const sigset64_t *, sigset64_t *)>("sigprocmask64");
	return real ? real(how, set, old) : __rt_sigprocmask(how, set, old, sizeof(*set));
}

/* below API 28: on 64-bit, bionic's sigaction, whose struct is the same; on
 * 32-bit, rt_sigaction itself, whose struct sigaction64 is the kernel's */
static int compat_sigaction64(int sig, const struct sigaction64 *act, struct sigaction64 *old)
{
	static auto real = next<int (*)(int, const struct sigaction64 *, struct sigaction64 *)>("sigaction64");
	if (real)
		return real(sig, act, old);
#ifdef __LP64__
	static_assert(sizeof(struct sigaction) == sizeof(struct sigaction64), "one struct on 64-bit");
	return sigaction(sig, reinterpret_cast<const struct sigaction *>(act),
		reinterpret_cast<struct sigaction *>(old));
#else
	return syscall(__NR_rt_sigaction, sig, act, old, sizeof(sigset64_t));
#endif
}

/* bionic's close_range, API 34, is this one system call */
static int compat_close_range(unsigned first, unsigned last, int flags)
{
	return syscall(__NR_close_range, first, last, flags);
}

/* function-like, so struct sigaction64 keeps its name */
#define sigfillset64(s) compat_sigfillset64(s)
#define sigaddset64(s, n) compat_sigaddset64(s, n)
#define sigismember64(s, n) compat_sigismember64(s, n)
#define sigprocmask64(h, s, o) compat_sigprocmask64(h, s, o)
#define sigaction64(n, a, o) compat_sigaction64(n, a, o)
#define close_range(a, b, f) compat_close_range(a, b, f)

#include "bionic/spawn.cpp"
#endif
