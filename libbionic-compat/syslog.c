/* syslog.c: a program's messages to the system's log, as on Linux: to
 * /dev/log, where the syslogd its owner started listens. With none there, to
 * Android's log by bionic's own syslog, while its logd answers; with neither
 * nowhere, as on Linux without a syslogd, where bionic's writes them on the
 * program's terminal. After musl's (src/misc/syslog.c). */
#include "compat.h"
#include <fcntl.h>
#include <pthread.h>
#include <stdarg.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <syslog.h>
#include <time.h>

#ifdef BIONIC_COMPAT_STATIC
void __real_openlog(const char *, int, int);
void __real_vsyslog(int, const char *, va_list);
#endif

static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
static char tag[32];
static int options, facility = LOG_USER, mask = 0xff, to = -1;

/* a socket to PATH, or -1 where nobody listens */
static int reach(const char *path)
{
	struct sockaddr_un a = { .sun_family = AF_UNIX };
	int fd = socket(AF_UNIX, SOCK_DGRAM | SOCK_CLOEXEC, 0);

	if (fd < 0)
		return -1;
	strcpy(a.sun_path, path);
	if (!connect(fd, (struct sockaddr *)&a, sizeof a))
		return fd;
	close(fd);
	return -1;
}

/* a syslogd that ended or started again is looked for once more */
static int to_syslogd(const char *line, size_t len)
{
	for (int n = 0; n < 2; n++) {
		if (to < 0 && (to = reach("/dev/log")) < 0)
			return 0;
		if (send(to, line, len, MSG_NOSIGNAL) >= 0)
			return 1;
		close(to);
		to = -1;
	}
	return 0;
}

static void bionics(int priority, const char *format, ...)
{
	va_list ap;

	va_start(ap, format);
	REAL(vsyslog)(priority, format, ap);
	va_end(ap);
}

static int to_logd(int priority, const char *text)
{
	int fd = reach("/dev/socket/logdw");

	if (fd < 0)
		return 0;
	close(fd);
	REAL(openlog)(*tag ? tag : 0, 0, facility);
	bionics(priority, "%s", text);
	return 1;
}

/* the format with each %m the text of error e: Android 7's own printf knows
 * no %m */
static const char *with_error(const char *format, int e, char *buf, size_t size)
{
	const char *text = strerror(e);
	size_t n = 0;

	if (!strstr(format, "%m"))
		return format;
	for (; *format && n + 3 < size; format++) {
		if (format[0] == '%' && format[1] == 'm') {
			for (const char *t = text; *t && n + 3 < size; t++) {
				if (*t == '%')
					buf[n++] = '%';
				buf[n++] = *t;
			}
			format++;
			continue;
		}
		buf[n++] = *format;
		if (format[0] == '%' && format[1])
			buf[n++] = *++format;
	}
	buf[n] = 0;
	return buf;
}

static void put_line(int priority, const char *format, va_list ap)
{
	char stamp[16], line[1024], own[1024];
	int head, len, n, fd, e = errno;
	time_t now = time(0);
	struct tm tm;

	if (!(priority & LOG_FACMASK))
		priority |= facility;
	gmtime_r(&now, &tm);
	strftime(stamp, sizeof stamp, "%b %e %T", &tm);
	head = snprintf(line, sizeof line, "<%d>%s ", priority, stamp);
	len = head + snprintf(line + head, sizeof line - head, "%s", *tag ? tag : getprogname());
	if (options & LOG_PID)
		len += snprintf(line + len, sizeof line - len, "[%d]", getpid());
	len += snprintf(line + len, sizeof line - len, ": ");
	n = vsnprintf(line + len, sizeof line - len, with_error(format, e, own, sizeof own), ap);
	errno = e;
	if (n < 0)
		return;
	/* as long as fits, ended by one line break */
	e = len;
	len = n < (int)sizeof line - len - 1 ? len + n : (int)sizeof line - 2;
	if (line[len - 1] != '\n')
		line[len++] = '\n';
	line[len] = 0;
	if (!to_syslogd(line, len) && !to_logd(priority, line + e) && (options & LOG_CONS) &&
			(fd = open("/dev/console", O_WRONLY | O_NOCTTY | O_CLOEXEC)) >= 0) {
		dprintf(fd, "%s", line + head);
		close(fd);
	}
	if (options & LOG_PERROR)
		dprintf(2, "%s", line + head);
}

EXPORT void OURS(vsyslog)(int priority, const char *format, va_list ap)
{
	if (!(mask & LOG_MASK(LOG_PRI(priority))) || (priority & ~0x3ff))
		return;
	pthread_mutex_lock(&lock);
	put_line(priority, format, ap);
	pthread_mutex_unlock(&lock);
}

EXPORT void OURS(syslog)(int priority, const char *format, ...)
{
	va_list ap;

	va_start(ap, format);
	OURS(vsyslog)(priority, format, ap);
	va_end(ap);
}

EXPORT void OURS(openlog)(const char *name, int option, int which)
{
	pthread_mutex_lock(&lock);
	strlcpy(tag, name ? name : "", sizeof tag);
	options = option;
	facility = which;
	if ((option & LOG_NDELAY) && to < 0)
		to = reach("/dev/log");
	pthread_mutex_unlock(&lock);
}

EXPORT void OURS(closelog)(void)
{
	pthread_mutex_lock(&lock);
	if (to >= 0)
		close(to);
	to = -1;
	pthread_mutex_unlock(&lock);
}

EXPORT int OURS(setlogmask)(int new)
{
	int old;

	pthread_mutex_lock(&lock);
	old = mask;
	if (new)
		mask = new;
	pthread_mutex_unlock(&lock);
	return old;
}
