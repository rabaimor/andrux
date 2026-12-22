# Android users, and a user of your own name

What `adduser` gives you on andrux, what Android does to the number your user gets, and what andrux will do about it; started 2026-12-22.
andrux is a Linux system that runs beside Android on a rooted phone: [what it is](../README.md).
For whoever is about to make a user of their own name. To weigh one against Android's own users first: [Which user is the best pick for me?](which-user.md)
Each claim says how it is known: **measured** on a phone with Android 14, **read** in Android's source code, or **inferred**, concluded from those two; [section 8](#8-how-this-was-checked) names the phone and the versions.

- [1. What you get, and what you don't](#1-what-you-get-and-what-you-dont)
- [2. Making one](#2-making-one)
- [3. Why Android holds it back](#3-why-android-holds-it-back)
- [4. What andrux will set for it](#4-what-andrux-will-set-for-it)
- [5. Android 17 and the local network](#5-android-17-and-the-local-network)
- [6. Another number](#6-another-number)
- [7. What else was tried](#7-what-else-was-tried)
- [8. How this was checked](#8-how-this-was-checked)

## 1. What you get, and what you don't

- A user made by `adduser`, here bob, is a full user: a name, a home, a password, `su`, every program.
- What sets bob apart is the number, the first free one from 89000 to 89999.
  Android takes every number from 10000 up for an app's, and while the phone sleeps or saves battery it cuts the network of every app it has not exempted, bob's too.

**What the number costs for good,** all **measured**:

| | bob, 89000 | A number under 10000 |
|---|---|---|
| A connection bob has open to another machine when the phone falls asleep or battery saver begins: ssh, a download, a `git clone` | **ended** | goes on |
| The group `log`, which opens every program's log | opens nothing | opens it |
| The list of installed apps, 513 on that phone | shows 126 | shows all |
| Android's own `ls -l` and `ps` | show 89000, no name | show the name, if Android has one for it |

**What andrux will set right,** decided and not built yet, so today the middle column holds.
**Measured** with a test program that writes what andrux will ([section 4](#4-what-andrux-will-set-for-it)); the second line is **inferred**:

| | Today | Once built |
|---|---|---|
| A new connection while the phone sleeps or saves battery | none, and no name resolves | works |
| Any connection at all on Android 15 and later | none | works, but for [the local network on Android 17](#5-android-17-and-the-local-network) |
| bob's programs talking to each other over 127.0.0.1, asleep or in battery saver | cut off | works |
| A program that keeps a core busy for about 2 hours, on a Samsung phone | killed | runs on |

- **A login into the phone stays:** someone who came in over ssh as bob is not cut off by sleep or battery saver, today either, since that connection belongs to root's server and not to bob.
  **Measured** with a small server in sshd's place; that sshd's connection counts the same way is **inferred**.
- **While Android is stopped** by `af stop`, andrux's own command for it, none of this holds: the stop also switches off what cuts bob's network, **measured**.

## 2. Making one

As root in andrux, where its way in, `enter`, takes you from any root shell:

```sh
adduser -H bob
```

```sh
addgroup bob inet
```

Then `enter bob`.

- The first asks for bob's password and takes the first free number from 89000 up.
  `-H` leaves the home to `enter`, which makes it when bob first enters, closed to every other user; without it `adduser` makes one that every user can read.
- **The second is Android's need, not Linux's:** outside the group `inet` no host name resolves, asleep or awake.
  On an old kernel, up to 4.9 and also Android 9's 4.14, every connection is refused without it, **read**.
- andrux's installer does the same when you give it a new name.
- Both lines, and the network before and after the second: **measured**.

## 3. Why Android holds it back

- Every app has a number of its own, from 10000 up.
  Android's code takes any number there for an app's, and any number below for a part of the system, whether it has given it out or not.
- **The firewall** is a small program that the kernel runs on every packet, `netd.c` in the part of Android that carries the network.
  A number under 10000 it lets through before it looks at anything else.
  For the rest it holds lists of who may pass: one for the phone's sleep, which Android calls Doze, one for battery saver and a few more, each asked only while it is switched on.
- Android fills those lists with the apps it exempts.
  bob is no app, so bob is on none of them, and has no network for as long as one is on.
- **From Android 15 on, one such list is on all the time,** and holds back every app that is not in use: `FIREWALL_CHAIN_BACKGROUND`, switched on in `NetworkPolicyManagerService.java`, **read**.
  So bob would have no network there at all while Android runs, **inferred**: no such number has been tried on Android 15 or later yet.
  The same list switched on by hand on the Android 14 phone cut bob off while a user at 4000 went on, and the entry of section 4 opened bob's network again, **measured**.
- **Why an open connection ends:** as a list is switched on, Android also ends every open TCP connection of the numbers from 10000 up that it has not put on that list itself, `closeSocketsForFirewallChainLocked` in `ConnectivityService.java`, **read** in Android 14 to 17.
  Such a connection was gone within 5 seconds, and a new one opened at once, **measured**: a program that connects again by itself goes on.
- **The busy program:** on Samsung phones an app of the maker's that watches the phone's health looks at every program every 10 minutes.
  One that is no app's and is numbered from 10000 up is killed once a single thread of it has kept over 80% of a core for about 2 hours: a video encode or a model server, never a build of many short programs.
  The kill is **measured**, with the wait cut short; the 2 hours are **read** in the phone's own code.

## 4. What andrux will set for it

**Decided on 2026-12-22, not built yet.**

- **The network:** one entry for bob, written straight into the kernel's lists.
  Android goes by its own books of whom it put there and passes over an entry they don't have, so this one stays through sleep, battery saver and every change of the apps it exempts, **measured**.
- It goes when Android starts anew.
  So andrux will write it after each start of Android, for every user of `etc/passwd` numbered from 10000 up, and once when such a user is added.
- Android 14 without Google's updates, and older versions, take the entry out each time they fill a list, **read**; there it has to be written again each time.
  How the lists are laid out in Android 9 to 13 is not read yet; in 7 and 8, and in 9 on an old kernel, they are iptables rules, and a rule of andrux's own placed before them decides, **read**.
- **Samsung's rule:** one setting, `sec_anomaly_config`, raises its limit so high that no program reaches it.
  The app that watches empties the setting as it starts, so it too has to be set again after each boot, **measured**.

## 5. Android 17 and the local network

- Android 17 closes the local network, the other machines on your own Wi-Fi, in both directions, to every number but `root`'s and `system`'s that does not hold the permission `ACCESS_LOCAL_NETWORK`.
  That is bob, and Android's own users such as `sys` too, **read** in `netd.c` at `android-17.0.0_r2`.
- The kernel keeps that permission by number, so andrux could write it for each of its users, **inferred**.
  It is not built, and no phone with Android 17 has been tried.
- A second permission, `USE_LOOPBACK_INTERFACE`, is to follow, for programs of two different users that talk over 127.0.0.1.
  Its check is in the code already, marked for "27Q2", the second quarter of 2027, **read**.

## 6. Another number

- `adduser -H -u 4000 bob`, then the same second line, gives bob a number under 10000, and nothing of section 3 reaches it.
  Asleep and in battery saver its names, its new connections and its open ones all went on, **measured**.
- Android itself, from 1.6 to 17, has no user from 4000 to 4999, **read**.
- **What it risks:** a later Android may put one there, and bob would then share the number with it.
  So far it has added single numbers, the nearest of them 3001 to 3013, **read**.
- **On a phone first sold with Android 9 or older** the maker may use any number from 2900 to 9996, and Android names each of them `oem_` and the number, **read**.
  `/system/bin/id 4000` tells: it must answer "no such user".
- Android's own tools show a bare number here too, **measured**, and Android 17's rule is the same for it.
- Pick it before you make the user: a number changed later leaves every file with the old one.

**Why `adduser` gives 89000 all the same:** numbers under 1000 stay what they are on Linux, new people start far from the numbers Android hands out, its apps counting up from 10000, and a thousand of them are enough.

## 7. What else was tried

Whether one of Android's own commands could do what section 4 does, so that andrux needs no program for it; **measured** on Android 14:

| Tried for 89000 | What came of it |
|---|---|
| `cmd connectivity set-package-networking-enabled true 89000` | It takes an app's name: "NameNotFoundException". And its `true` only undoes its own `false`: an app that battery saver held back stayed held back |
| `cmd connectivity set-background-networking-enabled-for-uid 89000 true` | It takes any number, for the list of Android 15 and later alone; on 14 it says "Enabled" and writes nothing |
| `setUidFirewallRule`, the call beneath those commands | It takes any number and opened the network at once. But it writes through Android's own books, so Android threw the entry out at the next start of sleep or battery saver, and at each change of the apps it exempts |
| `cmd netpolicy add restrict-background-whitelist 89000` | "cannot apply policy to UID 89000" |
| iptables | A rule that accepts bob's packets, placed first in `raw`, `mangle` and `filter`, let them through, and Android's program in the kernel dropped them after it |
| Android's permissions | 89000 counts as having `INTERNET` already; every permission written for it left the lists as they were |
| 101000, a number of a second profile, as a work profile's | No host name resolved for it, even awake, and its open connection was ended as well |

## 8. How this was checked

- **The phone:** a Galaxy A53, Android 14, kernel 5.10, the network part at Google's version 373511120, on 2026-12-22, each number entered from root, and the phone told that it was unplugged, since on a charger it neither sleeps nor saves battery.
- Two runs or more: the network of 89000 and of 4000 in battery saver and in light sleep, the first stage of Doze, open connections among it; the list of Android 15 switched on by hand; and all of section 7 but its last line.
  One run: the lines of section 2 and `adduser -H -u 4000`, typed as they stand here; the login that stays; 127.0.0.1; the log, the list of apps and 101000.
- Not tried: deep sleep, the second stage, for a connection already open, which goes by the same list; sshd itself; a phone of another maker, or with Android 15 or later.
- **The code:** Android's at the release tags from 7 to 17: `netd.c`, `ConnectivityService.java`, `BpfNetMaps.java` and `SingleWriterBpfMap.java` in `packages/modules/Connectivity`, `NetworkPolicyManagerService.java` in `frameworks/base`, `FirewallController.cpp` in `system/netd`.
- What each of Android's own users gives, and its sources: [Every Android user](../docs/users.md).
