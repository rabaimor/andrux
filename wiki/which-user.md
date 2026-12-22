# Which user is the best pick for me?

andrux, a Linux system that runs beside Android on a rooted phone ([what it is](../README.md)), installs with `root` alone and asks whether you want a user besides it.
This page is for whoever stands there as root and wonders whom to take: what each pick gives, what it costs, how to take it, and how to change your mind; started 2026-12-22.
Why take one at all: as on any Linux, what goes wrong as root can reach the whole phone, and as a user mostly that user's own files.
All 120 users Android defines, in one table: [Every Android user](../docs/users.md).
Each claim says how it is known: **measured** on a phone or in Google's Android emulator, **read** in Android's source code, or **inferred**, concluded from those two; [section 9](#9-how-this-was-checked) names the phones, the emulator and the versions.

- [1. The short answer](#1-the-short-answer)
- [2. What every pick has in common](#2-what-every-pick-has-in-common)
- [3. sys, and why it is suggested](#3-sys-and-why-it-is-suggested)
- [4. The picks with a power of their own](#4-the-picks-with-a-power-of-their-own)
- [5. One more power by a group](#5-one-more-power-by-a-group)
- [6. A user of your own name](#6-a-user-of-your-own-name)
- [7. Taking one, and changing your mind](#7-taking-one-and-changing-your-mind)
- [8. What is still open](#8-what-is-still-open)
- [9. How this was checked](#9-how-this-was-checked)

## 1. The short answer

| What you want | Take |
|---|---|
| a plain Linux user | `sys`, the one andrux suggests: [section 3](#3-sys-and-why-it-is-suggested) |
| your own name | a new user: [section 6](#6-a-user-of-your-own-name) |
| everything adb, Android's own debugging tool, can do without root | `shell` |
| screenshots and the display | `graphics` |
| sound, played, recorded and routed | `audioserver`, which has no network |
| the camera | `cameraserver`, which has no network |
| one app's files, and the phone as that app sees it | the app's own user |
| one more power and nothing else | the user you have, and a group: [section 5](#5-one-more-power-by-a-group) |
| no other user at all | stay `root`, where the install leaves you |

- The lines to type: [section 7](#7-taking-one-and-changing-your-mind).
- What `shell`, `graphics`, `audioserver`, `cameraserver` and an app's own user give and cost: [section 4](#4-the-picks-with-a-power-of-their-own).
- **Never `system`:** nearly every check in Android passes for its number, 1000, as for root's, and the heart of Android itself runs as it, **read**.
- Undecided? Take `sys`, and add a group the day you need one.
  Moving to another user later is a copy of your home.

## 2. What every pick has in common

- Each has a home, a shell and a password, and runs every program of andrux's.
- **Each needs the group `inet`,** one of the lines you type to take it: without it no host name resolves, **measured**.
- **Android goes by the number, and what counts is whether it is under 10000.**
  Under it Android sees a part of its own system: it never cuts your network because the phone sleeps or saves battery, and it shows you every installed app, **measured**.
  From 10000 up it sees an app, and holds you back as one: [what that means](android-users.md#1-what-you-get-and-what-you-dont).
- **A power that comes with a number is held by every program you run,** and the number is shared with whatever of Android's runs as it.
  To the kernel your programs and Android's are then one user's, so either can end the other's, **inferred**.
- **Sound:** on Android 14 every number plays, **measured**.
  On Android 16, since its update QPR2, a number with no app plays nothing, **measured** for one; `root`, `system`, `shell`, `media`, `audioserver` and `cameraserver` are the exceptions, **read**: [the code](../docs/users.md#1-what-a-user-is-on-android).
- **Shared storage:** `/sdcard` opens for `root`, `system`, `shell` and apps alone; the folder behind it, `/data/media/0`, opens for whoever is in the group `media_rw`, **measured**.
- **`audioserver` and `cameraserver` have no network at all,** awake or asleep: Android's own list of what its users may do leaves out the internet for those two, so the kernel refuses them every connection, to 127.0.0.1 too, **measured** on Android 16 and 17, **read** for 14.
- **Android 17 closes the local network,** the other machines on your Wi-Fi, to every pick but `root`, `shell` and an app that was given the permission for it, **measured**; what opens it for the others is not built yet: [Android 17](android-users.md#5-android-17-and-the-local-network).

## 3. sys, and why it is suggested

- **Nothing runs as it and nothing trusts it.**
  No program of Android's ran as 3 on the three phones looked at, **measured**, and no check in Android's code asks for it, **read**.
  So by itself it reaches no shared storage, no other program's log, no screenshot and no key press, and sees no other program in `ps`, **measured**; on Android 16 QPR2 it plays no sound, **inferred**.
- **3 has the same name everywhere:** it is `sys` on Android, on Debian and, as a group, on Arch Linux and Alpine, which have no user 3; **measured** on Arch Linux, **read** for the others.
  So a file copied with its numbers, as `tar` can, never shows another name for 3, at most the bare number.
  1 and 2 trade places: `bin` is 1 and `daemon` 2 on Arch Linux and Alpine, and the other way round on Android and Debian.
- **No file of a maker's can rename it:** Android's C library has its name built in, **read**.
  Android keeps it, with `daemon` and `bin`, "for tests like LTP", the Linux Test Project, which expects the classic accounts to exist, **read** in `android_filesystem_config.h`.
- **Its price:** Android has the name from version 14 on, **read**.
  Before that, Android's own tools show a bare 3 where andrux's show `sys`, **inferred**.

**Others as free as it,** each with what speaks against it:

- `bin`, 2, has its name from Android 9 on, so it is the one to weigh on Android 9 to 13; the same number is `daemon` on Arch Linux and Alpine.
- `daemon`, 1, has its name from Android 9 on too, but some Linux programs still run as it.
  `at`, the scheduler of one-off jobs, installs itself setuid to it by default, **read**: it runs as `daemon` whoever starts it, so a fault in it would reach the files of whoever is logged in as `daemon`, **inferred**.
- `compass`, 1008, has its name on every Android since 1.6, so it is the one for a phone older than Android 9.
  Android's device rules gave it sensor devices up to Android 9, **read**, and a maker's still could, **inferred**.
- **A free low number, such as 4,** has no name in Android's own tools, **measured**, and is not free for good: Android took 1 and 2 in version 9 and 3 in 14, **read**.
- **A number from 5000 to 5999** is the makers' own: on two Samsung phones theirs ran from 5003 to 5678, **measured**.

**What would change the suggestion:** a phone where a program of Android's runs as 3 or a file of its belongs to 3, or a program that refuses to run as it.

## 4. The picks with a power of their own

### shell, 2000

- **Gives** what `adb shell` can do: install, disable and clear apps (`pm`), start them (`am`), send key presses and taps (`input`), take screenshots (`screencap`), change every setting, open `/sdcard`.
- **Shares its number with** every `adb shell` session and two to four services of Android's.
- **A mistake** can uninstall, disable or clear your apps; it can't touch root's files.
- **Known:** a key press, a screenshot, a setting, the apps' list and `/sdcard` **measured** on Android 14, the rest **read**.

### graphics, 1003

- **Gives** screenshots, by Android's own `screencap`, a mirror of any display, and its brightness, with no permission asked.
- **Shares its number with** the boot animation alone, which ends once the phone is up.
- **A mistake:** any program of yours can take a screenshot unasked, or blank or tint the screen.
- **Known:** the screenshot **measured** on Android 14, the rest **read**, the mistake **inferred**.

### audioserver, 1041

- **Gives** sound with no app: playing, recording the microphone, capturing what other apps play, choosing the output.
- **Has no network,** not even 127.0.0.1: [section 2](#2-what-every-pick-has-in-common).
- **Shares its number with** Android's sound server and the maker's sound drivers.
- **A mistake:** a stray `kill -9 -1`, which ends every program its user may end, stops the phone's sound and calls until Android has started them again; and any program of yours can record the microphone unasked.
- **Known:** playing **measured** on Android 14, where every number plays; the rest **read**, the mistake **inferred**.

### cameraserver, 1047

- **Gives** the camera's own devices, sound with no app, and the right to change what other apps are allowed to do.
- **Has no network,** not even 127.0.0.1: [section 2](#2-what-every-pick-has-in-common).
- **Shares its number with** the camera service and the maker's camera programs.
- **A mistake** can stop every camera app until Android has started the service again, or change what an app may do.
- **Known:** that it owns the devices **measured** on Android 16, the rest **read**, the mistake **inferred**; no picture has been taken as it.

### An app's own user, 10000 and up

- **Gives** that app's files in `/data/data`, and `/sdcard` as that app sees it.
  `stat -c %U /data/data/<package>` prints its name, `u0_a` and a number.
- **Shares its number with** the app: what one of the two writes, the other can read and change.
- **A mistake** can spoil the app's own data.
- **What it costs besides:** its network goes whenever Android holds that app back, and on a Samsung phone a program of yours is killed once one thread of it has kept a core busy for about 2 hours; on Samsung's Android 14, One UI 6.1, so is one that holds over 500 MB of memory, more on bigger phones, once the phone has lain unused for long.
- **Known:** `/sdcard`, the network and both kills **measured** on Android 14, the 2 hours **read**, the rest **inferred**.

## 5. One more power by a group

A group gives a user one power more while it keeps its number, and a user can be in several.
`inet` is among the lines of section 7; the rest are yours to add.
**Measured** on Android 14 as `sys`, without the group and with it, unless the last column says otherwise.

| Group | What it gives | Known |
|---|---|---|
| `media_rw` 1023 | every file in `/data/media/0`, the folder behind shared storage | measured, on Android 16 too |
| `inet` 3003 | host names: without it none resolves, while a connection by address works; on an old kernel, up to 4.9 and also Android 9's 4.14, every connection is refused without it | measured; the kernels read |
| `readproc` 3009 | every process in `/proc`, mounted `hidepid=invisible,gid=3009`: `ps` went from 3 programs to all 712 | measured |
| `log` 1007 | every program's log with `logcat`, to read, clear and resize; of no use to a user of your own name, whose number is above 10000 | measured, clearing and resizing read |
| `package_info` 1032 | the installed-apps list, `/data/system/packages.list`, which maps app numbers to names | measured |
| `wakelock` 3010 | the wake-lock files, to keep the phone awake for a job | measured that they open, no lock tried |
| `input` 1004 | the raw key and touch events in `/dev/input`, every key typed among them | measured |
| `uhid` 3011 | `/dev/uinput` and `/dev/uhid`: keyboards and touchscreens Android can't tell from real ones | measured that they open, the rest read |
| `external_storage` 1077 | `/mnt/media_rw`, where SD cards and USB drives are mounted | measured that it opens |
| `graphics` 1003 | the display devices in `/dev/dri` and `/dev/graphics`, for a program that draws the screen by itself; no screenshots, which only the user `graphics` can take | the devices measured on Android 16, the rest inferred |
| `audio` 1005 | the sound card's raw devices, held by the maker's sound driver while Android runs | measured that they open, the driver inferred |

Adding one, here `log` to `sys`, as root in andrux:

```sh
echo 'log:x:1007:' >> /data/sysroot/etc/group
```

```sh
addgroup sys log
```

- The first line is needed once for each group: `addgroup` refuses one that has no line in that file.
- It holds from the next `enter sys` on.

## 6. A user of your own name

- `adduser` makes one, as on any Linux, numbered from 89000 up.
- **What the name costs:** Android takes the number for an app's.
  A connection already open ends each time the phone falls asleep or battery saver begins, Android's own `ls -l` and `ps` show the bare number, and from Android 15 on it has no network at all, awake either, until andrux sets one thing for it, decided and not built yet.
- The two lines to type, the whole of what Android does to it, and a number without that price: [A user of your own name](android-users.md).

## 7. Taking one, and changing your mind

The installer does this when you name a user at its question.
Later it is four lines, typed as root in andrux, where its way in, `enter`, takes you from any root shell; here for `sys`:

```sh
echo 'sys:x:3:3::/data/sysroot/home/sys:/data/sysroot/usr/bin/sh' >> /data/sysroot/etc/passwd
```

```sh
echo 'sys:*::0:::::' >> /data/sysroot/etc/shadow
```

```sh
addgroup sys inet
```

```sh
passwd sys
```

- For another of Android's users, an app's among them, its name and number stand in place of `sys` and 3.
  Its own group needs no line: Android knows it.
- `shell` has its lines from the install: `passwd shell` is all it takes.
- `enter sys` goes in, and makes the home the first time.
  With the line `user sys` in `/data/sysroot/etc/enter.conf`, `enter` alone does.

**Moving to another user,** here from `sys` to bob: take or make bob first, then, as root, let bob in once so that the home is there, copy yours into it, and give the copy to bob:

```sh
enter bob -c true
```

```sh
cp -a /data/sysroot/home/sys/. /data/sysroot/home/bob/
```

```sh
chown -hR bob:bob /data/sysroot/home/bob
```

- `sys` and its home stay as they were, so going back is `enter sys`.
  Two things don't move along: the groups you gave `sys`, which bob needs given again, and a line `user sys` in `enter.conf`.
- `passwd -l sys` locks its password, and `passwd -u sys` opens it again.
- `deluser sys` takes its lines out, and it is a user nobody has taken, as before the first line; its home stays where it is.
  It prints that `sys` still has `sys` as its primary group: that group is Android's, and nothing is wrong.
- Every line here was run on Android 14, with `graphics` in the place of `sys`: **measured**.

## 8. What is still open

- **A user of your own name on Android 15 and later:** its network is **measured** on Android 16 and 17 in Google's emulator, not on a phone, and **read** for 15.
- **Sound on Android 16 QPR2:** that `shell`, `media`, `audioserver` and `cameraserver` may play is **read**, not run.
  andrux needs one sound server that every user's programs send their sound to, such as PulseAudio; which user it runs as is not decided.
- **Recording, taking a picture, and playing through the sound card's own devices:** not tried, by a number or by a group.
- **Android 17:** only the network is tried, in Google's emulator.
- **A phone of any maker but Samsung:** not tried.

## 9. How this was checked

- On a Galaxy A53 with Android 14, as root, on 2026-12-22: thirteen numbers by themselves, thirteen groups one at a time, and the lines of sections 5 and 7.
- On two Samsung phones with Android 16, without root, in November 2026.
- In Google's emulator with Android 16 and 17, on 2026-12-22, the network alone: every pick of section 1, an app that holds Android 17's permission for the local network among them.
- In Android's source at `android16-qpr2-release`, and at `android-17.0.0_r2` for the local network.
- The full list of what was read and run: [Every Android user, section 5](../docs/users.md#5-how-this-was-checked).
