/* compat-calls.h: what the two halves of the compat library's test share:
 * the headers, how a call is tried and counted, and each half's name.
 * compat-calls.c holds rights, files, streams, text and languages, and
 * counts; compat-calls-system.c logs, threads, network, terminal and rest. */
#define _GNU_SOURCE
#include <arpa/inet.h>
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <fmtmsg.h>
#include <grp.h>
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
#include <pwd.h>
#include <regex.h>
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

/* a call tried once: said when it failed, and counted */
void say(int ok, const char *file, int line, const char *what);
#define T(x) (errno = 0, say(!!(x), __FILE_NAME__, __LINE__, #x))
#define S(a, b) (strcmp((a) ? (a) : "(null)", b) == 0)

/* what a child answers in its exit code */
#define CHILD(body) ({ int st_ = -1; pid_t p_ = fork(); if (!p_) { body; _exit(99); } waitpid(p_, &st_, 0); WEXITSTATUS(st_); })

void system_calls(char **argv);
