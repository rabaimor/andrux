/* kernel.c: what r30's libc.a asks of the kernel and an older one has not,
 * for static programs: a dynamic one runs on its phone's own libc, which fits
 * the phone's kernel. Android 7 to 9 run on kernels from 3.10 on, and a phone
 * keeps its kernel through its updates, so newer Androids run on them too.
 * These two calls are all of it: of libc.a's objects none but its rename and
 * its arc4random needs a call newer than 3.10 (2026-12-22, by their symbols).
 * bionicbox, which links none of this library, is built with this file. */
#include "compat.h"
#include <sys/syscall.h>

/* libc.a's rename and renameat go through renameat2, Linux 3.15's. With no
 * flag it is the older call, which every kernel has; with one, the kernel's
 * own answer, its refusal among them. */
EXPORT int OURS(renameat2)(int from, const char *old, int to, const char *new, unsigned flags)
{
	return flags ? syscall(SYS_renameat2, from, old, to, new, flags) : syscall(SYS_renameat, from, old, to, new);
}

#ifdef BIONIC_COMPAT_STATIC
#include <pthread.h>
#include <sys/mman.h>

/* MADV_WIPEONFORK, Linux 4.14's: arc4random keeps its state in a page the
 * kernel empties in every child, so parent and child never draw the same
 * numbers, and where the kernel knows no such thing libc.a ends the program
 * at its start. There the page is taken down here and emptied in the child
 * by fork itself, as older bionics did. */
#ifndef MADV_WIPEONFORK
#define MADV_WIPEONFORK 18
#endif

int __real_madvise(void *, size_t, int);

/* the first page asked for, libc.a's own: it asks before main, and the page
 * is never unmapped */
static void *page;
static size_t size;

int __wrap_madvise(void *at, size_t len, int advice)
{
	int before = errno, r = __real_madvise(at, len, advice);

	if (r == 0 || advice != MADV_WIPEONFORK || errno != EINVAL || page)
		return r;
	size = len;
	page = at;
	errno = before;
	return 0;
}

static void wipe(void)
{
	if (page)
		memset(page, 0, size);
}

/* before main, so that no fork comes first; and never from the call above,
 * which holds arc4random's lock, that a fork in another thread waits for with
 * the list of these handlers locked. vfork shares its memory and runs none. */
__attribute__((constructor)) static void at_fork(void)
{
	void *probe = mmap(0, getpagesize(), PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);

	if (probe == MAP_FAILED)
		return;
	if (__real_madvise(probe, getpagesize(), MADV_WIPEONFORK))
		pthread_atfork(0, 0, wipe);
	munmap(probe, getpagesize());
}
#endif
