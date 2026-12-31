# Phones: what stands in the way, and what to do first

The installer tries your phone before its first step, by `initrc --check`, and stops when something could not work. This page says what to do about each of its answers. Nothing is on the phone yet at that point, so do what it says, then start the installer again.

- [This phone's Android is too old](#this-phones-android-is-too-old)
- [Root can't run programs from /data](#root-cant-run-programs-from-data)
- [A user's su, passwd and doas can't work](#a-users-su-passwd-and-doas-cant-work)

## This phone's Android is too old

The packages are built for Android 7 and newer. An older phone needs a newer Android first, its maker's or a custom one.

## Root can't run programs from /data

The whole system lies under `/data`, so root has to be able to start programs there. A root solution's own `su` gives such a root; a shell that is root only by number, held back by SELinux, does not. Start the installer from your root app's `su`, and see that the app allows the shell you use.

## A user's su, passwd and doas can't work

A program such as `su` is started by a user and runs with root's rights. Some makers' kernels hold a guard that refuses such a program every file under `/data`, or ends it.

- **Samsung, DEFEX.** With the bootloader unlocked and a kernel of your own, it is usually off. With root loaded into Samsung's own kernel, the root solution has to tell the guard to let its programs through. Root My Galaxy's KernelSU does so for programs whose real user is root; for `su` it takes the change of [this pull request](https://github.com/rushiranpise/Root-My-Galaxy-Payloads/pull/35).

andrux holds no workaround for one phone's guard: root that its kernel still holds back is finished by the root solution, where one fix serves every program.

To install without that part, add `--anyway`: root's own logins and the services work, and no user can go up to root until the guard lets it.
