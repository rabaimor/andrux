/* libm.h: put ahead of bionic's libm files the recipe compiles (-include):
 * every call complex.h declares is exported, as libm's own version script
 * does, and nothing else of those files, the library being built with
 * hidden visibility. Never installed. */
#pragma GCC visibility push(default)
#include <complex.h>
#pragma GCC visibility pop
