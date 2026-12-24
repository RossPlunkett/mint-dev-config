#!/usr/bin/env python3
"""spare-terminals.py <office unit> <scope>: moves an office's terminals out of its unit, so that stopping it spares them.

An office started before AGENT_OFFICE_PTY_SCOPE has its terminal hosts in its own unit. Each host goes into the systemd
scope with everything below it, and so does what an agent started and detached. Nothing else is touched, and nothing is
done where no host is in the unit. Exits 1 when some stayed behind.
"""
import os, pathlib, subprocess, sys, time

unit, scope = sys.argv[1:]
ROOT = pathlib.Path(os.environ.get('AGENT_OFFICE_CGROUPS', '/sys/fs/cgroup'))
MANAGER = ('org.freedesktop.systemd1', '/org/freedesktop/systemd1', 'org.freedesktop.systemd1.Manager')


def group(name):
    shown = subprocess.run(['systemctl', '--user', 'show', '-p', 'ControlGroup', '--value', name], capture_output=True, text=True)
    path = shown.stdout.strip().lstrip('/')
    return ROOT / path if path else None


def inside(where):
    """The processes of a unit, those in groups below its own too."""
    pids = set()
    for listed in [where / 'cgroup.procs', *where.glob('**/cgroup.procs')] if where else []:
        try:
            pids.update(int(pid) for pid in listed.read_text().split())
        except OSError:
            pass
    return pids


def read(pid, what):
    try:
        return pathlib.Path(f'/proc/{pid}/{what}').read_bytes()
    except OSError:
        return b''


def parent(pid):
    # After the name, which may hold spaces and brackets.
    rest = read(pid, 'stat').rpartition(b')')[2].split()
    return int(rest[1]) if len(rest) > 1 else 0


def is_host(pid):
    args = read(pid, 'cmdline').split(b'\0')
    return args[0].strip() == b'agent-office-ptys' or any(a.endswith((b'/ptyhost.js', b'/ptyhost.ts')) for a in args[1:])


def terminals(where):
    pids = inside(where)
    parents = {pid: parent(pid) for pid in pids}
    detached = {pid for pid in pids if parents[pid] not in pids and b'\0AGENT_OFFICE_WORKER_ID=' in b'\0' + read(pid, 'environ')}
    found = detached | {pid for pid in pids if is_host(pid)}
    while more := {pid for pid in pids - found if parents[pid] in found}:
        found |= more
    return found


def call(method, *args):
    return subprocess.run(['busctl', '--user', '--quiet', 'call', *MANAGER, method, *args], capture_output=True, text=True)


office = group(unit)
if not any(is_host(pid) for pid in inside(office)):
    sys.exit(0)
wrong = ''
made = False
# What starts another process meanwhile starts it where it is itself, so it is looked at again until none is left.
for _ in range(50):
    left = [str(pid) for pid in sorted(terminals(office))]
    if not left:
        sys.exit(0)
    if made:
        done = call('AttachProcessesToUnit', 'ssau', scope, '', str(len(left)), *left)
    else:
        # As the office makes its own scopes (src/server/ptys.ts).
        done = call('StartTransientUnit', 'ssa(sv)a(sa(sv))', scope, 'fail', '5',
                    'Description', 's', 'Terminals of the Agent Office from before its update',
                    'PIDs', 'au', str(len(left)), *left,
                    'SendSIGHUP', 'b', 'true', 'TimeoutStopUSec', 't', '15000000', 'CollectMode', 's', 'inactive-or-failed', '0')
        made = done.returncode == 0
    wrong = done.stderr.strip() or wrong
    time.sleep(0.1)
print(wrong or f'still in {unit}: {" ".join(left)}', file=sys.stderr)
sys.exit(1)
