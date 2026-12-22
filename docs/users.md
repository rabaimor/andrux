# Which user do I choose?

Every user Android defines, what each one's number gives, and which one andrux suggests; started 2026-11-26, rewritten 2026-11-27, its choice and its measurements brought up to 2026-12-22.
It grows as findings come in: a measurement that settles an open item, or a phone of another maker, goes where it belongs.
Checked against AOSP's source at `android16-qpr2-release`, on two Samsung phones on Android 16, "both phones" below, read without root, and on a third on Android 14, read as root: [section 7](#7-how-this-was-checked).
Each claim says how it is known: **read** in source code, **measured** on a device, or **inferred**, a conclusion drawn from those.

- [1. What a user is on Android](#1-what-a-user-is-on-android)
- [2. How andrux names and homes its users](#2-how-andrux-names-and-homes-its-users)
- [3. The suggested user, sys](#3-the-suggested-user-sys)
- [4. Every AOSP user](#4-every-aosp-user)
- [5. Choosing another user](#5-choosing-another-user)
- [6. What is still open](#6-what-is-still-open)
- [7. How this was checked](#7-how-this-was-checked)

## 1. What a user is on Android

- Android runs every program as a number, its user id, and the kernel decides by that number what the program may open.
- A name is a label for the number: when a program asks who runs it, Android's C library, bionic, turns the number into a name, a home and a shell, through `getpwuid`.
- bionic looks in three places, in order: its built-in table of AOSP's users, the passwd files of the system partitions, and the ranges whose names it computes, **read** in `bionic/libc/bionic/grp_pwd.cpp`, `getpwuid_internal`.
- The built-in table comes from AOSP's header, `system/core/libcutils/include/private/android_filesystem_config.h`, so a number in it keeps its name whatever a maker's files say, **read**.
- It gives each of those users the home `/` and the shell `/bin/sh`, **read** in `android_iinfo_to_passwd`.
- A partition's passwd file names a number only with the partition's prefix, `system_`, `vendor_`, `odm_`, `product_` or `system_ext_`: "To comply with Treble, users/groups from each partition need to be prefixed with the partition name", **read** in `bionic/libc/bionic/grp_pwd_file.cpp`.

### AOSP's users

- At `android16-qpr2-release` the header defines 120 users below 10000: `root` 0, `daemon`, `bin` and `sys` 1 to 3, 98 users from 1000 to 1097, `shell`, `cache` and `diag` 2000 to 2002, twelve groups from 3001 to 3013, and `everybody`, `misc` and `nobody` 9997 to 9999, **read**.
- 29 of them are in the oldest header available, Android 1.6's, and the newest, `ap_firmware` 1097, came with Android 16 QPR2, **read** at the release tags; [section 4](#4-every-aosp-user) dates each one.
- The header's rule is "DO NOT EVER RENUMBER", **read**, yet numbers have moved: NFC went from 1022 to 1025 in Android 4.0 and on to 1027 in 4.1, leaving `unused1` and `unused2`, and 1081 was `virtmanager` in Android 12 and `virtualizationservice` from 13, **read** at those tags.
- A phone's C library names only the users of its own version's header, so on an older phone a newer user shows as a bare number, **inferred** from the lookup.

### The ranges

- Some numbers are no single user but a range that bionic names by a rule, **read** in `grp_pwd.cpp`:
  - 2900 to 2999 and 5000 to 5999 are the makers' own: bionic names any number there `oem_` and the number, and a maker's `vendor_` name works beside it.
  - 6000 to 7999 belong to the system, odm, product and system_ext partitions, named only by their passwd files.
  - 10000 to 19999 are apps, named `u0_a` and the number minus 10000; from 20000 come the apps' cache, storage and shared groups and the SDK sandbox's processes, from 90000 the isolated processes, `u0_i`, and each further Android user, a work profile among them, adds 100000.
- Every other number below 10000 has no name: `id 4`, `id 10`, `id 999`, `id 8000` and `id 9996` answer "no such user" on both phones, **measured**.
- On a phone launched before Android 10, bionic also names every number from 2900 to 9996 that no built-in user holds, `oem_` and the number, **read** in `is_oem_id`.

### What a number below 10000 gets

- To Android's own code, a number below 10000 is a service and a number from 10000 up an app, **read**.
- So every number below 10000 sees every installed package and is exempt from the network's per-app blocking and from the log's consent prompt, **read**, each **measured** on Android 14 beside a number above 10000 with no app, which had none of the three.
- **Sound and shared storage need an app, with a few exceptions.**
  On Android 16 QPR2 the sound mixer gives a fixed identity only to `root`, `system`, `shell`, `media`, `audioserver` and `cameraserver`, and refuses a new stream from any other caller with no app, **read** in `frameworks/av/media/libaudiopermission/NativePermissionController.cpp`, `getFixedPackageName`.
  The same player was refused as a user with no app on one phone and played as an app on the other, **measured**.
- Android 16's first release kept that check behind a switch, and Android 15 had none, **read** at `android16-release` and `android15-release`; on Android 14 every number played, **measured**.
- `/sdcard` is served by MediaProvider, which asks every caller which app it is; only `root` and `shell` skip the question, **read** in `packages/providers/MediaProvider/jni/MediaProviderWrapper.cpp`, and a user with no app is refused, **measured**.
- The group `media_rw` reaches the real folder behind it, `/data/media/0`, **measured**.

## 2. How andrux names and homes its users

- andrux keeps Android's users as they are: each is Linux's system account until someone takes it, with no login and a locked password.
- An install ends with root alone, as Alpine's does; a user is taken only when the phone's owner asks: [section 3](#3-the-suggested-user-sys).
- Taking one is root's work with stock tools: its line in `etc/passwd`, which names its shell, its line in `etc/shadow`, its name among `inet`'s members in `etc/group`, then `passwd` for its password: [direction](direction.md).
- Its home is made at its first login, never ahead of time, from `etc/skel` and closed to every other user, so a phone holds homes only for the users someone has used.
- A user goes by its Android name everywhere: `whoami` prints it, `ls -l` shows its files as its own, and its home is `home/<name>` under `/data/sysroot`.
- `root` is the one exception: its home is `/data/sysroot/root`, beside `home/`, as on Linux: [layout](layout.md).
- An alias, a second name for a user, is always opt-in.
- A user no line lists, an app's among them, is answered by the compat library, `libbionic-compat`, from Android's own ids, as an untaken account, written nowhere.
- A name only andrux's files hold shows in andrux's tools alone: Android's own, such as `ls -l` and `ps` in `/system/bin`, print the bare number, **inferred** from bionic's lookup in section 1, and its `id` stops on one, "bad uid 9000", **measured**.
- Abilities come mostly from supplementary groups, the lists of members in `etc/group`: a taken user joins `inet` alone, every other group is opt-in.
- Root enters any user, taken or not, with `enter <user>`; `enter` alone is root's own session, until a `user` line in `etc/enter.conf` names someone else; between users `su` goes through a small root service: [su](su.md).

## 3. The suggested user, sys

- andrux suggests `sys`, uid 3, the same on every phone, and takes no one by itself.
- Taken, `whoami` prints `sys`, files show as owned by `sys`, and the home is `home/sys` under `/data/sysroot`.
- **Its number means one name wherever a file goes:** 3 is `sys` on Android, on Debian and, as a group, on Arch Linux and Alpine, which have no user 3, **measured** on Arch Linux and **read** in the others' own files.
  1 and 2 trade places: `bin` 1 and `daemon` 2 on Arch Linux and Alpine, `daemon` 1 and `bin` 2 on Android and Debian.
  So a file owned by 2 shows as `bin` on the phone and as `daemon` on Arch Linux when a copy keeps the number, as `tar` can, **inferred**.
- **Nothing runs as it:** no program on the phone read as root, and no service in the boot files of the other two, read short of root, **measured**.
- **Nothing trusts it:** no code and no test in AOSP names it, **read**, and by itself it reached only what every number below 10000 does, **measured**: no shared storage, no other program's log, no other program in `ps`, no screenshot, no key press, no setting.
- It is one of AOSP's own users, so bionic names it from its built-in table and no maker's file can rename it, **read** in `getpwuid_internal`.
- AOSP keeps it, with `daemon` and `bin`, "for tests like LTP and should only be used for testing", and calls it "A group with the same gid on Linux/macOS/Android", **read** in the header; LTP is the Linux Test Project, which checks the kernel and expects the classic accounts to exist.
- **Its price:** it is named from Android 14 on, **read** in the header at `android-13.0.0_r1` and `android-14.0.0_r1`; before that, Android's own tools show a bare 3, while andrux's show `sys` from its line in `etc/passwd`, **inferred**.

### Why a name matters

- A program that asks who runs it and gets no name stops: as a nameless number in a user namespace on a Linux PC, `whoami` answered "cannot find name for user ID 4321" and `ssh` stopped with "No user exists for uid 4321", **measured**.
- Given a name, the same `ssh` went on to connect, **measured**.
- A user namespace is a view in which the kernel shows a process another number for itself, so the test needed no root.
- andrux's programs ask its compat library, which reads `etc/passwd` first, so a taken user always has a name there; Android's own tools ask bionic alone, **read** in `libbionic-compat/pwd.c`.

### The alternatives

- **`bin`, 2, and `daemon`, 1, are as free:** nothing runs as them and nothing trusts them, and they are named from Android 9 on, **read** and **measured**, so on Android 9 to 13 either has a name where `sys` has none.
  AOSP's own tests use `bin` as the user that must be refused, by the screen in `Credentials_test.cpp` and by the log in `logd_test.cpp`, **read**, so a change that let it in would fail them, **inferred**.
  `daemon` loses on one point: some Linux programs still run as it; upstream `at`, the scheduler of one-off jobs, looks its service user up by name and installs itself setuid to it, `daemon` by default, **read** in `at`'s `configure.ac` and in the lines Termux's `at` recipe removes.
  Setuid means a program runs as its file's owner, whoever starts it: with people logged in as `daemon`, such a program would run as them for every user, so a fault in it would reach their files, **inferred**.
- **A free low number, such as 4 or 10, has no name:** both phones answer "no such user", **measured**, so Android's own tools show it bare.
  bionic could name it only from a passwd file laid over a partition's own, and then only with that partition's prefix, such as `system_`, **read**.
  And free today is not free for good: AOSP took 1 and 2 for tests in Android 9 and 3 in Android 14, **read**.
- **A number in the makers' range, 5000 to 5999, is named `oem_` and the number,** **read**, but makers fill that range: Samsung's own users run from 5003 or 5004 to 5678 on both phones, and Samsung runs an app and a daemon on two numbers no passwd file names, **measured**.
  So a number free on one maker's phone may be taken on another's, **inferred**.
- **`compass`, 1008, is named on every version since 1.6,** the one to weigh on a phone older than Android 9: [section 5](#5-choosing-another-user).

### What would change it

- A phone where a program runs as 3 or a file is owned by 3.
- A phone of another maker naming 3 anything but `sys`, which `id 3` shows.
- A program andrux ports that refuses uid 3.

## 4. Every AOSP user

- Every user in the header at `android16-qpr2-release`, by number.
- **Since** is the first release, of those read, whose header has the user under this name: 1.6, 2.3, 4.0, 4.1, 4.4, 6, 7, 8, 9 to 15, 16 and 16 QPR2.
  A user came in after the release before it in that list, and 1.6 is the oldest header available, **read** at each release's first tag.
- **What it is, gives and shares** says, in that order, what AOSP's comment makes the number, what code grants the number alone, with what its group gives where the number is mostly a group, and who else runs as it.
- **Known** grades what it gives, then who runs as it.
- A service is a background program that init, Android's first process, starts from the boot files; a service entry is one line that starts one.
- Every count of who runs as a number, and every "nothing runs as it", is for the boot files and app lists that an unprivileged user and an app could read on the two phones on Android 16, so a lower bound; on the third, seen as root at one moment, nothing ran as 1, 2, 3, 1003, 1007 or 1008 either.

| User | Since | What it is, gives and shares | Known |
|---|---|---|---|
| 0 `root` | 1.6 | The superuser, init's own number. Every check passes for it: permissions, the screen, sound, the log, every setting, `/sdcard`. 84 services on one phone, 131 on the other. | read; measured |
| 1 `daemon` | 9 | Unix's old account for background programs, kept for tests. Nothing; only bionic's test names it, to check its name. Nothing runs as it. | read; measured |
| 2 `bin` | 9 | Unix's old owner of programs, kept for tests. Nothing; AOSP's tests use it as the user that must be refused. Nothing runs as it. | read; measured |
| 3 `sys` | 14 | A group number shared with Linux and macOS, kept for tests; the user andrux suggests. Nothing; no code or test names it. Nothing runs as it. | read; measured |
| 1000 `system` | 1.6 | The system server and the apps that share its number. Nearly every check passes, as for root: permissions, the screen, sound, the log, every setting. 102 services on one phone and 169 on the other, and 85 and 97 apps. | read; measured |
| 1001 `radio` | 1.6 | Telephony and the modem. Protected broadcasts, real-time priority, the premium-text policy. The modem's daemons, 4 service entries on one phone and 26 on the other, and 13 apps. | read; measured |
| 1002 `bluetooth` | 1.6 | The Bluetooth stack. Five kernel powers for an app process only, real-time priority, networks of its own, Bluetooth addresses in the clear. 2 service entries on one phone and 1 on the other, and 3 apps on each. | read; measured |
| 1003 `graphics` | 1.6 | The boot animation and the screen's group. Captures and mirrors any display and sets its brightness without a permission. Only the boot animation. | read; measured |
| 1004 `input` | 1.6 | The group of raw input devices. Nothing as a number; as a group, every touch and key the kernel reports. Nothing runs as it. | read, measured; measured |
| 1005 `audio` | 1.6 | The group of the sound card's devices. Plays nothing as a number; as a group, the raw sound devices below Android's mixer, not tried. Nothing on one phone; on the Qualcomm phone, 36 services named `vendor.audio_tc` and a number. | read, measured; measured |
| 1006 `camera` | 1.6 | The group of the camera's devices. Only a media-statistics trust; as a group, raw camera access, not tried. Nothing runs as it. | read, measured; measured |
| 1007 `log` | 1.6 | The log's trusted number. Reads, clears and resizes every program's log, and so does the group. Nothing runs as it. | read; measured |
| 1008 `compass` | 1.6 | The first phones' compass-device owner; AOSP's device rules gave it sensors through Android 9. Nothing; only a statistics name table names it. Nothing runs as it. | read; measured |
| 1009 `mount` | 1.6 | A relic group of an old SD-card daemon. Nothing as a number; as a group, a storage chip's lifetime register where it exists. Nothing runs as it. | read, inferred; measured |
| 1010 `wifi` | 1.6 | The native Wi-Fi programs. The key store's Wi-Fi namespace, enterprise Wi-Fi certificates among it, and two Wi-Fi service exceptions. 12 service entries on each phone. | read; measured |
| 1011 `adb` | 1.6 | A historic debug-bridge group. Nothing. Nothing runs as it. | read; measured |
| 1012 `install` | 1.6 | A number the installer daemon borrows. A brief owner of an app's folder during an install; the group of every app's compiled-code folder, mode 0771. Nothing runs as it. | read; measured |
| 1013 `media` | 1.6 | The media server. Speaks for other apps to the sound mixer, plays with no app, acts for others in media resource management. 6 services on one phone, 9 on the other. | read; measured |
| 1014 `dhcp` | 1.6 | The old DHCP client. Nothing. Nothing runs as it. | read; measured |
| 1015 `sdcard_rw` | 1.6 | An old storage-write group with a few small jobs left. Nothing as a number. Nothing runs as it. | read; measured |
| 1016 `vpn` | 1.6 | The old VPN helpers. Its sockets survive a VPN change, it may route around a VPN, it can use VPN keys. One IPsec daemon on each phone. | read; measured |
| 1017 `keystore` | 1.6 | The key-storage service. Asks for an app's identity to attest a key; the service files its own keys under the number. One service on each phone. | read; measured |
| 1018 `usb` | 2.3 | The raw USB group. Nothing as a number; as a group, the raw USB devices. Nothing runs as it. | read; measured |
| 1019 `drm` | 4.0 | The old DRM server. A media-statistics trust; owns `/data/drm`. Nothing runs as it; AOSP's own server is disabled. | read; measured |
| 1020 `mdnsr` | 4.1 | The name-discovery daemon; 1020 was marked available in 4.0. Nothing. One service on each phone. | read; measured |
| 1021 `gps` | 2.3 | The satellite-positioning daemons. Nothing found. 2 service entries on one phone, 5 on the other. | read; measured |
| 1022 `unused1` | 4.0 | A retired number, NFC's in 2.3. Nothing, and no name from the C library. Nothing runs as it. | read, measured; measured |
| 1023 `media_rw` | 4.0 | The owner of the folder behind shared storage. As the owner, the storage roots; as a group, every file in `/data/media/0`. Nothing runs as it. | measured, read; measured |
| 1024 `mtp` | 4.0 | The USB file-transfer group. Nothing as a number; as a group, the MTP endpoints. Nothing runs as it. | read; measured |
| 1025 `unused2` | 4.1 | A retired number, NFC's in 4.0 alone. Nothing, and no name from the C library. Nothing runs as it. | read, measured; measured |
| 1026 `drmrpc` | 4.0 | The group for the secure world's DRM doors. Nothing as a number. Nothing runs as it. | read; measured |
| 1027 `nfc` | 4.1 | The NFC stack. Starts activities from the background, toggles Bluetooth and joins Wi-Fi without the usual checks. One service and 2 apps on each phone. | read; measured |
| 1028 `sdcard_r` | 4.1 | An old storage-read group that owns nothing live. Nothing. Nothing runs as it. | read; measured |
| 1029 `clat` | 4.4 | The IPv4-over-IPv6 translator. Its traffic is never counted. None in the boot files; the system server starts it on IPv6-only networks. | read; measured, read |
| 1030 `loop_radio` | 4.4 | A mesh-radio group that never shipped. Nothing. Nothing runs as it. | read; measured |
| 1031 `mediadrm` | 4.4 | The DRM plugins' group. A media-statistics trust; owns the plugins' folder. Nothing runs as it. | read; measured |
| 1032 `package_info` | 4.4 | The group that reads the installed-apps list. Nothing as a number; as a group, `/data/system/packages.list`. Nothing runs as it. | read; measured |
| 1033 `sdcard_pics` | 4.4 | An old photo-storage group nothing reads. Nothing. Nothing runs as it. | read; measured |
| 1034 `sdcard_av` | 4.4 | An old audio and video storage group nothing reads. Nothing. Nothing runs as it. | read; measured |
| 1035 `sdcard_all` | 4.4 | An old all-users storage group nothing reads. Nothing. Nothing runs as it. | read; measured |
| 1036 `logd` | 6 | The log daemon. Owns the log's sockets, but no log power, and its own log lines are thrown away. 3 services on each phone. | read, measured; measured |
| 1037 `shared_relro` | 6 | The owner of WebView's shared library files. The one caller WebView's updater believes about them. None in the boot files; the system server starts a short helper as it. | read; measured, read |
| 1038 `dbus` | 7 | The D-Bus broker of Android 7. Nothing. Nothing runs as it. | read; measured |
| 1039 `tlsdate` | 7 | The time-by-TLS daemon of Android 7. Nothing. Nothing runs as it. | read; measured |
| 1040 `mediaex` | 7 | The media file parser. A media-statistics trust; recognised only as itself. One service on each phone. | read; measured |
| 1041 `audioserver` | 7 | The sound server. Plays, records the microphone with no permission, and captures what others play, all with no app. 7 services on one phone, 4 on the other. | read, not run; measured |
| 1042 `metrics_coll` | 7 | The metrics collector of Android 7. Nothing. Nothing runs as it. | read; measured |
| 1043 `metricsd` | 7 | The telemetry daemon of Android 7. Nothing. Nothing runs as it. | read; measured |
| 1044 `webserv` | 7 | The web server daemon of Android 7. Nothing. Nothing runs as it. | read; measured |
| 1045 `debuggerd` | 7 | An unused crash-helper number. Nothing. Nothing runs as it. | read; measured |
| 1046 `mediacodec` | 7 | The video and sound codecs. Only a media-statistics trust. 3 services on one phone, 4 on the other. | read; measured |
| 1047 `cameraserver` | 7 | The camera server. Owns the camera's devices, plays with no app, may change other apps' permission switches. 5 services on one phone, 6 on the other. | read, measured; measured |
| 1048 `firewall` | 8 | A number named for a Linux firewall. Nothing. Nothing runs as it. | read; measured |
| 1049 `trunks` | 8 | AOSP's TPM daemon, which ran as it in Android 8. Nothing. Nothing runs as it. | read; measured |
| 1050 `nvram` | 8 | The access-controlled NVRAM store. Nothing. Nothing runs as it. | read; measured |
| 1051 `dns` | 8 | A label for the resolver's sockets. Charges traffic to others without a permission; a few DNS special cases. Nothing runs as it. | read; measured |
| 1052 `dns_tether` | 8 | The hotspot's DNS forwarder. Nothing more than others. None in the boot files; the network daemon starts `dnsmasq` as it while tethering. | read; measured, read |
| 1053 `webview_zygote` | 8 | The factory of WebView's rendering processes. Nothing. None in the boot files; the system server starts it on demand. | read; measured, read |
| 1054 `vehicle_network` | 8 | Android Automotive's car bus. Nothing on a phone. Nothing runs as it. | read; measured |
| 1055 `media_audio` | 8 | A group that once counted audio files' space. Nothing; only the installer daemon's space count names it. Nothing runs as it. | read; measured |
| 1056 `media_video` | 8 | A group that once counted video files' space. Nothing, as `media_audio`. Nothing runs as it. | read; measured |
| 1057 `media_image` | 8 | A group that once counted picture files' space. Nothing, as `media_audio`. Nothing runs as it. | read; measured |
| 1058 `tombstoned` | 8 | The crash-report collector. Nothing by number; its power is the system group. One service on each phone. | read; measured |
| 1059 `media_obb` | 8 | A group that once counted game expansion files' space. Nothing. Nothing runs as it. | read; measured |
| 1060 `ese` | 8 | The embedded secure element. Nothing. Nothing runs as it. | read; measured |
| 1061 `ota_update` | 8 | A label for system-update traffic, "System updates" in Settings. Nothing. Nothing runs as it. | read; measured |
| 1062 `automotive_evs` | 9 | A car's rear-view camera system. Nothing on a phone. Nothing runs as it. | read; measured |
| 1063 `lowpan` | 9 | The LoWPAN low-power network subsystem, a leftover. Two permissions nothing seems to check. Nothing runs as it. | measured, inferred; measured |
| 1064 `hsm` | 9 | The hardware security module subsystem, which AOSP's sample services use. Nothing. Nothing runs as it. | read; measured |
| 1065 `reserved_disk` | 9 | The key to a file system's reserved free space. Nothing as a number; as a group, the reserved blocks. Nothing runs as it. | read; measured |
| 1066 `statsd` | 9 | The statistics daemon. Four permissions by number, `DUMP` and usage statistics among them, if honoured with no app. One service on each phone. | measured, not run; measured |
| 1067 `incidentd` | 9 | The incident-report daemon. Five permissions by number, `DUMP` among them, if honoured with no app. One service on each phone. | measured, not run; measured |
| 1068 `secure_element` | 9 | The secure-element app. Little: protected broadcasts. One app on each phone. | read; measured |
| 1069 `lmkd` | 10 | The low-memory killer. Nothing by number; its power sits in its boot entry. One service on each phone. | read; measured |
| 1070 `llkd` | 10 | The live-lock daemon, not running. Nothing by number. Nothing runs as it. | read; measured |
| 1071 `iorapd` | 10 | A retired readahead daemon. Nothing. Nothing runs as it. | read; measured |
| 1072 `gpu_service` | 10 | The GPU statistics service. One permission, to offer statistics. One service on each phone. | measured; measured |
| 1073 `network_stack` | 10 | Network validation and the hotspot. Many network powers, its kernel powers for an app process only. Three apps on each phone. | read, inferred; measured |
| 1074 `gsid` | 10 | The generic system image service. Nothing; the daemon runs as root. Nothing runs as it. | read; measured |
| 1075 `fsverity_cert` | 11 | A name for fs-verity certificates in the key store. Nothing. Nothing runs as it. | read; measured |
| 1076 `credstore` | 11 | The digital-ID credential service. Asks for an app's identity to attest a key. One service on each phone. | read; measured |
| 1077 `external_storage` | 11 | The key to the raw SD card and USB drive mounts. Nothing as a number; as a group, `/mnt/media_rw`. Nothing runs as it. | read; measured |
| 1078 `ext_data_rw` | 11 | The group of apps' private folders on shared storage. As a group, with `media_rw`, every app's `Android/data`. Nothing runs as it. | inferred; measured |
| 1079 `ext_obb_rw` | 11 | The group of game data packs on shared storage. As a group, every app's `Android/obb`. Nothing runs as it. | inferred; measured |
| 1080 `context_hub` | 11 | The sensor processor's group. Nothing. Nothing runs as it. | read; measured |
| 1081 `virtualizationservice` | 13 | The virtual-machine daemon's number, named `virtmanager` in 12. Nothing; the daemon runs as `system`. Nothing runs as it. | read; measured |
| 1082 `artd` | 12 | The app-compiling service. Nothing found; owns one folder. 3 services on each phone. | read; measured |
| 1083 `uwb` | 12 | The ultra-wideband radio. A shared-user slot only. One service on the Qualcomm phone, none on the other. | read; measured |
| 1084 `thread_network` | 13 | The Thread mesh network. Nothing. Nothing runs as it. | read; measured |
| 1085 `diced` | 13 | The boot chain's identity daemon, DICE. Nothing. Nothing runs as it. | read; measured |
| 1086 `dmesgd` | 13 | The kernel-log watcher. Nothing; owns its fault-report folder. One service on each phone. | read; measured |
| 1087 `jc_weaver` | 13 | A Java Card chip's Weaver service. Nothing. Nothing runs as it. | read; measured |
| 1088 `jc_strongbox` | 13 | A Java Card chip's StrongBox service. Nothing. Nothing runs as it. | read; measured |
| 1089 `jc_identitycred` | 13 | A Java Card chip's identity-credential service. Nothing. Nothing runs as it. | read; measured |
| 1090 `sdk_sandbox` | 13 | A bookkeeping name for the ad sandbox's processes, which run as 20000 and up. Nothing. Nothing runs as it. | read; measured |
| 1091 `security_log_writer` | 13 | The group that writes the security log. Nothing as a number. Nothing runs as it. | read; measured |
| 1092 `prng_seeder` | 14 | The random-number seeder. Owns the hardware random-number device. One service on each phone. | read, measured; measured |
| 1093 `uprobestats` | 15 | The uprobestats daemon, statistics from the kernel's probes. Four permissions by number, to watch and steer app launches, if honoured with no app. One service on each phone. | measured, not run; measured |
| 1094 `cros_ec` | 16 | A Chromebook embedded controller's number. Nothing. Nothing runs as it. | read; measured |
| 1095 `mmd` | 16 | The memory management daemon's number. One permission, to offer statistics. Nothing runs as it. | measured; measured |
| 1096 `update_engine_log` | 16 | The group that reads the update engine's logs. Nothing as a number. Nothing runs as it. | read; measured |
| 1097 `ap_firmware` | 16 QPR2 | The newest group, for the main chip's firmware files. Nothing yet. Nothing runs as it. | read; measured |
| 2000 `shell` | 1.6 | The adb shell. adb's powers without root: commands to every service, installs, input, screenshots, every secure setting, `/sdcard` with no app. 2 services on one phone, 4 on the other, and every adb session. | read; measured, read |
| 2001 `cache` | 1.6 | The group of the update-staging folders. Nothing as a number; as a group, those folders. Nothing runs as it. | measured; measured |
| 2002 `diag` | 1.6 | The makers' diagnostic group. Nothing as a number; as a group, Qualcomm's log folders on the Qualcomm phone. Nothing runs as it. | read, inferred; measured |
| 3001 `net_bt_admin` | 1.6 | Bluetooth's any-socket group. Nothing; the kernels read don't check it. Nothing runs as it. | read; measured |
| 3002 `net_bt` | 1.6 | Bluetooth's narrower socket group. Nothing; the kernels read don't check it. Nothing runs as it. | read; measured |
| 3003 `inet` | 1.6 | The network-access group. As a group, name lookups and the choice of a network; on the kernels read, a socket needs no group. Nothing runs as it. | inferred, read; measured |
| 3004 `net_raw` | 1.6 | The raw-socket group. Nothing, as a number or a group on Google's kernels. Nothing runs as it. | read; measured |
| 3005 `net_admin` | 1.6 | The network-configuration group. Little by itself. Nothing runs as it. | read; measured |
| 3006 `net_bw_stats` | 4.0 | The data-usage statistics group. Nothing. Nothing runs as it. | read; measured |
| 3007 `net_bw_acct` | 4.0 | The group that guards the network tables. As a group, the per-app firewall rules and byte counters, if SELinux lets a user in. Nothing runs as it. | read; measured |
| 3009 `readproc` | 7 | The group that sees every process. As a group, all of `/proc`, mounted `hidepid=invisible,gid=3009`. Nothing runs as it. | measured; measured |
| 3010 `wakelock` | 7 | The group that may keep the phone awake. As a group, the wake-lock files; an app process also gets the power to block sleep. Nothing runs as it. | read; measured |
| 3011 `uhid` | 9 | The group of virtual keyboards and touch. As a group, `/dev/uinput` and `/dev/uhid`: input Android can't tell from real. Nothing runs as it. | read, measured; measured |
| 3012 `readtracefs` | 13 | The group that reads the kernel's trace files. Nothing as a number. Nothing runs as it. | read; measured |
| 3013 `virtualmachine` | 15 | A group for processes that may start virtual machines. As a group, one scheduling power, for an app process. Nothing runs as it. | read; measured |
| 9997 `everybody` | 6 | The group every app holds. As a group, what every app of one Android user may read. Nothing runs as it. | read; measured |
| 9998 `misc` | 1.6 | The group of the system's misc folder. As a group, new folders in `/data/misc`. Nothing runs as it. | read; measured |
| 9999 `nobody` | 1.6 | The account for untrusted work. Only what every number below 10000 gets. 15 services on each phone, tracing among them. | read; measured |

## 5. Choosing another user

- A user's number carries at most one area of privilege: a power that comes from the number alone is held by every program that user runs, and the number is shared with whatever of Android's runs as it, **inferred** from section 4.
- Every other ability is a group, added to a user while it keeps its own number.
- Any of them is taken the same way as `sys`, and root enters any of them untaken.
- The numbers worth weighing, by area, each with what it gives and what it shares:
  - **Nothing at all:** `sys`, the suggested one, `bin` and `daemon`, section 3; `compass` 1008, named since Android 1.6, so the one with a name on a phone older than Android 9, though no AOSP test pins it, and AOSP's device rules gave it sensor devices through Android 9, **read**, as a maker's rules still could, **inferred**; and `trunks` 1049, whose TPM daemon ran as it in Android 8, **read**.
  - **The screen:** `graphics` 1003 captures and mirrors any display and sets its brightness, **read**, a screenshot as it **measured** on Android 14; it shares the number only with the boot animation, **measured**, which ends once the phone has booted; every program of that user could then take screenshots unasked, or blank or tint the screen until undone, **inferred**.
  - **Sound:** `audioserver` 1041 plays, records the microphone and captures what others play, with no app, every check **read**, none run on Android 16; it shares the number with Android's sound server and the makers' sound services, so a stray `kill -9 -1`, which kills every process its user may signal, stops the phone's sound until init restarts them, **inferred**.
  - **The camera:** `cameraserver` 1047 owns the camera's devices, plays sound with no app and may change other apps' permission switches, **read** and **measured**; it shares the number with the camera service.
  - **adb's powers without root:** `shell` 2000 has `pm`, `am`, `cmd`, `input`, `screencap`, every secure setting and `/sdcard` with no app, **read**, a key press, a screenshot, a setting read and `/sdcard` **measured** on Android 14; it shares the number with every adb session.
  - **The log:** no number; the group `log` carries the same trust as the number, **read**, for a user below 10000, **measured**.
  - **Shared storage:** no number; the group `media_rw` opens `/data/media/0`, **measured**.
  - **Never:** `root` 0 and `system` 1000, the two numbers every check obeys, **read**.

### Groups worth knowing

Each is a group a user can hold beside its own number; a taken user gets `inet`, the rest are opt-in.
**Measured** on Android 14 as `sys`, without the group and with it, unless the last column says otherwise.

| Group | What it gives | Known |
|---|---|---|
| `media_rw` 1023 | every file in `/data/media/0`, the folder behind shared storage | measured, on Android 16 too |
| `inet` 3003 | host names: without it none resolves, while a connection by address works; on a kernel up to 4.9, or 4.14 as Android 9 had it, every socket is refused without it | measured; the kernels read |
| `readproc` 3009 | every process in `/proc`, mounted `hidepid=invisible,gid=3009`: `ps` went from 3 programs to all 712 | measured |
| `log` 1007 | every program's log with `logcat`, to read, clear and resize; nothing for a number above 10000 with no app | reading measured, the rest read |
| `package_info` 1032 | the installed-apps list, `/data/system/packages.list`, which maps app numbers to names | measured |
| `wakelock` 3010 | the wake-lock files, to keep the phone awake for a job | measured that they open, no lock tried |
| `input` 1004 | the raw key and touch events in `/dev/input`, every key typed among them | measured |
| `uhid` 3011 | `/dev/uinput` and `/dev/uhid`: keyboards and touchscreens Android can't tell from real ones | measured that they open, the rest read |
| `external_storage` 1077 | `/mnt/media_rw`, where SD cards and USB drives are mounted | measured that it opens |
| `graphics` 1003 | the display devices in `/dev/dri` and `/dev/graphics`, for a native compositor; the screen-capture power stays with the number | measured on Android 16, inferred |
| `audio` 1005 | the sound card's raw devices, held by the maker's sound driver while Android runs | measured that they open, inferred |

## 6. What is still open

- **The numbers of new users,** those `adduser` makes for a name of one's own.
  They start at 89000 today, and Android takes every number from 10000 up for an app: in Doze, the deep sleep of a phone lying still, and in battery saver such a number lost its whole network, while 3 and 9000 kept theirs, **measured** on Android 14 in three runs.
  From Android 15 on the same rule is on all the time, **read** in `NetworkPolicyManagerService.java`; a range below 10000, where it never applies, is being weighed.
- **Sound on Android 16 QPR2, and the sound server's user.**
  A number with no app is refused there, **measured**, and only `root`, `system`, `shell`, `media`, `audioserver` and `cameraserver` pass, **read**, not run.
  So andrux needs one sound server that every user's programs send sound to, such as PulseAudio; it could run as `audioserver`, as `shell`, as `root` or as an app of andrux's own.
- **Recording, the camera's devices and the sound card's own:** which of them work for a user that holds the number or the group is not tried.
- **The files each number owns:** not counted yet as root on any phone.
- **With Android's own userspace stopped:** who may open a connection then, with `inet` and without it, is not measured.
- **Other makers and other versions.**
  Everything measured comes from three Samsung phones, two on Android 16 and one on Android 14; a phone of another maker, and Android 7 to 13 and 15, are not measured.

## 7. How this was checked

- **AOSP's source** at `android16-qpr2-release`, 28 projects cloned from android.googlesource.com on 2026-11-26: `bionic`; eleven of `system/`, `core`, `logging`, `security`, `netd`, `vold`, `memory/lmkd`, `extras`, `gsid`, `update_engine`, `media` and `chre`; four of `frameworks/`, `base`, `av`, `native` and `opt/telephony`; nine of `packages/modules/`, `Connectivity`, `adb`, `StatsD`, `Virtualization`, `Uwb`, `DnsResolver`, `NetworkStack`, `Wifi` and `Bluetooth`; `packages/providers/MediaProvider`, `hardware/interfaces` and `external/perfetto`.
- **The header's history:** `android_filesystem_config.h` at the first tag of 1.6, 2.3, 4.0.1, 4.1.1, 4.4 and 6.0 to 15, and at `android16-release`, fetched from android.googlesource.com on 2026-11-26.
- **Two phones on Android 16:** Samsung's, on One UI 8.5, Android 16 QPR2, one with Samsung's Exynos chip and one with Qualcomm's, read without root on 2026-11-26 and 2026-11-27.
  - As an unprivileged user, a number with no app, in the root solution's SELinux context: past SELinux, Android's second, rule-based lock, but not past the files' modes.
  - As an app, a terminal app, which sees less of the maker's files.
  - What was read: the boot files' services by user, the permission files, the passwd and group files, the device nodes and `/sys` files by group, `/proc`'s mount, the owners of the system files, and `id` for numbers; and one sound test as each.
- **A third phone, as root:** a Galaxy A53 on Android 14, kernel 5.10, on 2026-12-22, each number entered from root in the root solution's SELinux context, which allows everything, so what was refused was refused by the number.
  - What was read: the running programs by user; what thirteen numbers, 3, 9000 and 89000 among them, reach by themselves; what thirteen groups add to 3; the network of seven, and of 3 without `inet`, in Doze, in battery saver and in neither, three runs; one second of silence played as ten.
- **Android's kernels:** `net/ipv4/af_inet.c` in Android's own branches 3.18, 4.4, 4.9, 4.14, 4.19 and 5.4, read on 2026-12-22.
- **Beside them:** the nameless-number test in a user namespace on a Linux PC; `getent` on Arch Linux; Alpine's `passwd` and `group` in its `aports`, read on 2026-12-22; Debian's `passwd.master` and `at`'s `configure.ac` on salsa.debian.org, read on 2026-11-27; and termux-packages for its `at` recipe.
- Every citation of the research behind this page was opened again by a second reader, and the page's key lines were checked again in the clones on 2026-11-27.
