/* compat-calls.c: each call the compat library, libbionic-compat, gives or
 * changes, tried once for what a Linux program expects of it; built and run
 * by compat-calls.sh, as root on a system of andrux's own, whose sh and tmp
 * it uses. Prints each call that fails, then the count; ends with 1 when one
 * did. The names and numbers of users have a test of their own, pwd-rule.sh. */
#include "compat-calls.h"

static int tried, failed;
void say(int ok, const char *file, int line, const char *what)
{
	tried++;
	if (!ok)
		failed++, printf("FAIL %s line %d: %s (errno %d)\n", file, line, what, errno);
}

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
	T(CHILD(f = fopen("/dev/null", "r"); close(fileno(f)); fclose(f); _exit(7)) == 7);
	setpwent(), setgrent();
	T(getpwent() && getgrent());
	while (getpwent() || getgrent()) {}
	T(!getpwent() && !getgrent());
	endpwent(), endgrent();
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
	T(S(gettext("word"), "word") && S(ngettext("one", "more", 2), "more") && S(textdomain(0), "messages"));
	T(catopen("x", 0) == (nl_catd)-1);
	T(exp10(3) == 1000 && fabsf(pow10f(-1) - 0.1f) < 1e-7f && exp10l(2) == 100);
	T(fmtmsg(MM_PRINT, "", MM_NOSEV, "", "", "") != MM_NOTOK);
}

/* where a pattern matches in S: its first and last place as FROM * 100 + TO,
 * -1 where it doesn't, -2 where the pattern is refused */
static int at(const char *re, int flags, const char *s)
{
	regex_t r;
	regmatch_t m[1];
	int n;

	if (regcomp(&r, re, flags))
		return -2;
	n = regexec(&r, s, 1, m, 0) ? -1 : (int)(m[0].rm_so * 100 + m[0].rm_eo);
	regfree(&r);
	return n;
}

static void patterns(void)
{
	char s[64];
	regex_t r;

	T(at("a\\|b", 0, "xb") == 102 && at("a\\+", 0, "xaaa") == 104 && at("ba\\?c", 0, "xbc") == 103);
	T(at("\\w\\w*", 0, "- ab_1 ") == 206 && at("\\bfoo\\b", 0, "afoo foo") == 508 && at("\\<foo\\>", 0, "afoo foo") == 508);
	T(at("(a|b)+", REG_EXTENDED, "xabz") == 103 && at("\\(a*\\)b\\1", 0, "aabaa") == 5 && at("a\\{2,3\\}", 0, "aaaa") == 3);
	T(at("a.c", REG_NEWLINE, "a\nc") == -1 && at("[z-a]", 0, "") == -2);
	T(regcomp(&r, "(", REG_EXTENDED) == REG_EPAREN && regerror(REG_EPAREN, 0, s, sizeof s) == strlen(s) + 1 && S(s, "Missing ')'"));
	/* a letter is one letter, and a byte is one under LC_ALL=C alone */
	T(at("^.$", 0, "\u00e1") == 2 && at("\u00c1", REG_ICASE, "x\u00e1") == 103 && at("^[[:alpha:]]$", 0, "\u0151") == 2);
	T(at("x.y", 0, "x\xe9y") == -1);
	setlocale(LC_ALL, "C");
	T(at("x.y", 0, "\xe9x\xe9y") == 104 && at("\xe9y", 0, "x\xe9y") == 103 && at("^..$", 0, "\u00e1") == 2);
	setlocale(LC_ALL, "C.UTF-8");
#if defined(REG_STARTEND) || defined(REG_PEND) || defined(REG_NOSPEC)
	T(!"a flag of bionic's own that the matcher doesn't know");
#endif
}

/* a catalog of two texts, one with its plural, as msgfmt writes it */
static void catalog(const char *path)
{
	static const char text[] = "\0one\0more\0word\0"
		"Plural-Forms: nplurals=2; plural=(n > 2);\n\0" "egy\0sok\0sz\u00f3";
	enum { AT = 28 + 48, HEAD = AT + 15, LINE = 42 };
	const unsigned head[] = { 0x950412de, 0, 3, 28, 52, 0, 0,
		0, AT, 8, AT + 1, 4, AT + 10, LINE, HEAD, 7, HEAD + LINE + 1, 4, HEAD + LINE + 9 };
	FILE *f = fopen(path, "w");

	fwrite(head, sizeof head, 1, f);
	fwrite(text, sizeof text, 1, f);
	fclose(f);
}

/* musl's reader: the language by its name, its region and codeset dropped,
 * nothing read before setlocale nor in C, and a missing text as it stands */
static void translations(void)
{
	T(S(textdomain("d"), "d") && S(bindtextdomain("d", P_tmpdir "/po"), P_tmpdir "/po") && S(bindtextdomain("d", 0), P_tmpdir "/po"));
	mkdir(P_tmpdir "/po", 0755), mkdir(P_tmpdir "/po/hu", 0755), mkdir(P_tmpdir "/po/hu/LC_MESSAGES", 0755);
	catalog(P_tmpdir "/po/hu/LC_MESSAGES/d.mo");
	T(S(gettext("word"), "word"));
	setenv("LANG", "hu_HU.UTF-8", 1);
	T(setlocale(LC_ALL, "") && S(gettext("word"), "sz\u00f3") && S(dgettext("d", "word"), "sz\u00f3") && S(gettext("none"), "none"));
	T(S(ngettext("one", "more", 2), "egy") && S(ngettext("one", "more", 3), "sok") && S(gettext("one"), "egy"));
	T(S(dgettext("other", "word"), "word") && S(dcgettext("d", "word", LC_TIME), "word"));
	T(setlocale(LC_MESSAGES, "C") && S(gettext("word"), "word") && S(ngettext("one", "more", 2), "more"));
	T(setlocale(LC_MESSAGES, "hu") && S(gettext("word"), "sz\u00f3") && setlocale(LC_ALL, "de_DE") && S(gettext("word"), "word"));
	T(S(bind_textdomain_codeset("d", "UTF-8"), "UTF-8") && !bind_textdomain_codeset("d", "ISO-8859-2"));
	unlink(P_tmpdir "/po/hu/LC_MESSAGES/d.mo");
	setlocale(LC_ALL, "C.UTF-8");
	unsetenv("LANG");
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

int main(int argc, char **argv)
{
	(void)argc;
	if (getenv("AGAIN"))
		return 7;
	setvbuf(stdout, 0, _IOLBF, 0);
	rights(), shell(), files(), streams(), text(), patterns(), translations(), languages(), system_calls(argv);
	printf("%d tried, %d failed\n", tried, failed);
	return !!failed;
}
