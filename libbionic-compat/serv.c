/* serv.c: services by name and number, and the calls with a buffer of the
 * caller's, which bionic has at no level: the system's etc/services first,
 * where an owner may add one, read by musl's own files (the recipe's
 * resolver set), then the table bionic carries. */
#include "compat.h"
#include <netdb.h>

#ifdef BIONIC_COMPAT_STATIC
struct servent *__real_getservbyname(const char *, const char *);
struct servent *__real_getservbyport(int, const char *);
#endif
HIDDEN int __bionic_compat_musl_getservbyname_r(const char *, const char *, struct servent *, char *, size_t, struct servent **);
HIDDEN int __bionic_compat_musl_getservbyport_r(int, const char *, struct servent *, char *, size_t, struct servent **);

/* bionic's answer, one a thread, into the caller's buffer */
static int copy(const struct servent *s, struct servent *to, char *buf, size_t size, struct servent **out)
{
	int n = 0;
	size_t pad = -(uintptr_t)buf & (sizeof(char *) - 1), left;
	char *at;

	if (!s)
		return ENOENT;
	while (s->s_aliases && s->s_aliases[n])
		n++;
	if (size < pad + (n + 1) * sizeof(char *))
		return ERANGE;
	to->s_aliases = (char **)(buf + pad);
	at = buf + pad + (n + 1) * sizeof(char *);
	left = size - (at - buf);
	to->s_port = s->s_port;
	if (!(to->s_name = put(s->s_name, &at, &left)) || !(to->s_proto = put(s->s_proto, &at, &left)))
		return ERANGE;
	for (int i = 0; i < n; i++)
		if (!(to->s_aliases[i] = put(s->s_aliases[i], &at, &left)))
			return ERANGE;
	to->s_aliases[n] = 0;
	*out = to;
	return 0;
}

EXPORT int getservbyname_r(const char *name, const char *proto, struct servent *to, char *buf, size_t size, struct servent **out)
{
	int e = __bionic_compat_musl_getservbyname_r(name, proto, to, buf, size, out);

	return e == ENOENT || e == EINVAL ? copy(REAL(getservbyname)(name, proto), to, buf, size, out) : e;
}

EXPORT int getservbyport_r(int port, const char *proto, struct servent *to, char *buf, size_t size, struct servent **out)
{
	int e = __bionic_compat_musl_getservbyport_r(port, proto, to, buf, size, out);

	return e == ENOENT || e == EINVAL ? copy(REAL(getservbyport)(port, proto), to, buf, size, out) : e;
}

static struct servent own;
static char text[1024];

EXPORT struct servent *OURS(getservbyname)(const char *name, const char *proto)
{
	struct servent *s;

	return getservbyname_r(name, proto, &own, text, sizeof text, &s) ? 0 : s;
}

EXPORT struct servent *OURS(getservbyport)(int port, const char *proto)
{
	struct servent *s;

	return getservbyport_r(port, proto, &own, text, sizeof text, &s) ? 0 : s;
}
