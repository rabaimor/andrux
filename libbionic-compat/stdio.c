/* stdio.c: the stream calls bionic lacks: fopencookie, a stream of a
 * program's own functions, which is bionic's funopen by another shape, and
 * the _unlocked calls it has only from API 28 or not at all (the wide ones).
 * Those are the locked call: a stream's lock may be taken again by who holds
 * it, so they answer the same. */
#include "compat.h"
#include <wchar.h>

struct cookie { void *of; cookie_io_functions_t io; };

static int cookie_read(void *v, char *buf, int n)
{
	struct cookie *c = v;
	return c->io.read(c->of, buf, n);
}

/* a cookie's write says 0 for an error, stdio's -1 */
static int cookie_write(void *v, const char *buf, int n)
{
	struct cookie *c = v;
	ssize_t r = c->io.write ? c->io.write(c->of, buf, n) : n;
	return r > 0 ? r : -1;
}

static fpos64_t cookie_seek(void *v, fpos64_t at, int from)
{
	struct cookie *c = v;
	off64_t o = at;
	return c->io.seek(c->of, &o, from) ? -1 : o;
}

static int cookie_close(void *v)
{
	struct cookie *c = v;
	int r = c->io.close ? c->io.close(c->of) : 0;
	free(c);
	return r;
}

/* no function to read: every read is the end */
static int nothing(void *v, char *buf, int n)
{
	(void)v, (void)buf, (void)n;
	return 0;
}

EXPORT FILE *fopencookie(void *of, const char *mode, cookie_io_functions_t io)
{
	int both = !!strchr(mode, '+');
	struct cookie *c;
	FILE *f;

	if (!strchr("rwa", *mode)) {
		errno = EINVAL;
		return 0;
	}
	if (!(c = malloc(sizeof *c)))
		return 0;
	c->of = of;
	c->io = io;
	f = funopen64(c, both || *mode == 'r' ? io.read ? cookie_read : nothing : 0,
		both || *mode != 'r' ? cookie_write : 0, io.seek ? cookie_seek : 0, cookie_close);
	if (!f)
		free(c);
	return f;
}

EXPORT wint_t fgetwc_unlocked(FILE *f) { return fgetwc(f); }
EXPORT wint_t getwc_unlocked(FILE *f) { return fgetwc(f); }
EXPORT wint_t getwchar_unlocked(void) { return fgetwc(stdin); }
EXPORT wint_t fputwc_unlocked(wchar_t c, FILE *f) { return fputwc(c, f); }
EXPORT wint_t putwc_unlocked(wchar_t c, FILE *f) { return fputwc(c, f); }
EXPORT wint_t putwchar_unlocked(wchar_t c) { return fputwc(c, stdout); }
EXPORT wchar_t *fgetws_unlocked(wchar_t *s, int n, FILE *f) { return fgetws(s, n, f); }
EXPORT int fputws_unlocked(const wchar_t *s, FILE *f) { return fputws(s, f); }

#ifndef BIONIC_COMPAT_STATIC
/* from API 28 bionic's locked call is made of its unlocked one, which the
 * loader would find here again: so bionic's own where the phone has it */
#define BIONICS(name, locked) ({ \
	static __typeof__(&locked) found; \
	__typeof__(found) f_ = __atomic_load_n(&found, __ATOMIC_RELAXED); \
	if (!f_) { \
		if (!(f_ = (__typeof__(f_))__bionic_compat_libc(#name))) \
			f_ = locked; \
		__atomic_store_n(&found, f_, __ATOMIC_RELAXED); \
	} \
	f_; })

EXPORT int fflush_unlocked(FILE *f) { return BIONICS(fflush_unlocked, fflush)(f); }
EXPORT int fgetc_unlocked(FILE *f) { return BIONICS(fgetc_unlocked, fgetc)(f); }
EXPORT int fputc_unlocked(int c, FILE *f) { return BIONICS(fputc_unlocked, fputc)(c, f); }
EXPORT int fputs_unlocked(const char *s, FILE *f) { return BIONICS(fputs_unlocked, fputs)(s, f); }
EXPORT char *fgets_unlocked(char *s, int n, FILE *f) { return BIONICS(fgets_unlocked, fgets)(s, n, f); }
EXPORT size_t fread_unlocked(void *p, size_t size, size_t n, FILE *f)
{
	return BIONICS(fread_unlocked, fread)(p, size, n, f);
}
EXPORT size_t fwrite_unlocked(const void *p, size_t size, size_t n, FILE *f)
{
	return BIONICS(fwrite_unlocked, fwrite)(p, size, n, f);
}
#endif
