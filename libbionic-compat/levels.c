/* levels.c: calls bionic gained after the oldest Android andrux runs on, API
 * 24, which the sysroot's headers declare at every level, small enough to
 * stand here: each needs only what bionic has had since before, or is one
 * system call, whose ENOSYS on an older kernel programs know from Linux.
 * The rest of them are musl's and bionic's own files, compiled unchanged by
 * the recipe (calls.tsv).
 * In the shared library alone: a static program links r30's libc.a, which
 * has them all. On a phone whose bionic has them, loaded ahead of it, these
 * answer as bionic's would. */
#include "compat.h"

#ifndef BIONIC_COMPAT_STATIC
#include <fcntl.h>
#include <sys/mman.h>
#include <sys/random.h>
#include <sys/stat.h>
#include <sys/syscall.h>
#include <sys/time.h>
#include <sys/uio.h>
#include <wchar.h>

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

/* the mode of a link itself, which Linux has none of: bionic's fchmodat
 * says so, and a file that is no link gets its mode */
EXPORT int lchmod(const char *path, mode_t mode)
{
	return fchmodat(AT_FDCWD, path, mode, AT_SYMLINK_NOFOLLOW);
}

/* the program an open file holds; by its name in /proc on a kernel older
 * than 3.19 */
EXPORT int fexecve(int fd, char *const argv[], char *const env[])
{
	char path[32];

	syscall(SYS_execveat, fd, "", argv, env, AT_EMPTY_PATH);
	if (errno != ENOSYS)
		return -1;
	snprintf(path, sizeof path, "/proc/self/fd/%d", fd);
	execve(path, argv, env);
	if (errno == ENOENT)
		errno = EBADF;
	return -1;
}

EXPORT size_t wcsftime_l(wchar_t *s, size_t n, const wchar_t *format, const struct tm *t, locale_t l)
{
	(void)l;
	return wcsftime(s, n, format, t);
}

EXPORT ssize_t copy_file_range(int in, off64_t *in_at, int out, off64_t *out_at, size_t len, unsigned flags)
{
	return syscall(SYS_copy_file_range, in, in_at, out, out_at, len, flags);
}

EXPORT int mlock2(const void *addr, size_t len, int flags)
{
	return flags ? syscall(SYS_mlock2, addr, len, flags) : mlock(addr, len);
}

/* a 64-bit number as the kernel takes it: whole, or as two */
#ifdef __LP64__
#define WHOLE(x) (x)
#else
#define WHOLE(x) (long)(x), (long)((unsigned long long)(x) >> 32)
#endif

EXPORT int sync_file_range(int fd, off64_t at, off64_t len, unsigned flags)
{
#ifdef __arm__
	return syscall(SYS_arm_sync_file_range, fd, flags, WHOLE(at), WHOLE(len));
#else
	return syscall(SYS_sync_file_range, fd, WHOLE(at), WHOLE(len), flags);
#endif
}

/* with no flags, the older calls, which every kernel has; the kernel takes
 * the place in the file as two numbers on every machine */
EXPORT ssize_t preadv64v2(int fd, const struct iovec *v, int n, off64_t at, int flags)
{
	if (!flags)
		return at == -1 ? readv(fd, v, n) : preadv64(fd, v, n, at);
	return syscall(SYS_preadv2, fd, v, n, (long)at, (long)(at >> 32), flags);
}

EXPORT ssize_t pwritev64v2(int fd, const struct iovec *v, int n, off64_t at, int flags)
{
	if (!flags)
		return at == -1 ? writev(fd, v, n) : pwritev64(fd, v, n, at);
	return syscall(SYS_pwritev2, fd, v, n, (long)at, (long)(at >> 32), flags);
}

EXPORT ssize_t preadv2(int fd, const struct iovec *v, int n, off_t at, int flags)
{
	return preadv64v2(fd, v, n, at, flags);
}

EXPORT ssize_t pwritev2(int fd, const struct iovec *v, int n, off_t at, int flags)
{
	return pwritev64v2(fd, v, n, at, flags);
}
#endif
