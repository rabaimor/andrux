/* threads.c: membarrier, the kernel's own call, and four calls bionic gained
 * after API 24, by the thread's number, which bionic gives at every level:
 * its name, its priority and the processors it may run on. The four in the
 * shared library alone: a static program links r30's libc.a, which has
 * them. */
#include "compat.h"
#include <sys/membarrier.h>
#include <sys/syscall.h>

EXPORT int membarrier(int command, int flags)
{
	return syscall(SYS_membarrier, command, flags);
}

#ifndef BIONIC_COMPAT_STATIC
#include <fcntl.h>
#include <pthread.h>
#include <sched.h>
#include <sys/prctl.h>

/* these answer with the error itself and leave errno as it was */
static int answer(int r, int before)
{
	int e = r < 0 ? errno : 0;

	errno = before;
	return e;
}

EXPORT int pthread_getname_np(pthread_t t, char *name, size_t size)
{
	int before = errno, fd;
	char path[64];
	ssize_t n;

	/* the kernel's length for a name, its end with it */
	if (size < 16)
		return ERANGE;
	if (pthread_equal(t, pthread_self()))
		return answer(prctl(PR_GET_NAME, name), before);
	snprintf(path, sizeof path, "/proc/self/task/%d/comm", pthread_gettid_np(t));
	if ((fd = open(path, O_RDONLY | O_CLOEXEC)) < 0)
		return answer(-1, before);
	n = read(fd, name, size - 1);
	close(fd);
	if (n > 0)
		name[name[n - 1] == '\n' ? n - 1 : n] = 0;
	return answer(n > 0 ? 0 : -1, before);
}

EXPORT int pthread_setschedprio(pthread_t t, int priority)
{
	struct sched_param p = { .sched_priority = priority };
	int before = errno;

	return answer(sched_setparam(pthread_gettid_np(t), &p), before);
}

EXPORT int pthread_getaffinity_np(pthread_t t, size_t size, cpu_set_t *set)
{
	int before = errno;

	return answer(sched_getaffinity(pthread_gettid_np(t), size, set), before);
}

EXPORT int pthread_setaffinity_np(pthread_t t, size_t size, const cpu_set_t *set)
{
	int before = errno;

	return answer(sched_setaffinity(pthread_gettid_np(t), size, set), before);
}
#endif
