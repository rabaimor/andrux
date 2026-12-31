/* musl-regex.h: put ahead of musl's matcher of patterns (regcomp.c, regexec.c,
 * regerror.c, tre-mem.c) and its reader of one character (mbtowc.c with
 * internal.c), which the recipe compiles unchanged (-include), each file its
 * own unit. The pattern's struct and its flags are those of bionic's regex.h,
 * which programs are built with: musl's code takes both by name, and its one
 * pointer of its own, __opaque, stands in bionic's re_g.
 * The reader is musl's, for the matcher alone: bionic's refuses every byte
 * past ASCII under LC_ALL=C, where text is bytes, and half a character given
 * to it once spoils the next call. Never installed. */
#ifndef BIONIC_COMPAT_MUSL_REGEX_H
#define BIONIC_COMPAT_MUSL_REGEX_H
#ifndef _GNU_SOURCE
#define _GNU_SOURCE
#endif
#include <libintl.h>
#include <limits.h>
#include <regex.h>
#include <stdlib.h>

/* musl's own attribute word */
#define hidden __attribute__((visibility("hidden")))

/* what musl's regex.h and limits.h name and bionic's do not */
#define __opaque re_g
#define REG_OK 0
#ifndef RE_DUP_MAX
#define RE_DUP_MAX 255
#endif
#ifndef CHARCLASS_NAME_MAX
#define CHARCLASS_NAME_MAX 14
#endif

/* an error's words, in English: no C library here has a catalog of them */
#define LCTRANS_CUR(s) (s)

/* the names the files define for each other */
#define __tre_mem_new_impl __bionic_compat_tre_mem_new_impl
#define __tre_mem_alloc_impl __bionic_compat_tre_mem_alloc_impl
#define __tre_mem_destroy __bionic_compat_tre_mem_destroy
#define __fsmu8 __bionic_compat_fsmu8
#define mbtowc __bionic_compat_mbtowc
hidden int mbtowc(wchar_t *__restrict, const char *__restrict, size_t);
#endif
