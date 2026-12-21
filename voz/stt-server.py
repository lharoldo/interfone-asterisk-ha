#!/opt/voz/bin/python
# stt-server.py — Whisper (faster-whisper small int8) residente em 127.0.0.1:5005.
# POST: corpo = caminho de um wav 16 kHz mono; resposta = texto transcrito (pt).
import wave, numpy as np
from http.server import BaseHTTPRequestHandler, HTTPServer
from faster_whisper import WhisperModel
m = WhisperModel("small", device="cpu", compute_type="int8", download_root="/opt/voz/modelos", cpu_threads=4)
class H(BaseHTTPRequestHandler):
    def do_POST(self):
        p = self.rfile.read(int(self.headers["Content-Length"])).decode().strip()
        try:
            w = wave.open(p); a = np.frombuffer(w.readframes(w.getnframes()), dtype=np.int16).astype(np.float32) / 32768
            s, _ = m.transcribe(a, language="pt", beam_size=1, vad_filter=True)
            t = " ".join(x.text for x in s).strip()
        except Exception as e:
            t = ""
        self.send_response(200); self.end_headers(); self.wfile.write(t.encode())
    def log_message(self, *a): pass
HTTPServer(("127.0.0.1", 5005), H).serve_forever()
