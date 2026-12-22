/* compat-calls.c: each call the compat library, libbionic-compat, gives or
 * changes, tried once for what a Linux program expects of it; built and run
 * by compat-calls.sh, as root on a system of andrux's own, whose sh and tmp
 * it uses. Prints each call that fails, then the count; ends with 1 when one
 * did. The names and numbers of users have a test of their own, pwd-rule.sh. */
#define _GNU_SOURCE
#include <arpa/inet.h>
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <fmtmsg.h>
#include <langinfo.h>
#include <libintl.h>
#include <locale.h>
#include <malloc.h>
#include <math.h>
#include <mntent.h>
#include <monetary.h>
#include <netdb.h>
#include <netinet/ether.h>
#include <nl_types.h>
#include <pthread.h>
#include <pty.h>
#include <sched.h>
#include <search.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/membarrier.h>
#include <sys/mman.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/time.h>
#include <sys/timeb.h>
#include <sys/uio.h>
#include <sys/un.h>
#include <sys/wait.h>
#include <syslog.h>
#include <termios.h>
#include <time.h>
#include <ulimit.h>
#include <unistd.h>
#include <wchar.h>
#include <wctype.h>
#include <wordexp.h>

static int tried, failed;
static void say(int ok, int line, const char *what)
{
	tried++;
	if (!ok)
		failed++, printf("FAIL line %d: %s (errno %d)\n", line, what, errno);
}
#define T(x) (errno = 0, say(!!(x), __LINE__, #x))
#define S(a, b) (strcmp((a) ? (a) : "(null)", b) == 0)

/* what a child answers in its exit code */
#define CHILD(body) ({ int st_ = -1; pid_t p_ = fork(); if (!p_) { body; _exit(99); } waitpid(p_, &st_, 0); WEXITSTATUS(st_); })

static void rights(void)
{
	char f[] = P_tmpdir "/rightsXXXXXX";
	int fd = mkstemp(f);

	fchmod(fd, 0600);
	setenv("X", "1", 1);
	T(!faccessat(AT_FDCWD, f, R_OK, AT_EACCESS) && !eaccess(f, R_OK) && !euidaccess(f, W_OK));
	T(eaccess(P_tmpdir "/none", F_OK) == -1 && errno == ENOENT);
	T(S(secure_getenv("X"), "1") && !issetugid());
	T(CHILD(setresuid(2000, 0, 0); _exit(access(f, R_OK) && !eaccess(f, R_OK) && !secure_getenv("X") && issetugid() ? 7 : 1)) == 7);
	T(CHILD(setresuid(2000, 2000, 0); _exit(!secure_getenv("X") ? 7 : 1)) == 7);
	T(CHILD(setresuid(2000, 2000, 2000); _exit(eaccess(f, R_OK) && errno == EACCES ? 7 : 1)) == 7);
	close(fd);
	unlink(f);
}

static void shell(void)
{
	char s[64] = "";
	FILE *f, *g;

	T(WEXITSTATUS(system("exit 3")) == 3);
	T((f = popen("echo \"$BB_ASH_VERSION\"; exit 5", "r")) && fgets(s, sizeof s, f) && strlen(s) > 2);
	T(WEXITSTATUS(pclose(f)) == 5);
	T((f = popen("cat > " P_tmpdir "/popened", "w")) && (g = popen("true", "re")) && fputs("word", f) >= 0);
	T(!pclose(g) && !pclose(f) && (f = fopen(P_tmpdir "/popened", "r")) && fgets(s, sizeof s, f) && S(s, "word") && !fclose(f));
	T(!popen("true", "x") && errno == EINVAL);
	setenv("AGAIN", "1", 1);
	T(CHILD(fexecve(open("/proc/self/exe", O_RDONLY), (char *[]){ "again", 0 }, environ)) == 7);
	unsetenv("AGAIN");
	T(!fork() ? (_exit(4), 0) : ({ int st; wait3(&st, 0, 0) > 0 && WEXITSTATUS(st) == 4; }));
}

static void files(void)
{
	char s[256] = "", *t;
	struct mntent *m;
	struct dirent **list, *d;
	struct statx x;
	struct iovec v = { s, 3 };
	FILE *f;
	int fd, n;
	loff_t at = 0, to = 0;

	T((f = tmpfile()) && fputs("abc", f) >= 0 && !fseek(f, 0, SEEK_SET) && fgets(s, sizeof s, f) && S(s, "abc") && !fclose(f));
	T((t = tmpnam(0)) && !strncmp(t, P_tmpdir "/tmpnam_", strlen(P_tmpdir) + 8) && access(t, F_OK));
	T((t = tempnam("/x", "p")) && !strncmp(t, "/x/p_", 5));
	f = fopen(P_tmpdir "/mounts", "w+");
	T(!addmntent(f, &(struct mntent){ "a b", "/m", "ext4", "rw,uid=5", 0, 0 }));
	fprintf(f, "x\\040y /n tmpfs rw 0 0\n");
	rewind(f);
	T((m = getmntent(f)) && S(m->mnt_fsname, "a") && 1);
	T((m = getmntent(f)) && S(m->mnt_fsname, "x y") && !hasmntopt(m, "uid") && hasmntopt(m, "rw"));
	fclose(f);
	fd = open(P_tmpdir "/f", O_RDWR | O_CREAT | O_TRUNC, 0600);
	T(pwritev2(fd, &(struct iovec){ "wxyz", 4 }, 1, 0, 0) == 4 && preadv2(fd, &v, 1, 1, 0) == 3 && !strncmp(s, "xyz", 3));
	T(!lchmod(P_tmpdir "/f", 0640) && !statx(AT_FDCWD, P_tmpdir "/f", 0, STATX_BASIC_STATS, &x) && x.stx_size == 4 && (x.stx_mode & 0777) == 0640);
	n = open(P_tmpdir "/g", O_RDWR | O_CREAT | O_TRUNC, 0600);
	T(copy_file_range(fd, &at, n, &to, 4, 0) == 4 && at == 4);
	T(!sync_file_range(n, 0, 0, 0) && !syncfs(n));
	T(!renameat2(AT_FDCWD, P_tmpdir "/g", AT_FDCWD, P_tmpdir "/h", 0));
	T(renameat2(AT_FDCWD, P_tmpdir "/f", AT_FDCWD, P_tmpdir "/h", 1) == -1 && errno == EEXIST);
	mkdir(P_tmpdir "/v", 0700);
	close(creat(P_tmpdir "/v/a10", 0600));
	close(creat(P_tmpdir "/v/a9", 0600));
	T(scandir(P_tmpdir "/v", &list, 0, versionsort) == 4 && S(list[2]->d_name, "a9"));
	d = (struct dirent *)s;
	fd = open(P_tmpdir "/v", O_RDONLY | O_DIRECTORY);
	T(getdents(fd, d, sizeof s) > 0 && d->d_name[0]);
	lseek(fd, 0, SEEK_SET);
	T(posix_getdents(fd, s, sizeof s, 0) > 0);
	chdir(P_tmpdir "/v");
	setenv("PWD", P_tmpdir "/v", 1);
	T((t = get_current_dir_name()) && S(t, P_tmpdir "/v"));
	chdir("/");
	T(name_to_handle_at(AT_FDCWD, P_tmpdir, &(struct file_handle){ 0 }, &n, 0) == -1 && errno != ENOSYS);
	T((n = memfd_create("m", 0)) >= 0 && !posix_close(n, 0));
	system("cd " P_tmpdir " && rm -r v f h mounts popened");
}

static ssize_t give(void *c, char *b, size_t n) { (void)n; return *(int *)c ? (*(int *)c)--, *b = 'k', 1 : 0; }
static ssize_t take(void *c, const char *b, size_t n) { memcpy(c, b, n); return n; }

static void streams(void)
{
	int three = 3;
	char s[16] = "", got[16] = "";
	FILE *f = fopencookie(&three, "r", (cookie_io_functions_t){ .read = give });

	T(f && fgets(s, sizeof s, f) && S(s, "kkk") && feof(f) && !fclose(f));
	T((f = fopencookie(got, "w", (cookie_io_functions_t){ .write = take })) && fputs_unlocked("out", f) >= 0 && !fclose(f) && S(got, "out"));
	f = tmpfile();
	T(!putw(77, f) && !fflush_unlocked(f) && (rewind(f), getw(f) == 77));
	rewind(f);
	T(fputwc_unlocked(L'\u00e1', f) == L'\u00e1' && (rewind(f), fgetwc_unlocked(f) == L'\u00e1'));
	rewind(f);
	T(fputc_unlocked('a', f) == 'a' && fwrite_unlocked("bc\nd", 1, 4, f) == 4 && (rewind(f), fgetc_unlocked(f) == 'a'));
	T(fgets_unlocked(s, sizeof s, f) && S(s, "bc\n") && fread_unlocked(s, 1, 1, f) == 1 && *s == 'd');
	T(S(ctermid(0), "/dev/tty") && S(cuserid(0), "root"));
	fclose(f);
}

static int by(const void *a, const void *b, void *sign) { return (*(const int *)a - *(const int *)b) * *(int *)sign; }

static void text(void)
{
	int p, sign, a[] = { 2, 3, 1 }, down = -1;
	char s[64], *t, *val, *const keys[] = { "ro", "size", 0 };
	wordexp_t w;

	T(strverscmp("a9", "a10") < 0 && strverscmp("a01", "a1") < 0);
	T(a64l(l64a(12345)) == 12345 && S(l64a(0), ""));
	T(S(ecvt(3.14159, 3, &p, &sign), "314") && p == 1 && !sign && S(fcvt(-2.5, 2, &p, &sign), "250") && sign && S(gcvt(0.5, 3, s), "0.5"));
	T(wcswcs(L"abcd", L"cd"));
	T(wcsftime_l((wchar_t *)s, 16, L"%Y", &(struct tm){ .tm_year = 126 }, 0) == 4 && ((wchar_t *)s)[3] == L'6');
	T(wcwidth(L'\u4e2d') == 2 && wcwidth(L'\u0301') == 0 && wcswidth(L"ab", 2) == 2 && iswctype(L'\u0151', wctype("alpha")));
	T(iswalpha(L'\u0151') && iswupper(L'\u0150') && towlower(L'\u0150') == L'\u0151');
	T(towctrans(L'\u00e1', wctrans("toupper")) == L'\u00c1');
	qsort_r(a, 3, sizeof *a, by, &down);
	T(a[0] == 3 && a[2] == 1);
	T(!reallocarray(0, (size_t)-1 / 2, 4) && errno == ENOMEM && !((uintptr_t)valloc(5) & (getpagesize() - 1)));
	T(hcreate(10) && hsearch((ENTRY){ "k", a }, ENTER) && hsearch((ENTRY){ "k", 0 }, FIND)->data == (void *)a);
	T(!wordexp("$((1+2)) x", &w, 0) && w.we_wordc == 2 && S(w.we_wordv[0], "3"));
	T(strfmon(s, sizeof s, "%.2n", 5.5) > 0 && strstr(s, "5.50"));
	t = strcpy(s, "size=5,ro");
	T(getsubopt(&t, keys, &val) == 1 && S(val, "5") && getsubopt(&t, keys, &val) == 0);
	T(S(gettext("word"), "word") && S(ngettext("one", "more", 2), "more") && S(textdomain(0), "messages") && S(textdomain("d"), "d") && S(textdomain(0), "d"));
	T(catopen("x", 0) == (nl_catd)-1);
	T(exp10(3) == 1000 && fabsf(pow10f(-1) - 0.1f) < 1e-7f && exp10l(2) == 100);
	T(fmtmsg(MM_PRINT, "", MM_NOSEV, "", "", "") != MM_NOTOK);
}

static void languages(void)
{
	char all[256];
	locale_t l;

	unsetenv("LC_ALL"), unsetenv("LC_CTYPE"), unsetenv("LANG");
	T(S(setlocale(LC_ALL, ""), "C.UTF-8") && MB_CUR_MAX == 4 && S(nl_langinfo(CODESET), "UTF-8"));
	T(S(setlocale(LC_NUMERIC, "C"), "C") && MB_CUR_MAX == 4);
	strcpy(all, setlocale(LC_ALL, 0));
	T(strchr(all, ';'));
	setenv("LANG", "hu_HU.UTF-8", 1);
	T(S(setlocale(LC_ALL, ""), "hu_HU.UTF-8") && MB_CUR_MAX == 4);
	setenv("LC_ALL", "C", 1);
	T(S(setlocale(LC_ALL, ""), "C") && MB_CUR_MAX == 1 && S(nl_langinfo(CODESET), "ASCII"));
	T(S(setlocale(LC_ALL, all), all) && MB_CUR_MAX == 4 && S(setlocale(LC_NUMERIC, 0), "C"));
	unsetenv("LC_ALL");
	T((l = newlocale(LC_ALL_MASK, "hu_HU.UTF-8", 0)));
	T((l = newlocale(LC_NUMERIC_MASK, "C", 0)) && uselocale(l) && MB_CUR_MAX == 4);
	uselocale(LC_GLOBAL_LOCALE);
	T((l = newlocale(LC_CTYPE_MASK, "C", 0)) && uselocale(l) && MB_CUR_MAX == 1);
	uselocale(LC_GLOBAL_LOCALE);
}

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

int main(int argc, char **argv)
{
	(void)argc;
	if (getenv("AGAIN"))
		return 7;
	setvbuf(stdout, 0, _IOLBF, 0);
	rights(), shell(), files(), streams(), text(), languages(), logs(), threads(), net(), terminal(), rest(argv);
	printf("%d tried, %d failed\n", tried, failed);
	return !!failed;
}
