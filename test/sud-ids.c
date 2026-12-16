/* sud-ids.c: the kernel rig's stand-in for a setuid program. It prints what the
 * kernel gave it, the line kernel-rig.sh reads:
 *   ids R E S / R E S / G G ...   getresuid, getresgid, getgroups
 *   cwd PATH
 *   mnt mnt:[N]                    its view of the mounts
 *   umask 0022
 *   entry XX XX ...                the first 8 bytes at its own entry point
 *   env NAME=VALUE                 one line each
 * then acts on its words: "read" echoes one line of its input as "read LINE",
 * "wait" says "waiting" and waits for a signal, "exit N" ends with N, "has
 * PATH" says "has PATH yes" or "no"; any other word is passed over, so it
 * also stands in for a shell, started with -l or -c, the words of -c's
 * command taken apart at each space.
 * Built static by the NDK's clang for x86_64-linux-android; the rig builds it. */
#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/auxv.h>
#include <sys/stat.h>
#include <unistd.h>

extern char **environ;

int main(int argc, char **argv)
{
	uid_t r, e, s;
	gid_t gr, ge, gs, g[256];
	char cwd[4096], line[512], mnt[64];
	int n, i;
	mode_t um;
	ssize_t ml;
	if (getresuid(&r, &e, &s) || getresgid(&gr, &ge, &gs)) return 99;
	n = getgroups(256, g);
	printf("ids %u %u %u / %u %u %u /", r, e, s, gr, ge, gs);
	for (i = 0; i < n; i++) printf(" %u", g[i]);
	printf("\ncwd %s\n", getcwd(cwd, sizeof cwd) ? cwd : "?");
	ml = readlink("/proc/self/ns/mnt", mnt, sizeof mnt - 1);
	mnt[ml > 0 ? ml : 0] = 0;
	printf("mnt %s\n", mnt);
	um = umask(0); umask(um);
	printf("umask %04o\nentry", um);
	for (i = 0; i < 8; i++) printf(" %02x", ((unsigned char *)getauxval(AT_ENTRY))[i]);
	printf("\n");
	for (char **p = environ; *p; p++) printf("env %s\n", *p);
	fflush(stdout);
	/* a shell's -c COMMAND: its words, apart at each space */
	if (argc == 3 && !strcmp(argv[1], "-c")) {
		static char *w[64];
		int k = 1;
		w[0] = argv[0];
		char *sv;
		for (char *t = strtok_r(argv[2], " ", &sv); t && k < 63; t = strtok_r(NULL, " ", &sv)) w[k++] = t;
		w[k] = NULL;
		argc = k;
		argv = w;
	}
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
		} else if (!strcmp(argv[i], "has") && i + 1 < argc) {
			printf("has %s %s\n", argv[i + 1], access(argv[i + 1], F_OK) ? "no" : "yes");
			fflush(stdout);
			i++;
		} else if (!strcmp(argv[i], "exit") && i + 1 < argc) {
			return atoi(argv[i + 1]);
		}
	}
	return 0;
}
