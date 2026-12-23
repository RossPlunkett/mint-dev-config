#!/usr/bin/env python3
"""What is wrong with Tailscale on this machine, in words, each with the one command that puts it right.

  tailscale-check.py [--me OFFICE] [--port PORT] [--own | --theirs | --links | --here | --name | --called | --page | --state | --expires | --others | --on OFFICE]

The Agent Offices link over Tailscale and nothing else, so this is what stands between them. The office says the same on
its page while it runs (new-agent-office, src/server/link/tailscale-trouble.ts).

  (nothing)  every trouble; exit 1 when there is one
  --own      every trouble of this machine itself; exit 1 when there is one
  --theirs   every trouble of the other offices' machines
  --links    only what keeps this office from the others, or one of the others from it
  --here     every trouble but an office that isn't on Tailscale at all: retired, or for its own machine to put right
  --name     the name this machine should have on Tailscale
  --called   the name it has there now, or nothing
  --page     where this office is opened from another machine
  --state    tailscaled's own word: Running, Stopped, NeedsLogin..., or none
  --expires  nothing; exit 0 when this machine's sign-in runs out one day
  --others   each other office whose machine is on now, and its address and port
  --on       nothing; exit 0 when that office's machine is on Tailscale now (never this machine itself)

Offices are read from ~/office-codex/codex.json (AGENT_OFFICE_CODEX), where there is one. It changes nothing.
"""
import argparse, datetime, getpass, json, os, pathlib, shutil, socket, subprocess, sys

MACHINES = "https://login.tailscale.com/admin/machines"
WARN = datetime.timedelta(days=14)
ALIASES = {"pie": "raspberrypi"}


def ask(*command):
    try:
        return json.loads(subprocess.run(["tailscale", *command], capture_output=True, text=True, timeout=10).stdout)
    except (OSError, ValueError, subprocess.TimeoutExpired):
        return None


def first(node):
    return ((node.get("DNSName") or node.get("HostName") or "").split(".")[0]).lower()


def when(text):
    try:
        return datetime.datetime.fromisoformat(text[:19]).replace(tzinfo=datetime.timezone.utc)
    except (TypeError, ValueError):
        return None


def main():
    args = argparse.ArgumentParser()
    args.add_argument("--me")
    args.add_argument("--port", type=int)
    args.add_argument("--on")
    for flag in ("own", "theirs", "links", "here", "name", "called", "page", "state", "expires", "others"):
        args.add_argument(f"--{flag}", action="store_true")
    args = args.parse_args()

    codex = pathlib.Path(os.environ.get("AGENT_OFFICE_CODEX") or pathlib.Path.home() / "office-codex") / "codex.json"
    try:
        offices = json.loads(codex.read_text())["offices"]
    except (OSError, ValueError, KeyError, TypeError):
        offices = []
    host = lambda o: (o.get("tailscaleHostname") or o["machine"]).split(".")[0].lower()
    # By its name, else as the office finds itself: the one office on this machine (--me is its machine id too).
    here = [o for o in offices if ALIASES.get(o.get("machine"), o.get("machine")) == ALIASES.get(args.me, args.me)]
    mine = next((o for o in offices if o["name"] == args.me), here[0] if len(here) == 1 else None)
    status = ask("status", "--json") if shutil.which("tailscale") else None
    state, me = (status or {}).get("BackendState", ""), (status or {}).get("Self") or {}
    # Without a list of offices the name it has already is the one others may know it by.
    name = host(mine) if mine else (first(me) if state == "Running" else "") or (args.me or socket.gethostname().split(".")[0]).lower()
    if args.name:
        return print(name)
    if args.called:
        return print(first(me) if state == "Running" else "")
    if args.state:
        return print(state or "none")
    if args.expires:
        return 0 if me.get("KeyExpiry") else 1
    others = [o for o in offices if mine and o is not mine]
    peers = {ALIASES.get(first(p), first(p)): p for p in ((status or {}).get("Peer") or {}).values()}
    there = {o["name"]: peers.get(ALIASES.get(host(o), host(o))) for o in others}
    if args.on:
        office = next((o for o in offices if o["name"] == args.on), None)
        name = host(office) if office else args.on
        peer = peers.get(ALIASES.get(name, name)) or {}
        return 0 if peer.get("Online") else 1
    if args.others:
        for o in others:
            peer = there[o["name"]] or {}
            if peer.get("Online") and peer.get("TailscaleIPs"):
                print(o["name"], f"{peer['TailscaleIPs'][0]}:{o['port']}")
        return
    served = funnel = None
    if args.port and state == "Running":
        serve = ask("serve", "status", "--json") or {}
        for at, site in (serve.get("Web") or {}).items():
            to = ((site.get("Handlers") or {}).get("/") or {}).get("Proxy", "")
            if to.rstrip("/").removeprefix("http://") in (f"127.0.0.1:{args.port}", f"localhost:{args.port}"):
                served, funnel = f"https://{at.removesuffix(':443')}", (serve.get("AllowFunnel") or {}).get(at)
    if args.page:
        node = (me.get("DNSName") or "").rstrip(".")
        if state == "Running" and node:
            print(served or f"http://{node}:{args.port}")
        return

    found, theirs = [], []  # this machine's troubles, and those of the other offices' machines
    trouble = lambda what, fix: found.append((what, fix))
    up = f"sudo tailscale up --ssh --hostname={name} --operator={getpass.getuser()}"
    expires = when(me.get("KeyExpiry"))
    now = datetime.datetime.now(datetime.timezone.utc)
    expired = me.get("Expired") or bool(expires and expires <= now)
    if not shutil.which("tailscale"):
        trouble("Tailscale is not installed on this machine.", "sudo apt-get install tailscale")
    elif not state or state == "NoState":
        trouble("Tailscale is not running on this machine.", "sudo systemctl enable --now tailscaled")
    elif state == "Stopped":
        trouble("Tailscale is switched off on this machine.", "sudo tailscale up")
    elif state == "NeedsMachineAuth":
        trouble("This machine waits to be let into your Tailscale.", f"Approve {name} at {MACHINES}")
    elif state == "Starting":
        trouble("Tailscale is still starting.", "Try again in a moment")
    elif expired:
        trouble("This machine's sign-in to Tailscale has expired.", f"{up} --force-reauth")
    elif state != "Running":
        trouble("This machine is signed out of Tailscale.", up)
    else:
        if funnel and not args.links:
            trouble("Tailscale Funnel shows this office's page to the whole internet.", "tailscale funnel --https=443 off")
        if expires and expires - now < WARN and not args.links:
            trouble(f"This machine's sign-in to Tailscale runs out on {expires.date()}: after that no other office reaches it.",
                    f"Disable Key Expiry for {name} at {MACHINES}, or: {up} --force-reauth")
        own = first(me)
        if args.me and own and ALIASES.get(own, own) != ALIASES.get(name, name):
            trouble(f"This machine is called {own} on Tailscale, and the other offices look for {name}.",
                    f"sudo tailscale set --hostname={name}   (remove another {name} first, at {MACHINES})")
        if len(others) > 1 and not any(there.values()):
            trouble("None of the other offices is on this machine's Tailscale: it is probably signed in to another account than they are.",
                    f"{up} --force-reauth")
        else:
            for o in others:
                peer, there_up = there[o["name"]], f"On {o['name']}: sudo tailscale up --ssh --hostname={host(o)}"
                if not peer:
                    if args.here:
                        continue
                    theirs.append((f"{o['name']} is not on your Tailscale: it is signed out there, or in to another account.", there_up))
                elif peer.get("Expired"):
                    theirs.append((f"The sign-in of {o['name']} to Tailscale has expired.", f"{there_up} --force-reauth"))
                elif peer.get("UserID") != me.get("UserID") and "tag:office" not in (peer.get("Tags") or []):
                    theirs.append((f"{o['name']} is on Tailscale under another account, so the two offices don't link.", f"{there_up} --force-reauth"))
    found = theirs if args.theirs else found if args.own else found + theirs
    for what, fix in found:
        print(f"{what}\n    {fix}")
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main())
