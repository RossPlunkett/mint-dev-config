#!/usr/bin/env python3
"""One desk, with two machines on 127.0.0.1 and 127.0.0.2: the real service and command, a stand-in for pactl and
tailscale, and made-up players on a session bus of the test's own. No sound card, no Tailscale, nothing of the desktop
in use."""
import json, os, pathlib, shutil, signal, socket, subprocess, sys, tempfile, time

ROOT = pathlib.Path(__file__).resolve().parent.parent
PROGRAM = str(ROOT / "dotfiles/local-bin/one-desk")

PACTL = r'''#!/usr/bin/python3
import fcntl, json, os, sys, time
here = os.environ["STAND_IN"]
def read():
    with open(here + "/sinks.json") as f:
        return json.load(f)
args = sys.argv[1:]
if args[-2:] == ["list", "sinks"]:
    print(json.dumps(read()))
elif args[-2:] == ["list", "sources"]:
    print(json.dumps([{"index": 7, "name": "card.monitor"}, {"index": 8, "name": "microphone"}]))
elif args[-2:] == ["list", "source-outputs"]:
    print(open(here + "/recorders").read() if os.path.exists(here + "/recorders") else "[]")
elif args[0] == "set-sink-mute":
    lock = open(here + "/lock", "w")
    fcntl.flock(lock, fcntl.LOCK_EX)   # several run at once, and PipeWire loses none of them
    sinks = read()
    for s in sinks:
        if s["name"] == args[1]:
            s["mute"] = args[2] == "1"
    with open(here + "/sinks.new", "w") as f:
        json.dump(sinks, f)
    os.replace(here + "/sinks.new", here + "/sinks.json")
    with open(here + "/log", "a") as f:
        f.write(f"{time.monotonic()} {args[1]} {args[2]}\n")
    with open(here + "/events", "a") as f:
        f.write("Event 'change' on sink #1\n")
elif args == ["subscribe"]:
    with open(here + "/events", "a+") as f:
        f.seek(0, 2)
        parent = os.getppid()
        while os.getppid() == parent:
            line = f.readline()
            if line:
                print(line, end="", flush=True)
            else:
                time.sleep(0.02)
'''

PLAYER = r'''
import sys, dbus, dbus.service
from dbus.mainloop.glib import DBusGMainLoop
from gi.repository import GLib
DBusGMainLoop(set_as_default=True)
IFACE = "org.mpris.MediaPlayer2.Player"
class Player(dbus.service.Object):
    status = sys.argv[2]
    @dbus.service.method(IFACE)
    def Pause(self):
        self.status = "Paused"
    @dbus.service.method(IFACE)
    def Play(self):
        self.status = "Playing"
    @dbus.service.method(dbus.PROPERTIES_IFACE, "ss", "v")
    def Get(self, interface, what):
        return self.status if what == "PlaybackStatus" else dbus.Boolean(sys.argv[3] == "1")
bus = dbus.SessionBus()
name = dbus.service.BusName("org.mpris.MediaPlayer2." + sys.argv[1], bus)
Player(bus, "/org/mpris/MediaPlayer2")
print("ready", flush=True)
GLib.MainLoop().run()
'''


def check(ok, what):
    if not ok:
        print(f"not ok - {what}", file=sys.stderr)
        for log in work.glob("*/serve.log"):
            print(log.read_text(), file=sys.stderr)
        sys.exit(1)


def until(what, test, seconds=8):
    end = time.monotonic() + seconds
    while not test():
        check(time.monotonic() < end, what)
        time.sleep(0.02)


class Machine:
    def __init__(self, name, address, other):
        self.dir = work / name
        (self.dir / "bin").mkdir(parents=True)
        (self.dir / "run").mkdir()
        node = lambda at, who: {"TailscaleIPs": [at], "DNSName": who + ".t.ts.net.", "UserID": 1, "OS": "linux"}
        status = json.dumps({"Self": node(address, name), "Peer": {"a": node(*other)}})
        self.stub("tailscale", f"#!/bin/sh\necho '{status}'\n")
        self.stub("pactl", PACTL)
        (self.dir / "events").touch()
        self.sinks([("card", "speaker", False), ("hdmi", "", True)])
        self.env = {**os.environ, "HOME": str(self.dir), "XDG_RUNTIME_DIR": str(self.dir / "run"), "XDG_STATE_HOME": str(self.dir / "state"),
                    "STAND_IN": str(self.dir), "PATH": f"{self.dir / 'bin'}:{os.environ['PATH']}"}
        self.served = None

    def stub(self, name, text):
        (self.dir / "bin" / name).write_text(text)
        (self.dir / "bin" / name).chmod(0o755)

    def sinks(self, them, event="change"):
        new = [{"index": i if isinstance(i, int) else n, "name": name, "active_port": port, "mute": mute}
               for n, (i, name, port, mute) in enumerate((t if len(t) == 4 else (None, *t)) for t in them)]
        (self.dir / "sinks.new").write_text(json.dumps(new))
        (self.dir / "sinks.new").replace(self.dir / "sinks.json")
        with open(self.dir / "events", "a") as f:
            f.write(f"Event '{event}' on sink #1\n")

    def muted(self):
        return {s["name"]: s["mute"] for s in json.loads((self.dir / "sinks.json").read_text())}

    def start(self):
        self.served = subprocess.Popen([PROGRAM, "serve"], env=self.env, stderr=open(self.dir / "serve.log", "a"))
        until("the service does not come up", lambda: self.run("status", check_it=False).returncode == 0)

    def run(self, *args, check_it=True):
        done = subprocess.run([PROGRAM, *args], env=self.env, capture_output=True, text=True, timeout=10)
        if check_it:
            check(done.returncode == 0, f"one-desk {' '.join(args)}: {done.stderr}")
        return done

    def status(self):
        return self.run("status").stdout


def player(name, status="Playing", can_pause="1"):
    p = subprocess.Popen([sys.executable, "-c", PLAYER, name, status, can_pause], stdout=subprocess.PIPE, text=True)
    children.append(p)
    check(p.stdout.readline() == "ready\n", "the made-up player does not start")
    return p


def says(name):
    import dbus
    return str(dbus.SessionBus().call_blocking("org.mpris.MediaPlayer2." + name, "/org/mpris/MediaPlayer2", dbus.PROPERTIES_IFACE,
                                               "Get", "ss", ("org.mpris.MediaPlayer2.Player", "PlaybackStatus")))


def tell(name, what):
    import dbus
    dbus.SessionBus().call_blocking("org.mpris.MediaPlayer2." + name, "/org/mpris/MediaPlayer2", "org.mpris.MediaPlayer2.Player", what, "", ())


OPEN, QUIET = {"card": False, "hdmi": True}, {"card": True, "hdmi": True}


def tests(a, b):
    player("music"), player("stopped", "Paused"), player("radio", "Playing", "0")
    check(a.run("talking", "me").stdout == "", "talking says something")
    check(a.muted() == QUIET, f"not quiet as the command returns: {a.muted()}")
    check(says("music") == "Paused" and says("radio") == "Playing", "what can pause is not paused, or what can't is")
    until("the other machine is not told", lambda: b.muted() == QUIET)
    check(a.status().startswith("quiet; talking: here/me") and "tells: beta" in a.status(), a.status())
    a.run("done", "me")
    check(a.muted() == OPEN, f"not given back: {a.muted()}")
    until("the other machine is not told that it is done", lambda: b.muted() == OPEN)
    until("the player does not go on", lambda: says("music") == "Playing")
    check(says("stopped") == "Paused", "a player that was paused before is started")
    print("ok - talking quiets both machines, done gives back what was changed and nothing else")

    a.run("talking", "one"), b.run("talking", "two")
    a.run("done", "one")
    time.sleep(0.3)
    check(a.muted() == QUIET and b.muted() == QUIET, "back before the last one is done")
    b.run("done", "two")
    until("not back after the last one", lambda: a.muted() == OPEN and b.muted() == OPEN)
    print("ok - two talkers: back when the last is done")

    time.sleep(2.2)   # the outputs are no new ones any more
    a.run("talking", "me")
    a.sinks([("card", "speaker", False), ("hdmi", "", True)])   # the person unmutes
    tell("music", "Play")
    time.sleep(2.5)
    tell("music", "Pause")
    time.sleep(0.3)
    check(a.muted()["card"] is False, "muted again what the person opened")
    a.run("done", "me")
    time.sleep(0.3)
    check(says("music") == "Paused", "started a player the person had taken over")
    tell("music", "Play")
    print("ok - what the person changes meanwhile wins")

    a.run("talking", "me")
    a.sinks([(0, "card", "speaker", True), (1, "hdmi", "", True), (2, "usb", "out", False)], "new")
    until("an output that appears is not muted", lambda: a.muted().get("usb") is True)
    a.sinks([(0, "card", "headphones", False), (1, "hdmi", "", True), (2, "usb", "out", True)])
    until("headphones plugged in while talking are not muted", lambda: a.muted()["card"] is True)
    a.sinks([(0, "card", "speaker", True), (1, "hdmi", "", True)], "remove")   # both unplugged while quiet
    time.sleep(0.2)
    a.run("done", "me")
    check(a.muted() == OPEN, f"what is there does not come back: {a.muted()}")
    until("what was unplugged is forgotten, or what came back is not", lambda: "muted 2," in a.status())
    a.sinks([(0, "card", "headphones", True), (1, "hdmi", "", True), (3, "usb", "out", True)], "new")   # WirePlumber remembers
    until("a device that comes back stays silent", lambda: a.muted() == {"card": False, "hdmi": True, "usb": False})
    until("still written down", lambda: "muted" not in a.status())
    a.run("talking", "me")
    a.sinks([(0, "card", "speaker", False), (1, "hdmi", "", True), (3, "usb", "out", True)])
    until("the speaker is not muted as the headphones go", lambda: a.muted()["card"] is True)
    a.run("done", "me")
    a.sinks([(0, "card", "headphones", False), (1, "hdmi", "", True), (3, "usb", "out", False)])   # back in, and WirePlumber remembers a moment later
    time.sleep(0.3)
    a.sinks([(0, "card", "headphones", True), (1, "hdmi", "", True), (3, "usb", "out", False)])
    until("headphones that come back stay silent", lambda: a.muted()["card"] is False)
    a.sinks([("card", "speaker", False), ("hdmi", "", True)])
    print("ok - outputs that appear are muted, unplugged ones come back with sound")

    a.run("talking", "me")
    a.served.kill(), a.served.wait()
    check(a.muted() == QUIET and says("music") == "Paused", "not quiet before the crash")
    a.start()
    until("after a crash it stays muted", lambda: a.muted() == OPEN)
    until("after a crash the player stays paused", lambda: says("music") == "Playing")
    until("the other machine waits for a talker that is gone", lambda: b.muted() == OPEN)
    print("ok - after a crash everything comes back, on the others too")

    a.run("talking", "me")
    until("not told", lambda: b.muted() == QUIET)
    until("no sign of life, and still quiet", lambda: a.muted() == OPEN and b.muted() == OPEN, 7)
    recorder = subprocess.Popen(["sleep", "30"])
    a.run("talking", "me", "--while", str(recorder.pid))
    time.sleep(5)
    check(a.muted() == QUIET and b.muted() == QUIET, "a talker whose recorder runs was given up")
    recorder.kill(), recorder.wait()
    until("the recorder is gone, and still quiet", lambda: a.muted() == OPEN and b.muted() == OPEN, 2)
    print("ok - a talker without a sign of life is done; with --while it lasts as long as the recorder")

    def records(machine, source, binary):
        (machine.dir / "recorders").write_text(json.dumps([{"source": source, "properties": {"application.process.binary": binary}}]))
        with open(machine.dir / "events", "a") as f:
            f.write("Event 'new' on source-output #9\n")

    player("mix")
    records(a, 7, "obs")
    b.run("off")   # one bus for both here: it would pause the players of the one that records
    a.run("talking", "me")
    check(a.muted() == OPEN and says("mix") == "Playing" and "being recorded" in a.status(),
          f"a recording of what plays is silenced: {a.muted()} {says('mix')} {a.status()}")
    a.run("done", "me")
    b.run("on")
    records(a, 8, "parecord"), records(b, 7, "cava")
    a.run("talking", "me")
    until("a microphone or a meter counts as a recording", lambda: a.muted() == QUIET and b.muted() == QUIET)
    records(a, 7, "obs")
    until("a recording that begins while quiet stays silent", lambda: a.muted() == OPEN)
    a.run("done", "me")
    for m in (a, b):
        (m.dir / "recorders").unlink()
    print("ok - what is being recorded is never silenced")

    b.run("off")
    a.run("talking", "me")
    time.sleep(0.3)
    check(b.muted() == OPEN and a.muted() == QUIET, "off does not leave the machine alone")
    b.run("on")
    until("on again, not quiet", lambda: b.muted() == QUIET)
    b.run("off")
    until("off does not give back", lambda: b.muted() == OPEN)
    b.run("on")
    a.run("done", "me")
    print("ok - off leaves a machine's sound alone")

    a.run("talking", "me")
    a.run("let-through", "0.5")
    check(a.muted() == OPEN, "the note is not let through")
    until("open for good after the note", lambda: a.muted() == QUIET, 2)
    a.run("done", "me")
    print("ok - a note of one's own gets through")

    until("not listening", lambda: "tells: alpha" in b.status())
    for source, what in (("127.0.0.3", b"one-desk talking x"), ("127.0.0.1", b"rubbish"), ("127.0.0.1", b"one-desk talking a b"),
                         ("127.0.0.1", b"one-desk talking " + b"x" * 500), ("127.0.0.1", b"one-desk tal"), ("127.0.0.1", b"")):
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
            s.bind((source, 0))
            s.sendto(what, ("127.0.0.2", 47800))
    with socket.socket(socket.AF_UNIX) as half:
        half.connect(str(b.dir / "run/one-desk.sock"))   # says nothing
        time.sleep(0.5)
    check(b.muted() == OPEN and b.served.poll() is None and "not quiet" in b.status(), "rubbish or a stranger is believed")
    check(b.run("talking", "a b", check_it=False).returncode == 2, "a name with a space is taken")
    b.served.send_signal(signal.SIGTERM)
    check(b.served.wait(5) == 0, "does not stop cleanly")
    said = b.run("talking", "me", check_it=False)
    check(said.returncode == 1 and "not running" in said.stderr, "a missing service is not said")
    print("ok - strangers, rubbish and silence change nothing; a missing service is said")


if __name__ == "__main__":
    if "DBUS_OF_THE_TEST" not in os.environ:
        if not shutil.which("dbus-run-session"):
            print("skip - one desk needs dbus-run-session")
            sys.exit(0)
        os.environ["DBUS_OF_THE_TEST"] = "1"
        os.execvp("dbus-run-session", ["dbus-run-session", "--", sys.executable, __file__, ])
    work, children = pathlib.Path(tempfile.mkdtemp()), []
    a = Machine("alpha", "127.0.0.1", ("127.0.0.2", "beta"))
    b = Machine("beta", "127.0.0.2", ("127.0.0.1", "alpha"))
    try:
        a.start(), b.start()
        until("no Tailscale address", lambda: "tells: beta" in a.status() and "tells: alpha" in b.status())
        tests(a, b)
    finally:
        for p in [a.served, b.served, *children]:
            if p:
                p.kill()
        time.sleep(0.2)
        shutil.rmtree(work, ignore_errors=True)
