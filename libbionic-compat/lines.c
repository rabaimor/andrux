/* lines.c: reading the system's files a line at a time, for every other file
 * of the library; two sets, as the two halves were written: the lookups'
 * strict ones (a number with no sign or leading zero, exactly as many fields
 * as the format has) and the file walks' as glibc's fgetpwent reads (strtoul,
 * at most so many fields). */
#include "compat.h"

#ifndef BIONIC_COMPAT_STATIC
/* out of libc.so itself, never the next in load order (RTLD_NEXT): in a
 * process whose program names libc.so first, that one is already behind */
void *__bionic_compat_libc(const char *name) {
	static void *libc;
	void *h = __atomic_load_n(&libc, __ATOMIC_ACQUIRE);
	if (!h) {
		h = dlopen("libc.so", RTLD_NOW | RTLD_NOLOAD);
		__atomic_store_n(&libc, h, __ATOMIC_RELEASE);
	}
	return h ? dlsym(h, name) : 0;
}

void *__bionic_compat_real(const char *name) {
	void *p = __bionic_compat_libc(name);
	if (!p) abort();
	return p;
}
#endif

/* ------------------------------------------------------------ the lookups' */

/* A number of digits alone, no sign and no zero in front of another digit. */
int number(const char *s, unsigned long *out) {
	if (!*s || (s[0] == '0' && s[1])) return 0;
	unsigned long v = 0;
	for (; *s; s++) {
		if (*s < '0' || *s > '9') return 0;
		unsigned long n = v * 10 + (unsigned long)(*s - '0');
		if (n < v || n > 0xfffffffeUL) return 0;
		v = n;
	}
	*out = v;
	return 1;
}

/* Splits line into want fields at ':'; 1 when it holds exactly that many. */
int fields(char *line, char **fld, int want) {
	int n = 0;
	char *p = line;
	while (n < want) {
		fld[n++] = p;
		p = strchr(p, ':');
		if (!p) break;
		*p++ = 0;
	}
	return n == want && !p;
}

/* Reads one line into buf, its line break taken off; 0 at the end, -1 for a
 * line longer than buf, which is skipped whole. */
int readline(FILE *f, char *buf, size_t size) {
	if (!fgets(buf, (int)size, f)) return 0;
	size_t len = strlen(buf);
	if (len && buf[len - 1] == '\n') {
		buf[len - 1] = 0;
		return 1;
	}
	if (feof(f)) return 1;
	int c;
	while ((c = getc(f)) != EOF && c != '\n') {}
	return -1;
}

/* Copies s into the caller's buffer at *at; NULL when it does not fit. */
char *put(const char *s, char **at, size_t *left) {
	size_t len = strlen(s) + 1;
	if (len > *left) return NULL;
	char *d = *at;
	memcpy(d, s, len);
	*at += len;
	*left -= len;
	return d;
}

/* ------------------------------------------------------- the file walks' */

/* one line of a file, at most 4096 bytes, its newline off; 0 at the end of the
 * file, or an error for a line that is too long */
char *line_read(FILE *f, char *buf, size_t size)
{
	size_t n;
	for (;;) {
		if (!fgets(buf, size, f))
			return NULL;
		n = strlen(buf);
		if (n && buf[n - 1] == '\n') {
			buf[n - 1] = 0;
			return buf;
		}
		if (n + 1 >= size) {	/* too long: skip the rest of it */
			int c;
			while ((c = fgetc(f)) != EOF && c != '\n')
				;
			errno = ERANGE;
			return NULL;
		}
		return buf;	/* the last line, no newline */
	}
}

/* split a line at its colons into at most max fields, in place; the number of fields */
int split(char *line, char **field, int max)
{
	int n = 0;
	char *p = line;
	field[n++] = p;
	while (n < max && (p = strchr(p, ':'))) {
		*p++ = 0;
		field[n++] = p;
	}
	return n;
}

/* a number as strtoul reads it, the whole field; 0, or -1 */
int strnum(const char *s, unsigned long *out)
{
	char *end;
	if (!*s)
		return -1;
	errno = 0;
	*out = strtoul(s, &end, 10);
	return (*end || errno) ? -1 : 0;
}

/* ---------------------------------------- what a walk has given (compat.h) */

/* With no memory left an id is forgotten, and given twice at worst. */
void given_add(struct given *g, unsigned id) {
	if (g->n == g->room) {
		unsigned *more = realloc(g->id, (g->room + 64) * sizeof *more);
		if (!more) return;
		g->id = more;
		g->room += 64;
	}
	g->id[g->n++] = id;
}

int given_has(const struct given *g, unsigned id) {
	for (size_t i = 0; i < g->n; i++)
		if (g->id[i] == id) return 1;
	return 0;
}

void given_end(struct given *g) {
	free(g->id);
	*g = (struct given){0};
}
