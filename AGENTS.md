# AGENTS.md

Read before touching anything of andrux's. The current direction, short; its record is [docs/direction.md](docs/direction.md). Where work disagrees with a line here, this file wins.

## The goal

- Complete Android toward a full Linux system: no chroot, no container, no virtual machine; Android's own tools stay first-class.
- Universal Android packages, built from source against bionic, are the focus; musl only for a program that exists for nothing else.
- **Android packages, never andrux packages:** whoever installs has every program built for their own root and folders, by the installer at first and by a plain `apk add` or an upgrade ever after. This is the main practical reason everything is built from source; a package built already serves only who keeps the default folders.
- **Source first, on the phone itself:** installing and updating build the packages on the phone, in a temporary build environment that goes away after, from the public recipes, with the user's own choices compiled in. Nothing assumes a PC, or one faster than the phone. Built packages come second: a folder of them given to the installer, or a repository, as an option.
- **What is public is what there is:** nothing is built from a recipe or a source that is not online already, so the public repositories never have anything to catch up with.

## The stance

- **The user's choice comes first, then faithfulness, then minimalism.** Where andrux must choose for everyone, or leaving a thing out would cost most users, it takes the most faithful path; everywhere else the base is the most minimal and efficient one, and everything beyond it an opt-in, as many as can be offered, so no one's needs start out left out.
- **Every non-standard part is done the way a proper Linux system does it.** A workaround that a proper solution would one day replace is replaced now, while it is cheap; nothing leans on a shaky foundation.
- **Default behaviour is as close to Linux's default as it can get;** every opinion beyond it, a group, a shell, a service started, is an opt-in, and one owner's choice never changes anyone else's default.
- **Native, never redirected:** paths outside the root work as Android has them, and andrux's own are compiled in; no interception layer, no overhead.
- **As on a regular Linux distribution,** Alpine the reference: a minimal base, stock upstream, stock config, everything heavier a package one adds, installed but not started until its owner enables it. A question is answered from Alpine, then from other distributions, never by designing an andrux version.
- **Minimal and self-contained, the fewest moving parts.** The base stands on dinit and busybox, both static, and nothing else: no ssh, no network, no library, no environment variable required.
- **Any root, in any state, gets a complete system:** early boot, an exploit's bare shell, recovery, or su in a booted phone. Nothing assumes its caller.
- **The environment is set whole by design,** every value a Linux program expects written to its correct value from Linux's standards, never added after something fails.
- **su, passwd and doas are the stock setuid programs, started by the kernel:** `initrc` mounts the root onto itself without Android's `nosuid`, that one mount alone. **sud, setuid as a service, is a package one adds** for callers from outside, adb's shell or an app: a small root service under dinit starts the same programs and gives them the caller's real uid and effective uid 0 before their first instruction, as the kernel would; never through ssh, never our own copy of their logic.
- **Every user is Linux's system account until taken:** nologin and a locked password; taking one is setting its shell and password with stock tools, its home made at first login.
- **Our own core is written in a memory-safe language that compiles to a static binary,** Rust first; assembly is weighed only if no such language can do it.
- **The project's name stays out of the core.** No `andrux` in non-optional system internals (the entries are `enter` and `initrc`); the name only on optional tools, never in a path: the default root is `/data/sysroot`.
- **Room for the direct way:** each workaround is one part that can be left out, with the stock program unchanged beside it, so an install on a system with the privilege can do without it one day; never where that costs the default anything, and nothing is built for it before the universal way is finished.
- **What a vendor's kernel guard refuses to root belongs to getting root, never to andrux:** no workaround for one phone's guard, Samsung's DEFEX among them; a root its own kernel still holds back is finished by the root solution or the kernel, where one fix serves every program.
- **What Android forces is fixed once, below the packages,** never patched in each package. The only programs of andrux's own design are what Android forces: sud and its stand-ins, enter and initrc; su, doas and the users' tools are stock.
- **No hardcoded paths in build scripts;** built binaries carry their system's paths compiled in, and nothing resolves paths at run time.
- **No patch of our own design in upstream code** beyond what Android or the layout forces. No runit.
- **Every opinionated choice is one value,** changeable in one place.
- **What any user benefits from ships in the installer and the release,** never set up by hand on one phone; its owner takes the same public steps as anyone, no script of one phone's own between. The system is one you could put in place by hand, command by command; the installer is an optional convenience running those same commands once, Alpine's setup-alpine its reference: small steps, each runnable alone. It is generated from its list, never edited by hand, and proven by its rig before it ships.
- **Built and tested with Android's userspace stopped:** the base leans on nothing Android's Java side provides; with Android running, andrux uses what Android owns, as Android has it.
- **Small files, in code as in docs:** one module per command, each opening with its own summary; a source file past 300 lines splits by topic, and a check fails the build that keeps one.
- **A change updates its piece's `status.md` and the README's tracker in the same go,** by `private/tracker/build.py <piece>`; the map is `private/README.md`, and what is left before 1.0 is `private/release/to-1.0.md`.
- **Committed and pushed as it lands:** every bit of progress, the moment it is made, in every repository of the project, each of them public; no pile waits before 1.0.
- **A commit keeps its `Co-Authored-By` line and never a session link:** a link that opens for one person has no place in a public project; the hook `private/commit-msg.sh` takes it out.
- **The README says where the project stands:** until 1.0 it says the first real release is still ahead, and it is kept current on decisions, directions and how much is done.
- **No license until its owner picks one:** none is added, proposed or asked about, and having none holds nothing back.
- **The install ends with root alone,** as Alpine's: a user is taken only when its owner asks, `sys` the one suggested.
- **A strong core, not a friendly distribution:** a path is named as it is, with no link or shortcut of ours; friendlier systems can be built on top.
- **One library and one program hold what Android forces:** the library linked ahead of bionic in every package, and bionicbox; a gap found later is fixed in them, never by a rebuild of the packages.
