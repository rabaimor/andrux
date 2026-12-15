# su

Why andrux's `su` is its own, and how it works; started 2026-11-26, its way built on 2026-12-06; between users through sshd since 2026-12-13, proved on the a53 before OpenSSH is in the release.

## 1. Why the root solution's su can't serve every user

- Root solutions grant `su` by uid. KernelSU keeps only uids that belong to an installed app: its own kernel code prunes every other entry after each boot and whenever the app list changes (read in its source at 3.2.5).
- So a user of andrux's own, with a uid no app has, can't stay on KernelSU's list; Magisk keeps grants by uid in its own database and would allow it.
- `/data` is mounted `nosuid`, so no setuid `su`, `sudo` or `doas` can work from andrux's tree.

## 2. The door

- `su` is `usr/bin/su`, for Android's own sh. Typed by root, it enters the door itself, `usr/sbin/enter`, which root alone may run.
- Without a dash, the session starts in the folder `su` was typed in, when the user may enter it and it is the same folder by its device and inode, since the session runs in init's view, where the same path can name another folder than in the caller's; else in its home.
- Typed by any other user, it goes through sshd: a stock OpenSSH, built against bionic, which finds andrux's users through andrux's lookup library and drops to each user by itself. `su B` typed by A runs `ssh B@127.0.0.1` with A's own key, which B's `~/.ssh/authorized_keys` must hold, as a password on Linux.
- With a dash, sshd's own login shell in B's home; without it, the folder `su` was typed in when it is the same folder there by its device and inode, else the home, then B's shell, whatever shell that is. With `-c`, the command goes to B's shell whole, and its exit code is `su`'s.
- The phone's own host keys are listed in `etc/ssh/ssh_known_hosts` for `127.0.0.1`, as Linux's system-wide known hosts, so `su` never asks about them.
- So `su` between users needs sshd running. With sshd stopped, `su` says so in one line, with how root starts it, `enter root -c 'dinitctl start sshd'`; the installer installs sshd and never starts it.
- `initrc` writes Android's own variables and each user's `PATH`, as the door gives them, into `run/sshd/android-environ.conf` at every start, as sshd's own `SetEnv` lines, and the openssh package's `etc/ssh/sshd_config.d/50-android-environ.conf` is a link to it, as Linux's `/etc/resolv.conf` leads into `/run`: Linux fills a login's environment through PAM, which Android lacks, and Android's tools that start Java, as `uiautomator`, need `BOOTCLASSPATH` and its kin. sshd itself is stock.
- It works on every root solution, and no root code of andrux's own runs.
- What would change it: KernelSU accepting grants for uids with no app, or a need a small root broker serves better.
