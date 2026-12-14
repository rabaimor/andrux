# Services

The service manager; started 2026-11-26.

- dinit runs as root, started at boot by the root solution's boot hook, and orders, starts, restarts and supervises services, each as the user its file names, with per-user instances.
- It is used under its own names, `dinit` and `dinitctl`: a `systemctl` that is not systemd would promise behaviour it doesn't have.
- systemd itself can't do the job: it must be the first process, which on Android is Android's own init.
- If dinit won't build against bionic, runit takes its place, as Termux's own services prove on Android, without an order between services.
