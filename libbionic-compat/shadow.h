/* shadow.h: the shadow password file's structure and functions, shadow(5)
 * and getspnam(3), as glibc's; bionic has none, the compat library supplies
 * them (bionic-shadow.c). SHADOW, the file itself, is the system's, from its
 * layout, written in when the library is installed. */
#ifndef _SHADOW_H
#define _SHADOW_H 1

#include <sys/cdefs.h>
#include <stdio.h>

#define SHADOW "@BIONIC_COMPAT_SYSCONFDIR@/shadow"

struct spwd {
	char *sp_namp;		/* login name */
	char *sp_pwdp;		/* hashed password */
	long int sp_lstchg;	/* date of the last change, days since 1970-01-01 */
	long int sp_min;	/* days before a change is allowed */
	long int sp_max;	/* days before a change is required */
	long int sp_warn;	/* days of warning before the password expires */
	long int sp_inact;	/* days after expiry until the account is locked */
	long int sp_expire;	/* date the account expires, days since 1970-01-01 */
	unsigned long int sp_flag;	/* reserved */
};

__BEGIN_DECLS
void setspent(void);
void endspent(void);
struct spwd *getspent(void);
struct spwd *getspnam(const char *__name);
int getspnam_r(const char *__name, struct spwd *__result_buf, char *__buffer, size_t __buflen, struct spwd **__result);
struct spwd *sgetspent(const char *__string);
struct spwd *fgetspent(FILE *__stream);
int putspent(const struct spwd *__p, FILE *__stream);
int lckpwdf(void);
int ulckpwdf(void);
__END_DECLS

#endif
