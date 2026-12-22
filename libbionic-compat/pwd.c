/* pwd.c, with grp.c: user and group lookups for programs built against bionic,
 * answered from andrux's own etc/passwd and etc/group first, and handed to
 * bionic's own for every name and number those files do not list.
 *
 * Bionic knows Android's own ids alone, never a passwd file of the system's
 * owner, so a stock program would give andrux's users the home / and no
 * groups. This library closes that gap without a patch to any program:
 *
 *   static programs   link libbionic-compat.a with the linker's --wrap for each
 *                     name below (wrap.flags): each call reaches __wrap_NAME
 *                     here, and bionic's own stays reachable as __real_NAME,
 *                     since bionic keeps all of them in one object, grp_pwd.o,
 *                     which no second definition could stand beside.
 *   dynamic programs  link libbionic-compat.so ahead of libc.so, and the
 *                     library is marked global: the loader finds NAME here
 *                     first, and bionic's own is found in libc.so by name
 *                     (lines.c).
 *
 * A shell field is handed over as the file has it, an empty one empty, as
 * glibc does: an empty shell means /bin/sh to every program that starts one,
 * Android's /system/bin/sh through its /bin link.
 *
 * Every Android user the file does not list, apps included, is Linux's
 * system account until taken (decided 2026-12-16): bionic's name and
 * numbers, written nowhere, the system's nologin as its shell and a locked
 * password, "x" here and "!" in the shadow file's answer, as stock useradd
 * writes a new account; root alone, uid 0, keeps bionic's home and shell, so
 * root has a shell even before the system's files exist, its password field
 * "x" as every answer's, never bionic's empty one, which means no password. Taking one is stock: a
 * line of its own by useradd -u, then chsh and passwd, and from then on the
 * file answers it. Apps' users, every name and number bionic computes by its
 * rule from AID_APP_START up (apps, their cache and shared groups, isolated
 * processes, other Android users), also get home <root>/home/<name>, the
 * working home every Android user gets at its first entry (decided
 * 2026-11-27; the door makes the folder), where bionic hands back /data.
 *
 * Its paths are compiled in from the system's layout file,
 * BIONIC_COMPAT_SYSCONFDIR, BIONIC_COMPAT_HOMEDIR and BIONIC_COMPAT_NOLOGIN,
 * as every path of a Linux package is: a system with another layout builds it
 * again. */
#include "compat.h"

#ifndef BIONIC_COMPAT_HOMEDIR
#error "BIONIC_COMPAT_HOMEDIR, the system's home from its layout file, is not given"
#endif
#ifndef BIONIC_COMPAT_NOLOGIN
#error "BIONIC_COMPAT_NOLOGIN, the system's nologin from its layout file, is not given"
#endif

/* --------------------------------------------------------------- users */

/* Fills pw from one line of etc/passwd, its strings in buf; 0, or ERANGE. */
static int pw_fill(char **fld, struct passwd *pw, char *buf, size_t size) {
	unsigned long uid, gid;
	if (!number(fld[2], &uid) || !number(fld[3], &gid)) return EINVAL;
	char *at = buf;
	size_t left = size;
	memset(pw, 0, sizeof *pw);
	if (!(pw->pw_name = put(fld[0], &at, &left))) return ERANGE;
	if (!(pw->pw_passwd = put(fld[1], &at, &left))) return ERANGE;
#ifdef __LP64__
	if (!(pw->pw_gecos = put(fld[4], &at, &left))) return ERANGE;
#endif
	if (!(pw->pw_dir = put(fld[5], &at, &left))) return ERANGE;
	if (!(pw->pw_shell = put(fld[6], &at, &left))) return ERANGE;
	pw->pw_uid = (uid_t)uid;
	pw->pw_gid = (gid_t)gid;
	return 0;
}

/* An answer of bionic's, src, made the system's entry in pw and buf: bionic's
 * name, gecos and numbers and the password field "x", never bionic's empty one,
 * which would mean no password at all; for every user but root, an untaken
 * system account, the system's nologin, and for an app's user a home under the
 * system's home; root keeps bionic's home and shell. 0, or ERANGE. src may live
 * in a buffer of bionic's own, never in buf. */
static int pw_app(const struct passwd *src, struct passwd *pw, char *buf, size_t size) {
	char home[BUFSZ];
	int app = src->pw_uid >= APP_START, untaken = src->pw_uid != 0;
	if (app && snprintf(home, sizeof home, "%s/%s", BIONIC_COMPAT_HOMEDIR, src->pw_name) >= (int)sizeof home)
		return ERANGE;
	char *at = buf;
	size_t left = size;
	struct passwd out;
	memset(&out, 0, sizeof out);
	if (!(out.pw_name = put(src->pw_name, &at, &left))) return ERANGE;
	if (!(out.pw_passwd = put("x", &at, &left))) return ERANGE;
#ifdef __LP64__
	if (!(out.pw_gecos = put(src->pw_gecos ? src->pw_gecos : "", &at, &left))) return ERANGE;
#endif
	if (!(out.pw_dir = put(app ? home : (src->pw_dir ? src->pw_dir : ""), &at, &left))) return ERANGE;
	if (!(out.pw_shell = put(untaken ? BIONIC_COMPAT_NOLOGIN : (src->pw_shell ? src->pw_shell : ""), &at, &left))) return ERANGE;
	out.pw_uid = src->pw_uid;
	out.pw_gid = src->pw_gid;
	*pw = out;
	return 0;
}

/* bionic's non-_r answer p, made the app's own entry in the thread's buffer */
static struct passwd *pw_app_one(struct passwd *p);

/* bionic's _r answer into a buffer of our own, then the caller's made from it */
static int pw_app_r(int r, struct passwd *tmp, struct passwd *pw, char *buf, size_t size, struct passwd **res) {
	if (r != 0 || !*res) { *res = NULL; return r; }
	int e = pw_app(tmp, pw, buf, size);
	if (e) { *res = NULL; return e; }
	*res = pw;
	return 0;
}

/* The line of name, or of uid when name is NULL: 0 found, ENOENT when the
 * file lists it not or is not there, ERANGE when buf is too small. */
static int pw_find(const char *name, uid_t uid, struct passwd *pw, char *buf, size_t size) {
	FILE *f = fopen(PASSWD_FILE, "re");
	if (!f) return ENOENT;
	char line[BUFSZ];
	int r, ret = ENOENT;
	while ((r = readline(f, line, sizeof line))) {
		char *fld[7];
		unsigned long u;
		if (r < 0 || !fields(line, fld, 7) || !number(fld[2], &u)) continue;
		if (name ? strcmp(fld[0], name) != 0 : (uid_t)u != uid) continue;
		ret = pw_fill(fld, pw, buf, size);
		if (ret == EINVAL) { ret = ENOENT; continue; }
		break;
	}
	fclose(f);
	return ret;
}
/* For shadow.c's getspnam: 1 when name is an untaken system account,
 * a user of bionic's but root that the file does not list, else 0. Hidden: no
 * program sees it. */
__attribute__((visibility("hidden"))) int __bionic_compat_untaken(const char *name) {
	struct passwd pw, *res = NULL;
	char buf[BUFSZ];
	if (!name || pw_find(name, 0, &pw, buf, sizeof buf) != ENOENT) return 0;
	return REAL(getpwnam_r)(name, &pw, buf, sizeof buf, &res) == 0 && res && res->pw_uid != 0;
}

static __thread struct passwd pw_one;
static __thread char pw_buf[BUFSZ];

static struct passwd *pw_app_one(struct passwd *p) {
	if (!p) return NULL;
	if (pw_app(p, &pw_one, pw_buf, sizeof pw_buf)) { errno = ERANGE; return NULL; }
	return &pw_one;
}

EXPORT struct passwd *OURS(getpwnam)(const char *name) {
	if (!name) return NULL;
	int r = pw_find(name, 0, &pw_one, pw_buf, sizeof pw_buf);
	if (r == 0) return &pw_one;
	if (r == ERANGE) { errno = ERANGE; return NULL; }
	return pw_app_one(REAL(getpwnam)(name));
}

EXPORT struct passwd *OURS(getpwuid)(uid_t uid) {
	int r = pw_find(NULL, uid, &pw_one, pw_buf, sizeof pw_buf);
	if (r == 0) return &pw_one;
	if (r == ERANGE) { errno = ERANGE; return NULL; }
	return pw_app_one(REAL(getpwuid)(uid));
}

EXPORT int OURS(getpwnam_r)(const char *name, struct passwd *pw, char *buf, size_t size, struct passwd **res) {
	*res = NULL;
	if (!name) return 0;
	int r = pw_find(name, 0, pw, buf, size);
	if (r == 0) { *res = pw; return 0; }
	if (r == ERANGE) return ERANGE;
	struct passwd tmp;
	char tbuf[BUFSZ];
	return pw_app_r(REAL(getpwnam_r)(name, &tmp, tbuf, sizeof tbuf, res), &tmp, pw, buf, size, res);
}

EXPORT int OURS(getpwuid_r)(uid_t uid, struct passwd *pw, char *buf, size_t size, struct passwd **res) {
	*res = NULL;
	int r = pw_find(NULL, uid, pw, buf, size);
	if (r == 0) { *res = pw; return 0; }
	if (r == ERANGE) return ERANGE;
	struct passwd tmp;
	char tbuf[BUFSZ];
	return pw_app_r(REAL(getpwuid_r)(uid, &tmp, tbuf, sizeof tbuf, res), &tmp, pw, buf, size, res);
}

/* The walk: the file's users first, then bionic's own, each number once. */
static __thread FILE *pw_walk;
static __thread int pw_phase;

static __thread struct given pw_given;

EXPORT void OURS(setpwent)(void) {
	if (pw_walk) fclose(pw_walk);
	pw_walk = NULL;
	pw_phase = 0;
	given_end(&pw_given);
	__typeof__(&setpwent) real = REAL_IF_ANY(setpwent);
	if (real) real();
}

EXPORT void OURS(endpwent)(void) {
	if (pw_walk) fclose(pw_walk);
	pw_walk = NULL;
	pw_phase = 0;
	given_end(&pw_given);
	__typeof__(&endpwent) real = REAL_IF_ANY(endpwent);
	if (real) real();
}

EXPORT struct passwd *OURS(getpwent)(void) {
	if (pw_phase == 0) {
		pw_walk = fopen(PASSWD_FILE, "re");
		pw_phase = 1;
	}
	if (pw_phase == 1) {
		char line[BUFSZ];
		int r;
		while (pw_walk && (r = readline(pw_walk, line, sizeof line))) {
			char *fld[7];
			if (r < 0 || !fields(line, fld, 7)) continue;
			if (pw_fill(fld, &pw_one, pw_buf, sizeof pw_buf)) continue;
			given_add(&pw_given, pw_one.pw_uid);
			return &pw_one;
		}
		if (pw_walk) fclose(pw_walk);
		pw_walk = NULL;
		pw_phase = 2;
	}
	__typeof__(&getpwent) real = REAL_IF_ANY(getpwent);
	struct passwd *p = NULL;
	while (real && pw_phase == 2 && (p = real()) && given_has(&pw_given, p->pw_uid)) {}
	if (!p) pw_phase = 3; /* an end stays one, where bionic's may begin again */
	return pw_app_one(p);
}
/* Bionic's getlogin names the caller's uid by its own lookup, inside the
 * same object; these name it by andrux's. */
static __thread char login_name[256];

EXPORT char *OURS(getlogin)(void) {
	struct passwd *p = OURS(getpwuid)(getuid());
	if (!p) return NULL;
	snprintf(login_name, sizeof login_name, "%s", p->pw_name);
	return login_name;
}

EXPORT int OURS(getlogin_r)(char *buf, size_t size) {
	struct passwd *p = OURS(getpwuid)(getuid());
	if (!p) return errno ? errno : ENOENT;
	if (strlen(p->pw_name) + 1 > size) return ERANGE;
	memcpy(buf, p->pw_name, strlen(p->pw_name) + 1);
	return 0;
}
