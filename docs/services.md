# Services

The service manager; started 2026-11-26, brought in line with 2026-12-16.

- dinit runs as root, started by `usr/bin/initrc` from any root shell, and orders, starts, restarts and supervises services, each as the user its file names, with per-user instances.
- It is used under its own names, `dinit` and `dinitctl`: a `systemctl` that is not systemd would promise behaviour it doesn't have.
- systemd itself can't do the job: it must be the first process, which on Android is Android's own init.
- No runit: dinit builds against bionic and runs on the phones.
- Which hook starts `initrc` at boot is open: a root solution's boot folder puts a file outside the tree, and an `init.rc` line needs a writable system partition.
