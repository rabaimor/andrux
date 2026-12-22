/* musl.h: put ahead of each musl file the recipe compiles unchanged
 * (-include), each its own unit: what those files take from musl's insides,
 * given here by bionic's own calls. The names they define are the library's,
 * exported as calls.tsv has them. Never installed. */
#ifndef BIONIC_COMPAT_MUSL_H
#define BIONIC_COMPAT_MUSL_H
#define _GNU_SOURCE
#include <errno.h>
#include <malloc.h>
#include <sys/syscall.h>
#include <time.h>
#include <unistd.h>

/* musl's own attribute and alias words */
#define hidden __attribute__((visibility("hidden")))
#define weak_alias(old, new) extern __typeof(old) new __attribute__((__weak__, __alias__(#old)))

/* its raw system call, which gives the error as a negative number and leaves
 * errno to __syscall_ret */
static inline long __bionic_compat_raw(long r)
{
	return r == -1 ? -errno : r;
}
#define __syscall(n, ...) __bionic_compat_raw(syscall(n, ##__VA_ARGS__))
static inline long __syscall_ret(long r)
{
	if (r > -4096 && r < 0) {
		errno = -r;
		return -1;
	}
	return r;
}
/* the names musl gives a call by, where the kernel's own is another */
#undef SYS_getdents
#define SYS_getdents SYS_getdents64
#if !defined(SYS_fstatat) && defined(SYS_newfstatat)
#define SYS_fstatat SYS_newfstatat
#endif
/* a 64-bit number as the kernel takes it: whole, or as two */
#ifdef __LP64__
#define __SYSCALL_LL_E(x) (x)
#else
#define __SYSCALL_LL_E(x) (long)(x), (long)((unsigned long long)(x) >> 32)
#endif

/* bionic has no cancellation, so it is always off */
#define PTHREAD_CANCEL_DISABLE 1
#define PTHREAD_CANCEL_DEFERRED 0
#define pthread_testcancel() ((void)0)
#define pthread_setcancelstate(state, old) ((void)(old))

/* a page is what the kernel says, 4 KiB or 16 */
#undef PAGE_SIZE
#define PAGE_SIZE getpagesize()

#define CURRENT_LOCALE ((locale_t)0)
#define a_ctz_l __builtin_ctzl
#define __clock_gettime clock_gettime
#define __environ environ
#endif
