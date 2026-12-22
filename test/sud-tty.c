/* sud-tty.c: the kernel rig's program on a terminal. sud starts it, and the
 * kernel itself does as a setuid file, the model each case is held to. It acts
 * on its words in their order and says each on its output:
 *   ids          ids REAL EFFECTIVE SAVED
 *   mark FILE    the same line added to FILE, for a run nobody can see
 *   dev          devtty yes or no, whether /dev/tty opens; files T T T, which
 *                of 0, 1 and 2 are terminals
 *   front        front yes or no, whether its group is the terminal's own
 *   size         size ROWS COLUMNS, now and at each change
 *   child        a child in its group, "child", which waits for a signal
 *   apart FILE   a child in a group of its own, which writes FILE after 0.6 s
 *   late FILE    the same, in the program's own group
 *   cont         says "continued" at each SIGCONT
 *   line         "ready", then a line read from /dev/tty: line TEXT, or line
 *                error N, or line end
 *   in           a line read from its input: in TEXT
 *   secret       its terminal's echo off, then "secret? ", a line read, the
 *                echo back: read N, its length
 *   flood N      its terminal raw, N bytes written while N are read, both of
 *                one pattern: "raw", the bytes, then "flood ok" or "flood bad"
 *   say WORD     WORD's own bytes
 *   umask        umask NNN
 *   ignore N, raise N, sleep MS, exit N, wait
 * Built static by the NDK's clang for x86_64-linux-android; the rig builds it. */
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <termios.h>
#include <unistd.h>

static void say(const char *f, ...)
{
	char b[1024];
	va_list a;
	va_start(a, f);
	int n = vsnprintf(b, sizeof b - 1, f, a);
	va_end(a);
	b[n++] = '\n';
	if (write(1, b, n) != n) return;
}

static int tty(void)
{
	static int fd = -2;
	if (fd == -2) fd = open("/dev/tty", O_RDWR | O_CLOEXEC);
	return fd;
}

static void size(int s)
{
	struct winsize w = {0};
	(void)s;
	ioctl(tty(), TIOCGWINSZ, &w);
	say("size %d %d", w.ws_row, w.ws_col);
}

static void continued(int s) { (void)s; say("continued"); }

static void on(int sig, void (*f)(int))
{
	struct sigaction a = { .sa_handler = f, .sa_flags = SA_RESTART };
	sigaction(sig, &a, NULL);
}

static void line(const char *what, int fd)
{
	char b[512];
	ssize_t n = read(fd, b, sizeof b - 1);
	if (n < 0) { say("%s error %d", what, errno); return; }
	if (n == 0) { say("%s end", what); return; }
	b[n] = 0;
	b[strcspn(b, "\n")] = 0;
	say("%s %s", what, b);
}

static void secret(void)
{
	struct termios old, t;
	char b[64];
	tcgetattr(0, &old);
	t = old;
	t.c_lflag &= ~(ECHO | ECHONL);
	tcsetattr(0, TCSANOW, &t);
	if (write(1, "secret? ", 8) != 8) return;
	ssize_t n = read(0, b, sizeof b);
	tcsetattr(0, TCSANOW, &old);
	say("read %d", (int)n);
}

static void mark(const char *f)
{
	uid_t r, e, s;
	char b[64];
	int fd = open(f, O_WRONLY | O_CREAT | O_APPEND | O_CLOEXEC, 0644);
	getresuid(&r, &e, &s);
	int n = snprintf(b, sizeof b, "ids %u %u %u\n", r, e, s);
	if (fd < 0 || write(fd, b, n) != n) say("mark error %d", errno);
	close(fd);
}

/* every value of a byte, and no short period */
static unsigned char pattern(long i) { return (unsigned char)(i * 7 + i / 251); }

static void flood(long n)
{
	struct termios old, t;
	unsigned char b[4096];
	long i = 0, bad = -1;
	int st;
	tcgetattr(0, &old);
	t = old;
	cfmakeraw(&t);
	t.c_cc[VMIN] = 1;
	t.c_cc[VTIME] = 0;
	tcsetattr(0, TCSANOW, &t);
	say("raw");
	pid_t p = fork();
	if (p == 0) {
		while (i < n) {
			long k = n - i < (long)sizeof b ? n - i : (long)sizeof b;
			for (long j = 0; j < k; j++) b[j] = pattern(i + j);
			for (long d = 0; d < k;) {
				ssize_t w = write(1, b + d, k - d);
				if (w <= 0) _exit(1);
				d += w;
			}
			i += k;
		}
		_exit(0);
	}
	while (i < n) {
		ssize_t r = read(0, b, sizeof b);
		if (r <= 0) break;
		for (long j = 0; j < r; j++) if (b[j] != pattern(i + j) && bad < 0) bad = i + j;
		i += r;
	}
	waitpid(p, &st, 0);
	tcsetattr(0, TCSADRAIN, &old);
	if (st == 0 && i == n && bad < 0) say("flood ok");
	else say("flood bad: %ld of %ld read, the first wrong at %ld, the writer %d", i, n, bad, st);
}

int main(int argc, char **argv)
{
	uid_t r, e, s;
	pid_t p;
	int i;
	for (i = 1; i < argc; i++) {
		const char *w = argv[i], *v = i + 1 < argc ? argv[i + 1] : "";
		if (!strcmp(w, "ids")) {
			getresuid(&r, &e, &s);
			say("ids %u %u %u", r, e, s);
		} else if (!strcmp(w, "mark")) {
			mark(v), i++;
		} else if (!strcmp(w, "dev")) {
			say("devtty %s", tty() < 0 ? "no" : "yes");
			say("files %d %d %d", isatty(0), isatty(1), isatty(2));
		} else if (!strcmp(w, "front")) {
			say("front %s", tcgetpgrp(tty()) == getpgrp() ? "yes" : "no");
		} else if (!strcmp(w, "size")) {
			on(SIGWINCH, size);
			size(0);
		} else if (!strcmp(w, "child")) {
			p = fork();
			if (p == 0) for (say("child");;) pause();
			usleep(100000);
		} else if (!strcmp(w, "apart") || !strcmp(w, "late")) {
			p = fork();
			if (*w == 'a') setpgid(p, p);
			if (p == 0) { usleep(600000); mark(v); _exit(0); }
			i++;
		} else if (!strcmp(w, "cont")) {
			on(SIGCONT, continued);
		} else if (!strcmp(w, "line")) {
			say("ready");
			line("line", tty());
		} else if (!strcmp(w, "in")) {
			line("in", 0);
		} else if (!strcmp(w, "secret")) {
			secret();
		} else if (!strcmp(w, "flood")) {
			flood(atol(v)), i++;
		} else if (!strcmp(w, "say")) {
			say("%s", v), i++;
		} else if (!strcmp(w, "umask")) {
			mode_t m = umask(0);
			umask(m);
			say("umask %03o", m);
		} else if (!strcmp(w, "ignore")) {
			signal(atoi(v), SIG_IGN), i++;
		} else if (!strcmp(w, "raise")) {
			raise(atoi(v)), i++;
		} else if (!strcmp(w, "sleep")) {
			usleep(atoi(v) * 1000), i++;
		} else if (!strcmp(w, "wait")) {
			for (say("waiting");;) pause();
		} else if (!strcmp(w, "exit")) {
			return atoi(v);
		}
	}
	return 0;
}
