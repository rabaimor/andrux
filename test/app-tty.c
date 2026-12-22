/* app-tty.c: a terminal app in miniature, for a check on a real phone. Started
 * as root, it becomes an app: the groups, the gid and the uid first, then the
 * app's own SELinux domain, as zygote gives them. There it opens a new pair of
 * terminals and starts CMD on it in a session of its own, as such an app does.
 * The keys and the screen are this program's input and output, by two pipes and
 * a process that stays root: in the app's domain an open file of root's is
 * checked anew, and refused.
 *   app-tty CONTEXT UID GROUPS CMD...   GROUPS as 3003,9997
 * CONTEXT, whole, and the ids are a running app's: ps -A -o PID,USER,LABEL and
 * /proc/PID/status. What a running app has and this one lacks: zygote's seccomp
 * filter, a mount namespace and a cgroup of its own, an empty capability
 * bounding set. Built static by the NDK's clang for aarch64-linux-android24. */
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <grp.h>
#include <poll.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/wait.h>
#include <termios.h>
#include <unistd.h>

static void must(int ok, const char *what)
{
	if (ok) return;
	fprintf(stderr, "app-tty: %s: %s\n", what, strerror(errno));
	exit(125);
}

/* what comes on each file's input handed to its output, until the second ends */
static void relay(int keys, int to, int from, int screen)
{
	struct pollfd f[2] = { { keys, POLLIN, 0 }, { from, POLLIN, 0 } };
	char b[4096];
	ssize_t k;
	for (;;) {
		if (poll(f, 2, -1) < 0 && errno != EINTR) return;
		if (f[1].revents && ((k = read(from, b, sizeof b)) <= 0 || write(screen, b, k) != k)) return;
		if (f[0].revents) {
			if ((k = read(keys, b, sizeof b)) <= 0) f[0].fd = -1;
			else if (write(to, b, k) != k) return;
		}
	}
}

static int code(pid_t p)
{
	int st = 0;
	waitpid(p, &st, 0);
	return WIFEXITED(st) ? WEXITSTATUS(st) : 128 + WTERMSIG(st);
}

int main(int argc, char **argv)
{
	gid_t g[64];
	int n = 0, in[2], out[2];
	char *w;
	struct winsize z = { 33, 99, 0, 0 };
	struct termios old, raw;
	if (argc < 5) { fprintf(stderr, "usage: app-tty CONTEXT UID GROUPS CMD...\n"); return 2; }
	uid_t u = atoi(argv[2]);
	while ((w = strsep(&argv[3], ",")) && n < 64) if (*w) g[n++] = atoi(w);
	ioctl(0, TIOCGWINSZ, &z);
	must(pipe2(in, O_CLOEXEC) == 0 && pipe2(out, O_CLOEXEC) == 0, "two pipes");
	pid_t app = fork();
	if (app) {
		close(in[0]), close(out[1]);
		int own = tcgetattr(0, &old) == 0;
		if (own) { raw = old; cfmakeraw(&raw); tcsetattr(0, TCSANOW, &raw); }
		relay(0, in[1], out[0], 1);
		if (own) tcsetattr(0, TCSANOW, &old);
		return code(app);
	}
	dup2(in[0], 0), dup2(out[1], 1), dup2(out[1], 2);
	must(setgroups(n, g) == 0 && setresgid(u, u, u) == 0 && setresuid(u, u, u) == 0, "the app's ids");
	int fd = open("/proc/self/attr/current", O_WRONLY | O_CLOEXEC);
	must(fd >= 0 && write(fd, argv[1], strlen(argv[1])) == (ssize_t)strlen(argv[1]), "the app's domain");
	close(fd);
	int m = posix_openpt(O_RDWR | O_NOCTTY | O_CLOEXEC);
	must(m >= 0 && unlockpt(m) == 0 && ptsname(m), "a terminal of the app's own");
	ioctl(m, TIOCSWINSZ, &z);
	pid_t p = fork();
	if (p == 0) {
		setsid();
		int s = open(ptsname(m), O_RDWR);
		must(s >= 0, "the terminal's other side");
		ioctl(s, TIOCSCTTY, 0);
		for (int i = 0; i < 3; i++) dup2(s, i);
		if (s > 2) close(s);
		setenv("TERM", "xterm-256color", 1);
		execv(argv[4], argv + 4);
		must(0, argv[4]);
	}
	relay(0, m, m, 1);
	return code(p);
}
