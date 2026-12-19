/* l64a.c: glibc's l64a, which bionic lacks; declared by the sysroot's stdlib.h
 * (ndk-patches). */
#include "compat.h"

/* a 32-bit number as up to six characters of ./0-9A-Za-z, least significant first */
EXPORT char *l64a(long value)
{
	static const char digits[] = "./0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz";
	static char out[7];
	unsigned long v = (unsigned long)value & 0xffffffffUL;
	int i = 0;
	while (v && i < 6) {
		out[i++] = digits[v & 63];
		v >>= 6;
	}
	out[i] = 0;
	return out;
}
