#!/usr/bin/env python3
"""voice/listen-server.py with a stand-in for its model: what loads it, what ends it, and what it puts right."""
import importlib.util
import json
import os
import pathlib
import socket
import subprocess
import sys
import tempfile
import time
import unittest
import urllib.error
import urllib.request

sys.dont_write_bytecode = True
SERVER = pathlib.Path(__file__).resolve().parent.parent / "voice/listen-server.py"
spec = importlib.util.spec_from_file_location("listen_server", SERVER)
server = importlib.util.module_from_spec(spec)
spec.loader.exec_module(server)

EARS = """#!/usr/bin/env python3
import json, os, struct, sys, time
open(os.environ["LISTEN_HOME"] + "/log", "a").write("loaded\\n")
time.sleep(0.5)
out = sys.stdout.buffer
def answer(b):
    d = json.dumps(b).encode(); out.write(struct.pack(">I", len(d)) + d); out.flush()
answer({"ready": True})
while head := sys.stdin.buffer.read(8):
    n, size = struct.unpack(">II", head)
    names, audio = sys.stdin.buffer.read(n), sys.stdin.buffer.read(size).decode()
    if audio == "die once" and not os.path.exists(os.environ["LISTEN_HOME"] + "/died"):
        open(os.environ["LISTEN_HOME"] + "/died", "w"); sys.exit(1)
    answer({"error": "no sound in it"} if audio == "noise" else {"text": audio, "seconds": 1, "peaks": None})
"""


class Service(unittest.TestCase):
    def start(self, idle):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.home = pathlib.Path(work.name)
        (self.home / "ears.py").write_text(EARS)
        (self.home / "ears.py").chmod(0o755)
        self.memory(4000)
        with socket.socket() as free:
            free.bind(("127.0.0.1", 0))
            port = free.getsockname()[1]
        self.url = f"http://127.0.0.1:{port}"
        run = subprocess.Popen([sys.executable, SERVER], stdout=subprocess.DEVNULL, env={**os.environ, "LISTEN_HOME": str(self.home), "LISTEN_PORT": str(port), "LISTEN_IDLE": str(idle), "LISTEN_EARS": str(self.home / "ears.py"), "LISTEN_MEMINFO": str(self.home / "meminfo")})
        self.addCleanup(lambda: (run.terminate(), run.wait()))
        self.until(lambda: self.health() or True)

    def memory(self, mb):
        (self.home / "meminfo").write_text(f"MemTotal: 8000000 kB\nMemAvailable: {mb * 1024} kB\n")

    def ask(self, path, data=b"", **headers):
        ask = urllib.request.Request(self.url + path, data, {k.replace("_", "-"): v for k, v in headers.items()})
        with urllib.request.urlopen(ask, timeout=20) as answer:
            return json.load(answer)

    def health(self):
        with urllib.request.urlopen(self.url + "/health", timeout=5) as answer:
            return json.load(answer)

    def loaded(self):
        return self.health()["ears"]["loaded"]

    def times(self):
        log = self.home / "log"
        return len(log.read_text().splitlines()) if log.exists() else 0

    def until(self, ok, seconds=8):
        end = time.monotonic() + seconds
        while True:
            try:
                if ok():
                    return
            except OSError:
                pass
            self.assertLess(time.monotonic(), end, "waited too long")
            time.sleep(0.05)

    def test_a_day(self):
        self.start(idle=1.2)
        self.assertFalse(self.loaded(), "nothing is loaded before anybody talks")
        began = time.monotonic()
        self.ask("/wake", x_voice="1", x_for="voice-type")
        self.assertLess(time.monotonic() - began, 0.4, "a key waits for no model")
        self.assertEqual(self.ask("/transcribe", b"first words", content_type="audio/wav", x_for="voice-type")["text"], "first words")
        self.assertEqual(self.times(), 1)
        self.until(lambda: not self.loaded())
        self.assertEqual(self.ask("/transcribe", b"die once", content_type="audio/wav")["text"], "die once", "killed in the middle, it is asked again")
        with self.assertRaises(urllib.error.HTTPError) as bad:
            self.ask("/transcribe", b"noise", content_type="audio/wav")
        bad.exception.close()
        self.assertEqual(bad.exception.code, 422)

    def test_a_recording_keeps_it(self):
        self.start(idle=1)
        self.ask("/wake", x_voice="1", x_for="voice-type")
        self.until(self.loaded)
        self.memory(100)
        time.sleep(2.5)
        self.assertTrue(self.loaded(), "gone while somebody talks")
        self.ask("/done", x_voice="1", x_for="voice-type")
        self.until(lambda: not self.loaded())

    def test_short_of_memory_and_the_switch(self):
        self.start(idle=60)
        self.ask("/transcribe", b"words", content_type="audio/wav")
        self.ask("/free", x_voice="1")
        self.assertFalse(self.loaded())
        self.memory(100)
        self.assertEqual(self.ask("/transcribe", b"words", content_type="audio/wav")["text"], "words", "still written down")
        self.until(lambda: not self.loaded(), 12)

    def test_no_web_page(self):
        self.start(idle=60)
        for path, headers in (("/wake", {}), ("/free", {}), ("/transcribe", {"content_type": "text/plain"}), ("/wake", {"x_voice": "1", "host": "evil.example"})):
            with self.assertRaises(urllib.error.HTTPError, msg=path) as refused:
                self.ask(path, b"x", **headers)
            refused.exception.close()


class Words(unittest.TestCase):
    def test_right(self):
        names, heard = ["Data", "Drift Native", "mint-dev-config", "TODO agent"], {"Dana": "Data"}
        for said, meant in (
            ("is the drip native build done", "is the Drift Native build done"), ("DriftNative is slow", "Drift Native is slow"),
            ("Ask Dana, not Danas", "Ask Data, not Danas"), ("mint dev confic", "mint-dev-config"),
            ("the drift is native", None), ("I told agent Kirk", None), ("the data and the date", None), ("", None)):
            self.assertEqual(server.right(said, names, heard), said if meant is None else meant)

    def test_plain(self):
        self.assertEqual(server.plain("Škoda / 🎸 c++"), "Skoda c")


if __name__ == "__main__":
    unittest.main()
