/* compat.h: what the library's own files share, never installed: the system's
 * files from the layout, the sizes, how a function of ours replaces bionic's
 * (OURS) and reaches bionic's own (REAL), and the line readers of lines.c.
 * Every helper is hidden and named __bionic_compat_*, so neither a program
 * linking the static archive nor the shared library's users ever see one;
 * the short names below are this source's alone. */
#ifndef BIONIC_COMPAT_H
#define BIONIC_COMPAT_H
#define _GNU_SOURCE
#include <errno.h>
#include <grp.h>
#include <pwd.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#ifndef BIONIC_COMPAT_SYSCONFDIR
#error "BIONIC_COMPAT_SYSCONFDIR, the system's etc from its layout file, is not given"
#endif
#define PASSWD_FILE BIONIC_COMPAT_SYSCONFDIR "/passwd"
#define GROUP_FILE BIONIC_COMPAT_SYSCONFDIR "/group"
#define SHADOW_FILE BIONIC_COMPAT_SYSCONFDIR "/shadow"
#define SHELLS_FILE BIONIC_COMPAT_SYSCONFDIR "/shells"
#define LOCK_FILE BIONIC_COMPAT_SYSCONFDIR "/.pwd.lock"
/* bionic's first number it computes by rule rather than names in its table:
 * AOSP's AID_APP_START; every answer of bionic's from here up is an app's */
#define APP_START 10000

/* the size of the buffers behind the non-_r calls, and the longest line read */
#define BUFSZ 4096
#define MAXGROUPS 1024

#define HIDDEN __attribute__((visibility("hidden")))

#ifdef BIONIC_COMPAT_STATIC
#define OURS(f) __wrap_##f
#define REAL(f) __real_##f
#define REAL_IF_ANY(f) __real_##f
struct passwd *__real_getpwnam(const char *);
struct passwd *__real_getpwuid(uid_t);
int __real_getpwnam_r(const char *, struct passwd *, char *, size_t, struct passwd **);
int __real_getpwuid_r(uid_t, struct passwd *, char *, size_t, struct passwd **);
struct group *__real_getgrnam(const char *);
struct group *__real_getgrgid(gid_t);
int __real_getgrnam_r(const char *, struct group *, char *, size_t, struct group **);
int __real_getgrgid_r(gid_t, struct group *, char *, size_t, struct group **);
int __real_getgrouplist(const char *, gid_t, gid_t *, int *);
struct passwd *__real_getpwent(void);
void __real_setpwent(void);
void __real_endpwent(void);
struct group *__real_getgrent(void);
void __real_setgrent(void);
void __real_endgrent(void);
#define EXPORT
#else
#include <dlfcn.h>
#define OURS(f) f
#define REAL(f) ((__typeof__(&f))__bionic_compat_real(#f))
/* the same where a phone may have none: walking the users and the groups
 * came with Android 8 */
#define REAL_IF_ANY(f) ((__typeof__(&f))__bionic_compat_libc(#f))
#define EXPORT __attribute__((visibility("default")))
/* lines.c: bionic's own NAME, or null where this phone's bionic has none;
 * the second for a NAME every level has */
HIDDEN void *__bionic_compat_libc(const char *name);
HIDDEN void *__bionic_compat_real(const char *name);
#endif

/* lines.c: the lookups' readers, see there */
#define number __bionic_compat_number
#define fields __bionic_compat_fields
#define readline __bionic_compat_readline
#define put __bionic_compat_put
HIDDEN int number(const char *s, unsigned long *out);
HIDDEN int fields(char *line, char **fld, int want);
HIDDEN int readline(FILE *f, char *buf, size_t size);

/* the ids a walk has given out of the system's own file, so that the walk of
 * Android's after it, tens of thousands of app ids, asks the file nothing */
struct given { unsigned *id; size_t n, room; };
#define given_add __bionic_compat_given_add
#define given_has __bionic_compat_given_has
#define given_end __bionic_compat_given_end
HIDDEN void given_add(struct given *g, unsigned id);
HIDDEN int given_has(const struct given *g, unsigned id);
HIDDEN void given_end(struct given *g);
HIDDEN char *put(const char *s, char **at, size_t *left);

/* lines.c: the file walks' readers, glibc's leniency, see there */
#define line_read __bionic_compat_line_read
#define split __bionic_compat_split
#define strnum __bionic_compat_strnum
HIDDEN char *line_read(FILE *f, char *buf, size_t size);
HIDDEN int split(char *line, char **field, int max);
HIDDEN int strnum(const char *s, unsigned long *out);

/* pwd.c: 1 when name is an untaken system account, see there */
HIDDEN int __bionic_compat_untaken(const char *name);
#endif
