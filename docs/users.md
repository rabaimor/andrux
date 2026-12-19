# Which user do I choose?

Every user Android defines, what each one's number gives, and which one andrux logs you in as; started 2026-11-26, rewritten 2026-11-27.
It grows as findings come in: a measurement that settles an open item, or a phone of another maker, goes where it belongs.
Checked against AOSP's source at `android16-qpr2-release` and on two Samsung phones on One UI 8.5, Android 16, read as an unprivileged user and as an app, without root: [section 7](#7-how-this-was-checked).
Each claim says how it is known: **read** in source code, **measured** on a device, or **inferred**, a conclusion drawn from those.

- [1. What a user is on Android](#1-what-a-user-is-on-android)
- [2. How andrux names and homes its users](#2-how-andrux-names-and-homes-its-users)
- [3. The default, bin](#3-the-default-bin)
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
- So every number below 10000 sees every installed package and is exempt from the network's per-app blocking and from the log's consent prompt, **read**.
- **Sound and shared storage need an app, with a few exceptions.**
  On Android 16 QPR2 the sound mixer gives a fixed identity only to `root`, `system`, `shell`, `media`, `audioserver` and `cameraserver`, and refuses a new stream from any other caller with no app, **read** in `frameworks/av/media/libaudiopermission/NativePermissionController.cpp`, `getFixedPackageName`.
  The same player was refused as a user with no app on one phone and played as an app on the other, **measured**.
- Android 16's first release kept that check behind a switch, and Android 15 had none, **read** at `android16-release` and `android15-release`.
- `/sdcard` is served by MediaProvider, which asks every caller which app it is; only `root` and `shell` skip the question, **read** in `packages/providers/MediaProvider/jni/MediaProviderWrapper.cpp`, and a user with no app is refused, **measured**.
- The group `media_rw` reaches the real folder behind it, `/data/media/0`, **measured**.

## 2. How andrux names and homes its users

- andrux keeps Android's users as they are and gives each what Linux expects of a user: a home, a shell, and one name that every tool agrees on.
- Every Android user gets a working home on its first `su`, never ahead of time: the first `su nobody` makes `home/nobody` from `etc/skel`, so a phone holds homes only for the users someone has used.
- A user goes by its Android name everywhere: `whoami` prints it, `ls -l` shows its files as its own, its home is `home/<name>` under `/data/sysroot`, and `ssh <name>@<phone>` reaches it.
- `root` is the one exception: its home is `/data/sysroot/root`, beside `home/`, as on Linux: [layout](layout.md).
- An alias for a user, and another user as someone's default, are always opt-in.
- shadow's own `useradd`, stock, makes a user of a free number, its lines in `etc/passwd` and `etc/group`, which the door, `su` and ssh read; a user no line lists, an app's among them, is answered by the compat library, `libbionic-compat`, from Android's own ids, written nowhere, and the door makes only its home; its shell field stays empty unless one is given, so the user follows the system's default shell: [configuration](config.md).
- A name only andrux's table holds shows in andrux's tools alone: Android's own, such as `ls -l` and `ps` in `/system/bin`, print the bare number, **inferred** from bionic's lookup in section 1.
- Abilities come mostly from supplementary groups, given at login: the default user's follow Linux, what a plain Linux user reaches, as close as Android allows, and their list is still open: [section 6](#6-what-is-still-open).
- `su` from root enters any user; between other users it waits for andrux's own ssh door: [su](su.md).

## 3. The default, bin

- andrux logs everyone in as `bin`, uid 2, by default, on every install.
- Logged in as it, `whoami` prints `bin`, files show as owned by `bin`, the home is `home/bin` under `/data/sysroot`, and `ssh <phone>` lands as `ssh bin@<phone>`.
- It is one of AOSP's own users, so bionic names it from its built-in table: Android's own tools and Termux's packages print `bin`, and no maker's file can rename it, **read** in `getpwuid_internal`.
- It is named from Android 9 on and a bare number before, so on a phone older than Android 9 this default has no name, **read** in the header at `android-8.0.0_r1` and `android-9.0.0_r1`; both phones answer `uid=2(bin)`, **measured**.
- AOSP keeps it, with `daemon` and `sys`, "for tests like LTP and should only be used for testing", **read** in the header; LTP is the Linux Test Project, which checks the kernel and expects the classic accounts to exist.
- Nothing of Android's runs as it, and no device or system file has it as its group, on both phones, **measured** short of root.
- AOSP's own tests use it as the user that must get nothing, **read**:
  - SurfaceFlinger, which draws the screen, runs its credential tests as `bin` "as a non-supported user" and expects refusal, in `frameworks/native/services/surfaceflinger/tests/Credentials_test.cpp`.
  - The log daemon's test checks that `bin` cannot set the log size, in `system/logging/logd/logd_test.cpp`.
- So a change in Android that let `bin` reach the screen or the log would fail those tests, **inferred**.
- bionic's own test pins the number and the name, `bin` 2, as it pins `daemon` 1, **read** in `bionic/tests/grp_pwd_test.cpp`, `getpwnam_platform_ids`.

### Why a name matters

- A program that asks who runs it and gets no name stops: as a nameless number in a user namespace on a Linux PC, `whoami` answered "cannot find name for user ID 4321" and `ssh` stopped with "No user exists for uid 4321", **measured**.
- Given a name, the same `ssh` went on to connect, **measured**.
- A user namespace is a view in which the kernel shows a process another number for itself, so the test needed no root.
- Termux's packages, whose recipes are andrux's source of Android's patches, look a user up through a stand-in for bionic's lookup, a patch to the C library's header: it keeps bionic's name, gives Termux's own home and shell, and passes a missing name on as missing, **read** in termux-packages' `ndk-patches/30/pwd.h.patch`.
- So a program built from those recipes stops the same way on a nameless number, **inferred**.

### The alternatives

- **`daemon`, 1, is nearly as good:** named from Android 9 on, nothing runs as it and nothing trusts it, **read** and **measured**.
  It loses on one point: some Linux programs still run as `daemon`; upstream `at`, the scheduler of one-off jobs, looks its service user up by name and installs itself setuid to it, `daemon` by default, **read** in `at`'s `configure.ac` and in the lines Termux's `at` recipe removes.
  Setuid means a program runs as its file's owner, whoever starts it: with people logged in as `daemon`, such a program would run as them for every user, so a fault in it would reach their files, **inferred**.
  And no AOSP test pins what `daemon` may do, **read**.
- **`sys`, 3, is a group number by its own comment,** "A group with the same gid on Linux/macOS/Android", and is named only from Android 14 on, **read**.
- **A free low number, such as 4 or 10, has no name:** both phones answer "no such user", **measured**, so Android's own tools show it bare, and Termux's packages stop on it, **inferred**.
  bionic could name it only from a passwd file laid over a partition's own, and then only with that partition's prefix, such as `system_`, **read**.
  And free today is not free for good: AOSP took 1 and 2 for tests in Android 9 and 3 in Android 14, **read**.
- **A number in the makers' range, 5000 to 5999, is named `oem_` and the number,** **read**, but makers fill that range: Samsung's own users run from 5003 or 5004 to 5678 on both phones, and Samsung runs an app and a daemon on two numbers no passwd file names, **measured**.
  So a number free on one maker's phone may be taken on another's, **inferred**.
- **`compass`, 1008, is named on every version since 1.6,** the one to weigh on a phone older than Android 9: [section 5](#5-choosing-another-user).

### Linux numbers them differently

- Below 1000, Unix systems number their accounts differently, only 0 for root the same everywhere, **inferred** from the two below.
- Arch Linux has `bin` 1 and `daemon` 2, no user 3 and `sys` only as a group, **measured** with `getent`; Debian has `daemon` 1, `bin` 2 and `sys` 3, as AOSP does, **read** in base-passwd's `passwd.master`.
- So a file owned by 2 shows as `bin` on the phone and as `daemon` on Arch Linux, and a copy that keeps numbers, as `tar` can, keeps the number, not the name, **inferred**.

### What would change it

- The root reads finding a process or a file of uid 2 on a phone: [section 6](#6-what-is-still-open).
- A phone of another maker naming 2 anything but `bin`, which `id 2` shows.
- A program andrux ports that refuses uid 2.
- andrux's own lookup built first, naming every number from andrux's table: then a free number would lose its name only in Android's own tools, and the case for `bin` would rest on that name and on AOSP's tests.

## 4. Every AOSP user

- Every user in the header at `android16-qpr2-release`, by number.
- **Since** is the first release, of those read, whose header has the user under this name: 1.6, 2.3, 4.0, 4.1, 4.4, 6, 7, 8, 9 to 15, 16 and 16 QPR2.
  A user came in after the release before it in that list, and 1.6 is the oldest header available, **read** at each release's first tag.
- **What it is, gives and shares** says, in that order, what AOSP's comment makes the number, what code grants the number alone, with what its group gives where the number is mostly a group, and who else runs as it.
- **Known** grades what it gives, then who runs as it.
- A service is a background program that init, Android's first process, starts from the boot files; a service entry is one line that starts one.
- Every count of who runs as a number, and every "nothing runs as it", is for the boot files and app lists that an unprivileged user and an app could read on both phones, so a lower bound until the root reads: [section 6](#6-what-is-still-open).

| User | Since | What it is, gives and shares | Known |
|---|---|---|---|
| 0 `root` | 1.6 | The superuser, init's own number. Every check passes for it: permissions, the screen, sound, the log, every setting, `/sdcard`. 84 services on one phone, 131 on the other. | read; measured |
| 1 `daemon` | 9 | Unix's old account for background programs, kept for tests. Nothing; only bionic's test names it, to check its name. Nothing runs as it. | read; measured |
| 2 `bin` | 9 | Unix's old owner of programs, kept for tests; andrux's default. Nothing; AOSP's tests use it as the user that must be refused. Nothing runs as it. | read; measured |
| 3 `sys` | 14 | A group number shared with Linux and macOS, kept for tests. Nothing; no code or test names it. Nothing runs as it. | read; measured |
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
- `su <user>` reaches any of them, its home made on first use; making one of them someone's default is opt-in.
- The numbers worth weighing, by area, each with what it gives and what it shares:
  - **Nothing at all:** `bin`, the default, and `daemon` 1, section 3; `compass` 1008, named since Android 1.6, so the one with a name on a phone older than Android 9, though no AOSP test pins it, and AOSP's device rules gave it sensor devices through Android 9, **read**, as a maker's rules still could, **inferred**; and `trunks` 1049, whose TPM daemon ran as it in Android 8, **read**.
  - **The screen:** `graphics` 1003 captures and mirrors any display and sets its brightness, **read**; it shares the number only with the boot animation, **measured**, which ends once the phone has booted; every program of that user could then take screenshots unasked, or blank or tint the screen until undone, **inferred**.
  - **Sound:** `audioserver` 1041 plays, records the microphone and captures what others play, with no app, every check **read** and none run; it shares the number with Android's sound server and the makers' sound services, so a stray `kill -9 -1`, which kills every process its user may signal, stops the phone's sound until init restarts them, **inferred**.
  - **The camera:** `cameraserver` 1047 owns the camera's devices, plays sound with no app and may change other apps' permission switches, **read** and **measured**; it shares the number with the camera service.
  - **adb's powers without root:** `shell` 2000 has `pm`, `am`, `cmd`, `input`, `screencap`, every secure setting and `/sdcard` with no app, **read**; it shares the number with every adb session.
  - **The log:** no number; the group `log` carries the same trust as the number, **read**.
  - **Shared storage:** no number; the group `media_rw` opens `/data/media/0`, **measured**.
  - **Never:** `root` 0 and `system` 1000, the two numbers every check obeys, **read**.

### Groups worth knowing

Each is a group a user can hold beside its own number; which ones the default user gets is still open: [section 6](#6-what-is-still-open).

| Group | What it gives | Known |
|---|---|---|
| `media_rw` 1023 | every file in `/data/media/0`, the folder behind shared storage | measured |
| `inet` 3003 | name lookups and the choice of a network; on the kernels read, a socket needs no group | inferred, read |
| `readproc` 3009 | every process in `/proc`, which is mounted `hidepid=invisible,gid=3009`, so `ps` and `top` see the whole phone | measured |
| `log` 1007 | every program's log with `logcat`, to read, clear and resize | read |
| `package_info` 1032 | the installed-apps list, `/data/system/packages.list`, which maps app numbers to names | read |
| `wakelock` 3010 | the wake-lock files, to keep the phone awake for a job | read |
| `input` 1004 | the raw key and touch events in `/dev/input`, every key typed among them | read, measured |
| `uhid` 3011 | `/dev/uinput` and `/dev/uhid`: keyboards and touchscreens Android can't tell from real ones | read, measured |
| `graphics` 1003 | the display devices in `/dev/dri` and `/dev/graphics`, for a native compositor; the screen-capture power stays with the number | measured, inferred |
| `audio` 1005 | the sound card's raw devices, held by the maker's sound driver while Android runs | measured, inferred |

## 6. What is still open

- **The root reads.**
  A read-only script, not yet run, measures what section 4 could read only short of root: every process with its user, part 1; the files each number from 1 to 9999 owns on `/data` and the system partitions, part 2; each group as one more group of a user, part 3; the devices and storage a native compositor would meet, part 4; and one second of silence played as `shell` and as `audioserver`, part 5.
- **The default user's groups.**
  They follow Linux: what a plain Linux user reaches, in `/dev` and elsewhere, as close as Android allows, and what a plain Linux user lacks, such as raw input, stays opt-in.
  The list waits for part 3, which measures each group on the phones.
- **The sound server's user.**
  No user without an app can play on Android 16 QPR2, so andrux needs one sound server that every user's programs send sound to, such as PulseAudio; it could run as `audioserver`, as `shell`, as `root` or as an app of andrux's own, and part 5 tests the first two, which so far are read, not run.
- **The numbers `useradd` hands out.**
  8000 to 9996 have no name on a phone launched with Android 10 or later and an `oem_` name on an older one, **read** and **measured**; the range, and what a number is checked against before it is handed out, are not settled.
- **How another default user, or an alias, is set:** opt-in by decision, its setting not designed.
- **Other makers and older versions.**
  Everything measured comes from two Samsung phones on Android 16; a phone of another maker, and Android 9 to 15, are not measured.

## 7. How this was checked

- **AOSP's source** at `android16-qpr2-release`, 28 projects cloned from android.googlesource.com on 2026-11-26: `bionic`; eleven of `system/`, `core`, `logging`, `security`, `netd`, `vold`, `memory/lmkd`, `extras`, `gsid`, `update_engine`, `media` and `chre`; four of `frameworks/`, `base`, `av`, `native` and `opt/telephony`; nine of `packages/modules/`, `Connectivity`, `adb`, `StatsD`, `Virtualization`, `Uwb`, `DnsResolver`, `NetworkStack`, `Wifi` and `Bluetooth`; `packages/providers/MediaProvider`, `hardware/interfaces` and `external/perfetto`.
- **The header's history:** `android_filesystem_config.h` at the first tag of 1.6, 2.3, 4.0.1, 4.1.1, 4.4 and 6.0 to 15, and at `android16-release`, fetched from android.googlesource.com on 2026-11-26.
- **The phones:** two Samsung phones on One UI 8.5, Android 16 QPR2, one with Samsung's Exynos chip and one with Qualcomm's, read without root on 2026-11-26 and 2026-11-27.
  - As an unprivileged user, a number with no app, in the root solution's SELinux context: past SELinux, Android's second, rule-based lock, but not past the files' modes.
  - As an app, a terminal app, which sees less of the maker's files.
  - What was read: the boot files' services by user, the permission files, the passwd and group files, the device nodes and `/sys` files by group, `/proc`'s mount, the owners of the system files, and `id` for numbers; and one sound test as each.
- **Beside them:** the nameless-number test in a user namespace on a Linux PC; `getent` on Arch Linux; Debian's `passwd.master` and `at`'s `configure.ac` on salsa.debian.org, read on 2026-11-27; and Termux's tree, termux-packages, for its passwd stand-in and its `at` recipe.
- Every citation of the research behind this page was opened again by a second reader, and the page's key lines were checked again in the clones on 2026-11-27.
