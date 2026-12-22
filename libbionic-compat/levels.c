/* levels.c: the functions bionic gained after the oldest Android andrux runs
 * on, API 24, which the sysroot's headers declare at every level
 * (ndk-patches: stdlib.h, sys/time.h): mblen and futimes, lutimes and
 * futimesat, all bionic's from API 26. Termux's libandroid-support holds
 * them; here they are the one library's, since one library and one program
 * hold what Android forces (2026-12-19). musl's implementations, MIT: each is
 * one call of a function bionic has had since before API 24.
 * In the shared library alone: a static program links r30's libc.a, which
 * has them all, and an archive member of ours beside it could collide. On a
 * phone with API 26 or newer, loaded ahead of bionic, these answer as
 * bionic's would. */
#include "compat.h"

#ifndef BIONIC_COMPAT_STATIC
#include <fcntl.h>
#include <sys/stat.h>
#include <sys/time.h>

EXPORT int mblen(const char *s, size_t n)
{
	return mbtowc(0, s, n);
}

/* a timeval pair as utimensat's timespec pair; NULL stays NULL, "now" */
static struct timespec *pair(const struct timeval tv[2], struct timespec ts[2])
{
	if (!tv)
		return 0;
	for (int i = 0; i < 2; i++) {
		if (tv[i].tv_usec < 0 || tv[i].tv_usec >= 1000000) {
			errno = EINVAL;
			return (struct timespec *)-1;
		}
		ts[i].tv_sec = tv[i].tv_sec;
		ts[i].tv_nsec = tv[i].tv_usec * 1000;
	}
	return ts;
}

EXPORT int futimesat(int dirfd, const char *path, const struct timeval tv[2])
{
	struct timespec ts[2], *t = pair(tv, ts);
	if (t == (struct timespec *)-1)
		return -1;
	return utimensat(dirfd, path, t, 0);
}

EXPORT int lutimes(const char *path, const struct timeval tv[2])
{
	struct timespec ts[2], *t = pair(tv, ts);
	if (t == (struct timespec *)-1)
		return -1;
	return utimensat(AT_FDCWD, path, t, AT_SYMLINK_NOFOLLOW);
}

EXPORT int futimes(int fd, const struct timeval tv[2])
{
	struct timespec ts[2], *t = pair(tv, ts);
	if (t == (struct timespec *)-1)
		return -1;
	return futimens(fd, t);
}
#endif
