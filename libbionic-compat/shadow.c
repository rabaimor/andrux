/* shadow.c: the shadow password file's functions, shadow(5) and getspnam(3),
 * which bionic lacks, declared by the library's shadow.h; written from their
 * manual pages, tested against glibc's own on the same files (2026-12-15). An
 * untaken system account, which the file does not list, is answered locked. */
#include "compat.h"
#include "shadow.h"

/* the shadow file, shadow(5): name:password:lastchange:min:max:warn:inactive:expire:flag,
 * a number left empty being -1, and the flag ~0 */
static long optnum(const char *s)
{
	unsigned long v;
	char *end;
	if (!*s)
		return -1;
	errno = 0;
	v = strtoul(s, &end, 10);
	return (*end || errno) ? -2 : (long)v;
}

static struct spwd *parse_sp(char *line)
{
	static struct spwd sp;
	char *fld[9];
	int n = split(line, fld, 9), i;
	long v[6];
	if (n < 2 || !*fld[0]) {
		errno = EINVAL;
		return NULL;
	}
	for (i = 0; i < 6; i++) {
		v[i] = i + 2 < n ? optnum(fld[i + 2]) : -1;
		if (v[i] == -2) {
			errno = EINVAL;
			return NULL;
		}
	}
	sp.sp_namp = fld[0];
	sp.sp_pwdp = fld[1];
	sp.sp_lstchg = v[0];
	sp.sp_min = v[1];
	sp.sp_max = v[2];
	sp.sp_warn = v[3];
	sp.sp_inact = v[4];
	sp.sp_expire = v[5];
	sp.sp_flag = n > 8 && *fld[8] ? strtoul(fld[8], NULL, 10) : ~0UL;
	return &sp;
}

/* one line of the shadow file, as glibc's sgetspent: a copy parsed, the
 * result in static storage */
EXPORT struct spwd *sgetspent(const char *s)
{
	static char buf[4096];
	if (strlen(s) >= sizeof buf) {
		errno = ERANGE;
		return NULL;
	}
	strcpy(buf, s);
	return parse_sp(buf);
}

EXPORT struct spwd *fgetspent(FILE *f)
{
	static char buf[4096];
	struct spwd *sp;
	for (;;) {
		if (!line_read(f, buf, sizeof buf))
			return NULL;
		if (!*buf || *buf == '#')
			continue;
		if ((sp = parse_sp(buf)))
			return sp;
	}
}

static void putnum(FILE *f, long v, int last)
{
	if (v != -1)
		fprintf(f, "%ld", v);
	if (!last)
		fputc(':', f);
}

EXPORT int putspent(const struct spwd *sp, FILE *f)
{
	if (!sp || !f || !sp->sp_namp || !sp->sp_pwdp) {
		errno = EINVAL;
		return -1;
	}
	if (fprintf(f, "%s:%s:", sp->sp_namp, sp->sp_pwdp) < 0)
		return -1;
	putnum(f, sp->sp_lstchg, 0);
	putnum(f, sp->sp_min, 0);
	putnum(f, sp->sp_max, 0);
	putnum(f, sp->sp_warn, 0);
	putnum(f, sp->sp_inact, 0);
	putnum(f, sp->sp_expire, 0);
	if (sp->sp_flag != ~0UL)
		fprintf(f, "%lu", sp->sp_flag);
	return fputc('\n', f) == EOF ? -1 : 0;
}

static FILE *spfile;

EXPORT void setspent(void)
{
	if (spfile)
		rewind(spfile);
	else
		spfile = fopen(SHADOW_FILE, "re");
}

EXPORT void endspent(void)
{
	if (spfile)
		fclose(spfile);
	spfile = NULL;
}

EXPORT struct spwd *getspent(void)
{
	if (!spfile)
		setspent();
	return spfile ? fgetspent(spfile) : NULL;
}

/* the shadow file's line of name; for an untaken system account the file does
 * not list, a locked one, "!" and every other field empty, as stock useradd
 * writes a new account (his decision of 2026-12-16: locked until taken) */
EXPORT struct spwd *getspnam(const char *name)
{
	static struct spwd locked;
	static char lname[256];
	FILE *f = fopen(SHADOW_FILE, "re");
	struct spwd *sp = NULL;
	if (!name)
		return NULL;
	if (f) {
		while ((sp = fgetspent(f)))
			if (!strcmp(sp->sp_namp, name))
				break;
		fclose(f);
	}
	if (sp || strlen(name) >= sizeof lname || !__bionic_compat_untaken(name))
		return sp;
	strcpy(lname, name);
	locked.sp_namp = lname;
	locked.sp_pwdp = (char *)"!";
	locked.sp_lstchg = locked.sp_min = locked.sp_max = -1;
	locked.sp_warn = locked.sp_inact = locked.sp_expire = -1;
	locked.sp_flag = ~0UL;
	return &locked;
}

/* getspnam's reentrant form, as glibc's: the line of name, its strings
 * copied into buf; 0 with *res the entry, 0 with *res NULL when there is
 * none, ERANGE when buf is too small. busybox's passwd and su call it */
EXPORT int getspnam_r(const char *name, struct spwd *sp, char *buf, size_t size, struct spwd **res)
{
	struct spwd *p;
	size_t n, w;
	*res = NULL;
	if (!name || !sp || !buf)
		return EINVAL;
	p = getspnam(name);
	if (!p)
		return 0;
	n = strlen(p->sp_namp) + 1;
	w = strlen(p->sp_pwdp) + 1;
	if (n + w > size)
		return ERANGE;
	*sp = *p;
	sp->sp_namp = memcpy(buf, p->sp_namp, n);
	sp->sp_pwdp = memcpy(buf + n, p->sp_pwdp, w);
	*res = sp;
	return 0;
}
