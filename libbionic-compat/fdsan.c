/* fdsan.c: a file closed by its number while a stream or a folder still holds
 * it, which on Linux is an error the second close returns at most. From
 * Android 11 on bionic ends the program there (fdsan); its own call turns
 * that off as the library is loaded, before the program starts. Weak, as
 * bionic has it from Android 10 on. */
#include "compat.h"

extern int android_fdsan_set_error_level(int) __attribute__((__weak__));

/* named, so that wrap.flags can pull it into a static program */
__attribute__((__constructor__, __visibility__("hidden"))) void __bionic_compat_no_fdsan(void)
{
	if (android_fdsan_set_error_level)
		android_fdsan_set_error_level(0);
}
