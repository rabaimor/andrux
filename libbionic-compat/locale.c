/* locale.c: setlocale and newlocale, as Linux's, by the environment and for
 * one category at a time. Bionic's know two locales, bytes and UTF-8, for
 * every category at once: a program that asked for C's numbers alone lost
 * its UTF-8 text, LC_ALL=C changed nothing, "" meant bytes on Android 7 and
 * UTF-8 on newer ones, and any other language's name was refused.
 * As musl's (src/locale): "" is LC_ALL, else the category's own variable,
 * else LANG, else C.UTF-8; C and POSIX are bytes; every other name is UTF-8
 * and is kept, for a program that asks. Bionic is told of the characters'
 * category alone, the one it acts by, and the reader of translations of
 * each one's name (catalog.c). */
#include "compat.h"
#include "musl-text.h"
#include <locale.h>
#include <pthread.h>

#ifdef BIONIC_COMPAT_STATIC
char *__real_setlocale(int, const char *);
locale_t __real_newlocale(int, const char *, locale_t);
#endif

/* musl's length for a name; the six categories stand ahead of LC_ALL */
#define NAME 24
static const char variable[LC_ALL][12] = {
	[LC_CTYPE] = "LC_CTYPE", [LC_NUMERIC] = "LC_NUMERIC", [LC_TIME] = "LC_TIME",
	[LC_COLLATE] = "LC_COLLATE", [LC_MONETARY] = "LC_MONETARY", [LC_MESSAGES] = "LC_MESSAGES",
};
static char now[LC_ALL][NAME] = { "C.UTF-8", "C.UTF-8", "C.UTF-8", "C.UTF-8", "C.UTF-8", "C.UTF-8" };
static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;

/* the name that WANT stands for in category c */
static const char *meant(int c, const char *want)
{
	const char *v = want;

	if (!*want && !((v = getenv("LC_ALL")) && *v) && !((v = getenv(variable[c])) && *v) &&
			!((v = getenv("LANG")) && *v))
		v = "C.UTF-8";
	return *v == '.' || strchr(v, '/') || strlen(v) >= NAME ? "C.UTF-8" : v;
}

static const char *bionics(const char *name)
{
	return strcmp(name, "C") && strcmp(name, "POSIX") ? "C.UTF-8" : "C";
}

EXPORT char *OURS(setlocale)(int category, const char *want)
{
	static char all[LC_ALL * NAME];
	char *answer = all;
	int same = 1;

	/* 12: bionic's last, LC_IDENTIFICATION, of the six of glibc's own past
	 * LC_ALL; nothing here acts by them, and the packages' locale.h names
	 * none of them */
	if (category < 0 || category > 12) {
		errno = EINVAL;
		return 0;
	}
	if (category > LC_ALL)
		return "C";
	pthread_mutex_lock(&lock);
	if (want) {
		if (category != LC_ALL)
			strlcpy(now[category], meant(category, want), NAME);
		else for (int c = 0; c < LC_ALL; c++) {
			/* one name for all, or the six this call answered before */
			char one[NAME] = "C.UTF-8";
			size_t n = strcspn(want, ";");

			if (n < NAME) {
				memcpy(one, want, n);
				one[n] = 0;
			}
			strlcpy(now[c], meant(c, one), NAME);
			if (want[n])
				want += n + 1;
		}
		for (int c = 0; c < LC_ALL; c++)
			__bionic_compat_language(c, now[c]);
		REAL(setlocale)(LC_CTYPE, bionics(now[LC_CTYPE]));
	}
	if (category != LC_ALL) {
		answer = now[category];
	} else {
		*all = 0;
		for (int c = 0; c < LC_ALL; c++) {
			same &= !strcmp(now[c], now[0]);
			strlcat(all, c ? ";" : "", sizeof all);
			strlcat(all, now[c], sizeof all);
		}
		if (same)
			answer = now[0];
	}
	pthread_mutex_unlock(&lock);
	return answer;
}

EXPORT locale_t OURS(newlocale)(int mask, const char *want, locale_t base)
{
	const char *name = want;

	if (want && (mask & LC_CTYPE_MASK)) {
		name = bionics(meant(LC_CTYPE, want));
	} else if (want && base) {
		/* the characters stay those of base */
		locale_t before = uselocale(base);
		name = MB_CUR_MAX > 1 ? "C.UTF-8" : "C";
		uselocale(before);
	} else if (want) {
		name = bionics(meant(LC_CTYPE, ""));
	}
	return REAL(newlocale)(mask, name, base);
}
