/* lock.c: lckpwdf and ulckpwdf, glibc's lock of the password files, which
 * bionic lacks; declared by the library's shadow.h. */
#include <fcntl.h>
#include "compat.h"
#include "shadow.h"

/* the lock of the password files, glibc's: a write lock on etc/.pwd.lock,
 * waited for 15 seconds */
static int lockfd = -1;

EXPORT int lckpwdf(void)
{
	struct flock fl = { .l_type = F_WRLCK, .l_whence = SEEK_SET };
	int i;
	if (lockfd != -1)
		return -1;
	lockfd = open(LOCK_FILE, O_WRONLY | O_CREAT | O_CLOEXEC, 0600);
	if (lockfd < 0)
		return -1;
	for (i = 0; i < 15; i++) {
		if (!fcntl(lockfd, F_SETLK, &fl))
			return 0;
		if (errno != EAGAIN && errno != EACCES && errno != EINTR)
			break;
		sleep(1);
	}
	close(lockfd);
	lockfd = -1;
	return -1;
}

EXPORT int ulckpwdf(void)
{
	if (lockfd == -1)
		return -1;
	close(lockfd);
	lockfd = -1;
	return 0;
}
