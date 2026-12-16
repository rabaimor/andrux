# andrux

Android, completed: a native Linux userland for rooted Android phones, built around Android's own system instead of beside it.
Status: early: the installer puts the base on a rooted phone, at your own responsibility; started 2026-11-26.

## 1. What it is

- andrux lives in `/data/sysroot` on a rooted phone, outside any app.
- Its programs are built against Android's own C library, bionic, so they run beside Android's own tools and can load what Android loads, the phone's GPU drivers among it.
- Android's tools stay first-class commands: `input`, `screencap`, `wm`, `settings`, `am`.
- One system holds root, system, shell, every other Android user and users of your own, each with a home, entered from any root shell by `su` or the door; `su` from one user to another comes once OpenSSH is in the release.
- No app is needed: any terminal emulator with a root shell is a way in, and ssh will be one once OpenSSH is in the release.

## 2. What it is not

- Not a Linux distribution run beside Android: no chroot, no container, no virtual machine.
- Not a replacement for Android's own tools.
- Not for unrooted phones.

## 3. Principles

- Every opinionated choice is a value you can change, in one place.
- A standard name only on a tool that keeps that name's promise.
- Source first: every package builds with your own path; prebuilt packages are a later option.

## 4. Installing

At your own responsibility: it runs as root on your phone.
The release is a folder: `install` with a folder a processor beside it, `aarch64`, `armv7h` and `x86_64`, each with pacman and the base's packages. From a computer with adb, a folder for it, then the release's contents:

```sh
adb -s <serial> shell mkdir /data/local/tmp/andrux-release
```

```sh
adb -s <serial> push <release>/. /data/local/tmp/andrux-release/
```

Then, in any root shell on the phone, each step shown and run on your Enter:

```sh
sh /data/local/tmp/andrux-release/install --walk
```

- It makes `/data/sysroot` and nothing else, and reads before its first write that it runs as root in Android's own view of the mounts.
- A step that shows anything else than it must stops it, and it offers to take back every step done.
- `sh /data/local/tmp/andrux-release/install --undo` takes away whatever a run of it left, once a read shows nothing else is there.
- Its sources and how it is made: [installer](installer/README.md).

## 5. Documents

- [Direction](docs/direction.md): every decision so far, and what is open.
- [Layout](docs/layout.md): the tree under `/data/sysroot`.
- [Users](docs/users.md): which user to choose: every Android user, andrux's homes, and the default, `bin`.
- [su](docs/su.md): why `su` is andrux's own.
- [Configuration](docs/config.md): every value andrux reads, and a user's shell.
- [Packages](docs/packages.md): building from source, base and packages.
- [Services](docs/services.md): the service manager.
- [Prior art](docs/prior-art.md): what exists, and how andrux differs.
