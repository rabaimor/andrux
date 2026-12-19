/* shells.c: the getusershell three, which bionic lacks, from shells(5), the
 * system's etc/shells; declared by the sysroot's unistd.h (ndk-patches). */
#include "compat.h"

static FILE *shells;

EXPORT void setusershell(void)
{
	if (shells)
		rewind(shells);
	else
		shells = fopen(SHELLS_FILE, "re");
}

/* the next shell of etc/shells, comments and blank lines passed over; with
 * no such file, none, where glibc has a built-in pair: the system lists its own */
EXPORT char *getusershell(void)
{
	static char line[4096];
	char *p;
	if (!shells)
		setusershell();
	if (!shells)
		return NULL;
	while (line_read(shells, line, sizeof line)) {
		for (p = line; *p == ' ' || *p == '\t'; p++)
			;
		if (*p && *p != '#') {
			char *e = p + strlen(p);
			while (e > p && (e[-1] == ' ' || e[-1] == '\t'))
				*--e = 0;
			return p;
		}
	}
	return NULL;
}

EXPORT void endusershell(void)
{
	if (shells)
		fclose(shells);
	shells = NULL;
}
