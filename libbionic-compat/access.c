/* access.c: what a program may do by the rights it runs with, for programs
 * whose real and effective ids differ, which Android has none of and a
 * setuid one has: faccessat with AT_EACCESS, which bionic refuses, eaccess
 * and euidaccess, secure_getenv and issetugid. */
#include "compat.h"
#include <fcntl.h>
#include <sched.h>
#include <signal.h>
#include <sys/auxv.h>
#include <sys/syscall.h>
#include <sys/wait.h>

/* AT_EACCESS on a kernel older than 5.8, musl's way: a child that shares
 * this memory makes the effective ids its real ones and asks */
struct ask { int fd, mode, error; const char *name; };

static int asker(void *v)
{
	struct ask *a = v;
#ifdef __LP64__
	if (syscall(SYS_setregid, getegid(), -1) || syscall(SYS_setreuid, geteuid(), -1))
#else
	if (syscall(SYS_setregid32, getegid(), -1) || syscall(SYS_setreuid32, geteuid(), -1))
#endif
		return 0;
	a->error = syscall(SYS_faccessat, a->fd, a->name, a->mode) ? errno : 0;
	return 0;
}

static int by_child(int fd, const char *name, int mode)
{
	char stack[4096] __attribute__((aligned(16)));
	struct ask a = { fd, mode, EBUSY, name };
	sigset_t all, old;
	pid_t pid;

	sigfillset(&all);
	pthread_sigmask(SIG_BLOCK, &all, &old);
	pid = clone(asker, stack + sizeof stack, CLONE_VM | CLONE_VFORK, &a);
	if (pid > 0)
		while (waitpid(pid, 0, __WCLONE) < 0 && errno == EINTR);
	pthread_sigmask(SIG_SETMASK, &old, 0);
	if (!a.error)
		return 0;
	errno = a.error;
	return -1;
}

/* With one set of ids the check by either is the same, so the newer system
 * call, which an app's filter kills for, is left to who needs it. */
EXPORT int faccessat(int fd, const char *name, int mode, int flags)
{
	int one = getuid() == geteuid() && getgid() == getegid();

	if (!flags || (flags == AT_EACCESS && one))
		return syscall(SYS_faccessat, fd, name, mode);
	if (!syscall(SYS_faccessat2, fd, name, mode, flags))
		return 0;
	if (errno != ENOSYS)
		return -1;
	if (flags != AT_EACCESS) {
		errno = EINVAL;
		return -1;
	}
	return by_child(fd, name, mode);
}

EXPORT int euidaccess(const char *name, int mode)
{
	return faccessat(AT_FDCWD, name, mode, AT_EACCESS);
}

EXPORT int eaccess(const char *name, int mode)
{
	return faccessat(AT_FDCWD, name, mode, AT_EACCESS);
}

/* Started with rights its caller lacks: the kernel's own mark, or, for a
 * program sud starts, which can't set that mark, ids that differ, the saved
 * ones too, since a program that gave its rights up for a while keeps them
 * there. */
EXPORT int issetugid(void)
{
	uid_t r, e, s;
	gid_t rg, eg, sg;

	if (getauxval(AT_SECURE))
		return 1;
	getresuid(&r, &e, &s);
	getresgid(&rg, &eg, &sg);
	return r != e || r != s || rg != eg || rg != sg;
}

EXPORT char *secure_getenv(const char *name)
{
	return issetugid() ? 0 : getenv(name);
}
