#!/usr/bin/env python3
"""Speech to text on this machine. Loopback only; keeps no recordings.

The same file is in mint-dev-config and in new-agent-office (voice/): change both. Used by voice-type (dictation) and by
the office's crew. This process holds no model: it is a process of its own, started when somebody talks, and ended after five quiet minutes, or sooner where memory runs short, so all of its memory is given back.

  GET  /health      {"status", "model", "ears": {"loaded", "mb"}}
  POST /wake        somebody starts to talk: load, and keep it until their words are written down
  POST /done        they don't after all
  POST /transcribe  any audio -> {"text", "seconds", "peaks"}
  POST /names       {"from", "names": ["Drift Native"], "heard": [["Dana", "Data"]]}: words to know
  POST /free        the model out of memory, now
A long recording is written down in pieces, cut where it is quiet, and the words of each piece are remembered for a while
(never its sound). So one asked for again and again while somebody talks (`x-more`), or once more after a program gave up,
costs only what is new; between two pieces a short recording gets its turn; and one nobody waits for any more is left.
`x-for` says who asks (voice-type, an office). All but /transcribe need the header `x-voice`, which no web page may send here.
"""
import array
import collections
import glob
import hashlib
import json
import os
import re
import select
import signal
import socket
import struct
import subprocess
import sys
import threading
import time
import unicodedata
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

HOME = os.environ.get("LISTEN_HOME") or os.path.dirname(os.path.realpath(__file__))
EARS, WORDS = (os.path.join(HOME, d) for d in ("ears", "words"))
PEAKS = 44
RATE = 16000
# Smaller than this it can't be longer than one piece, or hardly: it goes to the model as it came.
SMALL_BYTES = 60_000
PIECES_KEPT = 5000
THREADS = str(min(4, os.cpu_count() or 1))
IDLE = float(os.environ.get("LISTEN_IDLE", "300"))
# A recording whose program died holds the model this long (s); voice-key ends one after 600.
HOLD = 660
LOOK = min(5.0, IDLE / 4)
LOAD = 120


# ---- the process that listens ----------------------------------------------------------------------------------

def decode(audio):
    """Any recording as 16 kHz mono samples."""
    import numpy
    done = subprocess.run(["ffmpeg", "-v", "error", "-i", "pipe:0", "-f", "f32le", "-ac", "1", "-ar", str(RATE), "pipe:1"], input=audio, capture_output=True, timeout=300)
    if done.returncode or not done.stdout:
        raise ValueError(done.stderr.decode(errors="replace").strip()[-300:] or "no sound in it")
    return numpy.frombuffer(done.stdout, numpy.float32)


def peaks(sound):
    """The recording's shape, 0 to 100, as the office's voice messages draw it."""
    import numpy
    if len(sound) < PEAKS:
        return None
    loud = [float(abs(part).max()) for part in numpy.array_split(sound, PEAKS)]
    top = max(loud)
    return [max(4, round(v / top * 100)) if top else 4 for v in loud]


def pieces(sound):
    """At most 30 s at once, cut where it is quietest: the model's memory grows with the square of the length."""
    import numpy
    step = RATE // 5
    while len(sound) > 30 * RATE:
        late = sound[20 * RATE:30 * RATE]
        quiet = int(numpy.argmin([float(numpy.square(late[i:i + step]).sum()) for i in range(0, len(late), step)]))
        cut = 20 * RATE + quiet * step + step // 2
        yield sound[:cut]
        sound = sound[cut:]
    yield sound if len(sound) >= RATE // 2 else numpy.concatenate([sound, numpy.zeros(RATE // 2 - len(sound), numpy.float32)])


def ears():
    """Loads Parakeet, says so, then answers one recording after another over its pipes."""
    out, sys.stdout = sys.stdout.buffer, sys.stderr
    import sherpa_onnx
    at = lambda name: os.path.join(EARS, name)
    # The words to know are spelled in the model's own pieces, which tokens.txt has in order of rank.
    vocab = os.path.join(HOME, "words", ".vocab")
    os.makedirs(os.path.dirname(vocab), exist_ok=True)
    with open(at("tokens.txt"), encoding="utf8") as tokens, open(vocab, "w", encoding="utf8") as ranked:
        for line in tokens:
            piece, rank = line.rstrip("\n").rsplit(" ", 1)
            if piece != "<blk>":
                ranked.write(f"{piece}\t-{rank}\n")
    model = sherpa_onnx.OfflineRecognizer.from_transducer(
        encoder=at("encoder.int8.onnx"), decoder=at("decoder.int8.onnx"), joiner=at("joiner.int8.onnx"), tokens=at("tokens.txt"),
        num_threads=int(THREADS), model_type="nemo_transducer", decoding_method="modified_beam_search", max_active_paths=4,
        modeling_unit="bpe", bpe_vocab=vocab, hotwords_score=1.5)

    def answer(body):
        data = json.dumps(body).encode()
        out.write(struct.pack(">I", len(data)) + data)
        out.flush()
    answer({"ready": True})
    while head := sys.stdin.buffer.read(8):
        names, size = struct.unpack(">II", head)
        hot, audio = sys.stdin.buffer.read(names).decode(), sys.stdin.buffer.read(size)
        try:
            sound, said = decode(audio), []
            for piece in pieces(sound):
                stream = model.create_stream(hotwords=hot) if hot else model.create_stream()
                stream.accept_waveform(RATE, piece)
                model.decode_stream(stream)
                said.append(stream.result.text.strip())
            answer({"text": " ".join(filter(None, said)), "seconds": round(len(sound) / RATE, 2), "peaks": peaks(sound)})
        except Exception as error:
            answer({"error": str(error)})


# ---- the words to know -----------------------------------------------------------------------------------------

def plain(name):
    """A name in the letters the model has."""
    flat = unicodedata.normalize("NFKD", str(name)).encode("ascii", "ignore").decode()
    return " ".join(re.sub(r"[^A-Za-z0-9.' -]", " ", flat).split())[:60]


def known():
    """Every name and every correction of whoever told us some, and of words/*.json written by hand."""
    names, heard = {}, {}
    for file in sorted(glob.glob(os.path.join(WORDS, "*.json"))):
        try:
            with open(file, encoding="utf8") as f:
                told = json.load(f)
            names.update((plain(n), True) for n in told.get("names", []))
            heard.update((str(a), str(b)) for a, b in told.get("heard", []))
        except (OSError, ValueError, TypeError, AttributeError) as error:
            print(f"left out {file}: {error}", flush=True)
    for meant in heard.values():
        names[plain(meant)] = True
    return [n for n in names if len(n) > 2][:200], {a: b for a, b in heard.items() if a.strip()}


def apart(a, b):
    """How many letters differ."""
    row = list(range(len(b) + 1))
    for i, x in enumerate(a, 1):
        last, row[0] = row[0], i
        for j, y in enumerate(b, 1):
            last, row[j] = row[j], min(row[j] + 1, row[j - 1] + 1, last + (x != y))
    return row[-1]


def near(said, meant):
    return said[:1] == meant[:1] and min(len(said), len(meant)) > 3 and apart(said, meant) <= (2 if len(meant) > 4 else 1)


def right(text, names, heard):
    """What the model still got wrong: a correction as it was given, and a name of several words with one of them nearly right."""
    for wrong, meant in heard.items():
        text = re.sub(rf"(?<!\w){re.escape(wrong)}(?!\w)", lambda _: meant, text)
    for name in names:
        want = re.split(r"[ -]", name.lower())
        if len(want) < 2:
            continue

        def fix(m):
            said = re.split(r"[ -]", m[0].lower())
            same = sum(a == b for a, b in zip(said, want))
            return name if 0 < same < len(want) and all(a == b or near(a, b) for a, b in zip(said, want)) else m[0]
        # Written as one word.
        text = re.sub(rf"(?<![\w-]){re.escape(''.join(want))}(?![\w-])", lambda _: name, text, flags=re.IGNORECASE)
        # Looked at from every word on, so that one name's try doesn't hide the next word.
        at = 0
        find = re.compile(r"(?<![\w-])" + r"[ -]".join([r"[\w']+"] * len(want)) + r"(?![\w-])")
        while m := find.search(text, at):
            fixed = fix(m)
            text = text[:m.start()] + fixed + text[m.end():]
            after = re.compile(r"[\w']+").match(text, m.start())
            at = m.start() + len(fixed) if fixed != m[0] else after.end()
    return text


# ---- a long recording ------------------------------------------------------------------------------------------

def samples(audio):
    """What is longer than one piece, as 16-bit samples; None for anything else, which the model's process reads itself."""
    if len(audio) < SMALL_BYTES:
        return None
    done = subprocess.run(["ffmpeg", "-v", "error", "-i", "pipe:0", "-f", "s16le", "-ac", "1", "-ar", str(RATE), "pipe:1"], input=audio, capture_output=True)
    if done.returncode or len(done.stdout) <= 30 * RATE * 2:
        return None
    sound = array.array("h")
    sound.frombytes(done.stdout[:len(done.stdout) // 2 * 2])
    return sound


def cuts(sound):
    """Where it is cut: as `pieces` does, by what came before alone, so that more of the same recording has the same ones."""
    step, at, ends = RATE // 5, 0, []
    while len(sound) - at > 30 * RATE:
        quiet = min(range(at + 20 * RATE, at + 30 * RATE, step), key=lambda i: sum(v * v for v in sound[i:i + step:4]))
        ends.append((at, quiet + step // 2))
        at = quiet + step // 2
    return [*ends, (at, len(sound))]


def sheet(pcm):
    """Samples as a sound file."""
    return b"RIFF" + struct.pack("<I", 36 + len(pcm)) + b"WAVEfmt " + struct.pack("<IHHIIHH", 16, 1, 1, RATE, RATE * 2, 2, 16) + b"data" + struct.pack("<I", len(pcm)) + pcm


def shape(sound):
    """`peaks`, without numpy."""
    size = len(sound)
    loud = [max(map(abs, sound[size * i // PEAKS:size * (i + 1) // PEAKS:16])) for i in range(PEAKS)]
    top = max(loud)
    return [max(4, round(v / top * 100)) if top else 4 for v in loud]


class Gone(Exception):
    """Nobody waits for the answer any more."""


# ---- the model, a process ---------------------------------------------------------------------------------------

class Model:
    def __init__(self):
        # Held while it loads, works or is ended.
        self.lock = threading.RLock()
        self.child = None
        self.used = 0.0
        self.served = False

    @property
    def loaded(self):
        child = self.child
        return child is not None and child.poll() is None

    def state(self):
        mb = 0
        if self.loaded:
            try:
                with open(f"/proc/{self.child.pid}/status") as f:
                    mb = next((int(line.split()[1]) // 1024 for line in f if line.startswith("VmRSS")), 0)
            except (OSError, AttributeError):
                pass
        return {"loaded": self.loaded, "mb": mb}

    def start(self):
        """Its process, ready to work. With the lock."""
        if not self.loaded:
            self.end()
            began = time.monotonic()
            self.served = False
            self.launch()
            print(f"{self.name}: loaded in {time.monotonic() - began:.1f} s", flush=True)
            changed.set()
        self.used = time.monotonic()

    def end(self, why=None):
        with self.lock:
            child, self.child = self.child, None
            if child is None:
                return
            child.kill()
            child.wait()
            for pipe in (child.stdin, child.stdout):
                if pipe:
                    try:
                        pipe.close()
                    except OSError:
                        pass  # What it never read.
            if why:
                print(f"{self.name}: out of memory again: {why}", flush=True)


class Ears(Model):
    name = "ears"

    def launch(self):
        own = os.environ.get("LISTEN_EARS")  # A stand-in, in the tests.
        self.child = subprocess.Popen([own] if own else [sys.executable, os.path.realpath(__file__), "--ears"], stdin=subprocess.PIPE, stdout=subprocess.PIPE)
        self.answer()

    def answer(self):
        head = self.child.stdout.read(4)
        if len(head) < 4:
            self.end()
            raise RuntimeError("the model's process ended")
        return json.loads(self.child.stdout.read(struct.unpack(">I", head)[0]))

    def __init__(self):
        super().__init__()
        self.short = 0  # How many short recordings wait for their turn.
        self.count = threading.Lock()
        self.words = collections.OrderedDict()

    def hear(self, audio, there=lambda: None):
        """`there` raises Gone once nobody waits for it."""
        names, heard = known()
        hot = "/".join(names).encode()
        sound = samples(audio)
        if sound is None:
            with self.count:
                self.short += 1
            try:
                said = self.one(hot, audio, there)
            finally:
                with self.count:
                    self.short -= 1
        else:
            parts = []
            for begin, end in cuts(sound):
                pcm = sound[begin:max(end, begin + RATE // 2)].tobytes()
                key = hashlib.sha256(hot + b"\0" + pcm).digest()
                words = self.words.get(key)
                if words is None:
                    while self.short:
                        there()
                        time.sleep(0.02)
                    words = self.one(hot, sheet(pcm), there, key)["text"]
                    self.keep(key, words)
                parts.append(words)
            said = {"text": " ".join(filter(None, parts)), "seconds": round(len(sound) / RATE, 2), "peaks": shape(sound)}
        return {**said, "text": right(said["text"], names, heard)}

    def keep(self, key, said):
        with self.count:
            self.words[key] = said
            while len(self.words) > PIECES_KEPT:
                self.words.popitem(last=False)

    def one(self, hot, audio, there, key=None):
        """What the model makes of one recording, or one piece of one."""
        with self.lock:
            there()
            # Another request had the same piece while this one waited.
            if (words := self.words.get(key)) is not None:
                return {"text": words}
            # Killed for its memory in the middle of it: once more.
            for last in (False, True):
                try:
                    self.start()
                    self.child.stdin.write(struct.pack(">II", len(hot), len(audio)) + hot + audio)
                    self.child.stdin.flush()
                    said = self.answer()
                    break
                except (OSError, RuntimeError):
                    self.end()
                    if last:
                        raise
            self.used, self.served = time.monotonic(), True
        if "error" in said:
            raise ValueError(said["error"])
        return said


listening = Ears()
# Who is talking now, and until when that is believed.
holds = {}
changed = threading.Event()


def held():
    now = time.monotonic()
    for who in [w for w, until in list(holds.items()) if until < now]:
        holds.pop(who, None)
    return bool(holds)


def short():
    """Less left than a machine needs: earlyoom starts killing programs at 8%."""
    with open(os.environ.get("LISTEN_MEMINFO", "/proc/meminfo")) as f:
        kb = {k: int(v.split()[0]) for k, v in (line.split(":") for line in f)}
    return kb["MemAvailable"] < max(kb["MemTotal"] // 10, 500 * 1024)


def watch():
    """Ends what nobody uses. Asleep while nothing is loaded."""
    while True:
        if not listening.loaded:
            changed.wait()
        changed.clear()
        time.sleep(LOOK)
        # At work, or loading: next time.
        if not listening.loaded or not listening.lock.acquire(blocking=False):
            continue
        try:
            if held():
                continue
            if time.monotonic() - listening.used >= IDLE:
                listening.end(f"not used for {IDLE:.0f} s")
            # One that was just loaded gets to do what it was loaded for.
            elif short() and (listening.served or time.monotonic() - listening.used > 30):
                listening.end("this machine is short of memory")
        except (OSError, KeyError, ValueError) as error:
            print(f"could not look at the memory: {error}", flush=True)
        finally:
            listening.lock.release()


def wake():
    try:
        with listening.lock:
            if held():
                listening.start()
    except (OSError, RuntimeError, ValueError) as error:
        print(f"could not load the ears: {error}", flush=True)


def let_go():
    """A key pressed by mistake: what only that loaded goes again. Not at once: their words may still be on the way."""
    time.sleep(3)
    with listening.lock:
        if not held() and not listening.served:
            listening.end("nobody talked")


class Handler(BaseHTTPRequestHandler):
    timeout = 30  # A client that stops sending gives its thread back.

    def answer(self, status, body, kind="application/json"):
        data = body if isinstance(body, bytes) else json.dumps(body).encode()
        self.send_response(status)
        self.send_header("content-type", kind)
        self.send_header("content-length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        if self.path != "/health":
            return self.answer(404, {"error": "not found"})
        there = bool(os.environ.get("LISTEN_EARS")) or os.path.isfile(os.path.join(EARS, "encoder.int8.onnx"))
        self.answer(200 if there else 503, {"status": "ok" if there else "the model is not here: run the installer again", "model": "Parakeet on the CPU", "ears": listening.state()})

    def do_POST(self):
        # A page whose name now points here (DNS rebinding) is its own origin to the browser, but still sends its name.
        if (self.headers.get("host") or "").rsplit(":", 1)[0] not in ("127.0.0.1", "localhost"):
            return self.answer(403, {"error": "for this machine only"})
        size, who = int(self.headers.get("content-length") or 0), (self.headers.get("x-for") or "somebody")[:80]
        # A web page can't send this content type here, or `x-voice`, without asking first, and is never told yes.
        if self.path == "/transcribe" and (self.headers.get("content-type") or "").startswith("audio/"):
            if not size:
                return self.answer(413, {"error": "no audio"})
            return self.transcribe(self.rfile.read(size), who)
        if self.path not in ("/wake", "/done", "/names", "/free") or not self.headers.get("x-voice"):
            return self.answer(404, {"error": "POST audio to /transcribe"})
        body = self.rfile.read(size)
        if self.path == "/wake":
            holds[who] = time.monotonic() + HOLD
            threading.Thread(target=wake, daemon=True).start()
        elif self.path == "/done":
            holds.pop(who, None)
            threading.Thread(target=let_go, daemon=True).start()
        elif self.path == "/free":
            listening.end("asked to")
        else:
            try:
                self.names(who, json.loads(body))
            except (ValueError, KeyError, TypeError, AttributeError) as error:
                return self.answer(400, {"error": str(error)})
            except (OSError, RuntimeError) as error:
                return self.answer(503, {"error": str(error)})
        self.answer(200, {"status": "ok"})

    def transcribe(self, audio, who):
        # Waiting for the model counts as talking: a key let go while it loads doesn't end it under this recording.
        mine = (who, threading.get_ident())
        def there():
            holds[mine] = time.monotonic() + HOLD
            if select.select([self.connection], [], [], 0)[0] and not self.connection.recv(1, socket.MSG_PEEK):
                raise Gone
        try:
            there()
            said = listening.hear(audio, there)
        except (Gone, ConnectionError):
            self.close_connection = True
            return
        except Exception as error:
            print(f"could not read a recording: {error}", flush=True)
            return self.answer(422 if isinstance(error, ValueError) else 503, {"error": "that recording could not be read"})
        finally:
            holds.pop(mine, None)
            # The office sends what was said so far again and again: those say they are not the end.
            if not self.headers.get("x-more"):
                holds.pop(who, None)
        try:
            self.answer(200, said)
        except ConnectionError:
            pass  # It gave up just now; its words are remembered for when it asks again.

    def names(self, who, ask):
        os.makedirs(WORDS, exist_ok=True)
        file = os.path.join(WORDS, re.sub(r"[^\w-]", "-", who) + ".json")
        told = {"names": [str(n) for n in ask.get("names", [])][:200], "heard": [[str(a), str(b)] for a, b in ask.get("heard", [])][:200]}
        with open(file + ".new", "w", encoding="utf8") as f:
            json.dump(told, f, ensure_ascii=False, indent=1)
        os.replace(file + ".new", file)

    def log_message(self, *_):
        pass


def main():
    port = int(os.environ.get("LISTEN_PORT", "8182"))
    server = ThreadingHTTPServer(("127.0.0.1", port), Handler)
    threading.Thread(target=watch, daemon=True).start()

    def stop(*_):
        if listening.child:
            listening.child.kill()
        os._exit(0)
    signal.signal(signal.SIGTERM, stop)
    signal.signal(signal.SIGINT, stop)
    print(f"listening on 127.0.0.1:{port}; nothing is loaded until somebody talks", flush=True)
    server.serve_forever()


if __name__ == "__main__":
    ears() if sys.argv[1:] == ["--ears"] else main()
