/* sud-ids.c: the sud rig's stand-in for a setuid program. It prints what the
 * kernel gave it, the line sud-rig.sh reads:
 *   ids R E S / R E S / G G ...   getresuid, getresgid, getgroups
 *   cwd PATH
 *   env NAME=VALUE                 one line each
 * then acts on its words: "read" echoes one line of its input as "read LINE",
 * "wait" says "waiting" and waits for a signal, "exit N" ends with N.
 * Built static by the NDK's clang for x86_64-linux-android; the rig builds it. */
#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

extern char **environ;

int main(int argc, char **argv)
{
	uid_t r, e, s;
	gid_t gr, ge, gs, g[256];
	char cwd[4096], line[512];
	int n, i;
	if (getresuid(&r, &e, &s) || getresgid(&gr, &ge, &gs)) return 99;
	n = getgroups(256, g);
	printf("ids %u %u %u / %u %u %u /", r, e, s, gr, ge, gs);
	for (i = 0; i < n; i++) printf(" %u", g[i]);
	printf("\ncwd %s\n", getcwd(cwd, sizeof cwd) ? cwd : "?");
	for (char **p = environ; *p; p++) printf("env %s\n", *p);
	fflush(stdout);
	for (i = 1; i < argc; i++) {
		if (!strcmp(argv[i], "read")) {
			if (!fgets(line, sizeof line, stdin)) line[0] = 0;
			line[strcspn(line, "\n")] = 0;
			printf("read %s\n", line);
			fflush(stdout);
		} else if (!strcmp(argv[i], "wait")) {
			printf("waiting\n");
			fflush(stdout);
			pause();
		} else if (!strcmp(argv[i], "exit") && i + 1 < argc) {
			return atoi(argv[i + 1]);
		}
	}
	return 0;
}
