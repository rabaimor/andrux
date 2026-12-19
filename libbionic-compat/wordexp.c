/* wordexp.c: wordexp and wordfree, which bionic has at no level. musl's own
 * wordexp.c at the release the recipe pins, compiled unchanged but for its
 * shell: POSIX's way, it forks sh to expand the words, and the recipe
 * writes the tree's sh, from the layout, where musl names /bin/sh, as the
 * layout forces (the head's plumbing of 2026-12-19 22:3x: a gap, not an
 * emulation). Its wordexp.h is musl's, shipped in the library's -dev, its
 * musl-internal type include made stddef.h by the recipe. Termux's
 * libandroid-wordexp is the same musl file with Termux's shell.
 * musl blocks every signal around its fork by two calls of its own; here
 * they are bionic's pthread_sigmask, which leaves bionic's reserved
 * signals alone, as bionic's own calls do; its cancellation switch is a
 * no-op, bionic having no cancellation.
 * In both the shared library and the archive: libc.a has no wordexp. */
#include <signal.h>
#include <stddef.h>
#ifndef BIONIC_COMPAT_STATIC
#pragma GCC visibility push(default)
#endif
#include <wordexp.h>
#ifndef BIONIC_COMPAT_STATIC
#pragma GCC visibility pop
#endif

static void block_all_sigs(void *old)
{
	sigset_t all;
	sigfillset(&all);
	pthread_sigmask(SIG_BLOCK, &all, old);
}

static void restore_sigs(void *old)
{
	pthread_sigmask(SIG_SETMASK, old, 0);
}

#define __block_all_sigs block_all_sigs
#define __restore_sigs restore_sigs

/* musl turns thread cancellation off around its wait; bionic has no
 * cancellation at all, so it is always off */
#ifndef PTHREAD_CANCEL_DISABLE
#define PTHREAD_CANCEL_DISABLE 1
#endif
static int setcancelstate(int state, int *old)
{
	(void)state;
	if (old)
		*old = PTHREAD_CANCEL_DISABLE;
	return 0;
}
#define pthread_setcancelstate setcancelstate

#include "musl/wordexp.c"
