/* netd.c: name lookups for a static program while Android runs, by netd's
 * dnsproxyd, as a dynamic one's are (resolver.md, section 2).
 * Bionic's libc.a holds its whole proxy client, getaddrinfo and the other
 * lookups sending their request lines to dnsproxyd and reading the answers;
 * it opens the socket through one slot of __netdClientDispatch, which the
 * dynamic libc fills from Android's libnetd_client.so and a static program
 * leaves at bionic's fallback, a -1: so a static lookup fails in about 4 ms
 * (measured on the a53, 12-19 22:2x). Here the slot gets libnetd_client's
 * own dns_open_proxy (AOSP's system/netd client/NetdClient.cpp,
 * android16-qpr2-release, Apache 2.0, as it reads there), set before main;
 * every request and answer stays bionic's own code. Without dnsproxyd,
 * Android stopped, the connect fails as it does for a dynamic program; the
 * stub resolver for that case is resolver.md's next part.
 * The static archive alone: a dynamic program's libc.so loads
 * libnetd_client.so itself. wrap.flags names __bionic_compat_netd_proxy so
 * the linker takes this file into every static program. */
#ifdef BIONIC_COMPAT_STATIC
#include <errno.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <sys/types.h>
#include <unistd.h>

/* bionic's private/NetdClientDispatch.h: libc.a's own table, hidden but
 * linkable within one static link */
struct NetdClientDispatch {
	int (*accept4)(int, struct sockaddr *, socklen_t *, int);
	int (*connect)(int, const struct sockaddr *, socklen_t);
	int (*sendmmsg)(int, const struct mmsghdr *, unsigned int, int);
	ssize_t (*sendmsg)(int, const struct msghdr *, unsigned int);
	int (*sendto)(int, const void *, size_t, int, const struct sockaddr *, socklen_t);
	int (*socket)(int, int, int);
	unsigned (*netIdForResolv)(unsigned);
	int (*dnsOpenProxy)(void);
};
extern struct NetdClientDispatch __netdClientDispatch __attribute__((visibility("hidden")));

/* libnetd_client's dns_open_proxy; the process is always allowed networking */
static int dns_open_proxy(void)
{
	const char *cache_mode = getenv("ANDROID_DNS_MODE");
	if (cache_mode && strcmp(cache_mode, "local") == 0) {
		errno = ENOSYS;
		return -1;
	}
	int s = socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0);
	if (s == -1)
		return -1;
	const int one = 1;
	setsockopt(s, SOL_SOCKET, SO_REUSEADDR, &one, sizeof(one));
	static const struct sockaddr_un proxy_addr = {
		.sun_family = AF_UNIX,
		.sun_path = "/dev/socket/dnsproxyd",
	};
	int r;
	do
		r = connect(s, (const struct sockaddr *)&proxy_addr, sizeof(proxy_addr));
	while (r == -1 && errno == EINTR);
	if (r != 0) {
		int e = errno;
		close(s);
		errno = e;
		return -1;
	}
	return s;
}

/* in a static program nothing else fills the slot: bionic's fallback is
 * the only thing there, its function local to libc.a */
__attribute__((constructor)) void __bionic_compat_netd_proxy(void)
{
	__netdClientDispatch.dnsOpenProxy = dns_open_proxy;
}
#endif
