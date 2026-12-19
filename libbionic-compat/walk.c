/* walk.c: glibc's walks of a passwd or group file of the caller's, which
 * bionic lacks: fgetpwent, fgetgrent, putpwent and putgrent, from passwd(5)
 * and group(5), tested against glibc's own on the same files (2026-12-15);
 * declared by the sysroot's pwd.h and grp.h (ndk-patches). */
#include "compat.h"

EXPORT struct passwd *fgetpwent(FILE *f)
{
	static struct passwd pw;
	static char buf[4096];
	char *fld[7];
	unsigned long uid, gid;
	for (;;) {
		if (!line_read(f, buf, sizeof buf))
			return NULL;
		if (!*buf || *buf == '#')
			continue;
		if (split(buf, fld, 7) != 7 || strnum(fld[2], &uid) || strnum(fld[3], &gid)) {
			errno = EINVAL;
			continue;
		}
		pw.pw_name = fld[0];
		pw.pw_passwd = fld[1];
		pw.pw_uid = uid;
		pw.pw_gid = gid;
		pw.pw_gecos = fld[4];
		pw.pw_dir = fld[5];
		pw.pw_shell = fld[6];
		return &pw;
	}
}

EXPORT struct group *fgetgrent(FILE *f)
{
	static struct group gr;
	static char buf[8192];
	static char *mem[512];
	char *fld[4], *p;
	unsigned long gid;
	int n;
	for (;;) {
		if (!line_read(f, buf, sizeof buf))
			return NULL;
		if (!*buf || *buf == '#')
			continue;
		if (split(buf, fld, 4) != 4 || strnum(fld[2], &gid)) {
			errno = EINVAL;
			continue;
		}
		n = 0;
		for (p = fld[3]; *p && n < (int)(sizeof mem / sizeof *mem) - 1;) {
			mem[n++] = p;
			if ((p = strchr(p, ',')))
				*p++ = 0;
			else
				break;
		}
		mem[n] = NULL;
		gr.gr_name = fld[0];
		gr.gr_passwd = fld[1];
		gr.gr_gid = gid;
		gr.gr_mem = mem;
		return &gr;
	}
}

EXPORT int putpwent(const struct passwd *pw, FILE *f)
{
	if (!pw || !f || !pw->pw_name || !pw->pw_passwd || !pw->pw_dir || !pw->pw_shell) {
		errno = EINVAL;
		return -1;
	}
	return fprintf(f, "%s:%s:%u:%u:%s:%s:%s\n", pw->pw_name, pw->pw_passwd,
		(unsigned)pw->pw_uid, (unsigned)pw->pw_gid, pw->pw_gecos ? pw->pw_gecos : "",
		pw->pw_dir, pw->pw_shell) < 0 ? -1 : 0;
}

EXPORT int putgrent(const struct group *gr, FILE *f)
{
	char **m;
	if (!gr || !f || !gr->gr_name || !gr->gr_passwd) {
		errno = EINVAL;
		return -1;
	}
	if (fprintf(f, "%s:%s:%u:", gr->gr_name, gr->gr_passwd, (unsigned)gr->gr_gid) < 0)
		return -1;
	for (m = gr->gr_mem; m && *m; m++)
		if (fprintf(f, "%s%s", m == gr->gr_mem ? "" : ",", *m) < 0)
			return -1;
	return fputc('\n', f) == EOF ? -1 : 0;
}
