/* signal.c: glibc's three calls on whole sets of signals, by the size
 * bionic's set has on each machine, and bsd_signal, which is signal. */
#include "compat.h"
#include <signal.h>

#define WORDS (sizeof(sigset_t) / sizeof(long))

EXPORT int sigandset(sigset_t *to, const sigset_t *a, const sigset_t *b)
{
	for (size_t i = 0; i < WORDS; i++)
		((long *)to)[i] = ((const long *)a)[i] & ((const long *)b)[i];
	return 0;
}

EXPORT int sigorset(sigset_t *to, const sigset_t *a, const sigset_t *b)
{
	for (size_t i = 0; i < WORDS; i++)
		((long *)to)[i] = ((const long *)a)[i] | ((const long *)b)[i];
	return 0;
}

EXPORT int sigisemptyset(const sigset_t *set)
{
	for (size_t i = 0; i < WORDS; i++)
		if (((const long *)set)[i])
			return 0;
	return 1;
}

EXPORT sighandler_t bsd_signal(int sig, sighandler_t handler)
{
	return signal(sig, handler);
}
