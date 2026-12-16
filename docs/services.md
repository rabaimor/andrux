# Services

The service manager; started 2026-11-26, brought in line with 2026-12-16, the boot hook added at 07:34.

- dinit runs as root, started by `usr/bin/initrc` from any root shell, and orders, starts, restarts and supervises services, each as the user its file names, with per-user instances.
- It is used under its own names, `dinit` and `dinitctl`: a `systemctl` that is not systemd would promise behaviour it doesn't have.
- systemd itself can't do the job: it must be the first process, which on Android is Android's own init.
- No runit: dinit builds against bionic and runs on the phones.
- At boot, `initrc` is the one entry, called by each root solution's own early hook (12-16 07:34): a file there runs `/data/sysroot/usr/bin/initrc`, or the root its layout names, as root, once `/data` is mounted. `initrc` starts dinit in a session of its own and returns once dinit answers, so a hook that waits for it holds the boot only that long. The file is its root solution's, in that root solution's folder, the one thing of andrux's outside the root; an `init.rc` line would need a writable system partition.
- The hooks, recalled from each root solution's own documentation, not yet measured by a boot:

| Root solution | Early hook, `/data` mounted, waited for | Late hook, not waited for |
|---|---|---|
| Magisk | `/data/adb/post-fs-data.d/` | `/data/adb/service.d/` |
| KernelSU | `/data/adb/post-fs-data.d/` | `/data/adb/service.d/` |
| APatch | `/data/adb/post-fs-data.d/` | `/data/adb/service.d/` |

- A file in either folder is a script, executable, run as root in the root solution's own SELinux domain; the early one is the one decided, since services then start before apps do. With no root solution, the same line runs from whatever root shell the phone has, by hand.
