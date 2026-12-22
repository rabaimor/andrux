/* names.c: program_invocation_name and program_invocation_short_name, the
 * name a program was started by, whole and past its last slash, which glibc
 * and musl keep and bionic has at no level; and getprogname, bionic's own,
 * which is the short name on Linux and new Androids and the whole one on 7,
 * where a program that acts by its name, as mandoc does called man, took
 * itself for another. */
#include "compat.h"

EXPORT char *program_invocation_name = "", *program_invocation_short_name = "";

/* Android gives a library's constructor the program's arguments from 8 on;
 * before, it gives nothing, and what stands in their place is told from them
 * by the environment, which follows them in memory, and never read. Then
 * bionic's own copy, which is the whole name there. */
__attribute__((constructor)) static void names(int argc, char **argv)
{
	char *slash;

	program_invocation_name = (uintptr_t)argv + (argc + 1L) * sizeof *argv == (uintptr_t)environ && argc > 0 ?
		argv[0] : (char *)getprogname();
	slash = strrchr(program_invocation_name, '/');
	program_invocation_short_name = slash ? slash + 1 : program_invocation_name;
	if (strchr(getprogname(), '/'))
		setprogname(getprogname());
}
