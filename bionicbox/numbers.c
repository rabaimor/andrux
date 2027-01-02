/* numbers.c: every number bionicbox hands the kernel or bionic, by its C name,
 * out of the NDK's own headers for the processor at hand: none is written by
 * hand, none is another processor's. build.sh compiles this to assembly,
 * which nothing runs, and takes each line marked -> into numbers.rs, the
 * program's sys::c, as the kernel's own build reads its asm-offsets.c. A
 * struct of C's comes as its size and the place of each field; the program's
 * own of that name is held against them as it is compiled. */
#define _GNU_SOURCE
#include <elf.h>
#include <errno.h>
#include <fcntl.h>
#include <linux/bpf.h>
#include <linux/fib_rules.h>
#include <linux/netlink.h>
#include <linux/ptrace.h>
#include <linux/rtnetlink.h>
#include <poll.h>
#include <pwd.h>
#include <sched.h>
#include <signal.h>
#include <sys/inotify.h>
#include <sys/mount.h>
#include <sys/prctl.h>
#include <sys/ptrace.h>
#include <sys/signalfd.h>
#include <sys/socket.h>
#include <sys/statvfs.h>
#include <sys/syscall.h>
#include <sys/user.h>
#include <termios.h>

#define LINE(type, name, value) __asm__("\n\t.ascii \"->pub const " name ": " type " = %c0;\"" : : "i"((long)(value)))
/* a number, in the type the program hands it on in */
#define N(type, name) LINE(#type, #name, name)
/* a struct's size, and where a field of it stands; for a struct the program
 * has its own of, the field's width with it */
#define SIZE(s) LINE("usize", "size_" #s, sizeof(struct s))
#define AT(s, field) LINE("usize", #s "_" #field, __builtin_offsetof(struct s, field))
#define FIELD(s, field) __asm__("\n\t.ascii \"->pub const " #s "_" #field ": (usize, usize) = (%c0, %c1);\"" : : "i"(__builtin_offsetof(struct s, field)), "i"(sizeof(((struct s*)0)->field)))
/* an unsigned type of bionic's, as wide as it has it for this processor */
#define UNSIGNED(t) __asm__("\n\t.ascii \"->pub type " #t " = u%c0;\"" : : "i"(8 * (long)sizeof(t)))

void numbers(void) {
	/* sys/mod.rs, and the errnos and signals of the rest */
	UNSIGNED(mode_t);
	N(c_int, CLONE_NEWNS); N(c_int, O_PATH); N(c_int, O_RDWR); N(c_int, O_NOCTTY); N(c_int, O_NONBLOCK); N(c_int, O_CLOEXEC);
	N(c_ulong, MS_RDONLY); N(c_ulong, MS_NOSUID); N(c_ulong, MS_NODEV); N(c_ulong, MS_NOEXEC); N(c_ulong, MS_SYNCHRONOUS);
	N(c_ulong, MS_REMOUNT); N(c_ulong, MS_BIND); N(c_ulong, MS_REC); N(c_ulong, MS_PRIVATE);
	N(c_ulong, MS_NOATIME); N(c_ulong, MS_NODIRATIME); N(c_ulong, MS_RELATIME); N(c_ulong, MS_STRICTATIME); N(c_ulong, MS_LAZYTIME);
	N(c_int, PR_SET_PDEATHSIG); N(c_int, PR_SET_DUMPABLE);
	N(c_int, EPERM); N(c_int, ESRCH); N(c_int, EINTR); N(c_int, EAGAIN); N(c_int, EACCES); N(c_int, EINVAL); N(c_int, EPIPE); N(c_int, ERANGE); N(c_int, ENOTTY); N(c_int, ENOPROTOOPT);
	N(c_int, SIGHUP); N(c_int, SIGINT); N(c_int, SIGQUIT); N(c_int, SIGTRAP); N(c_int, SIGKILL); N(c_int, SIGTERM); N(c_int, SIGCHLD);
	N(c_int, SIGPIPE); N(c_int, SIGCONT); N(c_int, SIGSTOP); N(c_int, SIGTSTP); N(c_int, SIGTTIN); N(c_int, SIGTTOU); N(c_int, SIGWINCH);
	N(usize, SIG_DFL); N(usize, SIG_IGN);
	SIZE(passwd); FIELD(passwd, pw_name); FIELD(passwd, pw_passwd); FIELD(passwd, pw_uid); FIELD(passwd, pw_gid); FIELD(passwd, pw_dir); FIELD(passwd, pw_shell);
	SIZE(statvfs); FIELD(statvfs, f_frsize); FIELD(statvfs, f_bavail);
	/* bpf.rs: bpf_attr is a union, each command's words from its start */
	N(c_long, __NR_bpf); N(c_int, BPF_MAP_UPDATE_ELEM); N(c_int, BPF_OBJ_GET);
	LINE("usize", "bpf_attr_pathname", __builtin_offsetof(union bpf_attr, pathname));
	LINE("usize", "bpf_attr_bpf_fd", __builtin_offsetof(union bpf_attr, bpf_fd));
	LINE("usize", "bpf_attr_map_fd", __builtin_offsetof(union bpf_attr, map_fd));
	LINE("usize", "bpf_attr_key", __builtin_offsetof(union bpf_attr, key));
	LINE("usize", "bpf_attr_value", __builtin_offsetof(union bpf_attr, value));
	LINE("usize", "bpf_attr_flags", __builtin_offsetof(union bpf_attr, flags));
	/* event.rs */
	N(i16, POLLIN); N(i16, POLLOUT); N(i16, POLLERR); N(i16, POLLHUP);
	N(c_int, SIG_BLOCK); N(c_int, SIG_UNBLOCK); N(c_int, SIG_SETMASK); N(c_int, SFD_NONBLOCK); N(c_int, SFD_CLOEXEC);
	SIZE(pollfd); FIELD(pollfd, fd); FIELD(pollfd, events); FIELD(pollfd, revents);
	SIZE(signalfd_siginfo); AT(signalfd_siginfo, ssi_signo); LINE("usize", "size_sigset_t", sizeof(sigset_t));
	/* notify.rs */
	N(c_int, IN_NONBLOCK); N(c_int, IN_CLOEXEC); N(u32, IN_CLOSE_WRITE); N(u32, IN_MOVED_TO);
	/* lock.rs */
	N(c_int, F_GETLK); N(c_int, F_SETLK); N(c_int, F_SETLKW); N(c_short, F_WRLCK);
	SIZE(flock); FIELD(flock, l_type); FIELD(flock, l_whence); FIELD(flock, l_start); FIELD(flock, l_len); FIELD(flock, l_pid);
	/* netlink.rs */
	N(c_int, AF_NETLINK); N(c_int, SOCK_RAW); N(c_int, SOCK_CLOEXEC); N(c_int, NETLINK_ROUTE); N(u8, AF_INET); N(u8, AF_INET6);
	N(u16, NLMSG_ERROR); N(u16, NLMSG_DONE); N(u16, RTM_NEWRULE); N(u16, RTM_DELRULE); N(u16, RTM_GETRULE); N(u16, RTM_DELADDR); N(u16, RTM_GETADDR); N(u16, RTM_NEWROUTE); N(u16, RTM_GETROUTE);
	N(u16, NLM_F_REQUEST); N(u16, NLM_F_ACK); N(u16, NLM_F_DUMP); N(u16, NLM_F_CREATE); N(u16, NLM_F_EXCL);
	N(u16, FRA_PRIORITY); N(u16, FRA_OIFNAME); N(u16, FRA_TABLE); N(u16, FRA_PROTOCOL); N(u8, FR_ACT_TO_TBL); N(u8, RTPROT_KERNEL);
	SIZE(nlmsghdr); AT(nlmsghdr, nlmsg_len); AT(nlmsghdr, nlmsg_type); AT(nlmsghdr, nlmsg_flags); AT(nlmsghdr, nlmsg_seq); AT(nlmsghdr, nlmsg_pid);
	SIZE(fib_rule_hdr); AT(fib_rule_hdr, family); AT(fib_rule_hdr, table); AT(fib_rule_hdr, action);
	N(u16, FRA_FWMARK); N(u16, FRA_FWMASK); N(u16, FRA_UID_RANGE);
	SIZE(ifaddrmsg); AT(ifaddrmsg, ifa_index); N(i32, EADDRNOTAVAIL);
	SIZE(rtmsg); AT(rtmsg, rtm_dst_len); AT(rtmsg, rtm_table); AT(rtmsg, rtm_type); AT(rtmsg, rtm_flags); N(u16, RTA_TABLE);
	N(u8, RTN_UNICAST); N(u8, RT_TABLE_MAIN); N(u32, RTNH_F_DEAD); N(u32, RTNH_F_LINKDOWN); N(i32, EEXIST);
	SIZE(nlattr); AT(nlattr, nla_len); AT(nlattr, nla_type); N(usize, NLA_ALIGNTO); N(usize, NLMSG_ALIGNTO);
	/* sock.rs */
	N(c_int, SOL_SOCKET); N(c_int, SO_PEERCRED); N(c_int, SO_PASSCRED); N(c_int, SO_PEERGROUPS);
	N(c_int, SCM_RIGHTS); N(c_int, SCM_CREDENTIALS); N(c_int, MSG_CMSG_CLOEXEC);
	SIZE(iovec); FIELD(iovec, iov_base); FIELD(iovec, iov_len);
	SIZE(msghdr); FIELD(msghdr, msg_name); FIELD(msghdr, msg_namelen); FIELD(msghdr, msg_iov); FIELD(msghdr, msg_iovlen);
	FIELD(msghdr, msg_control); FIELD(msghdr, msg_controllen); FIELD(msghdr, msg_flags);
	SIZE(cmsghdr); AT(cmsghdr, cmsg_len); AT(cmsghdr, cmsg_level); AT(cmsghdr, cmsg_type); LINE("usize", "cmsg_alignto", CMSG_ALIGN(1));
	SIZE(ucred); AT(ucred, pid); AT(ucred, uid); AT(ucred, gid);
	/* tty.rs */
	N(c_int, TCGETS); N(c_int, TCSETS); N(c_int, TIOCSCTTY); N(c_int, TIOCGPGRP); N(c_int, TIOCSPGRP); N(c_int, TIOCGWINSZ); N(c_int, TIOCSWINSZ);
	LINE("c_int", "TIOCGPTN", (int)TIOCGPTN); N(c_int, TIOCSPTLCK); N(c_int, TIOCGPTPEER);
	N(c_uint, IGNBRK); N(c_uint, BRKINT); N(c_uint, PARMRK); N(c_uint, ISTRIP); N(c_uint, INLCR); N(c_uint, IGNCR); N(c_uint, ICRNL); N(c_uint, IXON);
	N(c_uint, OPOST); N(c_uint, ISIG); N(c_uint, ICANON); N(c_uint, ECHO); N(c_uint, ECHONL); N(c_uint, IEXTEN);
	N(c_uint, CSIZE); N(c_uint, PARENB); N(c_uint, CS8); N(usize, VTIME); N(usize, VMIN);
	SIZE(termios); FIELD(termios, c_iflag); FIELD(termios, c_oflag); FIELD(termios, c_cflag); FIELD(termios, c_lflag); FIELD(termios, c_line); FIELD(termios, c_cc);
	SIZE(winsize);
	/* cmd/sud/ptrace.rs, each processor's registers and calls */
	N(c_int, PTRACE_TRACEME); N(c_int, PTRACE_PEEKTEXT); N(c_int, PTRACE_POKETEXT); N(c_int, PTRACE_POKEDATA); N(c_int, PTRACE_CONT); N(c_int, PTRACE_KILL);
	N(c_int, PTRACE_DETACH); N(c_int, PTRACE_SETOPTIONS); N(usize, PTRACE_O_EXITKILL);
#if defined(__aarch64__)
	N(c_int, PTRACE_SINGLESTEP); N(c_int, PTRACE_GETREGSET); N(c_int, PTRACE_SETREGSET); N(usize, NT_PRSTATUS);
	N(u64, __NR_setgroups); N(u64, __NR_setresgid); N(u64, __NR_setresuid);
	SIZE(user_pt_regs); FIELD(user_pt_regs, regs); FIELD(user_pt_regs, sp); FIELD(user_pt_regs, pc); FIELD(user_pt_regs, pstate);
#elif defined(__arm__)
	N(c_int, PTRACE_SYSCALL); N(c_int, PTRACE_GETREGS); N(c_int, PTRACE_SETREGS); N(u32, PSR_T_BIT);
	N(u64, __NR_setgroups32); N(u64, __NR_setresgid32); N(u64, __NR_setresuid32);
	SIZE(pt_regs); AT(pt_regs, ARM_r0); AT(pt_regs, ARM_r7); AT(pt_regs, ARM_sp); AT(pt_regs, ARM_pc); AT(pt_regs, ARM_cpsr);
#elif defined(__x86_64__)
	N(c_int, PTRACE_SYSCALL); N(c_int, PTRACE_GETREGS); N(c_int, PTRACE_SETREGS);
	N(u64, __NR_setgroups); N(u64, __NR_setresgid); N(u64, __NR_setresuid);
	SIZE(user_regs_struct); AT(user_regs_struct, rax); AT(user_regs_struct, orig_rax); AT(user_regs_struct, rdi); AT(user_regs_struct, rsi);
	AT(user_regs_struct, rdx); AT(user_regs_struct, rip); AT(user_regs_struct, rsp);
#else
#error "numbers.c: no registers written here for this processor"
#endif
}
