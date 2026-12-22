/* stubs.c: calls that answer nothing, as musl's do: the walks of files of
 * hosts and networks, the file of network cards' addresses, and the records
 * of logins, which this system keeps none of. utmpx.h names its calls by
 * bionic's utmp ones; these are for a program that looks for the symbol. */
#include "compat.h"
#include <netinet/ether.h>

struct utmp;
struct utmpx;

EXPORT int ether_line(const char *line, struct ether_addr *a, char *name) { (void)line, (void)a, (void)name; return -1; }
EXPORT int ether_ntohost(char *name, const struct ether_addr *a) { (void)name, (void)a; return -1; }
EXPORT int ether_hostton(const char *name, struct ether_addr *a) { (void)name, (void)a; return -1; }

EXPORT void setutxent(void) {}
EXPORT void endutxent(void) {}
EXPORT struct utmpx *getutxent(void) { return 0; }
EXPORT struct utmpx *getutxid(const struct utmpx *u) { (void)u; return 0; }
EXPORT struct utmpx *getutxline(const struct utmpx *u) { (void)u; return 0; }
EXPORT struct utmpx *pututxline(const struct utmpx *u) { (void)u; return 0; }
EXPORT void updwtmpx(const char *file, const struct utmpx *u) { (void)file, (void)u; }
EXPORT struct utmp *getutid(const struct utmp *u) { (void)u; return 0; }
EXPORT struct utmp *getutline(const struct utmp *u) { (void)u; return 0; }
EXPORT void updwtmp(const char *file, const struct utmp *u) { (void)file, (void)u; }
EXPORT int utmpxname(const char *file)
{
	(void)file;
	errno = ENOTSUP;
	return -1;
}

#ifndef BIONIC_COMPAT_STATIC
#include <netdb.h>

EXPORT void sethostent(int open) { (void)open; }
EXPORT void endhostent(void) {}
EXPORT void setnetent(int open) { (void)open; }
EXPORT void endnetent(void) {}
EXPORT struct netent *getnetent(void) { return 0; }
#endif
