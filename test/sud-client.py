#!/usr/bin/env python3
# sud-client.py: the kernel rig's own caller, for what a stand-in can't do.
# Run by the namespace's root, inside kernel-rig.sh:
#   sud-client.py SOCKET raw NAME     uid 2000 asks for NAME, a name no stand-in
#                                     would send; prints sud's answer
#   sud-client.py SOCKET gone         uid 2000 connects and ends; another
#                                     process sends its request after it
#   sud-client.py SOCKET squat        uid 2000 takes the socket's name before
#                                     sud, takes one connection, says how many
#                                     bytes it got
#   sud-client.py SOCKET reuse UID    uid 2000, groups 3003, connects and ends;
#                                     its pid is handed to a new process of
#                                     UID with groups 3003 1015 by ns_last_pid,
#                                     which sends the request on that socket
#   sud-client.py SOCKET parts        uid 2000 sends its request's first part,
#                                     another process of its the rest
#   sud-client.py SOCKET claim UID    uid 2000 states UID as its real uid
#                                     beside its request, SCM_CREDENTIALS
#   sud-client.py SOCKET status FILE  uid 2000, groups 3003, sends FILE as its
#                                     own status file, which sud reads its
#                                     groups in on Linux before 4.13: a path,
#                                     or environ, its own with a line of
#                                     groups it wrote there, or none
# The request is sud's own, cmd/sud/request.rs's: "sud 2" and the length of the
# rest, then NAME, no field, an empty word and the words, with 0, 1, 2 and the
# folder beside it, and its own status file where the kernel keeps no groups
# with a socket, as a stand-in sends it. Exit: 0 when sud answered, 3 when the rig's own setup failed.
import errno
import os
import socket
import struct
import sys
import time

sock_path, mode = sys.argv[1], sys.argv[2]


def drop(uid, groups):
    os.setgroups(groups)
    os.setresgid(uid, uid, uid)
    os.setresuid(uid, uid, uid)


def old(s):
    """Whether the kernel keeps no groups with a socket, SO_PEERGROUPS."""
    try:
        s.getsockopt(socket.SOL_SOCKET, 59, 4)
    except OSError as e:
        return e.errno == errno.ENOPROTOOPT
    return False


def request(s, name, words=(), uid=None, status=None):
    if status is None and old(s):
        status = "/proc/self/status"
    fields = ["STATUS=last"] if status and status != "none" else []
    body = b"".join(w.encode() + b"\0" for w in (name, *fields, "", *words))
    msg = b"sud 2\0%d\0" % len(body) + body
    d = os.open(".", os.O_RDONLY | os.O_DIRECTORY)
    files = [0, 1, 2, d, *(status if isinstance(status, int) else os.open(status, os.O_RDONLY) for _ in fields)]
    anc = [(socket.SOL_SOCKET, socket.SCM_RIGHTS, struct.pack(f"{len(files)}i", *files))]
    if uid is not None:
        cred = struct.pack("iII", os.getpid(), uid, os.getgid())
        anc.append((socket.SOL_SOCKET, socket.SCM_CREDENTIALS, cred))
    try:
        s.sendmsg([msg], anc)
    except OSError as e:
        print(f"rig: the kernel refused the request: {e}", flush=True)
        return
    finally:
        os.close(d)
    out = b""
    while True:
        b = s.recv(4096)
        if not b:
            break
        out += b
        if out.endswith(b"\n") and (out.startswith(b"R ") or b"\nE " in b"\n" + out):
            break
    print("sud:", out.decode().strip(), flush=True)


def connect(s):
    s.connect("\0" + sock_path)


def connected_by_child(uid, groups):
    """A child of uid connects, hands its socket over and ends: its pid."""
    a, b = socket.socketpair(socket.AF_UNIX, socket.SOCK_STREAM)
    pid = os.fork()
    if pid == 0:
        try:
            drop(uid, groups)
            s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
            connect(s)
            socket.send_fds(b, [b"x"], [s.fileno()])
        except OSError as e:
            print(f"rig: the child could not connect: {e}", flush=True)
            os._exit(3)
        os._exit(0)
    b.close()
    _, fds, _, _ = socket.recv_fds(a, 1, 1)
    os.waitpid(pid, 0)
    if not fds:
        sys.exit(3)
    return pid, socket.socket(fileno=fds[0])


if mode == "raw":
    pid = os.fork()
    if pid == 0:
        try:
            drop(2000, [3003])
            s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
            connect(s)
            request(s, sys.argv[3])
        except OSError as e:
            print(f"rig: could not ask sud: {e}", flush=True)
        os._exit(0)
    os.waitpid(pid, 0)
elif mode == "squat":
    drop(2000, [3003])
    l = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    l.bind("\0" + sock_path)
    l.listen(1)
    l.settimeout(5)
    got = 0
    try:
        c, _ = l.accept()
        c.settimeout(2)
        while True:
            b = c.recv(4096)
            if not b:
                break
            got += len(b)
    except OSError:
        pass
    print(f"the squatter got {got} bytes", flush=True)
elif mode == "gone":
    pid, s = connected_by_child(2000, [3003])
    request(s, "su", ["exit", "5"])
elif mode == "reuse":
    uid = int(sys.argv[3])
    pid, s = connected_by_child(2000, [3003])
    with open("/proc/sys/kernel/ns_last_pid", "w") as f:
        f.write(str(pid - 1))
    d = os.fork()
    if d == 0:
        if os.getpid() != pid:
            print(f"rig: the pid was not reused, {os.getpid()} in place of {pid}", flush=True)
            os._exit(3)
        drop(uid, [3003, 1015])
        print(f"rig: pid {pid} now a process of uid {uid}, groups 3003 1015", flush=True)
        request(s, "su", ["exit", "5"])
        os._exit(0)
    s.close()
    _, st = os.waitpid(d, 0)
    sys.exit(os.waitstatus_to_exitcode(st))
elif mode == "parts":
    drop(2000, [3003])
    s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    connect(s)
    d = os.open(".", os.O_RDONLY | os.O_DIRECTORY)
    socket.send_fds(s, [b"sud 2\0" + b"14\0su\0\0"], [0, 1, 2, d])
    if os.fork() == 0:
        time.sleep(0.2)
        s.sendall(b"exit\0" + b"0005\0")
        os._exit(0)
    print("sud:", s.recv(4096).decode().strip(), flush=True)
elif mode == "claim":
    pid = os.fork()
    if pid == 0:
        try:
            drop(2000, [3003])
            s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
            connect(s)
            request(s, "su", ["exit", "5"], uid=int(sys.argv[3]))
        except OSError as e:
            print(f"rig: could not ask sud: {e}", flush=True)
        os._exit(0)
    os.waitpid(pid, 0)
elif mode == "status":
    what = sys.argv[3]
    if what == "environ" and "RIG_AGAIN" not in os.environ:
        os.execve(sys.executable, [sys.executable, *sys.argv], {"RIG_AGAIN": "1\nGroups:\t0 1015 3003\nX:"})
    # opened first: a process of root's that dropped may not open its environ
    f = what if what == "none" else os.open("/proc/self/environ" if what == "environ" else what, os.O_RDONLY)
    drop(2000, [3003])
    s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    connect(s)
    try:
        request(s, "su", ["exit", "5"], status=f)
    except OSError as e:
        print(f"rig: could not ask sud: {e}", flush=True)
else:
    sys.exit(3)
