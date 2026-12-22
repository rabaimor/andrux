/* tty.c: tcsetattr, whose TCSAFLUSH, the way a password prompt turns the
 * echo off, Android's policy refuses on an app's own terminal. There what
 * was typed ahead is thrown away and the rest set by the two calls the
 * policy allows; everywhere else it is the one call. And the two calls for
 * the window's size, which the header gives inline below API 35, for a
 * program that looks for the symbol. */
#include "compat.h"
#include <termios.h>

EXPORT int OURS(tcsetattr)(int fd, int when, const struct termios *t)
{
	int cmd;

	switch (when) {
	case TCSANOW: cmd = TCSETS; break;
	case TCSADRAIN: cmd = TCSETSW; break;
	case TCSAFLUSH: cmd = TCSETSF; break;
	default: errno = EINVAL; return -1;
	}
	if (!ioctl(fd, cmd, t))
		return 0;
	if (cmd != TCSETSF || errno != EACCES)
		return -1;
	return ioctl(fd, TCFLSH, TCIFLUSH) ? -1 : ioctl(fd, TCSETSW, t);
}

#ifndef BIONIC_COMPAT_STATIC
EXPORT int compat_tcgetwinsize(int, struct winsize *) __asm__("tcgetwinsize");
EXPORT int compat_tcsetwinsize(int, const struct winsize *) __asm__("tcsetwinsize");
int compat_tcgetwinsize(int fd, struct winsize *w) { return ioctl(fd, TIOCGWINSZ, w); }
int compat_tcsetwinsize(int fd, const struct winsize *w) { return ioctl(fd, TIOCSWINSZ, w); }
#endif
