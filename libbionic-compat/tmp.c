/* tmp.c: tmpfile, tmpnam and tempnam in the system's own tmp, the path from
 * the layout, where bionic's go to /data/local/tmp. As musl has them
 * (src/stdio), the environment never asked. */
#include "compat.h"
#include <limits.h>
#include <sys/stat.h>

EXPORT FILE *tmpfile(void)
{
	char name[] = BIONIC_COMPAT_TMPDIR "/tmpfile_XXXXXX";
	int fd = mkstemp(name), e;
	FILE *f;

	if (fd < 0)
		return 0;
	unlink(name);
	if ((f = fdopen(fd, "w+")))
		return f;
	e = errno;
	close(fd);
	errno = e;
	return 0;
}

EXPORT FILE *tmpfile64(void)
{
	return tmpfile();
}

/* the six letters a name ends in: ones no file has, in a hundred tries */
static int unused(char *name)
{
	char *x = name + strlen(name) - 6;
	struct stat st;

	for (int n = 0; n < 100; n++) {
		uint32_t r = arc4random();
		for (int i = 0; i < 6; i++, r >>= 5)
			x[i] = 'A' + (r & 15) + (r & 16) * 2;
		if (lstat(name, &st) && errno == ENOENT)
			return 1;
	}
	return 0;
}

EXPORT char *tmpnam(char *buf)
{
	static char own[L_tmpnam];
	char name[] = BIONIC_COMPAT_TMPDIR "/tmpnam_XXXXXX";

	return unused(name) ? strcpy(buf ? buf : own, name) : 0;
}

EXPORT char *tempnam(const char *dir, const char *prefix)
{
	char name[PATH_MAX];

	if (snprintf(name, sizeof name, "%s/%s_XXXXXX", dir ? dir : BIONIC_COMPAT_TMPDIR,
			prefix ? prefix : "temp") >= (int)sizeof name) {
		errno = ENAMETOOLONG;
		return 0;
	}
	return unused(name) ? strdup(name) : 0;
}
