/* complex.c: the complex calls bionic's libm gained at API 26, for API 24
 * and 25: clog, clogf, clogl, cpow, cpowf, cpowl, and the long-double
 * cacosl, casinl, catanl, cacoshl, casinhl, catanhl, ccosl, csinl, ctanl,
 * ccoshl, csinhl, ctanhl, cexpl. Bionic's own libm files give them, FreeBSD's
 * msun and NetBSD's complex code at the bionic commit the recipe pins, each
 * compiled unchanged by the recipe as its own unit with libm's own flags,
 * libm.h beside this file exporting what complex.h declares. complex.h is
 * the NDK's own, its level guards lifted in the builder's toolchain.
 * Termux's libandroid-complex-math carries NetBSD's alone.
 * This file holds only what bionic gives on 32-bit by an alias, long double
 * being double there: the six inverse calls as the double ones libm has had
 * since API 23 (catrig.c's weak references); clogl is s_clog.c's own alias.
 * In the shared library alone: a static program links r30's libm.a. */
#if !defined(BIONIC_COMPAT_STATIC) && !defined(__LP64__)
#include <complex.h>

#define EXPORT __attribute__((visibility("default")))

EXPORT long double complex cacosl(long double complex z) { return cacos(z); }
EXPORT long double complex casinl(long double complex z) { return casin(z); }
EXPORT long double complex catanl(long double complex z) { return catan(z); }
EXPORT long double complex cacoshl(long double complex z) { return cacosh(z); }
EXPORT long double complex casinhl(long double complex z) { return casinh(z); }
EXPORT long double complex catanhl(long double complex z) { return catanh(z); }
#endif
