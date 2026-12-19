/* shm.c: POSIX's named semaphores and shared memory objects, sem_open,
 * sem_close, sem_unlink, shm_open, shm_unlink, which bionic lacks: its
 * sem_open family answers ENOSYS at every level and shm_open is not there.
 * musl's own sem_open.c, sem_unlink.c and shm_open.c at the release the
 * recipe pins, compiled unchanged: glibc's way too, a file on the tmpfs at
 * /dev/shm, which initrc mounts at every boot, opened and mapped; a new
 * semaphore is written to a temporary file there and linked to its name,
 * so it appears whole (the head's plumbing of 2026-12-19 22:3x). The other
 * semaphore calls, sem_wait and kin, are bionic's own on the mapped sem_t,
 * made process-shared by sem_init. Termux's libandroid-posix-semaphore is
 * a design of its own.
 * What musl's files take from musl's insides is given here: their lock, a
 * spin on one word as musl's own is; calloc; strchrnul, bionic's; the
 * cancellation switch, a no-op, bionic having no cancellation.
 * In both the shared library and the archive; libc.a has sem_open and kin
 * as ENOSYS stubs, so a static program takes ours by wrap.flags. */
#include "compat.h"
#include <fcntl.h>
#include <limits.h>
#include <pthread.h>
#include <sched.h>
#include <semaphore.h>
#include <sys/mman.h>

#ifndef SEM_NSEMS_MAX
#define SEM_NSEMS_MAX 256
#endif

/* the names the library gives; on a static link, the wrapped ones */
#ifdef BIONIC_COMPAT_STATIC
#define sem_open OURS(sem_open)
#define sem_close OURS(sem_close)
#define sem_unlink OURS(sem_unlink)
#endif
EXPORT sem_t *sem_open(const char *, int, ...);
EXPORT int sem_close(sem_t *);
EXPORT int sem_unlink(const char *);
EXPORT int shm_open(const char *, int, mode_t);
EXPORT int shm_unlink(const char *);

/* musl's lock.h: one word, taken by a spin that yields */
static void lock_take(volatile int *l)
{
	while (__atomic_exchange_n(l, 1, __ATOMIC_ACQUIRE))
		sched_yield();
}
static void lock_give(volatile int *l)
{
	__atomic_store_n(l, 0, __ATOMIC_RELEASE);
}
#define LOCK(l) lock_take(l)
#define UNLOCK(l) lock_give(l)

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

#define __libc_malloc malloc
#define __libc_calloc calloc
#define __strchrnul strchrnul
#define __shm_mapname __bionic_compat_shm_mapname
#define __sem_open_lockptr __bionic_compat_sem_lockptr
HIDDEN char *__shm_mapname(const char *, char *);

#include "musl/shm_open.c"
#include "musl/sem_open.c"
#include "musl/sem_unlink.c"
