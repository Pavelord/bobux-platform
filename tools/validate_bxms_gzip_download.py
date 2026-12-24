"""Local synthetic typed-mesh HTTP gzip fixture; no external network."""
from pathlib import Path
import gzip, hashlib, http.server, struct, subprocess, tempfile, threading
HOME = Path(__file__).resolve().parents[1]
GODOT = HOME / ".codex-tools/godot-4.7/Godot_v4.7-stable_win64_console.exe"
# Synthetic minimal header-only payload: magic, v1, one surface, 132 bytes.
# Transport validates header/digest; geometric decoder's tests are separate.
PAYLOAD = b"BXMS" + struct.pack("<II", 1, 1) + bytes(120)
GOOD = gzip.compress(PAYLOAD, mtime=0)
WIDE = gzip.compress(b"x" * (100 * 1024), mtime=0)
WRONG = gzip.compress(PAYLOAD[:-1]+b"x", mtime=0)
class Handler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        body = {"/ok":GOOD, "/large":WIDE, "/truncated":GOOD[:len(GOOD)//2], "/wrong":WRONG}.get(self.path)
        if body is None:
            self.send_error(404); return
        self.send_response(200)
        self.send_header("Content-Type", "application/octet-stream")
        self.send_header("Content-Encoding", "gzip")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)
    def log_message(self,*_): pass
with tempfile.TemporaryDirectory(prefix="bobux-gzip-test-") as directory:
    with http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler) as server:
        thread = threading.Thread(target=server.serve_forever,daemon=True)
        thread.start()
        try:
            r = subprocess.run([str(GODOT), "--headless", "--path", str(HOME), "--script", "res://tools/validate_bxms_gzip_download.gd", "--", str(server.server_port), directory, hashlib.sha256(PAYLOAD).hexdigest()], timeout=30)
        finally:
            server.shutdown(); thread.join(5)
        raise SystemExit(r.returncode)