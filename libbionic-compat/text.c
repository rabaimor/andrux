/* text.c: the old names of memory's and strings' calls, which bionic has as
 * macros alone; and calls whose header gives them inline or by another name,
 * for a program that looks for the symbol. Each is defined under a name of
 * the library's own, the header's macro or inline of its name standing in
 * the way, and exported under the real one. */
#include "compat.h"

#define NAMED(f) __asm__(#f)

EXPORT int compat_bcmp(const void *, const void *, size_t) NAMED(bcmp);
EXPORT void compat_bcopy(const void *, void *, size_t) NAMED(bcopy);
EXPORT void compat_bzero(void *, size_t) NAMED(bzero);
EXPORT char *compat_index(const char *, int) NAMED(index);
EXPORT char *compat_rindex(const char *, int) NAMED(rindex);
int compat_bcmp(const void *a, const void *b, size_t n) { return memcmp(a, b, n); }
void compat_bcopy(const void *from, void *to, size_t n) { memmove(to, from, n); }
void compat_bzero(void *p, size_t n) { memset(p, 0, n); }
char *compat_index(const char *s, int c) { return strchr(s, c); }
char *compat_rindex(const char *s, int c) { return strrchr(s, c); }

#ifndef BIONIC_COMPAT_STATIC
EXPORT int compat_ffsl(long) NAMED(ffsl);
EXPORT int compat_ffsll(long long) NAMED(ffsll);
EXPORT void compat_swab(const void *, void *, ssize_t) NAMED(swab);
EXPORT double compat_strtod_l(const char *, char **, locale_t) NAMED(strtod_l);
EXPORT float compat_strtof_l(const char *, char **, locale_t) NAMED(strtof_l);
int compat_ffsl(long n) { return __builtin_ffsl(n); }
int compat_ffsll(long long n) { return __builtin_ffsll(n); }
void compat_swab(const void *from, void *to, ssize_t n)
{
	const char *a = from;
	char *b = to;

	for (; n > 1; n -= 2, a += 2, b += 2) {
		char c = a[0];
		b[0] = a[1];
		b[1] = c;
	}
}
double compat_strtod_l(const char *s, char **end, locale_t l) { (void)l; return strtod(s, end); }
float compat_strtof_l(const char *s, char **end, locale_t l) { (void)l; return strtof(s, end); }
#endif
