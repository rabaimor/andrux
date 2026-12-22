/* glob.c: glob and globfree, bionic's from API 28, for the levels below it.
 * Bionic's own implementation, FreeBSD's glob.c at the bionic commit the
 * recipe pins, compiled here unchanged, as bionic builds its FreeBSD code:
 * the three lines of its freebsd-compat.h below, an empty collate.h beside
 * it. glob.h is the NDK's own, its API 28 guard lifted in the builder's
 * toolchain, as the seed's ndk-patches lift stdlib.h's; Termux's
 * libandroid-glob carries an older FreeBSD glob and a header of its own,
 * where this one is what a phone with API 28 or newer runs, so a program
 * globs the same on every level.
 * A ~user is looked up by getpwnam, this library's own, so it answers from
 * the system's etc/passwd as every other lookup does.
 * In the shared library alone: a static program links r30's libc.a, which
 * has both. reallocarray, bionic's from API 29, is a hidden helper here. */
#ifndef BIONIC_COMPAT_STATIC
#define _BSD_SOURCE
#include <errno.h>
#include <glob.h>
#include <stdint.h>
#include <stdlib.h>
#include <unistd.h>

#define REPLACE_GETOPT
#define issetugid() 0
#define __compiler_membar() __asm __volatile(" " : : : "memory")

/* OpenBSD's, which bionic's own is: n times size, refused on overflow */
static void *compat_reallocarray(void *p, size_t n, size_t size)
{
	if (size && n > SIZE_MAX / size) {
		errno = ENOMEM;
		return 0;
	}
	return realloc(p, n * size);
}
#define reallocarray compat_reallocarray

/* the two the library gives; everything else in bionic's file is static */
__attribute__((visibility("default"))) int glob(const char *, int,
	int (*)(const char *, int), glob_t *);
__attribute__((visibility("default"))) void globfree(glob_t *);

#include "bionic/glob.c"
#endif
