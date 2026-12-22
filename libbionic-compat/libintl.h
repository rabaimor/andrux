/* libintl.h: gettext and its kin, musl's, in the compat library,
 * libbionic-compat: each answers in the language setlocale was given, from
 * the catalogs in the folder the program names by bindtextdomain, else with
 * the text it is asked for. */
#ifndef _LIBINTL_H
#define _LIBINTL_H
#include <sys/cdefs.h>

/* GNU's two names by which a program knows that catalogs are read */
#define __USE_GNU_GETTEXT 1
#define __GNU_GETTEXT_SUPPORTED_REVISION(major) ((major) == 0 ? 1 : -1)

__BEGIN_DECLS

char* gettext(const char* __text) __attribute__((__format_arg__(1)));
char* dgettext(const char* __domain, const char* __text) __attribute__((__format_arg__(2)));
char* dcgettext(const char* __domain, const char* __text, int __category) __attribute__((__format_arg__(2)));
char* ngettext(const char* __one, const char* __more, unsigned long __n) __attribute__((__format_arg__(1), __format_arg__(2)));
char* dngettext(const char* __domain, const char* __one, const char* __more, unsigned long __n) __attribute__((__format_arg__(2), __format_arg__(3)));
char* dcngettext(const char* __domain, const char* __one, const char* __more, unsigned long __n, int __category) __attribute__((__format_arg__(2), __format_arg__(3)));
char* textdomain(const char* __domain);
char* bindtextdomain(const char* __domain, const char* __folder);
char* bind_textdomain_codeset(const char* __domain, const char* __codeset);

__END_DECLS

#endif
