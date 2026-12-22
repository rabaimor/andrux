/* grp.c: group lookups, from the system's etc/group first, then bionic's for
 * every name and number the file does not list; how they replace bionic's is
 * pwd.c's opening comment. */
#include "compat.h"

/* Fills gr from one line of etc/group, its strings and member list in buf. */
static int gr_fill(char **fld, struct group *gr, char *buf, size_t size) {
	unsigned long gid;
	if (!number(fld[2], &gid)) return EINVAL;
	size_t n = 1;
	for (const char *p = fld[3]; *p; p++) n += *p == ',';
	/* the member list first, aligned, then the strings */
	uintptr_t base = (uintptr_t)buf, al = (base + sizeof(char *) - 1) & ~(uintptr_t)(sizeof(char *) - 1);
	size_t skip = al - base, need = (n + 1) * sizeof(char *);
	if (skip + need > size) return ERANGE;
	char **mem = (char **)al;
	char *at = buf + skip + need;
	size_t left = size - skip - need;
	memset(gr, 0, sizeof *gr);
	if (!(gr->gr_name = put(fld[0], &at, &left))) return ERANGE;
	if (!(gr->gr_passwd = put(fld[1], &at, &left))) return ERANGE;
	size_t k = 0;
	if (fld[3][0]) {
		char *save = NULL;
		for (char *m = strtok_r(fld[3], ",", &save); m; m = strtok_r(NULL, ",", &save)) {
			if (!(mem[k++] = put(m, &at, &left))) return ERANGE;
		}
	}
	mem[k] = NULL;
	gr->gr_mem = mem;
	gr->gr_gid = (gid_t)gid;
	return 0;
}

static int gr_find(const char *name, gid_t gid, struct group *gr, char *buf, size_t size) {
	FILE *f = fopen(GROUP_FILE, "re");
	if (!f) return ENOENT;
	char line[BUFSZ];
	int r, ret = ENOENT;
	while ((r = readline(f, line, sizeof line))) {
		char *fld[4];
		unsigned long g;
		if (r < 0 || !fields(line, fld, 4) || !number(fld[2], &g)) continue;
		if (name ? strcmp(fld[0], name) != 0 : (gid_t)g != gid) continue;
		ret = gr_fill(fld, gr, buf, size);
		if (ret == EINVAL) { ret = ENOENT; continue; }
		break;
	}
	fclose(f);
	return ret;
}

static __thread struct group gr_one;
static __thread char gr_buf[BUFSZ * 4];

EXPORT struct group *OURS(getgrnam)(const char *name) {
	if (!name) return NULL;
	int r = gr_find(name, 0, &gr_one, gr_buf, sizeof gr_buf);
	if (r == 0) return &gr_one;
	if (r == ERANGE) { errno = ERANGE; return NULL; }
	return REAL(getgrnam)(name);
}

EXPORT struct group *OURS(getgrgid)(gid_t gid) {
	int r = gr_find(NULL, gid, &gr_one, gr_buf, sizeof gr_buf);
	if (r == 0) return &gr_one;
	if (r == ERANGE) { errno = ERANGE; return NULL; }
	return REAL(getgrgid)(gid);
}

EXPORT int OURS(getgrnam_r)(const char *name, struct group *gr, char *buf, size_t size, struct group **res) {
	*res = NULL;
	if (!name) return 0;
	int r = gr_find(name, 0, gr, buf, size);
	if (r == 0) { *res = gr; return 0; }
	if (r == ERANGE) return ERANGE;
	return REAL(getgrnam_r)(name, gr, buf, size, res);
}

EXPORT int OURS(getgrgid_r)(gid_t gid, struct group *gr, char *buf, size_t size, struct group **res) {
	*res = NULL;
	int r = gr_find(NULL, gid, gr, buf, size);
	if (r == 0) { *res = gr; return 0; }
	if (r == ERANGE) return ERANGE;
	return REAL(getgrgid_r)(gid, gr, buf, size, res);
}

static __thread FILE *gr_walk;
static __thread int gr_phase;

static __thread struct given gr_given;

EXPORT void OURS(setgrent)(void) {
	if (gr_walk) fclose(gr_walk);
	gr_walk = NULL;
	gr_phase = 0;
	given_end(&gr_given);
	__typeof__(&setgrent) real = REAL_IF_ANY(setgrent);
	if (real) real();
}

EXPORT void OURS(endgrent)(void) {
	if (gr_walk) fclose(gr_walk);
	gr_walk = NULL;
	gr_phase = 0;
	given_end(&gr_given);
	__typeof__(&endgrent) real = REAL_IF_ANY(endgrent);
	if (real) real();
}

EXPORT struct group *OURS(getgrent)(void) {
	if (gr_phase == 0) {
		gr_walk = fopen(GROUP_FILE, "re");
		gr_phase = 1;
	}
	if (gr_phase == 1) {
		char line[BUFSZ];
		int r;
		while (gr_walk && (r = readline(gr_walk, line, sizeof line))) {
			char *fld[4];
			if (r < 0 || !fields(line, fld, 4)) continue;
			if (gr_fill(fld, &gr_one, gr_buf, sizeof gr_buf)) continue;
			given_add(&gr_given, gr_one.gr_gid);
			return &gr_one;
		}
		if (gr_walk) fclose(gr_walk);
		gr_walk = NULL;
		gr_phase = 2;
	}
	__typeof__(&getgrent) real = REAL_IF_ANY(getgrent);
	struct group *g = NULL;
	while (real && gr_phase == 2 && (g = real()) && given_has(&gr_given, g->gr_gid)) {}
	if (!g) gr_phase = 3; /* an end stays one, where bionic's may begin again */
	return g;
}

/* A user's groups: the one given, then every group of etc/group whose
 * members name the user, each once. Without etc/group, bionic's own. */
EXPORT int OURS(getgrouplist)(const char *user, gid_t group, gid_t *groups, int *ngroups) {
	FILE *f = fopen(GROUP_FILE, "re");
	if (!f) return REAL(getgrouplist)(user, group, groups, ngroups);
	int n = 0, max = *ngroups;
	if (n < max) groups[n] = group;
	n++;
	char line[BUFSZ];
	int r;
	while ((r = readline(f, line, sizeof line))) {
		char *fld[4];
		unsigned long g;
		if (r < 0 || !fields(line, fld, 4) || !number(fld[2], &g)) continue;
		int seen = 0;
		for (int i = 0; i < n && i < max; i++) seen |= groups[i] == (gid_t)g;
		if (seen) continue;
		char *save = NULL;
		for (char *m = strtok_r(fld[3], ",", &save); m; m = strtok_r(NULL, ",", &save)) {
			if (strcmp(m, user) != 0) continue;
			if (n < max) groups[n] = (gid_t)g;
			n++;
			break;
		}
	}
	fclose(f);
	*ngroups = n;
	return n <= max ? n : -1;
}

/* Bionic's own initgroups calls its own getgrouplist, inside one object, so
 * it is replaced whole. */
EXPORT int OURS(initgroups)(const char *user, gid_t group) {
	gid_t groups[MAXGROUPS];
	int n = MAXGROUPS;
	if (OURS(getgrouplist)(user, group, groups, &n) < 0) n = MAXGROUPS;
	return setgroups((size_t)n, groups);
}
