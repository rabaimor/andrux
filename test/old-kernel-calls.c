/* old-kernel-calls.c: the calls the compat library's kernel.c stands for, in
 * a static program: whether a child draws random numbers of its own by
 * libc.a's arc4random, after a fork and after one beside a thread, and
 * whether rename, renameat and renameat2 rename; ends with 0 when all do.
 * Built by test/old-kernel.sh with that file, whole and with its mutants. */
#include <errno.h>
#include <fcntl.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

/* the NDK's header gives it from Android 11 on alone, its libc.a always */
int renameat2(int, const char *, int, const char *, unsigned);

static int differ(const char *what)
{
	unsigned char here[32], there[32] = { 0 };
	int p[2], st;
	pid_t pid;

	arc4random_buf(here, sizeof here); /* the state is made before the fork */
	if (pipe(p) || (pid = fork()) < 0)
		return perror(what), 0;
	if (!pid) {
		arc4random_buf(there, sizeof there);
		_exit(write(p[1], there, sizeof there) != sizeof there);
	}
	arc4random_buf(here, sizeof here);
	close(p[1]);
	if (read(p[0], there, sizeof there) != sizeof there)
		memset(there, 0, sizeof there);
	close(p[0]);
	waitpid(pid, &st, 0);
	if (st || !memcmp(here, there, sizeof here)) {
		printf("%s: %s\n", what, st ? "the child failed" : "parent and child drew the same numbers");
		return 0;
	}
	return 1;
}

/* each of the three renames a file in a folder of its own, by way of two names */
static int renames(void)
{
	char dir[] = "/tmp/old-kernel-calls.XXXXXX", a[64], b[64];
	int fd, good;

	if (!mkdtemp(dir))
		return perror("mkdtemp"), 0;
	snprintf(a, sizeof a, "%s/a", dir);
	snprintf(b, sizeof b, "%s/b", dir);
	if ((fd = open(a, O_WRONLY | O_CREAT, 0600)) < 0)
		return perror(a), 0;
	close(fd);
	good = !rename(a, b) && !renameat(AT_FDCWD, b, AT_FDCWD, a) && !renameat2(AT_FDCWD, a, AT_FDCWD, b, 0);
	if (!good)
		printf("rename: %s\n", strerror(errno));
	unlink(a);
	unlink(b);
	rmdir(dir);
	return good;
}

static void *idle(void *unused)
{
	pause();
	return unused;
}

int main(void)
{
	unsigned char a[32], b[32];
	pthread_t t;
	int i, good = differ("fork");

	if (pthread_create(&t, 0, idle, 0))
		return perror("pthread_create"), 2;
	good &= differ("fork beside a thread");
	good &= renames();
	/* the parent's own numbers go on, never the same twice */
	arc4random_buf(a, sizeof a);
	for (i = 0; i < 1000; i++) {
		arc4random_buf(b, sizeof b);
		if (!memcmp(a, b, sizeof a))
			return puts("the parent drew the same numbers twice"), 1;
	}
	return !good;
}
