/* musl-text.h: put ahead of musl's reader of translations (dcngettext.c and
 * what it uses), which the recipe compiles unchanged (-include), each file its
 * own unit. What they take from musl's insides is given here: its locks, and
 * the language each category has, which setlocale keeps in catalog.c. The
 * calls of libintl.h stand under their own names; every other name the files
 * define is made this library's own. Never installed. */
#ifndef BIONIC_COMPAT_MUSL_TEXT_H
#define BIONIC_COMPAT_MUSL_TEXT_H
#ifndef _GNU_SOURCE
#define _GNU_SOURCE
#endif
#include <fcntl.h>
#include <libintl.h>
#include <limits.h>
#include <locale.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>

/* musl's own attribute and alias words */
#define hidden __attribute__((visibility("hidden")))
#define weak_alias(old, new) extern __typeof(old) new __attribute__((__weak__, __alias__(#old)))

/* the names the files define for each other */
#define __map_file __bionic_compat_map_file
#define __mo_lookup __bionic_compat_mo_lookup
#define __pleval __bionic_compat_pleval
#define __gettextdomain __bionic_compat_gettextdomain
#define __gettext_lockptr __bionic_compat_gettext_lockptr
hidden const unsigned char *__map_file(const char *, size_t *);
hidden const char *__mo_lookup(const void *, size_t, const char *);
hidden char *__gettextdomain(void);
extern hidden volatile int *const __gettext_lockptr;

/* a language by its name, one of each for good, since the reader keeps a
 * catalog by its address; none where the text is wanted as it is written */
struct __locale_map {
	struct __locale_map *next;
	char name[24];
};
struct __locale_struct {
	const struct __locale_map *volatile cat[LC_ALL];
};
extern hidden struct __locale_struct __bionic_compat_languages;
#define CURRENT_LOCALE (&__bionic_compat_languages)
hidden void __bionic_compat_language(int category, const char *name);

/* its lock and its atomic words */
static pthread_mutex_t __bionic_compat_text_lock __attribute__((__unused__)) = PTHREAD_MUTEX_INITIALIZER;
#define LOCK(l) pthread_mutex_lock(&__bionic_compat_text_lock)
#define UNLOCK(l) pthread_mutex_unlock(&__bionic_compat_text_lock)
#define a_cas_p(at, old, new) __sync_val_compare_and_swap(at, old, new)
#define a_store(at, value) __atomic_store_n(at, value, __ATOMIC_SEQ_CST)

/* its inner names of calls bionic has */
#define __libc_malloc malloc
#define __libc_calloc calloc
#define __mmap mmap
#define __munmap munmap
#define __fstat fstat
#define sys_open open
#define __syscall(n, fd) close(fd)
#endif
