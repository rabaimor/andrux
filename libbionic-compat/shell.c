/* shell.c: popen and pclose, which run a command by the system's own sh, the
 * path from the layout, where bionic's run Android's /system/bin/sh. After
 * musl's (src/stdio/popen.c), which keeps the child's number in its FILE;
 * bionic's has no place for one, so a list holds them, and pclose hands a
 * stream it doesn't know to bionic's. system is musl's own file, compiled
 * by the recipe with the same path. */
#include "compat.h"
#include <fcntl.h>
#include <pthread.h>
#include <spawn.h>
#include <sys/wait.h>

#ifdef BIONIC_COMPAT_STATIC
int __real_pclose(FILE *);
#endif

static struct child { struct child *next; FILE *f; int fd; pid_t pid; } *children;
static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;

/* the child of stream f off the list, or null */
static struct child *take(FILE *f)
{
	struct child **at, *c;

	for (at = &children; (c = *at) && c->f != f; at = &c->next);
	if (c)
		*at = c->next;
	return c;
}

EXPORT FILE *OURS(popen)(const char *command, const char *mode)
{
	char *const argv[] = { "sh", "-c", (char *)command, 0 };
	posix_spawn_file_actions_t fa;
	struct child *c, *l;
	int p[2], ours = *mode == 'w', e;

	if (*mode != 'r' && *mode != 'w') {
		errno = EINVAL;
		return 0;
	}
	if (!(c = malloc(sizeof *c)))
		return 0;
	if (pipe2(p, O_CLOEXEC)) {
		free(c);
		return 0;
	}
	if (!(c->f = fdopen(p[ours], mode))) {
		e = errno;
		close(p[0]);
		close(p[1]);
		free(c);
		errno = e;
		return 0;
	}
	c->fd = p[ours];
	pthread_mutex_lock(&lock);
	/* one ended by fclose, its FILE used again */
	free(take(c->f));
	if (!(e = posix_spawn_file_actions_init(&fa))) {
		/* the streams open to other children stay out of this one */
		for (l = children; l && !e; l = l->next)
			e = posix_spawn_file_actions_addclose(&fa, l->fd);
		if (!e)
			e = posix_spawn_file_actions_adddup2(&fa, p[!ours], !ours);
		if (!e)
			e = posix_spawn(&c->pid, BIONIC_COMPAT_SH, &fa, 0, argv, environ);
		posix_spawn_file_actions_destroy(&fa);
	}
	if (!e) {
		c->next = children;
		children = c;
		if (!strchr(mode, 'e'))
			fcntl(c->fd, F_SETFD, 0);
	}
	pthread_mutex_unlock(&lock);
	close(p[!ours]);
	if (!e)
		return c->f;
	fclose(c->f);
	free(c);
	errno = e;
	return 0;
}

EXPORT int OURS(pclose)(FILE *f)
{
	struct child *c;
	int status = -1;
	pid_t r;

	pthread_mutex_lock(&lock);
	c = take(f);
	pthread_mutex_unlock(&lock);
	if (!c)
		return REAL(pclose)(f);
	fclose(f);
	while ((r = waitpid(c->pid, &status, 0)) < 0 && errno == EINTR);
	free(c);
	return r < 0 ? -1 : status;
}
