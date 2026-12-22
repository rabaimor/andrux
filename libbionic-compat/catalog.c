/* catalog.c: the language a program is to speak, one a category, kept for
 * musl's reader of translations (dcngettext.c, behind musl-text.h). As in
 * musl: setlocale alone sets it, so a program that never calls it speaks as
 * it is written, and so does one asked for C, POSIX or C.UTF-8. A locale of
 * one thread (uselocale) does not change it, where musl's does: bionic's
 * locale_t has no room for a name. */
#include "compat.h"
#include "musl-text.h"

struct __locale_struct __bionic_compat_languages;

/* called by setlocale under its lock */
void __bionic_compat_language(int category, const char *name)
{
	static struct __locale_map *known;
	struct __locale_map *p = 0;

	if (strcmp(name, "C") && strcmp(name, "POSIX") && strcmp(name, "C.UTF-8")) {
		for (p = known; p && strcmp(p->name, name); p = p->next)
			;
		if (!p && (p = malloc(sizeof *p))) {
			strlcpy(p->name, name, sizeof p->name);
			p->next = known;
			known = p;
		}
	}
	__atomic_store_n(&__bionic_compat_languages.cat[category], p, __ATOMIC_RELEASE);
}
