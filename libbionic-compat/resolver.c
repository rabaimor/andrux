/* resolver.c: every name lookup, decided per call (resolver.md, section 2):
 * while Android's dnsproxyd takes a connect, bionic's own lookup answers,
 * libc.so's or, in a static program, libc.a's proxy client that netd.c
 * opens; when it can't be connected to, ENOENT or ECONNREFUSED, Android
 * stopped or not yet up, musl's stub resolver answers from the root's
 * etc/resolv.conf and etc/hosts, Linux's standard (musl's files unchanged,
 * musl-net.h and the recipe). netd's answer is final, a failure included:
 * a failed lookup never falls through to the stub, which would send the
 * name around a VPN or private DNS.
 * musl gives getaddrinfo's answer as one block its own freeaddrinfo frees;
 * a program frees it with bionic's, node by node, so the answer is copied
 * into bionic's shape, a node and its address in one allocation, the
 * canonical name its own, and musl's block freed at once. */
#include "compat.h"
#include <netdb.h>
#include <sys/socket.h>
#include <sys/un.h>

/* musl's, renamed by musl-net.h, with musl's own types */
HIDDEN int __bionic_compat_musl_getaddrinfo(const char *, const char *, const struct addrinfo *, struct addrinfo **);
HIDDEN void __bionic_compat_musl_freeaddrinfo(struct addrinfo *);
HIDDEN int __bionic_compat_musl_getnameinfo(const struct sockaddr *, socklen_t, char *, socklen_t, char *, socklen_t, int);
HIDDEN struct hostent *__bionic_compat_musl_gethostbyname(const char *);
HIDDEN struct hostent *__bionic_compat_musl_gethostbyname2(const char *, int);
HIDDEN int __bionic_compat_musl_gethostbyname_r(const char *, struct hostent *, char *, size_t, struct hostent **, int *);
HIDDEN int __bionic_compat_musl_gethostbyname2_r(const char *, int, struct hostent *, char *, size_t, struct hostent **, int *);
HIDDEN struct hostent *__bionic_compat_musl_gethostbyaddr(const void *, socklen_t, int);
HIDDEN int __bionic_compat_musl_gethostbyaddr_r(const void *, socklen_t, int, struct hostent *, char *, size_t, struct hostent **, int *);
#define MUSL(f) __bionic_compat_musl_##f

#ifdef BIONIC_COMPAT_STATIC
int __real_getaddrinfo(const char *, const char *, const struct addrinfo *, struct addrinfo **);
int __real_getnameinfo(const struct sockaddr *, socklen_t, char *, size_t, char *, size_t, int);
struct hostent *__real_gethostbyname(const char *);
struct hostent *__real_gethostbyname2(const char *, int);
int __real_gethostbyname_r(const char *, struct hostent *, char *, size_t, struct hostent **, int *);
int __real_gethostbyname2_r(const char *, int, struct hostent *, char *, size_t, struct hostent **, int *);
struct hostent *__real_gethostbyaddr(const void *, socklen_t, int);
int __real_gethostbyaddr_r(const void *, socklen_t, int, struct hostent *, char *, size_t, struct hostent **, int *);
#endif

/* 1 while dnsproxyd takes a connect, or fails any other way than absent,
 * which bionic's own path then answers; 0 when it isn't there */
static int android_dns(void)
{
	static const struct sockaddr_un proxy = {
		.sun_family = AF_UNIX,
		.sun_path = "/dev/socket/dnsproxyd",
	};
	int s = socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0), r, e;
	if (s < 0)
		return 1;
	do
		r = connect(s, (const struct sockaddr *)&proxy, sizeof(proxy));
	while (r < 0 && errno == EINTR);
	e = errno;
	close(s);
	errno = e;
	return r == 0 || (e != ENOENT && e != ECONNREFUSED);
}

/* musl's answer in bionic's shape */
static int bionic_shape(struct addrinfo *m, struct addrinfo **res)
{
	struct addrinfo *head = 0, **tail = &head;
	for (struct addrinfo *a = m; a; a = a->ai_next) {
		struct addrinfo *n = malloc(sizeof(*n) + a->ai_addrlen);
		if (!n)
			goto nomem;
		*n = *a;
		n->ai_next = 0;
		n->ai_addr = (struct sockaddr *)(n + 1);
		memcpy(n->ai_addr, a->ai_addr, a->ai_addrlen);
		n->ai_canonname = a->ai_canonname ? strdup(a->ai_canonname) : 0;
		*tail = n;
		tail = &n->ai_next;
		if (a->ai_canonname && !n->ai_canonname)
			goto nomem;
	}
	MUSL(freeaddrinfo)(m);
	*res = head;
	return 0;
nomem:
	MUSL(freeaddrinfo)(m);
	if (head)
		freeaddrinfo(head);
	return EAI_MEMORY;
}

EXPORT int OURS(getaddrinfo)(const char *host, const char *serv, const struct addrinfo *hint, struct addrinfo **res)
{
	if (android_dns())
		return REAL(getaddrinfo)(host, serv, hint, res);
	struct addrinfo *m;
	int r = MUSL(getaddrinfo)(host, serv, hint, &m);
	return r ? -r : bionic_shape(m, res);
}

EXPORT int OURS(getnameinfo)(const struct sockaddr *sa, socklen_t len, char *host, size_t hl, char *serv, size_t sl, int flags)
{
	if (android_dns())
		return REAL(getnameinfo)(sa, len, host, hl, serv, sl, flags);
	return -MUSL(getnameinfo)(sa, len, host, hl > INT32_MAX ? INT32_MAX : (socklen_t)hl,
		serv, sl > INT32_MAX ? INT32_MAX : (socklen_t)sl, flags);
}

EXPORT struct hostent *OURS(gethostbyname)(const char *name)
{
	return android_dns() ? REAL(gethostbyname)(name) : MUSL(gethostbyname)(name);
}

EXPORT struct hostent *OURS(gethostbyname2)(const char *name, int af)
{
	return android_dns() ? REAL(gethostbyname2)(name, af) : MUSL(gethostbyname2)(name, af);
}

EXPORT int OURS(gethostbyname_r)(const char *name, struct hostent *h, char *buf, size_t len, struct hostent **res, int *err)
{
	return android_dns() ? REAL(gethostbyname_r)(name, h, buf, len, res, err)
			     : MUSL(gethostbyname_r)(name, h, buf, len, res, err);
}

EXPORT int OURS(gethostbyname2_r)(const char *name, int af, struct hostent *h, char *buf, size_t len, struct hostent **res, int *err)
{
	return android_dns() ? REAL(gethostbyname2_r)(name, af, h, buf, len, res, err)
			     : MUSL(gethostbyname2_r)(name, af, h, buf, len, res, err);
}

EXPORT struct hostent *OURS(gethostbyaddr)(const void *a, socklen_t len, int af)
{
	return android_dns() ? REAL(gethostbyaddr)(a, len, af) : MUSL(gethostbyaddr)(a, len, af);
}

EXPORT int OURS(gethostbyaddr_r)(const void *a, socklen_t len, int af, struct hostent *h, char *buf, size_t blen, struct hostent **res, int *err)
{
	return android_dns() ? REAL(gethostbyaddr_r)(a, len, af, h, buf, blen, res, err)
			     : MUSL(gethostbyaddr_r)(a, len, af, h, buf, blen, res, err);
}
