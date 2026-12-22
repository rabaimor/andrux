/* musl-net.h: put ahead of musl's resolver files the recipe compiles
 * (-include), each its own unit, unchanged. What they take from musl's
 * insides is given here; every name they define is renamed into this
 * library's own, __bionic_compat_musl_*, so neither libc.a's lookups in a
 * static link nor libc.so's in a dynamic one ever meet them: resolver.c
 * alone calls them, when Android's dnsproxyd is absent, and serv.c the two
 * for services. Never installed. */
#ifndef BIONIC_COMPAT_MUSL_NET_H
#define BIONIC_COMPAT_MUSL_NET_H
#define _GNU_SOURCE
#include <stdio.h>
#include <bits/struct_file.h>
#include <arpa/inet.h>
#include <netdb.h>
#include <netinet/in.h>
#include <resolv.h>
#include <sched.h>
#include <sys/syscall.h>
#include <unistd.h>

/* musl's own attribute and alias words */
#define hidden __attribute__((visibility("hidden")))
#define weak_alias(old, new) /* the library calls the first name alone */

/* its FILE helpers over a caller's buffer: bionic's stdio, the buffer and
 * the FILE beside it unused (bits/struct_file.h makes bionic's FILE whole,
 * so musl's unused one can be declared) */
#define __fopen_rb_ca(path, f, buf, len) ((void)(f), (void)(buf), fopen(path, "re"))
#define __fclose_ca(f) fclose(f)

/* musl's errors are negative, so one number can be a count or an error, where
 * bionic's are positive: in these files each is bionic's own, negated, and
 * resolver.c turns it back */
#undef EAI_ADDRFAMILY
#define EAI_ADDRFAMILY (-1)
#undef EAI_AGAIN
#define EAI_AGAIN (-2)
#undef EAI_BADFLAGS
#define EAI_BADFLAGS (-3)
#undef EAI_FAIL
#define EAI_FAIL (-4)
#undef EAI_FAMILY
#define EAI_FAMILY (-5)
#undef EAI_MEMORY
#define EAI_MEMORY (-6)
#undef EAI_NODATA
#define EAI_NODATA (-7)
#undef EAI_NONAME
#define EAI_NONAME (-8)
#undef EAI_SERVICE
#define EAI_SERVICE (-9)
#undef EAI_SOCKTYPE
#define EAI_SOCKTYPE (-10)
#undef EAI_SYSTEM
#define EAI_SYSTEM (-11)
#undef EAI_OVERFLOW
#define EAI_OVERFLOW (-14)

/* its raw close */
#define __syscall(n, ...) syscall(n, __VA_ARGS__)

/* its lock.h, as shm.c's: one word, a spin that yields */
static inline void __bionic_compat_musl_lock(volatile int *l)
{
	while (__atomic_exchange_n(l, 1, __ATOMIC_ACQUIRE))
		sched_yield();
}
static inline void __bionic_compat_musl_unlock(volatile int *l)
{
	__atomic_store_n(l, 0, __ATOMIC_RELEASE);
}
#define LOCK(l) __bionic_compat_musl_lock(l)
#define UNLOCK(l) __bionic_compat_musl_unlock(l)

/* musl's cancellation switch, a no-op: bionic has no cancellation */
#define PTHREAD_CANCEL_DISABLE 1
static inline int __bionic_compat_musl_setcancelstate(int state, int *old)
{
	(void)state;
	if (old)
		*old = PTHREAD_CANCEL_DISABLE;
	return 0;
}
#define pthread_setcancelstate __bionic_compat_musl_setcancelstate

/* every name the files define, the library's own */
#define getaddrinfo __bionic_compat_musl_getaddrinfo
#define freeaddrinfo __bionic_compat_musl_freeaddrinfo
#define getnameinfo __bionic_compat_musl_getnameinfo
#define gethostbyname __bionic_compat_musl_gethostbyname
#define gethostbyname2 __bionic_compat_musl_gethostbyname2
#define gethostbyname_r __bionic_compat_musl_gethostbyname_r
#define gethostbyname2_r __bionic_compat_musl_gethostbyname2_r
#define gethostbyaddr __bionic_compat_musl_gethostbyaddr
#define gethostbyaddr_r __bionic_compat_musl_gethostbyaddr_r
#define getservbyname_r __bionic_compat_musl_getservbyname_r
#define getservbyport_r __bionic_compat_musl_getservbyport_r
#define res_query __bionic_compat_musl_res_query
#define __res_send __bionic_compat_musl_res_send
#define __res_mkquery __bionic_compat_musl_res_mkquery
#define __res_msend __bionic_compat_musl_res_msend
#define __res_msend_rc __bionic_compat_musl_res_msend_rc
#define __dn_expand __bionic_compat_musl_dn_expand
#define __dns_parse __bionic_compat_musl_dns_parse
#define __inet_aton __bionic_compat_musl_inet_aton
#define __get_resolv_conf __bionic_compat_musl_get_resolv_conf
#define __lookup_name __bionic_compat_musl_lookup_name
#define __lookup_serv __bionic_compat_musl_lookup_serv
#define __lookup_ipliteral __bionic_compat_musl_lookup_ipliteral

/* the renamed calls, declared with musl's own types, bionic's headers above
 * keeping bionic's names (getnameinfo's lengths are socklen_t in musl) */
int getaddrinfo(const char *restrict, const char *restrict, const struct addrinfo *restrict, struct addrinfo **restrict);
void freeaddrinfo(struct addrinfo *);
int getnameinfo(const struct sockaddr *restrict, socklen_t, char *restrict, socklen_t, char *restrict, socklen_t, int);
struct hostent *gethostbyname(const char *);
struct hostent *gethostbyname2(const char *, int);
int gethostbyname_r(const char *, struct hostent *, char *, size_t, struct hostent **, int *);
int gethostbyname2_r(const char *, int, struct hostent *, char *, size_t, struct hostent **, int *);
struct hostent *gethostbyaddr(const void *, socklen_t, int);
int gethostbyaddr_r(const void *, socklen_t, int, struct hostent *, char *, size_t, struct hostent **, int *);
int getservbyname_r(const char *, const char *, struct servent *, char *, size_t, struct servent **);
int getservbyport_r(int, const char *, struct servent *, char *, size_t, struct servent **);
int res_query(const char *, int, int, unsigned char *, int);

/* a flag bionic has none of, so no program sets it: musl's default path */
#ifndef NI_NUMERICSCOPE
#define NI_NUMERICSCOPE 0
#endif

/* musl's internal resolv.h and arpa/inet.h, its declarations as they read */
hidden int __dn_expand(const unsigned char *, const unsigned char *, const unsigned char *, char *, int);
hidden int __res_mkquery(int, const char *, int, int, const unsigned char *, int, const unsigned char*, unsigned char *, int);
hidden int __res_send(const unsigned char *, int, unsigned char *, int);
hidden int __res_msend(int, const unsigned char *const *, const int *, unsigned char *const *, int *, int);
hidden int __inet_aton(const char *, struct in_addr *);
#endif
