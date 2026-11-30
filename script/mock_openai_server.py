#!/usr/bin/env python3
import json
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        if not self.path.rstrip("/").endswith("/models"):
            self.send_error(404)
            return

        body = json.dumps(
            {
                "object": "list",
                "data": [
                    {"id": "mock-model", "object": "model"},
                    {"id": "mock-model-mini", "object": "model"},
                ],
            }
        ).encode("utf-8")

        self.send_response(200)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_POST(self):
        length = int(self.headers.get("Content-Length", "0"))
        raw = self.rfile.read(length)

        try:
            payload = json.loads(raw or b"{}")
            source = next(
                (
                    message.get("content", "")
                    for message in payload.get("messages", [])
                    if message.get("role") == "user"
                ),
                "",
            )
        except Exception:
            source = ""

        body = json.dumps(
            {
                "choices": [
                    {
                        "message": {"content": f"Mock translation: {source}"},
                        "finish_reason": "stop",
                    }
                ]
            },
            ensure_ascii=False,
        ).encode("utf-8")

        self.send_response(200)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, format, *args):
        print(f"{self.address_string()} - {format % args}", flush=True)


if __name__ == "__main__":
    print("Mock OpenAI endpoint: http://127.0.0.1:8765/v1", flush=True)
    ThreadingHTTPServer(("127.0.0.1", 8765), Handler).serve_forever()

