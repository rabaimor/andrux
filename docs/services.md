# Services

The service manager; started 2026-11-26, brought in line with 2026-12-16, the boot hook and a restart on 2026-12-22.

- dinit runs as root, started by `usr/bin/initrc` from any root shell, and orders, starts, restarts and supervises services, each as the user its file names, with per-user instances.
- It is used under its own names, `dinit` and `dinitctl`: a `systemctl` that is not systemd would promise behaviour it doesn't have.
- systemd itself can't do the job: it must be the first process, which on Android is Android's own init.
- No runit: dinit builds against bionic and runs on the phones.
- At boot, `initrc` is the one entry, called by each root solution's own early hook (12-16 07:34): a file there runs `/data/sysroot/usr/bin/initrc`, or the root its layout names, as root, once `/data` is mounted. `initrc` starts dinit in a session of its own and returns once dinit answers, so a hook that waits for it holds the boot only that long. The file is its root solution's, in that root solution's folder, the one thing of andrux's outside the root; an `init.rc` line would need a writable system partition.
- The hook is one folder for Magisk, KernelSU and APatch alike, `/data/adb/post-fs-data.d/`: each executable script in it runs as root, in the root solution's own SELinux domain, once `/data` is mounted and before any app starts. Magisk and KernelSU hold the boot for it 35 seconds at most. Safe mode skips it, the way back from a service that spoils a boot. Three lines put it there, as root:

```sh
mkdir -p /data/adb/post-fs-data.d
printf '%s\n' '#!/system/bin/sh' 'umask 022' '/data/sysroot/usr/bin/initrc > /data/sysroot/var/log/initrc.log 2>&1' > /data/adb/post-fs-data.d/initrc
chmod 755 /data/adb/post-fs-data.d/initrc
```

- **Not on a phone whose root is loaded only after the start, by an app,** as on one with a locked bootloader: that root reads `/data/adb` while it comes up, so a fault in there could keep root away, and only root could take the file out again. There, run `initrc` by hand once root is up.
- Tried by real boots with Magisk 31.1, in an emulator's Android 14 (measured 2026-12-22): every enabled service ran 4 seconds before Android's first program of its own, with the variables Android gives its own, and 2 seconds before it on Android 17; the hook held the boot for 0.7 seconds, one that hangs for 35, and safe mode skipped it. KernelSU 3.3.2 did the same in an emulator's Android 16 (measured 2026-12-22). On a phone with Android 18 and SukiSU, a fork of KernelSU, dinit and `sud` started 3.6 seconds after the kernel, a second before Android's first program of its own, and ssh was up with nothing typed (measured 2026-12-30). APatch is read in its source, not yet tried.
- With no root solution, the same line runs from whatever root shell the phone has, by hand.
- After a system update Android may give every file of the root its own SELinux label, and then only root could run a program there. `initrc` sees that before it starts dinit and puts the labels back: [layout](layout.md) section 3.

## When the phone restarts or goes off

- dinit ends the services in order, each asked by its stop signal, as on any Linux. Android's init gives it 6 seconds; what still runs then ends by force.
- From Android 16's second quarterly release on, init asks every program itself too, some seconds after dinit did, and ends what still runs 3 seconds later. A service gets its stop signal twice there.
- Android tells nobody but its own services in time that it goes down, so a small service listens for it, `phone-down`, which runs `initrc --phone-down` as root: before anything else, init writes the reason into a file, and this waits for that file. On an idle phone a wait on Android's settings would have woken 8 times a minute, this one not once in 10 minutes (measured).
- `phone-down` stands apart from `sud`, so the services end in order with `sud` or without it. Until 2026-12-31 `sud` did both.
- Tried by real restarts, in an emulator's Android 8, 9, 14, 16 and 17 (measured 2026-12-22): by `reboot`, by the power menu's own way and by a power-off, the services were asked at most 0.35 seconds after init began. One that saves and ends had done so a second later; one that never ends had 4.7 seconds or more. With `sud` off nobody was asked, but on 16 by init itself, 5 to 8 seconds after it began.
- Android 7 writes nothing down, so there the services still end by force.
- A program started from a session is no service: as before, it ends with the phone.

## A way in over ssh

- Not in the base: OpenSSH is a package, its `sshd` stock, on port 22, started once its owner enables it. In root's session:

```sh
apk add openssh
dinitctl enable sshd
```

- A key belongs to the user it logs in as, root like any other: one line in that user's own `~/.ssh/authorized_keys`. Typed in that user's session, the public key in place of `KEY`:

```sh
mkdir -p -m 700 ~/.ssh
echo 'KEY' >> ~/.ssh/authorized_keys
```

- Root is let in by a key alone, never by a password: OpenSSH's own default, kept. With the key in root's file `scp root@PHONE:FILE .` reads and writes what only root may, and `sftp` does too; `rsync` is a package.
- A file put on the phone that way is root's, with the SELinux label of the folder it lands in; one written over keeps its owner, mode and label. Tried on Android 14 (measured 2026-12-23).

## Logs and timed jobs

- Alpine's three, busybox's own programs, installed and off until their owner enables them. In root's session:

```sh
dinitctl enable syslog
dinitctl enable klogd
dinitctl enable crond
```

- `syslog` keeps what programs log in `var/log/messages`, readable by root alone. It cuts the file itself, at 200 KB with one older beside it. With it off, a program's log goes to Android's.
- `klogd` adds the kernel's messages while Android is stopped. The kernel gives each message to one reader alone, and while Android runs that is Android's own log.
- `crond` runs root's crontab, `crontab -e`, and the scripts in `etc/periodic/`. A sleeping phone runs nothing: a job due within the last hour runs late, once, and an older one not at all.
- Tried in an emulator's Android 8, 14 and 17 (measured 2026-12-24).

## After an upgrade

- `apk upgrade` replaces the files and restarts no service, as on Alpine. What runs goes on from the old file, a session too, until it is started again.
- This lists the programs that still run from a file an upgrade took away:

```sh
lsof | grep deleted | cut -f1,2 | sort -u
```

- A service gets its new program by a restart. When its service file changed too, dinit says so, and takes the new one by `reload`, before the restart. For `phone-down`:

```sh
dinitctl reload phone-down
dinitctl restart phone-down
```

- dinit itself is new after the phone's next restart. Without one, with Android running, from a root shell; every service stops and starts once, and the sessions stay:

```sh
/data/sysroot/usr/bin/dinitctl shutdown
/data/sysroot/usr/bin/initrc
```

- An upgrade cut off halfway, by a power loss or a full disk, is finished by the same `apk upgrade`, once there is room.

## While Android is stopped

- `dinitctl enable NAME` attaches a service to `boot`, so it starts with dinit, beside a running Android. A network can't live there: Android's Wi-Fi and one of ours throw each other off the phone's one chip (measured 12-22).
- Such a service belongs to `solo`, a second name of dinit's with no process of its own, shipped empty. `af stop` starts it as its last step, once Android is gone; `af start` ends it as its first and waits for its services, 20 seconds at most. The package's service file sends it there by dinit's own `@meta enable-via solo`, so the command is the same.
- **A cable and Wi-Fi together,** typed once in root's session: `iwd` joins the Wi-Fi, `dhcpcd` gets the address on either. `NAME` is the Wi-Fi's name:

```sh
apk add iwd dhcpcd
mkdir -p -m 700 /data/sysroot/var/lib/iwd
cat > "/data/sysroot/var/lib/iwd/NAME.psk"
```

- `cat` now waits for the file's text, so the password lands in no shell's history. Type these two lines, the Wi-Fi's password in place of `PASSWORD`, then Enter and Ctrl+D:

```
[Security]
Passphrase=PASSWORD
```

- Then the file for root alone, and both services on:

```sh
chmod 600 "/data/sysroot/var/lib/iwd/NAME.psk"
dinitctl enable iwd
dinitctl enable dhcpcd
```

- A name with anything but letters, digits, spaces, `-` and `_` is written in iwd's own form, `=` and the name's bytes in hexadecimal: `Café` is `=436166c3a9.psk`.
- With a cable alone, leave `iwd` and its file out.
- The cable is used first. When it goes, the Wi-Fi carries on alone, and the cable takes over again once it is back. Both services end before Android returns.
- Tried on one phone with Android 18 (measured 2027-01-02): joined by WPA3, the Wi-Fi's address there 25 seconds after `af stop` was typed, and the internet went on while the cable's link was down for 40 seconds.
- `wpa_supplicant@wlan0` and Alpine's `networking` are packages too, in place of these two, never beside them.
