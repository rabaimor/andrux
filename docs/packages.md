# Packages

Android's packages, built from source on the device itself for each system's own folders; started 2026-11-26, its goal settled 2026-11-27.

## 1. Three jobs

- A build system turns a recipe into a package.
- A package manager installs, upgrades and removes packages and records which file belongs to which.
- A local update decides what to rebuild and in what order, then has the build system build it and the manager install it.
- Some tools do all three, as Gentoo's portage; others one, as Arch's makepkg and pacman.

## 2. Decided

- The packages are Android's, not andrux's: every package builds from source on the device itself, for the folders that system names, wherever its `etc`, `lib`, `bin` and the rest are.
- What must be compiled in, not read at run time, is rebuilt by a local update, so no one has to host packages that match a system.
- An existing build system and package manager are the base, changed to do this, never one written from scratch.
- Building on a faster machine, and a repository of prebuilt packages for a default layout, are later options.
- Termux's recipes are the source of Android's patches for the programs they cover.
- Termux's prebuilt packages carry Termux's path, so each package is built again for its system's folders.
- Android tools that exist nowhere else as a maintained build, scanmem among them, ship as packages too.
- The base programs are static, so no package upgrade can break the way in: [layout](layout.md).
- The base is Termux's build system, in a copy of ours, with pacman as the manager, both run on the device itself; a local update over them decides what to rebuild and in what order.
- The builder and its recipes are a project of their own beside andrux, for any Android environment; andrux gives it andrux's layout.
