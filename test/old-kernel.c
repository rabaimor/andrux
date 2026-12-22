/* old-kernel.c: a program run as on a kernel of an older Android, on this
 * machine and with no phone: every system call Linux gained after that release
 * answers that there is none, and known calls answer their newer words as that
 * kernel would. By a seccomp filter, which lives on in every child.
 *   cc -O2 -o old-kernel test/old-kernel.c
 *   old-kernel 3.10|3.18|4.4|4.9|4.14|4.19|5.4 PROGRAM [ARGUMENT]...
 * Android 7 came with 3.10 to 4.4, 8 with 3.18 to 4.9, 9 with 4.4 to 4.14, and
 * a phone keeps its kernel through its updates. x86_64 alone, by its numbers.
 * What it can't show: a call there with other insides, or a kernel's options. */
#include <errno.h>
#include <linux/audit.h>
#include <linux/filter.h>
#include <linux/seccomp.h>
#include <stddef.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/prctl.h>
#include <sys/socket.h>
#include <sys/syscall.h>
#include <unistd.h>
/* the words, by number, since the headers' age is not this file's to choose */
enum { WIPEONFORK = 18, FREE = 8, PEERGROUPS = 59, PEERPIDFD = 77, GPTPEER = 0x5441 };

/* x86_64's last call of each release: 314 to 334 one a time, then 424 up */
static const struct { const char *name; int code, last; } kernels[] = {
	{ "3.10", 310, 313 }, { "3.18", 318, 321 }, { "4.4", 404, 325 }, { "4.9", 409, 331 },
	{ "4.14", 414, 332 }, { "4.19", 419, 334 }, { "5.4", 504, 435 },
};

#define LOAD(field) BPF_STMT(BPF_LD | BPF_W | BPF_ABS, offsetof(struct seccomp_data, field))
#define ANSWER(e) BPF_STMT(BPF_RET | BPF_K, SECCOMP_RET_ERRNO | (e))
#define PASS BPF_STMT(BPF_RET | BPF_K, SECCOMP_RET_ALLOW)

int main(int argc, char **argv)
{
	struct sock_filter f[64];
	size_t i, n = 0;
	int code = 0, last = 0;

	for (i = 0; argc > 2 && i < sizeof kernels / sizeof *kernels; i++)
		if (!strcmp(argv[1], kernels[i].name))
			code = kernels[i].code, last = kernels[i].last;
	if (!code) {
		fputs("old-kernel 3.10|3.18|4.4|4.9|4.14|4.19|5.4 PROGRAM [ARGUMENT]...\n", stderr);
		return 2;
	}
#define ADD(...) do { struct sock_filter s[] = { __VA_ARGS__ }; memcpy(f + n, s, sizeof s); n += sizeof s / sizeof *s; } while (0)
	ADD(LOAD(arch), BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, AUDIT_ARCH_X86_64, 1, 0), BPF_STMT(BPF_RET | BPF_K, SECCOMP_RET_KILL_PROCESS));
	ADD(LOAD(nr), BPF_JUMP(BPF_JMP | BPF_JGT | BPF_K, last, 0, 1), ANSWER(ENOSYS));
	/* a call with this word in that argument answers with the error; the last
	 * jump of a miss leads to the next */
#define WORD(call, arg, word, e) ADD(LOAD(nr), BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, call, 0, 3), \
	LOAD(args[arg]), BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, word, 0, 1), ANSWER(e))
	if (code < 414)
		WORD(SYS_madvise, 2, WIPEONFORK, EINVAL);
	if (code < 405)
		WORD(SYS_madvise, 2, FREE, EINVAL);
	if (code < 413)
		WORD(SYS_getsockopt, 2, PEERGROUPS, ENOPROTOOPT);
	if (code < 413)
		WORD(SYS_ioctl, 1, GPTPEER, ENOTTY);
	WORD(SYS_getsockopt, 2, PEERPIDFD, ENOPROTOOPT); /* Linux 6.5's */
	ADD(PASS);

	struct sock_fprog p = { .len = (unsigned short)n, .filter = f };
	/* root of its namespace needs no word that ends setuid; any other does */
	if (prctl(PR_SET_SECCOMP, SECCOMP_MODE_FILTER, &p) &&
	    (prctl(PR_SET_NO_NEW_PRIVS, 1, 0, 0, 0) || prctl(PR_SET_SECCOMP, SECCOMP_MODE_FILTER, &p))) {
		perror("old-kernel: seccomp");
		return 2;
	}
	execvp(argv[2], argv + 2);
	perror(argv[2]);
	return 127;
}
