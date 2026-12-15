/* ask NAME|NUMBER...: getpwnam or getpwuid, then getgrnam or getgrgid, for each. */
#include <grp.h>
#include <pwd.h>
#include <stdio.h>
#include <stdlib.h>
#include <ctype.h>
int main(int argc, char **argv) {
	for (int i = 1; i < argc; i++) {
		const char *a = argv[i];
		struct passwd *p; struct group *g;
		if (isdigit((unsigned char)a[0])) { unsigned long n = strtoul(a, NULL, 10); p = getpwuid(n); g = getgrgid(n); }
		else { p = getpwnam(a); g = getgrnam(a); }
		printf("%-14s pw %s", a, p ? "" : "none");
		if (p) printf("%s %u %u %s %s", p->pw_name, p->pw_uid, p->pw_gid, p->pw_dir, p->pw_shell);
		printf(" | gr %s", g ? "" : "none");
		if (g) printf("%s %u", g->gr_name, g->gr_gid);
		printf("\n");
	}
	return 0;
}
