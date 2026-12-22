#!/usr/bin/env python3
"""Speech to text on this machine: GET /health, POST /transcribe (any audio) -> {"text", "seconds", "peaks"}.

Used by voice-type (dictation) and by the office's crew. Loopback only; keeps no recordings.
"""
import json
import os
import subprocess
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

import numpy
from faster_whisper import WhisperModel

PEAKS = 44
RATE = 16000
MAX_BYTES = 25 * 1024 * 1024


def load():
    """The graphics card when its driver works, else the CPU with a smaller model."""
    try:
        # pip's CUDA libraries aren't on the loader's path: load them first.
        import ctypes, glob, site
        for lib in sorted(glob.glob(site.getsitepackages()[0] + "/nvidia/*/lib/lib*.so.*")):
            try:
                ctypes.CDLL(lib, mode=ctypes.RTLD_GLOBAL)
            except OSError:
                pass
        import ctranslate2
        if ctranslate2.get_cuda_device_count():
            name = os.environ.get("LISTEN_MODEL", "large-v3-turbo")
            return WhisperModel(name, device="cuda", compute_type="int8_float16"), f"{name} on the graphics card"
    except Exception as error:  # A driver without its libraries: the CPU still works.
        print(f"no graphics card: {error}", flush=True)
    name = os.environ.get("LISTEN_MODEL_CPU", "small.en")
    return WhisperModel(name, device="cpu", compute_type="int8", cpu_threads=6), f"{name} on the CPU"


def decode(audio):
    """Any recording as 16 kHz mono samples. ffmpeg reads it, not faster-whisper: its reader breaks with newer PyAV."""
    done = subprocess.run(["ffmpeg", "-v", "error", "-i", "pipe:0", "-f", "f32le", "-ac", "1", "-ar", str(RATE), "pipe:1"], input=audio, capture_output=True, timeout=60)
    if done.returncode or not done.stdout:
        raise ValueError(done.stderr.decode(errors="replace").strip()[-300:] or "no sound in it")
    return numpy.frombuffer(done.stdout, numpy.float32)


def peaks(sound):
    """The recording's shape, 0 to 100, as the office's voice messages draw it."""
    if len(sound) < PEAKS:
        return None
    loud = [float(abs(part).max()) for part in numpy.array_split(sound, PEAKS)]
    top = max(loud)
    return [max(4, round(v / top * 100)) if top else 4 for v in loud]


model, running = load()
one_at_a_time = threading.Lock()


class Handler(BaseHTTPRequestHandler):
    def answer(self, status, body):
        data = json.dumps(body).encode()
        self.send_response(status)
        self.send_header("content-type", "application/json")
        self.send_header("content-length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        if self.path != "/health":
            return self.answer(404, {"error": "not found"})
        self.answer(200, {"status": "ok", "model": running})

    def do_POST(self):
        size = int(self.headers.get("content-length") or 0)
        # A web page can't send this content type here without asking first, and is never told yes.
        if self.path != "/transcribe" or not (self.headers.get("content-type") or "").startswith("audio/"):
            return self.answer(404, {"error": "POST audio to /transcribe"})
        if not 0 < size <= MAX_BYTES:
            return self.answer(413, {"error": "1 byte to 25 MB of audio"})
        audio = self.rfile.read(size)
        try:
            sound = decode(audio)
            with one_at_a_time:
                parts, _ = model.transcribe(sound, beam_size=5, vad_filter=True, language="en", condition_on_previous_text=False)
                text = " ".join(p.text.strip() for p in parts).strip()
        except Exception as error:
            print(f"could not read a recording: {error}", flush=True)
            return self.answer(422, {"error": "that recording could not be read"})
        self.answer(200, {"text": text, "seconds": round(len(sound) / RATE, 2), "peaks": peaks(sound)})

    def log_message(self, *_):
        pass


if __name__ == "__main__":
    port = int(os.environ.get("LISTEN_PORT", "8182"))
    print(f"listening on 127.0.0.1:{port}: {running}", flush=True)
    ThreadingHTTPServer(("127.0.0.1", port), Handler).serve_forever()
