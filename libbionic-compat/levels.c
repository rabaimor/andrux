/* levels.c: the functions bionic gained after the oldest Android andrux runs
 * on, API 24, which the sysroot's headers declare at every level
 * (ndk-patches: stdlib.h, sys/time.h; toolchain.sh): mblen, getsubopt and
 * futimes, lutimes and futimesat, all bionic's from API 26, and getrandom,
 * getentropy and aligned_alloc, from 28. Termux's libandroid-support holds
 * some of them; here they are the one library's, since one library and one
 * program hold what Android forces (2026-12-19). musl's implementations, MIT:
 * each needs only what bionic has had since before API 24.
 * In the shared library alone: a static program links r30's libc.a, which
 * has them all, and an archive member of ours beside it could collide. On a
 * phone with API 26 or newer, loaded ahead of bionic, these answer as
 * bionic's would. */
#include "compat.h"

#ifndef BIONIC_COMPAT_STATIC
#include <fcntl.h>
#include <string.h>
#include <sys/random.h>
#include <sys/stat.h>
#include <sys/syscall.h>
#include <sys/time.h>

EXPORT int mblen(const char *s, size_t n)
{
	return mbtowc(0, s, n);
}

EXPORT int getsubopt(char **opt, char *const *keys, char **val)
{
	char *s = *opt;

	*val = 0;
	*opt = strchr(s, ',');
	if (*opt)
		*(*opt)++ = 0;
	else
		*opt = s + strlen(s);
	for (int i = 0; keys[i]; i++) {
		size_t l = strlen(keys[i]);
		if (strncmp(keys[i], s, l))
			continue;
		if (s[l] == '=')
			*val = s + l + 1;
		else if (s[l])
			continue;
		return i;
	}
	return -1;
}

EXPORT void *aligned_alloc(size_t align, size_t len)
{
	void *p;
	int e;

	if (!align || (align & -align) != align) {
		errno = EINVAL;
		return 0;
	}
	e = posix_memalign(&p, align < sizeof(void *) ? sizeof(void *) : align, len);
	if (e) {
		errno = e;
		return 0;
	}
	return p;
}

/* the system call alone: a kernel without it, older than 3.17, answers
 * ENOSYS, as on any Linux, which programs know */
EXPORT ssize_t getrandom(void *buf, size_t len, unsigned flags)
{
	return syscall(SYS_getrandom, buf, len, flags);
}

/* never ENOSYS: there bionic's own generator answers, which reads
 * /dev/urandom on such a kernel */
EXPORT int getentropy(void *buf, size_t len)
{
	char *p = buf;

	if (len > 256) {
		errno = EIO;
		return -1;
	}
	while (len) {
		ssize_t n = getrandom(p, len, 0);
		if (n < 0) {
			if (errno == EINTR)
				continue;
			if (errno != ENOSYS)
				return -1;
			arc4random_buf(p, len);
			return 0;
		}
		p += n;
		len -= n;
	}
	return 0;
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
