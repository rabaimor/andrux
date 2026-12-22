/* compat-calls-system.c: the compat library's calls that meet the system:
 * logs, threads, the network, the terminal and the rest; tried and counted
 * as compat-calls.c says, which calls them. */
#include "compat-calls.h"

static void logs(void)
{
	struct sockaddr_un a = { AF_UNIX, "/dev/log" };
	int p[2], old = dup(2), fd;
	char s[256];
	ssize_t n;

	pipe2(p, O_NONBLOCK);
	dup2(p[1], 2);
	syslog(LOG_INFO, "nobody listens");
	dup2(old, 2);
	T(read(p[0], s, sizeof s) == -1 && errno == EAGAIN);
	fd = socket(AF_UNIX, SOCK_DGRAM | SOCK_NONBLOCK, 0);
	T(!bind(fd, (void *)&a, sizeof a));
	openlog("me", LOG_PID, LOG_DAEMON);
	errno = ENOENT;
	syslog(LOG_WARNING, "said %d %m", 5);
	n = recv(fd, s, sizeof s - 1, 0);
	s[n > 0 ? n : 0] = 0;
	T(!strncmp(s, "<28>", 4) && strstr(s, " me[") && strstr(s, "]: said 5 No such file"));
	setlogmask(LOG_UPTO(LOG_ERR));
	syslog(LOG_WARNING, "masked");
	T(recv(fd, s, sizeof s, 0) == -1);
	setlogmask(0xff);
	unlink("/dev/log");
}

static void *named(void *v) { pthread_setname_np(pthread_self(), "other"); *(int *)v = 1; sleep(2); return 0; }

static void threads(void)
{
	pthread_t t;
	volatile int up = 0;
	char s[16];
	cpu_set_t c;
	sigset_t a, b;

	T(!pthread_create(&t, 0, named, (void *)&up));
	while (!up)
		usleep(1000);
	T(!pthread_getname_np(t, s, sizeof s) && S(s, "other"));
	T(!pthread_getaffinity_np(t, sizeof c, &c) && CPU_COUNT(&c) > 0 && !pthread_setaffinity_np(t, sizeof c, &c));
	T(!pthread_setschedprio(t, 0) && !pthread_getconcurrency() && pthread_setconcurrency(1) == EAGAIN);
	T(membarrier(MEMBARRIER_CMD_QUERY, 0) >= 0);
	sigemptyset(&a), sigemptyset(&b);
	T(sigisemptyset(&a) && !sigaddset(&a, SIGHUP) && !sigorset(&b, &a, &b) && sigismember(&b, SIGHUP) && !sigandset(&b, &b, &a) && !sigisemptyset(&b));
	T(sigset(SIGUSR1, SIG_HOLD) == SIG_DFL && !sigrelse(SIGUSR1) && !sigignore(SIGUSR1) && !raise(SIGUSR1) && bsd_signal(SIGUSR1, SIG_DFL) == SIG_IGN);
}

static void net(void)
{
	struct servent se, *r;
	struct protoent *p;
	struct addrinfo *ai;
	struct ether_addr e;
	char s[256];
	int v[2];

	T((r = getservbyname("ssh", "tcp")) && r->s_port == htons(22) && S(r->s_proto, "tcp"));
	T(!getservbyname_r("domain", "udp", &se, s, sizeof s, &r) && r == &se && se.s_port == htons(53));
	T(!getservbyport_r(htons(80), "tcp", &se, s, sizeof s, &r) && S(se.s_name, "http"));
	T(getservbyname_r("none-such", 0, &se, s, sizeof s, &r) == ENOENT);
	T((p = getprotobyname("icmp")) && p->p_proto == 1 && (p = getprotobynumber(17)) && S(p->p_name, "udp"));
	T(getaddrinfo("127.0.0.1", "none-such", 0, &ai) == EAI_SERVICE && getaddrinfo("no-host.invalid", "80", 0, &ai) != 0);
	T(!getaddrinfo("127.0.0.1", "80", 0, &ai) && ((struct sockaddr_in *)ai->ai_addr)->sin_port == htons(80));
	T(ether_hostton("x", &e) == -1);
	socketpair(AF_UNIX, SOCK_STREAM, 0, v);
	T(sockatmark(v[0]) == -1 ? errno != ENOSYS : 1);
}

static void terminal(void)
{
	int m, t, n = -1;
	struct termios o;

	T(!openpty(&m, &t, 0, 0, 0) && !tcgetattr(t, &o));
	o.c_lflag &= ~(ICANON | ECHO);
	T(!tcsetattr(t, TCSANOW, &o));
	write(m, "ahead", 5);
	usleep(20000);
	T(!tcsetattr(t, TCSADRAIN, &o) && !ioctl(t, FIONREAD, &n) && n == 5);
	T(!tcsetattr(t, TCSAFLUSH, &o) && !ioctl(t, FIONREAD, &n) && n == 0);
	T(tcsetattr(t, 9, &o) == -1 && errno == EINVAL);
}

static void rest(char **argv)
{
	struct timeb tb;
	struct timespec ts;
	double l[3];
	char s[PATH_MAX];
	struct tm *tm;
	FILE *f;

	T(S(program_invocation_name, argv[0]) && S(program_invocation_short_name, strrchr(argv[0], '/') + 1));
	T(S(getprogname(), strrchr(argv[0], '/') + 1));
	T(confstr(_CS_PATH, s, sizeof s) > 0 && S(s, BIN));
	T(getdtablesize() > 0 && gethostid() == 0 && getloadavg(l, 3) == 3 && !getdomainname(s, sizeof s) && ulimit(UL_GETFSIZE) != 0);
	T(!ftime(&tb) && tb.time > 0 && timespec_get(&ts, TIME_UTC) == TIME_UTC);
	f = fopen(P_tmpdir "/masks", "w");
	fputs("%Y-%m-%d\n", f), fclose(f);
	setenv("DATEMSK", P_tmpdir "/masks", 1);
	T((tm = getdate("2026-12-22")) && tm->tm_mday == 22 && !getdate("x") && getdate_err == 7);
	unlink(P_tmpdir "/masks");
	T(adjtime(0, &(struct timeval){ 0 }) == 0 || errno == EPERM);
	signal(SIGALRM, SIG_IGN);
	T(ualarm(500000, 0) == 0 && ualarm(0, 0) > 0);
}

void system_calls(char **argv)
{
	logs(), threads(), net(), terminal(), rest(argv);
}
