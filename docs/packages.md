# Packages

Android's packages, built from source against bionic; started 2026-11-26, its goal settled 2026-11-27; rewritten 2026-12-16 for hosted recipes (2026-12-14) and apk (2026-12-16).

## 1. Three jobs

- A build system turns a recipe into a package.
- A package manager installs, upgrades and removes packages and records which file belongs to which.
- A local update decides what to rebuild and in what order, then has the build system build it and the manager install it.
- Some tools do all three, as Gentoo's portage; others one, as Alpine's abuild and apk, or Arch's makepkg and pacman.

## 2. Decided

- The packages are Android's, not andrux's: every program is built against bionic, Android's own C library, musl only for a program that exists for nothing else.
- The manager is apk and the builder abuild, Alpine's, in place of pacman and makepkg (2026-12-16 06:33); apk 3.0.12 links fully static against bionic with no patch (measured).
- The recipes are ours and hosted: Termux's converted once and checked, then kept as our own, with Termux an upstream we watch; a conversion on each phone would pay only if it never failed. Termux's recipes stay the source of Android's patches for the programs they cover, and a Termux patch is kept only where Android forces it.
- Two repositories with the same package names, one of sources and one of built packages, so anyone can switch between fast and flexible.
- The phone builds: installing and updating compile there, in a temporary build environment, from the public recipes; a folder of built packages, or a repository of them, is an option beside it (2026-11-26, 2026-12-30). Not built yet: today the packages are cross-built on a PC.
- Every package is built from source; what must be compiled in, not read at run time, is rebuilt by a local update for a system with other folders.
- Android tools that exist nowhere else as a maintained build, scanmem among them, ship as packages too.
- The base programs are static, so no package upgrade can break the way in: [layout](layout.md).
- Static libraries are dropped from packages unless a package opts in to ship its own.
- The builder and its recipes are a project of their own beside andrux, for any Android environment; andrux gives it andrux's layout.

## 3. Open

- From apk's measurement: one layout patch for apk's config path, its `force-no-chroot`, and how install scripts run with no chroot.
- The preset's form under apk: a meta package, a `world` file, or the installer's list.
- Signing the repository, and how a phone first trusts its key.
