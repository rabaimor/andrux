# Android users, and a user of your own name

What `adduser` gives you on andrux, which number your user gets and why, and what Android does to it; started 2026-12-22.
andrux is a Linux system that runs beside Android on a rooted phone: [what it is](../README.md).
For whoever is about to make a user of their own name. To weigh one against Android's own users first: [Which user is the best pick for me?](which-user.md)
Each claim says how it is known: **measured**, on a phone with Android 14 or, where the line says 16 or 17, on that Android in Google's emulator; **read** in Android's source code or a maker's files; or **inferred**, concluded from those two.
[Section 6](#6-how-this-was-checked) names the phone, the emulator and the versions.

- [1. What you get](#1-what-you-get)
- [2. Making one](#2-making-one)
- [3. Why 2100 to 2499](#3-why-2100-to-2499)
- [4. Another number](#4-another-number)
- [5. Android 17 and the local network](#5-android-17-and-the-local-network)
- [6. How this was checked](#6-how-this-was-checked)

## 1. What you get

- A user made by `adduser`, here bob, is a full user: a name, a home, a password, `su`, a login over ssh, every program.
- bob gets the first free number from 2100 to 2499.
  Android has given none of these to anyone, and takes a number under 10000 for a part of the system, whose network it never cuts to save battery.
- **So bob's network is the same whether the phone is awake, in battery saver or in light sleep:** pages and host names, and a connection that was open before goes on, **measured**.
- **Android's own tools show no name:** `ls -l` and `ps` say 2100, and `id` "bad uid 2100", since Android knows only its own users, **measured**.
  andrux's tools say bob.
- One thing Android 17 closes to bob, as to nearly everyone: [the local network](#5-android-17-and-the-local-network).

## 2. Making one

As root in andrux, where its way in, `enter`, takes you from any root shell:

```sh
adduser -H bob
```

```sh
addgroup bob inet
```

Then `enter bob`.

- The first asks for bob's password and takes the first free number from 2100 up.
  `-H` leaves the home to `enter`, which makes it when bob first enters, closed to every other user; without it `adduser` makes one that every user can read.
- **The second is Android's need, not Linux's:** outside the group `inet` no host name resolves, asleep or awake.
  On an old kernel, up to 4.9 and also Android 9's 4.14, every connection is refused without it, **read**.
- andrux's installer does the same when you give it a new name.
- Both lines, and the network before and after the second: **measured**.

## 3. Why 2100 to 2499

- Under 1000 stand Linux's system accounts and most of Android's, and from 10000 up its apps.
  Between them Android has 2000 to 2002, its groups from 3001 on, and 9997 to 9999.
- **2003 to 2499 belongs to nobody:** not to Android in any version read, from 1.6 to 17, nor to a phone's maker in about 1,780 of their files, **read**.
- Above it the makers begin: LG and HTC used five numbers from 2500 to 2899 on phones up to Android 8, and from 2900 on Android itself leaves numbers to the makers, **read**.
- Below it, 2003 to 2099 is left to Android, should its own three grow.
- 400 people fit; the range is one setting in the recipe of busybox, whose `adduser` picks the number.

## 4. Another number

- `adduser -H -u <number> bob`, then the same second line, gives bob the number you name.
- **From 10000 up Android takes bob for an app,** and holds bob back as one: in sleep and in battery saver no new connection opens and open ones end, from Android 15 on there is no network at all while Android runs, and some makers end a program that keeps a core busy for hours. **Measured** on 14, 16 and 17, the last on a Samsung.
- Under 10000, ask the phone first: `/system/bin/id <number>` must answer "no such user".
  From 2900 on it may be the maker's on your phone alone.
- Pick it before you make the user: a number changed later leaves every file with the old one.

## 5. Android 17 and the local network

- Android 17 closes the local network, the other machines on your own Wi-Fi, in both directions, to every number but `root`'s and `system`'s that does not hold the permission `ACCESS_LOCAL_NETWORK`, **read** in `netd.c` at `android-17.0.0_r2`.
  4000 and `sys`, 3, reached no machine nearby, and none reached them, awake or asleep, **measured**; that 2100 meets the same is **inferred**.
  The internet is no part of it, and host names still resolve, the router's DNS being left open, **measured**.
- **What opens it is an exception by number:** one line in a table that Android's firewall asks, `local_net_uid_host_allowlist_map`.
  With it the numbers tried reached the machine nearby and were reached by it, in every state, until Android started anew, **measured**.
  andrux does not write it yet.
- **The permission itself must not be written into the kernel by hand.**
  The kernel keeps it by number, in blocks of 1152 numbers.
  In a block where Android has none of its own, such a line ends `system_server`, the program Android's own services run in, as soon as an app or a user is removed, and all of Android starts anew with it: **measured** around 4000, every time it was tried.

## 6. How this was checked

- **The phone:** a Galaxy A53, Android 14, kernel 5.10, on 2026-12-22, told that it was unplugged, since on a charger it neither sleeps nor saves battery.
  One run with bob at 2100, made by the lines of section 2: the page and the name in each state, a connection held through each, `su`, a login over ssh by key, and the owner of bob's files after andrux was ended and started again.
  Deep sleep, the second stage of Doze, refused to begin; it uses the same list as light sleep, **read**.
- **The emulator:** Google's own, which runs Android on a computer, with Android 16 QPR2, build `BE4B.251210.005`, and Android 17, build `CE2A.260420.051.A3`, both on kernel 6.12, on 2026-12-22.
  Two runs of each with 3, 4000 and a number from 10000 up: awake, in battery saver, in light and in deep sleep.
- **The numbers:** Android's own list, `android_filesystem_config.h`, at its releases from 1.6 to 17, and its makers' name tables in public sources and firmware.
- Not tried: 2100 itself on Android 15 to 17; a phone with Android 16 or 17, in place of the emulator; a phone of another maker.
- **The code:** Android's at the release tags from 7 to 17: `netd.c` and `ConnectivityService.java` in `packages/modules/Connectivity`, `NetworkPolicyManagerService.java` in `frameworks/base`, `FirewallController.cpp` in `system/netd`.
- What each of Android's own users gives, and its sources: [Every Android user](../docs/users.md).
