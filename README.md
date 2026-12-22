# andrux

Android, completed: a native Linux userland for rooted Android phones, built around Android's own system instead of beside it.
Started 2026-11-26.

**Not released yet.** The first real release, 1.0, is still ahead: there is nothing to install, and until then anything here can change. [Where it stands](#3-where-it-stands) is kept current.

## 1. What it is

- andrux lives in `/data/sysroot` on a rooted phone, outside any app.
- Its programs are built against Android's own C library, bionic, so they run beside Android's own tools and can load what Android loads, the phone's GPU drivers among it.
- Android's tools stay first-class commands: `input`, `screencap`, `wm`, `settings`, `am`.
- One system holds root, system, shell, every other Android user and users of your own, each with a home, entered from any root shell by the door, `enter`; `su`, `passwd` and `login` are busybox's own, started through a small root service, since `/data` allows no setuid program.
- No app is needed: any terminal emulator with a root shell is a way in, and ssh is a package its owner enables.

## 2. What it is not

- Not a Linux distribution run beside Android: no chroot, no container, no virtual machine.
- Not a replacement for Android's own tools.
- Not for unrooted phones.

## 3. Where it stands

<!-- tracker: a script makes this part, so a change made here by hand is overwritten -->
### Decided, newest first

- **2026-12-22:** Public from here on, ahead of the first release. No license yet, on purpose. The switch that stops and starts Android is `af`, two letters as Android's own `am` and `pm`.
- **2026-12-19:** The install ends with root alone, as Alpine's. One library and one program hold what Android forces, so a gap found later is one package's upgrade. Everything is built and tested with Android's own userspace stopped.
- **2026-12-16:** Alpine is the reference, apk the package manager, `/data/sysroot` the tree, Android 7 the oldest Android. The base's own program is one static file in Rust, and setuid is a service.
- **2026-12-15:** OpenSSH is a package, no part of the base. Passwords are real, every user locked until one is set. SELinux gets domains of its own.
- **2026-12-14:** dinit runs the services. The recipes are converted once and hosted, never converted on each phone.

Every decision, with what is still open: [direction](docs/direction.md).

### The way to 1.0: stage 0 of 5

As of 2026-12-22, of 38 steps: 3 done, 11 running with something left, 5 built, 9 decided, 2 being looked into, 8 open.
A check means nothing is left before 1.0; "runs" means tried on a real phone.

#### Stage 0: the base and its tools, 3 of 22 done

- [ ] **The tree**: one folder, `/data/sysroot`, laid out as Linux's own, every path compiled in. Runs on a phone since 2026-12-16; left: its SELinux labels.
- [x] **`bionicbox`**: the base's own program, one static file in Rust that holds what Android forces. Runs on a phone since 2026-12-16.
- [ ] **`enter`**: the one way in for every user, from any root shell. Runs on a phone since 2026-12-16; left: whom it enters while no user is taken.
- [ ] **The environment** of every session, built whole by Linux's standards and Android's own list. Runs on a phone since 2026-12-16; left: the time zone, set once at install.
- [ ] **`initrc`**: the start at boot. Runs on a phone since 2026-12-19; left: the file by which each root solution calls it.
- [ ] **`sud`**: setuid as a service, since Android's `/data` lets no program be setuid; the stock ones start as the kernel would start them. Runs on a phone since 2026-12-16; left: root solutions other than the one tried.
- [x] **`su` and `passwd`**: busybox's own, started through `sud`. Runs on a phone since 2026-12-16.
- [ ] **`login`**: busybox's own, for a terminal with no app behind it. Built 2026-12-16, not yet run on a phone.
- [ ] **Users**: every Android user, apps included, is a system account until someone takes it, with a shell and a password. Runs on a phone since 2026-12-16; left: who may open a connection while Android is stopped.
- [ ] **`libbionic-compat`**: the one library for everything Android's C library lacks, linked into every package. Runs on a phone since 2026-12-19; left: name lookups over a network of andrux's own.
- [x] **busybox**, static: the shell and the everyday tools. Runs on a phone since 2026-12-16.
- [ ] **dinit**, static: the service manager. Runs on a phone since 2026-12-16; left: its services, started by `initrc` on a phone.
- [ ] **SELinux**: sessions and services in domains of their own, in Fedora's shape. Decided 2026-12-15, still to do.
- [ ] **`af stop` and `af start`**: Android's own userspace stopped and started again, nothing written, Android back by itself after a set time. Runs on a phone since 2026-12-19; left: the phone's thermal limits while it is stopped.
- [ ] **A network of its own** while Android is stopped: Wi-Fi, an address, name lookups. Being looked into since 2026-12-19.
- [ ] **Android's killers**: what Android ends for memory, or along with an app, and what that does to andrux and to the apps beside it. Being looked into since 2026-12-22.
- [ ] **apk and abuild**: Alpine's package manager and builder, against Android's C library. Runs on a phone since 2026-12-19; left: taking the whole base away again, tried on a phone.
- [ ] **The recipes**: converted once from Termux's and our own from then on, 278 of 381 by script. Works since 2026-12-19; left: the rest, by hand.
- [ ] **The base as packages**, `base` naming them all, so `apk upgrade` brings it up to date. Built 2026-12-22, not yet run on a phone.
- [ ] **The installer**: each step one command, shown with what it must print and how it is undone. Built 2026-12-20, not yet run on a phone.
- [ ] **The release**: one folder, made by one script from the package repository. Built 2026-12-20, not yet run on a phone; left: the signing key.
- [ ] **The gate**: a dozen packages in their final form, run on the test phone with Android stopped, before all the others are built. Decided 2026-12-19, still to do.

#### Stage 1: the base alone, on phones, 0 of 6 done

- [ ] On the test phone, from the release alone. Decided 2026-12-19, still to do.
- [ ] On phones in daily use, beside what they run today. Decided 2026-12-20, still to do.
- [ ] Power: when the phone may sleep while andrux works. Not looked into yet.
- [ ] Sound and shared storage for a plain user. Not looked into yet.
- [ ] Logs and timed jobs. Not decided yet.
- [ ] The base upgrading itself while it runs. Not looked into yet.

#### Stage 2: the first packages, 0 of 2 done

- [ ] The everyday tools in their final form, the phones living from the new tree alone. Decided 2026-12-19, still to do.
- [ ] **OpenSSH**, stock, for whoever installs it. Built 2026-12-19, not yet run on a phone.

#### Stage 3: programs of our own, 0 of 1 done

- [ ] Android tools with no maintained build anywhere else, scanmem among them. Decided 2026-12-14, still to do.

#### Stage 4: every package, 0 of 2 done

- [ ] All the recipes, for aarch64, armv7 and x86_64. Decided 2026-12-14, still to do.
- [ ] **The recommended logins**, an opt-in: Linux-PAM, util-linux's `su`, OpenDoas, shadow. Decided 2026-12-16, still to do.

#### Stage 5: the release itself, 0 of 5 done

- [ ] A home for the packages and the releases. Not decided yet.
- [ ] How the first download is trusted. Not decided yet.
- [ ] Version numbers. Not decided yet.
- [ ] Tests on every Android from 7 up, on other makers' phones and under other root solutions. Not looked into yet.
- [ ] The documentation, complete. Decided 2026-12-19, still to do.

#### After 1.0

- A guide to putting the system in place by hand, command by command.
- Android left stopped for good, as an option: the phone as a server.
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

Not yet: no release is out. The `install` at the top of this repository belongs to an earlier trial, whose packages were never published, and is of no use without them. What it will be:

- One folder, copied to the phone by adb or any other way, and one script in it, run as root from any root shell, at your own responsibility.
- Each step is one command, shown as it runs; a step that prints anything else than it must stops the script, which then offers to take back every step done. `--walk` waits for your Enter at each step, `--guide` only shows them.
- It asks for root's password and whether to take a user, as Alpine's `setup-alpine` does.
- It makes `/data/sysroot` and nothing else on storage; `--undo` takes it away again.
- Its sources and how it is made: [installer](installer/README.md).

## 6. Documents

- [Direction](docs/direction.md): every decision so far, and what is open.
- [Layout](docs/layout.md): the tree under `/data/sysroot`.
- [Users](docs/users.md): which user to choose: every Android user, andrux's homes, and the suggested one, `sys`.
- [bionicbox](docs/bionicbox.md): the base's own program, its commands and how each is proven.
- [su](docs/su.md): how `su` works where `/data` allows no setuid program.
- [Configuration](docs/config.md): every value andrux reads, and a user's shell.
- [Packages](docs/packages.md): building from source, base and packages.
- [Services](docs/services.md): the service manager.
- [Prior art](docs/prior-art.md): what exists, and how andrux differs.
