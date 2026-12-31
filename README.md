# andrux

Android, completed: a native Linux userland for rooted Android phones, built around Android's own system instead of beside it.
Started 2026-11-26.

**Not released yet.** The first real release, 1.0, is still ahead: there is nothing to install, and until then anything here can change. [Where it stands](#3-where-it-stands) is kept current.

## 1. What it is

- andrux lives in `/data/sysroot` on a rooted phone, outside any app.
- Its programs are built against Android's own C library, bionic, so they run beside Android's own tools and can load what Android loads, the phone's GPU drivers among it.
- Android's tools stay first-class commands: `input`, `screencap`, `wm`, `settings`, `am`.
- One system holds root, system, shell, every other Android user and users of your own, each with a home, entered from any root shell by the door, `enter`.
- No app is needed: any terminal emulator with a root shell is a way in, and ssh is a package its owner enables.
- Android's own side can be stopped and brought back without a reboot, by `af stop` and `af start`: andrux goes on meanwhile, the memory it held is free, and adb stays a way in.

## 2. What it is not

- Not a Linux distribution run beside Android: no chroot, no container, no virtual machine.
- Not a replacement for Android's own tools.
- Not for unrooted phones.

## 3. Where it stands

<!-- tracker: a script makes this part, so a change made here by hand is overwritten -->
### Decided, newest first

- **2026-12-22:** andrux is public, ahead of its first release. It has no license yet, on purpose. The command that stops and starts Android's own side is `af`, two letters as Android's own `am` and `pm`. A limit on the memory andrux may use comes as a setting, off as shipped. `enter` with no name enters root, until its owner names someone else.
- **2026-12-19:** A new install has one user in use, root, as Alpine's; any other is taken when its owner asks. What Android makes necessary stands in one library, `libbionic-compat`, and one program, `bionicbox`, so what turns out missing later is one package's upgrade, never a rebuild of all. Everything is built and tested with Android's own side stopped, so nothing leans on it.
- **2026-12-16:** Alpine is the reference, apk the package manager, `/data/sysroot` the tree, Android 7 the oldest Android. The base's own program is one static file in Rust, and setuid is a service.
- **2026-12-15:** OpenSSH is a package, no part of the base. Passwords are real, every user locked until one is set. SELinux gets domains of its own.
- **2026-12-14:** dinit runs the services. The recipes are converted once and hosted, never converted on each phone.

Every decision, with what is still open: [direction](docs/direction.md).

### The way to 1.0: stages 0 to 5, now in stage 0

As of 2026-12-31, of 49 steps: 27 done, 4 under way, 5 built and not yet run, 8 decided, 1 being looked into, 4 open.
A check means it runs on a real phone; what is still missing is a step of its own.

#### Stage 0: the base and its tools, 25 of 30 done

- [x] **The tree**: one folder, `/data/sysroot`, laid out as Linux's own, every path compiled in. Runs on a phone since 2026-12-16.
- [x] **`bionicbox`**: the base's own program, one static file in Rust; `enter`, `initrc`, `sud` and `af` are its commands. Runs on a phone since 2026-12-16.
- [x] **`enter`**: the one way in for every user, from any root shell. Runs on a phone since 2026-12-16.
- [x] `enter` alone enters root, until a line in `etc/enter.conf` names someone else. Runs on a phone since 2026-12-22.
- [x] **The environment** of every session, built whole: Linux's variables by its standards, Android's own by the list in its source. Runs on a phone since 2026-12-16.
- [ ] The time zone, set once at install. Decided 2026-12-15, still to do.
- [x] **`initrc`**: what starts everything, by hand or at each boot. Runs on a phone since 2026-12-19.
- [x] **The boot**: the file by which each root solution calls `initrc`. Runs on a phone since 2026-12-30.
- [x] **`su` and `passwd`**, busybox's own, started by **`sud`**: Android's `/data` lets no program be setuid, so a small root service starts them as the kernel would. Runs on a phone since 2026-12-16.
- [x] A shell from `su` with a terminal of its own, so Ctrl+Z, `fg` and ssh's password prompt work in it. Runs on a phone since 2026-12-22.
- [x] **`login`**, busybox's own, for a terminal with no app behind it. Runs on a phone since 2026-12-22.
- [x] **Users**: every Android user, apps included, is a locked system account until its owner takes it, by giving it a shell and a password. Runs on a phone since 2026-12-16.
- [x] A new user of one's own name, whose network Android does not cut when the phone sleeps or saves battery. Runs on a phone since 2026-12-22.
- [x] **`libbionic-compat`**: the one library for what Android's C library lacks, linked into every package. Runs on a phone since 2026-12-19.
- [x] **busybox**, static: the shell and the everyday tools. Runs on a phone since 2026-12-16.
- [x] **dinit**, static: the service manager. Runs on a phone since 2026-12-16.
- [ ] **SELinux**: sessions and services in domains of their own, as on Fedora, in place of the root solution's. Decided 2026-12-15, still to do.
- [x] **`af stop` and `af start`**: Android's own side, its apps and its screen, stopped and brought back without a reboot. Runs on a phone since 2026-12-19.
- [x] What stays of Android is its owner's list, `etc/solo.conf`: five services, each with what breaks without it. Runs on a phone since 2026-12-23.
- [x] **A network of its own** while Android is stopped, a service its owner turns on once: Wi-Fi 13 seconds after `af stop`, gone before Android returns. Runs on a phone since 2026-12-22.
- [x] **Android's killers**: all that can reach andrux, each tried on a phone. A service with a user number under 10000 is safe, unless it has a file open in `/sdcard`: Android ends that one as it starts, and `af stop` names it. Works since 2026-12-22.
- [x] **A limit on andrux's memory**, one value its owner sets, off as shipped: a job past it is ended by the kernel, where Android would close the apps instead. Runs on a phone since 2026-12-22.
- [ ] **Services asked to stop in order** when the phone restarts or goes off, as on Linux, from Android 8 on. Built 2026-12-22, not yet run on a phone; left: a phone's own restart.
- [x] **apk and abuild**: Alpine's package manager and builder, against Android's C library. Runs on a phone since 2026-12-19.
- [ ] **The recipes**, how each package is built, 450 now: after Alpine's, or converted from Termux's. Works since 2026-12-19; left: more programs.
- [x] **The base as packages**, `base` naming them all, so `apk upgrade` brings it up to date. Runs on a phone since 2026-12-22.
- [x] **The installer**: each step one command, shown with what it must print and how it is undone. Runs on a phone since 2026-12-22.
- [x] **The release**: one folder, made by one script from the package repository. Runs on a phone since 2026-12-22.
- [ ] The key that signs the packages. Decided 2026-12-16, still to do.
- [x] **The gate**: a dozen typical packages, as they will ship, run on the test phone with Android stopped. Runs on a phone since 2026-12-23.

#### Stage 1: the base alone, on phones, 1 of 8 done

- [ ] The base put on the test phone by the release alone, and taken away again. Decided 2026-12-19, still to do.
- [ ] The base on phones in daily use, beside what they run today. Decided 2026-12-20, still to do.
- [ ] **The base for 32-bit phones**, armv7, tried whole on a phone. Runs on a phone since 2026-12-22; left: one whose kernel is 32-bit too.
- [ ] **The base on older phones**, Android 7 to 9, Linux from 3.10, whole in an emulator. Built 2026-12-22, not yet run on a phone; left: one that old.
- [x] Sleep stays Android's own; a packet wakes the phone. Runs on a phone since 2026-12-30.
- [ ] Sound and shared storage for a plain user. Being looked into since 2026-12-22.
- [ ] Logs and timed jobs. Built 2026-12-24, not yet run on a phone.
- [ ] **The phone builds its own packages**, for its owner's folders. Runs on a phone since 2026-12-30; left: by `apk add`.

#### Stage 2: the first packages, 0 of 3 done

- [ ] The everyday tools, built as they will ship; the phones in daily use move to andrux for good. Decided 2026-12-19, still to do.
- [ ] **OpenSSH**, stock, for whoever installs it. Built 2026-12-19, not yet run on a phone.
- [ ] **iwd**, a smaller Wi-Fi program, patched to do its own crypto, which phones' kernels lack. Runs on a phone since 2026-12-22; left: its offer upstream.

#### Stage 3: programs of our own, 1 of 1 done

- [x] Android tools nobody else still builds, scanmem among them. Runs on a phone since 2026-12-24.

#### Stage 4: every package, 0 of 2 done

- [ ] **All of them**, 1,690 packages for aarch64, clang, go, java, rust included. Built 2026-12-22, not yet run on a phone; left: armv7, x86_64.
- [ ] **The recommended logins**, an opt-in: Linux-PAM, util-linux's `su`, OpenDoas, shadow. Decided 2026-12-16, still to do; left: the middle two.

#### Stage 5: the release itself, 0 of 5 done

- [ ] A home for the packages and the releases. Not decided yet.
- [ ] How the first download is trusted. Not decided yet.
- [ ] Version numbers. Not decided yet.
- [ ] Tests on every Android from 7 up, on other makers' phones, and under APatch, the root solution not tried yet. Not looked into yet.
- [ ] The documentation, complete. Decided 2026-12-19, still to do.

#### After 1.0

- A guide to putting the system in place by hand, command by command.
- Mobile data, sound, Bluetooth and the screen with Android left stopped for good.
- A console of its own on the phone's screen, with no app.
- Modules for the phone's own kernel, as an option.
<!-- /tracker -->

## 4. Principles

- The user's choice comes first, then faithfulness, then minimalism: a small base, and everything beyond it an opt-in.
- As on a regular Linux distribution, Alpine the reference: stock programs, stock configuration, a service installed but not started until its owner enables it.
- What Android forces is fixed once, below the packages, never patched in each of them.
- Every opinionated choice is a value you can change, in one place.
- A standard name only on a tool that keeps that name's promise.
- Everything is built from source by recipes of our own; recipes and built packages will be offered side by side, under the same names, so anyone can switch between them.

## 5. Installing

Not for everyone yet: `install` is the newest, but nothing makes its packages on your phone so far. What it does:

- One script, run as root, at your own responsibility: `sh install --packages <folder>`, packages built from [the recipes](../../../andrux-aports). Building them on the phone comes next, as the default.
- A step that prints anything else than it must stops it, and it offers the way back. `--walk` waits for your Enter at each step, `--guide` only shows them.
- It asks for root's password, and whether you want a user besides root, no unless you say so, as Alpine's `setup-alpine` does.
- It makes `/data/sysroot` and nothing else on storage; `--undo` takes it away again.
- Its sources: [installer](installer/README.md).

## 6. Documents

- [Layout](docs/layout.md): the tree under `/data/sysroot`.
- [Phones](docs/phones.md): what to do first.
- The wiki: [which user is the best pick for me?](wiki/which-user.md), and [a user of your own name](wiki/android-users.md).
- [Every Android user](docs/users.md): what each one's number gives.
- [bionicbox](docs/bionicbox.md): the base's own program, its commands and how each is proven.
- [su](docs/su.md): how `su` works where `/data` allows no setuid program.
- [Configuration](docs/config.md): every value andrux reads, and a user's shell.
- [Packages](docs/packages.md): building from source, base and packages.
- [Services](docs/services.md): the service manager.
- [Prior art](docs/prior-art.md): what exists, and how andrux differs.
